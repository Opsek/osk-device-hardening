import Foundation

/// Aggregate produced by parsing the stdout of `main.sh --checks`.
/// Carries the per-row results plus precomputed counts so views don't
/// re-walk the list to render counters.
public struct SecurityAuditSummary: Sendable, Equatable {
    public let results: [SecurityCheckResult]
    public let timestamp: Date

    public init(results: [SecurityCheckResult], timestamp: Date = Date()) {
        self.results = results
        self.timestamp = timestamp
    }

    public var successCount: Int { results.filter { $0.level == .success }.count }
    public var warningCount: Int { results.filter { $0.level == .warning }.count }
    public var errorCount: Int { results.filter { $0.level == .error }.count }
    public var infoCount: Int { results.filter { $0.level == .info }.count }

    /// Number of results that contribute to the security score (success + warning + error).
    public var scoredCount: Int { successCount + warningCount + errorCount }

    public var isEmpty: Bool { results.isEmpty }
}
