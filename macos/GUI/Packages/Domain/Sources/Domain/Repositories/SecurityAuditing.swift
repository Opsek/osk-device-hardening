import Foundation

/// One live event from a streaming audit run. `row` fires for every parsed
/// line as the script emits it (including `.info` narration, which the UI
/// uses as the "currently checking" caption); `finished` carries the
/// authoritative full-transcript summary.
public enum AuditStreamEvent: Sendable, Equatable {
    case row(SecurityCheckResult)
    case finished(SecurityAuditSummary)
}

/// Runs `main.sh --checks` against the system and returns the parsed summary.
/// Implementations live in the Data layer and orchestrate shell + parser.
public protocol SecurityAuditing: Sendable {
    /// Runs the audit synchronously (in a single call) and returns the
    /// parsed summary. The shell call may require elevation depending on
    /// what `main.sh --checks` exposes; the implementation decides.
    func runAudit() async throws -> SecurityAuditSummary

    /// Streaming variant: emits each parsed check row as the script prints
    /// it, then `finished` with the authoritative summary. Backs the live
    /// scan animation on the dashboard. The default implementation wraps
    /// `runAudit()` and emits only `finished`, so fakes and legacy
    /// implementations keep working without live rows.
    func auditStream() -> AsyncThrowingStream<AuditStreamEvent, Error>

    /// Parses an already-captured `main.sh` output (e.g. the combined apply +
    /// checks output produced by an Apply run with `--checks`) into a summary,
    /// without spawning a shell. Lets the GUI refresh the score from the Apply
    /// run instead of a second elevated audit.
    func parseSummary(from rawOutput: String) -> SecurityAuditSummary
}

public extension SecurityAuditing {
    func auditStream() -> AsyncThrowingStream<AuditStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let summary = try await runAudit()
                    continuation.yield(.finished(summary))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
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
