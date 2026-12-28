import Foundation

/// Applies a `HardeningRequest` to the system. Implementations sit in the
/// Data layer. They translate the request into a script invocation, and
/// synthesize a temporary wrapper when the request skips the backup. They
/// stream the output back so the UI can render live logs.
public protocol HardeningApplying: Sendable {
    /// Streaming variant that emits chunks as `main.sh` runs. The Task is
    /// cancellable by terminating the consuming iterator.
    func apply(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error>

    /// Streaming variant for a custom per-module selection. Implementations
    /// synthesize a temp bash wrapper that sources the script helpers and
    /// modules then calls only the selected functions, honoring the backup
    /// and dry-run preferences from the request.
    func applyCustom(_ request: CustomHardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error>

    /// Captures the current system state as a standalone restore point by
    /// running `main.sh --snapshot-only` (no hardening applied). Elevated.
    /// Lets the user save a checkpoint on demand, not only before an Apply.
    /// Returns stdout for verification of the created directory.
    func createSnapshot() async throws -> String
}

public enum HardeningError: Error, Sendable, LocalizedError {
    case scriptUnavailable
    case applyFailed(exitCode: Int32)

    public var errorDescription: String? {
        switch self {
        case .scriptUnavailable:
            return "The hardening script could not be located inside the app bundle. Try reinstalling from the .dmg."
        case .applyFailed(let exit):
            return "The hardening script exited with code \(exit)."
        }
    }
}
