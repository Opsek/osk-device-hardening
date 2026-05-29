import SwiftUI
import Domain
import DesignSystem

struct SnapshotRow: View {
    let snapshot: Snapshot
    let onRestore: () -> Void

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
                    Label("\(snapshot.fileCount) file\(snapshot.fileCount == 1 ? "" : "s")", systemImage: "doc")
                        .labelStyle(.titleAndIcon)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                    Label(formattedSize, systemImage: "internaldrive")
                        .labelStyle(.titleAndIcon)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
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
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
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
