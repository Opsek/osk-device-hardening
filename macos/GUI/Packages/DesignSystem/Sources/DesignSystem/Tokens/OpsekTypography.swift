import SwiftUI

/// OPSEK typography scale.
///
/// Every token is bound to a SwiftUI `Font.TextStyle` (`.body`, `.headline`,
/// etc.) rather than a fixed point size. This is what makes the type
/// **respect the user's macOS text-size accessibility preference** and
/// scale predictably when the window grows or shrinks. The previous
/// `Font.system(size: 13)` approach produced fixed-pixel text that
/// always looked tiny on a 14"+ Retina display and never honoured the
/// "Larger Text" accessibility setting.
///
/// Stack rationale (see `.impeccable.md` for the brief):
///   - **SF Pro Display + SF Pro Text** (system) for everything UI.
///     Familiar to novice macOS users; matches the rest of the system.
///   - **SF Mono** stays the log / path font and nothing else. Mono is
///     not a UI affordance here, it's a content type.
///   - **New York (Medium)** is reserved for short editorial moments
///     (onboarding intro copy, security-check explanation panel, the
///     LockedFeatureSheet body).
///
/// Weights lean **semibold > bold** to keep the calm-clinical tone.
public enum OpsekTypography {

    // MARK: - Display

    /// Hero numbers — security score, big headers.
    public static let displayLarge = Font.system(.largeTitle, design: .default).weight(.semibold)

    // MARK: - Titles

    public static let titleLarge = Font.system(.title, design: .default).weight(.semibold)
    public static let titleMedium = Font.system(.title2, design: .default).weight(.medium)
    public static let titleSmall = Font.system(.title3, design: .default).weight(.medium)

    // MARK: - Body

    public static let bodyLarge = Font.system(.body, design: .default).weight(.regular)
    public static let bodyMedium = Font.system(.callout, design: .default).weight(.regular)
    /// Use to emphasise a noun or value inside running body text.
    public static let bodyEmphasis = Font.system(.callout, design: .default).weight(.medium)

    // MARK: - Labels & captions

    /// Form labels, button text, table headers — short, mid-weight.
    public static let labelMedium = Font.system(.subheadline, design: .default).weight(.medium)
    public static let labelSmall = Font.system(.footnote, design: .default).weight(.medium)

    /// Captions, hints, secondary metadata.
    public static let caption = Font.system(.caption, design: .default).weight(.regular)

    // MARK: - Specialty

    /// Monospaced font reserved for log streams, file paths and code-style
    /// content. **Never** use it for UI labels.
    public static let mono = Font.system(.caption, design: .monospaced).weight(.regular)

    /// Editorial serif (New York). Reserved for short pedagogical passages
    /// — onboarding intro, security-check explainer, locked-feature sheet
    /// body. Bound to `.body` text style so it scales with the system.
    public static let editorial = Font.custom("New York Medium", size: 17, relativeTo: .body)

    /// Small editorial caption, same family as `editorial`. Used under
    /// hero metrics where a hint of warmth helps the number breathe.
    public static let editorialCaption = Font.custom("New York Medium", size: 13, relativeTo: .caption)
}
