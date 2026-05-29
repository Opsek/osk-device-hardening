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

    /// Path of the snapshot taken just before the most recent successful
    /// apply, when a snapshot was created. Surfaced in the view so the user
    /// always sees the safety net that was put in place. Nil when no apply
    /// has succeeded yet, or when the user chose to skip the snapshot.
    @Published public private(set) var lastSnapshotPath: String?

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

        let request = CustomHardeningRequest(
            selectedFunctionIDs: orderedIDs,
            backup: backup,
            dryRun: settings.defaultToDryRun
        )

        do {
            for try await chunk in applyCustom(request) {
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
            lastSnapshotPath = plannedSnapshotPath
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
            logger.error("Modules settings persistence failed: \(error.localizedDescription)")
        }
    }
}
