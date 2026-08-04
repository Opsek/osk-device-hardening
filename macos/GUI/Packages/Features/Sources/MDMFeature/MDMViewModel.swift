import Foundation
import SwiftUI
import Domain

/// Which preset the current payload selection corresponds to.
public enum MDMSelectionMode: Equatable, Sendable {
    case recommended
    case strict
    case custom
}

/// Drives the MDM tab: payload-level selection with Recommended and Strict
/// presets, .mobileconfig generation, and the result path with one-click
/// open in System Settings or Finder. Generation does NOT require root.
///
/// The .mobileconfig is produced by the audited shell generator, which only
/// speaks the two profile flavors. Preset selections map onto those flavors;
/// custom selections cannot generate yet.
@MainActor
public final class MDMViewModel: ObservableObject {
    @Published public private(set) var selectedPayloadIDs: Set<String> = MDMPayloadCatalog.recommendedIDs
    @Published public private(set) var isGenerating: Bool = false
    @Published public private(set) var lastResult: MDMGenerationResult?
    @Published public private(set) var error: String?

    private let generateProfile: GenerateMDMProfileUseCase

    public init(generateProfile: GenerateMDMProfileUseCase) {
        self.generateProfile = generateProfile
    }

    /// Preset the current selection matches, derived rather than stored so
    /// toggling payloads in and out lands in custom mode automatically.
    public var mode: MDMSelectionMode {
        if selectedPayloadIDs == MDMPayloadCatalog.recommendedIDs { return .recommended }
        if selectedPayloadIDs == MDMPayloadCatalog.allIDs { return .strict }
        return .custom
    }

    /// Reverse-DNS identifier shown on the manifest card header.
    public var bundleID: String {
        switch mode {
        case .recommended: return "com.opsek.recommended"
        case .strict: return "com.opsek.strict"
        case .custom: return "com.opsek.custom"
        }
    }

    /// Generate is available for the two preset selections only: busy runs,
    /// empty selections and custom selections cannot generate.
    public var canGenerate: Bool {
        !isGenerating && !selectedPayloadIDs.isEmpty && scriptProfile != nil
    }

    // MARK: - Selection

    public func selectRecommended() {
        setSelection(MDMPayloadCatalog.recommendedIDs)
    }

    public func selectStrict() {
        setSelection(MDMPayloadCatalog.allIDs)
    }

    public func togglePayload(_ id: String) {
        var next = selectedPayloadIDs
        if next.contains(id) {
            next.remove(id)
        } else {
            next.insert(id)
        }
        setSelection(next)
    }

    // MARK: - Generation

    public func generate() async {
        guard !isGenerating, !selectedPayloadIDs.isEmpty, let profile = scriptProfile else { return }
        isGenerating = true
        error = nil
        defer { isGenerating = false }

        do {
            let result = try await generateProfile(profile: profile)
            lastResult = result
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Private

    /// Script profile flavor equivalent to the current selection, nil in
    /// custom mode because the shell generator has no matching flavor.
    private var scriptProfile: MDMProfile? {
        switch mode {
        case .recommended: return .recommended
        case .strict: return .paranoid
        case .custom: return nil
        }
    }

    /// Every selection change invalidates the previous generation result:
    /// the file on disk no longer reflects what the screen shows.
    private func setSelection(_ ids: Set<String>) {
        guard ids != selectedPayloadIDs else { return }
        selectedPayloadIDs = ids
        lastResult = nil
    }
}
