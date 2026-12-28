import SwiftUI

/// Opsek brand color tokens.
///
/// Values build on the Opsek design handoff. The handoff defines both
/// theme palettes as CSS custom properties. Tokens are auto-theme: every
/// surface and text color resolves at render time to a light or dark value
/// through `Color(light:dark:)`.
///
/// Palette intent:
///   - **Primary brand is orange `#FF720E`**, constant across themes.
///   - **Danger and critical** foregrounds adapt to the panel behind them.
///     Danger *buttons* use a reserved red fill.
///   - **Text is alphas of the ink** (`#202728` light, `#E9E7E4` dark), like
///     the handoff's `--t65` and `--t45` variables.
///   - **Hairlines and fills** are alphas of the ink in light and alphas of
///     white in dark, like the handoff's `--line07`, `--line12`, `--line18`, `--line28` variables.
public enum OpsekColors {
    // MARK: - Surfaces

    /// Window/page background (handoff `--win`).
    public static let background = Color(
        light: hex(0xEBE9E5),
        dark:  hex(0x15191B)
    )

    /// Secondary surface: card section headers, row hover, preset hover
    /// (handoff `--card2`).
    public static let card2 = Color(
        light: hex(0xF4F2EF),
        dark:  hex(0x303A3C)
    )

    public static let surface = card2

    /// Card / panel background, one step elevated from `background`
    /// (handoff `--card`). Also used by modal sheets.
    public static let surfaceElevated = Color(
        light: hex(0xFFFFFF),
        dark:  hex(0x22292B)
    )

    /// Input field background (handoff `--field`).
    public static let field = Color(
        light: hex(0xF3F1EE),
        dark:  hex(0x141A1B)
    )

    /// Warm orange-tinted surface: secondary-button hover, selected rows
    /// (handoff `--cream`).
    public static let cream = Color(
        light: hex(0xFFF0E3),
        dark:  hex(0x3A2D23)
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

    /// Muted text: eyebrows, mono meta, captions (handoff `--t45`).
    public static let t45 = Color(
        light: Color(hex: 0x202728, alpha: 0.45),
        dark:  Color(hex: 0xE9E7E4, alpha: 0.44)
    )

    /// Supporting copy must remain legible on both neutral and selected rows.
    public static let textSecondary = t65

    public static let textMuted = t65

    // MARK: - Hairlines, borders & fills
    //
    // Alphas of the ink in light, alphas of white in dark, the handoff's
    // `--line07`, `--line12`, `--line18`, `--line28` and `--fill05/--fill06/--fill09` variables.

    public static let line07 = Color(light: Color(hex: 0x202728, alpha: 0.07), dark: Color(hex: 0xFFFFFF, alpha: 0.06))
    public static let line12 = Color(light: Color(hex: 0x202728, alpha: 0.12), dark: Color(hex: 0xFFFFFF, alpha: 0.12))
    public static let line18 = Color(light: Color(hex: 0x202728, alpha: 0.18), dark: Color(hex: 0xFFFFFF, alpha: 0.20))
    public static let line28 = Color(light: Color(hex: 0x202728, alpha: 0.28), dark: Color(hex: 0xFFFFFF, alpha: 0.30))

    public static let fill05 = Color(light: Color(hex: 0x202728, alpha: 0.05), dark: Color(hex: 0xFFFFFF, alpha: 0.05))
    public static let fill06 = Color(light: Color(hex: 0x202728, alpha: 0.06), dark: Color(hex: 0xFFFFFF, alpha: 0.06))
    public static let fill09 = Color(light: Color(hex: 0x202728, alpha: 0.09), dark: Color(hex: 0xFFFFFF, alpha: 0.09))

    /// Distinct tones for panel outlines, internal rules, and selected tiles.
    public static let border = Color(light: hex(0xC4C3BF), dark: hex(0x505C5E))
    public static let divider = Color(light: hex(0xD3D4D0), dark: hex(0x414A4C))
    public static let selectionBorder = Color(light: hex(0xE7B58E), dark: hex(0x875B39))

    // MARK: - Brand & action colours
    //
    // The Opsek orange is the primary action color across the app. Constant
    // across themes so the brand stays recognisable in both modes.

    /// Primary brand orange: iris logo, primary CTAs, active rail item.
    public static let accent = Color(hex: 0xFF720E)

    public static let accentHover = Color(hex: 0xFF8530)

    public static let accentPressed = Color(hex: 0xE9620A)

    /// Lighter orange for tints (selected-row backgrounds, soft badges).
    public static let accentMuted = Color(hex: 0xFA9852)

    static let toolbarEdge = Color(light: warning, dark: accent)
    static let toolbarOutline = toolbarEdge.opacity(0.86)
    static let toolbarWash = accent.opacity(0.09)

    // MARK: - On-fill text

    /// A fixed dark foreground stays legible across all three orange fills.
    public static let textOnAccent = chromeBottom

    /// Foreground for text/icons sitting on the danger red fill.
    public static let textOnDanger = Color(hex: 0xFFFFFF)

    // MARK: - Semantic state (severity foregrounds from the handoff)

    public static let success = Color(
        light: hex(0x2F6F43),
        dark:  hex(0x83C69A)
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

    public static let info = low

    // Keep status text readable even when its row is highlighted.
    public static let strictWash = amber1.opacity(0.04)
    public static let mediumWash = amber2.opacity(0.05)
    public static let lowWash = low.opacity(0.04)
    public static let subtlePressed = line18
    public static let selectionMark = warning

    /// Also used on the always-dark log panel, regardless of app appearance.
    public static let dangerOnDark = Color(hex: 0xFF9C8B)

    /// Destructive actions, error messages and high-severity badges.
    public static let danger = Color(light: hex(0xAB250C), dark: dangerOnDark)

    /// Critical severity foreground on a lightly tinted badge.
    public static let criticalFg = Color(light: hex(0xA52708), dark: hex(0xFFA5B5))

    // MARK: - Danger button fill
    //
    // The handoff's destructive *buttons* use a reserved red fill with white
    // text, distinct from the `danger` foreground used for text and chips.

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
    public static let textOnChrome = Color(hex: 0xFFFFFF)
    /// Secondary text/icons on chrome (inactive nav items).
    public static let textOnChromeSecondary = Color(hex: 0xFFFFFF, alpha: 0.78)
    /// Muted labels on the navigation rail.
    public static let textOnChromeMuted = Color(hex: 0xFFFFFF, alpha: 0.62)
    /// Hairlines and hover fills on chrome.
    public static let chromeHairline = Color(hex: 0xFFFFFF, alpha: 0.08)

    // MARK: - Scrim
    //
    // Dimming layer behind blocking overlays. A brand-tinted near-black, not
    // pure #000 (the brand bans pure black and white). Apply opacity at the call
    // site. Mode-independent: a scrim is meant to read as "dark" in both themes.
    public static let scrim = hex(0x0B0D0E)
}

// MARK: - Color helpers

private let dynamicProviderCounter = ManagedCounter()

extension Color {
    /// Returns a color that picks `light` in light appearance and `dark`
    /// in dark appearance. Backed by `NSColor.init(name:dynamicProvider:)`
    /// with a unique stable name. AppKit's cache needs the name to invoke
    /// the provider on every appearance change. The dark check matches
    /// `appearance.name` directly. `bestMatch(from:)` returns nil for
    /// appearances outside its list and misses some accessibility variants.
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
