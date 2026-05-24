import Foundation

/// Runs `main.sh --checks` against the system and returns the parsed summary.
/// Implementations live in the Data layer and orchestrate shell + parser.
public protocol SecurityAuditing: Sendable {
    /// Runs the audit synchronously (in a single call) and returns the
    /// parsed summary. The shell call may require elevation depending on
    /// what `main.sh --checks` exposes; the implementation decides.
    func runAudit() async throws -> SecurityAuditSummary
}

public enum SecurityAuditError: Error, Sendable, LocalizedError {
    case scriptUnavailable
    case scriptFailed(exitCode: Int32, stderr: String)

    public var errorDescription: String? {
        switch self {
        case .scriptUnavailable:
            return "The hardening script could not be located. Set its path in Settings > Advanced > Script path override."
        case .scriptFailed(_, let stderr):
            if stderr.lowercased().contains("operation not permitted") {
                return "macOS blocked the script from running. This usually happens when the project is in a TCC-protected folder (Documents, Desktop, Downloads). Move it elsewhere (for example ~/dev/) or grant Full Disk Access to OPSEK Security."
            }
            return "The audit failed: \(stderr)"
        }
    }
}
