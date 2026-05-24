import Foundation
import SwiftUI
import Domain

/// Drives the MDM tab: pick a profile flavor, generate the .mobileconfig,
/// surface the result path with one-click open in System Settings or
/// Finder. Generation does NOT require root.
@MainActor
public final class MDMViewModel: ObservableObject {
    @Published public var selectedProfile: MDMProfile = .recommended
    @Published public private(set) var isGenerating: Bool = false
    @Published public private(set) var lastResult: MDMGenerationResult?
    @Published public private(set) var error: String?

    private let generateProfile: GenerateMDMProfileUseCase

    public init(generateProfile: GenerateMDMProfileUseCase) {
        self.generateProfile = generateProfile
    }

    public func generate() async {
        isGenerating = true
        error = nil
        defer { isGenerating = false }

        do {
            let result = try await generateProfile(profile: selectedProfile)
            lastResult = result
        } catch {
            self.error = error.localizedDescription
        }
    }
}
