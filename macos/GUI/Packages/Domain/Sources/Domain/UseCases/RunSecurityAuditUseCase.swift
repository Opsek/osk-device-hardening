import Foundation

/// Triggers a fresh `main.sh --checks` run and returns the parsed summary
/// alongside the computed score.
public struct RunSecurityAuditUseCase: Sendable {
    public struct Output: Sendable, Equatable {
        public let summary: SecurityAuditSummary
        public let score: Int?

        public init(summary: SecurityAuditSummary, score: Int?) {
            self.summary = summary
            self.score = score
        }
    }

    private let auditor: SecurityAuditing
    private let computeScore: ComputeSecurityScoreUseCase

    public init(auditor: SecurityAuditing, computeScore: ComputeSecurityScoreUseCase = ComputeSecurityScoreUseCase()) {
        self.auditor = auditor
        self.computeScore = computeScore
    }

    public func callAsFunction() async throws -> Output {
        let summary = try await auditor.runAudit()
        let score = computeScore(summary)
        return Output(summary: summary, score: score)
    }

    /// Builds an Output from an already-captured `main.sh` output (e.g. an Apply
    /// run with `--checks`), without spawning a shell. Used to refresh the score
    /// after Apply without a second elevated call.
    public func parse(_ rawOutput: String) -> Output {
        let summary = auditor.parseSummary(from: rawOutput)
        return Output(summary: summary, score: computeScore(summary))
    }
}
