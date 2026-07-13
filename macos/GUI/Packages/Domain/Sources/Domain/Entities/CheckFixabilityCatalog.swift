import Foundation

/// Maps a parsed check message to whether Recommended and/or Paranoid can
/// auto-apply it. Used by the Dashboard to disable Apply when a profile has no
/// remaining fixes. Mirrors `CheckCriticalityCatalog`: ordered rules,
/// case-insensitive, first match wins. Manual-only controls must be `.manual`.
public enum CheckFixabilityCatalog {
    public struct Fixability: Sendable, Equatable {
        public let recommended: Bool
        public let paranoid: Bool
        public init(recommended: Bool, paranoid: Bool) {
            self.recommended = recommended
            self.paranoid = paranoid
        }
        /// No profile can fix it (manual System Settings step).
        public static let manual = Fixability(recommended: false, paranoid: false)
        /// Only the Paranoid profile addresses it.
        public static let paranoidOnly = Fixability(recommended: false, paranoid: true)
        /// Both profiles address it.
        public static let both = Fixability(recommended: true, paranoid: true)
    }

    struct Rule {
        let fragment: String
        let fixability: Fixability
        init(_ fragment: String, _ fixability: Fixability) {
            self.fragment = fragment
            self.fixability = fixability
        }
    }

    static let rules: [Rule] = [
        // Cannot be auto-applied by any profile (manual, or informational only).
        Rule("cis 2.6.1", .manual),            // FileVault: deferred, needs reboot + login pw
        Rule("filevault", .manual),
        Rule("cis 5.9",   .manual),            // password on wake: not settable by script
        Rule("screen lock", .manual),
        Rule("cis 1.1",   .manual),            // software updates: informational, not scored
        Rule("software update", .manual),

        // Paranoid profile only.
        Rule("cis 2.4.5", .paranoidOnly),      // SSH / Remote Login
        Rule("ssh",       .paranoidOnly),
        Rule("cis 2.4.3", .paranoidOnly),      // Screen Sharing
        Rule("screen sharing", .paranoidOnly),
        Rule("remote management", .paranoidOnly),
        Rule("cis 5.11",  .paranoidOnly),      // admin required for system-wide settings
        Rule("administrator password", .paranoidOnly),
        Rule("system-wide settings", .paranoidOnly),
        Rule("bluetooth", .paranoidOnly),
        Rule("wi-fi",     .paranoidOnly),
        Rule("wifi",      .paranoidOnly),
        Rule("airdrop",   .paranoidOnly),
        Rule("handoff",   .paranoidOnly),
        Rule("airplay",   .paranoidOnly),
        Rule("spell",     .paranoidOnly),
        Rule("capital",   .paranoidOnly),
        Rule("auto cap",  .paranoidOnly),
    ]

    public static func fixability(for message: String) -> Fixability {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.fixability
        }
        // Default to applicable: re-applying is idempotent, so enabling Apply is safer
        // than incorrectly disabling it.
        return .both
    }
}
