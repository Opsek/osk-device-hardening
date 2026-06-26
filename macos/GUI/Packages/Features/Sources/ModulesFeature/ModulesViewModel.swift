import Foundation
import SwiftUI
import Core
import Domain
import SharedFeatureUI

/// Drives the Modules tab. Holds the per-module toggle state, the user-
/// triggered presets (Recommended / Paranoid / Reset), and the in-flight
/// custom apply with its streamed log.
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

    /// Drives the "apply complete" pop-up. Settable so the view can bind it.
    @Published public var showCompletion: Bool = false
    @Published public private(set) var completionTitle: String = ""
    @Published public private(set) var completionMessage: String = ""

    /// Drives the completion popup that replaces the raw "Live output" panel.
    /// Settable so the view can bind it to `.sheet(item:)`.
    @Published public var completionResult: OperationResult?

    public var applyProgressLabel: String? {
        guard applyTotal > 0 else { return nil }
        let percent = Int((applyProgress ?? 0) * 100)
        return "\(percent)%  (\(min(applyDone, applyTotal)) of \(applyTotal) steps)"
    }

    /// Path of the snapshot taken just before the most recent successful
    /// apply, when a snapshot was created. Surfaced in the view so the user
    /// always sees the safety net that was put in place. Nil when no apply
    /// has succeeded yet, or when the user chose to skip the snapshot.
    @Published public private(set) var lastSnapshotPath: String?

    /// Modules that were actually applied in the most recent successful, real
    /// (non-dry-run) apply this session, and when. Surfaced as an "Applied"
    /// badge so the user sees that the run took effect instead of wondering if
    /// anything happened. Session-only by design: the system can change after
    /// an apply, so we do not persist a claim that could go stale across
    /// launches. A preview (dry-run) never marks anything applied.
    @Published public private(set) var appliedIDs: Set<String> = []
    @Published public private(set) var appliedAt: Date?

    private let logBuffer = LogBuffer()

    @Published public private(set) var pendingApply: PendingApply?

    @Published public private(set) var settings: AppSettings = .default

    public struct PendingApply: Equatable, Sendable {
        public let plannedSnapshotPath: URL
        public let count: Int
    }

    private let applyCustom: ApplyCustomModulesUseCase
    private let backupService: BackupServicing
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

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
        selectedIDs = ModuleCatalog.recommendedSelection
    }

    public func selectParanoidPreset() {
        selectedIDs = ModuleCatalog.paranoidSelection
    }

    public func resetSelection() {
        selectedIDs = []
    }

    public var selectionCount: Int { selectedIDs.count }
    public var hasSelection: Bool { !selectedIDs.isEmpty }

    public func selectionCount(in group: ModuleGroup) -> Int {
        ModuleCatalog.modules(for: group).filter { selectedIDs.contains($0.id) }.count
    }

    // MARK: - Apply flow

    public var applyButtonTitle: String {
        if settings.defaultToDryRun {
            return "Preview Selected"
        }
        return "Apply Selected"
    }

    public func requestApply() async {
        guard !selectedIDs.isEmpty else { return }
        if settings.backupAskBeforeApply {
            let path = backupService.plannedSnapshotPath(at: Date())
            pendingApply = PendingApply(plannedSnapshotPath: path, count: selectedIDs.count)
        } else {
            await runApply(backup: settings.backupDefaultBehavior)
        }
    }

    public func confirmPendingApply(
        behavior: BackupBehavior,
        dontAskAgain: Bool
    ) async {
        guard pendingApply != nil else { return }
        pendingApply = nil

        if dontAskAgain {
            await mutateSettings { settings in
                settings.backupAskBeforeApply = false
                settings.backupDefaultBehavior = behavior
            }
        }

        await runApply(backup: behavior)
    }

    public func cancelPendingApply() {
        pendingApply = nil
    }

    private func runApply(backup: BackupBehavior) async {
        isApplying = true
        logBuffer.reset()
        applyLog = []
        applyError = nil
        lastSnapshotPath = nil
        defer { isApplying = false }

        // Capture the path the backup service will write the snapshot to, so
        // we can reassure the user where the safety net lives once the apply
        // succeeds. Only meaningful when a snapshot is actually being created.
        let plannedSnapshotPath: String? = backup == .createSnapshot
            ? backupService.plannedSnapshotPath(at: Date()).path
            : nil

        // Preserve the catalog declaration order so the log reads predictably
        // (System first, then Security, Network, Privacy. alphabetical inside).
        let orderedIDs = ModuleCatalog.all
            .filter { selectedIDs.contains($0.id) }
            .map(\.id)

        let dryRun = settings.defaultToDryRun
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
            lastSnapshotPath = plannedSnapshotPath
            // Only a real apply changes the system, so only a real apply earns
            // the "Applied" badge. A preview must not claim anything was done.
            if !dryRun {
                appliedIDs = Set(orderedIDs)
                appliedAt = Date()
            }
            presentCompletion(count: orderedIDs.count, dryRun: dryRun, snapshotPath: plannedSnapshotPath)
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

    private func presentCompletion(count: Int, dryRun: Bool, snapshotPath: String?) {
        if dryRun {
            completionTitle = "Preview complete"
            completionMessage = "Previewed \(count) module\(count == 1 ? "" : "s"). No changes were made to your Mac."
        } else {
            let snapshotNote = snapshotPath != nil
                ? " A snapshot was saved, so you can restore anytime from the Snapshots tab."
                : ""
            completionTitle = "Apply complete"
            completionMessage = "\(count) module\(count == 1 ? "" : "s") applied. Re-run the security check on the Dashboard to update your score.\(snapshotNote)"
        }

        var facts: [OperationResult.Fact] = [
            .init(id: 0, label: "Modules", value: "\(count)")
        ]
        if !dryRun, let path = snapshotPath {
            facts.append(.init(id: 1, label: "Snapshot", value: path))
        }
        completionResult = OperationResult(
            kind: .success,
            title: completionTitle,
            message: completionMessage,
            facts: facts,
            log: applyLog
        )
        showCompletion = true
    }

    public func dismissCompletion() {
        completionResult = nil
        showCompletion = false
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
            logger.error("Modules settings persistence failed: \(error.localizedDescription)")
        }
    }
}
