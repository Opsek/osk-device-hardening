import SwiftUI

/// Dynamic-Type-aware typography.
///
/// `OpsekTypography` exposes fixed `Font` values tuned for desktop reading.
/// They do NOT respond to the system text-size / accessibility setting that
/// macOS 14+ exposes (Settings > Accessibility > Display > Text size), which
/// fails WCAG 1.4.4 (Resize Text). This modifier keeps the exact desktop base
/// sizes but anchors each one to a `Font.TextStyle` via `@ScaledMetric`, so the
/// whole scale grows and shrinks with the user's preference while preserving the
/// modular ratios.
///
/// Use `.opsekFont(.bodyMedium)` instead of `.font(OpsekTypography.bodyMedium)`.
public struct OpsekFontStyle: Sendable {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    /// The text style the size scales relative to. Pick the nearest macOS text
    /// style so the scaling curve feels natural for that size band.
    let relativeTo: Font.TextStyle

    public init(size: CGFloat, weight: Font.Weight, design: Font.Design = .default, relativeTo: Font.TextStyle) {
        self.size = size
        self.weight = weight
        self.design = design
        self.relativeTo = relativeTo
    }
}

public extension OpsekFontStyle {
    // Densified to the design handoff's scale: 25 h1, 17 modal titles,
    // 14 card titles, 13/600 row labels, 12.5 body, 11.5 small, mono 11,
    // mono chips and eyebrows 9.5. Weights follow the prototype (800 on
    // titles and numerals, 600 on rows).
    static let displayLarge   = OpsekFontStyle(size: 54, weight: .bold,     relativeTo: .largeTitle)
    static let titleLarge     = OpsekFontStyle(size: 25, weight: .bold,     relativeTo: .title)
    static let titleMedium    = OpsekFontStyle(size: 17, weight: .bold,     relativeTo: .title2)
    static let titleSmall     = OpsekFontStyle(size: 14, weight: .bold,     relativeTo: .title3)
    static let bodyLarge      = OpsekFontStyle(size: 14, weight: .regular,  relativeTo: .body)
    static let bodyMedium     = OpsekFontStyle(size: 12.5, weight: .regular, relativeTo: .body)
    static let bodyEmphasis   = OpsekFontStyle(size: 12.5, weight: .medium, relativeTo: .body)
    static let labelMedium    = OpsekFontStyle(size: 13, weight: .semibold, relativeTo: .callout)
    static let labelSmall     = OpsekFontStyle(size: 12.5, weight: .semibold, relativeTo: .callout)
    static let caption        = OpsekFontStyle(size: 11.5, weight: .regular, relativeTo: .caption)
    static let mono           = OpsekFontStyle(size: 11, weight: .regular, design: .monospaced, relativeTo: .caption)
    /// Prominent mono for standalone machine values.
    static let monoMedium     = OpsekFontStyle(size: 12, weight: .regular, design: .monospaced, relativeTo: .callout)
    /// Small mono for machine values: chips, table meta, tick captions.
    static let monoSmall      = OpsekFontStyle(size: 9.5, weight: .medium, design: .monospaced, relativeTo: .caption2)
    /// Uppercase card eyebrows ("SECURITY SCORE"). Pair with `.kicker()`.
    static let kicker         = OpsekFontStyle(size: 9.5, weight: .medium, design: .monospaced, relativeTo: .caption2)
    static let iconXSmall     = OpsekFontStyle(size: 10, weight: .semibold, relativeTo: .caption2)
    static let iconCaption    = OpsekFontStyle(size: 11, weight: .semibold, relativeTo: .caption2)
    static let iconSmall      = OpsekFontStyle(size: 12, weight: .medium,   relativeTo: .caption)
    static let iconMedium     = OpsekFontStyle(size: 15, weight: .medium,   relativeTo: .body)
}

private struct OpsekScaledFont: ViewModifier {
    @Environment(\.opsekUIScale) private var uiScale
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(_ style: OpsekFontStyle) {
        _scaledSize = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
        weight = style.weight
        design = style.design
    }

    func body(content: Content) -> some View {
        // Two multipliers compose: the user's text-size preference
        // (ScaledMetric) and the live window zoom (opsekUIScale).
        content.font(.system(size: scaledSize * uiScale, weight: weight, design: design))
    }
}

public extension View {
    /// Apply an OPSEK type token that scales with the system text-size setting.
    func opsekFont(_ style: OpsekFontStyle) -> some View {
        modifier(OpsekScaledFont(style))
    }

    /// Card eyebrow treatment: small mono caps with wide tracking. Color is
    /// left to the call site (usually `textMuted`).
    func kicker() -> some View {
        self
            .opsekFont(.kicker)
            .textCase(.uppercase)
            .tracking(1.4)
    }
}
