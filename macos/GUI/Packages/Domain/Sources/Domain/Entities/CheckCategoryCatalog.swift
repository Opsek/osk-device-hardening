import Foundation

/// Maps a parsed check message to a `ModuleGroup` so audit rows can be grouped
/// into the four dashboard categories (System, Security & Access, Network,
/// Privacy). Rules are evaluated in order; the first substring match wins.
/// Unmatched checks return `nil` and are left out of the per-category
/// breakdown (they still count toward the overall score).
///
/// This mirrors `CheckCriticalityCatalog`: the audit output carries only a
/// free-text message, so category is inferred from that message rather than
/// emitted by the shell script. Keeping the mapping here means the audited
/// script stays untouched.
public enum CheckCategoryCatalog {
    /// Substring to match in the parsed message (level/glyph stripped).
    /// Order matters: specific rules before catch-alls.
    public struct Rule: Sendable {
        public let fragment: String
        public let group: ModuleGroup
        public init(_ fragment: String, _ group: ModuleGroup) {
            self.fragment = fragment
            self.group = group
        }
    }

    public static let rules: [Rule] = [
        // Network: firewall, remote access, sharing, discovery, radios.
        // "remote apple events" and "screen sharing" come before the broader
        // "cis 2.4" family fragment so they are not mis-bucketed.
        Rule("cis 2.7",             .network),  // firewall family
        Rule("firewall",            .network),
        Rule("remote apple events", .network),
        Rule("remote login",        .network),
        Rule("remote management",   .network),
        Rule("screen sharing",      .network),
        Rule("cis 2.4",             .network),  // remote services family
        Rule("ssh",                 .network),
        Rule("internet sharing",    .network),
        Rule("printer sharing",     .network),
        Rule("file sharing",        .network),
        Rule("bonjour",             .network),
        Rule("mdns",                .network),
        Rule("multicast",           .network),
        Rule("airdrop",             .network),
        Rule("airplay",             .network),
        Rule("handoff",             .network),
        Rule("bluetooth",           .network),
        Rule("wi-fi",               .network),
        Rule("wifi",                .network),
        Rule("nfs",                 .network),

        // Security & access: gatekeeper, encryption, sign-in, accounts.
        Rule("filevault",           .security),
        Rule("cis 2.6",             .security),  // FileVault family
        Rule("gatekeeper",          .security),
        Rule("cis 2.8",             .security),  // Gatekeeper family
        Rule("guest account",       .security),
        Rule("guest user",          .security),
        Rule("automatic login",     .security),
        Rule("auto login",          .security),
        Rule("root account",        .security),
        Rule("root user",           .security),
        Rule("fast user switching", .security),
        Rule("password hint",       .security),
        Rule("administrator password", .security),
        Rule("system-wide settings",   .security),

        // Privacy: assistants, browser, telemetry, suggestions, typing
        // layer. Keyboard input rules follow ModuleCatalog, which groups
        // secure_keyboard_settings under privacy.
        Rule("siri",                .privacy),
        Rule("dictation",           .privacy),
        Rule("safari",              .privacy),
        Rule("diagnostic",          .privacy),
        Rule("analytics",           .privacy),
        Rule("telemetry",           .privacy),
        Rule("crash report",        .privacy),
        Rule("personalized ad",     .privacy),
        Rule("spotlight",           .privacy),
        Rule("location",            .privacy),
        Rule("filename extension",  .privacy),
        Rule("file extension",      .privacy),
        Rule("capitalization",      .privacy),
        Rule("spelling",            .privacy),
        Rule("spell",               .privacy),
        Rule("smart quotes",        .privacy),
        Rule("smart dashes",        .privacy),
        Rule("keyboard",            .privacy),

        // System: updates, time, power, kernel, auditing, policy, and the
        // screen saver password (CIS 5.9): its hardening module,
        // configure_screensaver, lives in the System group, and without it
        // the System tile of the board would sit empty on a real Mac (the
        // script's other System-flavored checks are informational only).
        Rule("password on wake",    .system),
        Rule("password after",      .system),
        Rule("require password",    .system),
        Rule("screen lock",         .system),
        Rule("cis 5.9",             .system),
        Rule("keychain",            .system),
        Rule("software update",     .system),
        Rule("auto-update",         .system),
        Rule("automatic update",    .system),
        Rule("network time",        .system),
        Rule("time sync",           .system),
        Rule("ntp",                 .system),
        Rule("hibernate",           .system),
        Rule("sleep image",         .system),
        Rule("kernel",              .system),
        Rule("sysctl",              .system),
        Rule("audit",               .system),  // BSM auditing
        Rule("bsm",                 .system),
        Rule("certificate",         .system),
        Rule("ocsp",                .system),
        Rule("revocation",          .system),
        Rule("password policy",     .system),
        Rule("pwpolicy",            .system),
        Rule("screensaver",         .system),
        Rule("screen saver",        .system),
        Rule("login banner",        .system),
        Rule("login window",        .system),
        Rule("permissions",         .system),
    ]

    /// Returns the category for a check message, or `nil` when no rule matches.
    public static func category(for message: String) -> ModuleGroup? {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.group
        }
        return nil
    }
}
