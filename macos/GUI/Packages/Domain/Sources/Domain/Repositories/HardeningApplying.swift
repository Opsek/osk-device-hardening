import Foundation

/// Applies a `HardeningRequest` to the system. Implementations sit in the
/// Data layer: they translate the request into a script invocation,
/// optionally synthesize a temporary wrapper that disables backup, then
/// stream the output back so the UI can render live logs.
public protocol HardeningApplying: Sendable {
    /// Streaming variant — emits chunks as `main.sh` runs. The Task is
    /// cancellable by terminating the consuming iterator.
    func apply(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error>
}

public enum HardeningError: Error, Sendable, LocalizedError {
    case scriptUnavailable
    case wrapperGenerationFailed(reason: String)
    case applyFailed(exitCode: Int32)

    public var errorDescription: String? {
        switch self {
        case .scriptUnavailable:
            return "The hardening script could not be located. Set its path in Settings > Advanced > Script path override."
        case .wrapperGenerationFailed(let reason):
            return "Could not prepare the temporary apply wrapper: \(reason)"
        case .applyFailed(let exit):
            return "The hardening script exited with code \(exit)."
        }
    }
}
