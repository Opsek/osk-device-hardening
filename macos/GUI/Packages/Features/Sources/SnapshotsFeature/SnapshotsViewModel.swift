import Foundation
import SwiftUI
import Core
import Domain
import Localization
import SharedFeatureUI

/// Drives the Restore points tab: lists the saved points, surfaces the
/// restore flow (with confirmation managed by the view), creates points on
/// demand and backs the delete and purge all actions.
@MainActor
public final class SnapshotsViewModel: ObservableObject {
    @Published public private(set) var snapshots: [Snapshot] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var loadError: String?

    @Published public private(set) var isRestoring: Bool = false
    @Published public private(set) var restoreLog: [LogLine] = []
    @Published public private(set) var restoreError: String?
    @Published public private(set) var activeRestoreID: Snapshot.ID?

    /// Result of the most recent restore, presented as a friendly popup instead
    /// of leaving the raw rollback log on the page. Settable so the view can
    /// bind it to `.sheet(item:)` and clear it on dismiss.
    @Published public var restoreResult: OperationResult?

    /// Invoked after a restore finishes successfully. The app shell wires
    /// this so dependent surfaces (Dashboard score, module states) can react.
    public var onRestoreCompleted: (() -> Void)?

    private let logBuffer = LogBuffer()

    @Published public private(set) var isPurging: Bool = false
    @Published public private(set) var purgeMessage: String?

    @Published public private(set) var isCreatingSnapshot: Bool = false
    @Published public private(set) var actionMessage: String?

    @Published public private(set) var settings: AppSettings = .default

    private let listSnapshots: ListSnapshotsUseCase
    private let restoreSnapshot: RestoreSnapshotUseCase
    private let purgeAllSnapshotsUseCase: PurgeAllSnapshotsUseCase
    private let purgeOldSnapshotsUseCase: PurgeOldSnapshotsUseCase
    private let deleteSnapshotUseCase: DeleteSnapshotUseCase
    private let createSnapshotUseCase: CreateSnapshotUseCase
    private let settingsStore: SettingsStoring

    private var settingsTask: Task<Void, Never>?
    private var purgeMessageTask: Task<Void, Never>?
    private var actionMessageTask: Task<Void, Never>?

    public init(
        listSnapshots: ListSnapshotsUseCase,
        restoreSnapshot: RestoreSnapshotUseCase,
        purgeAllSnapshots: PurgeAllSnapshotsUseCase,
        purgeOldSnapshots: PurgeOldSnapshotsUseCase,
        deleteSnapshot: DeleteSnapshotUseCase,
        createSnapshot: CreateSnapshotUseCase,
        settingsStore: SettingsStoring
    ) {
        self.listSnapshots = listSnapshots
        self.restoreSnapshot = restoreSnapshot
        self.purgeAllSnapshotsUseCase = purgeAllSnapshots
        self.purgeOldSnapshotsUseCase = purgeOldSnapshots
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
            // Apply the retention policy before listing so expired points are
            // pruned. Without the purge, the retention setting has no effect
            // and /var/backups grows without bound. A purge failure must not
            // block the listing, so the purge is best effort.
            _ = try? await purgeOldSnapshotsUseCase(retentionDays: settings.snapshotRetentionDays)
            snapshots = try await listSnapshots()
        } catch {
            loadError = error.localizedDescription
        }
    }

    public var hasSnapshots: Bool { !snapshots.isEmpty }

    // MARK: - Restore

    public func restore(_ snapshot: Snapshot) async {
        guard snapshot.isRestorable else {
            restoreError = String(localized: L.Snapshots.VM.cannotRestore)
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
            // the sentinel a crashed or cancelled rollback would look like success.
            let transcript = restoreLog.map(\.text).joined(separator: "\n")
            if transcript.contains("OPSEK_ROLLBACK_FAILED") {
                restoreError = String(localized: L.Snapshots.VM.restoreFailed)
                setRestoreResult(.failure, snapshot: snapshot, message: restoreError!)
            } else if transcript.contains("OPSEK_ROLLBACK_PARTIAL") {
                restoreError = String(localized: L.Snapshots.VM.restorePartial)
                setRestoreResult(.warning, snapshot: snapshot, message: restoreError!)
            } else if !transcript.contains("OPSEK_ROLLBACK_OK") {
                restoreError = String(localized: L.Snapshots.VM.restoreUnconfirmed)
                setRestoreResult(.failure, snapshot: snapshot, message: restoreError!)
            } else {
                setRestoreResult(
                    .success,
                    snapshot: snapshot,
                    message: String(localized: L.Snapshots.VM.restoreSuccess(snapshot.id.lastPathComponent))
                )
            }
            // OPSEK_ROLLBACK_OK and OPSEK_ROLLBACK_PARTIAL both mean the
            // rollback put files back, so the system changed and the audit is
            // stale, even when a partial restore also set restoreError.
            let systemMutated = transcript.contains("OPSEK_ROLLBACK_OK")
                || transcript.contains("OPSEK_ROLLBACK_PARTIAL")
            await refresh()
            if systemMutated {
                onRestoreCompleted?()
            }
        } catch {
            if logBuffer.finalize() {
                restoreLog = logBuffer.lines
            }
            restoreError = error.localizedDescription
            setRestoreResult(.failure, snapshot: snapshot, message: error.localizedDescription)
        }
    }

    /// Builds the popup shown after a restore. Keeps `restoreLog` available
    /// behind the popup's technical log disclosure so nothing is hidden.
    private func setRestoreResult(_ kind: OperationResult.Kind, snapshot: Snapshot, message: String) {
        let title: String
        switch kind {
        case .success: title = String(localized: L.Snapshots.VM.resultSuccess)
        case .warning: title = String(localized: L.Snapshots.VM.resultWarning)
        case .failure: title = String(localized: L.Snapshots.VM.resultFailure)
        }
        // The `rollback.sh` fallback is for display only. A restore needs
        // `rollbackScriptPath` (`isRestorable`), so the fallback never runs.
        let scriptPath = snapshot.rollbackScriptPath?.path
            ?? snapshot.id.appendingPathComponent("rollback.sh").path
        restoreResult = OperationResult(
            kind: kind,
            title: title,
            message: message,
            facts: [
                .init(id: 0, label: String(localized: L.Snapshots.VM.factRestorePoint), value: snapshot.id.lastPathComponent),
                .init(id: 1, label: String(localized: L.Snapshots.VM.factScript), value: scriptPath)
            ],
            log: restoreLog
        )
    }

    public func dismissRestoreResult() {
        restoreResult = nil
    }

    // MARK: - Purge

    public func purgeAllSnapshots() async {
        isPurging = true
        setPurgeMessage(nil)
        defer { isPurging = false }
        do {
            let removed = try await purgeAllSnapshotsUseCase()
            if removed.isEmpty {
                setPurgeMessage(String(localized: L.Snapshots.VM.purgeEmpty))
            } else {
                setPurgeMessage(String(localized: L.Snapshots.VM.purgeDeleted))
            }
            await refresh()
        } catch {
            setPurgeMessage(error.localizedDescription)
        }
    }

    // MARK: - Delete a single restore point

    public func delete(_ snapshot: Snapshot) async {
        setActionMessage(nil)
        do {
            try await deleteSnapshotUseCase(snapshot)
            setActionMessage(String(localized: L.Snapshots.VM.deleted(snapshot.id.lastPathComponent)))
            await refresh()
        } catch {
            setActionMessage(error.localizedDescription)
        }
    }

    // MARK: - Create a standalone restore point

    public func createSnapshotNow() async {
        isCreatingSnapshot = true
        setActionMessage(nil)
        defer { isCreatingSnapshot = false }
        do {
            let outcome = try await createSnapshotUseCase()
            let path = outcome.snapshot?.id.path ?? outcome.plannedPath.path
            setActionMessage(String(localized: L.Snapshots.VM.savedAt(path)))
            await refresh()
        } catch let error as ShellExecutionError {
            if case .userCancelledAuthorization = error {
                setActionMessage(String(localized: L.Snapshots.VM.createCancelled))
            } else {
                setActionMessage(error.localizedDescription)
            }
        } catch {
            setActionMessage(error.localizedDescription)
        }
    }

    // MARK: - Internals

    private func setPurgeMessage(_ message: String?) {
        purgeMessageTask?.cancel()
        purgeMessage = message
        guard message != nil else { return }
        purgeMessageTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self?.purgeMessage = nil
        }
    }

    private func setActionMessage(_ message: String?) {
        actionMessageTask?.cancel()
        actionMessage = message
        guard message != nil else { return }
        actionMessageTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self?.actionMessage = nil
        }
    }

    private func startObservingSettings() {
        // Capture the store, not self: a strong self across the never-ending
        // for-await would keep the view model alive for the whole stream and
        // make deinit (which cancels this task) unreachable.
        let store = settingsStore
        settingsTask = Task { [weak self] in
            for await update in store.observe() {
                guard let self else { return }
                self.settings = update
            }
        }
    }
}
