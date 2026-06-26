import Foundation

/// Pure function that turns a `SecurityAuditSummary` into a 0-100 score.
/// Isolated as a Use Case so the scoring rule can evolve without touching
/// the UI or the parser.
///
/// Scoring rule (criticality-weighted):
///
/// Each scored result contributes a level base × criticality weight:
///   - level base: success = 1.0, warning = 0.5, error = 0.0
///   - criticality weight: critical = 3.0, important = 2.0,
///     cosmetic = 1.0, unknown = 1.0
///
/// `score = round(Σ(level_base × criticality_weight) / Σ(criticality_weight) × 100)`
///
/// A failing FileVault (critical) moves the score 3× more than a failing
/// keyboard polish (cosmetic), so a single critical gap on an otherwise clean
/// machine drops the score visibly rather than getting diluted.
///
/// A result with `criticality == .unknown` carries weight 1.0, which collapses
/// the formula to a flat per-check average.
///
/// Returns `nil` for an empty audit so the dashboard can render "-" rather
/// than a misleading red 0/100.
public struct ComputeSecurityScoreUseCase: Sendable {
    public init() {}

    public func callAsFunction(_ summary: SecurityAuditSummary) -> Int? {
        let scored = summary.results.filter { $0.level != .info }
        guard !scored.isEmpty else { return nil }

        var weightedSum: Double = 0
        var maxPossible: Double = 0
        for result in scored {
            let criticalityWeight = result.criticality.weight
            weightedSum += levelBase(result.level) * criticalityWeight
            maxPossible += criticalityWeight
        }
        guard maxPossible > 0 else { return nil }

        let ratio = weightedSum / maxPossible
        return Int((ratio * 100).rounded())
    }

    private func levelBase(_ level: SecurityCheckLevel) -> Double {
        switch level {
        case .success: return 1.0
        case .warning: return 0.5
        case .error:   return 0.0
        case .info:    return 0.0  // filtered out above, defensive
        }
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
