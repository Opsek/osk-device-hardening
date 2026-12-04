import Foundation
import Core
import Domain

/// Production implementation of `SecurityAuditing`. Resolves `main.sh` via
/// `ScriptLocator`, runs `main.sh --checks-only --yes` elevated, captures
/// stdout, and parses the output through `ChecksOutputParser`.
///
/// `--checks-only` runs the CIS/Opsek compliance checks without first applying
/// the hardening profile in dry-run. That keeps the audit fast and makes the
/// parsed result the real measured state of the system: only the
/// `cis_check_*` / `opsek_check_*` rows, with no duplicate remediation `warn`s
/// (e.g. the three FileVault hints) and no profile-apply noise inflating the
/// score.
public final class DefaultSecurityAuditService: SecurityAuditing {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)

    public init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.shell = shell
        self.scriptLocator = scriptLocator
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

        // Parse first; the script frequently exits with the number of failing
        // checks (so a successful run with 3 FAIL findings exits with code 3,
        // not 0). What we actually care about is whether the parser found at
        // least one structured row. If it did, the run produced useful data
        // and we surface it. Only treat the run as a hard failure when there
        // is genuinely nothing to show.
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
    /// one final burst. To get genuinely live output the elevated command
    /// redirects into a user-owned temp file, which this method tails while
    /// the process runs. On completion the whole file is re-parsed into the
    /// authoritative summary (same parse as `runAudit`), so live rows can
    /// never disagree with the final state.
    public func auditStream() -> AsyncThrowingStream<AuditStreamEvent, Error> {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: SecurityAuditError.scriptUnavailable)
            }
        }

        let logFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("opsek-audit-\(UUID().uuidString).log")
        let innerCommand = OsascriptEscaper.joinShellCommand(
            executable: mainScript,
            arguments: ["--checks-only", "--yes", "--dry-run"]
        ) + " > " + OsascriptEscaper.posixQuote(logFile.path) + " 2>&1"

        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", innerCommand],
            workingDirectory: mainScript.deletingLastPathComponent(),
            elevated: true
        )
        let shell = shell
        let logger = logger

        return AsyncThrowingStream { continuation in
            let task = Task {
                logger.info("Streaming security audit via \(mainScript.path) --checks-only (tail \(logFile.lastPathComponent))")
                defer { try? FileManager.default.removeItem(at: logFile) }

                let tail = LogFileTailer(url: logFile)

                // Child 1 runs the elevated process to completion and returns
                // its outcome (`.some(nil)` = clean exit, `.some(error)` =
                // failed); tick children return nil so the loop drains the
                // tail file every 120 ms until the process child lands.
                var scriptError: Error?
                await withTaskGroup(of: Error??.self) { group in
                    group.addTask {
                        do {
                            for try await _ in shell.stream(invocation) {}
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

                let transcript = (try? String(contentsOf: logFile, encoding: .utf8)) ?? ""
                let summary = self.parseSummary(from: transcript)
                if summary.isEmpty {
                    let cleaned = ANSIStripper.strip(transcript).trimmingCharacters(in: .whitespacesAndNewlines)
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

    /// Parses raw `main.sh` output into a summary. When the output contains the
    /// `OPSEK_CHECKS_BEGIN`/`OPSEK_CHECKS_END` markers (an Apply run with
    /// `--checks` interleaves apply-log lines with the check rows), only the text
    /// between them is parsed so apply-log `[SUCCESS]/[INFO]/[WARN]` lines do not
    /// pollute the results. Without markers the whole text is parsed.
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
