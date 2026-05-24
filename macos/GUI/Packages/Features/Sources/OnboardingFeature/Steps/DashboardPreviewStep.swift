import SwiftUI
import Domain
import DesignSystem

struct DashboardPreviewStep: View {
    let score: Int?
    let onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            stepHeader(
                title: "You're ready",
                subtitle: scoreSubhead
            )

            highlightsCard

            Spacer()
        }
        .padding(OpsekSpacing.xl)
    }

    private var scoreSubhead: String {
        switch SecurityScoreBand(score: score) {
        case .strong: return "Your posture is already strong. The dashboard lets you keep an eye on it and improve the remaining items."
        case .fair:   return "Several improvements are recommended. Apply the Recommended profile from the dashboard to fix the easy ones."
        case .weak:   return "Critical controls are off. Open the dashboard and apply Recommended, or Paranoid for maximum hardening."
        case .unknown: return "Open the dashboard to run a full audit and pick the right hardening profile for you."
        }
    }

    private var highlightsCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            highlight(systemImage: "shield.lefthalf.filled", title: "Security score", description: "Live 0-100 score updated after every audit and hardening run.")
            highlight(systemImage: "clock.arrow.circlepath", title: "Snapshots", description: "Every apply offers to back up the affected files so you can roll back.")
            highlight(systemImage: "doc.text", title: "Live logs", description: "Watch the hardening script run in real time, with colorized output.")
        }
        .padding(OpsekSpacing.lg)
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
            }
        }
    }
}
