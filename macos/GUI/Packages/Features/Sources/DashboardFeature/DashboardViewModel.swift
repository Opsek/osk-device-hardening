import Foundation
import SwiftUI
import Core
import Domain
import SharedFeatureUI

/// Drives the Security Dashboard. The board is read-only: it owns the audit
/// state (idle / streaming scan / done) and the stale flag raised when an
/// apply or restore changes the system after the score was measured.
/// Applying lives on the Modules screen; the Dashboard only hands the
/// failing modules over through "Fix N findings".
@MainActor
public final class DashboardViewModel: ObservableObject {
    @Published public private(set) var auditOutput: RunSecurityAuditUseCase.Output?
    @Published public private(set) var isAuditing: Bool = false
    @Published public private(set) var auditError: String?

    // MARK: Live scan state (streaming audit)

    /// Scored rows received so far in the in-flight scan, in arrival order.
    @Published public private(set) var liveResults: [SecurityCheckResult] = []
    /// Latest narration line from the script ("Checking FileVault compliance").
    @Published public private(set) var currentCheckMessage: String?

    /// True when the system changed after the displayed score was measured
    /// (a module apply or a restore point rollback). Drives the "Out of
    /// date" chip; cleared by the next full scan.
    @Published public private(set) var isStale: Bool = false

    /// Best guess at the total scored checks of the running scan: last scan's
    /// count when known, else the script's typical count. Display-only (drives
    /// the percent label and pending tick bars), never stored.
    public var expectedCheckCount: Int {
        let last = auditOutput?.summary.scoredCount ?? 0
        return last > 0 ? last : 20
    }

    /// Partial summary assembled from the live rows so the bento and table
    /// can update while the scan runs.
    public var liveSummary: SecurityAuditSummary {
        SecurityAuditSummary(results: liveResults)
    }

    private let runAudit: RunSecurityAuditUseCase

    public init(runAudit: RunSecurityAuditUseCase) {
        self.runAudit = runAudit
    }

    // MARK: - Derived

    public var score: Int? { auditOutput?.score }
    public var summary: SecurityAuditSummary? { auditOutput?.summary }

    /// When the current score was measured. The score is a read-only snapshot
    /// of the real system state, never recomputed silently, so we surface this
    /// alongside it: a setting changed elsewhere (Bluetooth, FileVault, a
    /// module apply) is only reflected after the user re-runs the scan.
    public var lastAuditedAt: Date? { auditOutput?.summary.timestamp }

    /// Findings of the last full audit (warnings and errors).
    public var findingsCount: Int {
        guard let summary = auditOutput?.summary else { return 0 }
        return summary.warningCount + summary.errorCount
    }

    /// Modules that fix the current findings, for the "Fix N findings"
    /// hand-off to the Modules screen. Unmapped findings are skipped.
    public var failingModuleIDs: Set<String> {
        guard let summary = auditOutput?.summary else { return [] }
        let failing = summary.results
            .filter { $0.level == .warning || $0.level == .error }
            .map(\.message)
        return CheckModuleCatalog.moduleIDs(for: failing)
    }

    /// Flags the current score as out of date. No-op before the first audit.
    public func markStale() {
        if auditOutput != nil { isStale = true }
    }

    // MARK: - Audit

    /// Runs the audit through the streaming path so the board animates as
    /// rows arrive. Scored rows feed the live ticks and category counts;
    /// info narration feeds the "currently checking" caption. The final
    /// summary always comes from the authoritative full-transcript parse.
    public func refreshAudit() async {
        // Reentrancy guard: the menu bar item and the on-screen button both
        // call this. Without it a second tap starts a concurrent elevated
        // audit (a second password prompt, interleaved live rows).
        guard !isAuditing else { return }
        isAuditing = true
        auditError = nil
        liveResults = []
        currentCheckMessage = nil
        defer {
            isAuditing = false
            liveResults = []
            currentCheckMessage = nil
        }
        do {
            for try await event in runAudit.stream() {
                switch event {
                case .row(let result):
                    if result.level == .info {
                        currentCheckMessage = result.message
                    } else {
                        liveResults.append(result)
                        currentCheckMessage = result.message
                    }
                case .finished(let output):
                    auditOutput = output
                    isStale = false
                }
            }
        } catch {
            auditError = error.localizedDescription
        }
    }
}
