import Domain
import Foundation
import Localization

/// Localize the scanner's English messages for display only. Scoring and
/// module selection always use the original result.
struct CheckDetails {
    let title: String
    let location: String
    let explanation: String
    let action: String?
    let supportURL: URL?

    init(_ result: SecurityCheckResult) {
        let message = result.message.lowercased()
        let copy = Self.copy(for: message)
        var name = copy.map { String(localized: $0.title) } ?? result.message.replacingOccurrences(
            of: #"^(CIS\s+[0-9.]+|Opsek)\s*-\s*"#, with: "", options: .regularExpression
        )
        var detail = String(localized: copy?.why ?? D.unknownDetail)
        if result.level == .info {
            if message.contains("state unavailable") || message.contains("update status unknown") {
                name += " (\(String(localized: D.checkUnknownState)))"
                detail += " " + String(localized: D.checkUnavailable)
            } else if message.contains("wi-fi is on (optional") {
                name = String(localized: D.checkWifiOn)
            } else if message.contains("wi-fi is off (optional") {
                name = String(localized: D.checkWifiOff)
            } else if let suffix = message.range(of: " pending software update"),
                      let count = message[..<suffix.lowerBound].split(separator: " ").last,
                      Int(count) != nil {
                name = String(localized: D.checkPendingUpdates) + " (\(count))"
            }
            if message.contains("cis 1.1 -") {
                detail += " " + String(localized: D.fixUpdates)
            }
        }
        title = name
        location = copy.map { String(localized: $0.location) } ?? ""
        explanation = detail
        if result.level == .error || result.level == .warning {
            supportURL = message.contains("filevault") ? URL(string: "https://support.apple.com/en-us/HT204837") : nil
            action = String(localized: copy?.fix ?? D.unknownAction)
        } else {
            supportURL = nil
            action = nil
        }
    }

    static func progressTitle(for message: String) -> String? {
        let text = message.lowercased()
        if text.contains("checking remote services") { return String(localized: D.locationSharing) }
        if text.contains("checking user settings") { return String(localized: D.locationUsers) }
        if text.contains("checking opsek keyboard") { return String(localized: D.locationKeyboard) }
        return copy(for: text).map { String(localized: $0.title) }
    }

    private typealias D = L.Dashboard
    private typealias Copy = (
        title: LocalizedStringResource, location: LocalizedStringResource,
        why: LocalizedStringResource, fix: LocalizedStringResource
    )

    /// Specific checks come before general ones. The first match wins.
    private static let rules: [(fragments: [String], copy: Copy)] = [
        (["filevault"],
         (D.checkVault, D.locationPrivacy, D.whyVault, D.fixVault)),
        (["stealth"],
         (D.checkStealth, D.locationFirewall, D.whyStealth, D.fixStealth)),
        (["block all incoming", "blocks all incoming"],
         (D.checkBlock, D.locationFirewall, D.whyBlock, D.fixBlock)),
        (["firewall"],
         (D.checkFirewall, D.locationFirewall, D.whyFirewall, D.fixFirewall)),
        (["gatekeeper"],
         (D.checkGatekeeper, D.locationPrivacy, D.whyGatekeeper, D.fixGatekeeper)),
        (["cis 1.1 -", "software update"],
         (D.checkUpdates, D.locationUpdates, D.whyUpdates, D.fixUpdates)),
        (["legacy read"],
         (D.checkConfirmLock, D.locationLock, D.whyConfirmLock, D.fixLock)),
        (["cis 5.9 -", "screen lock", "lock screen"],
         (D.checkLock, D.locationLock, D.whyLock, D.fixLock)),
        (["cis 5.11 -", "admin password", "administrator password"],
         (D.checkAdmin, D.locationPrivacy, D.whyAdmin, D.fixAdmin)),
        (["filename extension"],
         (D.checkExtensions, D.locationFinder, D.whyExtensions, D.fixExtensions)),
        (["ssh", "remote login"],
         (D.checkSSH, D.locationSharing, D.whySSH, D.fixSSH)),
        (["screen sharing"],
         (D.checkScreenSharing, D.locationSharing, D.whyScreenSharing, D.fixScreenSharing)),
        (["remote apple events"],
         (D.checkEvents, D.locationSharing, D.whyEvents, D.fixEvents)),
        (["automatic login"],
         (D.checkLogin, D.locationUsers, D.whyLogin, D.fixLogin)),
        (["guest account"],
         (D.checkGuest, D.locationUsers, D.whyGuest, D.fixGuest)),
        (["bluetooth"],
         (D.checkBluetooth, D.checkBluetooth, D.whyBluetooth, D.fixBluetooth)),
        (["wi-fi", "wifi"],
         (D.checkWifi, D.checkWifi, D.whyWifi, D.fixWifi)),
        (["airdrop"],
         (D.checkAirDrop, D.locationContinuity, D.whyAirDrop, D.fixAirDrop)),
        (["handoff"],
         (D.checkHandoff, D.locationContinuity, D.whyHandoff, D.fixHandoff)),
        (["airplay"],
         (D.checkAirPlay, D.locationContinuity, D.whyAirPlay, D.fixAirPlay)),
        (["spelling"],
         (D.checkSpelling, D.locationKeyboard, D.whySpelling, D.fixSpelling)),
        (["capitalization"],
         (D.checkCapitalization, D.locationKeyboard, D.whyCapitalization, D.fixCapitalization))
    ]

    private static func copy(for message: String) -> Copy? {
        rules.first { $0.fragments.contains(where: message.contains) }?.copy
    }
}
