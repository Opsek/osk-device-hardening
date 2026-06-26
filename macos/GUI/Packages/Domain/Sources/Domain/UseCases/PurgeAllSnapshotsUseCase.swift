import Foundation

/// Deletes every snapshot under the backup root. Returns the list of removed
/// snapshot URLs so the UI can show how many were purged. Unlike the age-based
/// purge, this removes all restore points regardless of their age, so the
/// caller must gate it behind an explicit confirmation.
public struct PurgeAllSnapshotsUseCase: Sendable {
    private let backupService: BackupServicing

    public init(backupService: BackupServicing) {
        self.backupService = backupService
    }

    public func callAsFunction() async throws -> [URL] {
        try await backupService.deleteAllSnapshots()
    }
}
