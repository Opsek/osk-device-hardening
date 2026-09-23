import SwiftUI
import Domain
import DesignSystem
import Localization

/// Shared layout for the small decision modals on the Restore points
/// screen, mirroring the handoff's mConfirm: 17/800 title, 12.5 body at
/// 1.6 line-height in t65, the affected path in an 8-radius mono box on the
/// field fill, then a ghost Cancel on the left and the action on the right.
/// Presented through `opsekModal`, which supplies scrim, the radius-16
/// elevated card and the shadow.
struct SnapshotConfirmationModal<Action: View>: View {
    @Environment(\.opsekUIScale) private var uiScale
    let title: String
    let message: String
    let path: String
    let onCancel: () -> Void
    @ViewBuilder let action: () -> Action

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .opsekFont(.titleMedium)
                .tracking(-0.25)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .opsekFont(.bodyMedium)
                .lineSpacing(5)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)

            Text(path)
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                        .fill(OpsekColors.field)
                )
                .accessibilityLabel(Text(String(localized: L.Snapshots.affectedPath(path))))

            HStack {
                GhostButton(String(localized: L.Common.cancel), action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                action()
            }
            .padding(.top, 2)
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 500 * uiScale)
    }
}

/// Compact destructive footer action: a capsule sized like `PrimaryButton`
/// md (38pt, 16pt horizontal padding) filled with the handoff's reserved
/// danger red (`dangerButtonBg`, hover `dangerButtonHover`) and a white
/// label. `DangerButton` is a full-width hero CTA, too heavy for a modal
/// footer.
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
                .frame(height: 38)
                .background(
                    Capsule(style: .continuous)
                        .fill(isHovering ? OpsekColors.dangerButtonHover : OpsekColors.dangerButtonBg)
                )
        }
        .buttonStyle(.plain)
        .focusable(false)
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
            title: String(localized: L.Snapshots.Delete.title),
            message: String(localized: L.Snapshots.Delete.message),
            path: snapshot.id.path,
            onCancel: onCancel
        ) {
            DestructiveModalButton(title: String(localized: L.Snapshots.Delete.action), action: onDelete)
                .accessibilityLabel(Text(String(localized: L.Snapshots.Delete.a11y(snapshot.id.lastPathComponent))))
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
            title: String(localized: L.Snapshots.Purge.title),
            message: count == 1
                ? String(localized: L.Snapshots.Purge.messageOne)
                : String(localized: L.Snapshots.Purge.messageOther(count)),
            path: "/var/backups/macos_hardening/",
            onCancel: onCancel
        ) {
            DestructiveModalButton(title: String(localized: L.Snapshots.Purge.action), action: onDeleteAll)
        }
    }
}
