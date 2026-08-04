import Foundation

/// Maps a parsed check message to the hardening module that fixes it, so the
/// Dashboard's "Fix N findings" button can pre-select the failing modules on
/// the Modules screen. Mirrors `CheckCriticalityCatalog`: ordered rules,
/// case-insensitive fragment match, first match wins, specific rules before
/// catch-alls. Module ids must exist in `ModuleCatalog`.
public enum CheckModuleCatalog {
    public struct Rule: Sendable {
        public let fragment: String
        public let moduleID: String
        public init(_ fragment: String, _ moduleID: String) {
            self.fragment = fragment
            self.moduleID = moduleID
        }
    }

    public static let rules: [Rule] = [
        Rule("filevault",           "enable_filevault"),
        Rule("cis 2.6.1",           "enable_filevault"),
        Rule("firewall",            "enable_firewall"),
        Rule("cis 2.7",             "enable_firewall"),
        Rule("gatekeeper",          "enable_gatekeeper"),
        Rule("cis 2.8",             "enable_gatekeeper"),
        Rule("remote login",        "disable_remote_login"),
        Rule("ssh",                 "disable_remote_login"),
        Rule("cis 2.4.5",           "disable_remote_login"),
        Rule("screen sharing",      "disable_screen_sharing"),
        Rule("cis 2.4.3",           "disable_screen_sharing"),
        Rule("remote management",   "disable_remote_management"),
        Rule("remote apple events", "disable_remote_apple_events"),
        Rule("internet sharing",    "disable_internet_sharing"),
        Rule("printer sharing",     "disable_printer_sharing"),
        Rule("file sharing",        "disable_file_sharing"),
        Rule("smb",                 "disable_file_sharing"),
        Rule("shared folder",       "disable_guest_shared_folders"),
        Rule("guest",               "disable_guest_account"),
        Rule("automatic login",     "disable_automatic_login"),
        Rule("root account",        "disable_root_account"),
        Rule("password hint",       "disable_password_hints"),
        Rule("password on wake",    "require_password_wake"),
        Rule("password after sleep", "require_password_wake"),
        Rule("screen lock",         "require_password_wake"),
        Rule("cis 5.9",             "require_password_wake"),
        Rule("screensaver",         "configure_screensaver"),
        Rule("screen saver",        "configure_screensaver"),
        Rule("software update",     "update_system"),
        Rule("auto-update",         "update_system"),
        Rule("cis 1.1",             "update_system"),
        Rule("network time",        "configure_time_sync"),
        Rule("time sync",           "configure_time_sync"),
        Rule("ntp",                 "configure_time_sync"),
        Rule("password policy",     "configure_password_policy"),
        Rule("pwpolicy",            "configure_password_policy"),
        Rule("hibernate",           "configure_hibernate_mode"),
        Rule("power management",    "configure_hibernate_mode"),
        Rule("certificate",         "enable_certificate_checking"),
        Rule("ocsp",                "enable_certificate_checking"),
        Rule("login banner",        "set_login_message"),
        Rule("login message",       "set_login_message"),
        Rule("login window",        "configure_login_window_style"),
        Rule("kernel",              "harden_kernel"),
        Rule("sysctl",              "harden_kernel"),
        Rule("audit flag",          "configure_audit_flags"),
        Rule("audit retention",     "configure_audit_retention"),
        Rule("audit log",           "configure_audit_retention"),
        Rule("auditing",            "enable_security_auditing"),
        Rule("auditd",              "enable_security_auditing"),
        Rule("keychain sleep",      "configure_keychain_sleep_lock"),
        Rule("keychain",            "configure_keychain_lock"),
        Rule("sudo",                "configure_sudo_timeout"),
        Rule("administrator password", "require_admin_system_prefs"),
        Rule("system-wide settings",   "require_admin_system_prefs"),
        Rule("fast user switching", "disable_fast_user_switching"),
        Rule("home folder",         "secure_home_folders"),
        Rule("bonjour",             "disable_bonjour"),
        Rule("multicast",           "disable_bonjour"),
        Rule("airdrop",             "disable_airdrop"),
        Rule("bluetooth",           "disable_bluetooth_completely"),
        Rule("wi-fi",               "disable_wifi"),
        Rule("wifi",                "disable_wifi"),
        Rule("wake on lan",         "disable_wake_on_lan"),
        Rule("wake-on-lan",         "disable_wake_on_lan"),
        Rule("http",                "disable_http_server"),
        Rule("apache",              "disable_http_server"),
        Rule("nfs",                 "disable_nfs_server"),
        Rule("ipv6",                "disable_ipv6_on_interfaces"),
        Rule("siri",                "disable_siri_dictation"),
        Rule("dictation",           "disable_siri_dictation"),
        Rule("diagnostic",          "disable_diagnostics"),
        Rule("analytics",           "disable_diagnostics"),
        Rule("telemetry",           "disable_diagnostics"),
        Rule("safe download",       "disable_safari_safe_files"),
        Rule("safe files",          "disable_safari_safe_files"),
        Rule("safari",              "secure_safari"),
        Rule("filename extension",  "show_filename_extensions"),
        Rule("file extension",      "show_filename_extensions"),
        Rule("location",            "disable_location_services"),
        Rule("spotlight",           "disable_spotlight_suggestions"),
        Rule("daemon",              "disable_unnecessary_daemons"),
        Rule("spell",               "secure_keyboard_settings"),
        Rule("capital",             "secure_keyboard_settings"),
        Rule("smart quote",         "secure_keyboard_settings"),
        Rule("smart dash",          "secure_keyboard_settings"),
        Rule("keyboard",            "secure_keyboard_settings"),
        Rule("privacy",             "configure_privacy_settings"),
    ]

    /// The module that fixes the given check message, or nil when unmapped.
    public static func moduleID(for message: String) -> String? {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.moduleID
        }
        return nil
    }

    /// Distinct module ids fixing the given failing check messages, keeping
    /// only ids that exist in the catalog.
    public static func moduleIDs(for messages: [String]) -> Set<String> {
        let known = Set(ModuleCatalog.all.map(\.id))
        return Set(messages.compactMap(moduleID(for:)).filter(known.contains))
    }
}
