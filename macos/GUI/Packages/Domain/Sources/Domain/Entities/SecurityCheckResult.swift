import Foundation

/// One row parsed from the `--checks` stdout. Each line that matches the
/// expected `[timestamp] [LEVEL] message` shape becomes a result. Lines that
/// don't match are ignored.
public struct SecurityCheckResult: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let level: SecurityCheckLevel
    /// Human-readable message, ANSI-stripped, without the timestamp / level prefix.
    public let message: String
    /// When parsable, the timestamp emitted by the script. May be nil for
    /// lines whose prefix was unusual.
    public let timestamp: Date?
    /// Impact bucket used by the scoring engine to weight this check.
    /// Defaults to `.unknown` (weight 1.0) so call sites that don't set it
    /// fall back to flat weighting.
    public let criticality: CheckCriticality
    /// Dashboard category inferred from the message (see
    /// `CheckCategoryCatalog`). Nil when no rule matches. Such rows still
    /// count toward the overall score but are absent from the per-category
    /// breakdown.
    public let category: ModuleGroup?

    public init(
        id: UUID = UUID(),
        level: SecurityCheckLevel,
        message: String,
        timestamp: Date? = nil,
        criticality: CheckCriticality = .unknown,
        category: ModuleGroup? = nil
    ) {
        self.id = id
        self.level = level
        self.message = message
        self.timestamp = timestamp
        self.criticality = criticality
        self.category = category
    }
}

/// Two `SecurityCheckResult` values are equal regardless of the generated id.
/// Only the parsed content matters for diffs and tests.
public extension SecurityCheckResult {
    static func == (lhs: SecurityCheckResult, rhs: SecurityCheckResult) -> Bool {
        lhs.level == rhs.level
            && lhs.message == rhs.message
            && lhs.timestamp == rhs.timestamp
            && lhs.criticality == rhs.criticality
            && lhs.category == rhs.category
    }
}
