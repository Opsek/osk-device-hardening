import Foundation

/// Streams the rollback execution for the given snapshot through the
/// `BackupServicing` repository, so the Snapshots view can render live
/// output while the rollback runs.
public struct RestoreSnapshotUseCase: Sendable {
    private let backupService: BackupServicing

    public init(backupService: BackupServicing) {
        self.backupService = backupService
    }

    public func callAsFunction(_ snapshot: Snapshot) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        backupService.restoreStreaming(snapshot)
    }
}
