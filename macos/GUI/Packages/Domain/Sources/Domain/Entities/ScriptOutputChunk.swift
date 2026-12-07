import Foundation

/// Streaming chunk emitted by `ShellExecuting.stream`. Each value is one
/// freshly read segment of output. Consumers reassemble lines as needed.
public enum ScriptOutputChunk: Sendable, Equatable {
    case stdout(String)
    case stderr(String)
}
