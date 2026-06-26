import SwiftUI

/// OPSEK typography scale.
///
/// macOS has no system-wide Dynamic Type slider, so SwiftUI's
/// `Font.TextStyle` defaults (`.body` ≈ 13pt, `.callout` ≈ 12pt) read as
/// cramped on a 14"+ Retina display. The explicit point sizes below are
/// tuned for desktop reading distance: comfortably bigger than the system
/// defaults without crossing into iPad territory.
///
/// Stack:
///   - **SF Pro Display + SF Pro Text** (system) for everything UI.
///   - **SF Mono** for logs and paths only, never as a UI affordance.
///   - **New York (Medium)** for short editorial moments (onboarding intro
///     copy, security-check explanation panel, the LockedFeatureSheet body).
///
/// Weights lean semibold over bold to keep the calm-clinical tone.
public enum OpsekTypography {

    // MARK: - Display

    /// Hero numbers: security score, big headers.
    public static let displayLarge = Font.system(size: 64, weight: .semibold, design: .default)

    // MARK: - Titles

    public static let titleLarge = Font.system(size: 32, weight: .semibold, design: .default)
    public static let titleMedium = Font.system(size: 24, weight: .medium, design: .default)
    public static let titleSmall = Font.system(size: 20, weight: .medium, design: .default)

    // MARK: - Body

    public static let bodyLarge = Font.system(size: 18, weight: .regular, design: .default)
    public static let bodyMedium = Font.system(size: 16, weight: .regular, design: .default)
    /// Use to emphasise a noun or value inside running body text.
    public static let bodyEmphasis = Font.system(size: 16, weight: .medium, design: .default)

    // MARK: - Labels & captions

    /// Form labels, button text, table headers: short, mid-weight.
    public static let labelMedium = Font.system(size: 15, weight: .medium, design: .default)
    public static let labelSmall = Font.system(size: 14, weight: .medium, design: .default)

    /// Captions, hints, secondary metadata.
    public static let caption = Font.system(size: 13, weight: .regular, design: .default)

    // MARK: - Specialty

    /// Monospaced font reserved for log streams, file paths and code-style
    /// content. **Never** use it for UI labels.
    public static let mono = Font.system(size: 13, weight: .regular, design: .monospaced)

    // MARK: - Icons
    //
    // SF Symbol sizing tokens that centralise glyph scale rather than
    // scattering raw `.system(size:)` literals across feature views.

    /// Tiny inline glyphs (chevrons, disclosure marks).
    public static let iconXSmall = Font.system(size: 11, weight: .semibold)
    /// Small inline glyphs sitting next to caption text.
    public static let iconCaption = Font.system(size: 12, weight: .semibold)
    /// Default button / row leading glyph.
    public static let iconSmall = Font.system(size: 13, weight: .medium)
    /// Emphasis glyph on high-emphasis buttons (Danger / hero CTAs).
    public static let iconMedium = Font.system(size: 16, weight: .medium)

    /// Editorial serif (New York) for short pedagogical passages: onboarding
    /// intro, security-check explainer, locked-feature sheet body. Bound to
    /// `.body` text style so it scales with the system.
    public static let editorial = Font.custom("New York Medium", size: 18, relativeTo: .body)

    /// Small editorial caption, same family as `editorial`. Used under
    /// hero metrics where a hint of warmth helps the number breathe.
    public static let editorialCaption = Font.custom("New York Medium", size: 14, relativeTo: .caption)
}
