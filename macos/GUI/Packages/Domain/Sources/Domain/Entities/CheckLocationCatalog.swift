import Foundation

/// Maps a parsed check message to the place where the setting lives (a
/// System Settings path for most, a daemon or policy name otherwise).
/// Shown in the results table's Location column. Mirrors
/// `CheckCriticalityCatalog`: ordered rules, case-insensitive fragment
/// match, first match wins, specific rules before catch-alls.
public enum CheckLocationCatalog {
    public struct Rule: Sendable {
        public let fragment: String
        public let location: String
        public init(_ fragment: String, _ location: String) {
            self.fragment = fragment
            self.location = location
        }
    }

    public static let rules: [Rule] = [
        Rule("filevault",           "Privacy & Security › FileVault"),
        Rule("cis 2.6.1",           "Privacy & Security › FileVault"),
        Rule("stealth",             "Network › Firewall"),
        Rule("firewall",            "Network › Firewall"),
        Rule("gatekeeper",          "Privacy & Security › Security"),
        Rule("cis 2.8",             "Privacy & Security › Security"),
        Rule("software update",     "General › Software Update"),
        Rule("auto-update",         "General › Software Update"),
        Rule("cis 1.1",             "General › Software Update"),
        Rule("network time",        "General › Date & Time"),
        Rule("time sync",           "General › Date & Time"),
        Rule("ntp",                 "General › Date & Time"),
        Rule("password policy",     "Users & Groups"),
        Rule("pwpolicy",            "Users & Groups"),
        Rule("password on wake",    "Lock Screen"),
        Rule("password after sleep", "Lock Screen"),
        Rule("screen lock",         "Lock Screen"),
        Rule("cis 5.9",             "Lock Screen"),
        Rule("screensaver",         "Lock Screen"),
        Rule("screen saver",        "Lock Screen"),
        Rule("login banner",        "Lock Screen"),
        Rule("login message",       "Lock Screen"),
        Rule("login window",        "Lock Screen"),
        Rule("guest",               "Users & Groups › Guest User"),
        Rule("automatic login",     "Users & Groups"),
        Rule("root account",        "Users & Groups"),
        Rule("password hint",       "Users & Groups"),
        Rule("fast user switching", "Control Center"),
        Rule("home folder",         "Users & Groups"),
        Rule("remote login",        "General › Sharing › Remote Login"),
        Rule("ssh",                 "General › Sharing › Remote Login"),
        Rule("cis 2.4.5",           "General › Sharing › Remote Login"),
        Rule("screen sharing",      "General › Sharing › Screen Sharing"),
        Rule("cis 2.4.3",           "General › Sharing › Screen Sharing"),
        Rule("remote management",   "General › Sharing › Remote Management"),
        Rule("remote apple events", "General › Sharing"),
        Rule("internet sharing",    "General › Sharing"),
        Rule("printer sharing",     "General › Sharing › Printer Sharing"),
        Rule("file sharing",        "General › Sharing › File Sharing"),
        Rule("smb",                 "General › Sharing › File Sharing"),
        Rule("bonjour",             "mDNSResponder daemon"),
        Rule("multicast",           "mDNSResponder daemon"),
        Rule("hibernate",           "pmset · power management"),
        Rule("power management",    "pmset · power management"),
        Rule("wake on lan",         "pmset · power management"),
        Rule("wake-on-lan",         "pmset · power management"),
        Rule("certificate",         "Keychain trust policy"),
        Rule("ocsp",                "Keychain trust policy"),
        Rule("keychain",            "Keychain Access"),
        Rule("sudo",                "sudoers policy"),
        Rule("administrator password", "Privacy & Security"),
        Rule("system-wide settings",   "Privacy & Security"),
        Rule("kernel",              "sysctl · kernel"),
        Rule("sysctl",              "sysctl · kernel"),
        Rule("audit",               "auditd · BSM"),
        Rule("logging",             "auditd · BSM"),
        Rule("siri",                "Apple Intelligence & Siri"),
        Rule("dictation",           "Apple Intelligence & Siri"),
        Rule("safe download",       "Safari › Security"),
        Rule("safe files",          "Safari › Security"),
        Rule("safari",              "Safari › Security"),
        Rule("filename extension",  "Finder › Settings"),
        Rule("file extension",      "Finder › Settings"),
        Rule("diagnostic",          "Privacy & Security › Analytics"),
        Rule("analytics",           "Privacy & Security › Analytics"),
        Rule("telemetry",           "Privacy & Security › Analytics"),
        Rule("crash report",        "Privacy & Security › Analytics"),
        Rule("location",            "Privacy & Security › Location Services"),
        Rule("spotlight",           "Spotlight"),
        Rule("bluetooth",           "Bluetooth"),
        Rule("wi-fi",               "Wi-Fi"),
        Rule("wifi",                "Wi-Fi"),
        Rule("airdrop",             "General › AirDrop & Handoff"),
        Rule("handoff",             "General › AirDrop & Handoff"),
        Rule("airplay",             "General › AirDrop & Handoff"),
        Rule("ipv6",                "Network"),
        Rule("nfs",                 "Network"),
        Rule("http",                "Network"),
        Rule("daemon",              "launchd services"),
        Rule("spell",               "Keyboard"),
        Rule("capital",             "Keyboard"),
        Rule("smart quote",         "Keyboard"),
        Rule("smart dash",          "Keyboard"),
        Rule("keyboard",            "Keyboard"),
        Rule("privacy",             "Privacy & Security"),
    ]

    /// The location for a check message, or nil when no rule matches.
    public static func location(for message: String) -> String? {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.location
        }
        return nil
    }
}
