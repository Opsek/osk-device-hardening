import Foundation
import Localization

/// Catalog of the payloads the generated profiles carry, with the Apple
/// payload type each one rides on. Mirrors modules/mdm/policies.sh; the
/// screen documents and selects profile contents without parsing the
/// plist. The Recommended flavor carries every payload that is not
/// strictOnly; the Strict flavor carries all of them.
///
/// `identifierPrefixes` are the stable `io.opsek.hardening.*.` prefixes each
/// policy function stamps on its `PayloadIdentifier` (the trailing part is
/// a per-run UUID). Custom generation keeps the payloads matching the
/// selected rows' prefixes. Two rows fan out to two shell payloads each
/// ("Guest + auto-login off" and the AirDrop row), so the 13 rows cover
/// the paranoid profile's 15 payload dictionaries.
///
/// There is no Remote Login (SSH) row: Apple has no configuration profile
/// payload for sshd, so policies.sh does not emit one (SSH stays a
/// Modules-tab control). The firewall row is on in every flavor, but only
/// the paranoid payload, which Custom profiles are cut from, sets stealth.
enum MDMPayloadCatalog {
    struct Payload: Identifiable, Hashable {
        let name: String
        let payloadType: String
        let strictOnly: Bool
        let identifierPrefixes: [String]
        var id: String { name }

        /// Display name for the UI. Stable English `name` remains the selection id.
        var localizedName: LocalizedStringResource {
            switch name {
            case "Password policy": return L.MDM.Payload.passwordPolicy
            case "Screen lock": return L.MDM.Payload.screenLock
            case "FileVault lock-in": return L.MDM.Payload.fileVault
            case "Firewall + stealth mode": return L.MDM.Payload.firewall
            case "Gatekeeper, strict": return L.MDM.Payload.gatekeeper
            case "Automatic security updates": return L.MDM.Payload.updates
            case "Guest + auto-login off": return L.MDM.Payload.guestAutoLogin
            case "DNS over HTTPS": return L.MDM.Payload.dns
            case "AirDrop, Siri + Handoff off": return L.MDM.Payload.airdrop
            case "Diagnostics + Spotlight telemetry off": return L.MDM.Payload.diagnostics
            case "Bluetooth modification lock": return L.MDM.Payload.bluetooth
            case "Screen sharing + remote events off": return L.MDM.Payload.screenSharing
            case "Safari hardening": return L.MDM.Payload.safari
            default: return LocalizedStringResource(stringLiteral: name)
            }
        }
    }

    static let all: [Payload] = [
        .init(name: "Password policy", payloadType: "com.apple.mobiledevice.passwordpolicy", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.password."]),
        .init(name: "Screen lock", payloadType: "com.apple.screensaver", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.screensaver."]),
        .init(name: "FileVault lock-in", payloadType: "com.apple.MCX", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.filevault."]),
        .init(name: "Firewall + stealth mode", payloadType: "com.apple.security.firewall", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.firewall."]),
        .init(name: "Gatekeeper, strict", payloadType: "com.apple.systempolicy.control", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.gatekeeper."]),
        .init(name: "Automatic security updates", payloadType: "com.apple.SoftwareUpdate", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.updates."]),
        .init(name: "Guest + auto-login off", payloadType: "com.apple.loginwindow", strictOnly: false,
              identifierPrefixes: ["io.opsek.hardening.login.", "io.opsek.hardening.autologin."]),
        .init(name: "DNS over HTTPS", payloadType: "com.apple.dnsSettings.managed", strictOnly: true,
              identifierPrefixes: ["io.opsek.hardening.dns."]),
        .init(name: "AirDrop, Siri + Handoff off", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["io.opsek.hardening.restrictions.", "io.opsek.hardening.sharing."]),
        .init(name: "Diagnostics + Spotlight telemetry off", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["io.opsek.hardening.privacy."]),
        .init(name: "Bluetooth modification lock", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["io.opsek.hardening.bluetooth."]),
        .init(name: "Screen sharing + remote events off", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["io.opsek.hardening.remote."]),
        .init(name: "Safari hardening", payloadType: "com.apple.Safari", strictOnly: true,
              identifierPrefixes: ["io.opsek.hardening.safari."])
    ]

    /// IDs of the payloads the Recommended flavor carries.
    static let recommendedIDs: Set<String> = Set(all.filter { !$0.strictOnly }.map(\.id))

    /// IDs of every payload; the Strict flavor carries all of them.
    static let allIDs: Set<String> = Set(all.map(\.id))
}
