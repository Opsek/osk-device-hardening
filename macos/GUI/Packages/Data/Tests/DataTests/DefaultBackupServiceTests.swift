import XCTest
import Domain
@testable import Data

/// Captures shell invocations without executing them. Used by tests that
/// validate `BackupService.restore` dispatches the rollback script correctly.
final class CapturingShellService: ShellExecuting, @unchecked Sendable {
    private(set) var lastInvocation: ScriptInvocation?
    var stubbedResult: ScriptResult = ScriptResult(
        exitCode: 0,
        stdout: "",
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

final class DefaultBackupServiceTests: XCTestCase {
    private var fixtureRoot: URL!
    private var shell: CapturingShellService!
    private var service: DefaultBackupService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        fixtureRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ossec-backup-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fixtureRoot, withIntermediateDirectories: true)
        shell = CapturingShellService()
        service = DefaultBackupService(backupRoot: fixtureRoot, shell: shell)
    }

    override func tearDownWithError() throws {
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
        // The fixture includes the rollback script + 2 extra files written below.
        try "data1".write(to: snapshot.appendingPathComponent("file1.txt"), atomically: true, encoding: .utf8)
        try "data22".write(to: snapshot.appendingPathComponent("file2.txt"), atomically: true, encoding: .utf8)

        let snapshots = try await service.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        // 1 rollback + 2 files
        XCTAssertEqual(snapshots[0].fileCount, 3)
        XCTAssertGreaterThan(snapshots[0].totalSizeBytes, 0)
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
        XCTAssertEqual(invocation.executable.path, "/bin/bash")
        XCTAssertEqual(invocation.arguments, [rollback.path])
        XCTAssertEqual(invocation.workingDirectory?.path, snapshotDir.path)
        XCTAssertTrue(invocation.elevated)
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
}
