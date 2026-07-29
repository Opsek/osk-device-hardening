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

    /// Results that contribute to the score. The raw `results` array also
    /// carries `.info` narration lines ("Checking FileVault compliance"),
    /// which visualizations must not render as ticks or rows.
    public var scoredResults: [SecurityCheckResult] {
        results.filter { $0.level != .info }
    }

    public var isEmpty: Bool { results.isEmpty }

    // MARK: - Per-category breakdown

    /// Scored pass/total for one dashboard category. `passed` counts
    /// `.success`; `total` counts everything scored (success + warning +
    /// error). `.info` rows are excluded, matching the score computation.
    public struct CategoryBreakdown: Sendable, Equatable {
        public let group: ModuleGroup
        public let passed: Int
        public let total: Int
        /// Warnings + errors, i.e. what the category card surfaces as issues.
        public var issues: Int { total - passed }

        public init(group: ModuleGroup, passed: Int, total: Int) {
            self.group = group
            self.passed = passed
            self.total = total
        }
    }

    /// Breakdown for the four dashboard categories, in `ModuleGroup.ordinal`
    /// order. Categories with no matching checks are still present (0/0) so
    /// the bento grid keeps a stable shape.
    public var categoryBreakdowns: [CategoryBreakdown] {
        ModuleGroup.allCases
            .sorted { $0.ordinal < $1.ordinal }
            .map { group in
                let scoped = results.filter { $0.category == group && $0.level != .info }
                return CategoryBreakdown(
                    group: group,
                    passed: scoped.filter { $0.level == .success }.count,
                    total: scoped.count
                )
            }
    }

    /// Scored results for one category, failures first so tables and detail
    /// sheets lead with what needs attention.
    public func results(in group: ModuleGroup) -> [SecurityCheckResult] {
        results
            .filter { $0.category == group && $0.level != .info }
            .sorted { lhs, rhs in
                if lhs.level != rhs.level {
                    return levelRank(lhs.level) < levelRank(rhs.level)
                }
                return lhs.message < rhs.message
            }
    }

    private func levelRank(_ level: SecurityCheckLevel) -> Int {
        switch level {
        case .error: return 0
        case .warning: return 1
        case .success: return 2
        case .info: return 3
        }
    }
}
