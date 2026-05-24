import Foundation
import SwiftUI
import Core
import Domain
import SharedFeatureUI

/// Drives the Snapshots tab: lists snapshots, surfaces the restore flow
/// (with confirmation managed by the view) and exposes a one-click purge
/// of snapshots older than the user's retention setting.
@MainActor
public final class SnapshotsViewModel: ObservableObject {
    @Published public private(set) var snapshots: [Snapshot] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var loadError: String?

    @Published public private(set) var isRestoring: Bool = false
    @Published public private(set) var restoreLog: [LogLine] = []
    @Published public private(set) var restoreError: String?
    @Published public private(set) var activeRestoreID: Snapshot.ID?

    private let logBuffer = LogBuffer()

    @Published public private(set) var isPurging: Bool = false
    @Published public private(set) var purgeMessage: String?

    @Published public private(set) var settings: AppSettings = .default

    private let listSnapshots: ListSnapshotsUseCase
    private let restoreSnapshot: RestoreSnapshotUseCase
    private let purgeOldSnapshots: PurgeOldSnapshotsUseCase
    private let settingsStore: SettingsStoring

    private var settingsTask: Task<Void, Never>?

    public init(
        listSnapshots: ListSnapshotsUseCase,
        restoreSnapshot: RestoreSnapshotUseCase,
        purgeOldSnapshots: PurgeOldSnapshotsUseCase,
        settingsStore: SettingsStoring
    ) {
        self.listSnapshots = listSnapshots
        self.restoreSnapshot = restoreSnapshot
        self.purgeOldSnapshots = purgeOldSnapshots
        self.settingsStore = settingsStore
        startObservingSettings()
    }

    deinit {
        settingsTask?.cancel()
    }

    // MARK: - Listing

    public func refresh() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            snapshots = try await listSnapshots()
        } catch {
            loadError = error.localizedDescription
        }
    }

    public var hasSnapshots: Bool { !snapshots.isEmpty }

    // MARK: - Restore

    public func restore(_ snapshot: Snapshot) async {
        guard snapshot.isRestorable else {
            restoreError = "This snapshot has no rollback script and cannot be restored."
            return
        }
        isRestoring = true
        logBuffer.reset()
        restoreLog = []
        restoreError = nil
        activeRestoreID = snapshot.id
        defer {
            isRestoring = false
            activeRestoreID = nil
        }

        do {
            for try await chunk in restoreSnapshot(snapshot) {
                switch chunk {
                case .stdout(let text), .stderr(let text):
                    if logBuffer.appendChunk(ANSIStripper.strip(text)) {
                        restoreLog = logBuffer.lines
                    }
                }
            }
            if logBuffer.finalize() {
                restoreLog = logBuffer.lines
            }
            await refresh()
        } catch {
            if logBuffer.finalize() {
                restoreLog = logBuffer.lines
            }
            restoreError = error.localizedDescription
        }
    }

    // MARK: - Purge

    public func purgeOldSnapshots() async {
        isPurging = true
        purgeMessage = nil
        defer { isPurging = false }
        do {
            let removed = try await purgeOldSnapshots(retentionDays: settings.snapshotRetentionDays)
            if removed.isEmpty {
                purgeMessage = "No snapshots older than \(settings.snapshotRetentionDays) days."
            } else {
                purgeMessage = "Removed \(removed.count) snapshot\(removed.count == 1 ? "" : "s") older than \(settings.snapshotRetentionDays) days."
            }
            await refresh()
        } catch {
            purgeMessage = error.localizedDescription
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
}
