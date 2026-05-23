import Foundation

public enum PermissionStatus: Sendable, Hashable {
    case granted
    case denied(remediation: PermissionRemediation)

    public var isGranted: Bool {
        if case .granted = self { return true }
        return false
    }
}
