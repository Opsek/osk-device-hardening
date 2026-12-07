import SwiftUI
import Domain
import DesignSystem
import Localization

/// Confirmation shown before running a rollback. A restore writes captured
/// settings back, so it gets the calm `PrimaryButton`, not the danger style.
public struct RestoreConfirmationSheet: View {
    public let snapshot: Snapshot
    public let onCancel: () -> Void
    public let onConfirm: () -> Void

    public init(snapshot: Snapshot, onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void) {
        self.snapshot = snapshot
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    public var body: some View {
        SnapshotConfirmationModal(
            title: String(localized: L.Snapshots.RestoreConfirm.title),
            message: String(localized: L.Snapshots.RestoreConfirm.message),
            path: rollbackScriptPath,
            onCancel: onCancel
        ) {
            PrimaryButton(String(localized: L.Snapshots.restore), action: onConfirm)
                .keyboardShortcut(.defaultAction)
                .accessibilityHint(Text(String(localized: L.Snapshots.RestoreConfirm.hint)))
        }
    }

    /// The rollback script path to show. The `rollback.sh` fallback is for
    /// display only. A restore needs `rollbackScriptPath` (`isRestorable`),
    /// so the fallback path never runs.
    private var rollbackScriptPath: String {
        snapshot.rollbackScriptPath?.path
            ?? snapshot.id.appendingPathComponent("rollback.sh").path
    }
}
