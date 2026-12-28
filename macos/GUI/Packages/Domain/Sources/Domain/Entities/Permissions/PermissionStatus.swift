import Foundation

public enum PermissionStatus: Sendable, Hashable {
    case granted
    /// The link opens the matching System Settings pane, when one exists.
    case denied(settingsURL: URL?)

    public var isGranted: Bool {
        if case .granted = self { return true }
        return false
    }
}
