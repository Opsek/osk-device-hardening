import SwiftUI
import Domain
import DesignSystem

struct QuickAuditStep: View {
    let auditOutput: RunSecurityAuditUseCase.Output?
    let isAuditing: Bool
    let auditError: String?
    let onRunAudit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            stepHeader(
                title: "Take a quick check of your current setup",
                subtitle: "We'll read your existing settings and report back. Nothing on your Mac will change."
            )

            if let output = auditOutput {
                resultsCard(output: output)
            } else if isAuditing {
                inProgressCard()
            } else {
                idleCard()
            }

            if let error = auditError {
                HStack(alignment: .top, spacing: OpsekSpacing.sm) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(OpsekColors.danger)
                        .accessibilityHidden(true)
                    Text(error)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textPrimary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("Error: \(error)"))
            }

            Spacer()

            HStack(alignment: .center) {
                Text("Optional. You can run the check later from the Dashboard.")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                PrimaryButton(
                    auditOutput == nil ? "Run quick check" : "Run again",
                    systemImage: auditOutput == nil ? "shield.lefthalf.filled" : "arrow.clockwise"
                ) {
                    onRunAudit()
                }
                .disabled(isAuditing)
            }
        }
        .padding(OpsekSpacing.xl)
    }

    private func idleCard() -> some View {
        VStack(spacing: OpsekSpacing.md) {
            OpsekMark(size: 48)
            Text("Ready when you are.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private func inProgressCard() -> some View {
        VStack(spacing: OpsekSpacing.sm) {
            ProgressView().controlSize(.large)
            Text("Reading your settings…")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private func resultsCard(output: RunSecurityAuditUseCase.Output) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.md) {
                Text(output.score.map { "\($0)" } ?? "-")
                    .font(OpsekTypography.displayLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .monospacedDigit()
                Text("/ 100")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(OpsekColors.success)
                Text("Done. Click Next to continue.")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            HStack(spacing: OpsekSpacing.md) {
                StatusBadge("\(output.summary.successCount) passed", level: .success)
                StatusBadge("\(output.summary.warningCount) warnings", level: .warning)
                StatusBadge("\(output.summary.errorCount) failed", level: .danger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OpsekSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }
}
