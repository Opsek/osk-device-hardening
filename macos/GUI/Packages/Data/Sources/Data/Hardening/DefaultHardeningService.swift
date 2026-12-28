import Foundation
import Core
import Domain

/// Streams `main.sh` runs (or a generated skip-backup / custom-modules wrapper)
/// through `ShellExecuting`. Implements `HardeningApplying`.
///
/// Generated wrappers are never written to a user-writable file and then run as
/// root. Instead the script text is base64-encoded and piped into `bash -s`
/// over stdin (see `inlineBashInvocation`). The pipe removes the TOCTOU window
/// where another process running as the same user could rewrite an on-disk
/// wrapper between its creation and the elevated exec.
public final class DefaultHardeningService: HardeningApplying {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)

    public init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.shell = shell
        self.scriptLocator = scriptLocator
    }

    public func apply(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        streamElevated { try self.buildInvocation(for: request) }
    }

    public func applyCustom(_ request: CustomHardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        streamElevated { try self.buildCustomInvocation(for: request) }
    }

    public func createSnapshot() async throws -> String {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            throw HardeningError.scriptUnavailable
        }
        let invocation = ScriptInvocation(
            executable: mainScript,
            arguments: ["--snapshot-only", "--yes"],
            workingDirectory: mainScript.deletingLastPathComponent(),
            elevated: true
        )
        let result = try await shell.run(invocation)
        guard result.exitCode == 0 else {
            throw HardeningError.applyFailed(exitCode: result.exitCode)
        }
        return result.stdout
    }

    // MARK: - Internals

    /// Builds the invocation lazily, then forwards the shell's chunk stream.
    /// A build failure surfaces as a stream that finishes throwing.
    private func streamElevated(
        _ makeInvocation: @escaping () throws -> ScriptInvocation
    ) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        let invocation: ScriptInvocation
        do {
            invocation = try makeInvocation()
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }

        let underlying = shell.stream(invocation)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await chunk in underlying {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func buildCustomInvocation(for request: CustomHardeningRequest) throws -> ScriptInvocation {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            throw HardeningError.scriptUnavailable
        }
        let scriptTreeRoot = mainScript.deletingLastPathComponent()
        let wrapperContents = HardeningInvocationBuilder.renderCustomModulesWrapper(
            scriptTreeRoot: scriptTreeRoot,
            request: request
        )
        return inlineBashInvocation(contents: wrapperContents, workingDirectory: scriptTreeRoot)
    }

    private func buildInvocation(for request: HardeningRequest) throws -> ScriptInvocation {
        guard let mainScript = scriptLocator.locateElevatedMainScript() else {
            throw HardeningError.scriptUnavailable
        }
        let scriptTreeRoot = mainScript.deletingLastPathComponent()
        let baseArgs = HardeningInvocationBuilder.arguments(for: request)

        switch request.backup {
        case .createSnapshot:
            return ScriptInvocation(
                executable: mainScript,
                arguments: baseArgs,
                workingDirectory: scriptTreeRoot,
                elevated: true
            )

        case .skipSnapshot:
            let contents = HardeningInvocationBuilder.renderSkipBackupWrapper(
                scriptTreeRoot: scriptTreeRoot,
                arguments: baseArgs
            )
            return inlineBashInvocation(contents: contents, workingDirectory: scriptTreeRoot)
        }
    }

    /// Runs a generated bash script as root without ever placing it on disk:
    /// the text is base64-encoded and piped into `bash -s` through stdin.
    /// The base64 alphabet contains no shell metacharacters, so the single
    /// argument survives the osascript quoting chain intact. No file exists
    /// for a same-uid process to swap out before the elevated run.
    private func inlineBashInvocation(contents: String, workingDirectory: URL) -> ScriptInvocation {
        let encoded = Data(contents.utf8).base64EncodedString()
        let pipeline = "printf %s \(singleQuoted(encoded)) | /usr/bin/base64 -D | /bin/bash -s"
        return ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/bash"),
            arguments: ["-c", pipeline],
            workingDirectory: workingDirectory,
            elevated: true
        )
    }

    private func singleQuoted(_ raw: String) -> String {
        "'" + raw.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
