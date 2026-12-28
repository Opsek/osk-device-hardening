import Foundation

/// Maps a parsed check message to the short, human title the prototype's
/// results table shows ("Enable FileVault", not "CIS 2.6.1 FileVault is
/// enabled"). Mirrors `CheckCriticalityCatalog`: ordered rules,
/// case-insensitive fragment match, first match wins, specific rules before
/// catch-alls. Unmatched messages fall back to the message with any leading
/// CIS reference stripped.
public enum CheckTitleCatalog {
    public struct Rule: Sendable {
        public let fragment: String
        public let title: String
        public init(_ fragment: String, _ title: String) {
            self.fragment = fragment
            self.title = title
        }
    }

    public static let rules: [Rule] = [
        Rule("filevault",           "Enable FileVault"),
        Rule("stealth",             "Firewall stealth mode"),
        Rule("block all incoming",  "Firewall block all incoming"),
        Rule("blocks all incoming", "Firewall block all incoming"),
        Rule("firewall",            "Enable Application Firewall"),
        Rule("gatekeeper",          "Enable Gatekeeper"),
        Rule("cis 1.1 -",           "Pending software updates"),
        Rule("software update",     "Pending software updates"),
        Rule("auto-update",         "Auto-update macOS & apps"),
        Rule("network time",        "Network time sync"),
        Rule("time sync",           "Network time sync"),
        Rule("ntp",                 "Network time sync"),
        Rule("password policy",     "Password policy"),
        Rule("pwpolicy",            "Password policy"),
        Rule("password on wake",    "Password on wake"),
        Rule("password after sleep", "Password on wake"),
        Rule("screen lock",         "Password on wake"),
        Rule("cis 5.9",             "Password on wake"),
        Rule("screensaver",         "Configure screen saver"),
        Rule("screen saver",        "Configure screen saver"),
        Rule("login banner",        "Login banner"),
        Rule("login message",       "Login banner"),
        Rule("login window",        "Login window style"),
        Rule("shared folder",       "No Guest shared folders"),
        Rule("guest",               "Disable Guest account"),
        Rule("automatic login",     "Disable automatic login"),
        Rule("root account",        "Disable root account"),
        Rule("password hint",       "Hide password hints"),
        Rule("fast user switching", "Disable fast user switching"),
        Rule("home folder",         "Tighten home folder ACLs"),
        Rule("remote login",        "Disable Remote Login (SSH)"),
        Rule("ssh",                 "Disable Remote Login (SSH)"),
        Rule("cis 2.4.5",           "Disable Remote Login (SSH)"),
        Rule("screen sharing",      "Disable Screen Sharing"),
        Rule("cis 2.4.3",           "Disable Screen Sharing"),
        Rule("remote management",   "Disable Remote Management"),
        Rule("remote apple events", "Disable Remote Apple Events"),
        Rule("internet sharing",    "Disable Internet Sharing"),
        Rule("printer sharing",     "Disable printer sharing"),
        Rule("file sharing",        "Disable File Sharing"),
        Rule("smb",                 "Disable File Sharing"),
        Rule("bonjour",             "Quiet Bonjour"),
        Rule("multicast",           "Quiet Bonjour"),
        Rule("hibernate",           "Secure hibernate mode"),
        Rule("wake on lan",         "Disable Wake-on-LAN"),
        Rule("wake-on-lan",         "Disable Wake-on-LAN"),
        Rule("certificate",         "Strict certificate checking"),
        Rule("ocsp",                "Strict certificate checking"),
        Rule("keychain sleep",      "Lock keychain on sleep"),
        Rule("keychain",            "Auto-lock keychain"),
        Rule("sudo",                "Shorten sudo timeout"),
        Rule("administrator password", "Admin for System Settings"),
        Rule("system-wide settings",   "Admin for System Settings"),
        Rule("kernel",              "Harden kernel parameters"),
        Rule("sysctl",              "Harden kernel parameters"),
        Rule("audit flag",          "Audit flags"),
        Rule("audit retention",     "Audit log retention"),
        Rule("audit log",           "Audit log retention"),
        Rule("auditing",            "Enable security auditing"),
        Rule("auditd",              "Enable security auditing"),
        Rule("siri",                "Disable Siri & dictation"),
        Rule("dictation",           "Disable Siri & dictation"),
        Rule("diagnostic",          "Disable diagnostics reports"),
        Rule("analytics",           "Disable diagnostics reports"),
        Rule("telemetry",           "Disable diagnostics reports"),
        Rule("safe download",       "No auto-open Safari downloads"),
        Rule("safe files",          "No auto-open Safari downloads"),
        Rule("safari",              "Harden Safari"),
        Rule("filename extension",  "Show filename extensions"),
        Rule("file extension",      "Show filename extensions"),
        Rule("location",            "Disable Location Services"),
        Rule("spotlight",           "Disable Spotlight Suggestions"),
        Rule("bluetooth",           "Disable Bluetooth"),
        Rule("wi-fi",               "Wi-Fi (optional)"),
        Rule("wifi",                "Wi-Fi (optional)"),
        Rule("airdrop",             "Disable AirDrop"),
        Rule("airplay",             "Disable AirPlay receiver"),
        Rule("handoff",             "Disable Handoff"),
        Rule("ipv6",                "Disable IPv6 on interfaces"),
        Rule("nfs",                 "Disable NFS server"),
        Rule("http",                "Disable Apache (HTTP)"),
        Rule("apache",              "Disable Apache (HTTP)"),
        Rule("daemon",              "Disable unused daemons"),
        Rule("spell",               "Secure keyboard input"),
        Rule("capital",             "Secure keyboard input"),
        Rule("smart quote",         "Secure keyboard input"),
        Rule("smart dash",          "Secure keyboard input"),
        Rule("keyboard",            "Secure keyboard input"),
    ]

    /// Short display title for a check message. Falls back to the message
    /// with any leading CIS reference ("CIS 2.6.1 - ") stripped.
    public static func title(for message: String) -> String {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.title
        }
        return stripCISPrefix(from: message)
    }

    /// "CIS 2.6.1 - FileVault is enabled" becomes "FileVault is enabled",
    /// and "Opsek - AirPlay receiver is off" loses its prefix the same way.
    static func stripCISPrefix(from message: String) -> String {
        let pattern = #"^(CIS\s+[0-9][0-9.]*|Opsek)\s*[-:·]?\s*"#
        guard let range = message.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else {
            return message
        }
        let stripped = String(message[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        guard let first = stripped.first else { return message }
        return first.uppercased() + stripped.dropFirst()
    }
}
