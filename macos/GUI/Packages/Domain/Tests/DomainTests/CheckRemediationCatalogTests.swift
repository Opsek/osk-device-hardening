import XCTest
@testable import Domain

final class CheckRemediationCatalogTests: XCTestCase {
    func testFileVaultHasRemediationWithSupportURL() {
        let remediation = CheckRemediationCatalog.remediation(for: "CIS 2.6.1 - FileVault is not enabled")
        XCTAssertNotNil(remediation)
        XCTAssertEqual(remediation?.url, "https://support.apple.com/en-us/HT204837")
        XCTAssertFalse(remediation?.detail.isEmpty ?? true)
    }

    func testBluetoothHasRemediation() {
        let remediation = CheckRemediationCatalog.remediation(for: "OPSEK - Bluetooth is not disabled")
        XCTAssertNotNil(remediation)
        XCTAssertNil(remediation?.url)
    }

    func testLockdownRequiresRestart() {
        let remediation = CheckRemediationCatalog.remediation(for: "OPSEK - Lockdown Mode settings are not enabled")
        XCTAssertEqual(remediation?.requiresRestart, true)
    }

    func testMostChecksDoNotRequireRestart() {
        XCTAssertEqual(
            CheckRemediationCatalog.remediation(for: "CIS 2.7.1 - Firewall is not enabled")?.requiresRestart,
            false
        )
    }

    func testUnknownMessageHasNoRemediation() {
        XCTAssertNil(CheckRemediationCatalog.remediation(for: "Some unrelated message"))
    }

    /// AirPlay is now its own check line, split out of the combined Handoff
    /// message. Confirm the two messages resolve to distinct rules and that
    /// the AirPlay line does not fall through to the Handoff remediation.
    func testAirPlayAndHandoffMapToDistinctRules() {
        let airplay = CheckRemediationCatalog.remediation(for: "OPSEK - AirPlay receiver is enabled")
        XCTAssertNotNil(airplay)
        XCTAssertTrue(airplay?.detail.localizedCaseInsensitiveContains("AirPlay") ?? false)

        let handoff = CheckRemediationCatalog.remediation(for: "OPSEK - Handoff is not disabled")
        XCTAssertNotNil(handoff)
        XCTAssertTrue(handoff?.detail.localizedCaseInsensitiveContains("Handoff") ?? false)
        XCTAssertFalse(handoff?.detail.localizedCaseInsensitiveContains("AirPlay") ?? true)
    }

    func testAirDropHasRemediation() {
        let remediation = CheckRemediationCatalog.remediation(for: "OPSEK - AirDrop is discoverable (Everyone); set it to No One")
        XCTAssertNotNil(remediation)
        XCTAssertTrue(remediation?.detail.localizedCaseInsensitiveContains("AirDrop") ?? false)
    }

    func testMatchIsCaseInsensitive() {
        XCTAssertNotNil(CheckRemediationCatalog.remediation(for: "filevault is off"))
    }

    /// No em-dashes or double-dashes in any user-facing remediation copy
    /// (project copy rule). Shell flags are not present in these strings.
    func testNoEmDashesInRemediationCopy() {
        for rule in CheckRemediationCatalog.rules {
            XCTAssertFalse(rule.remediation.detail.contains("\u{2014}"), "em-dash in: \(rule.remediation.detail)")
            XCTAssertFalse(rule.remediation.detail.contains("--"), "double-dash in: \(rule.remediation.detail)")
        }
    }
}
