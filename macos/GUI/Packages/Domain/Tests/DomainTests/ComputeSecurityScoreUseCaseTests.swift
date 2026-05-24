import XCTest
@testable import Domain

final class ComputeSecurityScoreUseCaseTests: XCTestCase {
    private let useCase = ComputeSecurityScoreUseCase()

    func testAllSuccessGives100() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a"),
            .init(level: .success, message: "b")
        ])
        XCTAssertEqual(useCase(summary), 100)
    }

    func testAllErrorsGives0() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .error, message: "a"),
            .init(level: .error, message: "b")
        ])
        XCTAssertEqual(useCase(summary), 0)
    }

    func testWarningCountsAsHalf() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .warning, message: "a"),
            .init(level: .warning, message: "b")
        ])
        XCTAssertEqual(useCase(summary), 50)
    }

    func testMixedRatio() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a"),
            .init(level: .success, message: "b"),
            .init(level: .warning, message: "c"),
            .init(level: .error, message: "d")
        ])
        // 2*1.0 + 1*0.5 + 1*0.0 = 2.5  /  4  = 0.625  → 63
        XCTAssertEqual(useCase(summary), 63)
    }

    func testInfoIsIgnored() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a"),
            .init(level: .info, message: "ignored")
        ])
        XCTAssertEqual(useCase(summary), 100)
    }

    func testEmptySummaryReturnsNil() {
        let summary = SecurityAuditSummary(results: [])
        XCTAssertNil(useCase(summary))
    }

    func testScoreBandClassification() {
        XCTAssertEqual(SecurityScoreBand(score: nil), .unknown)
        XCTAssertEqual(SecurityScoreBand(score: 0), .weak)
        XCTAssertEqual(SecurityScoreBand(score: 49), .weak)
        XCTAssertEqual(SecurityScoreBand(score: 50), .fair)
        XCTAssertEqual(SecurityScoreBand(score: 79), .fair)
        XCTAssertEqual(SecurityScoreBand(score: 80), .strong)
        XCTAssertEqual(SecurityScoreBand(score: 100), .strong)
    }
}
