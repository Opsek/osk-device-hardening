import Combine
import XCTest
import Domain
import DomainTesting
@testable import DashboardFeature

@MainActor
final class DashboardViewModelTests: XCTestCase {
    func testMenuReceivesTheCurrentScoreAndDateTogetherAndClearsStaleScores() async {
        let auditor = StubAuditor()
        let vm = makeViewModel(auditor: auditor)
        var scores: [Int?] = []
        var dates: [Date?] = []
        let token = vm.currentAudit.sink { output in
            scores.append(output?.score)
            dates.append(output?.summary.timestamp)
        }
        defer { token.cancel() }
        let first = Date(timeIntervalSince1970: 100)
        let second = Date(timeIntervalSince1970: 200)
        auditor.stubbedSummary = .init(results: [.init(level: .success, message: "first")], timestamp: first)
        await vm.refreshAudit()
        auditor.stubbedSummary = .init(results: [.init(level: .error, message: "second")], timestamp: second)
        await vm.refreshAudit()
        vm.markStale()
        XCTAssertEqual(scores, [nil, 100, 0, nil])
        XCTAssertEqual(dates, [nil, first, second, nil])
    }

    func testRefreshAuditPopulatesScoreAndSummary() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a"),
            .init(level: .success, message: "b"),
            .init(level: .error, message: "c")
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertEqual(vm.score, 67) // 2/3 = 0.6666 → 67
        XCTAssertNotNil(vm.summary)
    }

    func testRefreshAuditSurfacesErrorWithoutCrashing() async {
        let auditor = StubAuditor()
        auditor.stubbedError = SecurityAuditError.scriptUnavailable
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertNotNil(vm.auditError)
        XCTAssertNil(vm.score)
    }

    func testMarkStaleIsNoOpBeforeFirstAudit() {
        let vm = makeViewModel()
        vm.markStale()
        XCTAssertFalse(vm.isStale)
    }

    func testMarkStaleRaisesFlagAndNextScanClearsIt() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .success, message: "a")
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertFalse(vm.isStale)

        vm.markStale()
        XCTAssertTrue(vm.isStale)

        await vm.refreshAudit()
        XCTAssertFalse(vm.isStale)
    }

    func testFindingsCountCountsWarningsAndErrors() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .success, message: "ok"),
            .init(level: .warning, message: "warn"),
            .init(level: .error, message: "fail")
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertEqual(vm.findingsCount, 2)
    }

    func testFailingModuleIDsMapFindingsThroughTheCatalog() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .error, message: "FileVault is disabled"),
            .init(level: .error, message: "Application Firewall is off"),
            .init(level: .warning, message: "Bluetooth advertising still on"),
            .init(level: .success, message: "Gatekeeper enabled"),
            .init(level: .error, message: "Completely unmappable finding xyz")
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertEqual(vm.failingModuleIDs, [
            "enable_filevault",
            "enable_firewall",
            "disable_bluetooth_completely"
        ])
    }

    func testManualFindingsHaveInstructionsWithoutAnEmptyHandoff() async {
        let auditor = StubAuditor()
        let messages = ["Opsek - Handoff is not disabled", "Opsek - AirPlay receiver is enabled",
                        "Opsek - Wi-Fi is not disabled", "CIS 2.6.1 - FileVault is not enabled",
                        "CIS 5.9 - Screen lock is off"]
        auditor.stubbedSummary = SecurityAuditSummary(results: messages.map {
            SecurityCheckResult(level: .warning, message: $0)
        })
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertEqual(vm.findingsCount, 5)
        XCTAssertEqual(vm.review.fixableCount, 0)
        XCTAssertTrue(vm.review.fixIDs.isEmpty)
        for message in messages {
            XCTAssertNotNil(CheckDetails(.init(level: .warning, message: message)).action)
        }
    }

    func testFixCountsOnlyMappedActionsAndRejectsStaleFindings() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .warning, message: "Opsek - Wi-Fi is not disabled"),
            .init(level: .warning, message: "Opsek - Handoff is not disabled"),
            .init(level: .error, message: "Firewall is not enabled"),
            .init(level: .warning, message: "Firewall stealth mode is not enabled"),
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertEqual(vm.review.fixableCount, 2)
        XCTAssertEqual(vm.review.manualCount, 2)
        XCTAssertEqual(vm.review.fixIDs, ["enable_firewall"])
        vm.markStale()
        XCTAssertEqual(vm.review.manualCount, 0)
        XCTAssertEqual(vm.review.fixableCount, 0)
        XCTAssertTrue(vm.review.fixIDs.isEmpty)
        XCTAssertTrue(vm.failingModuleIDs.isEmpty)
        auditor.stubbedError = SecurityAuditError.scriptUnavailable
        await vm.refreshAudit()
        XCTAssertTrue(vm.review.fixIDs.isEmpty)
        auditor.stubbedError = nil
        await vm.refreshAudit()
        XCTAssertEqual(vm.review.fixIDs, ["enable_firewall"])
    }

    func testChangeDuringFirstScanPreventsFixUntilRescan() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .error, message: "Firewall is not enabled")
        ])
        let vm = makeViewModel(auditor: auditor)
        // Simulate a restore as the scan begins, before the first result.
        let change = vm.$liveResults.dropFirst().first().sink { _ in vm.markStale() }
        await vm.refreshAudit()
        change.cancel()
        XCTAssertTrue(vm.isStale)
        XCTAssertTrue(vm.review.fixIDs.isEmpty)
        await vm.refreshAudit()
        XCTAssertEqual(vm.review.fixIDs, ["enable_firewall"])
    }

    func testFinalNoticesShowUpdatesOptionalWifiAndUnavailableChecksWithoutScoring() async {
        let auditor = StubAuditor()
        let messages = ["→ CIS 1.1 - 2 pending software update(s) available",
                        "→ CIS 2.4.5 - SSH state unavailable",
                        "→ Opsek - Wi-Fi is on (optional, turn off only if using Ethernet)"]
        auditor.stubbedSummary = SecurityAuditSummary(results: messages.map {
            SecurityCheckResult(level: .info, message: $0)
        } + [
            .init(level: .info, message: "Checking for pending software updates"),
            .init(level: .info, message: "All CIS compliance checks passed"),
            .init(level: .success, message: "Gatekeeper is enabled"),
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.refreshAudit()
        XCTAssertEqual(vm.review.notices.map(\.message), messages)
        XCTAssertFalse(vm.review.allPassed)
        XCTAssertTrue(vm.review.fixIDs.isEmpty)
        XCTAssertEqual(vm.summary?.scoredCount, 1)
        XCTAssertEqual(vm.score, 100)
    }

    func testProgressMessagesAloneDoNotProduceAnEmptyResultsTable() {
        let narration = SecurityCheckResult(level: .info, message: "Checking remote services compliance")
        let progressOnly = DashboardReview(summary: .init(results: [narration]))
        XCTAssertTrue(progressOnly.visibleRows.isEmpty)
        XCTAssertFalse(progressOnly.allPassed)
        XCTAssertTrue(progressOnly.fixIDs.isEmpty)

        let notice = SecurityCheckResult(level: .info, message: "CIS 2.4.5 - SSH state unavailable")
        let check = SecurityCheckResult(level: .success, message: "Firewall is enabled")
        let finished = DashboardReview(summary: .init(results: [narration, notice, check]))
        XCTAssertEqual(finished.visibleRows, [notice, check])
    }

    func testOptionalWifiRemainsNeutralOnAndOff() {
        for state in ["on", "off"] {
            let summary = SecurityAuditSummary(results: [
                .init(level: .success, message: "Gatekeeper is enabled"),
                .init(level: .info, message: "→ Opsek - Wi-Fi is \(state) (optional)")
            ])
            let review = DashboardReview(summary: summary)
            XCTAssertEqual(review.notices.count, 1)
            XCTAssertTrue(review.allPassed)
            XCTAssertTrue(review.fixIDs.isEmpty)
        }
    }

    func testUnverifiedAndManualControlsInvalidateBadgesWithoutAutomaticChanges() {
        let summary = SecurityAuditSummary(results: [
            .init(level: .info, message: "→ CIS 2.4.5 - SSH state unavailable"),
            .init(level: .info, message: "→ Opsek - Wi-Fi is on (optional, turn off only if using Ethernet)"),
            .init(level: .warning, message: "Opsek - Handoff is not disabled"),
            .init(level: .warning, message: "Opsek - AirPlay receiver is enabled")
        ])
        XCTAssertEqual(DashboardViewModel.failingModuleIDs(in: summary),
            ["disable_wifi", "disable_remote_login", "configure_privacy_settings"])
        XCTAssertTrue(DashboardReview(summary: summary).fixIDs.isEmpty)
    }

    // MARK: - Helpers

    private func makeViewModel(
        auditor: SecurityAuditing = StubAuditor()
    ) -> DashboardViewModel {
        DashboardViewModel(runAudit: RunSecurityAuditUseCase(auditor: auditor))
    }
}
