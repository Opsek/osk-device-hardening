import Foundation

/// Outcome of a non-streaming shell invocation.
public struct ScriptResult: Sendable, Equatable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let duration: Duration

    public init(exitCode: Int32, stdout: String, stderr: String, duration: Duration) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.duration = duration
    }
}
