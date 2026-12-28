import Foundation
import SwiftUI
import Core
import Domain
import Localization
import SharedFeatureUI

/// Drives the Modules tab. Holds the per-module toggle state, the presets
/// (Recommended / Strict / custom), and the prototype's apply flow:
/// optional STRICT gate, the two-step restore-point sheet, the in-flight
/// run with its streamed log, and the result sheet whose Preview variant
/// chains into "Apply now".
@MainActor
public final class ModulesViewModel: ObservableObject {
    @Published public private(set) var selectedIDs: Set<String> = ModuleCatalog.recommendedSelection
    @Published public private(set) var isApplying: Bool = false
    @Published public private(set) var applyLog: [LogLine] = []
    @Published public private(set) var applyError: String?

    /// Determinate progress of the in-flight apply (0...1), with the step
    /// counts behind it. Derived from the streamed log.
    @Published public private(set) var applyProgress: Double?
    @Published public private(set) var applyDone: Int = 0
    @Published public private(set) var applyTotal: Int = 0

    /// Ink banner headline for the in-flight run ("Applying Strict Mode",
    /// "Previewing selected modules", ...).
    @Published public private(set) var runTitle: String = ""

    /// Drives the completion popup. Settable so the view can bind it to
    /// the modal presenter.
    @Published public var completionResult: OperationResult?

    /// Set while a preview's result sheet offers "Apply now": holds the
    /// decisions of the previewed run so the real apply reuses them.
    @Published public private(set) var holdApply: HoldApply?

    public struct HoldApply: Equatable, Sendable {
        let ids: Set<String>
        public let behavior: BackupBehavior
    }

    /// Handoff format: two spaces between the percent and the step counts.
    public var applyProgressLabel: String? {
        guard applyTotal > 0 else { return nil }
        let percent = Int((applyProgress ?? 0) * 100)
        return String(localized: L.Modules.progressSteps(
            percent: percent,
            done: min(applyDone, applyTotal),
            total: applyTotal
        ))
    }

    /// Path of the restore point taken by the most recent successful real
    /// apply, when one was created. Surfaced in the applied banner so the
    /// user always sees the safety net. Nil when no apply has succeeded yet
    /// or the user skipped it.
    @Published public private(set) var lastSnapshotPath: String?
    @Published public private(set) var lastSnapshotUnconfirmed = false

    /// Modules applied by real (non-preview) applies this session, and the
    /// most recent apply's time and size. Session-only: the system can
    /// change after an apply, so persisting this claim would let it go
    /// stale across launches. A preview never marks anything applied.
    @Published public private(set) var appliedIDs: Set<String> = []
    @Published public private(set) var appliedAt: Date?
    @Published public private(set) var lastApplyCount: Int = 0

    private let logBuffer = LogBuffer()

    @Published public private(set) var pendingApply: PendingApply?

    /// True while the STRICT confirmation gate is on screen.
    @Published public private(set) var strictGateRequested: Bool = false

    @Published public private(set) var settings: AppSettings = .default

    public struct PendingApply: Equatable, Sendable {
        public let plannedSnapshotPath: URL
        let ids: Set<String>
        public let count: Int
        public let applyTitle: String
        public let appliesSummary: String
        public let startAtStepTwo: Bool
        public let initialBehavior: BackupBehavior
    }

    /// Which preset the current selection matches.
    public enum PresetKind: Equatable, Sendable {
        case recommended
        case strict
        case custom
    }

    private let failedChecks: (String) -> Set<String>
    private let applyCustom: ApplyCustomModulesUseCase
    private let backupService: BackupServicing
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

    /// Called after a real apply succeeds so the Dashboard can flag its
    /// score as out of date.
    public var onApplyCompleted: (() -> Void)?

    private var settingsTask: Task<Void, Never>?

    public init(
        applyCustom: ApplyCustomModulesUseCase,
        backupService: BackupServicing,
        settingsStore: SettingsStoring,
        failedChecks: @escaping (String) -> Set<String> = { _ in [] }
    ) {
        self.failedChecks = failedChecks
        self.applyCustom = applyCustom
        self.backupService = backupService
        self.settingsStore = settingsStore
        startObservingSettings()
    }

    deinit {
        settingsTask?.cancel()
    }

    // MARK: - Selection

    public func isSelected(_ moduleID: String) -> Bool {
        selectedIDs.contains(moduleID) && !appliedIDs.contains(moduleID)
    }

    public func toggle(_ moduleID: String) {
        // Applied modules are already in place for this session. The user
        // cannot toggle them off or queue them for another apply.
        guard !isApplying, !appliedIDs.contains(moduleID) else { return }
        if selectedIDs.contains(moduleID) {
            selectedIDs.remove(moduleID)
        } else {
            selectedIDs.insert(moduleID)
        }
    }

    public func setSelection(_ ids: Set<String>) {
        guard !isApplying else { return }
        selectedIDs = ids
    }

    public func selectRecommendedPreset() {
        setSelection(ModuleCatalog.recommendedSelection)
    }

    public func selectParanoidPreset() {
        setSelection(ModuleCatalog.paranoidSelection)
    }

    public func resetSelection() {
        setSelection([])
    }

    /// Drops the session's applied badges. After a restore point rollback,
    /// they no longer describe the system.
    public func clearAppliedState() {
        appliedIDs = []
        appliedAt = nil
        lastApplyCount = 0
        lastSnapshotPath = nil
        lastSnapshotUnconfirmed = false
    }

    /// Reopen failed checks without automatically queuing previously applied
    /// settings from an unrelated profile.
    public func invalidateApplied(_ ids: Set<String>) {
        appliedIDs.subtract(ids)
    }

    private var runnableIDs: Set<String> { selectedIDs.subtracting(appliedIDs) }
    public var selectionCount: Int { runnableIDs.count }
    public var hasSelection: Bool { selectionCount > 0 }

    public func selectionCount(in group: ModuleGroup) -> Int {
        let pending = runnableIDs
        return ModuleCatalog.modules(for: group).filter { pending.contains($0.id) }.count
    }

    public var presetKind: PresetKind {
        if selectedIDs == ModuleCatalog.recommendedSelection { return .recommended }
        if selectedIDs == ModuleCatalog.paranoidSelection { return .strict }
        return .custom
    }

    public var strictModuleCount: Int { selectionCount }

    // MARK: - Apply flow

    public var applyButtonTitle: String { String(localized: L.Modules.apply) }

    /// Entry point of the flow. Strict, or an all-modules custom set, passes
    /// the typed STRICT gate first. Then the restore-point sheet opens, or its
    /// step-2 confirmation opens directly when the settings say not to ask.
    public func requestApply() async {
        guard hasSelection, !isApplying else { return }
        let completesStrict = selectedIDs.union(appliedIDs).isSuperset(of: ModuleCatalog.paranoidSelection)
        if presetKind == .strict || (presetKind == .custom && completesStrict) {
            strictGateRequested = true
        } else {
            presentPendingApply()
        }
    }

    public func confirmStrictGate() {
        strictGateRequested = false
        presentPendingApply()
    }

    public func cancelStrictGate() {
        strictGateRequested = false
    }

    private func presentPendingApply() {
        let count = selectionCount
        let title: String
        let summary: String
        switch presetKind {
        case .recommended:
            title = String(localized: L.Modules.Confirm.recommended)
            summary = count == 1
                ? String(localized: L.Modules.Summary.recommendedOne())
                : String(localized: L.Modules.Summary.recommendedOther(count: count))
        case .strict:
            title = String(localized: L.Modules.Confirm.strict)
            summary = count == 1
                ? String(localized: L.Modules.Summary.strictOne())
                : String(localized: L.Modules.Summary.strictOther(count: count))
        case .custom:
            title = count == 1
                ? String(localized: L.Modules.Confirm.customOne())
                : String(localized: L.Modules.Confirm.customOther(count: count))
            summary = count == 1
                ? String(localized: L.Modules.Summary.customOne())
                : String(localized: L.Modules.Summary.customOther(count: count))
        }
        pendingApply = PendingApply(
            plannedSnapshotPath: backupService.plannedSnapshotPath(at: Date()),
            ids: runnableIDs,
            count: count,
            applyTitle: title,
            appliesSummary: summary,
            startAtStepTwo: !settings.backupAskBeforeApply,
            initialBehavior: settings.backupAskBeforeApply
                ? .createSnapshot
                : settings.backupDefaultBehavior
        )
    }

    public func confirmPendingApply(
        behavior: BackupBehavior,
        dontAskAgain: Bool,
        dryRun: Bool
    ) async {
        guard let pending = pendingApply else { return }
        pendingApply = nil

        if dontAskAgain {
            await mutateSettings { settings in
                settings.backupAskBeforeApply = false
                settings.backupDefaultBehavior = behavior
            }
        }

        await runApply(backup: behavior, dryRun: dryRun, confirmed: pending.ids)
    }

    public func cancelPendingApply() {
        pendingApply = nil
    }

    /// "Apply now" on a preview's result sheet: rerun for real with the
    /// decisions the preview captured.
    public func applyNow() async {
        guard let hold = holdApply else { return }
        completionResult = nil
        holdApply = nil
        await runApply(backup: hold.behavior, dryRun: false, confirmed: hold.ids)
    }

    private func runApply(backup: BackupBehavior, dryRun: Bool, confirmed: Set<String>) async {
        guard !isApplying else { return }
        guard confirmed == runnableIDs else {
            applyError = String(localized: L.Modules.Error.selectionChanged)
            return
        }
        isApplying = true
        logBuffer.reset()
        applyLog = []
        applyError = nil
        completionResult = nil
        holdApply = nil
        defer { isApplying = false }

        let kind = presetKind
        runTitle = runTitle(for: kind, dryRun: dryRun)

        var snapshotPath: String?

        // Preserve the catalog declaration order so the log reads predictably
        // (System first, then Security, Network, Privacy, alphabetical inside).
        // Skip modules already applied this session so they do not run twice.
        // Publishing progress can invoke observers synchronously. Execute
        // exactly the IDs validated before any state was published.
        let pending = confirmed
        let orderedIDs = ModuleCatalog.all
            .filter { pending.contains($0.id) }
            .map(\.id)

        guard !orderedIDs.isEmpty else { return }

        applyTotal = orderedIDs.count
        applyDone = 0
        applyProgress = applyTotal > 0 ? 0 : nil
        let request = CustomHardeningRequest(
            selectedFunctionIDs: orderedIDs,
            backup: backup,
            dryRun: dryRun
        )

        do {
            var stdout = ""
            for try await chunk in applyCustom(request) {
                if case .stdout(let text) = chunk { stdout += text }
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
            guard var outcome = ApplyOutcome(stdout: stdout, expected: pending) else {
                applyError = String(localized: L.Modules.Error.unconfirmed)
                if !dryRun { onApplyCompleted?() }
                return
            }
            applyDone = applyTotal
            applyProgress = 1
            if !dryRun {
                let unresolved = failedChecks(stdout)
                invalidateApplied(unresolved)
                outcome.invalidate(unresolved)
                let completed = outcome.completed
                appliedIDs.formUnion(completed)
                appliedAt = Date()
                lastApplyCount = completed.count
                if backup == .createSnapshot, let snapshot = await backupService.confirmedSnapshot(from: stdout) {
                    snapshotPath = snapshot.id.path
                    await backupService.recordKind(snapshotKind(for: kind), near: snapshot.id)
                }
                lastSnapshotPath = snapshotPath
                lastSnapshotUnconfirmed = backup == .createSnapshot && snapshotPath == nil
            }
            if dryRun && !outcome.steps.values.contains(.failed) {
                holdApply = HoldApply(ids: pending, behavior: backup)
            }
            presentCompletion(
                kind: kind,
                count: orderedIDs.count,
                dryRun: dryRun,
                backup: backup,
                snapshotPath: snapshotPath,
                outcome: outcome
            )
            if !dryRun {
                onApplyCompleted?()
            }
        } catch let error as ShellExecutionError {
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            if case .userCancelledAuthorization = error {
                // The prompt was cancelled before the script ran, so nothing
                // changed and the dashboard stays valid.
                applyError = String(localized: L.Modules.Error.cancelled)
            } else {
                applyError = LocalizedFailure.message(for: error)
                // The elevated run started and failed partway: some modules may
                // already have mutated the system, so the audit is now stale.
                if !dryRun { onApplyCompleted?() }
            }
        } catch {
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            applyError = LocalizedFailure.message(for: error)
            if !dryRun { onApplyCompleted?() }
        }
    }

    private func runTitle(for kind: PresetKind, dryRun: Bool) -> String {
        switch (kind, dryRun) {
        case (.recommended, true): return String(localized: L.Modules.Run.previewingRecommended)
        case (.strict, true): return String(localized: L.Modules.Run.previewingStrict)
        case (.custom, true): return String(localized: L.Modules.Run.previewingCustom)
        case (.recommended, false): return String(localized: L.Modules.Run.applyingRecommended)
        case (.strict, false): return String(localized: L.Modules.Run.applyingStrict)
        case (.custom, false): return String(localized: L.Modules.Run.applyingCustom)
        }
    }

    private func snapshotKind(for kind: PresetKind) -> SnapshotKind {
        switch kind {
        case .recommended: return .recommended
        case .strict: return .strict
        case .custom: return .custom
        }
    }

    private func updateApplyProgress() {
        guard applyTotal > 0 else { return }
        applyDone = logBuffer.completedFunctionCount
        applyProgress = HardeningProgress.fraction(done: applyDone, total: applyTotal)
    }

    private func presentCompletion(
        kind: PresetKind,
        count: Int,
        dryRun: Bool,
        backup: BackupBehavior,
        snapshotPath: String?,
        outcome: ApplyOutcome
    ) {
        let failedSteps = ModuleCatalog.all.compactMap { module -> String? in
            switch outcome.steps[module.id] {
            case .failed: return module.localizedName
            case .manual:
                switch module.id {
                case "enable_filevault": return String(localized: L.Modules.Result.manualVault)
                case "require_password_wake": return String(localized: L.Modules.Result.manualLock)
                case "configure_time_sync", "disable_remote_apple_events":
                    return "\(module.localizedName) (\(String(localized: L.Permissions.fullDiskAccessRequired)))"
                default: return module.localizedName
                }
            default: return nil
            }
        }
        let partial = !failedSteps.isEmpty || (!dryRun && backup == .createSnapshot && snapshotPath == nil)
        let name: String
        switch kind {
        case .recommended:
            name = String(localized: L.Modules.Name.recommendedProfile)
        case .strict:
            name = String(localized: L.Modules.Name.strictMode)
        case .custom:
            name = count == 1
                ? String(localized: L.Modules.Name.selectedModuleOne())
                : String(localized: L.Modules.Name.selectedModulesCount(count))
        }

        let title: String
        let message: String
        if dryRun && holdApply != nil {
            title = String(localized: L.Modules.Result.previewTitle)
            message = count == 1
                ? String(localized: L.Modules.Result.previewMessageOne(name: name))
                : String(localized: L.Modules.Result.previewMessageOther(count: count, name: name))
        } else if partial {
            title = String(localized: dryRun ? L.Modules.Result.previewTitle : L.Modules.Result.warningTitle)
            message = String(localized: dryRun ? L.Modules.Result.previewFailed : L.Modules.Result.attention)
        } else {
            title = String(localized: L.Modules.Result.completeTitle)
            message = count == 1
                ? String(localized: L.Modules.Result.completeMessageOne())
                : String(localized: L.Modules.Result.completeMessageOther(count: count))
        }

        var facts: [OperationResult.Fact] = []
        if kind != .custom {
            let profileValue = kind == .strict
                ? String(localized: L.Modules.Name.strictMode)
                : String(localized: L.Modules.Name.recommendedShort)
            facts.append(.init(id: 0, label: String(localized: L.Modules.Fact.profile), value: profileValue))
        }
        let moduleCount = partial && !dryRun ? "\(outcome.completed.count) / \(count)" : "\(count)"
        facts.append(.init(id: 1, label: String(localized: L.Modules.Fact.modules), value: moduleCount))
        let restoreValue: String
        if dryRun {
            restoreValue = backup == .createSnapshot
                ? String(localized: L.Modules.Fact.restoreSavedWithRealApply)
                : String(localized: L.Modules.Fact.restoreSkipped)
        } else {
            restoreValue = snapshotPath ?? String(localized: backup == .createSnapshot
                ? L.Modules.Fact.restoreUnconfirmed : L.Modules.Fact.restoreSkipped)
        }
        facts.append(.init(id: 2, label: String(localized: L.Modules.Fact.restorePoint), value: restoreValue))

        completionResult = OperationResult(
            kind: partial ? .warning : .success,
            title: title,
            message: message,
            facts: facts,
            failedSteps: failedSteps,
            log: applyLog
        )
    }

    public func dismissCompletion() {
        completionResult = nil
        holdApply = nil
    }

    // MARK: - Internals

    private func startObservingSettings() {
        // Capture the store (a value-typed service), not self: promoting self to
        // strong before the never-ending for-await would pin the view model for
        // the whole stream, so deinit (which cancels this task) never runs.
        let store = settingsStore
        settingsTask = Task { [weak self] in
            for await update in store.observe() {
                guard let self else { return }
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
            logger.error("Modules settings persistence failed: \(error.localizedDescription)")
        }
    }
}
