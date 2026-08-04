import SwiftUI
import Domain
import DesignSystem

/// One thin rounded bar per check, colored by outcome. Reads as a compact
/// "shape of the audit" under the score card and inside each bento cell.
///
/// Color mapping follows the handoff's binary strip: passes are green,
/// anything that needs attention ticks brand orange. Pending bars are
/// `line12`; during a live scan the bar for the check currently running
/// renders in ink. Red stays reserved for the severity chips in the
/// results table, never repeated here.
struct TickStrip: View {
    let results: [SecurityCheckResult]
    var height: CGFloat = 6
    /// Placeholder bar count when no audit has run yet.
    var placeholderCount: Int = 20
    /// When set (live scan), bars for checks that have not arrived yet render
    /// as pending placeholders so the strip fills left to right as results
    /// land. Ignored when fewer than `results.count`.
    var expectedCount: Int?
    /// Live scan: the first pending bar renders in ink, marking the check
    /// currently running, like the prototype's strip.
    var activeTick: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            if results.isEmpty && expectedCount == nil {
                ForEach(0..<placeholderCount, id: \.self) { _ in
                    bar(OpsekColors.line12)
                }
            } else {
                ForEach(results) { result in
                    bar(color(for: result.level))
                }
                if let expectedCount, expectedCount > results.count {
                    ForEach(0..<(expectedCount - results.count), id: \.self) { index in
                        bar(activeTick && index == 0 ? OpsekColors.textPrimary : OpsekColors.line12)
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: results.count)
        .accessibilityHidden(true) // Counts are announced by the labels next to the strip.
    }

    private func bar(_ fill: Color) -> some View {
        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.tick, style: .continuous)
            .fill(fill)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }

    private func color(for level: SecurityCheckLevel) -> Color {
        switch level {
        case .success: return OpsekColors.success
        // The prototype's strip is binary: pass green, anything that
        // needs attention ticks brand orange.
        case .warning, .error: return OpsekColors.accent
        case .info: return OpsekColors.line12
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
