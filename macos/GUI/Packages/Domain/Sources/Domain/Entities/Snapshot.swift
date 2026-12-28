import Foundation

/// Metadata about a snapshot directory under /var/backups/macos_hardening/.
public struct Snapshot: Identifiable, Sendable, Hashable {
    /// Absolute path to the `backup_<ts>` directory.
    public let id: URL
    /// Parsed from the directory name (`backup_YYYYMMDD_HHMMSS`).
    public let timestamp: Date
    /// Recursive file count, computed on enumeration.
    public let fileCount: Int
    public let totalSizeBytes: Int64
    /// Path to `rollback_hardening_<ts>.sh` inside the snapshot, if present.
    /// `nil` when the snapshot was created in dry-run mode or was interrupted.
    public let rollbackScriptPath: URL?
    /// The flow that created this restore point, read from the `.opsek_kind`
    /// marker inside the directory. `nil` when the marker is absent,
    /// unreadable or names an unknown kind.
    public let kind: SnapshotKind?

    public init(
        id: URL,
        timestamp: Date,
        fileCount: Int,
        totalSizeBytes: Int64,
        rollbackScriptPath: URL?,
        kind: SnapshotKind? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.fileCount = fileCount
        self.totalSizeBytes = totalSizeBytes
        self.rollbackScriptPath = rollbackScriptPath
        self.kind = kind
    }

    public var isRestorable: Bool { rollbackScriptPath != nil }
}

/// Both streaming and synchronous restores require one terminal stdout marker.
public enum RollbackOutcome: Sendable, Equatable {
    case success, partial, failed, unconfirmed

    public init(stdout: String) {
        let lines = stdout.split(whereSeparator: \.isNewline)
        let markers = lines.filter { $0.hasPrefix("OPSEK_ROLLBACK_") }
        if markers.contains(where: { $0.hasPrefix("OPSEK_ROLLBACK_FAILED") }) {
            self = .failed
            return
        }
        guard markers.count == 1, let terminal = markers.first, terminal == lines.last else {
            self = .unconfirmed
            return
        }
        if terminal == "OPSEK_ROLLBACK_PARTIAL" || terminal.hasPrefix("OPSEK_ROLLBACK_PARTIAL ") {
            self = .partial
        } else if terminal == "OPSEK_ROLLBACK_OK" {
            // Older rollback scripts could report OK despite failed journal commands.
            let warnings = lines.contains {
                $0.contains("System toggles reverted:") && $0.contains("(warnings:") && !$0.contains("(warnings: 0)")
            }
            self = warnings ? .partial : .success
        } else {
            self = .unconfirmed
        }
    }
}
