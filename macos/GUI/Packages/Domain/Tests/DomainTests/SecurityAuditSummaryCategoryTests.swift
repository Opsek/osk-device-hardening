import XCTest
@testable import Domain

final class SecurityAuditSummaryCategoryTests: XCTestCase {
    private func summary() -> SecurityAuditSummary {
        SecurityAuditSummary(results: [
            .init(level: .success, message: "Software update on", category: .system),
            .init(level: .warning, message: "Certificate checking relaxed", category: .system),
            .init(level: .success, message: "FileVault enabled", category: .security),
            .init(level: .error, message: "Firewall disabled", category: .network),
            .init(level: .error, message: "SSH enabled", category: .network),
            .init(level: .success, message: "Bonjour quiet", category: .network),
            .init(level: .info, message: "Checks completed", category: .network),
            .init(level: .success, message: "Uncategorized check", category: nil)
        ])
    }

    func testBreakdownsCoverAllGroupsInOrdinalOrder() {
        let breakdowns = summary().categoryBreakdowns
        XCTAssertEqual(breakdowns.map(\.group), [.system, .security, .network, .privacy])
    }

    func testBreakdownCountsScoredResultsOnly() {
        let breakdowns = summary().categoryBreakdowns
        let network = breakdowns.first { $0.group == .network }
        // 3 scored network rows (info excluded), 1 passed.
        XCTAssertEqual(network?.total, 3)
        XCTAssertEqual(network?.passed, 1)
        XCTAssertEqual(network?.issues, 2)
    }

    func testEmptyCategoryYieldsZeroTotals() {
        let privacy = summary().categoryBreakdowns.first { $0.group == .privacy }
        XCTAssertEqual(privacy?.total, 0)
        XCTAssertEqual(privacy?.passed, 0)
    }

    func testUncategorizedResultsAbsentFromBreakdowns() {
        let totals = summary().categoryBreakdowns.map(\.total).reduce(0, +)
        // 8 rows minus 1 info minus 1 uncategorized = 6.
        XCTAssertEqual(totals, 6)
    }

    func testResultsInGroupLeadWithFailures() {
        let network = summary().results(in: .network)
        XCTAssertEqual(network.map(\.level), [.error, .error, .success])
    }

    func testResultsInGroupExcludeInfo() {
        let network = summary().results(in: .network)
        XCTAssertFalse(network.contains { $0.level == .info })
    }
}
