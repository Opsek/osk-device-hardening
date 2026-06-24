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

    @Published public private(set) var isCreatingSnapshot: Bool = false
    @Published public private(set) var actionMessage: String?

    @Published public private(set) var settings: AppSettings = .default

    private let listSnapshots: ListSnapshotsUseCase
    private let restoreSnapshot: RestoreSnapshotUseCase
    private let purgeOldSnapshots: PurgeOldSnapshotsUseCase
    private let deleteSnapshotUseCase: DeleteSnapshotUseCase
    private let createSnapshotUseCase: CreateSnapshotUseCase
    private let settingsStore: SettingsStoring

    private var settingsTask: Task<Void, Never>?

    public init(
        listSnapshots: ListSnapshotsUseCase,
        restoreSnapshot: RestoreSnapshotUseCase,
        purgeOldSnapshots: PurgeOldSnapshotsUseCase,
        deleteSnapshot: DeleteSnapshotUseCase,
        createSnapshot: CreateSnapshotUseCase,
        settingsStore: SettingsStoring
    ) {
        self.listSnapshots = listSnapshots
        self.restoreSnapshot = restoreSnapshot
        self.purgeOldSnapshots = purgeOldSnapshots
        self.deleteSnapshotUseCase = deleteSnapshot
        self.createSnapshotUseCase = createSnapshot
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
            // The rollback prints a definitive sentinel as its last line. The
            // streaming shell path cannot see the process exit code, so without
            // this a crashed or cancelled rollback would look like success.
            let transcript = restoreLog.map(\.text).joined(separator: "\n")
            if transcript.contains("OPSEK_ROLLBACK_FAILED") {
                restoreError = "Restore reported a failure. Review the log below and try again."
            } else if transcript.contains("OPSEK_ROLLBACK_PARTIAL") {
                restoreError = "Restore finished, but some files could not be put back. Review the log below to see which."
            } else if !transcript.contains("OPSEK_ROLLBACK_OK") {
                restoreError = "Restore did not confirm completion. The rollback may not have finished. Review the log below."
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

    // MARK: - Delete a single snapshot

    public func delete(_ snapshot: Snapshot) async {
        actionMessage = nil
        do {
            try await deleteSnapshotUseCase(snapshot)
            await refresh()
        } catch {
            actionMessage = error.localizedDescription
        }
    }

    // MARK: - Create a standalone restore point

    public func createSnapshotNow() async {
        isCreatingSnapshot = true
        actionMessage = nil
        defer { isCreatingSnapshot = false }
        do {
            try await createSnapshotUseCase()
            actionMessage = "Restore point created from your current settings."
            await refresh()
        } catch {
            actionMessage = error.localizedDescription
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
