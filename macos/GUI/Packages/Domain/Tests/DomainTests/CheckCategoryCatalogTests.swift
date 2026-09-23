import XCTest
@testable import Domain

final class CheckCategoryCatalogTests: XCTestCase {
    // MARK: - Network

    func testFirewallIsNetwork() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "CIS 2.7.1 - Firewall is not enabled"), .network)
    }

    func testSSHIsNetwork() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "CIS 2.4.5 - SSH is disabled"), .network)
    }

    func testRemoteAppleEventsIsNetwork() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Remote Apple Events are disabled"), .network)
    }

    func testBluetoothIsNetwork() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Opsek - Bluetooth advertising is off"), .network)
    }

    // MARK: - Security & access

    func testFileVaultIsSecurity() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "CIS 2.6.1 - FileVault is enabled"), .security)
    }

    func testGatekeeperIsSecurity() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "CIS 2.8 - Gatekeeper is enabled"), .security)
    }

    func testGuestAccountIsSecurity() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Guest account is disabled"), .security)
    }

    func testAutomaticLoginIsSecurity() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Automatic login is off"), .security)
    }

    // MARK: - Privacy

    func testSiriIsPrivacy() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Siri analytics sharing is off"), .privacy)
    }

    func testSafariIsPrivacy() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Safari auto-open of downloads is off"), .privacy)
    }

    func testTelemetryIsPrivacy() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Telemetry reporting is disabled"), .privacy)
    }

    /// Typing-layer checks follow ModuleCatalog, which groups
    /// secure_keyboard_settings under privacy.
    func testKeyboardChecksArePrivacy() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Opsek - Automatic capitalization enabled"), .privacy)
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Opsek - Automatic spelling correction enabled"), .privacy)
    }

    // MARK: - System

    func testSoftwareUpdateIsSystem() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Software update auto-install is on"), .system)
    }

    func testHibernateIsSystem() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Secure hibernate mode is set"), .system)
    }

    func testScreensaverIsSystem() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "Screensaver idle time is set"), .system)
    }

    // MARK: - Precedence & fallback

    /// "Screen sharing" must match the network rule even though "sharing"
    /// appears in other contexts, and before any broader family fragment.
    func testScreenSharingBeatsBroaderFragments() {
        XCTAssertEqual(CheckCategoryCatalog.category(for: "CIS 2.4.2 - Screen Sharing is disabled"), .network)
    }

    func testUnmatchedMessageReturnsNil() {
        XCTAssertNil(CheckCategoryCatalog.category(for: "Some unrelated message"))
    }
}
