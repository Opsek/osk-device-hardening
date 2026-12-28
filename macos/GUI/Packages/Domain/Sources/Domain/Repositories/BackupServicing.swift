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

    /// Streaming variant of `restore` so the Snapshots UI can render the live
    /// rollback output instead of waiting silently for completion.
    func restoreStreaming(_ snapshot: Snapshot) -> AsyncThrowingStream<ScriptOutputChunk, Error>

    /// Deletes snapshot directories older than the given cut-off date.
    /// Returns the URLs of removed snapshots so the UI can confirm what was
    /// purged. May require elevation if snapshots were created under root.
    func deleteSnapshots(olderThan date: Date) async throws -> [URL]

    /// Deletes a single snapshot directory (and its `.meta` sidecar). Elevated,
    /// because snapshot directories are root-owned. Throws if the snapshot path
    /// does not live under the backup root.
    func deleteSnapshot(_ snapshot: Snapshot) async throws

    /// Deletes every snapshot directory under the backup root (and each
    /// `.meta` sidecar) in a single elevated call. Returns the URLs removed so
    /// the UI can confirm the count. Same path-safety contract as the age-based
    /// purge: only ever removes paths that standardize to under the backup root.
    func deleteAllSnapshots() async throws -> [URL]

    /// Records which flow created the snapshot whose directory was planned at
    /// `plannedPath`. The real directory may differ by a few seconds of
    /// timestamp, so implementations match the newest backup_* directory whose
    /// creation time is within 5 minutes of the planned one. No-op on failure.
    func recordKind(_ kind: SnapshotKind, near plannedPath: URL) async
}

public extension BackupServicing {
    /// Trust a unique script marker only when the listing confirms a restore point there.
    func confirmedSnapshot(from stdout: String) async -> Snapshot? {
        let marker = "OPSEK_SNAPSHOT "
        let paths = stdout.split(whereSeparator: \.isNewline)
            .filter { $0.hasPrefix(marker) }
            .map { String($0.dropFirst(marker.count)) }
        guard paths.count == 1, let snapshots = try? await listSnapshots() else { return nil }
        return snapshots.first { $0.id.path == paths[0] && $0.isRestorable }
    }

    /// Kind recording is best-effort metadata. Conformers that do not persist
    /// snapshot kinds (test stubs, previews) inherit this no-op so the marker
    /// stays optional across the board.
    func recordKind(_ kind: SnapshotKind, near plannedPath: URL) async {}
}

public enum BackupError: Error, Sendable, Equatable, LocalizedError {
    case backupRootMissing(URL)
    case backupRootInaccessible(URL)
    case invalidSnapshotName(String)
    case missingRollbackScript(URL)
    case restoreFailed(message: String)
    case purgeFailed(message: String)

    public var errorDescription: String? {
        switch self {
        case .backupRootMissing(let url):
            return "Backup root not found at \(url.path)."
        case .backupRootInaccessible(let url):
            return "Snapshots may exist but the folder at \(url.path) is not readable yet. Run a hardening Apply once, or run sudo ./install.sh, to repair its permissions."
        case .invalidSnapshotName(let name):
            return "Snapshot folder name does not match the expected backup_YYYYMMDD_HHMMSS format: \(name)"
        case .missingRollbackScript(let url):
            return "Rollback script not found for snapshot at \(url.path). It may have been created in dry-run mode."
        case .restoreFailed(let message):
            return "Restore failed: \(message)"
        case .purgeFailed(let message):
            return "Could not purge old snapshots: \(message)"
        }
    }
}
