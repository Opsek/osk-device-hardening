import SwiftUI
import Domain
import DesignSystem

struct SnapshotRow: View {
    let snapshot: Snapshot
    let onRestore: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: OpsekSpacing.md) {
            Image(systemName: snapshot.isRestorable ? "clock.arrow.circlepath" : "clock.badge.exclamationmark")
                .font(.title3)
                .foregroundStyle(snapshot.isRestorable ? OpsekColors.accent : OpsekColors.textMuted)
                .accessibilityLabel(Text(snapshot.isRestorable ? "Restorable snapshot" : "Not restorable, no rollback script"))
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(displayDate)
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(snapshot.id.lastPathComponent)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                HStack(spacing: OpsekSpacing.md) {
                    if detailsAvailable {
                        Label("\(snapshot.fileCount) change\(snapshot.fileCount == 1 ? "" : "s")", systemImage: "slider.horizontal.3")
                            .labelStyle(.titleAndIcon)
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                        Label(formattedSize, systemImage: "internaldrive")
                            .labelStyle(.titleAndIcon)
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                    } else {
                        // Older snapshots have no readable metadata and the
                        // snapshot dir is root-owned, so the app cannot count
                        // their contents. Say so plainly instead of "0 changes".
                        Label("Details unavailable", systemImage: "questionmark.circle")
                            .labelStyle(.titleAndIcon)
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textMuted)
                    }
                    if !snapshot.isRestorable {
                        StatusBadge("No rollback", level: .warning)
                    }
                }
            }
            Spacer()
            Button(action: onRestore) {
                Text("Restore…")
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(snapshot.isRestorable ? OpsekColors.textOnAccent : OpsekColors.textMuted)
                    .padding(.horizontal, OpsekSpacing.md)
                    .padding(.vertical, OpsekSpacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(snapshot.isRestorable ? OpsekColors.accent : OpsekColors.surfaceElevated)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!snapshot.isRestorable)
            .accessibilityLabel(Text("Restore this snapshot"))
            .accessibilityHint(Text(snapshot.isRestorable
                ? "Rolls the system back to the state captured in this snapshot."
                : "Unavailable. This snapshot has no rollback script."))

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.danger)
                    .padding(.horizontal, OpsekSpacing.sm)
                    .padding(.vertical, OpsekSpacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.danger.opacity(0.10))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Delete this snapshot"))
            .help("Delete this snapshot permanently")
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    /// Whether the app could read this snapshot's size/change count. A real Apply
    /// always writes a readable `.meta` sidecar with a non-zero size; only legacy
    /// or unreadable snapshots come through with zero on both.
    private var detailsAvailable: Bool {
        snapshot.totalSizeBytes > 0 || snapshot.fileCount > 0
    }

    private var displayDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: snapshot.timestamp)
    }

    private var formattedSize: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: snapshot.totalSizeBytes)
    }
}
