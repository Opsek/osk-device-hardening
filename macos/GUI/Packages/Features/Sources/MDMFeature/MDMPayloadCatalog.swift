import Foundation
import Localization

/// Catalog of the payloads the generated profiles carry, with the Apple
/// payload type of each one. It mirrors `modules/mdm/policies.sh`, so the
/// screen can show and select profile contents without parsing the plist.
/// The Recommended flavor carries the shared policies, except for the
/// separate Strict automatic login restriction.
/// The Strict flavor carries all of them.
///
/// `identifierPrefixes` are the stable `io.opsek.hardening.*.` prefixes that
/// each policy function stamps on its `PayloadIdentifier`. The rest of the
/// identifier is a per-run UUID. Custom generation keeps the payloads that
/// match the prefixes of the selected rows. Two rows map to two shell
/// payloads each ("Guest + auto-login off" and the AirDrop row), so the 13
/// rows cover the 15 payload dictionaries of the paranoid profile.
///
/// There is no Remote Login (SSH) row. Apple has no configuration profile
/// payload for sshd, so `policies.sh` does not emit one. SSH stays a control
/// on the Modules tab.
enum MDMPayloadCatalog {
    struct Payload: Identifiable, Hashable {
        let name: String
        let payloadType: String
        let strictOnly: Bool
        let identifierPrefixes: [String]
        var id: String { name }

        func prefixes(strictBase: Bool) -> [String] {
            strictBase ? identifierPrefixes : identifierPrefixes.filter { $0 != "io.opsek.hardening.autologin." }
        }

        /// Display name for the UI. Stable English `name` remains the selection id.
        func localizedName(strictBase: Bool) -> LocalizedStringResource {
            switch name {
            case "Password policy": return L.MDM.Payload.passwordPolicy
            case "Screen lock": return L.MDM.Payload.screenLock
            case "FileVault lock-in": return L.MDM.Payload.fileVault
            case "Firewall + stealth mode": return L.MDM.Payload.firewall
            case "Gatekeeper": return L.MDM.Payload.gatekeeper
            case "Automatic security updates": return L.MDM.Payload.updates
            case "Guest + auto-login off": return strictBase ? L.MDM.Payload.guestAutoLogin : L.MDM.guestTitle
            case "DNS over HTTPS": return L.MDM.Payload.dns
            case "AirDrop, Siri + Handoff off": return L.MDM.sharingTitle
            case "Diagnostics + Spotlight telemetry off": return L.MDM.Payload.diagnostics
            case "Bluetooth modification lock": return L.MDM.Payload.bluetooth
            case "Screen sharing + remote events off": return L.MDM.Payload.screenSharing
            case "Safari hardening": return L.MDM.Payload.safari
            default: return LocalizedStringResource(stringLiteral: name)
            }
        }

        func detail(strictBase: Bool) -> LocalizedStringResource {
            switch name {
            case "Password policy": return strictBase ? L.MDM.strictPasswordDetail : L.MDM.passwordDetail
            case "Screen lock": return strictBase ? L.MDM.strictLockDetail : L.MDM.lockDetail
            case "FileVault lock-in": return L.MDM.fileVaultDetail
            case "Firewall + stealth mode": return L.MDM.firewallDetail
            case "Gatekeeper": return L.MDM.gatekeeperDetail
            case "Automatic security updates": return L.MDM.updatesDetail
            case "Guest + auto-login off": return strictBase ? L.MDM.strictGuestDetail : L.MDM.guestDetail
            case "DNS over HTTPS": return L.MDM.dnsDetail
            case "AirDrop, Siri + Handoff off": return L.MDM.sharingDetail
            case "Diagnostics + Spotlight telemetry off": return L.MDM.privacyDetail
            case "Bluetooth modification lock": return L.MDM.bluetoothDetail
            case "Screen sharing + remote events off": return L.MDM.remoteDetail
            case "Safari hardening": return L.MDM.safariDetail
            default: return localizedName(strictBase: strictBase)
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
        .init(name: "Gatekeeper", payloadType: "com.apple.systempolicy.control", strictOnly: false,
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

    static let recommendedIDs: Set<String> = Set(all.filter { !$0.strictOnly }.map(\.id))

    static let recommendedPrefixes = Set(all.filter { !$0.strictOnly }.flatMap { $0.prefixes(strictBase: false) })
    static let strictPayloadCount = all.flatMap(\.identifierPrefixes).count

    /// The Strict flavor carries every payload.
    static let allIDs: Set<String> = Set(all.map(\.id))
}
