import Foundation

/// Metadata about a snapshot directory under /var/backups/macos_hardening/.
public struct Snapshot: Identifiable, Sendable, Hashable {
    /// Absolute path to the `backup_<ts>` directory.
    public let id: URL
    /// Parsed from the directory name (`backup_YYYYMMDD_HHMMSS`).
    public let timestamp: Date
    /// Recursive file count, computed on enumeration.
    public let fileCount: Int
    /// Cumulative file size in bytes.
    public let totalSizeBytes: Int64
    /// Path to `rollback_hardening_<ts>.sh` inside the snapshot, if present.
    /// `nil` when the snapshot was created in --dry-run mode or was interrupted.
    public let rollbackScriptPath: URL?

    public init(
        id: URL,
        timestamp: Date,
        fileCount: Int,
        totalSizeBytes: Int64,
        rollbackScriptPath: URL?
    ) {
        self.id = id
        self.timestamp = timestamp
        self.fileCount = fileCount
        self.totalSizeBytes = totalSizeBytes
        self.rollbackScriptPath = rollbackScriptPath
    }

    public var isRestorable: Bool { rollbackScriptPath != nil }
}
