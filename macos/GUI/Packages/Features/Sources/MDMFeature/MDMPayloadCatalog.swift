import Foundation

/// Catalog of the payloads the generated profiles carry, with the Apple
/// payload type each one rides on. Mirrors modules/mdm/policies.sh; the
/// screen documents and selects profile contents without parsing the
/// plist. The Recommended flavor carries every payload that is not
/// strictOnly; the Strict flavor carries all of them.
///
/// `identifierPrefixes` are the stable `com.security.*.` prefixes each
/// policy function stamps on its `PayloadIdentifier` (the trailing part is
/// a per-run UUID). Custom generation keeps the payloads matching the
/// selected rows' prefixes. Two rows fan out to two shell payloads each
/// ("Guest + auto-login off" and the AirDrop row), so the 14 rows cover
/// the paranoid profile's 16 payload dictionaries.
enum MDMPayloadCatalog {
    struct Payload: Identifiable, Hashable {
        let name: String
        let payloadType: String
        let strictOnly: Bool
        let identifierPrefixes: [String]
        var id: String { name }
    }

    static let all: [Payload] = [
        .init(name: "Password policy", payloadType: "com.apple.mobiledevice.passwordpolicy", strictOnly: false,
              identifierPrefixes: ["com.security.password."]),
        .init(name: "Screen lock", payloadType: "com.apple.screensaver", strictOnly: false,
              identifierPrefixes: ["com.security.screensaver."]),
        .init(name: "FileVault lock-in", payloadType: "com.apple.MCX", strictOnly: false,
              identifierPrefixes: ["com.security.hardening.filevault."]),
        .init(name: "Firewall + stealth mode", payloadType: "com.apple.security.firewall", strictOnly: false,
              identifierPrefixes: ["com.security.firewall."]),
        .init(name: "Gatekeeper, strict", payloadType: "com.apple.systempolicy.control", strictOnly: false,
              identifierPrefixes: ["com.security.gatekeeper."]),
        .init(name: "Automatic security updates", payloadType: "com.apple.SoftwareUpdate", strictOnly: false,
              identifierPrefixes: ["com.security.updates."]),
        .init(name: "Guest + auto-login off", payloadType: "com.apple.loginwindow", strictOnly: false,
              identifierPrefixes: ["com.security.login.", "com.security.autologin."]),
        .init(name: "Remote Login (SSH) off", payloadType: "com.apple.sshd", strictOnly: false,
              identifierPrefixes: ["com.security.ssh."]),
        .init(name: "DNS over HTTPS", payloadType: "com.apple.dnsSettings.managed", strictOnly: true,
              identifierPrefixes: ["com.security.dns."]),
        .init(name: "AirDrop, Siri + Handoff off", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["com.security.restrictions.", "com.security.sharing."]),
        .init(name: "Diagnostics + Spotlight telemetry off", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["com.security.privacy."]),
        .init(name: "Bluetooth modification lock", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["com.security.bluetooth."]),
        .init(name: "Screen sharing + remote events off", payloadType: "com.apple.applicationaccess", strictOnly: true,
              identifierPrefixes: ["com.security.remote."]),
        .init(name: "Safari hardening", payloadType: "com.apple.Safari", strictOnly: true,
              identifierPrefixes: ["com.security.safari."])
    ]

    /// IDs of the payloads the Recommended flavor carries.
    static let recommendedIDs: Set<String> = Set(all.filter { !$0.strictOnly }.map(\.id))

    /// IDs of every payload; the Strict flavor carries all of them.
    static let allIDs: Set<String> = Set(all.map(\.id))
}
