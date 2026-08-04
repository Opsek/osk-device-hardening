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
/// Text styles resolve to the bundled **Inter** (UI) and **JetBrains Mono**
/// (data/eyebrows) fonts, registered at app launch by the app target
/// (`OpsekFontLoader`). If registration has not happened yet (SwiftUI
/// previews, package playgrounds), `Font.custom` falls back to the system
/// font at the same size, so nothing ever renders blank.
///
/// Use `.opsekFont(.bodyMedium)` instead of `.font(OpsekTypography.bodyMedium)`.
public struct OpsekFontStyle: Sendable {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    /// The text style the size scales relative to. Pick the nearest macOS text
    /// style so the scaling curve feels natural for that size band.
    let relativeTo: Font.TextStyle
    /// Styles applied to SF Symbol images must keep the system font: custom
    /// fonts carry no symbol glyphs.
    let usesSystemFont: Bool

    public init(
        size: CGFloat,
        weight: Font.Weight,
        design: Font.Design = .default,
        relativeTo: Font.TextStyle,
        usesSystemFont: Bool = false
    ) {
        self.size = size
        self.weight = weight
        self.design = design
        self.relativeTo = relativeTo
        self.usesSystemFont = usesSystemFont
    }

    /// PostScript name of the bundled font file matching this style's design
    /// and weight, or nil when the style keeps the system font. Weights
    /// without an exact cut map to the nearest bundled one (Inter ships
    /// Regular/Medium/SemiBold/Bold/ExtraBold; JetBrains Mono ships
    /// Regular/Medium/SemiBold/Bold).
    var customFontName: String? {
        guard !usesSystemFont else { return nil }
        return OpsekFontName.resolve(design: design, weight: weight)
    }
}

/// Maps (design, weight) pairs to the PostScript names of the bundled
/// Inter / JetBrains Mono TTFs. Shared by `.opsekFont` and `.opsekNumeral`.
enum OpsekFontName {
    static func resolve(design: Font.Design, weight: Font.Weight) -> String {
        if design == .monospaced {
            switch weight {
            case .medium: return "JetBrainsMono-Medium"
            case .semibold: return "JetBrainsMono-SemiBold"
            case .bold, .heavy, .black: return "JetBrainsMono-Bold"
            default: return "JetBrainsMono-Regular"
            }
        }
        switch weight {
        case .medium: return "Inter-Medium"
        case .semibold: return "Inter-SemiBold"
        case .bold: return "Inter-Bold"
        case .heavy, .black: return "Inter-ExtraBold"
        default: return "Inter-Regular"
        }
    }
}

public extension OpsekFontStyle {
    // Densified to the design handoff's scale: 54/800 score, 25/800 h1,
    // 17/800 modal titles, 14/700 card titles, 13/600 row labels, 12.5 body,
    // 11.5 small, mono 11, mono chips and eyebrows 9.5. Weights follow the
    // handoff: 800 (Inter ExtraBold) on titles and numerals, 600 on rows.
    static let displayLarge   = OpsekFontStyle(size: 54, weight: .heavy,    relativeTo: .largeTitle)
    static let titleLarge     = OpsekFontStyle(size: 25, weight: .heavy,    relativeTo: .title)
    static let titleMedium    = OpsekFontStyle(size: 17, weight: .heavy,    relativeTo: .title2)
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
    static let iconXSmall     = OpsekFontStyle(size: 10, weight: .semibold, relativeTo: .caption2, usesSystemFont: true)
    static let iconCaption    = OpsekFontStyle(size: 11, weight: .semibold, relativeTo: .caption2, usesSystemFont: true)
    static let iconSmall      = OpsekFontStyle(size: 12, weight: .medium,   relativeTo: .caption, usesSystemFont: true)
    static let iconMedium     = OpsekFontStyle(size: 15, weight: .medium,   relativeTo: .body, usesSystemFont: true)
}

private struct OpsekScaledFont: ViewModifier {
    @Environment(\.opsekUIScale) private var uiScale
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design
    private let customFontName: String?

    init(_ style: OpsekFontStyle) {
        _scaledSize = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
        weight = style.weight
        design = style.design
        customFontName = style.customFontName
    }

    func body(content: Content) -> some View {
        // Two multipliers compose: the user's text-size preference
        // (ScaledMetric) and the live window zoom (opsekUIScale).
        if let customFontName {
            content.font(.custom(customFontName, size: scaledSize * uiScale))
        } else {
            content.font(.system(size: scaledSize * uiScale, weight: weight, design: design))
        }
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
