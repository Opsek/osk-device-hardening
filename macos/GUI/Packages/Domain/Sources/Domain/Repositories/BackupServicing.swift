import Foundation

/// Provides snapshot enumeration and restoration backed by the existing
/// /var/backups/macos_hardening/ tree created by the hardening scripts.
public protocol BackupServicing: Sendable {
    /// Enumerates snapshot directories under the backup root. Newest-first.
    func listSnapshots() async throws -> [Snapshot]

    /// Computes where the next backup would land for a run starting at `date`.
    /// Used by the pre-apply modal to display the path before the user confirms.
    func plannedSnapshotPath(at date: Date) -> URL

    /// Invokes `rollback_hardening_<ts>.sh` from the snapshot via an elevated
    /// shell call. Throws if the snapshot has no rollback script attached.
    func restore(_ snapshot: Snapshot) async throws
}

public enum BackupError: Error, Sendable, Equatable {
    case backupRootMissing(URL)
    case invalidSnapshotName(String)
    case missingRollbackScript(URL)
    case restoreFailed(message: String)
}
