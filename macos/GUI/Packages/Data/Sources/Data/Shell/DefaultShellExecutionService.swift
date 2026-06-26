import Foundation
import Core
import Domain

/// Reference-typed Bool wrapper. Access is always serialised through the
/// owning `pipeQueue` in `stream(...)`, so plain reads/writes are safe.
private final class StreamFinishFlag {
    var value: Bool = false
}

/// Reference-typed String accumulator for the streamed stderr. Serialised
/// through the same `pipeQueue` so the termination handler can inspect the
/// full stderr text to detect a cancelled authorization prompt.
private final class StreamTextBuffer {
    var value: String = ""
}

/// Production implementation of `ShellExecuting` over `Foundation.Process`.
/// Elevation is implemented by wrapping the command through
/// `osascript "do shell script ... with administrator privileges"`.
public final class DefaultShellExecutionService: ShellExecuting {
    private let logger = AppLogger(category: .shell)

    public init() {}

    // MARK: - One-shot

    public func run(_ invocation: ScriptInvocation) async throws -> ScriptResult {
        let effective = try effectiveProcess(for: invocation)
        let clock = ContinuousClock()
        let started = clock.now

        logger.info("Running \(effective.executable.path) \(effective.arguments.joined(separator: " "))")

        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        process.executableURL = effective.executable
        process.arguments = effective.arguments
        if let cwd = effective.workingDirectory {
            process.currentDirectoryURL = cwd
        }
        if !effective.environment.isEmpty {
            process.environment = effective.environment
        }
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
        } catch {
            logger.error("Process launch failed: \(error.localizedDescription)")
            throw ShellExecutionError.launchFailed(message: error.localizedDescription)
        }

        let stdoutData = try stdoutPipe.fileHandleForReading.readToEnd() ?? Data()
        let stderrData = try stderrPipe.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        let duration = clock.now - started

        let stdoutString = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderrString = String(data: stderrData, encoding: .utf8) ?? ""
        let exit = process.terminationStatus

        if invocation.elevated, Self.indicatesUserCancellation(exitCode: exit, stderr: stderrString) {
            throw ShellExecutionError.userCancelledAuthorization
        }

        return ScriptResult(
            exitCode: exit,
            stdout: stdoutString,
            stderr: stderrString,
            duration: duration
        )
    }

    // MARK: - Streaming

    public func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { continuation in
            let effective: (executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String])
            do {
                effective = try effectiveProcess(for: invocation)
            } catch {
                continuation.finish(throwing: error)
                return
            }

            let process = Process()
            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.executableURL = effective.executable
            process.arguments = effective.arguments
            if let cwd = effective.workingDirectory {
                process.currentDirectoryURL = cwd
            }
            if !effective.environment.isEmpty {
                process.environment = effective.environment
            }
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            // Serialise every read and the termination drain on a single
            // queue. Without this fence, terminationHandler (which fires
            // on Foundation's internal queue) could race with a still-
            // queued readabilityHandler. calling continuation.finish()
            // before the last 1-2 chunks are yielded would silently
            // truncate the tail of the output (F3 / T-C5).
            let pipeQueue = DispatchQueue(label: "io.opsek.ossecurity.shell.stream")
            let alreadyFinished = StreamFinishFlag()
            let stderrBuffer = StreamTextBuffer()

            stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                guard !chunk.isEmpty else {
                    handle.readabilityHandler = nil
                    return
                }
                pipeQueue.async {
                    if alreadyFinished.value { return }
                    if let text = String(data: chunk, encoding: .utf8) {
                        continuation.yield(.stdout(text))
                    }
                }
            }
            stderrPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                guard !chunk.isEmpty else {
                    handle.readabilityHandler = nil
                    return
                }
                pipeQueue.async {
                    if alreadyFinished.value { return }
                    if let text = String(data: chunk, encoding: .utf8) {
                        stderrBuffer.value += text
                        continuation.yield(.stderr(text))
                    }
                }
            }

            process.terminationHandler = { proc in
                stdoutPipe.fileHandleForReading.readabilityHandler = nil
                stderrPipe.fileHandleForReading.readabilityHandler = nil
                pipeQueue.async {
                    // Drain anything that arrived after the last readabilityHandler
                    // fired but before the process exited.
                    if let tail = try? stdoutPipe.fileHandleForReading.readToEnd(),
                       !tail.isEmpty,
                       let text = String(data: tail, encoding: .utf8) {
                        continuation.yield(.stdout(text))
                    }
                    if let tail = try? stderrPipe.fileHandleForReading.readToEnd(),
                       !tail.isEmpty,
                       let text = String(data: tail, encoding: .utf8) {
                        stderrBuffer.value += text
                        continuation.yield(.stderr(text))
                    }
                    alreadyFinished.value = true
                    if invocation.elevated,
                       Self.indicatesUserCancellation(exitCode: proc.terminationStatus, stderr: stderrBuffer.value) {
                        continuation.finish(throwing: ShellExecutionError.userCancelledAuthorization)
                    } else {
                        continuation.finish()
                    }
                }
            }

            do {
                try process.run()
            } catch {
                continuation.finish(throwing: ShellExecutionError.launchFailed(message: error.localizedDescription))
                return
            }

            continuation.onTermination = { @Sendable _ in
                if process.isRunning {
                    process.terminate()
                }
            }
        }
    }

    // MARK: - Helpers

    /// osascript reports a cancelled `with administrator privileges` prompt by
    /// printing the AppleScript userCanceledErr ("... User canceled. (-128)")
    /// to stderr and exiting NON-zero (commonly 1), NOT by exiting with -128.
    /// The previous `exitCode == -128` guard therefore never fired, so a
    /// cancelled apply finished cleanly and showed the success modal. Detect
    /// both: the historical exit code (kept as a belt) and the locale-
    /// independent "(-128)" signature in stderr.
    static func indicatesUserCancellation(exitCode: Int32, stderr: String) -> Bool {
        exitCode == -128 || stderr.contains("(-128)")
    }

    private func effectiveProcess(
        for invocation: ScriptInvocation
    ) throws -> (executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String]) {
        guard FileManager.default.fileExists(atPath: invocation.executable.path) else {
            throw ShellExecutionError.scriptNotFound(invocation.executable)
        }

        if invocation.elevated {
            let shellCommand = OsascriptEscaper.joinShellCommand(
                executable: invocation.executable,
                arguments: invocation.arguments
            )
            let wrapped = OsascriptEscaper.buildAdminInvocation(shellCommand: shellCommand)
            return (
                executable: wrapped.executable,
                arguments: wrapped.arguments,
                workingDirectory: invocation.workingDirectory,
                environment: invocation.environment
            )
        }

        return (
            executable: invocation.executable,
            arguments: invocation.arguments,
            workingDirectory: invocation.workingDirectory,
            environment: invocation.environment
        )
    }
}
