import Foundation
import Core
import Domain

/// Streams `main.sh` runs (or a temp skip-backup wrapper) through
/// `ShellExecuting`. Implements `HardeningApplying`.
public final class DefaultHardeningService: HardeningApplying {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)

    public init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.shell = shell
        self.scriptLocator = scriptLocator
    }

    public func apply(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        let invocation: ScriptInvocation
        let wrapperToCleanup: URL?
        do {
            (invocation, wrapperToCleanup) = try buildInvocation(for: request)
        } catch {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: error)
            }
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
                if let url = wrapperToCleanup {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
                if let url = wrapperToCleanup {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
    }

    // MARK: - Internals

    private func buildInvocation(
        for request: HardeningRequest
    ) throws -> (invocation: ScriptInvocation, wrapperToCleanup: URL?) {
        guard let mainScript = scriptLocator.locateMainScript() else {
            throw HardeningError.scriptUnavailable
        }
        let scriptTreeRoot = mainScript.deletingLastPathComponent()
        let baseArgs = HardeningInvocationBuilder.arguments(for: request)

        switch request.backup {
        case .createSnapshot:
            let invocation = ScriptInvocation(
                executable: mainScript,
                arguments: baseArgs,
                workingDirectory: scriptTreeRoot,
                elevated: true
            )
            return (invocation, nil)

        case .skipSnapshot:
            let wrapperURL = try writeSkipBackupWrapper(
                scriptTreeRoot: scriptTreeRoot,
                arguments: baseArgs
            )
            let invocation = ScriptInvocation(
                executable: URL(fileURLWithPath: "/bin/bash"),
                arguments: [wrapperURL.path],
                workingDirectory: scriptTreeRoot,
                elevated: true
            )
            return (invocation, wrapperURL)
        }
    }

    private func writeSkipBackupWrapper(
        scriptTreeRoot: URL,
        arguments: [String]
    ) throws -> URL {
        let contents = HardeningInvocationBuilder.renderSkipBackupWrapper(
            scriptTreeRoot: scriptTreeRoot,
            arguments: arguments
        )
        let tempDir = FileManager.default.temporaryDirectory
        let url = tempDir.appendingPathComponent("ossec-skip-backup-\(UUID().uuidString).sh")
        do {
            try contents.write(to: url, atomically: true, encoding: .utf8)
            // Make executable for the spawn-via-bash case (bash already reads
            // it but a +x bit avoids surprises if a future caller exec's it
            // directly).
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        } catch {
            throw HardeningError.wrapperGenerationFailed(reason: error.localizedDescription)
        }
        logger.info("Wrote skip-backup wrapper to \(url.path)")
        return url
    }
}
