import Foundation
import Core
import Domain

/// Production implementation of `MDMGenerating`. Calls `main.sh --generate-mdm`
/// without elevation (the MDM path doesn't require root. it just writes a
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
        guard let bundleMainScript = scriptLocator.locateMainScript() else {
            throw MDMGenerationError.scriptUnavailable
        }
        let bundleScriptRoot = bundleMainScript.deletingLastPathComponent()

        // The shipped .app bundle is read-only and code-signed: writing to
        // Contents/Resources/macos/mdm_profiles/ would either fail or
        // invalidate the signature. When the script tree lives inside the
        // bundle we mirror it to a user-writable scratch directory under
        // Application Support and invoke the copy. Dev runs from the repo
        // are unaffected and keep writing next to main.sh.
        let scriptRoot: URL
        let mainScript: URL
        if Self.isBundleEmbedded(bundleScriptRoot) {
            do {
                scriptRoot = try syncWritableScriptTree(from: bundleScriptRoot)
            } catch {
                throw MDMGenerationError.generationFailed(message: "Could not prepare writable script tree: \(error.localizedDescription)")
            }
            mainScript = scriptRoot.appendingPathComponent("main.sh")
        } else {
            scriptRoot = bundleScriptRoot
            mainScript = bundleMainScript
        }

        let outputDir = scriptRoot.appendingPathComponent("mdm_profiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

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

        // No file appeared. surface a real error with the stderr.
        let trimmed = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            throw MDMGenerationError.generationFailed(message: ANSIStripper.strip(trimmed))
        }
        throw MDMGenerationError.outputMissing(expectedDirectory: outputDir)
    }

    // MARK: - Writable script tree

    /// Detects whether a script root is embedded inside an app bundle. Used
    /// to decide whether to mirror the tree to a writable scratch directory.
    private static func isBundleEmbedded(_ url: URL) -> Bool {
        let p = url.path
        return p.contains(".app/Contents/Resources/") || p.contains(".app/Contents/")
    }

    /// Mirrors the read-only script tree from the .app bundle into a
    /// user-writable scratch directory under Application Support, so the
    /// MDM generator (which writes a .mobileconfig next to main.sh) can
    /// land its output without touching the signed bundle.
    ///
    /// Re-copies on every call but is fast (just a handful of small files)
    /// and immune to the case where the user upgraded the app: the scratch
    /// always reflects the currently-installed version.
    private func syncWritableScriptTree(from bundleRoot: URL) throws -> URL {
        let fm = FileManager.default
        let support = try fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let scratch = support
            .appendingPathComponent("OPSEK", isDirectory: true)
            .appendingPathComponent("scripts", isDirectory: true)

        // Remove and recreate the scratch tree, but preserve the
        // mdm_profiles/ subdirectory so previously generated profiles
        // stay reachable across runs.
        let preservedProfiles = scratch.appendingPathComponent("mdm_profiles", isDirectory: true)
        let backupProfiles: URL?
        if fm.fileExists(atPath: preservedProfiles.path) {
            let stash = support.appendingPathComponent("OPSEK/.scripts-stash-\(UUID().uuidString)", isDirectory: true)
            try fm.moveItem(at: preservedProfiles, to: stash)
            backupProfiles = stash
        } else {
            backupProfiles = nil
        }

        try? fm.removeItem(at: scratch)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)

        for entry in ["main.sh", "utils", "modules", "checks", "config"] {
            let src = bundleRoot.appendingPathComponent(entry)
            let dst = scratch.appendingPathComponent(entry)
            guard fm.fileExists(atPath: src.path) else { continue }
            try fm.copyItem(at: src, to: dst)
        }

        if let backup = backupProfiles {
            try? fm.moveItem(at: backup, to: scratch.appendingPathComponent("mdm_profiles", isDirectory: true))
        }

        return scratch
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
