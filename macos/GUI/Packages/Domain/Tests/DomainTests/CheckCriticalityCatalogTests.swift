import XCTest
@testable import Domain

final class CheckCriticalityCatalogTests: XCTestCase {
    func testFileVaultIsCritical() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "CIS 2.6.1 - FileVault is enabled"), .critical)
    }

    func testFirewallIsCritical() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "CIS 2.7.1 - Firewall is not enabled"), .critical)
    }

    func testGatekeeperIsCritical() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "CIS 2.8 - Gatekeeper is enabled"), .critical)
    }

    func testSSHIsCritical() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "CIS 2.4.5 - SSH is disabled"), .critical)
    }

    func testGuestAccountIsImportant() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "Guest account is disabled"), .important)
    }

    func testBluetoothIsImportant() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "Opsek - Bluetooth advertising is off"), .important)
    }

    func testSpotlightIsCosmetic() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "Spotlight suggestions are off"), .cosmetic)
    }

    func testKeyboardIsCosmetic() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "Opsek keyboard security: capitalization off"), .cosmetic)
    }

    func testUnknownDefaultsToUnknown() {
        XCTAssertEqual(CheckCriticalityCatalog.criticality(for: "Some unrelated message"), .unknown)
    }

    func testWeightsRespectOrdering() {
        XCTAssertGreaterThan(CheckCriticality.critical.weight, CheckCriticality.important.weight)
        XCTAssertGreaterThan(CheckCriticality.important.weight, CheckCriticality.cosmetic.weight)
        XCTAssertEqual(CheckCriticality.cosmetic.weight, CheckCriticality.unknown.weight)
    }
}

final class CriticalityWeightedScoreTests: XCTestCase {
    private let useCase = ComputeSecurityScoreUseCase()

    func testCriticalFailureHurtsMoreThanCosmetic() {
        // One critical warning vs one cosmetic warning. Same level, but the
        // critical one should drop the score further because of weight 3 vs 1.
        let critical = SecurityAuditSummary(results: [
            .init(level: .success, message: "ok 1", criticality: .critical),
            .init(level: .warning, message: "warn", criticality: .critical),
        ])
        let cosmetic = SecurityAuditSummary(results: [
            .init(level: .success, message: "ok 1", criticality: .critical),
            .init(level: .warning, message: "warn", criticality: .cosmetic),
        ])
        let criticalScore = useCase(critical) ?? 0
        let cosmeticScore = useCase(cosmetic) ?? 0
        XCTAssertLessThan(criticalScore, cosmeticScore)
    }

    func testCriticalSuccessLifsAllSatisfied() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .success, message: "FileVault", criticality: .critical),
            .init(level: .success, message: "Firewall",  criticality: .critical),
            .init(level: .success, message: "Spotlight", criticality: .cosmetic),
        ])
        XCTAssertEqual(useCase(summary), 100)
    }

    func testCriticalErrorDominatesCosmeticSuccess() {
        // 1 critical error (weight 3 × 0.0 = 0) + 3 cosmetic successes (3 × 1 × 1.0 = 3)
        // sum = 3, max = 3 + 3 = 6, ratio = 0.5 → 50.
        let summary = SecurityAuditSummary(results: [
            .init(level: .error,   message: "FileVault disabled", criticality: .critical),
            .init(level: .success, message: "Spotlight off",      criticality: .cosmetic),
            .init(level: .success, message: "Keyboard polished",  criticality: .cosmetic),
            .init(level: .success, message: "Dock animations",    criticality: .cosmetic),
        ])
        XCTAssertEqual(useCase(summary), 50)
    }

    func testUnknownCriticalityFallsBackToFlatScoring() {
        // All unknown criticality (weight 1.0), so the score is the flat
        // per-check average: 2 success + 1 warning + 1 error = (2 + 0.5 + 0) / 4 = 63.
        let summary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a"),
            .init(level: .success, message: "b"),
            .init(level: .warning, message: "c"),
            .init(level: .error,   message: "d"),
        ])
        XCTAssertEqual(useCase(summary), 63)
    }
}
