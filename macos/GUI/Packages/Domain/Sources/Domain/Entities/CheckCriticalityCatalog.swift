import Foundation

/// Maps a parsed check message to its criticality. Rules are evaluated in
/// order, and the first substring match wins. Unmatched checks return
/// `.unknown`.
public enum CheckCriticalityCatalog {
    /// Substring to match in the parsed message (level/glyph stripped).
    /// Order matters: specific rules before catch-alls.
    public struct Rule: Sendable {
        public let fragment: String
        public let criticality: CheckCriticality
        public init(_ fragment: String, _ criticality: CheckCriticality) {
            self.fragment = fragment
            self.criticality = criticality
        }
    }

    public static let rules: [Rule] = [
        // Critical: immediate security risk when disabled.
        Rule("cis 2.6.1",  .critical),  // FileVault
        Rule("filevault",  .critical),
        Rule("cis 2.7.1",  .critical),  // Application Firewall
        Rule("cis 2.7",    .critical),  // Firewall family (stealth mode, logging)
        Rule("firewall",   .critical),
        Rule("cis 2.8",    .critical),  // Gatekeeper
        Rule("gatekeeper", .critical),
        Rule("cis 2.4.5",  .critical),  // SSH
        Rule("ssh is",     .critical),

        // Important: security posture controls.
        Rule("cis 2.4",            .important), // remote services family
        Rule("remote login",       .important),
        Rule("screen sharing",     .important),
        Rule("remote apple events",.important),
        Rule("guest account",      .important),
        Rule("automatic login",    .important),
        Rule("screensaver",        .important),
        Rule("screen saver",       .important),
        Rule("screen lock",        .important),
        Rule("software update",    .important),
        Rule("administrator password", .important),
        Rule("system-wide settings",   .important),
        Rule("airdrop",            .important),
        Rule("handoff",            .important),
        Rule("airplay",            .important),
        Rule("bluetooth",          .important),
        Rule("wifi",               .important),
        Rule("wi-fi",              .important),

        // Cosmetic: UI/behavior defaults.
        Rule("spotlight",     .cosmetic),
        Rule("telemetry",     .cosmetic),
        Rule("siri",          .cosmetic),
        Rule("spell",         .cosmetic),
        Rule("auto-cap",      .cosmetic),
        Rule("auto cap",      .cosmetic),
        Rule("capital",       .cosmetic),  // "Automatic capitalization"
        Rule("smart quotes",  .cosmetic),
        Rule("smart dashes",  .cosmetic),
        Rule("dock",          .cosmetic),
        Rule("keyboard",      .cosmetic),
    ]

    public static func criticality(for message: String) -> CheckCriticality {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.criticality
        }
        return .unknown
    }
}
