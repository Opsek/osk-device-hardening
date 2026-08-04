import SwiftUI

/// OPSEK brand color tokens.
///
/// Values mirror the design handoff (`proto/design_handoff_opsek_security_app`)
/// 1:1 — both theme palettes are CSS custom properties there. Tokens are
/// auto-theme: every surface and text colour resolves at render time to a
/// light or dark value via `Color(light:dark:)`.
///
/// Palette intent:
///   - **Primary brand is orange `#FF720E`**, constant across themes. Hover
///     `#FF8530`, pressed `#E9620A`.
///   - **Danger / destructive** foreground `#C2300B`, critical `#A52708`
///     (constants). Danger *buttons* use the reserved red fill `#D23B2F`.
///   - **Text and hairlines are alphas of the ink** (`#202728` light,
///     `#E9E7E4` dark), exactly like the handoff's `--t65/--t55/--t45` and
///     `--line07…--line28` variables.
public enum OpsekColors {
    // MARK: - Surfaces

    /// Window/page background (handoff `--win`).
    public static let background = Color(
        light: hex(0xF3F1EE),
        dark:  hex(0x181E1F)
    )

    /// Secondary surface: card section headers, row hover, preset hover
    /// (handoff `--card2`).
    public static let card2 = Color(
        light: hex(0xFBFAF8),
        dark:  hex(0x242B2C)
    )

    /// Alias of `card2` kept for existing call sites.
    public static let surface = card2

    /// Card / panel background, one step elevated from `background`
    /// (handoff `--card`). Also used by modal sheets.
    public static let surfaceElevated = Color(
        light: hex(0xFFFFFF),
        dark:  hex(0x1F2627)
    )

    /// Translucent neutral fill for chips and hover washes on cards
    /// (handoff `--fill09`).
    public static let surfaceOverlay = fill09

    /// Input field background (handoff `--field`).
    public static let field = Color(
        light: hex(0xF3F1EE),
        dark:  hex(0x141A1B)
    )

    /// Warm orange-tinted surface: secondary-button hover, selected rows
    /// (handoff `--cream`).
    public static let cream = Color(
        light: hex(0xFFF7F1),
        dark:  hex(0x2B241E)
    )

    /// Ink-filled card for dark banner moments (running state, brand card),
    /// dark in BOTH themes (handoff `--inkcard`).
    public static let inkCard = Color(
        light: hex(0x202728),
        dark:  hex(0x242C2D)
    )

    // MARK: - Text

    /// Primary ink (handoff `--ink`).
    public static let textPrimary = Color(
        light: hex(0x202728),
        dark:  hex(0xE9E7E4)
    )

    /// Emphasized secondary text (handoff `--t65`).
    public static let t65 = Color(
        light: Color(hex: 0x202728, alpha: 0.65),
        dark:  Color(hex: 0xE9E7E4, alpha: 0.72)
    )

    /// Secondary text: descriptions, labels (handoff `--t55`).
    public static let t55 = Color(
        light: Color(hex: 0x202728, alpha: 0.55),
        dark:  Color(hex: 0xE9E7E4, alpha: 0.58)
    )

    /// Muted text: eyebrows, mono meta, captions (handoff `--t45`).
    public static let t45 = Color(
        light: Color(hex: 0x202728, alpha: 0.45),
        dark:  Color(hex: 0xE9E7E4, alpha: 0.44)
    )

    /// Alias of `t55` kept for existing call sites.
    public static let textSecondary = t55

    /// Alias of `t45` kept for existing call sites.
    public static let textMuted = t45

    // MARK: - Hairlines, borders & fills
    //
    // Alphas of the ink in light, alphas of white in dark — the handoff's
    // `--line07…--line28` and `--fill05/--fill06/--fill09` variables.

    public static let line07 = Color(light: Color(hex: 0x202728, alpha: 0.07), dark: Color(hex: 0xFFFFFF, alpha: 0.06))
    public static let line08 = Color(light: Color(hex: 0x202728, alpha: 0.08), dark: Color(hex: 0xFFFFFF, alpha: 0.08))
    public static let line10 = Color(light: Color(hex: 0x202728, alpha: 0.10), dark: Color(hex: 0xFFFFFF, alpha: 0.10))
    public static let line12 = Color(light: Color(hex: 0x202728, alpha: 0.12), dark: Color(hex: 0xFFFFFF, alpha: 0.12))
    public static let line16 = Color(light: Color(hex: 0x202728, alpha: 0.16), dark: Color(hex: 0xFFFFFF, alpha: 0.16))
    public static let line18 = Color(light: Color(hex: 0x202728, alpha: 0.18), dark: Color(hex: 0xFFFFFF, alpha: 0.20))
    public static let line22 = Color(light: Color(hex: 0x202728, alpha: 0.22), dark: Color(hex: 0xFFFFFF, alpha: 0.24))
    public static let line28 = Color(light: Color(hex: 0x202728, alpha: 0.28), dark: Color(hex: 0xFFFFFF, alpha: 0.30))

    public static let fill05 = Color(light: Color(hex: 0x202728, alpha: 0.05), dark: Color(hex: 0xFFFFFF, alpha: 0.05))
    public static let fill06 = Color(light: Color(hex: 0x202728, alpha: 0.06), dark: Color(hex: 0xFFFFFF, alpha: 0.06))
    public static let fill09 = Color(light: Color(hex: 0x202728, alpha: 0.09), dark: Color(hex: 0xFFFFFF, alpha: 0.09))

    /// Card/panel border (handoff cards use `line10`).
    public static let border = line10

    /// Row separators and in-card hairlines (handoff `line07`).
    public static let divider = line07

    // MARK: - Brand & action colours
    //
    // The OPSEK orange is the primary action color across the app. Constant
    // across themes so the brand stays recognisable in both modes.

    /// Primary brand orange: iris logo, primary CTAs, active rail item.
    public static let accent = Color(hex: 0xFF720E)

    /// Hover state for `accent`.
    public static let accentHover = Color(hex: 0xFF8530)

    /// Pressed state for `accent`.
    public static let accentPressed = Color(hex: 0xE9620A)

    /// Lighter orange for tints (selected-row backgrounds, soft badges).
    public static let accentMuted = Color(hex: 0xFA9852)

    /// Very light orange wash for backgrounds (info callouts, secondary
    /// hover) — same values as `cream`.
    public static let accentWash = cream

    /// `actionPrimary` alias, resolves to the brand orange.
    public static let actionPrimary = accent
    public static let actionPrimaryHover = accentHover
    public static let actionPrimaryPressed = accentPressed

    // MARK: - On-fill text
    //
    // Text and icons that sit ON TOP of a saturated fill (accent orange or
    // danger red). The handoff imposes white on both fills; we accept the
    // contrast compromise (white on `#FF720E` is below WCAG AA for normal
    // text — the handoff's labels are short and semibold). Never hard-code
    // `.white` on a coloured button; go through these tokens.

    /// Foreground for text/icons sitting on the brand orange fill.
    public static let textOnAccent = Color(hex: 0xFFFFFF)

    /// Foreground for text/icons sitting on the danger red fill.
    public static let textOnDanger = Color(hex: 0xFFFFFF)

    // MARK: - Semantic state (severity foregrounds from the handoff)

    public static let success = Color(
        light: hex(0x2F6F43),
        dark:  hex(0x7FBF94)
    )

    /// Attention state. Burnt orange from the design handoff (warn-fg),
    /// in the brand orange family rather than a yellow amber.
    public static let warning = Color(
        light: hex(0xB04E04),
        dark:  hex(0xFF9A52)
    )

    /// Medium severity, first amber rung (handoff `--amber1-fg`).
    public static let amber1 = Color(
        light: hex(0x9A5A08),
        dark:  hex(0xF0B45C)
    )

    /// Medium severity, second amber rung (handoff `--amber2-fg`).
    public static let amber2 = Color(
        light: hex(0x8A6108),
        dark:  hex(0xF5C142)
    )

    /// Low severity, calm blue (handoff `--low-fg`).
    public static let low = Color(
        light: hex(0x1F5D80),
        dark:  hex(0x6FB1D8)
    )

    /// Alias of `low` kept for existing call sites.
    public static let info = low

    /// Destructive / high-severity foreground (constant across themes).
    /// Reserved for Restore, Purge, Reset, Paranoid Mode copy and HIGH chips.
    public static let danger = Color(hex: 0xC2300B)

    /// Critical severity foreground / fill (constant across themes).
    public static let criticalFg = Color(hex: 0xA52708)

    /// Hover shade paired with `danger` at legacy call sites
    /// (`DestructiveModalButton`). Matches `dangerButtonHover`.
    public static let dangerMuted = Color(hex: 0xC0342A)

    // MARK: - Danger button fill
    //
    // The handoff's destructive *buttons* use a reserved red fill with white
    // text — distinct from the `danger` foreground used for text and chips.

    public static let dangerButtonBg = Color(hex: 0xD23B2F)
    public static let dangerButtonHover = Color(hex: 0xC0342A)
    public static let dangerButtonPressed = Color(hex: 0xA82C24)

    // MARK: - Chrome (sidebar rail)
    //
    // The navigation rail is deliberately dark in BOTH themes. These are
    // fixed values, not auto-themed: the rail is brand chrome, not content
    // surface. Text on chrome uses dedicated tokens so no view hard-codes white.

    /// Top of the rail's vertical gradient.
    public static let chromeTop = Color(hex: 0x242C2D)
    /// Bottom of the rail's vertical gradient.
    public static let chromeBottom = Color(hex: 0x181E1F)
    /// Primary text/icons on chrome.
    public static let textOnChrome = Color(hex: 0xFFFFFF)
    /// Secondary text/icons on chrome (inactive nav items), white 62%.
    public static let textOnChromeSecondary = Color(hex: 0xFFFFFF, alpha: 0.62)
    /// Muted labels on chrome (eyebrow, version footer), white 35%.
    public static let textOnChromeMuted = Color(hex: 0xFFFFFF, alpha: 0.35)
    /// Hairlines and hover fills on chrome, white 8%.
    public static let chromeHairline = Color(hex: 0xFFFFFF, alpha: 0.08)

    // MARK: - Scrim
    //
    // Dimming layer behind blocking overlays. A brand-tinted near-black, not
    // pure #000 (CLAUDE.md bans pure black/white). Apply opacity at the call
    // site. Mode-independent: a scrim is meant to read as "dark" in both themes.
    public static let scrim = hex(0x0B0D0E)
}

// MARK: - Color helpers

private let dynamicProviderCounter = ManagedCounter()

extension Color {
    /// Returns a colour that picks `light` in light appearance and `dark`
    /// in dark appearance. Backed by `NSColor.init(name:dynamicProvider:)`
    /// with a unique stable name; the name is required by AppKit's cache
    /// to invoke the provider on every appearance change. The dark check
    /// matches `appearance.name` directly because `bestMatch(from:)`
    /// returns nil for non-listed appearances, giving false negatives
    /// on some accessibility variants.
    init(light: Color, dark: Color) {
        let id = dynamicProviderCounter.next()
        let name = NSColor.Name("opsek.dynamic.\(id)")
        self = Color(nsColor: NSColor(name: name) { appearance in
            let darkNames: Set<NSAppearance.Name> = [
                .darkAqua,
                .vibrantDark,
                .accessibilityHighContrastDarkAqua,
                .accessibilityHighContrastVibrantDark
            ]
            return darkNames.contains(appearance.name) ? NSColor(dark) : NSColor(light)
        })
    }

    /// Initializes from a 0xRRGGBB integer for compact token tables.
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

@inline(__always)
private func hex(_ value: UInt32) -> Color { Color(hex: value) }

/// Thread-safe counter for naming dynamic NSColors. Each `Color(light:dark:)`
/// gets its own NSColor name so AppKit's name-based cache invokes the
/// dynamic provider on every appearance change.
private final class ManagedCounter: @unchecked Sendable {
    private var value: UInt64 = 0
    private let lock = NSLock()
    func next() -> UInt64 {
        lock.lock(); defer { lock.unlock() }
        value &+= 1
        return value
    }
}
