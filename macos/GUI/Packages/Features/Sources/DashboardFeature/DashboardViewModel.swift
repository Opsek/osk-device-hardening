import Foundation
import Combine
import SwiftUI
import Core
import Domain
import SharedFeatureUI

/// Derive counts and the handoff from the same final scan. Two failing
/// checks can share a module, while manual findings have no automatic fix.
struct DashboardReview {
    let summary: SecurityAuditSummary?
    let isStale: Bool
    let notices: [SecurityCheckResult]
    let fixableCount: Int
    let fixIDs: Set<String>

    var visibleRows: [SecurityCheckResult] { notices + (summary?.scoredResults ?? []) }
    var findingsCount: Int { (summary?.warningCount ?? 0) + (summary?.errorCount ?? 0) }
    var manualCount: Int { isStale ? 0 : findingsCount - fixableCount }
    var allPassed: Bool {
        !isStale && (summary?.scoredCount ?? 0) > 0 && findingsCount == 0
            && notices.allSatisfy(Self.isOptionalWifi)
    }

    private static func isOptionalWifi(_ result: SecurityCheckResult) -> Bool {
        result.message.contains("Opsek - Wi-Fi is ") && result.message.contains("(optional")
    }

    init(summary: SecurityAuditSummary?, isStale: Bool = false) {
        self.summary = summary
        self.isStale = isStale
        notices = summary?.results.filter { result in
            guard result.level == .info else { return false }
            let message = result.message.lowercased()
            return message.contains("cis 1.1 -") || message.contains("state unavailable")
                || Self.isOptionalWifi(result)
        } ?? []
        let manual: Set<String> = ["disable_wifi", "enable_filevault", "require_password_wake"]
        let known = Set(ModuleCatalog.all.map(\.id))
        let fixes: [String] = isStale ? [] : (summary?.results ?? []).compactMap { result -> String? in
            guard result.level == .error || result.level == .warning,
                  let id = CheckModuleCatalog.moduleID(for: result.message),
                  known.contains(id), !manual.contains(id) else { return nil }
            return id
        }
        fixableCount = fixes.count
        fixIDs = Set(fixes)
    }
}

/// Drives the Security Dashboard. The board is read-only. It owns the audit
/// state (idle, streaming scan, or done) and the stale flag that is raised
/// when an apply or a restore changes the system after the score was
/// measured. Applying happens on the Modules screen. The Dashboard only
/// hands the failing modules over through "Fix N findings".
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
    /// date" chip. The next full scan clears it.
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
    private var changedDuringScan = false

    public init(runAudit: RunSecurityAuditUseCase) {
        self.runAudit = runAudit
    }

    // MARK: - Derived

    /// Consume the emitted value directly. Reading another @Published
    /// property during its willSet can pair a new score with the old date.
    public var currentAudit: AnyPublisher<RunSecurityAuditUseCase.Output?, Never> {
        $auditOutput
            .map { [weak self] output in self?.isStale == false ? output : nil }
            .merge(with: $isStale.dropFirst().filter { $0 }.map { _ in nil })
            .eraseToAnyPublisher()
    }

    public var score: Int? { auditOutput?.score }
    public var summary: SecurityAuditSummary? { auditOutput?.summary }

    /// When the current score was measured. The score is a read-only snapshot
    /// of the system state and is never recomputed silently. The timestamp
    /// shows its age: a setting changed elsewhere (Bluetooth, FileVault, a
    /// module apply) shows only after the user runs the scan again.
    public var lastAuditedAt: Date? { auditOutput?.summary.timestamp }

    /// Findings of the last full audit (warnings and errors).
    public var findingsCount: Int {
        guard let summary = auditOutput?.summary else { return 0 }
        return summary.warningCount + summary.errorCount
    }

    var review: DashboardReview { DashboardReview(summary: summary, isStale: isStale) }

    /// Includes manual controls so a fresh scan can invalidate their badges too.
    public var failingModuleIDs: Set<String> {
        guard !isStale, !isAuditing, let summary else { return [] }
        return Self.failingModuleIDs(in: summary)
    }

    public static func failingModuleIDs(in summary: SecurityAuditSummary) -> Set<String> {
        // An unavailable check cannot confirm an earlier badge. Optional
        // controls can invalidate a badge without becoming automatic fixes.
        let unresolved = summary.results.filter {
            $0.level == .warning || $0.level == .error ||
            ($0.level == .info && ($0.message.contains("state unavailable") ||
                                    $0.message.contains("Opsek - Wi-Fi is on (optional")))
        }
        var ids = CheckModuleCatalog.moduleIDs(for: unresolved.map(\.message))
        if unresolved.contains(where: {
            $0.message.hasPrefix("Opsek - Handoff ") || $0.message.hasPrefix("Opsek - AirPlay ")
        }) {
            ids.insert("configure_privacy_settings")
        }
        return ids
    }

    /// Flags the current score as out of date. No-op before the first audit.
    public func markStale() {
        if isAuditing { changedDuringScan = true }
        if auditOutput != nil { isStale = true }
    }

    // MARK: - Audit

    /// Runs the audit through the streaming path so the board animates as
    /// rows arrive. Scored rows feed the live ticks and category counts.
    /// Info narration feeds the "currently checking" caption. The final
    /// summary always comes from the authoritative full-transcript parse.
    public func refreshAudit() async {
        // Reentrancy guard: the menu bar item and the on-screen button both
        // call this. Without it a second tap starts a concurrent elevated
        // audit (a second password prompt, interleaved live rows).
        guard !isAuditing else { return }
        changedDuringScan = false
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
                    // A concurrent apply or restore can invalidate even the first scan.
                    isStale = changedDuringScan
                    auditOutput = output
                }
            }
        } catch {
            auditError = LocalizedFailure.message(for: error)
        }
    }
}
