import Foundation
import Core
import Domain

/// Production implementation of `SecurityAuditing`. Resolves `main.sh` via
/// `ScriptLocator`, runs `main.sh --checks --yes` elevated, captures stdout,
/// and parses the output through `ChecksOutputParser`.
public final class DefaultSecurityAuditService: SecurityAuditing {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)

    public init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.shell = shell
        self.scriptLocator = scriptLocator
    }

    public func runAudit() async throws -> SecurityAuditSummary {
        guard let mainScript = scriptLocator.locateMainScript() else {
            throw SecurityAuditError.scriptUnavailable
        }

        logger.info("Running security audit via \(mainScript.path) --checks")

        let invocation = ScriptInvocation(
            executable: mainScript,
            arguments: ["--checks", "--yes", "--dry-run"],
            workingDirectory: mainScript.deletingLastPathComponent(),
            elevated: true
        )

        let result: ScriptResult
        do {
            result = try await shell.run(invocation)
        } catch {
            throw SecurityAuditError.scriptFailed(exitCode: -1, stderr: error.localizedDescription)
        }

        // Parse first; the script frequently exits with the number of failing
        // checks (so a successful run with 3 FAIL findings exits with code 3,
        // not 0). What we actually care about is whether the parser found at
        // least one structured row. If it did, the run produced useful data
        // and we surface it. Only treat the run as a hard failure when there
        // is genuinely nothing to show.
        let summary = ChecksOutputParser.parse(result.stdout + "\n" + result.stderr)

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
}
