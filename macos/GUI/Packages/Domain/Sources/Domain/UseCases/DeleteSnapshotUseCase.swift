import Foundation

/// Deletes a single snapshot directory. Lets the user remove snapshots one by
/// one from the Snapshots tab instead of relying only on the age-based purge.
public struct DeleteSnapshotUseCase: Sendable {
    private let backupService: BackupServicing

    public init(backupService: BackupServicing) {
        self.backupService = backupService
    }

    public func callAsFunction(_ snapshot: Snapshot) async throws {
        try await backupService.deleteSnapshot(snapshot)
    }
}
