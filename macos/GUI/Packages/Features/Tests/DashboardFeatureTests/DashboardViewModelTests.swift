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

    func testApplyStreamsChunksIntoApplyLog() async {
        let hardener = StubHardener()
        hardener.stubbedChunks = [
            .stdout("starting\n"),
            .stdout("step 1\n"),
            .stderr("warning: minor\n")
        ]
        let auditor = StubAuditor()
        let vm = makeViewModel(auditor: auditor, hardener: hardener)
        await vm.apply(HardeningRequest(profile: .recommended))
        XCTAssertEqual(vm.applyLog.map(\.text), ["starting", "step 1", "warning: minor"])
        XCTAssertEqual(hardener.receivedRequest?.profile, .recommended)
    }

    func testApplyWithFailureSentinelReportsWarnings() async {
        let hardener = StubHardener()
        hardener.stubbedChunks = [
            .stdout("[INFO] Executing: enable_firewall\n"),
            .stdout("OPSEK_APPLY_FAILED failures=2\n")
        ]
        let auditor = StubAuditor()
        let vm = makeViewModel(auditor: auditor, hardener: hardener)
        await vm.apply(HardeningRequest(profile: .recommended))
        XCTAssertTrue(vm.showCompletion)
        XCTAssertEqual(vm.completionTitle, "Hardening finished with warnings")
    }

    func testApplyWithSuccessSentinelReportsComplete() async {
        let hardener = StubHardener()
        hardener.stubbedChunks = [
            .stdout("[INFO] Executing: enable_firewall\n"),
            .stdout("OPSEK_APPLY_OK\n")
        ]
        let auditor = StubAuditor()
        let vm = makeViewModel(auditor: auditor, hardener: hardener)
        await vm.apply(HardeningRequest(profile: .recommended))
        XCTAssertTrue(vm.showCompletion)
        XCTAssertEqual(vm.completionTitle, "Hardening complete")
    }

    func testRecommendedButtonTitleTracksDryRunPreference() async {
        let store = InMemorySettingsStore()
        var initial = AppSettings.default
        initial.defaultToDryRun = false
        try? await store.save(initial)

        let vm = makeViewModel(settingsStore: store)
        // bootstrap settings observation
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(vm.recommendedButtonTitle, "Apply Recommended")

        var preview = AppSettings.default
        preview.defaultToDryRun = true
        try? await store.save(preview)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(vm.recommendedButtonTitle, "Preview Recommended")
    }

    func testRequestApplyShowsModalWhenAskBeforeApplyIsTrue() async {
        let store = InMemorySettingsStore()  // defaults: askBeforeApply = true
        let backup = StubBackupService()
        backup.stubbedPlannedPath = URL(fileURLWithPath: "/var/backups/macos_hardening/backup_20260101_120000")
        let vm = makeViewModel(backupService: backup, settingsStore: store)
        try? await Task.sleep(nanoseconds: 50_000_000)

        await vm.requestApply(profile: .recommended)
        XCTAssertNotNil(vm.pendingApply)
        XCTAssertEqual(vm.pendingApply?.profile, .recommended)
        XCTAssertEqual(vm.pendingApply?.plannedSnapshotPath.lastPathComponent, "backup_20260101_120000")
    }

    func testRequestApplySkipsModalAndRunsWhenAskingDisabled() async {
        let store = InMemorySettingsStore()
        var s = AppSettings.default
        s.backupAskBeforeApply = false
        s.backupDefaultBehavior = .skipSnapshot
        try? await store.save(s)

        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, settingsStore: store)
        try? await Task.sleep(nanoseconds: 50_000_000)

        await vm.requestApply(profile: .recommended)
        XCTAssertNil(vm.pendingApply)
        XCTAssertEqual(hardener.receivedRequest?.profile, .recommended)
        XCTAssertEqual(hardener.receivedRequest?.backup, .skipSnapshot)
    }

    func testConfirmPendingApplyPersistsDontAskAgainPreference() async {
        let store = InMemorySettingsStore()
        let vm = makeViewModel(settingsStore: store)
        try? await Task.sleep(nanoseconds: 50_000_000)

        await vm.requestApply(profile: .recommended)
        XCTAssertNotNil(vm.pendingApply)

        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: true)
        try? await Task.sleep(nanoseconds: 50_000_000)

        let persisted = await store.load()
        XCTAssertFalse(persisted.backupAskBeforeApply)
        XCTAssertEqual(persisted.backupDefaultBehavior, .skipSnapshot)
    }

    func testConfirmPendingApplyDoesNotPersistWhenCheckboxOff() async {
        let store = InMemorySettingsStore()
        let vm = makeViewModel(settingsStore: store)
        try? await Task.sleep(nanoseconds: 50_000_000)

        await vm.requestApply(profile: .recommended)
        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false)
        try? await Task.sleep(nanoseconds: 50_000_000)

        let persisted = await store.load()
        XCTAssertTrue(persisted.backupAskBeforeApply)
        XCTAssertEqual(persisted.backupDefaultBehavior, .createSnapshot)
    }

    func testCancelPendingApplyClearsRequestWithoutApplying() async {
        let store = InMemorySettingsStore()
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, settingsStore: store)
        try? await Task.sleep(nanoseconds: 50_000_000)

        await vm.requestApply(profile: .recommended)
        XCTAssertNotNil(vm.pendingApply)

        vm.cancelPendingApply()
        XCTAssertNil(vm.pendingApply)
        XCTAssertNil(hardener.receivedRequest)
    }

    func testBuildRequestHonorsLockdownToggleAndSettings() async {
        let store = InMemorySettingsStore()
        var s = AppSettings.default
        s.defaultToDryRun = true
        try? await store.save(s)

        let vm = makeViewModel(settingsStore: store)
        try? await Task.sleep(nanoseconds: 50_000_000)
        vm.lockdownEnabled = true

        let req = vm.buildRequest(profile: .paranoid, backup: .skipSnapshot)
        XCTAssertEqual(req.profile, .paranoid)
        XCTAssertTrue(req.lockdown)
        XCTAssertTrue(req.dryRun)
        XCTAssertEqual(req.backup, .skipSnapshot)
    }

    // MARK: - Helpers

    private func makeViewModel(
        auditor: SecurityAuditing = StubAuditor(),
        hardener: HardeningApplying = StubHardener(),
        backupService: BackupServicing = StubBackupService(),
        settingsStore: SettingsStoring = InMemorySettingsStore()
    ) -> DashboardViewModel {
        DashboardViewModel(
            runAudit: RunSecurityAuditUseCase(auditor: auditor),
            applyHardening: ApplyHardeningUseCase(hardener: hardener),
            backupService: backupService,
            settingsStore: settingsStore
        )
    }
}
