import Foundation

/// User-facing guidance for resolving a denied permission. Rendered inside
/// `LockedFeatureSheet` and inline permission banners.
public struct PermissionRemediation: Sendable, Hashable {
    public let title: String
    public let explanation: String
    /// Numbered steps the user should follow. Rendered as an ordered list.
    public let steps: [String]
    /// Deep link to the relevant System Settings pane, when one exists.
    /// Opened via `NSWorkspace.shared.open(_:)` from the UI layer.
    public let openSettingsURL: URL?

    public init(
        title: String,
        explanation: String,
        steps: [String],
        openSettingsURL: URL?
    ) {
        self.title = title
        self.explanation = explanation
        self.steps = steps
        self.openSettingsURL = openSettingsURL
    }
}
