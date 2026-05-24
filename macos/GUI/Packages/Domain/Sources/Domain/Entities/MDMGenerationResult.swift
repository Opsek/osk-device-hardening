import Foundation

/// Outcome of a successful MDM profile generation.
public struct MDMGenerationResult: Sendable, Equatable {
    public let profile: MDMProfile
    public let mobileconfigURL: URL
    public let generatedAt: Date

    public init(profile: MDMProfile, mobileconfigURL: URL, generatedAt: Date) {
        self.profile = profile
        self.mobileconfigURL = mobileconfigURL
        self.generatedAt = generatedAt
    }
}
