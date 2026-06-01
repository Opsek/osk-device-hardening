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
