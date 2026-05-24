import Foundation

/// Pure function that turns a `SecurityAuditSummary` into a 0-100 score.
/// Isolated as a Use Case so the scoring rule can evolve without touching
/// the UI or the parser.
///
/// Scoring rule (Phase 2 v1, intentionally simple and explainable):
///   - Each scored result (success / warning / error) contributes a weight:
///       success → 1.0
///       warning → 0.5
///       error   → 0.0
///   - Final score = round(weighted_sum / scored_count * 100)
///   - If there are no scored results (empty audit), the score is reported
///     as `nil` rather than 0, so the dashboard can render "—" instead of a
///     misleading red 0/100.
///
/// Criticality weighting per check (e.g. firewall counts more than esthetics)
/// is intentionally not yet applied — it requires a check identifier we don't
/// reliably extract today. It is the next iteration of this use case.
public struct ComputeSecurityScoreUseCase: Sendable {
    public init() {}

    public func callAsFunction(_ summary: SecurityAuditSummary) -> Int? {
        let total = summary.scoredCount
        guard total > 0 else { return nil }

        let weighted = Double(summary.successCount) * 1.0
                     + Double(summary.warningCount) * 0.5
                     + Double(summary.errorCount)   * 0.0
        let ratio = weighted / Double(total)
        return Int((ratio * 100).rounded())
    }
}

/// Coarse banding used by the UI (badge tint, menu bar shield color, etc.).
public enum SecurityScoreBand: Sendable, Equatable {
    case unknown        // no audit yet
    case strong         // ≥ 80
    case fair           // 50..79
    case weak           // < 50

    public init(score: Int?) {
        guard let score else {
            self = .unknown
            return
        }
        switch score {
        case 80...: self = .strong
        case 50...79: self = .fair
        default: self = .weak
        }
    }
}
