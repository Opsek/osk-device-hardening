import Foundation

/// Generates an MDM .mobileconfig for the given profile flavor.
public struct GenerateMDMProfileUseCase: Sendable {
    private let generator: MDMGenerating

    public init(generator: MDMGenerating) {
        self.generator = generator
    }

    public func callAsFunction(profile: MDMProfile) async throws -> MDMGenerationResult {
        try await generator.generate(profile: profile)
    }
}
