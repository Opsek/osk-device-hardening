import Foundation

/// Which flow created a restore point. Persisted by the Data layer as a
/// `.opsek_kind` marker file inside the snapshot directory. Snapshots
/// created before the marker existed have no kind.
public enum SnapshotKind: String, Sendable, Equatable, CaseIterable {
    case manual
    case recommended
    case strict
    case custom
}
