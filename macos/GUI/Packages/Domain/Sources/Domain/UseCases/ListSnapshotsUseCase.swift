import Foundation

/// Returns the list of available snapshots, newest first.
/// Pure delegation in Phase 1; Phase 3 will add filtering and pagination.
public struct ListSnapshotsUseCase: Sendable {
    private let backupService: BackupServicing

    public init(backupService: BackupServicing) {
        self.backupService = backupService
    }

    public func callAsFunction() async throws -> [Snapshot] {
        try await backupService.listSnapshots()
    }
}
