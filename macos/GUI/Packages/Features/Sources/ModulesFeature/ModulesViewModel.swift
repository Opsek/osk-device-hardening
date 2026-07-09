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

    /// Drives the completion popup. Settable so the view can bind it to
    /// `.sheet(item:)`.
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

    /// Modules applied in the most recent successful real (non-dry-run) apply
    /// this session, and when. Surfaced as an "Applied" badge so the user sees
    /// the run took effect. Session-only: the system can change after an apply,
    /// so persisting this claim would let it go stale across launches. A
    /// preview (dry-run) never marks anything applied.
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
    private let runAudit: RunSecurityAuditUseCase?
    private let backupService: BackupServicing
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

    /// Called when an apply finishes so the Dashboard score can be refreshed
    /// from the same transcript instead of requiring a second elevated audit.
    public var onAuditRefreshed: ((RunSecurityAuditUseCase.Output) -> Void)?

    private var settingsTask: Task<Void, Never>?

    public init(
        applyCustom: ApplyCustomModulesUseCase,
        runAudit: RunSecurityAuditUseCase? = nil,
        backupService: BackupServicing,
        settingsStore: SettingsStoring
    ) {
        self.applyCustom = applyCustom
        self.runAudit = runAudit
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
        // Applied modules are already in place for this session; don't let the
        // user toggle them off or queue them for another apply.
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

    public var selectionCount: Int { selectedIDs.union(appliedIDs).count }
    public var hasSelection: Bool {
        // Only count modules that are selected but not already applied; applying
        // an already-applied module again is pointless.
        !selectedIDs.subtracting(appliedIDs).isEmpty
    }

    public func selectionCount(in group: ModuleGroup) -> Int {
        ModuleCatalog.modules(for: group)
            .filter { selectedIDs.contains($0.id) || appliedIDs.contains($0.id) }
            .count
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
        // Skip modules already applied this session so we don't run them twice.
        let orderedIDs = ModuleCatalog.all
            .filter { selectedIDs.contains($0.id) && !appliedIDs.contains($0.id) }
            .map(\.id)

        guard !orderedIDs.isEmpty else {
            isApplying = false
            return
        }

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
            // the "Applied" badge. Keep applied modules selected so the user
            // cannot queue them again and the counters stay honest.
            if !dryRun {
                appliedIDs = Set(orderedIDs)
                selectedIDs.formUnion(appliedIDs)
                appliedAt = Date()
            }
            let transcript = logBuffer.lines.map(\.text).joined(separator: "\n")
            let appliedPartially = transcript.contains("OPSEK_APPLY_FAILED")
            if let runAudit {
                let output = runAudit.parse(transcript)
                onAuditRefreshed?(output)
            }
            presentCompletion(
                count: orderedIDs.count,
                dryRun: dryRun,
                snapshotPath: plannedSnapshotPath,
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

    private func presentCompletion(count: Int, dryRun: Bool, snapshotPath: String?, partial: Bool = false) {
        if dryRun {
            completionTitle = "Preview complete"
            completionMessage = "Previewed \(count) module\(count == 1 ? "" : "s"). No changes were made to your Mac."
        } else if partial {
            let snapshotNote = snapshotPath != nil
                ? " A snapshot was saved, so you can restore anytime from the Snapshots tab."
                : ""
            completionTitle = "Apply finished with warnings"
            completionMessage = "\(count) module\(count == 1 ? "" : "s") were applied, but some steps could not be completed.\(snapshotNote)"
        } else {
            let snapshotNote = snapshotPath != nil
                ? " A snapshot was saved, so you can restore anytime from the Snapshots tab."
                : ""
            completionTitle = "Apply complete"
            completionMessage = "\(count) module\(count == 1 ? "" : "s") applied. Your security score has been updated on the Dashboard.\(snapshotNote)"
        }

        var facts: [OperationResult.Fact] = [
            .init(id: 0, label: "Modules", value: "\(count)")
        ]
        if !dryRun, let path = snapshotPath {
            facts.append(.init(id: 1, label: "Snapshot", value: path))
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
