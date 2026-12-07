import Foundation

/// Invokes `main.sh --generate-mdm` and resolves the resulting
/// `.mobileconfig` file. Implementations live in the Data layer.
public protocol MDMGenerating: Sendable {
    /// Generates a new MDM profile of the given preset flavor and returns
    /// the location of the freshly produced .mobileconfig. Does NOT install
    /// the profile. The user installs it in System Settings.
    func generate(profile: MDMProfile) async throws -> MDMGenerationResult

    /// Generates a custom .mobileconfig carrying only the payloads whose
    /// `PayloadIdentifier` starts with one of the given prefixes. The
    /// payloads still come from the paranoid output of the audited shell
    /// generator. The app only selects a subset and never authors policies.
    func generateCustom(payloadIdentifierPrefixes: Set<String>) async throws -> MDMGenerationResult
}

public enum MDMGenerationError: Error, Sendable, LocalizedError {
    case scriptUnavailable
    case generationFailed(message: String)
    /// The script ran but no `.mobileconfig` was found in mdm_profiles/.
    case outputMissing(expectedDirectory: URL)

    public var errorDescription: String? {
        switch self {
        case .scriptUnavailable:
            return "The hardening script could not be located inside the app bundle. Try reinstalling from the .dmg."
        case .generationFailed(let message):
            return "MDM generation failed: \(message)"
        case .outputMissing(let dir):
            return "The script reported success but no .mobileconfig was found in \(dir.path)."
        }
    }
}
