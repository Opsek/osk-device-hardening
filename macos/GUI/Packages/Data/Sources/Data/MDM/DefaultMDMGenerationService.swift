import Foundation
import Core
import Domain

/// Calls `main.sh --generate-mdm --mdm-stdout` without elevation, verifies
/// success, then stores and returns the `.mobileconfig` that run produced.
///
/// The generator writes no file: it prints the profile on its stdout between
/// two marker lines, and the app reads it from the pipe it owns. No file
/// exists that another process could swap before it is read, and the run
/// gets an empty environment (PATH only), so variables set with
/// `launchctl setenv` (BASH_ENV) cannot change what the generator prints.
/// The printed profile must parse as a profile of the requested flavor.
public final class DefaultMDMGenerationService: MDMGenerating {
    private let shell: ShellExecuting
    private let scriptLocator: ScriptLocator
    /// Where finished profiles are stored. nil means
    /// `~/Library/Application Support/Opsek Security/mdm_profiles`.
    private let outputDirectory: URL?
    private let logger = AppLogger(category: .general)

    public convenience init(shell: ShellExecuting, scriptLocator: ScriptLocator = ScriptLocator()) {
        self.init(shell: shell, scriptLocator: scriptLocator, outputDirectory: nil)
    }

    init(shell: ShellExecuting, scriptLocator: ScriptLocator, outputDirectory: URL?) {
        self.shell = shell
        self.scriptLocator = scriptLocator
        self.outputDirectory = outputDirectory
    }

    public func generate(profile: MDMProfile) async throws -> MDMGenerationResult {
        // The script only speaks the two preset flavors; custom profiles go
        // through generateCustom, which subsets the paranoid output.
        guard profile != .custom else {
            throw MDMGenerationError.generationFailed(
                message: "Custom profiles are assembled from the paranoid output, not by the script."
            )
        }

        let generated = try await runGenerator(profile: profile)
        let stored = try store(generated.data, named: generated.fileName)

        logger.info("MDM profile generated at \(stored.path)")
        return MDMGenerationResult(
            profile: profile,
            mobileconfigURL: stored,
            generatedAt: generated.startedAt
        )
    }

    public func generateCustom(payloadIdentifierPrefixes: Set<String>) async throws -> MDMGenerationResult {
        guard !payloadIdentifierPrefixes.isEmpty else {
            throw MDMGenerationError.generationFailed(message: "No payloads selected.")
        }

        // The audited generator stays the single source of payload content:
        // produce the full paranoid profile, keep the selected payloads.
        // The intermediate paranoid profile only lives in memory, so only
        // the custom one is stored.
        let paranoid = try await runGenerator(profile: .paranoid)
        let custom = try Self.subsetMobileconfig(paranoid.data, keepingPrefixes: payloadIdentifierPrefixes)

        let stamp = Self.outputStampFormatter.string(from: paranoid.startedAt)
        let stored = try store(custom, named: "macos_hardening_custom_\(stamp).mobileconfig")

        logger.info("Custom MDM profile generated at \(stored.path)")
        return MDMGenerationResult(
            profile: .custom,
            mobileconfigURL: stored,
            generatedAt: paranoid.startedAt
        )
    }

    // MARK: - Generator run

    private struct GeneratedProfile {
        let data: Data
        let fileName: String
        let startedAt: Date
    }

    /// Runs `main.sh --generate-mdm --mdm-stdout` and returns the profile
    /// it printed.
    private func runGenerator(profile: MDMProfile) async throws -> GeneratedProfile {
        guard let mainScript = scriptLocator.locateMainScript() else {
            throw MDMGenerationError.scriptUnavailable
        }

        let startedAt = Date()
        logger.info("Generating MDM profile \(profile.rawValue) via \(mainScript.path)")

        let invocation = ScriptInvocation(
            executable: mainScript,
            arguments: [
                "--generate-mdm",
                "--mdm-profile", profile.rawValue,
                "--mdm-stdout"
            ],
            workingDirectory: mainScript.deletingLastPathComponent(),
            environment: Self.generatorEnvironment,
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

        let data = try Self.extractProfile(stdout: result.stdout, profile: profile)
        let stamp = Self.outputStampFormatter.string(from: startedAt)
        return GeneratedProfile(
            data: data,
            fileName: "macos_hardening_\(profile.rawValue)_\(stamp).mobileconfig",
            startedAt: startedAt
        )
    }

    /// The whole environment of a generator run. A non-empty environment
    /// replaces the app's, so nothing inherited (BASH_ENV, ENV, CDPATH)
    /// reaches the generator's bash.
    static let generatorEnvironment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]

    /// Lines profile_generator.sh prints around the profile in --mdm-stdout mode.
    static let beginMarker = "-----BEGIN OPSEK MOBILECONFIG-----"
    static let endMarker = "-----END OPSEK MOBILECONFIG-----"

    /// Takes the profile from between the marker lines. Each marker must
    /// appear exactly once, in order, and the text between them must parse
    /// as a configuration profile of the requested flavor. Anything else
    /// means the output is not what the generator prints, and nothing is
    /// presented.
    static func extractProfile(stdout: String, profile: MDMProfile) throws -> Data {
        let lines = stdout.components(separatedBy: "\n")
        let begins = lines.indices.filter { lines[$0] == beginMarker }
        let ends = lines.indices.filter { lines[$0] == endMarker }
        guard !begins.isEmpty || !ends.isEmpty else {
            throw MDMGenerationError.generationFailed(message: "The generator printed no profile.")
        }
        guard begins.count == 1, ends.count == 1, let begin = begins.first, let end = ends.first, begin < end else {
            throw MDMGenerationError.generationFailed(
                message: "The generator output holds more or less than one profile, so it was not used."
            )
        }
        let body = lines[(begin + 1)..<end].joined(separator: "\n") + "\n"
        let data = Data(body.utf8)
        guard isConfigurationProfile(data, flavor: profile) else {
            throw MDMGenerationError.generationFailed(
                message: "The generated profile is not a \(profile.rawValue) configuration profile."
            )
        }
        return data
    }

    /// True when `data` is a Configuration profile whose identifier carries
    /// the generator's `com.security.hardening.<flavor>.` prefix.
    static func isConfigurationProfile(_ data: Data, flavor: MDMProfile) -> Bool {
        guard let parsed = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let root = parsed as? [String: Any],
              root["PayloadType"] as? String == "Configuration",
              root["PayloadContent"] is [[String: Any]],
              let identifier = root["PayloadIdentifier"] as? String else {
            return false
        }
        return identifier.hasPrefix("com.security.hardening.\(flavor.rawValue).")
    }

    // MARK: - Output

    private func store(_ data: Data, named fileName: String) throws -> URL {
        do {
            let directory = try outputDirectory ?? Self.defaultOutputDirectory()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(fileName)
            // Atomic: written beside the target then renamed over it, so a
            // symlink planted at that name is replaced, not followed.
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw MDMGenerationError.generationFailed(message: "Could not save the profile: \(error.localizedDescription)")
        }
    }

    private static func defaultOutputDirectory() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        .appendingPathComponent("Opsek Security", isDirectory: true)
        .appendingPathComponent("mdm_profiles", isDirectory: true)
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
}
