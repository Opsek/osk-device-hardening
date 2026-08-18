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

    func testPurgeReportsCountWhenSomethingDeleted() async {
        let backup = StubBackupService()
        backup.stubbedDeletedURLs = [
            URL(fileURLWithPath: "/var/backups/macos_hardening/backup_a"),
            URL(fileURLWithPath: "/var/backups/macos_hardening/backup_b")
        ]
        let store = InMemorySettingsStore()
        let vm = makeViewModel(backup: backup, store: store)

        await vm.purgeAllSnapshots()

        XCTAssertEqual(vm.purgeMessage, "All restore points deleted.")
        XCTAssertFalse(vm.isPurging)
    }

    func testPurgeReportsNothingWhenEmpty() async {
        let backup = StubBackupService()
        backup.stubbedDeletedURLs = []
        let vm = makeViewModel(backup: backup)

        await vm.purgeAllSnapshots()

        XCTAssertNotNil(vm.purgeMessage)
        XCTAssertTrue(vm.purgeMessage!.lowercased().contains("no restore points"))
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
