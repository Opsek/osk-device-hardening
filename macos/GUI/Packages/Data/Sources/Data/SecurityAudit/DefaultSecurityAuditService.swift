import Foundation
import Core
import Domain

/// Production implementation of `SecurityAuditing`. Resolves `main.sh` via
/// `ScriptLocator`, runs `main.sh --checks-only --yes` elevated, captures
/// stdout, and parses the output through `ChecksOutputParser`.
///
/// `--checks-only` runs the CIS/OPSEK compliance checks WITHOUT first applying
/// the hardening profile in dry-run. That keeps the audit fast and, crucially,
/// makes the parsed result the real measured state of the system: only the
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
        guard let mainScript = scriptLocator.locateMainScript() else {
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

    /// Parses raw `main.sh` output into a summary. When the output contains the
    /// `OPSEK_CHECKS_BEGIN`/`OPSEK_CHECKS_END` markers (an Apply run with
    /// `--checks` interleaves apply-log lines with the check rows), only the text
    /// between them is parsed so apply-log `[SUCCESS]/[INFO]/[WARN]` lines do not
    /// pollute the results. Without markers the whole text is parsed (unchanged
    /// behavior for older script output).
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
