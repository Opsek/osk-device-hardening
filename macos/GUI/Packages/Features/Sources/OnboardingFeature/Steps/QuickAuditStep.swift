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
                title: "Take a quick snapshot of your current posture",
                subtitle: "We'll run a non-destructive audit (no system changes). It just reads your settings and reports back."
            )

            if let output = auditOutput {
                resultsCard(output: output)
            } else if isAuditing {
                inProgressCard()
            } else {
                idleCard()
            }

            if let error = auditError {
                Text(error)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.danger)
            }

            Spacer()

            HStack(alignment: .center) {
                Text("Optional — you can run the check later from the Dashboard.")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                Button(auditOutput == nil ? "Run quick audit" : "Run again", action: onRunAudit)
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .padding(.horizontal, OpsekSpacing.lg)
                    .padding(.vertical, OpsekSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                            .fill(OpsekColors.accent)
                    )
                    .disabled(isAuditing)
            }
        }
        .padding(OpsekSpacing.xl)
    }

    private func idleCard() -> some View {
        VStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "shield.righthalf.filled")
                .font(.system(size: 36))
                .foregroundStyle(OpsekColors.accent)
            Text("Click the button below to start.")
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
            Text("Auditing…")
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
                Text(output.score.map { "\($0)" } ?? "—")
                    .font(OpsekTypography.displayLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .monospacedDigit()
                Text("/ 100")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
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
