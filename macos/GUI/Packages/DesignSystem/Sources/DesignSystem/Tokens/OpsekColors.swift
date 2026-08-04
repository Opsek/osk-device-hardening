import SwiftUI

/// OPSEK brand color tokens.
///
/// Hex values come directly from https://www.opsek.io CSS and are the
/// official OPSEK palette. To change a value, change it at opsek.io first
/// and then mirror it here so the marketing site and the app stay in sync.
///
/// Tokens are auto-theme: every surface and text colour resolves at render
/// time to a light or dark value via `Color(light:dark:)`. Both modes are
/// tuned deliberately so neither reads as a fallback.
///
/// Palette intent:
///   - **Primary brand is orange `#F87414`**, not red. The OPSEK iris in
///     the logo is orange; mirroring that in the app keeps brand identity
///     consistent.
///   - **Primary action is the same orange** so novice users associate
///     "click here" with the brand. Hover deepens to `#FF5400` (the
///     saturated CTA variant on the marketing site).
///   - **Danger / destructive actions use coral red `#FD495C`**, the
///     same red opsek.io uses for error states. Reserved for Restore,
///     Purge, Reset, Paranoid Mode. No pulsing.
///   - **Dark surfaces** trace `#15191A` to `#202728` (same scale as the
///     marketing site). **Light surfaces** are a warm off-white tuned
///     to make the orange sing without burning eyes.
public enum OpsekColors {
    // MARK: - Surfaces

    /// Page background. Warm off-white in light, deep ink in dark.
    public static let background = Color(
        light: hex(0xFAFAF7),       // warm off-white
        dark:  hex(0x15191A)        // opsek.io main dark surface
    )

    /// Card / panel background, one step elevated from `background`.
    public static let surface = Color(
        light: hex(0xF2F1ED),       // slightly warmer than background
        dark:  hex(0x181D1D)        // opsek.io darker surface variant
    )

    /// Modal sheets, popovers, the highest surface elevation.
    public static let surfaceElevated = Color(
        light: hex(0xFFFFFF),
        dark:  hex(0x202728)        // opsek.io elevated surface
    )

    /// Use for non-modal overlays (focus rings on inputs, sticky chips).
    public static let surfaceOverlay = Color(
        light: hex(0xE8E7E2),
        dark:  hex(0x2A3133)
    )

    // MARK: - Text

    public static let textPrimary = Color(
        light: hex(0x15191A),       // same slate as the logo wordmark
        dark:  hex(0xFFFFFF)        // opsek.io white text
    )

    public static let textSecondary = Color(
        light: hex(0x364153),       // opsek.io secondary slate
        dark:  hex(0xCDCDCD)        // opsek.io muted light grey
    )

    // Tuned so even small caption text clears WCAG AA (>=4.5:1) on its surfaces.
    public static let textMuted = Color(
        light: hex(0x4F5765),
        dark:  hex(0x9BA4A8)
    )

    // MARK: - Borders & dividers

    public static let border = Color(
        light: hex(0xDEDDD7),
        dark:  hex(0x2A3133)
    )

    public static let divider = Color(
        light: hex(0xEAE9E3),
        dark:  hex(0x1F2526)
    )

    // MARK: - Brand & action colours
    //
    // The OPSEK orange is the primary action color across the app. Same
    // value in light and dark so the brand stays recognisable in both
    // modes. Hover deepens to the saturated marketing-site orange.

    /// Primary brand orange. Used for the iris logo, primary CTAs and
    /// any high-emphasis UI element. Hex matches opsek.io exactly.
    public static let accent = Color(hex: 0xF87414)

    /// Hover / active state for `accent`. Matches opsek.io's CTA hover.
    public static let accentHover = Color(hex: 0xFF5400)

    /// Lighter orange for tints (selected-row backgrounds, soft badges).
    public static let accentMuted = Color(hex: 0xFA9852)

    /// Very light orange wash for backgrounds (info callouts in light
    /// mode). In dark mode, an orange-tinted elevated surface keeps the
    /// contrast in check.
    public static let accentWash = Color(
        light: hex(0xFEF0E6),
        dark:  hex(0x2A2018)
    )

    /// `actionPrimary` alias, resolves to the brand orange.
    public static let actionPrimary = accent
    public static let actionPrimaryHover = accentHover

    // MARK: - On-fill text
    //
    // Text and icons that sit ON TOP of a saturated fill (accent orange or
    // danger coral). White fails WCAG AA on both brand fills (white on
    // `accent` is ~2.8:1, white on `danger` is ~3.3:1, below the 4.5:1
    // needed for normal-weight label text). A deep ink reads cleanly on
    // both (~6.4:1 on orange, ~4.8:1 on coral) and keeps the calm clinical
    // tone. Same value in light and dark because the fill colour itself is
    // mode-independent. Never hard-code `.white` on a coloured button; go
    // through these tokens so the pairing stays auditable in one place.

    /// Foreground for text/icons sitting on the brand orange fill.
    public static let textOnAccent = Color(hex: 0x15191A)

    /// Foreground for text/icons sitting on the danger coral fill.
    public static let textOnDanger = Color(hex: 0x15191A)

    // MARK: - Semantic state

    public static let success = Color(
        light: hex(0x2E7D5B),
        dark:  hex(0x4FB07B)
    )

    /// Attention state. Burnt orange from the design handoff (warn-fg
    /// #B04E04 light, #FF9A52 dark), in the brand orange family rather
    /// than a yellow amber, so warning chips and ticks read like the
    /// prototype's.
    public static let warning = Color(
        light: hex(0xB04E04),
        dark:  hex(0xFF9A52)
    )

    /// Destructive / failure state. Coral red matches opsek.io's error
    /// colour. Reserved for Restore, Purge, Reset, Paranoid Mode and
    /// anything actually irreversible.
    public static let danger = Color(hex: 0xFD495C)

    public static let dangerMuted = Color(hex: 0xFB2C36)

    public static let info = Color(
        light: hex(0x2960A8),
        dark:  hex(0x5E94D0)
    )

    // MARK: - Chrome (sidebar rail)
    //
    // The navigation rail is deliberately dark in BOTH themes, tracing the
    // opsek.io dark-surface scale. These are fixed values, not auto-themed:
    // the rail is brand chrome, not content surface. Text on chrome uses
    // dedicated tokens so no view hard-codes white.

    /// Top of the rail's vertical gradient (elevated dark surface).
    public static let chromeTop = Color(hex: 0x202728)
    /// Bottom of the rail's vertical gradient (deep ink).
    public static let chromeBottom = Color(hex: 0x15191A)
    /// Primary text/icons on chrome.
    public static let textOnChrome = Color(hex: 0xFFFFFF)
    /// Secondary text/icons on chrome (inactive nav items).
    public static let textOnChromeSecondary = Color(hex: 0xCDCDCD)
    /// Muted labels on chrome (eyebrow, version footer).
    public static let textOnChromeMuted = Color(hex: 0xFFFFFF, alpha: 0.38)
    /// Hairlines and hover fills on chrome.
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
