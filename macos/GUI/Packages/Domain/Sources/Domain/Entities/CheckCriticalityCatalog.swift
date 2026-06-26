import Foundation

/// Single source of truth that maps a check message (as parsed from the
/// shell output) to its `CheckCriticality`. Built as an ordered list of
/// substring rules so adding a new check is a one-line append.
///
/// Match is case-insensitive and uses the first rule that fires.
/// Unmatched checks resolve to `.unknown` (weight 1.0), preserving the
/// historical flat-weight scoring behaviour for any check the catalog
/// hasn't been taught about yet.
public enum CheckCriticalityCatalog {
    /// Each rule is a substring fragment that should appear in the parsed
    /// message (after the level / glyph have been stripped). Order matters:
    /// more specific rules first, then catch-alls.
    public struct Rule: Sendable {
        public let fragment: String
        public let criticality: CheckCriticality
        public init(_ fragment: String, _ criticality: CheckCriticality) {
            self.fragment = fragment
            self.criticality = criticality
        }
    }

    public static let rules: [Rule] = [
        // Critical: defenses whose absence is a real, immediate risk.
        Rule("cis 2.6.1",  .critical),  // FileVault
        Rule("filevault",  .critical),
        Rule("cis 2.7.1",  .critical),  // Application Firewall
        Rule("cis 2.7",    .critical),  // Firewall family (stealth mode, logging)
        Rule("firewall",   .critical),
        Rule("cis 2.8",    .critical),  // Gatekeeper
        Rule("gatekeeper", .critical),
        Rule("cis 2.4.5",  .critical),  // SSH
        Rule("ssh is",     .critical),

        // Important: meaningful posture controls.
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
        Rule("lockdown",           .important),

        // Cosmetic: hygiene defaults that do not change the threat model.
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
