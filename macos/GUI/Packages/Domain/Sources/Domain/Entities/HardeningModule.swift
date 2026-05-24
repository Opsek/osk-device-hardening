import Foundation

/// A single hardening function from the macOS script tree, surfaced as a
/// toggle on the Modules tab. The `id` matches the bash function name
/// declared in macos/config/profiles.conf so the wrapper generator can
/// invoke the right symbol after sourcing the module files.
public struct HardeningModule: Sendable, Equatable, Hashable, Identifiable {
    /// Bash function name — also the stable identifier across runs.
    public let id: String
    public let group: ModuleGroup
    /// Sentence-case label shown in the UI.
    public let displayName: String
    /// One-line description of what the module does.
    public let summary: String
    /// Whether this module is part of the Recommended profile.
    public let inRecommended: Bool
    /// Whether this module is part of the Paranoid profile.
    public let inParanoid: Bool
    /// Modules that should be enabled together because the underlying script
    /// depends on them. Empty for standalone modules. Only the catalog
    /// resolves these; the user never sees them directly.
    public let relatedModuleIDs: [String]

    public init(
        id: String,
        group: ModuleGroup,
        displayName: String,
        summary: String,
        inRecommended: Bool,
        inParanoid: Bool,
        relatedModuleIDs: [String] = []
    ) {
        self.id = id
        self.group = group
        self.displayName = displayName
        self.summary = summary
        self.inRecommended = inRecommended
        self.inParanoid = inParanoid
        self.relatedModuleIDs = relatedModuleIDs
    }
}
