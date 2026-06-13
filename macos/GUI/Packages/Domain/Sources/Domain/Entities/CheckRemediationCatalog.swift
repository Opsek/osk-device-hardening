import Foundation

/// What to show under a failed or warning check so the single result row can
/// carry its fix without spawning extra rows. This is the GUI side of the
/// remediation hints the shell used to print as separate `warn` lines (for
/// example the three FileVault lines). Keeping them here means one warning,
/// with its details attached, instead of five near-duplicate rows.
public struct CheckRemediation: Sendable, Equatable {
    /// One or two plain sentences telling the user how to fix it.
    public let detail: String
    /// Optional Apple support / documentation link.
    public let url: String?
    /// True when the control only takes effect, or is only re-detected by a
    /// re-run, after a logout or restart. Surfaced so a user is not confused
    /// when a just-changed setting still reads as a warning.
    public let requiresRestart: Bool

    public init(detail: String, url: String? = nil, requiresRestart: Bool = false) {
        self.detail = detail
        self.url = url
        self.requiresRestart = requiresRestart
    }
}

/// Maps a parsed check message to its remediation, using the same ordered
/// substring-rule approach as `CheckCriticalityCatalog`. Match is
/// case-insensitive and the first rule that fires wins, so put the most
/// specific fragments first.
public enum CheckRemediationCatalog {
    public struct Rule: Sendable {
        public let fragment: String
        public let remediation: CheckRemediation
        public init(_ fragment: String, _ remediation: CheckRemediation) {
            self.fragment = fragment
            self.remediation = remediation
        }
    }

    public static let rules: [Rule] = [
        Rule("filevault", CheckRemediation(
            detail: "Turn on FileVault in System Settings, Privacy & Security, FileVault. Keep the recovery key somewhere safe. Disk encryption protects your data if the Mac is lost or stolen.",
            url: "https://support.apple.com/en-us/HT204837"
        )),
        Rule("firewall", CheckRemediation(
            detail: "Turn on the firewall in System Settings, Network, Firewall. It blocks unexpected incoming connections."
        )),
        Rule("gatekeeper", CheckRemediation(
            detail: "Re-enable Gatekeeper in System Settings, Privacy & Security. Gatekeeper blocks apps that are not signed or notarized."
        )),
        Rule("ssh is", CheckRemediation(
            detail: "Turn off Remote Login in System Settings, General, Sharing, unless you actively use SSH."
        )),
        Rule("remote login", CheckRemediation(
            detail: "Turn off Remote Login in System Settings, General, Sharing, unless you actively use SSH."
        )),
        Rule("screen sharing", CheckRemediation(
            detail: "Turn off Screen Sharing in System Settings, General, Sharing, unless you need remote desktop access."
        )),
        Rule("remote apple events", CheckRemediation(
            detail: "Turn off Remote Apple Events in System Settings, General, Sharing."
        )),
        Rule("automatic login", CheckRemediation(
            detail: "Disable automatic login in System Settings, Users & Groups, so the disk stays protected at boot."
        )),
        Rule("guest account", CheckRemediation(
            detail: "Disable the Guest account in System Settings, Users & Groups."
        )),
        Rule("screensaver", CheckRemediation(
            detail: "Require a password after sleep or screen saver in System Settings, Lock Screen."
        )),
        Rule("screen saver", CheckRemediation(
            detail: "Require a password immediately after sleep or screen saver begins in System Settings, Lock Screen."
        )),
        Rule("screen lock", CheckRemediation(
            detail: "Require a password immediately after sleep or screen saver begins in System Settings, Lock Screen."
        )),
        Rule("software update", CheckRemediation(
            detail: "Open System Settings, General, Software Update and install all available updates. Outdated macOS or Safari versions miss security patches."
        )),
        Rule("administrator password", CheckRemediation(
            detail: "In System Settings, Privacy & Security, Advanced, turn on Require an administrator password to access system-wide settings."
        )),
        Rule("system-wide settings", CheckRemediation(
            detail: "In System Settings, Privacy & Security, Advanced, turn on Require an administrator password to access system-wide settings."
        )),
        Rule("filename extension", CheckRemediation(
            detail: "Turn on Show all filename extensions in Finder, Settings, Advanced, so disguised file types are visible."
        )),
        Rule("airdrop", CheckRemediation(
            detail: "Turn AirDrop receiving off in Control Center or Finder, AirDrop, set to No One when not in use."
        )),
        Rule("handoff", CheckRemediation(
            detail: "Turn off Handoff in System Settings, General, AirDrop & Handoff, if you do not hand tasks between this Mac and your other Apple devices."
        )),
        Rule("airplay", CheckRemediation(
            detail: "Turn off the AirPlay Receiver in System Settings, General, AirDrop & Handoff, so other devices cannot stream to this Mac."
        )),
        Rule("bluetooth", CheckRemediation(
            detail: "Turn Bluetooth off from Control Center or System Settings, Bluetooth. After changing it, run the security check again to refresh this result."
        )),
        Rule("wi-fi", CheckRemediation(
            detail: "Turn Wi-Fi off from Control Center or System Settings, Wi-Fi, if this Mac stays on wired networking. Run the check again after changing it."
        )),
        Rule("wifi", CheckRemediation(
            detail: "Turn Wi-Fi off from Control Center or System Settings, Wi-Fi, if this Mac stays on wired networking. Run the check again after changing it."
        )),
        Rule("lockdown", CheckRemediation(
            detail: "Enable Lockdown Mode in System Settings, Privacy & Security. It greatly reduces the attack surface for high-risk users.",
            requiresRestart: true
        )),
        Rule("spelling", CheckRemediation(
            detail: "Disable automatic spelling correction in System Settings, Keyboard, Text Input."
        )),
        Rule("capitalization", CheckRemediation(
            detail: "Disable automatic capitalization in System Settings, Keyboard, Text Input."
        )),
    ]

    /// Returns the remediation for a check message, or nil when the catalog
    /// has no entry for it.
    public static func remediation(for message: String) -> CheckRemediation? {
        let lower = message.lowercased()
        for rule in rules where lower.contains(rule.fragment) {
            return rule.remediation
        }
        return nil
    }
}
