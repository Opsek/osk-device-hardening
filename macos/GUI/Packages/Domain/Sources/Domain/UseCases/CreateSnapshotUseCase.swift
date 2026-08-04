import Foundation

/// Captures the current system state as a standalone restore point, without
/// applying any hardening. Backs the "Create a point" button on the Restore
/// points tab so users can save a checkpoint on demand.
public struct CreateSnapshotUseCase: Sendable {
    /// What the creation run produced. `snapshot` is the restore point found
    /// on disk after the run (matched near the planned path); it can be nil
    /// when the follow-up listing fails, in which case callers fall back to
    /// `plannedPath` for display.
    public struct Outcome: Sendable {
        public let snapshot: Snapshot?
        public let plannedPath: URL

        public init(snapshot: Snapshot?, plannedPath: URL) {
            self.snapshot = snapshot
            self.plannedPath = plannedPath
        }
    }

    private let hardener: HardeningApplying
    private let backupService: BackupServicing

    public init(hardener: HardeningApplying, backupService: BackupServicing) {
        self.hardener = hardener
        self.backupService = backupService
    }

    @discardableResult
    public func callAsFunction() async throws -> Outcome {
        let plannedAt = Date()
        let plannedPath = backupService.plannedSnapshotPath(at: plannedAt)

        try await hardener.createSnapshot()

        // Mark the new directory as a manual point. Best-effort: the marker
        // is display metadata, so a failure must not fail the creation.
        await backupService.recordKind(.manual, near: plannedPath)

        // The script stamps the directory with its own clock, so it can sit a
        // few seconds after the planned path. Newest within 5 minutes wins
        // (the listing is newest-first).
        let created = (try? await backupService.listSnapshots())?
            .first { abs($0.timestamp.timeIntervalSince(plannedAt)) <= 300 }
        return Outcome(snapshot: created, plannedPath: plannedPath)
    }
}
