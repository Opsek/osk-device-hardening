import XCTest
import Domain
import DomainTesting
@testable import SnapshotsFeature

@MainActor
final class SnapshotsViewModelTests: XCTestCase {
    func testRefreshLoadsSnapshotsFromService() async {
        let backup = StubBackupService()
        backup.stubbedSnapshots = [
            makeSnapshot(name: "backup_a", restorable: true),
            makeSnapshot(name: "backup_b", restorable: false)
        ]
        let vm = makeViewModel(backup: backup)

        await vm.refresh()

        XCTAssertEqual(vm.snapshots.count, 2)
        XCTAssertTrue(vm.hasSnapshots)
        XCTAssertNil(vm.loadError)
    }

    func testRefreshSurfacesError() async {
        let backup = StubBackupService()
        backup.stubbedListError = NSError(
            domain: "test", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "perm denied"]
        )
        let vm = makeViewModel(backup: backup)

        await vm.refresh()

        XCTAssertTrue(vm.snapshots.isEmpty)
        XCTAssertEqual(vm.loadError, "perm denied")
    }

    func testRestoreRefusesUnrestorableSnapshot() async {
        let backup = StubBackupService()
        let vm = makeViewModel(backup: backup)
        let snapshot = makeSnapshot(name: "backup_a", restorable: false)

        await vm.restore(snapshot)

        XCTAssertNotNil(vm.restoreError)
        XCTAssertNil(backup.lastRestoredSnapshotID, "Service must not be called for an unrestorable snapshot")
    }

    func testRestoreStreamsChunksIntoLog() async {
        let backup = StubBackupService()
        backup.stubbedRestoreChunks = [
            .stdout("[INFO] starting rollback\n"),
            .stdout("[SUCCESS] sshd_config restored\n"),
            .stdout("OPSEK_ROLLBACK_OK\n")
        ]
        let vm = makeViewModel(backup: backup)
        let snapshot = makeSnapshot(name: "backup_a", restorable: true)

        await vm.restore(snapshot)

        XCTAssertEqual(vm.restoreLog.map(\.text), [
            "[INFO] starting rollback",
            "[SUCCESS] sshd_config restored",
            "OPSEK_ROLLBACK_OK"
        ])
        XCTAssertNil(vm.restoreError)
        XCTAssertFalse(vm.isRestoring)
        XCTAssertNil(vm.activeRestoreID)
    }

    func testRestoreWithPartialSentinelSurfacesError() async {
        let backup = StubBackupService()
        // A restore that put the toggles back but failed to copy some files
        // reports PARTIAL. The user must be told, not shown a clean success.
        backup.stubbedRestoreChunks = [
            .stdout("[INFO] starting rollback\n"),
            .stdout("Failed to restore /Library/Preferences/example.plist\n"),
            .stdout("OPSEK_ROLLBACK_PARTIAL restore_failures=1\n")
        ]
        let vm = makeViewModel(backup: backup)
        let snapshot = makeSnapshot(name: "backup_a", restorable: true)

        await vm.restore(snapshot)

        XCTAssertNotNil(vm.restoreError)
    }

    func testInterruptedRestoreInvalidatesTheAuditExactlyOnce() async {
        for throwsError in [false, true] {
            let backup = StubBackupService()
            backup.stubbedRestoreChunks = [.stdout("Restored /example\n")]
            if throwsError { backup.stubbedRestoreError = ShellExecutionError.nonZeroExit(status: 1) }
            let vm = makeViewModel(backup: backup)
            var callbacks = 0
            vm.onRestoreCompleted = { callbacks += 1 }
            await vm.restore(makeSnapshot(name: "backup_a", restorable: true))
            XCTAssertEqual(callbacks, 1)
            XCTAssertNotNil(vm.restoreError)
        }
    }

    func testCancelledAuthorizationPreservesTheAudit() async {
        let backup = StubBackupService()
        backup.stubbedRestoreError = ShellExecutionError.userCancelledAuthorization
        let vm = makeViewModel(backup: backup)
        vm.onRestoreCompleted = { XCTFail("No rollback ran") }
        await vm.restore(makeSnapshot(name: "backup_a", restorable: true))
        XCTAssertNotNil(vm.restoreError)
    }

    func testRestoreRejectsMisleadingSuccess() async {
        let backup = StubBackupService()
        let snapshot = makeSnapshot(name: "backup_a", restorable: true)
        for output in ["System toggles reverted: 1 (warnings: 2).\rOPSEK_ROLLBACK_OK",
                       "warning: OPSEK_ROLLBACK_OK", "OPSEK_ROLLBACK_OK\nmore output", ""] {
            backup.stubbedRestoreChunks = [.stdout(output), .stderr("OPSEK_ROLLBACK_OK\n")]
            let vm = makeViewModel(backup: backup)
            await vm.restore(snapshot)
            XCTAssertNotNil(vm.restoreError)
        }
    }

    func testManualSnapshotRequiresMatchingRestorableDirectory() async throws {
        let backup = StubBackupService()
        let stub = StubHardener()
        let snapshot = makeSnapshot(name: "backup_20261218_120015", restorable: true)
        backup.stubbedSnapshots = [snapshot]
        let create = CreateSnapshotUseCase(hardener: stub, backupService: backup)
        stub.stubbedSnapshotOutput = "OPSEK_SNAPSHOT \(snapshot.id.path)\r"
        let found = try await create()
        XCTAssertEqual(found?.id, snapshot.id)
        backup.stubbedSnapshots = [makeSnapshot(name: snapshot.id.lastPathComponent, restorable: false)]
        let unavailable = try await create()
        XCTAssertNil(unavailable)
    }

    func testRestoreWithoutSuccessSentinelSurfacesError() async {
        let backup = StubBackupService()
        // The streaming shell path cannot read the process exit code, so a run
        // that ends without the success sentinel (a crash or cancelled auth)
        // must be reported, not silently treated as a successful restore.
        backup.stubbedRestoreChunks = [
            .stdout("[INFO] starting rollback\n")
        ]
        let vm = makeViewModel(backup: backup)
        let snapshot = makeSnapshot(name: "backup_a", restorable: true)

        await vm.restore(snapshot)

        XCTAssertNotNil(vm.restoreError)
    }

    func testRestoreWithFailureSentinelSurfacesError() async {
        let backup = StubBackupService()
        backup.stubbedRestoreChunks = [
            .stdout("[INFO] starting rollback\n"),
            .stdout("OPSEK_ROLLBACK_FAILED: 2\n")
        ]
        let vm = makeViewModel(backup: backup)
        let snapshot = makeSnapshot(name: "backup_a", restorable: true)

        await vm.restore(snapshot)

        XCTAssertNotNil(vm.restoreError)
    }

    func testRestoreSurfacesErrorWithoutCrashing() async {
        let backup = StubBackupService()
        backup.stubbedRestoreError = NSError(
            domain: "test", code: 9,
            userInfo: [NSLocalizedDescriptionKey: "rollback exited 1"]
        )
        let vm = makeViewModel(backup: backup)
        let snapshot = makeSnapshot(name: "backup_a", restorable: true)

        await vm.restore(snapshot)

        XCTAssertEqual(vm.restoreError, "rollback exited 1")
        XCTAssertFalse(vm.isRestoring)
    }

    func testRefreshAppliesTheRetentionPeriodAndListsAfterAFailedPurge() async throws {
        let backup = StubBackupService()
        backup.stubbedSnapshots = [makeSnapshot(name: "backup_old", restorable: true)]
        backup.stubbedDeleteError = NSError(domain: "test", code: 9)
        let vm = makeViewModel(backup: backup)
        await vm.refresh()
        let days = Date().timeIntervalSince(try XCTUnwrap(backup.lastPurgeCutoff)) / 86_400
        XCTAssertEqual(days, Double(AppSettings.default.snapshotRetentionDays), accuracy: 0.1)
        XCTAssertEqual(vm.snapshots.count, 1)
        XCTAssertNil(vm.loadError)
        XCTAssertFalse(backup.didDeleteAll)
    }

    func testPurgeReportsCountWhenSomethingDeleted() async {
        let backup = StubBackupService()
        backup.stubbedDeletedURLs = [
            URL(fileURLWithPath: "/var/backups/macos_hardening/backup_a"),
            URL(fileURLWithPath: "/var/backups/macos_hardening/backup_b")
        ]
        let store = InMemorySettingsStore()
        let vm = makeViewModel(backup: backup, store: store)

        await vm.purgeAllSnapshots()

        XCTAssertNotNil(vm.purgeMessage)
        XCTAssertFalse(vm.isPurging)
    }

    func testPurgeReportsNothingWhenEmpty() async {
        let backup = StubBackupService()
        backup.stubbedDeletedURLs = []
        let vm = makeViewModel(backup: backup)

        await vm.purgeAllSnapshots()

        XCTAssertNotNil(vm.purgeMessage)
    }

    // MARK: - Helpers

    private func makeViewModel(
        backup: BackupServicing = StubBackupService(),
        hardener: HardeningApplying = StubHardener(),
        store: SettingsStoring = InMemorySettingsStore()
    ) -> SnapshotsViewModel {
        SnapshotsViewModel(
            listSnapshots: ListSnapshotsUseCase(backupService: backup),
            restoreSnapshot: RestoreSnapshotUseCase(backupService: backup),
            purgeAllSnapshots: PurgeAllSnapshotsUseCase(backupService: backup),
            purgeOldSnapshots: PurgeOldSnapshotsUseCase(backupService: backup),
            deleteSnapshot: DeleteSnapshotUseCase(backupService: backup),
            createSnapshot: CreateSnapshotUseCase(hardener: hardener, backupService: backup),
            settingsStore: store
        )
    }

    private func makeSnapshot(name: String, restorable: Bool) -> Snapshot {
        let id = URL(fileURLWithPath: "/var/backups/macos_hardening/\(name)")
        let rollback = restorable
            ? id.appendingPathComponent("rollback_hardening_00000000_000000.sh")
            : nil
        return Snapshot(
            id: id,
            timestamp: .distantPast,
            fileCount: restorable ? 3 : 0,
            totalSizeBytes: 1024,
            rollbackScriptPath: rollback
        )
    }
}
