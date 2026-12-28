import Foundation

/// Captures the current system state as a standalone restore point, without
/// applying any hardening. Backs the "Create a point" button on the Restore
/// points tab so users can save a checkpoint on demand.
public struct CreateSnapshotUseCase: Sendable {
    private let hardener: HardeningApplying
    private let backupService: BackupServicing

    public init(hardener: HardeningApplying, backupService: BackupServicing) {
        self.hardener = hardener
        self.backupService = backupService
    }

    @discardableResult
    public func callAsFunction() async throws -> Snapshot? {
        let stdout = try await hardener.createSnapshot()
        guard let snapshot = await backupService.confirmedSnapshot(from: stdout) else { return nil }
        await backupService.recordKind(.manual, near: snapshot.id)
        return snapshot
    }
}
