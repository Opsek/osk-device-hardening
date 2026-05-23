import Foundation

/// User preference for what happens when a mutation is applied without
/// asking again. `createSnapshot` is the safer default.
public enum BackupBehavior: String, Sendable, Codable, CaseIterable {
    case createSnapshot
    case skipSnapshot
}
