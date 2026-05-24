import SwiftUI

/// OPSEK semantic color tokens.
///
/// Tokens are auto-theme: every surface and text colour resolves at render
/// time to a hand-tuned light or dark value via `Color(light:dark:)`. We
/// don't auto-invert — both modes were designed deliberately so neither
/// feels like a fallback.
///
/// Palette intent (see `.impeccable.md` for the brief):
///   - **Neutrals are tinted**: warm (hue 60) in light, cool (hue 250) in
///     dark. The hint is subtle (chroma ≤ 0.012) but creates subconscious
///     cohesion between brand and surfaces.
///   - **Primary action is slate-blue, not red**. Novice users reach for
///     "Apply" hundreds of times; alarming them on every click would
///     destroy the calm tone. Red is reserved for destructive actions
///     only (Restore, Purge, Reset).
///   - **OPSEK red lives on as `danger` and `brand`**, used sparingly so
///     it keeps its power.
public enum OpsekColors {
    // MARK: - Surfaces

    /// Page background. Warm off-white in light, cool ink in dark.
    public static let background = Color(
        light: hex(0xFAFAF8),       // ≈ oklch(0.98 0.004 60)
        dark:  hex(0x111319)        // ≈ oklch(0.17 0.008 250)
    )

    /// Card / panel background, one step elevated from `background`.
    public static let surface = Color(
        light: hex(0xF2F2EE),       // ≈ oklch(0.965 0.004 60)
        dark:  hex(0x191C24)        // ≈ oklch(0.21 0.008 250)
    )

    /// Modal sheets, popovers, the highest surface elevation.
    public static let surfaceElevated = Color(
        light: hex(0xFFFFFF),
        dark:  hex(0x1F232D)        // ≈ oklch(0.25 0.008 250)
    )

    /// Use sparingly for non-modal overlays (eg. focus rings on inputs).
    public static let surfaceOverlay = Color(
        light: hex(0xECECE6),
        dark:  hex(0x2B303C)
    )

    // MARK: - Text

    public static let textPrimary = Color(
        light: hex(0x2A2D35),       // ≈ oklch(0.22 0.01 270)
        dark:  hex(0xF1F1ED)        // ≈ oklch(0.96 0.005 60)
    )

    public static let textSecondary = Color(
        light: hex(0x5F636E),       // ≈ oklch(0.45 0.012 270)
        dark:  hex(0xA8ADB8)        // ≈ oklch(0.72 0.008 250)
    )

    public static let textMuted = Color(
        light: hex(0x8C9099),
        dark:  hex(0x787E89)        // ≈ oklch(0.55 0.008 250)
    )

    // MARK: - Borders & dividers

    public static let border = Color(
        light: hex(0xDEDED8),
        dark:  hex(0x363B47)
    )

    public static let divider = Color(
        light: hex(0xEAEAE4),
        dark:  hex(0x232732)
    )

    // MARK: - Action colours
    //
    // `actionPrimary` is the calming slate-blue used for Apply / Confirm /
    // Continue. It carries the affordance weight without raising the
    // alarm. `accent` is the OPSEK red — same value in light and dark —
    // reserved for brand moments and destructive actions.

    public static let actionPrimary = Color(
        light: hex(0x2E3F66),       // ≈ oklch(0.42 0.10 250)
        dark:  hex(0x6B82B2)        // ≈ oklch(0.62 0.10 250)
    )

    public static let actionPrimaryHover = Color(
        light: hex(0x243454),
        dark:  hex(0x8198C6)
    )

    /// OPSEK signature red. Only ever a brand or destructive-action signal.
    public static let accent = Color(hex: 0xE63946)
    public static let accentMuted = Color(hex: 0x8B1E2A)

    /// Alias used by destructive controls. Same value as `accent`.
    public static let danger = accent

    // MARK: - Semantic state (light/dark tuned)

    public static let success = Color(
        light: hex(0x2E7D5B),       // ≈ oklch(0.52 0.10 145)
        dark:  hex(0x4FB07B)        // ≈ oklch(0.66 0.13 145)
    )

    public static let warning = Color(
        light: hex(0xB7791F),
        dark:  hex(0xE0A246)
    )

    public static let info = Color(
        light: hex(0x2960A8),
        dark:  hex(0x5E94D0)
    )
}

// MARK: - Color helpers

extension Color {
    /// Returns a colour that picks `light` in light appearance and `dark`
    /// in dark appearance. Wraps `NSColor.dynamicProvider` so SwiftUI
    /// re-evaluates whenever the system appearance toggles.
    init(light: Color, dark: Color) {
        self = Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(
                from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastVibrantDark]
            ) != nil
            return isDark ? NSColor(dark) : NSColor(light)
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
