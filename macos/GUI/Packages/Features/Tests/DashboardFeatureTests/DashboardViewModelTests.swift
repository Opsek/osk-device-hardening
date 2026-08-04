import XCTest
import Domain
import DomainTesting
@testable import DashboardFeature

@MainActor
final class DashboardViewModelTests: XCTestCase {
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

    // MARK: - Helpers

    private func makeViewModel(
        auditor: SecurityAuditing = StubAuditor()
    ) -> DashboardViewModel {
        DashboardViewModel(runAudit: RunSecurityAuditUseCase(auditor: auditor))
    }
}
