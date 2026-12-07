import Foundation
import Core
import Domain

/// Production implementation of `SecurityAuditing`. Resolves `main.sh` via
/// `ScriptLocator`, runs `main.sh --checks-only --yes --dry-run` elevated,
/// captures stdout, and parses the output through `ChecksOutputParser`.
///
/// `--checks-only` runs the CIS and Opsek compliance checks without first
/// applying the hardening profile in dry-run. Skipping the apply keeps the
/// audit fast. It also makes the parsed result the real measured state of the
/// system: only the `cis_check_*` and `opsek_check_*` rows, with no duplicate
/// remediation `warn`s (for example, the three FileVault hints) and no
/// profile-apply noise inflating the score.
public final class DefaultSecurityAuditService: SecurityAuditing {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)
    /// Owner the live transcript must have before it is read. Root in
    /// production. Tests substitute their own uid.
    let tailerOwnerUID: uid_t

    public convenience init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.init(shell: shell, scriptLocator: scriptLocator, tailerOwnerUID: 0)
    }

    init(shell: ShellExecuting, scriptLocator: ScriptLocator, tailerOwnerUID: uid_t) {
        self.shell = shell
        self.scriptLocator = scriptLocator
        self.tailerOwnerUID = tailerOwnerUID
    }

    public func runAudit() async throws -> SecurityAuditSummary {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            throw SecurityAuditError.scriptUnavailable
        }

        logger.info("Running security audit via \(mainScript.path) --checks-only")

        let invocation = ScriptInvocation(
            executable: mainScript,
            arguments: ["--checks-only", "--yes", "--dry-run"],
            workingDirectory: mainScript.deletingLastPathComponent(),
            elevated: true
        )

        let result: ScriptResult
        do {
            result = try await shell.run(invocation)
        } catch ShellExecutionError.userCancelledAuthorization {
            throw SecurityAuditError.cancelled
        } catch {
            throw SecurityAuditError.scriptFailed(exitCode: -1, stderr: error.localizedDescription)
        }

        // Parse first. The script often exits with the number of failing
        // checks, so a successful run with 3 FAIL findings exits with code 3,
        // not 0. What matters is whether the parser found at least one
        // structured row. If it did, the run produced useful data, so return
        // it. Treat the run as a hard failure only when there is nothing to
        // show.
        let summary = parseSummary(from: result.stdout + "\n" + result.stderr)

        if summary.isEmpty && result.exitCode != 0 {
            let combined = (result.stderr.isEmpty ? result.stdout : result.stderr)
            let cleaned = ANSIStripper.strip(combined).trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = cleaned.isEmpty ? "exit code \(result.exitCode)" : cleaned
            logger.error("main.sh --checks failed: \(detail)")
            throw SecurityAuditError.scriptFailed(exitCode: result.exitCode, stderr: detail)
        }

        if result.exitCode != 0 {
            logger.notice("main.sh --checks exited \(result.exitCode) with \(summary.results.count) findings; treating as successful audit")
        }

        return summary
    }

    /// Streaming audit with live rows.
    ///
    /// The elevation wrapper (`osascript do shell script`) buffers the
    /// command's stdout and only returns it when the command exits, so
    /// streaming the osascript process directly would deliver everything in
    /// one final burst. To get live output the elevated command also tees
    /// into a root-owned transcript (see `AuditTranscript`), which this method
    /// tails while the process runs.
    ///
    /// The authoritative summary is parsed from the process output returned
    /// through the osascript pipe, never from the transcript file: a file in
    /// a directory the audited user can write could be swapped before the
    /// final read and turn a compromised host into an all-pass score.
    public func auditStream() -> AsyncThrowingStream<AuditStreamEvent, Error> {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: SecurityAuditError.scriptUnavailable)
            }
        }

        let transcript = AuditTranscript()
        let innerCommand = transcript.elevatedCommand(running: OsascriptEscaper.joinShellCommand(
            executable: mainScript,
            arguments: ["--checks-only", "--yes", "--dry-run"]
        ))

        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", innerCommand],
            workingDirectory: mainScript.deletingLastPathComponent(),
            elevated: true
        )
        let shell = shell
        let logger = logger
        let tailerOwnerUID = self.tailerOwnerUID

        return AsyncThrowingStream { continuation in
            let task = Task {
                logger.info("Streaming security audit via \(mainScript.path) --checks-only (tail \(transcript.file.path))")

                let tail = LogFileTailer(url: transcript.file, ownerUID: tailerOwnerUID)
                let output = AuditProcessOutput()

                // Child 1 runs the elevated process to completion, collects
                // its output, and returns its outcome: `.some(nil)` for a clean
                // exit, `.some(error)` for a failure. Tick children return nil,
                // so the loop drains the tail file every 120 ms until the
                // process child lands.
                var scriptError: Error?
                await withTaskGroup(of: Error??.self) { group in
                    group.addTask {
                        do {
                            for try await chunk in shell.stream(invocation) {
                                output.append(chunk)
                            }
                            return .some(nil)
                        } catch {
                            return .some(error)
                        }
                    }
                    group.addTask {
                        try? await Task.sleep(nanoseconds: 120_000_000)
                        return nil
                    }

                    while let outcome = await group.next() {
                        for row in tail.drainNewRows() {
                            continuation.yield(.row(row))
                        }
                        if let completion = outcome {
                            scriptError = completion
                            group.cancelAll()
                            break
                        }
                        group.addTask {
                            try? await Task.sleep(nanoseconds: 120_000_000)
                            return nil
                        }
                    }
                }

                if let scriptError {
                    if case ShellExecutionError.userCancelledAuthorization = scriptError {
                        continuation.finish(throwing: SecurityAuditError.cancelled)
                    } else {
                        continuation.finish(throwing: scriptError)
                    }
                    return
                }

                let processOutput = AuditTranscript.normalizeLineEndings(output.stdout)
                let summary = self.parseSummary(from: processOutput)
                if summary.isEmpty {
                    // Nothing parsable came back: surface osascript's stderr
                    // too (a refused mkdir lands there).
                    let combined = processOutput + "\n" + output.stderr
                    let cleaned = ANSIStripper.strip(combined).trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.finish(throwing: SecurityAuditError.scriptFailed(
                        exitCode: -1,
                        stderr: cleaned.isEmpty ? "no output" : cleaned
                    ))
                    return
                }
                continuation.yield(.finished(summary))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Parses raw `main.sh` output into a summary. An Apply run with `--checks`
    /// interleaves apply-log lines with the check rows. When the output
    /// contains the `OPSEK_CHECKS_BEGIN` and `OPSEK_CHECKS_END` markers, only
    /// the text between them is parsed, so apply-log `[SUCCESS]`, `[INFO]`, and
    /// `[WARN]` lines do not pollute the results. Without markers the whole
    /// text is parsed.
    public func parseSummary(from rawOutput: String) -> SecurityAuditSummary {
        let checksText = Self.sliceChecksSection(from: rawOutput)
        return ChecksOutputParser.parse(checksText)
    }

    static func sliceChecksSection(from raw: String) -> String {
        guard let beginRange = raw.range(of: "OPSEK_CHECKS_BEGIN") else {
            return raw
        }
        let afterBegin = raw[beginRange.upperBound...]
        if let endRange = afterBegin.range(of: "OPSEK_CHECKS_END") {
            return String(afterBegin[..<endRange.lowerBound])
        }
        return String(afterBegin)
    }
}

/// Collects the elevated process output for the final parse. Only the
/// process child of the audit task group writes to it, and the final read
/// happens after that child has returned.
private final class AuditProcessOutput: @unchecked Sendable {
    private(set) var stdout = ""
    private(set) var stderr = ""

    func append(_ chunk: ScriptOutputChunk) {
        switch chunk {
        case .stdout(let text): stdout += text
        case .stderr(let text): stderr += text
        }
    }
}
