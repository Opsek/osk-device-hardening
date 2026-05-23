import Foundation

/// Single seam between the GUI and the shell. All subprocess work goes through
/// this protocol so call sites can be unit-tested with fakes that don't fork
/// a real process.
public protocol ShellExecuting: Sendable {
    /// Run a command and return a single result once the process exits.
    /// Implementations honor `invocation.elevated` by wrapping the call
    /// through osascript with administrator privileges.
    func run(_ invocation: ScriptInvocation) async throws -> ScriptResult

    /// Streaming variant: emits each stdout/stderr chunk as it arrives.
    /// Backs the live log view in DashboardFeature (Phase 2).
    func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error>
}

public enum ShellExecutionError: Error, Sendable, Equatable {
    case launchFailed(message: String)
    case scriptNotFound(URL)
    /// The user cancelled the macOS authorization prompt for an elevated call.
    /// osascript returns exit status -128 in this case.
    case userCancelledAuthorization
}
