import Foundation
import Core
import Domain

/// Production implementation of `MDMGenerating`. Calls `main.sh --generate-mdm`
/// without elevation (the MDM path doesn't require root — it just writes a
/// plist into `mdm_profiles/`), handles the documented exit-code-1 quirk
/// where the script returns 1 after a successful generation, then scans the
/// output directory for the freshly produced `.mobileconfig`.
public final class DefaultMDMGenerationService: MDMGenerating {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)

    public init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.shell = shell
        self.scriptLocator = scriptLocator
    }

    public func generate(profile: MDMProfile) async throws -> MDMGenerationResult {
        guard let mainScript = scriptLocator.locateMainScript() else {
            throw MDMGenerationError.scriptUnavailable
        }
        let scriptRoot = mainScript.deletingLastPathComponent()
        let outputDir = scriptRoot.appendingPathComponent("mdm_profiles", isDirectory: true)

        // Snapshot directory contents BEFORE the run so we can identify the
        // file the script just produced even if the timestamp pattern is
        // ever changed in profile_generator.sh.
        let before = listMobileconfigs(in: outputDir)
        let startedAt = Date()

        logger.info("Generating MDM profile \(profile.rawValue) via \(mainScript.path)")

        let invocation = ScriptInvocation(
            executable: mainScript,
            arguments: ["--generate-mdm", "--mdm-profile", profile.rawValue],
            workingDirectory: scriptRoot,
            elevated: false
        )

        let result: ScriptResult
        do {
            result = try await shell.run(invocation)
        } catch {
            throw MDMGenerationError.generationFailed(message: error.localizedDescription)
        }

        // Documented quirk: main.sh exits with code 1 after a successful
        // generation (macos/main.sh:178). Treat the run as successful when
        // a fresh .mobileconfig is present, regardless of exit code.
        let after = listMobileconfigs(in: outputDir)
        let produced = newestFile(among: after, excluding: before, profile: profile)

        if let produced {
            logger.info("MDM profile generated at \(produced.path)")
            return MDMGenerationResult(
                profile: profile,
                mobileconfigURL: produced,
                generatedAt: startedAt
            )
        }

        // No file appeared — surface a real error with the stderr.
        let trimmed = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            throw MDMGenerationError.generationFailed(message: ANSIStripper.strip(trimmed))
        }
        throw MDMGenerationError.outputMissing(expectedDirectory: outputDir)
    }

    // MARK: - Helpers

    private func listMobileconfigs(in directory: URL) -> Set<URL> {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let urls = (try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return Set(urls.filter { $0.pathExtension.lowercased() == "mobileconfig" })
    }

    private func newestFile(
        among after: Set<URL>,
        excluding before: Set<URL>,
        profile: MDMProfile
    ) -> URL? {
        let candidates = after.subtracting(before)
        // Prefer the just-added file matching the profile name.
        if let match = candidates.first(where: { $0.lastPathComponent.lowercased().contains(profile.rawValue.lowercased()) }) {
            return match
        }
        if let any = candidates.first { return any }

        // Fallback: if the script overwrote an existing file in place (so the
        // set didn't grow), pick the most recently modified file matching the
        // profile name.
        let pool = after.filter { $0.lastPathComponent.lowercased().contains(profile.rawValue.lowercased()) }
        return pool
            .compactMap { url -> (URL, Date)? in
                guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else {
                    return nil
                }
                return (url, date)
            }
            .max(by: { $0.1 < $1.1 })
            .map(\.0)
    }
}
