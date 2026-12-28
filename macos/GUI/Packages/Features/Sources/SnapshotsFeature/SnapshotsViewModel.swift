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

    /// Invoked once a restore may have changed settings. The app shell wires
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
            loadError = LocalizedFailure.message(for: error)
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

        var invalidated = false
        func invalidateIfNeeded() {
            guard !invalidated else { return }
            invalidated = true
            onRestoreCompleted?()
        }
        do {
            var stdout = ""
            for try await chunk in restoreSnapshot(snapshot) {
                if case .stdout(let text) = chunk, !text.isEmpty {
                    invalidateIfNeeded()
                    stdout += text
                }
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
            let outcome = RollbackOutcome(stdout: stdout)
            switch outcome {
            case .failed:
                restoreError = String(localized: L.Snapshots.VM.restoreFailed)
                setRestoreResult(.failure, snapshot: snapshot, message: restoreError!)
            case .partial:
                restoreError = String(localized: L.Snapshots.VM.restorePartial)
                setRestoreResult(.warning, snapshot: snapshot, message: restoreError!)
            case .unconfirmed:
                restoreError = String(localized: L.Snapshots.VM.restoreUnconfirmed)
                setRestoreResult(.failure, snapshot: snapshot, message: restoreError!)
            case .success:
                setRestoreResult(
                    .success,
                    snapshot: snapshot,
                    message: String(localized: L.Snapshots.VM.restoreSuccess(snapshot.id.lastPathComponent))
                )
            }
            // A truncated stream can follow a successful file copy.
            invalidateIfNeeded()
            await refresh()
        } catch {
            if (error as? ShellExecutionError) != .userCancelledAuthorization {
                invalidateIfNeeded()
            }
            if logBuffer.finalize() {
                restoreLog = logBuffer.lines
            }
            if case let BackupError.restoreFailed(detail) = error, !detail.isEmpty {
                _ = logBuffer.appendChunk(detail + "\n")
                restoreLog = logBuffer.lines
            }
            let message = LocalizedFailure.message(for: error)
            restoreError = message
            setRestoreResult(.failure, snapshot: snapshot, message: message)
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
        guard !isPurging, !isRestoring, !isCreatingSnapshot else { return }
        isPurging = true
        setPurgeMessage(nil)
        setActionMessage(nil)
        loadError = nil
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
            loadError = LocalizedFailure.message(for: error)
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
            setActionMessage(LocalizedFailure.message(for: error))
        }
    }

    // MARK: - Create a standalone restore point

    public func createSnapshotNow() async {
        isCreatingSnapshot = true
        setActionMessage(nil)
        defer { isCreatingSnapshot = false }
        do {
            if let snapshot = try await createSnapshotUseCase() {
                setActionMessage(String(localized: L.Snapshots.VM.savedAt(snapshot.id.path)))
            } else {
                setActionMessage(String(localized: L.Modules.Fact.restoreUnconfirmed))
            }
            await refresh()
        } catch let error as ShellExecutionError {
            if case .userCancelledAuthorization = error {
                setActionMessage(String(localized: L.Snapshots.VM.createCancelled))
            } else {
                setActionMessage(LocalizedFailure.message(for: error))
            }
        } catch {
            setActionMessage(LocalizedFailure.message(for: error))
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
