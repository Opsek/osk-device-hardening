import Foundation

/// Single seam between the GUI and the shell. All subprocess work goes through
/// this protocol so call sites can be unit-tested with fakes that don't fork
/// a real process.
public protocol ShellExecuting: Sendable {
    /// Run a command and return a single result once the process exits.
    /// Implementations honor `invocation.elevated` by wrapping the call
    /// through osascript with administrator privileges.
    func run(_ invocation: ScriptInvocation) async throws -> ScriptResult

    /// Emits stdout and stderr until both pipes drain, then throws on a
    /// nonzero process status. Use run(_:) to interpret exit codes as data.
    func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error>
}

public enum ShellExecutionError: Error, Sendable, Equatable, LocalizedError {
    case launchFailed(message: String)
    case nonZeroExit(status: Int32)
    case scriptNotFound(URL)
    /// The user cancelled the macOS authorization prompt for an elevated call.
    /// osascript prints "execution error: User canceled. (-128)" to stderr and
    /// exits NON-zero, commonly 1. It does not exit with -128 itself.
    case userCancelledAuthorization

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let message):
            return "The hardening script could not be started: \(message)"
        case .nonZeroExit(let status):
            return "The command failed with status \(status). Some changes may have been made."
        case .scriptNotFound(let url):
            return "The hardening script was not found at \(url.path)."
        case .userCancelledAuthorization:
            return "Authentication was cancelled. No changes were made."
        }
    }
}
