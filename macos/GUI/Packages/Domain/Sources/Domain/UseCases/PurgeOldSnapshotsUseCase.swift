import Foundation

/// Deletes snapshots older than `settings.snapshotRetentionDays`. Returns
/// the list of removed snapshot URLs so the UI can show what was purged.
public struct PurgeOldSnapshotsUseCase: Sendable {
    private let backupService: BackupServicing

    public init(backupService: BackupServicing) {
        self.backupService = backupService
    }

    public func callAsFunction(
        retentionDays: Int,
        now: Date = Date()
    ) async throws -> [URL] {
        guard retentionDays > 0 else { return [] }
        let cutoff = Calendar(identifier: .gregorian).date(
            byAdding: .day,
            value: -retentionDays,
            to: now
        ) ?? now
        return try await backupService.deleteSnapshots(olderThan: cutoff)
    }
}
