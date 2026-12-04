import Foundation

/// A planned shell command. Built by use cases and consumed by the
/// ShellExecuting repository. Pure data, no logic, no side effects.
public struct ScriptInvocation: Sendable, Equatable {
    public let executable: URL
    public let arguments: [String]
    public let workingDirectory: URL?
    /// Variables for an unelevated command. Ignored when `elevated` is true:
    /// elevated commands start from an empty environment (AW-H-02) and
    /// export what they need themselves.
    public let environment: [String: String]
    /// When true, the implementation wraps the command via
    /// `osascript ... with administrator privileges`.
    public let elevated: Bool

    public init(
        executable: URL,
        arguments: [String] = [],
        workingDirectory: URL? = nil,
        environment: [String: String] = [:],
        elevated: Bool = false
    ) {
        self.executable = executable
        self.arguments = arguments
        self.workingDirectory = workingDirectory
        self.environment = environment
        self.elevated = elevated
    }
}
