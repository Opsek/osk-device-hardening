import SwiftUI
import Domain
import DesignSystem

/// Shared layout for the small decision modals on the Restore points screen:
/// a short bold title, a secondary body, the affected path in a mono box on
/// a field background, then a ghost Cancel on the left and the action on the
/// right. Presented through `opsekModal`, which supplies scrim and card.
struct SnapshotConfirmationModal<Action: View>: View {
    @Environment(\.opsekUIScale) private var uiScale
    let title: String
    let message: String
    let path: String
    let onCancel: () -> Void
    @ViewBuilder let action: () -> Action

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            Text(title)
                .opsekFont(.titleMedium)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(path)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(OpsekSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.surfaceElevated)
                )
                .accessibilityLabel(Text("Affected path: \(path)"))

            HStack {
                GhostCancelButton(action: onCancel)
                Spacer()
                action()
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 500 * uiScale)
    }
}

/// Borderless low-emphasis Cancel used on the left edge of modal footers.
struct GhostCancelButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text("Cancel")
                .opsekFont(.labelMedium)
                .foregroundStyle(isHovering ? OpsekColors.textPrimary : OpsekColors.textSecondary)
                .padding(.horizontal, OpsekSpacing.lg)
                .padding(.vertical, OpsekSpacing.md)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .keyboardShortcut(.cancelAction)
    }
}

/// Compact destructive footer action, sized like `PrimaryButton` but filled
/// with the reserved danger coral. `DangerButton` is a full-width hero CTA,
/// too heavy for a modal footer.
struct DestructiveModalButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textOnDanger)
                .padding(.horizontal, OpsekSpacing.lg)
                .padding(.vertical, OpsekSpacing.md)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(isHovering ? OpsekColors.dangerMuted : OpsekColors.danger)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

/// Confirmation for deleting a single restore point.
struct DeletePointConfirmationSheet: View {
    let snapshot: Snapshot
    let onCancel: () -> Void
    let onDelete: () -> Void

    var body: some View {
        SnapshotConfirmationModal(
            title: "Delete this restore point?",
            message: "This deletes the restore point and its rollback script permanently. You cannot undo this.",
            path: snapshot.id.path,
            onCancel: onCancel
        ) {
            DestructiveModalButton(title: "Delete", action: onDelete)
                .accessibilityLabel(Text("Delete \(snapshot.id.lastPathComponent)"))
        }
    }
}

/// Confirmation for deleting every restore point under the backup root.
struct PurgeAllConfirmationSheet: View {
    let count: Int
    let onCancel: () -> Void
    let onDeleteAll: () -> Void

    var body: some View {
        SnapshotConfirmationModal(
            title: "Delete all restore points?",
            message: count == 1
                ? "This deletes all 1 restore point and its rollback script permanently. You cannot undo this."
                : "This deletes all \(count) restore points and their rollback scripts permanently. You cannot undo this.",
            path: "/var/backups/macos_hardening/",
            onCancel: onCancel
        ) {
            DestructiveModalButton(title: "Delete all", action: onDeleteAll)
        }
    }
}
