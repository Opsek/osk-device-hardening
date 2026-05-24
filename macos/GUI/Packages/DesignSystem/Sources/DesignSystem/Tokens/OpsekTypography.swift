import SwiftUI

/// OPSEK typography scale. Maps semantic roles to concrete Fonts so screens
/// don't reach for `Font.system(...)` directly.
///
/// Stack rationale (see `.impeccable.md` for the brief):
///   - **SF Pro Display + SF Pro Text** for everything UI. Familiar to
///     novice macOS users, matches the rest of the system, what
///     1Password 8 and Things 3 do. The semibold-on-display + regular-on-text
///     pairing replaces the previous bold-rounded display.
///   - **SF Mono** stays the log / path font and nothing else. Mono is
///     not a UI affordance here, it's a content type.
///   - **New York (Medium)** is reserved for short editorial moments
///     (onboarding intro copy, security-check explanation panel, the
///     LockedFeatureSheet body). Apple keeps it almost exclusively for
///     their own editorial surfaces, so its presence here signals
///     reading care without being decorative.
///
/// Scale uses a 1.25 modular step in `rem`-equivalent points (fixed —
/// this is a desktop app, not marketing). The display sizes lean
/// **semibold** rather than bold because bold on Mac feels shouty in
/// a calm-clinical interface.
public enum OpsekTypography {

    // MARK: - Display

    /// Hero numbers — security score, big headers. Display face, tight
    /// tracking, semibold weight, design `.default` (not rounded) for the
    /// new clinical tone.
    public static let displayLarge = Font.system(size: 40, weight: .semibold, design: .default)

    // MARK: - Titles

    public static let titleLarge = Font.system(size: 28, weight: .semibold, design: .default)
    public static let titleMedium = Font.system(size: 22, weight: .medium, design: .default)
    public static let titleSmall = Font.system(size: 17, weight: .medium, design: .default)

    // MARK: - Body

    public static let bodyLarge = Font.system(size: 17, weight: .regular, design: .default)
    public static let bodyMedium = Font.system(size: 15, weight: .regular, design: .default)
    /// Use to emphasise a noun or value inside running body text.
    public static let bodyEmphasis = Font.system(size: 15, weight: .medium, design: .default)

    // MARK: - Labels & captions

    /// Form labels, button text, table headers — short, mid-weight.
    public static let labelMedium = Font.system(size: 13, weight: .medium, design: .default)
    public static let labelSmall = Font.system(size: 11, weight: .medium, design: .default)

    /// Captions, hints, secondary metadata.
    public static let caption = Font.system(size: 12, weight: .regular, design: .default)

    // MARK: - Specialty

    /// Monospaced font reserved for log streams, file paths and code-style
    /// content. **Never** use it for UI labels.
    public static let mono = Font.system(size: 12, weight: .regular, design: .monospaced)

    /// Editorial serif (New York). Reserved for short pedagogical passages
    /// — onboarding intro, security-check explainer, locked-feature sheet
    /// body. Falls back to SF Pro Text on the rare system without
    /// New York installed.
    public static let editorial = Font.custom("New York Medium", size: 17, relativeTo: .body)

    /// Small editorial caption, same family as `editorial`. Used under
    /// hero metrics where a hint of warmth helps the number breathe.
    public static let editorialCaption = Font.custom("New York Medium", size: 13, relativeTo: .caption)
}
