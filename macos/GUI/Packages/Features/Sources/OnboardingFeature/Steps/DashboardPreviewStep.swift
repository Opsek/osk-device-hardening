import SwiftUI
import Domain
import DesignSystem

struct DashboardPreviewStep: View {
    let score: Int?
    let onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                Text("You're ready")
                    .font(OpsekTypography.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(scoreSubhead)
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
            highlightsCard
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OpsekSpacing.xl)
    }

    private var scoreSubhead: String {
        switch SecurityScoreBand(score: score) {
        case .strong: return "Your posture is already strong. The Dashboard lets you keep an eye on it and improve the remaining items."
        case .fair:   return "Several improvements are recommended. Apply the Recommended profile from the Dashboard to fix the easy ones."
        case .weak:   return "Critical controls are off. Open the Dashboard and apply Recommended, or Paranoid for maximum hardening."
        case .unknown: return "Open the Dashboard to run a full check and pick the right hardening profile for you."
        }
    }

    private var highlightsCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            highlight(
                systemImage: "gauge.medium",
                title: "Security score",
                description: "Live 0-100 score updated after every check and every hardening run."
            )
            highlight(
                systemImage: "clock.arrow.circlepath",
                title: "Automatic snapshots",
                description: "Every Apply automatically creates a snapshot you can restore at any time."
            )
            highlight(
                systemImage: "doc.text",
                title: "Live logs",
                description: "Watch the hardening script run in real time, with colorized output."
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private func highlight(systemImage: String, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.md) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(OpsekColors.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(title)
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(description)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}
