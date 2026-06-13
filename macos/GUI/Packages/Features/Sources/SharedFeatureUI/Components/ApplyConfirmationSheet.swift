import SwiftUI
import Domain
import DesignSystem

/// Pre-apply modal: "Create a snapshot before applying?" with three actions
/// (Skip / Cancel / Create) and a "Don't ask again" checkbox. Consolidated
/// from the previously-duplicated DashboardFeature and ModulesFeature
/// versions; the only difference between callers is the title.
public struct ApplyConfirmationSheet: View {
    public struct Context: Equatable {
        public let title: String
        public let plannedSnapshotPath: URL
        public init(title: String, plannedSnapshotPath: URL) {
            self.title = title
            self.plannedSnapshotPath = plannedSnapshotPath
        }
    }

    public let context: Context
    public let onChoice: (_ behavior: BackupBehavior, _ dontAskAgain: Bool) -> Void
    public let onCancel: () -> Void

    @State private var dontAskAgain = false

    public init(
        context: Context,
        onChoice: @escaping (_ behavior: BackupBehavior, _ dontAskAgain: Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.context = context
        self.onChoice = onChoice
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                Text(context.title)
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text("Create a snapshot before applying? A snapshot lets you roll back to the current state from the Snapshots view if something breaks.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text("Snapshot would be created at:")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                Text(context.plannedSnapshotPath.path)
                    .font(OpsekTypography.mono)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .padding(OpsekSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                    )
                    .accessibilityLabel(Text("Snapshot path"))
            }

            Toggle(isOn: $dontAskAgain) {
                Text("Don't ask again")
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            .toggleStyle(.checkbox)

            HStack {
                Button("Cancel") { onCancel() }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .foregroundStyle(OpsekColors.textSecondary)
                Spacer()
                Button("Skip snapshot") {
                    onChoice(.skipSnapshot, dontAskAgain)
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(.horizontal, OpsekSpacing.lg)
                .padding(.vertical, OpsekSpacing.md)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                        .fill(OpsekColors.surfaceElevated)
                )

                Button {
                    onChoice(.createSnapshot, dontAskAgain)
                } label: {
                    Text("Create snapshot")
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(OpsekColors.textOnAccent)
                        .padding(.horizontal, OpsekSpacing.lg)
                        .padding(.vertical, OpsekSpacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                                .fill(OpsekColors.accent)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 500, maxWidth: 640)
        .background(OpsekColors.surface)
    }
}

#Preview {
    ApplyConfirmationSheet(
        context: .init(
            title: "Apply Recommended",
            plannedSnapshotPath: URL(fileURLWithPath: "/var/backups/macos_hardening/backup_20260524_103045")
        ),
        onChoice: { _, _ in },
        onCancel: {}
    )
}
