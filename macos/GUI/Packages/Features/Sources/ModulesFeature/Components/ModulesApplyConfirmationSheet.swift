import SwiftUI
import Domain
import DesignSystem

/// Compact local copy of the dashboard's ApplyConfirmationSheet, adapted to
/// the per-module flow ("apply N selected modules"). Kept inline here so
/// ModulesFeature can stay independent of DashboardFeature.
struct ModulesApplyConfirmationSheet: View {
    let plannedSnapshotPath: URL
    let moduleCount: Int
    let onChoice: (_ behavior: BackupBehavior, _ dontAskAgain: Bool) -> Void
    let onCancel: () -> Void

    @State private var dontAskAgain = false

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                Text("Apply \(moduleCount) selected module\(moduleCount == 1 ? "" : "s")")
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }
            Text("Create a snapshot before applying? Snapshots let you roll back from the Snapshots view if a module breaks something.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text("Snapshot path:")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                Text(plannedSnapshotPath.path)
                    .font(OpsekTypography.mono)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .padding(OpsekSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                    )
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
                        .foregroundStyle(.white)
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
        .frame(minWidth: 500)
        .background(OpsekColors.surface)
    }
}
