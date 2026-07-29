import XCTest
@testable import Data
import Domain

final class ChecksOutputParserCategoryTests: XCTestCase {
    func testParserPopulatesCategoryFromMessage() {
        let raw = """
        [2026-05-24 01:23:45] [SUCCESS] ✓ CIS 2.6.1 - FileVault is enabled
        [2026-05-24 01:23:46] [ERROR] ✗ CIS 2.7.1 - Firewall is not enabled
        [2026-05-24 01:23:47] [WARNING] ⚠ Siri analytics sharing is on
        [2026-05-24 01:23:48] [SUCCESS] ✓ Software update auto-install is on
        """
        let summary = ChecksOutputParser.parse(raw)

        XCTAssertEqual(summary.results.count, 4)
        XCTAssertEqual(summary.results[0].category, .security)
        XCTAssertEqual(summary.results[1].category, .network)
        XCTAssertEqual(summary.results[2].category, .privacy)
        XCTAssertEqual(summary.results[3].category, .system)
    }

    func testParserLeavesUnmatchedMessagesUncategorized() {
        let raw = "[2026-05-24 01:23:45] [SUCCESS] ✓ Some novel check nobody mapped"
        let summary = ChecksOutputParser.parse(raw)

        XCTAssertEqual(summary.results.count, 1)
        XCTAssertNil(summary.results[0].category)
    }
}

final class DefaultDeviceInfoServiceTests: XCTestCase {
    func testFriendlyModelNameMapsKnownFamilies() {
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: "MacBookPro18,3"), "MacBook Pro")
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: "MacBookAir10,1"), "MacBook Air")
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: "Macmini9,1"), "Mac mini")
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: "iMac21,2"), "iMac")
    }

    func testFriendlyModelNameFallsBackToIdentifier() {
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: "Mac14,10"), "Mac14,10")
    }

    func testFriendlyModelNameHandlesMissingValue() {
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: nil), "Mac")
        XCTAssertEqual(DefaultDeviceInfoService.friendlyModelName(from: ""), "Mac")
    }

    func testOSVersionStringHasMacOSPrefix() {
        XCTAssertTrue(DefaultDeviceInfoService.osVersionString().hasPrefix("macOS "))
    }

    func testDeviceInfoResolvesOnThisMachine() {
        let info = DefaultDeviceInfoService().deviceInfo()
        XCTAssertFalse(info.modelName.isEmpty)
        XCTAssertFalse(info.osVersion.isEmpty)
    }
}
