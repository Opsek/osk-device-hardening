import Foundation

/// Generates an MDM .mobileconfig for the given preset flavor, or a custom
/// one carrying only the payloads matched by identifier prefixes.
public struct GenerateMDMProfileUseCase: Sendable {
    private let generator: MDMGenerating

    public init(generator: MDMGenerating) {
        self.generator = generator
    }

    public func callAsFunction(profile: MDMProfile) async throws -> MDMGenerationResult {
        try await generator.generate(profile: profile)
    }

    public func callAsFunction(
        customPayloadIdentifierPrefixes: Set<String>,
        recommendedPrefixes: Set<String>
    ) async throws -> MDMGenerationResult {
        try await generator.generateCustom(
            payloadIdentifierPrefixes: customPayloadIdentifierPrefixes,
            recommendedPrefixes: recommendedPrefixes
        )
    }
}
