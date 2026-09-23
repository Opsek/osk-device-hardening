import Foundation
import Core
import Domain

/// Calls `main.sh --generate-mdm` without elevation, verifies success, then
/// returns the produced `.mobileconfig` from `mdm_profiles/`.
public final class DefaultMDMGenerationService: MDMGenerating {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    private let logger = AppLogger(category: .general)

    public init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.shell = shell
        self.scriptLocator = scriptLocator
    }

    public func generate(profile: MDMProfile) async throws -> MDMGenerationResult {
        // The script only speaks the two preset flavors; custom profiles go
        // through generateCustom, which subsets the paranoid output.
        guard profile != .custom else {
            throw MDMGenerationError.generationFailed(
                message: "Custom profiles are assembled from the paranoid output, not by the script."
            )
        }
        guard let bundleMainScript = scriptLocator.locateMainScript() else {
            throw MDMGenerationError.scriptUnavailable
        }
        let bundleScriptRoot = bundleMainScript.deletingLastPathComponent()

        // The shipped .app bundle is read-only and code-signed. Mirror the script
        // tree to a user-writable scratch directory under Application Support when
        // running from the bundle; dev runs keep writing next to main.sh.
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

        // Snapshot directory contents before the run so we can identify the new
        // file even if the timestamp naming in profile_generator.sh changes.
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

        // main.sh returns 0 on success; any non-zero exit is a failure.
        guard result.exitCode == 0 else {
            let trimmed = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let message = trimmed.isEmpty
                ? "main.sh exited with code \(result.exitCode)"
                : ANSIStripper.strip(trimmed)
            throw MDMGenerationError.generationFailed(message: message)
        }

        let after = listMobileconfigs(in: outputDir)
        guard let produced = newestFile(among: after, excluding: before, profile: profile) else {
            throw MDMGenerationError.outputMissing(expectedDirectory: outputDir)
        }

        logger.info("MDM profile generated at \(produced.path)")
        return MDMGenerationResult(
            profile: profile,
            mobileconfigURL: produced,
            generatedAt: startedAt
        )
    }

    public func generateCustom(payloadIdentifierPrefixes: Set<String>) async throws -> MDMGenerationResult {
        guard !payloadIdentifierPrefixes.isEmpty else {
            throw MDMGenerationError.generationFailed(message: "No payloads selected.")
        }

        // The audited generator stays the single source of payload content:
        // produce the full paranoid profile, keep the selected payloads,
        // and drop the intermediate file so only the custom one remains.
        let paranoid = try await generate(profile: .paranoid)
        defer { try? FileManager.default.removeItem(at: paranoid.mobileconfigURL) }

        let source = try Data(contentsOf: paranoid.mobileconfigURL)
        let custom = try Self.subsetMobileconfig(source, keepingPrefixes: payloadIdentifierPrefixes)

        let stamp = Self.outputStampFormatter.string(from: paranoid.generatedAt)
        let outputURL = paranoid.mobileconfigURL
            .deletingLastPathComponent()
            .appendingPathComponent("macos_hardening_custom_\(stamp).mobileconfig")
        try custom.write(to: outputURL, options: .atomic)

        logger.info("Custom MDM profile generated at \(outputURL.path)")
        return MDMGenerationResult(
            profile: .custom,
            mobileconfigURL: outputURL,
            generatedAt: paranoid.generatedAt
        )
    }

    // MARK: - Custom subsetting

    /// Same naming scheme as profile_generator.sh's output files.
    private static let outputStampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    /// Keeps only the payload dictionaries whose `PayloadIdentifier` starts
    /// with one of the given prefixes, then restamps the profile header as
    /// a custom profile. Payload contents pass through untouched. Throws
    /// when a requested prefix matches nothing, so a drift between the app
    /// catalog and policies.sh surfaces as an error instead of a silently
    /// thinner profile.
    static func subsetMobileconfig(_ data: Data, keepingPrefixes prefixes: Set<String>) throws -> Data {
        guard
            let parsed = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            var root = parsed as? [String: Any],
            let payloads = root["PayloadContent"] as? [[String: Any]]
        else {
            throw MDMGenerationError.generationFailed(message: "The generated profile could not be parsed.")
        }

        var unmatched = prefixes
        let kept = payloads.filter { payload in
            guard let identifier = payload["PayloadIdentifier"] as? String else { return false }
            let matches = prefixes.filter { identifier.hasPrefix($0) }
            guard !matches.isEmpty else { return false }
            unmatched.subtract(matches)
            return true
        }
        guard unmatched.isEmpty else {
            throw MDMGenerationError.generationFailed(
                message: "Payloads missing from the generated profile: \(unmatched.sorted().joined(separator: ", "))"
            )
        }

        // Same header conventions as create_profile_footer, custom flavor.
        let uuid = UUID().uuidString.lowercased()
        root["PayloadContent"] = kept
        root["PayloadUUID"] = uuid
        root["PayloadIdentifier"] = "com.security.hardening.custom.\(uuid)"
        root["PayloadDisplayName"] = "Opsek - Security Hardening - custom"
        root["PayloadDescription"] = "macOS Security Hardening Profile - custom"

        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }

    // MARK: - Writable script tree

    /// True when the script root is inside a signed .app bundle.
    private static func isBundleEmbedded(_ url: URL) -> Bool {
        let p = url.path
        return p.contains(".app/Contents/Resources/") || p.contains(".app/Contents/")
    }

    /// Mirrors the read-only script tree into a writable Application Support
    /// scratch directory so MDM output can land next to main.sh.
    ///
    /// Re-copies on every call to stay in sync with the installed version.
    private func syncWritableScriptTree(from bundleRoot: URL) throws -> URL {
        let fm = FileManager.default
        let support = try fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let scratch = support
            .appendingPathComponent("Opsek Security", isDirectory: true)
            .appendingPathComponent("scripts", isDirectory: true)

        // Remove and recreate the scratch tree, preserving mdm_profiles/ across runs.
        let preservedProfiles = scratch.appendingPathComponent("mdm_profiles", isDirectory: true)
        let backupProfiles: URL?
        if fm.fileExists(atPath: preservedProfiles.path) {
            let stash = support.appendingPathComponent("Opsek Security/.scripts-stash-\(UUID().uuidString)", isDirectory: true)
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

        // Fallback: the script may have overwritten an existing file in place.
        // Pick the most recently modified file matching the profile name.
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
