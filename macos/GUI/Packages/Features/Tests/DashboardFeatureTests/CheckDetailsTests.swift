import Domain
import XCTest
@testable import DashboardFeature

final class CheckDetailsTests: XCTestCase {
    func testEveryPassingControlHasDistinctDetailsWithoutAFix() {
        let messages = [
            "CIS 2.6.1 - FileVault is enabled",
            "CIS 2.7.1 - Firewall is enabled",
            "CIS 2.7.2 - Firewall stealth mode is enabled",
            "CIS 2.7.3 - Firewall blocks all incoming connections",
            "CIS 1.1 - No pending software updates",
            "CIS 5.9 - Screen lock requires a password immediately",
            "CIS 5.11 - Administrator password required for system-wide settings",
            "CIS 6.2 - All filename extensions are shown",
            "CIS 2.8 - Gatekeeper is enabled",
            "CIS 2.4.5 - SSH is disabled",
            "CIS 2.4.3 - Screen Sharing is disabled",
            "CIS 2.4.1 - Remote Apple Events disabled",
            "CIS 5.8 - Automatic login is disabled",
            "CIS 6.1.3 - Guest account is disabled",
            "Opsek - Bluetooth is disabled",
            "Opsek - Wi-Fi is disabled",
            "Opsek - AirDrop receiving is off",
            "Opsek - Handoff is disabled",
            "Opsek - AirPlay receiver is off",
            "Opsek - Automatic spelling correction disabled",
            "Opsek - Automatic capitalization disabled"
        ]
        let rows = messages.map { CheckDetails(.init(level: .success, message: $0)) }
        XCTAssertEqual(Set(rows.map(\.title)).count, messages.count)
        XCTAssertEqual(Set(rows.map(\.explanation)).count, messages.count)
        for row in rows {
            XCTAssertFalse(row.title.isEmpty)
            XCTAssertFalse(row.location.isEmpty)
            XCTAssertFalse(row.explanation.isEmpty)
            XCTAssertFalse(row.explanation.contains("dashboard."))
            XCTAssertNil(row.action)
        }
    }

    func testFindingsOfferSpecificActionsAndPreserveSupportLink() {
        let stealth = CheckDetails(.init(level: .warning, message: "CIS 2.7.2 - Firewall stealth mode is not enabled"))
        let firewall = CheckDetails(.init(level: .error, message: "CIS 2.7.1 - Firewall is not enabled"))
        XCTAssertNotNil(stealth.action)
        XCTAssertNotNil(firewall.action)
        XCTAssertNotEqual(stealth.action, firewall.action)
        let vault = CheckDetails(.init(level: .error, message: "CIS 2.6.1 - FileVault is not enabled"))
        XCTAssertNotNil(vault.supportURL)
    }

    func testUnscoredRowsKeepTheirStateAndDoNotOfferFixes() {
        let on = CheckDetails(.init(level: .info, message: "Opsek - Wi-Fi is on (optional, turn off only if using Ethernet)"))
        let off = CheckDetails(.init(level: .info, message: "Opsek - Wi-Fi is off (optional)"))
        let unavailable = CheckDetails(.init(level: .info, message: "Opsek - Wi-Fi state unavailable"))
        XCTAssertEqual(Set([on.title, off.title, unavailable.title]).count, 3)
        XCTAssertNotEqual(unavailable.explanation, off.explanation)
        XCTAssertNil(on.action)
        XCTAssertNil(unavailable.action)
        let updates = CheckDetails(.init(level: .info, message: "CIS 1.1 - 12 pending software update(s) available"))
        let unknown = CheckDetails(.init(level: .info, message: "CIS 1.1 - Update status unknown"))
        XCTAssertTrue(updates.title.contains("12"))
        XCTAssertNotEqual(unknown.title, updates.title)
        XCTAssertNil(updates.action)
    }

    func testLegacyScreenLockReadRetainsItsQualification() {
        let legacy = CheckDetails(.init(level: .success, message:
            "CIS 5.9 - Screen lock password appears required (legacy read, confirm in System Settings > Lock Screen)"))
        let verified = CheckDetails(.init(level: .success, message: "CIS 5.9 - Screen lock requires a password immediately"))
        XCTAssertNotEqual(legacy.title, verified.title)
        XCTAssertNotEqual(legacy.explanation, verified.explanation)
        XCTAssertNil(legacy.action)
    }

    func testGroupedProgressMessagesHaveLocalizedTitles() {
        let messages = ["Checking remote services compliance", "Checking user settings compliance",
                        "Checking Opsek keyboard security compliance"]
        XCTAssertEqual(Set(messages.compactMap(CheckDetails.progressTitle(for:))).count, messages.count)
    }

    func testFutureChecksKeepTheReportedResultAndCanExpand() {
        let row = CheckDetails(.init(level: .success, message: "Opsek - Future check passed"))
        XCTAssertEqual(row.title, "Future check passed")
        XCTAssertFalse(row.explanation.isEmpty)
        XCTAssertNil(row.action)
    }
}
