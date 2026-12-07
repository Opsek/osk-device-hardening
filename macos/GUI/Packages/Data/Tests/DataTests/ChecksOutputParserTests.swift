import XCTest
import Domain
@testable import Data

final class ChecksOutputParserTests: XCTestCase {
    func testParsesSuccessWarningErrorTriplet() {
        let raw = """
        [2026-05-24 01:23:45] [SUCCESS] ✓ CIS 2.6.1 - FileVault is enabled
        [2026-05-24 01:23:46] [WARNING] ⚠ Bluetooth advertising still on
        [2026-05-24 01:23:47] [ERROR] ✗ Gatekeeper disabled
        """
        let summary = ChecksOutputParser.parse(raw)
        XCTAssertEqual(summary.results.count, 3)
        XCTAssertEqual(summary.successCount, 1)
        XCTAssertEqual(summary.warningCount, 1)
        XCTAssertEqual(summary.errorCount, 1)
        XCTAssertEqual(summary.results[0].message, "CIS 2.6.1 - FileVault is enabled")
        XCTAssertEqual(summary.results[1].message, "Bluetooth advertising still on")
        XCTAssertEqual(summary.results[2].message, "Gatekeeper disabled")
    }

    func testIgnoresNonMatchingLines() {
        let raw = """
        === Running CIS Compliance Checks ===
        [2026-05-24 01:23:45] [SUCCESS] ✓ FileVault enabled
        Some unrelated banner output

        [2026-05-24 01:23:47] [ERROR] ✗ Gatekeeper disabled
        """
        let summary = ChecksOutputParser.parse(raw)
        XCTAssertEqual(summary.results.count, 2)
        XCTAssertEqual(summary.successCount, 1)
        XCTAssertEqual(summary.errorCount, 1)
    }

    func testStripsANSIColorEscapes() {
        // logging.sh wraps level tags in ANSI color codes. The parser must
        // strip them before matching.
        let red = "\u{1B}[0;31m"
        let green = "\u{1B}[0;32m"
        let reset = "\u{1B}[0m"
        let raw = "\(green)[2026-05-24 01:23:45] [SUCCESS] ✓ pass\(reset)\n\(red)[2026-05-24 01:23:46] [ERROR] ✗ fail\(reset)"
        let summary = ChecksOutputParser.parse(raw)
        XCTAssertEqual(summary.successCount, 1)
        XCTAssertEqual(summary.errorCount, 1)
    }

    func testAcceptsAliasLevelTags() {
        // The script sometimes uses OK / FAIL instead of SUCCESS / ERROR.
        let raw = """
        [2026-05-24 01:23:45] [OK] ✓ one
        [2026-05-24 01:23:46] [FAIL] ✗ two
        [2026-05-24 01:23:47] [WARN] ⚠ three
        """
        let summary = ChecksOutputParser.parse(raw)
        XCTAssertEqual(summary.successCount, 1)
        XCTAssertEqual(summary.errorCount, 1)
        XCTAssertEqual(summary.warningCount, 1)
    }

    func testParsesTimestampWhenPresent() {
        let raw = "[2026-05-24 01:23:45] [SUCCESS] ✓ ok"
        let summary = ChecksOutputParser.parse(raw)
        let timestamp = summary.results.first?.timestamp
        XCTAssertNotNil(timestamp)
    }

    func testEmptyInputReturnsEmptySummary() {
        let summary = ChecksOutputParser.parse("")
        XCTAssertTrue(summary.isEmpty)
        XCTAssertEqual(summary.scoredCount, 0)
    }

    func testInfoLinesAreCountedButNotScored() {
        let raw = """
        [2026-05-24 01:23:45] [INFO] Starting audit
        [2026-05-24 01:23:46] [SUCCESS] ✓ ok
        """
        let summary = ChecksOutputParser.parse(raw)
        XCTAssertEqual(summary.results.count, 2)
        XCTAssertEqual(summary.infoCount, 1)
        XCTAssertEqual(summary.scoredCount, 1)
    }

    func testStripANSIHandlesNestedSequences() {
        let raw = "\u{1B}[1;33m\u{1B}[4mhello\u{1B}[0m world"
        XCTAssertEqual(ChecksOutputParser.stripANSI(raw), "hello world")
    }
}
