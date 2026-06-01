import Foundation
import SwiftUI
import Core
import Domain
import SharedFeatureUI

/// Drives the Security Dashboard. Owns the audit state, the user-selected
/// apply options (lockdown, dry-run), the in-flight apply, and the pre-apply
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

    @Published public private(set) var isApplying: Bool = false
    @Published public private(set) var applyLog: [LogLine] = []
    @Published public private(set) var applyError: String?

    private let logBuffer = LogBuffer()

    @Published public var lockdownEnabled: Bool = false

    @Published public private(set) var pendingApply: PendingApply?

    @Published public private(set) var settings: AppSettings = .default

    private let runAudit: RunSecurityAuditUseCase
    private let applyHardening: ApplyHardeningUseCase
    private let backupService: BackupServicing
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

    private var settingsTask: Task<Void, Never>?

    public init(
        runAudit: RunSecurityAuditUseCase,
        applyHardening: ApplyHardeningUseCase,
        backupService: BackupServicing,
        settingsStore: SettingsStoring
    ) {
        self.runAudit = runAudit
        self.applyHardening = applyHardening
        self.backupService = backupService
        self.settingsStore = settingsStore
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

    public var recommendedButtonTitle: String {
        settings.defaultToDryRun ? "Preview Recommended" : "Apply Recommended"
    }

    public var paranoidButtonTitle: String {
        settings.defaultToDryRun ? "Preview Paranoid Mode" : "Paranoid Mode"
    }

    // MARK: - Audit

    public func refreshAudit() async {
        isAuditing = true
        auditError = nil
        defer { isAuditing = false }
        do {
            let output = try await runAudit()
            auditOutput = output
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
            lockdown: lockdownEnabled,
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
        defer { isApplying = false }

        do {
            for try await chunk in applyHardening(request) {
                switch chunk {
                case .stdout(let text), .stderr(let text):
                    if logBuffer.appendChunk(ANSIStripper.strip(text)) {
                        applyLog = logBuffer.lines
                    }
                }
            }
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            await refreshAudit()
        } catch {
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            applyError = error.localizedDescription
        }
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
