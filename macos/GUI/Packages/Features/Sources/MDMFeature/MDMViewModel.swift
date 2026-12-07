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
/// The payloads always come from the audited shell generator. A preset
/// selection maps directly to one of its two flavors. The app builds a
/// custom selection by keeping the chosen payloads of the generated Strict
/// profile, so custom payloads carry the Strict values.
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
        case .recommended: return "io.opsek.hardening.recommended"
        case .strict: return "io.opsek.hardening.strict"
        case .custom: return "io.opsek.hardening.custom"
        }
    }

    /// Generation works in all three modes. Only a running generation or an
    /// empty selection blocks it.
    public var canGenerate: Bool {
        !isGenerating && !selectedPayloadIDs.isEmpty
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
        guard canGenerate else { return }
        isGenerating = true
        error = nil
        defer { isGenerating = false }

        do {
            let result: MDMGenerationResult
            switch mode {
            case .recommended:
                result = try await generateProfile(profile: .recommended)
            case .strict:
                result = try await generateProfile(profile: .paranoid)
            case .custom:
                result = try await generateProfile(
                    customPayloadIdentifierPrefixes: selectedIdentifierPrefixes
                )
            }
            lastResult = result
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Private

    /// Identifier prefixes of every selected payload. Two catalog rows fan
    /// out to two shell payloads each, so 13 rows cover the Strict
    /// profile's 15 payload dictionaries.
    private var selectedIdentifierPrefixes: Set<String> {
        Set(
            MDMPayloadCatalog.all
                .filter { selectedPayloadIDs.contains($0.id) }
                .flatMap(\.identifierPrefixes)
        )
    }

    /// Every selection change invalidates the previous generation result:
    /// the file on disk no longer reflects what the screen shows.
    private func setSelection(_ ids: Set<String>) {
        guard ids != selectedPayloadIDs else { return }
        selectedPayloadIDs = ids
        lastResult = nil
    }
}
