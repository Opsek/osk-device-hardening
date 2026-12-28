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
    private let scriptTree: ScriptTreeInstall?

    /// - Parameter scriptTree: where elevated runs install the script tree
    ///   before using it (see `ScriptTreeInstall`). Nil disables the install
    ///   step, for tests and callers that never run the tree.
    public init(scriptTree: ScriptTreeInstall? = ScriptTreeInstall.fromDefaultLocator()) {
        self.scriptTree = scriptTree
    }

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

        // Not `waitUntilExit()`: on a background thread it can miss the exit
        // of a short command and then wait forever.
        let exited = DispatchGroup()
        exited.enter()
        process.terminationHandler = { _ in exited.leave() }

        do {
            try process.run()
        } catch {
            exited.leave()
            logger.error("Process launch failed: \(error.localizedDescription)")
            throw ShellExecutionError.launchFailed(message: error.localizedDescription)
        }

        // Drain stdout and stderr concurrently. Reading one pipe fully before
        // the other deadlocks when the child fills the second pipe's buffer
        // (about 64 KB) while the reader still blocks on the first. The child
        // then blocks on write and never closes the pipe being read, so the
        // read waits forever.
        async let stdoutRead = Self.readAllInBackground(stdoutPipe.fileHandleForReading)
        async let stderrRead = Self.readAllInBackground(stderrPipe.fileHandleForReading)
        let stdoutData = await stdoutRead
        let stderrData = await stderrRead
        await withCheckedContinuation { continuation in
            exited.notify(queue: .global()) { continuation.resume() }
        }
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
            // queue. Without this fence, terminationHandler (which fires on
            // Foundation's internal queue) can race a still-queued
            // readabilityHandler. If continuation.finish() runs before the
            // last chunks are yielded, the tail of the output is silently
            // lost.
            let pipeQueue = DispatchQueue(label: "io.opsek.hardening.shell.stream")
            let alreadyFinished = StreamFinishFlag()
            let stderrBuffer = StreamTextBuffer()
            // A read can split a multibyte character. The decoders carry its
            // bytes to the next read instead of dropping the whole read.
            let stdoutDecoder = UTF8ChunkDecoder()
            let stderrDecoder = UTF8ChunkDecoder()

            // Each read happens inside the queue, like the termination drain:
            // a read can then never land after the drain and be thrown away.
            stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
                pipeQueue.sync {
                    if alreadyFinished.value { return }
                    let chunk = handle.availableData
                    guard !chunk.isEmpty else {
                        handle.readabilityHandler = nil
                        return
                    }
                    let text = stdoutDecoder.decode(chunk)
                    if !text.isEmpty {
                        continuation.yield(.stdout(text))
                    }
                }
            }
            stderrPipe.fileHandleForReading.readabilityHandler = { handle in
                pipeQueue.sync {
                    if alreadyFinished.value { return }
                    let chunk = handle.availableData
                    guard !chunk.isEmpty else {
                        handle.readabilityHandler = nil
                        return
                    }
                    let text = stderrDecoder.decode(chunk)
                    if !text.isEmpty {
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
                    let stdoutTail = (try? stdoutPipe.fileHandleForReading.readToEnd()) ?? Data()
                    let stdoutText = stdoutDecoder.decode(stdoutTail) + stdoutDecoder.flush()
                    if !stdoutText.isEmpty {
                        continuation.yield(.stdout(stdoutText))
                    }
                    let stderrTail = (try? stderrPipe.fileHandleForReading.readToEnd()) ?? Data()
                    let stderrText = stderrDecoder.decode(stderrTail) + stderrDecoder.flush()
                    if !stderrText.isEmpty {
                        stderrBuffer.value += stderrText
                        continuation.yield(.stderr(stderrText))
                    }
                    alreadyFinished.value = true
                    if invocation.elevated,
                       Self.indicatesUserCancellation(exitCode: proc.terminationStatus, stderr: stderrBuffer.value) {
                        continuation.finish(throwing: ShellExecutionError.userCancelledAuthorization)
                    } else if proc.terminationStatus != 0 {
                        continuation.finish(throwing: ShellExecutionError.nonZeroExit(status: proc.terminationStatus))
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
    /// to stderr and exiting non-zero (commonly 1), NOT by exiting with -128.
    /// So a bare exit-code check misses it and a cancelled apply looks like
    /// success. Detect both: the -128 exit code as a backstop, and the
    /// locale-independent "(-128)" signature in stderr.
    static func indicatesUserCancellation(exitCode: Int32, stderr: String) -> Bool {
        exitCode == -128 || stderr.contains("(-128)")
    }

    /// Reads a file handle to EOF on a background queue so two pipes can be
    /// drained concurrently from an async context without blocking a thread
    /// that the other read needs.
    private static func readAllInBackground(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let data = (try? handle.readToEnd()) ?? Data()
                continuation.resume(returning: data)
            }
        }
    }

    func effectiveProcess(
        for invocation: ScriptInvocation
    ) throws -> (executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String]) {
        // An elevated run from the installed tree installs it first, so the
        // installed files may not exist yet: check the source tree instead.
        let install = invocation.elevated ? scriptTree.flatMap { $0.isNeeded(for: invocation) ? $0 : nil } : nil
        if let install {
            let sourceMain = install.sourceRoot.appendingPathComponent("main.sh")
            guard FileManager.default.fileExists(atPath: sourceMain.path) else {
                throw ShellExecutionError.scriptNotFound(sourceMain)
            }
        } else {
            guard FileManager.default.fileExists(atPath: invocation.executable.path) else {
                throw ShellExecutionError.scriptNotFound(invocation.executable)
            }
        }

        if invocation.elevated {
            var shellCommand = OsascriptEscaper.joinShellCommand(
                executable: invocation.executable,
                arguments: invocation.arguments
            )
            var workingDirectory = invocation.workingDirectory
            if let install {
                // The installed working directory may not exist before the
                // install step, so the elevated shell enters it afterwards.
                shellCommand = install.wrap(shellCommand: shellCommand, workingDirectory: workingDirectory)
                workingDirectory = nil
            }
            // Elevated commands never receive the caller's environment. The
            // root shell starts from an empty one with only the pinned PATH.
            // osascript itself gets only that PATH too, so nothing from the
            // app's own environment can reach the root shell.
            let wrapped = OsascriptEscaper.buildAdminInvocation(shellCommand: shellCommand)
            return (
                executable: wrapped.executable,
                arguments: wrapped.arguments,
                workingDirectory: workingDirectory,
                environment: ["PATH": OsascriptEscaper.elevatedPath]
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
