import Foundation
import SwiftUI
import Core
import Domain
import SharedFeatureUI

/// Drives the Security Dashboard. Owns the audit state, the user-selected
/// apply options (dry-run), the in-flight apply, and the pre-apply
/// backup confirmation modal.
@MainActor
public final class DashboardViewModel: ObservableObject {
    /// Pending request that needs the user's backup decision before it can run.
    public struct PendingApply: Equatable, Sendable {
        public let profile: ScriptProfile
        public let plannedSnapshotPath: URL
    }

    @Published public private(set) var auditOutput: RunSecurityAuditUseCase.Output?
    @Published public private(set) var isAuditing: Bool = false
    @Published public private(set) var auditError: String?

    // MARK: Live scan state (streaming audit)

    /// Scored rows received so far in the in-flight scan, in arrival order.
    @Published public private(set) var liveResults: [SecurityCheckResult] = []
    /// Latest narration line from the script ("Checking FileVault compliance").
    @Published public private(set) var currentCheckMessage: String?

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

    @Published public private(set) var isApplying: Bool = false
    @Published public private(set) var applyLog: [LogLine] = []
    @Published public private(set) var applyError: String?

    /// Determinate progress of the in-flight hardening run (0...1), or nil
    /// when the total step count is unknown. Derived from the streamed log.
    @Published public private(set) var applyProgress: Double?
    @Published public private(set) var applyDone: Int = 0
    @Published public private(set) var applyTotal: Int = 0

    /// Drives the "hardening complete" pop-up. `showCompletion` is settable so
    /// the view can bind to it for the alert dismissal.
    @Published public var showCompletion: Bool = false
    @Published public private(set) var completionTitle: String = ""
    @Published public private(set) var completionMessage: String = ""

    /// Drives the completion popup that replaces the raw "Live output" panel.
    /// Settable so the view can bind it to `.sheet(item:)` and clear it on
    /// dismiss.
    @Published public var completionResult: OperationResult?

    /// Path of the snapshot taken just before the most recent successful, real
    /// apply (nil for a preview or when the snapshot was skipped). Surfaced in
    /// the completion popup so the safety net stays visible.
    @Published public private(set) var lastSnapshotPath: String?

    public var applyProgressLabel: String? {
        guard applyTotal > 0 else { return nil }
        let percent = Int((applyProgress ?? 0) * 100)
        return "\(percent)%  (\(min(applyDone, applyTotal)) of \(applyTotal) steps)"
    }

    private let logBuffer = LogBuffer()

    @Published public private(set) var pendingApply: PendingApply?

    @Published public private(set) var settings: AppSettings = .default

    private let runAudit: RunSecurityAuditUseCase
    private let applyHardening: ApplyHardeningUseCase
    private let backupService: BackupServicing
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

    /// Static device facts for the header chips. Resolved once at init;
    /// nil when no provider is injected (tests).
    public let deviceInfo: DeviceInfo?

    private var settingsTask: Task<Void, Never>?

    public init(
        runAudit: RunSecurityAuditUseCase,
        applyHardening: ApplyHardeningUseCase,
        backupService: BackupServicing,
        settingsStore: SettingsStoring,
        deviceInfo: DeviceInfoProviding? = nil
    ) {
        self.runAudit = runAudit
        self.applyHardening = applyHardening
        self.backupService = backupService
        self.settingsStore = settingsStore
        self.deviceInfo = deviceInfo?.deviceInfo()
        startObservingSettings()
    }

    deinit {
        settingsTask?.cancel()
    }

    // MARK: - Derived

    public var score: Int? { auditOutput?.score }
    public var scoreBand: SecurityScoreBand { SecurityScoreBand(score: score) }
    public var summary: SecurityAuditSummary? { auditOutput?.summary }

    /// When the current score was measured. The score is a read-only snapshot
    /// of the real system state, never recomputed silently, so we surface this
    /// alongside it: a setting changed elsewhere (Bluetooth, FileVault, a
    /// module apply) is only reflected after the user re-runs the check.
    public var lastAuditedAt: Date? { auditOutput?.summary.timestamp }

    /// Whether the Recommended profile still has at least one failing/warning
    /// control it can auto-fix. Drives the Apply Recommended enabled state so the
    /// user can't re-apply a profile that is already fully in place. False until
    /// an audit has run (nothing to fix is known yet).
    public var canApplyRecommended: Bool { remainingFixableCount(\.recommended) > 0 }

    /// Same, for the Paranoid profile.
    public var canApplyParanoid: Bool { remainingFixableCount(\.paranoid) > 0 }

    private func remainingFixableCount(_ keyPath: KeyPath<CheckFixabilityCatalog.Fixability, Bool>) -> Int {
        guard let results = auditOutput?.summary.results else { return 0 }
        return results.filter { result in
            (result.level == .warning || result.level == .error)
                && CheckFixabilityCatalog.fixability(for: result.message)[keyPath: keyPath]
        }.count
    }

    public var recommendedButtonTitle: String {
        settings.defaultToDryRun ? "Preview Recommended" : "Apply Recommended"
    }

    public var paranoidButtonTitle: String {
        settings.defaultToDryRun ? "Preview Paranoid Mode" : "Paranoid Mode"
    }

    // MARK: - Audit

    /// Runs the audit through the streaming path so the board animates as
    /// rows arrive. Scored rows feed the live ticks and category counts;
    /// info narration feeds the "currently checking" caption. The final
    /// summary always comes from the authoritative full-transcript parse.
    public func refreshAudit() async {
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
                }
            }
        } catch {
            auditError = error.localizedDescription
        }
    }

    // MARK: - Apply flow

    /// User asked to apply a profile. Routes through the backup modal if the
    /// settings demand it, otherwise applies immediately with the stored
    /// default backup behavior.
    public func requestApply(profile: ScriptProfile) async {
        if settings.backupAskBeforeApply {
            let plannedPath = backupService.plannedSnapshotPath(at: Date())
            pendingApply = PendingApply(profile: profile, plannedSnapshotPath: plannedPath)
        } else {
            await runApply(profile: profile, backup: settings.backupDefaultBehavior)
        }
    }

    /// User picked "Create" or "Skip" in the modal.
    public func confirmPendingApply(
        behavior: BackupBehavior,
        dontAskAgain: Bool
    ) async {
        guard let pending = pendingApply else { return }
        pendingApply = nil

        if dontAskAgain {
            await mutateSettings { settings in
                settings.backupAskBeforeApply = false
                settings.backupDefaultBehavior = behavior
            }
        }

        await runApply(profile: pending.profile, backup: behavior)
    }

    public func cancelPendingApply() {
        pendingApply = nil
    }

    /// Convenience for building requests outside the modal flow (tests).
    public func buildRequest(profile: ScriptProfile, backup: BackupBehavior) -> HardeningRequest {
        HardeningRequest(
            profile: profile,
            dryRun: settings.defaultToDryRun,
            backup: backup
        )
    }

    private func runApply(profile: ScriptProfile, backup: BackupBehavior) async {
        let request = buildRequest(profile: profile, backup: backup)
        await apply(request)
    }

    public func apply(_ request: HardeningRequest) async {
        isApplying = true
        logBuffer.reset()
        applyLog = []
        applyError = nil
        applyTotal = request.profile == .paranoid
            ? ModuleCatalog.paranoidSelection.count
            : ModuleCatalog.recommendedSelection.count
        applyDone = 0
        applyProgress = applyTotal > 0 ? 0 : nil
        lastSnapshotPath = nil
        // Only a real apply that creates a snapshot has a safety net to point at.
        let plannedSnapshotPath: String? = (!request.dryRun && request.backup == .createSnapshot)
            ? backupService.plannedSnapshotPath(at: Date()).path
            : nil
        defer { isApplying = false }

        do {
            for try await chunk in applyHardening(request) {
                switch chunk {
                case .stdout(let text), .stderr(let text):
                    if logBuffer.appendChunk(ANSIStripper.strip(text)) {
                        applyLog = logBuffer.lines
                        updateApplyProgress()
                    }
                }
            }
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
                updateApplyProgress()
            }
            if applyTotal > 0 { applyProgress = 1 }
            // Refresh the score from this run's output: the Apply ran with
            // `--checks`, so the checks already executed in the same elevated
            // process. Parsing that output avoids a second elevated audit (and
            // thus a second password prompt).
            let transcript = logBuffer.lines.map(\.text).joined(separator: "\n")
            auditError = nil
            auditOutput = runAudit.parse(transcript)
            // The script prints a machine-checkable outcome. Without it a
            // half-applied run (some steps failed) would be reported as a clean
            // success. Dry-run still prints OPSEK_APPLY_OK (its steps are no-ops).
            let appliedPartially = transcript.contains("OPSEK_APPLY_FAILED")
            lastSnapshotPath = plannedSnapshotPath
            presentCompletion(
                profile: request.profile,
                dryRun: request.dryRun,
                backup: request.backup,
                partial: appliedPartially
            )
        } catch let error as ShellExecutionError {
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            if case .userCancelledAuthorization = error {
                applyError = "Applying changes was cancelled. No changes were made."
            } else {
                applyError = error.localizedDescription
            }
        } catch {
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            applyError = error.localizedDescription
        }
    }

    private func updateApplyProgress() {
        guard applyTotal > 0 else { return }
        applyDone = logBuffer.completedFunctionCount
        applyProgress = HardeningProgress.fraction(done: applyDone, total: applyTotal)
    }

    private func presentCompletion(profile: ScriptProfile, dryRun: Bool, backup: BackupBehavior, partial: Bool = false) {
        let name = profile == .paranoid ? "Paranoid Mode" : "Recommended"
        if dryRun {
            completionTitle = "Preview complete"
            completionMessage = "Previewed \(name). No changes were made to your Mac."
        } else if partial {
            // Some steps did not apply (often a control unsupported on this macOS
            // build). The list of failed steps is surfaced in the modal.
            let snapshotNote = backup == .createSnapshot
                ? " A snapshot was saved, so you can restore anytime from the Snapshots tab."
                : ""
            completionTitle = "Hardening finished with warnings"
            completionMessage = "\(name) was applied, but some steps could not be completed.\(snapshotNote)"
        } else {
            let snapshotNote = backup == .createSnapshot
                ? " A snapshot was saved, so you can restore anytime from the Snapshots tab."
                : ""
            completionTitle = "Hardening complete"
            if auditError != nil {
                completionMessage = "\(name) was applied. Re-run the security check to see your updated score.\(snapshotNote)"
            } else if let currentScore = score {
                completionMessage = "\(name) was applied. Your security score is now \(currentScore)/100.\(snapshotNote)"
            } else {
                completionMessage = "\(name) was applied and your security score has been refreshed.\(snapshotNote)"
            }
        }

        var facts: [OperationResult.Fact] = [
            .init(id: 0, label: "Profile", value: name)
        ]
        if !dryRun, let currentScore = score {
            facts.append(.init(id: 1, label: "Score", value: "\(currentScore)/100"))
        }
        if let path = lastSnapshotPath {
            facts.append(.init(id: 2, label: "Snapshot", value: path))
        }
        let failedSteps = partial ? Self.failedSteps(from: applyLog) : []
        completionResult = OperationResult(
            kind: partial ? .warning : .success,
            title: completionTitle,
            message: completionMessage,
            facts: facts,
            failedSteps: failedSteps,
            log: applyLog
        )
        showCompletion = true
    }

    private static func failedSteps(from log: [LogLine]) -> [String] {
        log.compactMap { line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasSuffix(" failed") else { return nil }
            // Expected format: "✗ function_name failed" or "function_name failed"
            let withoutSuffix = trimmed.dropLast(" failed".count)
            let clean = String(withoutSuffix)
            // Drop a leading failure marker if present
            if clean.hasPrefix("✗ ") {
                return String(clean.dropFirst(2))
            }
            return clean
        }
    }

    public func dismissCompletion() {
        completionResult = nil
        showCompletion = false
    }

    public func receiveApplyAuditOutput(_ output: RunSecurityAuditUseCase.Output) {
        auditError = nil
        auditOutput = output
    }

    // MARK: - Internals

    private func startObservingSettings() {
        settingsTask = Task { [weak self] in
            guard let self else { return }
            for await update in self.settingsStore.observe() {
                self.settings = update
            }
        }
    }

    private func mutateSettings(_ change: (inout AppSettings) -> Void) async {
        var next = settings
        change(&next)
        do {
            try await settingsStore.save(next)
        } catch {
            logger.error("Dashboard settings persistence failed: \(error.localizedDescription)")
        }
    }
}
