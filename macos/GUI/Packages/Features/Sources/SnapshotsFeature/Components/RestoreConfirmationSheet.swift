import SwiftUI
import Domain
import DesignSystem

/// Confirmation shown before running a rollback. A restore is reversible in
/// spirit (it writes captured settings back), so it gets the calm primary
/// treatment: plain title, one sentence of consequence, the rollback script
/// path, then Cancel and Restore.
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
            title: "Restore to this point?",
            message: "This writes back all the settings in this restore point. It removes the changes made after this point.",
            path: rollbackScriptPath,
            onCancel: onCancel
        ) {
            PrimaryButton("Restore", action: onConfirm)
                .keyboardShortcut(.defaultAction)
                .accessibilityHint(Text("Runs the rollback script and writes back every setting captured in this restore point."))
        }
    }

    /// Real script path when the listing could resolve it; the conventional
    /// name otherwise (restore is only offered for restorable points, so the
    /// fallback is effectively a display safety net).
    private var rollbackScriptPath: String {
        snapshot.rollbackScriptPath?.path
            ?? snapshot.id.appendingPathComponent("rollback.sh").path
    }
}
