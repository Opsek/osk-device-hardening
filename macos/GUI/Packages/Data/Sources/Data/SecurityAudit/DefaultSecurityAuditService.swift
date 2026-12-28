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
    /// Test fixtures can substitute only the live reader's file. The privileged
    /// command still creates its own transcript in the sticky directory.
    private let tailerFixture: URL?

    public convenience init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.init(shell: shell, scriptLocator: scriptLocator, tailerOwnerUID: 0)
    }

    init(shell: ShellExecuting, scriptLocator: ScriptLocator, tailerOwnerUID: uid_t, tailerFixture: URL? = nil) {
        self.shell = shell
        self.scriptLocator = scriptLocator
        self.tailerOwnerUID = tailerOwnerUID
        self.tailerFixture = tailerFixture
    }

    public func runAudit() async throws -> SecurityAuditSummary {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            throw SecurityAuditError.scriptUnavailable
        }

        logger.info("Running security audit via \(mainScript.path) --checks-only")

        // A nonzero check count is normal. Keep the output on the osascript
        // pipe as in the streaming wrapper and require the complete section below.
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "\(Self.auditCommand(mainScript)) 2>&1; exit 0"],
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

        return try Self.completedSummary(stdout: result.stdout, stderr: result.stderr, exitCode: result.exitCode)
    }

    private static func auditCommand(_ mainScript: URL) -> String {
        OsascriptEscaper.joinShellCommand(
            executable: mainScript,
            arguments: ["--checks-only", "--yes", "--dry-run"]
        )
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
        let innerCommand = transcript.elevatedCommand(running: Self.auditCommand(mainScript))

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

                let tail = LogFileTailer(url: self.tailerFixture ?? transcript.file, ownerUID: tailerOwnerUID)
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

                do {
                    let summary = try Self.completedSummary(stdout: output.stdout, stderr: output.stderr, exitCode: -1)
                    continuation.yield(.finished(summary))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Both audit wrappers preserve output even when main.sh is interrupted.
    /// Only one complete section from the process pipe can confirm an audit.
    /// The live transcript and osascript diagnostics never supply missing rows.
    private static func completedSummary(stdout: String, stderr: String, exitCode: Int32) throws -> SecurityAuditSummary {
        let output = AuditTranscript.normalizeLineEndings(stdout)
        guard let section = completeChecksSection(in: output) else {
            let diagnostic = ANSIStripper.strip(stderr).trimmingCharacters(in: .whitespacesAndNewlines)
            throw SecurityAuditError.scriptFailed(
                exitCode: exitCode,
                stderr: diagnostic.isEmpty ? "The security check did not produce a complete report." : diagnostic
            )
        }
        let summary = ChecksOutputParser.parse(section)
        guard !summary.isEmpty else {
            throw SecurityAuditError.scriptFailed(exitCode: exitCode, stderr: "The security check returned no results.")
        }
        return summary
    }

    /// The standalone parser also accepts historical logs without markers.
    /// An Apply log may have additional messages outside its checks section.
    public func parseSummary(from rawOutput: String) -> SecurityAuditSummary {
        let containsMarkers = rawOutput.contains("OPSEK_CHECKS_")
        let section = containsMarkers ? Self.completeChecksSection(in: rawOutput) ?? "" : rawOutput
        return ChecksOutputParser.parse(section)
    }

    private static func completeChecksSection(in output: String) -> String? {
        let lines = output.split(whereSeparator: \.isNewline)
        let markers = lines.indices.filter { lines[$0].hasPrefix("OPSEK_CHECKS_") }
        guard markers.count == 2,
              lines[markers[0]] == "OPSEK_CHECKS_BEGIN",
              lines[markers[1]] == "OPSEK_CHECKS_END" else { return nil }
        return lines[(markers[0] + 1)..<markers[1]].joined(separator: "\n")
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
