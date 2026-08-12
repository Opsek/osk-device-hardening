import Foundation

/// MDM profile flavor. `recommended` and `paranoid` are the two flavors
/// accepted by `main.sh --generate-mdm --mdm-profile <X>` (mirroring
/// macos/modules/mdm/profile_generator.sh). `custom` never reaches the
/// script: the app assembles it by subsetting the generated paranoid
/// profile, so the audited generator stays the single source of payloads.
public enum MDMProfile: String, Sendable, Codable, CaseIterable {
    case recommended
    case paranoid
    case custom

    public var displayName: String {
        switch self {
        case .recommended: return "Recommended"
        case .paranoid: return "Paranoid"
        case .custom: return "Custom"
        }
    }

    public var summary: String {
        switch self {
        case .recommended:
            return "Balanced policies suitable for most users: password policy, FileVault, Gatekeeper, firewall, login restrictions."
        case .paranoid:
            return "All Recommended policies plus stricter passwords, AirDrop/Bluetooth restrictions, sharing locks and Safari hardening."
        case .custom:
            return "A hand-picked subset of the Paranoid payloads, assembled by the app from the shell generator's output."
        }
    }
}
