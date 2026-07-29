import SwiftUI
import Domain
import DesignSystem

/// One thin rounded bar per check, colored by outcome. Reads as a compact
/// "shape of the audit" under the score card and inside each bento cell.
///
/// Color mapping keeps the calm-clinical rule: passes are green, anything
/// that needs attention is the amber warning tone. Red stays reserved for
/// the single Critical badge in the results table, never repeated here.
struct TickStrip: View {
    let results: [SecurityCheckResult]
    var height: CGFloat = 6
    /// Placeholder bar count when no audit has run yet.
    var placeholderCount: Int = 20

    var body: some View {
        HStack(spacing: 3) {
            if results.isEmpty {
                ForEach(0..<placeholderCount, id: \.self) { _ in
                    bar(OpsekColors.border)
                }
            } else {
                ForEach(results) { result in
                    bar(color(for: result.level))
                }
            }
        }
        .accessibilityHidden(true) // Counts are announced by the labels next to the strip.
    }

    private func bar(_ fill: Color) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }

    private func color(for level: SecurityCheckLevel) -> Color {
        switch level {
        case .success: return OpsekColors.success
        case .warning, .error: return OpsekColors.warning
        case .info: return OpsekColors.border
        }
    }
}

#if canImport(PreviewsMacros)
#Preview("Ticks") {
    VStack(spacing: OpsekSpacing.lg) {
        TickStrip(results: [])
        TickStrip(results: [
            .init(level: .success, message: "a"),
            .init(level: .success, message: "b"),
            .init(level: .error, message: "c"),
            .init(level: .warning, message: "d"),
            .init(level: .success, message: "e")
        ])
    }
    .padding(OpsekSpacing.xl)
    .frame(width: 360)
    .background(OpsekColors.background)
}
#endif
