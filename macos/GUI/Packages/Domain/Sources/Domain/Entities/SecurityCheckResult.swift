import Foundation

/// One row parsed from the `--checks` stdout. Each line that matches the
/// expected `[timestamp] [LEVEL] message` shape becomes a result; lines that
/// don't match are ignored.
public struct SecurityCheckResult: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let level: SecurityCheckLevel
    /// Human-readable message, ANSI-stripped, without the timestamp / level prefix.
    public let message: String
    /// When parsable, the timestamp emitted by the script. May be nil for
    /// lines whose prefix was unusual.
    public let timestamp: Date?

    public init(
        id: UUID = UUID(),
        level: SecurityCheckLevel,
        message: String,
        timestamp: Date? = nil
    ) {
        self.id = id
        self.level = level
        self.message = message
        self.timestamp = timestamp
    }
}

/// Two SecurityCheckResults are considered equal regardless of generated id -
/// only the parsed content matters for diffs and tests.
public extension SecurityCheckResult {
    static func == (lhs: SecurityCheckResult, rhs: SecurityCheckResult) -> Bool {
        lhs.level == rhs.level && lhs.message == rhs.message && lhs.timestamp == rhs.timestamp
    }
}
