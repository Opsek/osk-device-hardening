import Foundation

/// MDM profile flavor accepted by `main.sh --generate-mdm --mdm-profile <X>`.
/// Mirrors the values supported by macos/modules/mdm/profile_generator.sh.
public enum MDMProfile: String, Sendable, Codable, CaseIterable {
    case recommended
    case paranoid

    public var displayName: String {
        switch self {
        case .recommended: return "Recommended"
        case .paranoid: return "Paranoid"
        }
    }

    public var summary: String {
        switch self {
        case .recommended:
            return "Balanced policies suitable for most users: password policy, FileVault, Gatekeeper, firewall, login restrictions."
        case .paranoid:
            return "All Recommended policies plus stricter passwords, AirDrop/Bluetooth restrictions, sharing locks and Safari hardening."
        }
    }
}
