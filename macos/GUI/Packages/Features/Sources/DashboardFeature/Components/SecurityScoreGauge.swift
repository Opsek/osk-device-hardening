import SwiftUI
import Domain
import DesignSystem

/// Big radial gauge displaying the 0-100 security score. Tint follows the
/// `SecurityScoreBand` mapping (green / orange / red / muted).
struct SecurityScoreGauge: View {
    let score: Int?
    let band: SecurityScoreBand

    var body: some View {
        ZStack {
            // Track
            Circle()
                .stroke(OpsekColors.surfaceElevated, lineWidth: 14)
                .accessibilityHidden(true)

            // Progress
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    accentColor,
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: progress)
                .accessibilityHidden(true)

            VStack(spacing: OpsekSpacing.xs) {
                Text(scoreText)
                    .font(OpsekTypography.displayLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .monospacedDigit()
                Text("/ 100")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
        }
        .frame(width: 220, height: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Security score"))
        .accessibilityValue(Text(accessibilityValueText))
    }

    /// Spoken value carries the score in words. When there is no audit yet
    /// the gauge reports that no score is available rather than reading a
    /// bare dash that screen readers would skip.
    private var accessibilityValueText: String {
        guard let score else { return "No score yet" }
        return "\(score) out of 100"
    }

    private var progress: Double {
        guard let score else { return 0 }
        return min(max(Double(score) / 100.0, 0), 1)
    }

    private var scoreText: String {
        guard let score else { return "-" }
        return "\(score)"
    }

    private var accentColor: Color {
        switch band {
        case .strong: return OpsekColors.success
        case .fair: return OpsekColors.warning
        case .weak: return OpsekColors.danger
        case .unknown: return OpsekColors.textMuted
        }
    }
}

#Preview("Strong") {
    SecurityScoreGauge(score: 87, band: .strong)
        .padding()
        .background(OpsekColors.background)
}

#Preview("Weak") {
    SecurityScoreGauge(score: 32, band: .weak)
        .padding()
        .background(OpsekColors.background)
}

#Preview("Unknown") {
    SecurityScoreGauge(score: nil, band: .unknown)
        .padding()
        .background(OpsekColors.background)
}
