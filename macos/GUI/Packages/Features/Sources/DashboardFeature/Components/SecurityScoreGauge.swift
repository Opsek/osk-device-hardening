import SwiftUI
import Domain
import DesignSystem

/// Big radial gauge displaying the 0-100 security score. Tint follows the
/// `SecurityScoreBand` mapping (green / orange / red / muted).
struct SecurityScoreGauge: View {
    let score: Int?
    let band: SecurityScoreBand

    /// The ring grows with the system text-size setting so the scaling score
    /// number keeps its proportions instead of overflowing a fixed ring.
    @ScaledMetric(relativeTo: .largeTitle) private var diameter: CGFloat = 220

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
                    .opsekFont(.displayLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("/ 100")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .padding(.horizontal, OpsekSpacing.lg)
        }
        .frame(width: diameter, height: diameter)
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

#if canImport(PreviewsMacros)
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
#endif
