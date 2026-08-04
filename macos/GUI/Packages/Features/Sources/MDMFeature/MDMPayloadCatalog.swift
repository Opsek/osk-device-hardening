import Foundation

/// Catalog of the payloads the generated profiles carry, with the Apple
/// payload type each one rides on. Mirrors modules/mdm/policies.sh; purely
/// informational so the screen can document and select profile contents
/// without parsing the plist. The Recommended flavor carries every payload
/// that is not strictOnly; the Strict flavor carries all of them.
enum MDMPayloadCatalog {
    struct Payload: Identifiable, Hashable {
        let name: String
        let payloadType: String
        let strictOnly: Bool
        var id: String { name }
    }

    static let all: [Payload] = [
        .init(name: "Password policy", payloadType: "com.apple.mobiledevice.passwordpolicy", strictOnly: false),
        .init(name: "Screen lock", payloadType: "com.apple.screensaver", strictOnly: false),
        .init(name: "FileVault lock-in", payloadType: "com.apple.MCX", strictOnly: false),
        .init(name: "Firewall + stealth mode", payloadType: "com.apple.security.firewall", strictOnly: false),
        .init(name: "Gatekeeper, strict", payloadType: "com.apple.systempolicy.control", strictOnly: false),
        .init(name: "Automatic security updates", payloadType: "com.apple.SoftwareUpdate", strictOnly: false),
        .init(name: "Guest + auto-login off", payloadType: "com.apple.loginwindow", strictOnly: false),
        .init(name: "Remote Login (SSH) off", payloadType: "com.apple.sshd", strictOnly: false),
        .init(name: "DNS over HTTPS", payloadType: "com.apple.dnsSettings.managed", strictOnly: true),
        .init(name: "AirDrop, Siri + Handoff off", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Diagnostics + Spotlight telemetry off", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Bluetooth modification lock", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Screen sharing + remote events off", payloadType: "com.apple.applicationaccess", strictOnly: true),
        .init(name: "Safari hardening", payloadType: "com.apple.Safari", strictOnly: true)
    ]

    /// IDs of the payloads the Recommended flavor carries.
    static let recommendedIDs: Set<String> = Set(all.filter { !$0.strictOnly }.map(\.id))

    /// IDs of every payload; the Strict flavor carries all of them.
    static let allIDs: Set<String> = Set(all.map(\.id))
}
