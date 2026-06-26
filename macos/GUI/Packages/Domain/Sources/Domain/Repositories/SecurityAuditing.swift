import Foundation

/// Runs `main.sh --checks` against the system and returns the parsed summary.
/// Implementations live in the Data layer and orchestrate shell + parser.
public protocol SecurityAuditing: Sendable {
    /// Runs the audit synchronously (in a single call) and returns the
    /// parsed summary. The shell call may require elevation depending on
    /// what `main.sh --checks` exposes; the implementation decides.
    func runAudit() async throws -> SecurityAuditSummary

    /// Parses an already-captured `main.sh` output (e.g. the combined apply +
    /// checks output produced by an Apply run with `--checks`) into a summary,
    /// without spawning a shell. Lets the GUI refresh the score from the Apply
    /// run instead of a second elevated audit.
    func parseSummary(from rawOutput: String) -> SecurityAuditSummary
}

public enum SecurityAuditError: Error, Sendable, LocalizedError {
    case scriptUnavailable
    case scriptFailed(exitCode: Int32, stderr: String)
    /// The user cancelled the macOS authorization prompt for the audit. Distinct
    /// from a failure so the UI says "cancelled", not "the audit failed".
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .scriptUnavailable:
            return "The hardening script could not be located inside the app bundle. Try reinstalling from the .dmg."
        case .scriptFailed(_, let stderr):
            if stderr.lowercased().contains("operation not permitted") {
                return "macOS blocked the script from running. This usually happens when the app is in a TCC-protected folder. Move the app to /Applications, or grant it Full Disk Access in System Settings > Privacy & Security."
            }
            return "The audit failed: \(stderr)"
        case .cancelled:
            return "The security check was cancelled. No changes were made."
        }
    }
}
