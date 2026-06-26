import Foundation

/// Returns the list of available snapshots, newest first.
public struct ListSnapshotsUseCase: Sendable {
    private let backupService: BackupServicing

    public init(backupService: BackupServicing) {
        self.backupService = backupService
    }

    public func callAsFunction() async throws -> [Snapshot] {
        try await backupService.listSnapshots()
    }
}
