import SwiftUI
import DesignSystem

/// Uppercase mono pill matching the design handoff's chips exactly:
/// semibold JetBrains Mono, wide tracking, 3x9 padding, tinted capsule.
/// The DesignSystem `StatusBadge` uses different weights and tints (its
/// warning background is the warning color at 12%, where the handoff puts
/// the accent at 14/20% behind the warning foreground), so the dashboard
/// carries its own chip.
struct DashChip: View {
    let text: String
    let foreground: Color
    let background: Color
    /// Handoff chips are 9.5px on the score card, 9px in the bento cells.
    var fontSize: CGFloat = 9
    /// Tracking in points (handoff: .08em at 9.5px → 0.8, .1em at 9px → 0.9).
    var tracking: CGFloat = 0.9

    init(
        _ text: String,
        foreground: Color,
        background: Color,
        fontSize: CGFloat = 9,
        tracking: CGFloat = 0.9
    ) {
        self.text = text
        self.foreground = foreground
        self.background = background
        self.fontSize = fontSize
        self.tracking = tracking
    }

    var body: some View {
        Text(text)
            .opsekFont(OpsekFontStyle(
                size: fontSize,
                weight: .semibold,
                design: .monospaced,
                relativeTo: .caption2
            ))
            .textCase(.uppercase)
            .tracking(tracking)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(background))
    }
}

#if canImport(PreviewsMacros)
#Preview("Chips") {
    HStack(spacing: OpsekSpacing.sm) {
        DashChip("7 passed", foreground: OpsekColors.success, background: OpsekColors.success.opacity(0.12), fontSize: 9.5, tracking: 0.8)
        DashChip("2 to fix", foreground: OpsekColors.warning, background: OpsekColors.accent.opacity(0.14), fontSize: 9.5, tracking: 0.8)
        DashChip("Scanning…", foreground: OpsekColors.accent, background: OpsekColors.accent.opacity(0.12))
        DashChip("Not run", foreground: OpsekColors.t55, background: OpsekColors.fill06)
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
