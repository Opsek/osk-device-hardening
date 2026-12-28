import XCTest
import Domain
@testable import Data

/// Captures shell invocations without executing them.
final class CapturingShellService: ShellExecuting, @unchecked Sendable {
    private(set) var lastInvocation: ScriptInvocation?
    var stubbedResult: ScriptResult = ScriptResult(
        exitCode: 0,
        stdout: "OPSEK_ROLLBACK_OK\n",
        stderr: "",
        duration: .zero
    )
    var stubbedError: Error?

    func run(_ invocation: ScriptInvocation) async throws -> ScriptResult {
        lastInvocation = invocation
        if let stubbedError { throw stubbedError }
        return stubbedResult
    }

    func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

/// Records the streamed invocation and finishes immediately.
final class RecordingStreamShell: ShellExecuting, @unchecked Sendable {
    private(set) var lastInvocation: ScriptInvocation?

    func run(_ invocation: ScriptInvocation) async throws -> ScriptResult {
        lastInvocation = invocation
        return ScriptResult(exitCode: 0, stdout: "", stderr: "", duration: .zero)
    }

    func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        lastInvocation = invocation
        return AsyncThrowingStream { $0.finish() }
    }
}

final class DefaultBackupServiceTests: XCTestCase {
    private var fixtureRoot: URL!
    private var shell: CapturingShellService!
    private var service: DefaultBackupService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        fixtureRoot = TestFixtures.directory
            .appendingPathComponent("ossec-backup-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fixtureRoot, withIntermediateDirectories: true)
        shell = CapturingShellService()
        service = DefaultBackupService(backupRoot: fixtureRoot, shell: shell)
    }

    override func tearDownWithError() throws {
        // Some tests drop the fixture root to mode 000. Restore the mode so the
        // root can be removed.
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: fixtureRoot.path)
        try? FileManager.default.removeItem(at: fixtureRoot)
        try super.tearDownWithError()
    }

    // MARK: - listSnapshots

    func testEmptyRootReturnsEmptyList() async throws {
        let snapshots = try await service.listSnapshots()
        XCTAssertTrue(snapshots.isEmpty)
    }

    func testListSnapshotsParsesValidDirectoriesAndIgnoresInvalid() async throws {
        try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try makeSnapshot(name: "backup_20260201_153045", withRollback: false)
        try makeSnapshot(name: "not_a_backup", withRollback: false)
        try makeSnapshot(name: "backup_bad_format", withRollback: false)

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 2)
        // Newest first
        XCTAssertEqual(snapshots[0].id.lastPathComponent, "backup_20260201_153045")
        XCTAssertEqual(snapshots[1].id.lastPathComponent, "backup_20260101_120000")
    }

    func testSnapshotWithoutRollbackIsNotRestorable() async throws {
        try makeSnapshot(name: "backup_20260101_120000", withRollback: false)
        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertFalse(snapshots[0].isRestorable)
        XCTAssertNil(snapshots[0].rollbackScriptPath)
    }

    func testSnapshotWithRollbackIsRestorable() async throws {
        try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertTrue(snapshots[0].isRestorable)
        XCTAssertEqual(
            snapshots[0].rollbackScriptPath?.lastPathComponent,
            "rollback_hardening_20260101_120000.sh"
        )
    }

    func testSnapshotFileCountAndSizeReflectContents() async throws {
        let snapshot = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try "data1".write(to: snapshot.appendingPathComponent("file1.txt"), atomically: true, encoding: .utf8)
        try "data22".write(to: snapshot.appendingPathComponent("file2.txt"), atomically: true, encoding: .utf8)

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        // 1 rollback + 2 files
        XCTAssertEqual(snapshots[0].fileCount, 3)
        XCTAssertGreaterThan(snapshots[0].totalSizeBytes, 0)
    }

    // MARK: - .meta sidecar

    func testMetadataSidecarCountsWinOverEnumeration() async throws {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        // Dir holds 1 file, sidecar claims 42: the sidecar must win (the GUI
        // cannot count inside a 700 dir in production).
        try writeMeta(for: dir, "42|2048|rollback_hardening_20260101_120000.sh")

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertEqual(snapshots[0].fileCount, 42)
        XCTAssertEqual(snapshots[0].totalSizeBytes, 2048)
        XCTAssertTrue(snapshots[0].isRestorable)
        XCTAssertEqual(
            snapshots[0].rollbackScriptPath?.lastPathComponent,
            "rollback_hardening_20260101_120000.sh"
        )
    }

    func testMalformedMetadataFallsBackToEnumeration() async throws {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try writeMeta(for: dir, "not-a-valid-meta-line")

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        // Falls back to enumerating the test-readable directory: 1 rollback.
        XCTAssertEqual(snapshots[0].fileCount, 1)
    }

    func testMetadataSidecarFileIsNotListedAsSnapshot() async throws {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try writeMeta(for: dir, "1|512|rollback_hardening_20260101_120000.sh")

        let snapshots = try await service.listSnapshots()
        // The .meta file sitting in the root must not become a second ghost row.
        XCTAssertEqual(snapshots.count, 1)
    }

    // MARK: - .opsek_kind marker

    func testListSnapshotsReadsKindMarker() async throws {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try "recommended\n".write(
            to: dir.appendingPathComponent(".opsek_kind"), atomically: true, encoding: .utf8)
        try makeSnapshot(name: "backup_20260201_120000", withRollback: true)

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertNil(snapshots[0].kind, "No marker means no kind")
        XCTAssertEqual(snapshots[1].kind, .recommended)
    }

    func testListSnapshotsIgnoresUnknownKindMarker() async throws {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try "who-knows".write(
            to: dir.appendingPathComponent(".opsek_kind"), atomically: true, encoding: .utf8)

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertNil(snapshots[0].kind)
    }

    func testRecordKindWritesMarkerToNewestDirNearPlannedPath() async throws {
        // The real directory lands 7 seconds after the planned timestamp. The
        // old snapshot sits outside the 5 minute window and must not match.
        try makeSnapshot(name: "backup_20260101_120007", withRollback: true)
        try makeSnapshot(name: "backup_20250101_120000", withRollback: true)

        let planned = fixtureRoot.appendingPathComponent("backup_20260101_120000")
        await service.recordKind(.manual, near: planned)

        let marker = fixtureRoot
            .appendingPathComponent("backup_20260101_120007")
            .appendingPathComponent(".opsek_kind")
        XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "manual")

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.first?.kind, .manual)
        XCTAssertNil(snapshots.last?.kind)
    }

    func testScriptMarkerMustMatchTheFullListedPath() async throws {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let confirmed = await service.confirmedSnapshot(from: "OPSEK_SNAPSHOT \(dir.path)\r")
        XCTAssertEqual(confirmed?.id.path, dir.path)
        let other = await service.confirmedSnapshot(from: "OPSEK_SNAPSHOT /other/\(dir.lastPathComponent)\r")
        XCTAssertNil(other)
    }

    func testRecordKindPrioritizesConfirmedDirectoryOverANewerPoint() async throws {
        let confirmed = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        try makeSnapshot(name: "backup_20260101_120007", withRollback: true)
        await service.recordKind(.manual, near: confirmed)
        let snapshots = try await service.listSnapshots()
        XCTAssertNil(snapshots.first?.kind)
        XCTAssertEqual(snapshots.last?.kind, .manual)
    }

    func testRecordKindNoOpsWhenNothingNearby() async throws {
        try makeSnapshot(name: "backup_20200101_120000", withRollback: true)

        let planned = fixtureRoot.appendingPathComponent("backup_20260101_120000")
        await service.recordKind(.strict, near: planned)

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertNil(snapshots[0].kind)
    }

    func testListSnapshotsThrowsWhenRootUnreadable() async throws {
        try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        // Drop the root to 000 under a searchable parent. The directory read
        // then fails with a permission error that the user must repair.
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o000], ofItemAtPath: fixtureRoot.path)

        do {
            _ = try await service.listSnapshots()
            XCTFail("Expected backupRootInaccessible")
        } catch BackupError.backupRootInaccessible {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testListSnapshotsReturnsEmptyWhenParentNotSearchable() async throws {
        // Mirrors a new Mac: /var/backups is 700 root:wheel until the first Apply.
        let root = fixtureRoot.appendingPathComponent("macos_hardening", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let service = DefaultBackupService(backupRoot: root, shell: shell)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: fixtureRoot.path)

        let snapshots = try await service.listSnapshots()
        XCTAssertTrue(snapshots.isEmpty)
    }

    func testListSnapshotsThrowsWhenRootLockedUnderSearchableParent() async throws {
        let root = fixtureRoot.appendingPathComponent("macos_hardening", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let service = DefaultBackupService(backupRoot: root, shell: shell)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o000], ofItemAtPath: root.path)
        // tearDown restores only fixtureRoot. Unlock the root so removal works.
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: root.path)
        }

        do {
            _ = try await service.listSnapshots()
            XCTFail("Expected backupRootInaccessible")
        } catch BackupError.backupRootInaccessible {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - plannedSnapshotPath

    func testPlannedSnapshotPathMatchesScriptConvention() {
        var components = DateComponents()
        components.year = 2026
        components.month = 5
        components.day = 24
        components.hour = 13
        components.minute = 45
        components.second = 7
        let date = Calendar(identifier: .gregorian).date(from: components)!

        let url = service.plannedSnapshotPath(at: date)
        XCTAssertEqual(url.lastPathComponent, "backup_20260524_134507")
        XCTAssertEqual(url.deletingLastPathComponent().path, fixtureRoot.path)
    }

    // MARK: - restore

    func testRestoreThrowsWhenSnapshotHasNoRollback() async throws {
        let snapshot = Snapshot(
            id: fixtureRoot.appendingPathComponent("backup_20260101_120000"),
            timestamp: .distantPast,
            fileCount: 0,
            totalSizeBytes: 0,
            rollbackScriptPath: nil
        )
        do {
            try await service.restore(snapshot)
            XCTFail("Expected missingRollbackScript")
        } catch BackupError.missingRollbackScript {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertNil(shell.lastInvocation)
    }

    func testRestoreInvokesRollbackScriptWithElevation() async throws {
        let snapshotDir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let rollback = snapshotDir.appendingPathComponent("rollback_hardening_20260101_120000.sh")
        let snapshot = Snapshot(
            id: snapshotDir,
            timestamp: .now,
            fileCount: 1,
            totalSizeBytes: 0,
            rollbackScriptPath: rollback
        )

        try await service.restore(snapshot)

        let invocation = try XCTUnwrap(shell.lastInvocation)
        // Root runs the ownership guard, and the guard execs /bin/bash on the
        // rollback. The owner is always root (uid 0).
        XCTAssertEqual(invocation.executable.path, "/bin/sh")
        XCTAssertEqual(invocation.arguments, [
            "-c", DefaultBackupService.rollbackGuardScript, "opsek-restore",
            "0", fixtureRoot.path, rollback.path
        ])
        // The working directory must not be the snapshot dir. That dir is 700
        // and root-owned, so the non-root GUI cannot chdir into it and the
        // launch fails. The rollback resolves its own dir through BASH_SOURCE.
        XCTAssertNil(invocation.workingDirectory)
        XCTAssertTrue(invocation.elevated)
    }

    func testRestoreStreamingUsesTheSameGuard() async throws {
        let snapshotDir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let rollback = snapshotDir.appendingPathComponent("rollback_hardening_20260101_120000.sh")
        let snapshot = Snapshot(
            id: snapshotDir, timestamp: .now, fileCount: 1, totalSizeBytes: 0, rollbackScriptPath: rollback
        )
        let streamShell = RecordingStreamShell()
        let streamingService = DefaultBackupService(backupRoot: fixtureRoot, shell: streamShell)

        for try await _ in streamingService.restoreStreaming(snapshot) {}

        let invocation = try XCTUnwrap(streamShell.lastInvocation)
        XCTAssertEqual(invocation.executable.path, "/bin/sh")
        XCTAssertEqual(invocation.arguments.last, rollback.path)
        XCTAssertTrue(invocation.elevated)
    }

    func testRestoreRefusesASnapshotOutsideTheBackupRoot() async throws {
        // A snapshot value pointing somewhere else (for example a planted
        // directory) never reaches the elevated shell.
        let elsewhere = TestFixtures.directory
            .appendingPathComponent("planted-\(UUID().uuidString)/backup_20260101_120000")
        let snapshot = Snapshot(
            id: elsewhere,
            timestamp: .now,
            fileCount: 1,
            totalSizeBytes: 0,
            rollbackScriptPath: elsewhere.appendingPathComponent("rollback_hardening_20260101_120000.sh")
        )

        do {
            try await service.restore(snapshot)
            XCTFail("Expected restoreFailed")
        } catch BackupError.restoreFailed {
            // expected
        }
        XCTAssertNil(shell.lastInvocation)
    }

    func testRestoreIgnoresTheRollbackPathCarriedBySnapshot() async throws {
        let snapshotDir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let snapshot = Snapshot(
            id: snapshotDir,
            timestamp: .now,
            fileCount: 1,
            totalSizeBytes: 0,
            rollbackScriptPath: URL(fileURLWithPath: "/tmp/payload.sh")
        )

        try await service.restore(snapshot)

        let invocation = try XCTUnwrap(shell.lastInvocation)
        XCTAssertEqual(
            invocation.arguments.last,
            snapshotDir.appendingPathComponent("rollback_hardening_20260101_120000.sh").path
        )
    }

    // MARK: - Rollback guard (runs the real sh body, as the current user)

    /// Runs the guard script the way root would, with `owner` standing in
    /// for uid 0. Returns exit code and stderr.
    private func runGuard(owner: uid_t, root: URL, rollback: URL) throws -> (Int32, String) {
        let process = Process()
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": TestFixtures.directory.path]
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        let guardScript = DefaultBackupService.rollbackGuardScript
            .replacingOccurrences(of: "timeout=/etc/sudoers.d/timeout", with: #"timeout="$root/fixture-timeout""#)
        process.arguments = ["-c", guardScript, "opsek-restore",
                             String(owner), root.path, rollback.path]
        let stderr = Pipe()
        process.standardError = stderr
        process.standardOutput = Pipe()
        try process.run()
        process.waitUntilExit()
        let text = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (process.terminationStatus, text)
    }

    private func makeGuardFixture() throws -> URL {
        let dir = try makeSnapshot(name: "backup_20260101_120000", withRollback: false)
        let rollback = dir.appendingPathComponent("rollback_hardening_20260101_120000.sh")
        try "#!/bin/bash\nexit 42\n".write(to: rollback, atomically: true, encoding: .utf8)
        for (path, mode) in [(fixtureRoot.path, 0o755), (dir.path, 0o700), (rollback.path, 0o755)] {
            try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: path)
        }
        return rollback
    }

    func testGuardRunsTheRollbackWhenTheChainIsLocked() throws {
        let rollback = try makeGuardFixture()
        let (status, stderr) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 42, stderr)
    }

    func testGuardRejectsLegacyScriptThatCouldDeleteAnUncapturedTimeout() throws {
        let rollback = try makeGuardFixture()
        // The legacy deletion is a comment. No real sudoers file is accessed.
        try "#!/bin/bash\n# rm -f /etc/sudoers.d/timeout\nexit 42\n".write(
            to: rollback, atomically: false, encoding: .utf8)
        try "original".write(to: fixtureRoot.appendingPathComponent("fixture-timeout"),
            atomically: false, encoding: .utf8)
        let (status, stderr) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 97, stderr)
        XCTAssertTrue(stderr.contains("sudo timeout"), stderr)
    }

    func testGuardLetsALegacyScriptRemoveTheTimeoutThatStrictWrote() throws {
        let rollback = try makeGuardFixture()
        try "#!/bin/bash\n# rm -f /etc/sudoers.d/timeout\nexit 42\n".write(
            to: rollback, atomically: false, encoding: .utf8)
        let timeout = fixtureRoot.appendingPathComponent("fixture-timeout")
        try "Defaults timestamp_timeout=0\n".write(to: timeout, atomically: false, encoding: .utf8)
        var (status, stderr) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 42, stderr)

        try "Defaults timestamp_timeout=0\nDefaults insults\n".write(to: timeout, atomically: false, encoding: .utf8)
        (status, stderr) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 97, stderr)
    }

    func testGuardRefusesFilesNotOwnedByTheExpectedOwner() throws {
        let rollback = try makeGuardFixture()
        // The fixtures belong to the test user, not root.
        let (status, stderr) = try runGuard(owner: 0, root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 97)
        XCTAssertTrue(stderr.contains("Refusing to restore"), stderr)
    }

    func testGuardRefusesAWritableSnapshotDirectory() throws {
        let rollback = try makeGuardFixture()
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o777], ofItemAtPath: rollback.deletingLastPathComponent().path)
        let (status, _) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 97)
    }

    func testGuardRefusesAGroupWritableRollback() throws {
        let rollback = try makeGuardFixture()
        try FileManager.default.setAttributes([.posixPermissions: 0o775], ofItemAtPath: rollback.path)
        let (status, _) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 97)
    }

    func testGuardRefusesASymlinkedRollback() throws {
        let rollback = try makeGuardFixture()
        let payload = fixtureRoot.appendingPathComponent("payload.sh")
        try "#!/bin/bash\nexit 0\n".write(to: payload, atomically: true, encoding: .utf8)
        try FileManager.default.removeItem(at: rollback)
        try FileManager.default.createSymbolicLink(at: rollback, withDestinationURL: payload)
        let (status, _) = try runGuard(owner: getuid(), root: fixtureRoot, rollback: rollback)
        XCTAssertEqual(status, 97)
    }

    func testGuardRefusesARollbackOutsideTheRoot() throws {
        let rollback = try makeGuardFixture()
        let otherRoot = fixtureRoot.appendingPathComponent("other", isDirectory: true)
        try FileManager.default.createDirectory(at: otherRoot, withIntermediateDirectories: true)
        let (status, stderr) = try runGuard(owner: getuid(), root: otherRoot, rollback: rollback)
        XCTAssertEqual(status, 97)
        XCTAssertTrue(stderr.contains("is not inside"), stderr)
    }

    func testRestoreProceedsWhenSnapshotDirNotReadable() async throws {
        // A 700 root-owned snapshot dir is unreadable to the GUI. Restore must
        // dispatch the elevated rollback instead of failing fast. A missing dir
        // stands in for "not readable".
        let snapshotDir = fixtureRoot.appendingPathComponent("backup_20260101_120000")
        let rollback = snapshotDir.appendingPathComponent("rollback_hardening_20260101_120000.sh")
        let snapshot = Snapshot(
            id: snapshotDir,
            timestamp: .now,
            fileCount: 3,
            totalSizeBytes: 100,
            rollbackScriptPath: rollback
        )

        // Does not throw even though the script is not visible here.
        try await service.restore(snapshot)

        let invocation = try XCTUnwrap(shell.lastInvocation)
        XCTAssertEqual(invocation.arguments.last, rollback.path)
        XCTAssertTrue(invocation.elevated)
    }

    func testRestoreRejectsUnconfirmedOrPartialOutputEvenOnExitZero() async throws {
        try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let snapshots = try await service.listSnapshots()
        let snapshot = try XCTUnwrap(snapshots.first)
        for stdout in ["", "OPSEK_ROLLBACK_PARTIAL restore_failures=0 revert_warnings=1"] {
            shell.stubbedResult = ScriptResult(exitCode: 0, stdout: stdout, stderr: "", duration: .zero)
            do {
                try await service.restore(snapshot)
                XCTFail("An incomplete restore must not return success")
            } catch BackupError.restoreFailed { }
        }
    }

    func testRestorePropagatesNonZeroExit() async throws {
        let snapshotDir = try makeSnapshot(name: "backup_20260101_120000", withRollback: true)
        let rollback = snapshotDir.appendingPathComponent("rollback_hardening_20260101_120000.sh")
        let snapshot = Snapshot(
            id: snapshotDir,
            timestamp: .now,
            fileCount: 1,
            totalSizeBytes: 0,
            rollbackScriptPath: rollback
        )
        shell.stubbedResult = ScriptResult(exitCode: 7, stdout: "", stderr: "boom", duration: .zero)

        do {
            try await service.restore(snapshot)
            XCTFail("Expected restoreFailed")
        } catch BackupError.restoreFailed(let message) {
            XCTAssertTrue(message.contains("7"))
            XCTAssertTrue(message.contains("boom"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - deleteSnapshots

    func testDeleteSnapshotsNoOpsWhenNothingStale() async throws {
        try makeSnapshot(name: "backup_20990101_120000", withRollback: true)
        let cutoff = isoDate("2020-01-01T00:00:00Z")
        let deleted = try await service.deleteSnapshots(olderThan: cutoff)
        XCTAssertTrue(deleted.isEmpty)
        XCTAssertNil(shell.lastInvocation, "No stale snapshots. must not invoke rm")
    }

    func testDeleteSnapshotsTargetsStaleOnly() async throws {
        try makeSnapshot(name: "backup_20200101_120000", withRollback: true)
        try makeSnapshot(name: "backup_20200201_120000", withRollback: true)
        try makeSnapshot(name: "backup_20990101_120000", withRollback: true)

        let cutoff = isoDate("2026-01-01T00:00:00Z")
        let deleted = try await service.deleteSnapshots(olderThan: cutoff)

        XCTAssertEqual(deleted.count, 2)
        let invocation = try XCTUnwrap(shell.lastInvocation)
        XCTAssertEqual(invocation.executable.path, "/bin/rm")
        XCTAssertTrue(invocation.elevated)
        XCTAssertEqual(invocation.arguments.prefix(2), ["-rf", "--"])
        // Each stale snapshot contributes two argv elements: its directory and
        // the sibling .meta sidecar. Two stale snapshots => 2 + (2 * 2) = 6.
        XCTAssertEqual(invocation.arguments.count, 6)
        let suppliedPaths = Set(invocation.arguments.dropFirst(2))
        XCTAssertTrue(suppliedPaths.allSatisfy { $0.hasPrefix(fixtureRoot.path + "/") })
        let staleDir = fixtureRoot.appendingPathComponent("backup_20200101_120000").path
        XCTAssertTrue(suppliedPaths.contains(staleDir))
        XCTAssertTrue(suppliedPaths.contains(staleDir + ".meta"))
    }

    func testDeleteSnapshotsKeepsSpecialCharsInsidePathArg() async throws {
        // Despite the test name, no path here has special characters. The
        // parser accepts only the backup_YYYYMMDD_HHMMSS form, and the
        // fixture root has no spaces. The test checks that each purge target
        // is its own argv element after `-rf --`.
        try makeSnapshot(name: "backup_20200101_120000", withRollback: true)
        let cutoff = isoDate("2026-01-01T00:00:00Z")
        _ = try await service.deleteSnapshots(olderThan: cutoff)

        let invocation = try XCTUnwrap(shell.lastInvocation)
        let pathArgs = Array(invocation.arguments.dropFirst(2))
        // One stale snapshot => its directory plus the .meta sidecar, each a
        // discrete argv element, never a single concatenated string.
        XCTAssertEqual(pathArgs.count, 2)
        XCTAssertEqual(pathArgs[0], fixtureRoot.appendingPathComponent("backup_20200101_120000").path)
        XCTAssertEqual(pathArgs[1], fixtureRoot.appendingPathComponent("backup_20200101_120000").path + ".meta")
    }

    func testDeleteSnapshotsPropagatesNonZeroExit() async throws {
        try makeSnapshot(name: "backup_20200101_120000", withRollback: true)
        let cutoff = isoDate("2026-01-01T00:00:00Z")
        shell.stubbedResult = ScriptResult(exitCode: 1, stdout: "", stderr: "permission denied", duration: .zero)

        do {
            _ = try await service.deleteSnapshots(olderThan: cutoff)
            XCTFail("Expected purgeFailed")
        } catch BackupError.purgeFailed(let message) {
            XCTAssertTrue(message.contains("permission denied"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - acceptablePurgeCandidates safety filter

    func testAcceptablePurgeCandidatesAcceptsPathsUnderRoot() {
        let root = URL(fileURLWithPath: "/var/backups/macos_hardening")
        let result = DefaultBackupService.acceptablePurgeCandidates(
            snapshots: [
                URL(fileURLWithPath: "/var/backups/macos_hardening/backup_a"),
                URL(fileURLWithPath: "/var/backups/macos_hardening/backup_b")
            ],
            under: root
        )
        XCTAssertEqual(result.map(\.path).sorted(), [
            "/var/backups/macos_hardening/backup_a",
            "/var/backups/macos_hardening/backup_b"
        ])
    }

    func testAcceptablePurgeCandidatesRejectsRoot() {
        let root = URL(fileURLWithPath: "/var/backups/macos_hardening")
        let result = DefaultBackupService.acceptablePurgeCandidates(
            snapshots: [URL(fileURLWithPath: "/")],
            under: root
        )
        XCTAssertTrue(result.isEmpty)
    }

    func testAcceptablePurgeCandidatesRejectsParentEscape() {
        let root = URL(fileURLWithPath: "/var/backups/macos_hardening")
        let result = DefaultBackupService.acceptablePurgeCandidates(
            snapshots: [URL(fileURLWithPath: "/var/backups/macos_hardening/../../../etc")],
            under: root
        )
        // standardizedFileURL collapses the `..` segments, so the escaped path
        // no longer lives under the root prefix and the candidate gets dropped.
        XCTAssertTrue(result.isEmpty)
    }

    func testAcceptablePurgeCandidatesRejectsPrefixCousin() {
        let root = URL(fileURLWithPath: "/var/backups/macos_hardening")
        let result = DefaultBackupService.acceptablePurgeCandidates(
            snapshots: [URL(fileURLWithPath: "/var/backups/macos_hardeningXYZ/backup_a")],
            under: root
        )
        // Without the trailing "/" guard, "macos_hardeningXYZ" would match
        // by string prefix. The "/" suffix limits matches to proper children.
        XCTAssertTrue(result.isEmpty)
    }

    func testAcceptablePurgeCandidatesRejectsExactRoot() {
        let root = URL(fileURLWithPath: "/var/backups/macos_hardening")
        let result = DefaultBackupService.acceptablePurgeCandidates(
            snapshots: [root],
            under: root
        )
        // The root itself must never be deleted, only proper children.
        XCTAssertTrue(result.isEmpty)
    }

    func testAcceptablePurgeCandidatesLogsRejection() {
        let root = URL(fileURLWithPath: "/var/backups/macos_hardening")
        var rejected: [String] = []
        let result = DefaultBackupService.acceptablePurgeCandidates(
            snapshots: [
                URL(fileURLWithPath: "/var/backups/macos_hardening/backup_a"),
                URL(fileURLWithPath: "/etc/passwd")
            ],
            under: root,
            log: { rejected.append($0) }
        )
        XCTAssertEqual(result.map(\.path), ["/var/backups/macos_hardening/backup_a"])
        XCTAssertEqual(rejected, ["/etc/passwd"])
    }

    // MARK: - parseSnapshotName (private helper exposed via @testable)

    func testParseSnapshotNameAcceptsValidName() {
        let parsed = DefaultBackupService.parseSnapshotName("backup_20260101_120000")
        XCTAssertEqual(parsed?.date, "20260101")
        XCTAssertEqual(parsed?.time, "120000")
    }

    func testParseSnapshotNameRejectsInvalid() {
        XCTAssertNil(DefaultBackupService.parseSnapshotName("backup_xx"))
        XCTAssertNil(DefaultBackupService.parseSnapshotName("backup_2026_120000"))
        XCTAssertNil(DefaultBackupService.parseSnapshotName("backup_20260101_12000a"))
        XCTAssertNil(DefaultBackupService.parseSnapshotName("not_backup_20260101_120000"))
    }

    // MARK: - Helpers

    private func isoDate(_ string: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: string) ?? .distantPast
    }

    @discardableResult
    private func makeSnapshot(name: String, withRollback: Bool) throws -> URL {
        let dir = fixtureRoot.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if withRollback {
            let parsed = DefaultBackupService.parseSnapshotName(name) ?? (date: "00000000", time: "000000")
            let rollback = dir.appendingPathComponent("rollback_hardening_\(parsed.date)_\(parsed.time).sh")
            try "#!/bin/bash\nexit 0\n".write(to: rollback, atomically: true, encoding: .utf8)
        }
        return dir
    }

    /// Writes a `<dir>.meta` sidecar next to a snapshot directory.
    private func writeMeta(for snapshotDir: URL, _ contents: String) throws {
        let metaURL = URL(fileURLWithPath: snapshotDir.path + ".meta")
        try (contents + "\n").write(to: metaURL, atomically: true, encoding: .utf8)
    }
}
