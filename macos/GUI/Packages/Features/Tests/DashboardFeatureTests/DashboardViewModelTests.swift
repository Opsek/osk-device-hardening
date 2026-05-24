import XCTest
import Domain
@testable import DashboardFeature

// Local copy of the InMemorySettingsStore fake. Each test target is its own
// module so we cannot import SettingsFeatureTests; duplicating a 20-line fake
// is cheaper than promoting it to a shared TestSupport target.
private final class InMemorySettingsStore: SettingsStoring, @unchecked Sendable {
    private var current: AppSettings
    private var continuations: [UUID: AsyncStream<AppSettings>.Continuation] = [:]
    private let lock = NSLock()

    init(initial: AppSettings = .default) { self.current = initial }

    func load() async -> AppSettings { current }

    func save(_ settings: AppSettings) async throws {
        current = settings
        let snapshot: [AsyncStream<AppSettings>.Continuation] = {
            lock.lock(); defer { lock.unlock() }
            return Array(continuations.values)
        }()
        for c in snapshot { c.yield(settings) }
    }

    func observe() -> AsyncStream<AppSettings> {
        AsyncStream { continuation in
            let id = UUID()
            lock.lock(); continuations[id] = continuation; lock.unlock()
            continuation.yield(current)
            continuation.onTermination = { _ in
                self.lock.lock(); self.continuations.removeValue(forKey: id); self.lock.unlock()
            }
        }
    }
}

private final class StubAuditor: SecurityAuditing, @unchecked Sendable {
    var stubbedSummary: SecurityAuditSummary = SecurityAuditSummary(results: [])
    var stubbedError: Error?
    func runAudit() async throws -> SecurityAuditSummary {
        if let stubbedError { throw stubbedError }
        return stubbedSummary
    }
}

private final class StubHardener: HardeningApplying, @unchecked Sendable {
    var receivedRequest: HardeningRequest?
    var stubbedChunks: [ScriptOutputChunk] = []
    var stubbedError: Error?

    func apply(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        receivedRequest = request
        return AsyncThrowingStream { continuation in
            for chunk in stubbedChunks {
                continuation.yield(chunk)
            }
            if let stubbedError {
                continuation.finish(throwing: stubbedError)
            } else {
                continuation.finish()
            }
        }
    }

    func applyCustom(_ request: CustomHardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

private final class StubBackupService: BackupServicing, @unchecked Sendable {
    var stubbedPlannedPath = URL(fileURLWithPath: "/tmp/ossec-tests/backup_99999999_999999")
    func listSnapshots() async throws -> [Snapshot] { [] }
    func plannedSnapshotPath(at date: Date) -> URL { stubbedPlannedPath }
    func restore(_ snapshot: Snapshot) async throws {}
    func restoreStreaming(_ snapshot: Snapshot) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { $0.finish() }
    }
    func deleteSnapshots(olderThan date: Date) async throws -> [URL] { [] }
}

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
        XCTAssertEqual(vm.applyLog, "starting\nstep 1\nwarning: minor\n")
        XCTAssertEqual(hardener.receivedRequest?.profile, .recommended)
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
