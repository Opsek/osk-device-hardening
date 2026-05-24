import XCTest
@testable import Domain

private final class StubAuditor: SecurityAuditing, @unchecked Sendable {
    var stubbedSummary: SecurityAuditSummary = SecurityAuditSummary(results: [])
    var stubbedError: Error?
    private(set) var callCount = 0

    func runAudit() async throws -> SecurityAuditSummary {
        callCount += 1
        if let stubbedError { throw stubbedError }
        return stubbedSummary
    }
}

final class RunSecurityAuditUseCaseTests: XCTestCase {
    func testReturnsSummaryAndComputedScore() async throws {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a"),
            .init(level: .warning, message: "b"),
            .init(level: .error, message: "c")
        ])
        let useCase = RunSecurityAuditUseCase(auditor: auditor)

        let output = try await useCase()

        XCTAssertEqual(output.summary.results.count, 3)
        XCTAssertEqual(output.score, 50)   // (1.0 + 0.5 + 0) / 3 = 0.5
        XCTAssertEqual(auditor.callCount, 1)
    }

    func testEmptyAuditReturnsNilScore() async throws {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [])
        let useCase = RunSecurityAuditUseCase(auditor: auditor)

        let output = try await useCase()

        XCTAssertNil(output.score)
        XCTAssertTrue(output.summary.isEmpty)
    }

    func testPropagatesAuditError() async {
        let auditor = StubAuditor()
        auditor.stubbedError = SecurityAuditError.scriptUnavailable
        let useCase = RunSecurityAuditUseCase(auditor: auditor)

        do {
            _ = try await useCase()
            XCTFail("Expected scriptUnavailable")
        } catch SecurityAuditError.scriptUnavailable {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
