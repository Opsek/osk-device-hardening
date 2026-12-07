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
        settingsStore: SettingsStoring
    ) {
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
        selectedIDs.contains(moduleID)
    }

    public func toggle(_ moduleID: String) {
        // Applied modules are already in place for this session. The user
        // cannot toggle them off or queue them for another apply.
        guard !appliedIDs.contains(moduleID) else { return }
        if selectedIDs.contains(moduleID) {
            selectedIDs.remove(moduleID)
        } else {
            selectedIDs.insert(moduleID)
        }
    }

    public func setSelection(_ ids: Set<String>) {
        selectedIDs = ids
    }

    public func selectRecommendedPreset() {
        selectedIDs = ModuleCatalog.recommendedSelection.union(appliedIDs)
    }

    public func selectParanoidPreset() {
        selectedIDs = ModuleCatalog.paranoidSelection.union(appliedIDs)
    }

    public func resetSelection() {
        selectedIDs = appliedIDs
    }

    /// Drops the session's applied badges. After a restore point rollback,
    /// they no longer describe the system.
    public func clearAppliedState() {
        appliedIDs = []
        appliedAt = nil
        lastApplyCount = 0
        lastSnapshotPath = nil
    }

    public var selectionCount: Int { selectedIDs.union(appliedIDs).count }
    public var hasSelection: Bool {
        // Count only the modules that are selected but not applied yet.
        // Applying an applied module again is pointless.
        !selectedIDs.subtracting(appliedIDs).isEmpty
    }

    public func selectionCount(in group: ModuleGroup) -> Int {
        ModuleCatalog.modules(for: group)
            .filter { selectedIDs.contains($0.id) || appliedIDs.contains($0.id) }
            .count
    }

    /// Which preset row lights up: exact match against the preset unions,
    /// anything else reads as custom.
    public var presetKind: PresetKind {
        let selection = selectedIDs.union(appliedIDs)
        if selection == ModuleCatalog.recommendedSelection.union(appliedIDs) {
            return .recommended
        }
        if selection == ModuleCatalog.paranoidSelection.union(appliedIDs) {
            return .strict
        }
        return .custom
    }

    /// Modules the next run would actually execute.
    private var runnableCount: Int {
        selectedIDs.subtracting(appliedIDs).count
    }

    public var strictModuleCount: Int { ModuleCatalog.paranoidSelection.count }

    // MARK: - Apply flow

    public var applyButtonTitle: String { String(localized: L.Modules.apply) }

    /// Entry point of the flow. Strict, or an all-modules custom set, passes
    /// the typed STRICT gate first. Then the restore-point sheet opens, or its
    /// step-2 confirmation opens directly when the settings say not to ask.
    public func requestApply() async {
        guard hasSelection, !isApplying else { return }
        if selectedIDs.union(appliedIDs).isSuperset(of: ModuleCatalog.paranoidSelection) {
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
        let count = runnableCount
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
        guard pendingApply != nil else { return }
        pendingApply = nil

        if dontAskAgain {
            await mutateSettings { settings in
                settings.backupAskBeforeApply = false
                settings.backupDefaultBehavior = behavior
            }
        }

        await runApply(backup: behavior, dryRun: dryRun)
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
        await runApply(backup: hold.behavior, dryRun: false)
    }

    private func runApply(backup: BackupBehavior, dryRun: Bool) async {
        isApplying = true
        logBuffer.reset()
        applyLog = []
        applyError = nil
        defer { isApplying = false }

        let kind = presetKind
        runTitle = runTitle(for: kind, dryRun: dryRun)

        // Capture the path the run will write the restore point to, so the
        // banner can point at the safety net once a real apply succeeds.
        let plannedSnapshotURL = backupService.plannedSnapshotPath(at: Date())
        let plannedSnapshotPath: String? = (!dryRun && backup == .createSnapshot)
            ? plannedSnapshotURL.path
            : nil

        // Preserve the catalog declaration order so the log reads predictably
        // (System first, then Security, Network, Privacy, alphabetical inside).
        // Skip modules already applied this session so they do not run twice.
        let orderedIDs = ModuleCatalog.all
            .filter { selectedIDs.contains($0.id) && !appliedIDs.contains($0.id) }
            .map(\.id)

        guard !orderedIDs.isEmpty else {
            isApplying = false
            return
        }

        applyTotal = orderedIDs.count
        applyDone = 0
        applyProgress = applyTotal > 0 ? 0 : nil
        let request = CustomHardeningRequest(
            selectedFunctionIDs: orderedIDs,
            backup: backup,
            dryRun: dryRun
        )

        do {
            for try await chunk in applyCustom(request) {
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
            // Only a real apply changes the system, so only a real apply earns
            // the "Applied" badge. Keep applied modules selected so the user
            // cannot queue them again and the counters stay honest.
            if !dryRun {
                appliedIDs.formUnion(orderedIDs)
                selectedIDs.formUnion(orderedIDs)
                appliedAt = Date()
                lastApplyCount = orderedIDs.count
                lastSnapshotPath = plannedSnapshotPath
                if backup == .createSnapshot {
                    await backupService.recordKind(snapshotKind(for: kind), near: plannedSnapshotURL)
                }
            }
            let transcript = logBuffer.lines.map(\.text).joined(separator: "\n")
            let appliedPartially = transcript.contains("OPSEK_APPLY_FAILED")
            holdApply = dryRun ? HoldApply(behavior: backup) : nil
            presentCompletion(
                kind: kind,
                count: orderedIDs.count,
                dryRun: dryRun,
                backup: backup,
                snapshotPath: plannedSnapshotPath,
                partial: appliedPartially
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
                applyError = error.localizedDescription
                // The elevated run started and failed partway: some modules may
                // already have mutated the system, so the audit is now stale.
                if !dryRun { onApplyCompleted?() }
            }
        } catch {
            if logBuffer.finalize() {
                applyLog = logBuffer.lines
            }
            applyError = error.localizedDescription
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
        partial: Bool
    ) {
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
        if dryRun {
            title = String(localized: L.Modules.Result.previewTitle)
            message = count == 1
                ? String(localized: L.Modules.Result.previewMessageOne(name: name))
                : String(localized: L.Modules.Result.previewMessageOther(count: count, name: name))
        } else if partial {
            title = String(localized: L.Modules.Result.warningTitle)
            message = count == 1
                ? String(localized: L.Modules.Result.warningMessageOne())
                : String(localized: L.Modules.Result.warningMessageOther(count: count))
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
        facts.append(.init(id: 1, label: String(localized: L.Modules.Fact.modules), value: "\(count)"))
        let restoreValue: String
        if dryRun {
            restoreValue = backup == .createSnapshot
                ? String(localized: L.Modules.Fact.restoreSavedWithRealApply)
                : String(localized: L.Modules.Fact.restoreSkipped)
        } else {
            restoreValue = snapshotPath ?? String(localized: L.Modules.Fact.restoreSkipped)
        }
        facts.append(.init(id: 2, label: String(localized: L.Modules.Fact.restorePoint), value: restoreValue))

        let failedSteps = partial ? Self.failedSteps(from: applyLog) : []
        completionResult = OperationResult(
            kind: partial ? .warning : .success,
            title: title,
            message: message,
            facts: facts,
            failedSteps: failedSteps,
            log: applyLog
        )
    }

    private static func failedSteps(from log: [LogLine]) -> [String] {
        log.compactMap { line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasSuffix(" failed") else { return nil }
            let withoutSuffix = trimmed.dropLast(" failed".count)
            let clean = String(withoutSuffix)
            if clean.hasPrefix("✗ ") {
                return String(clean.dropFirst(2))
            }
            return clean
        }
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
