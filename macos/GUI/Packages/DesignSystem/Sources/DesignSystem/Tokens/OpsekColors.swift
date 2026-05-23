import SwiftUI

/// OPSEK semantic color tokens. Values are tuned for a dark-first interface;
/// light overrides exist where the contrast story differs but the brand stays
/// dark-leaning.
///
/// Always use semantic names (`background`, `surface`, `accent`) rather than
/// physical names ("black", "red"), so themes can swap palettes later without
/// touching call sites.
public enum OpsekColors {
    // MARK: - Surfaces
    public static let background = Color(hex: 0x0A0A0B)
    public static let surface = Color(hex: 0x14141A)
    public static let surfaceElevated = Color(hex: 0x1F1F27)
    public static let surfaceOverlay = Color(hex: 0x2A2A35)

    // MARK: - Accents
    /// OPSEK signature red, used for primary accent and danger states.
    public static let accent = Color(hex: 0xE63946)
    public static let accentMuted = Color(hex: 0x8B1E2A)

    // MARK: - Text
    public static let textPrimary = Color(hex: 0xF5F5F7)
    public static let textSecondary = Color(hex: 0xA1A1AA)
    public static let textMuted = Color(hex: 0x6B7280)

    // MARK: - Semantic state
    public static let success = Color(hex: 0x10B981)
    public static let warning = Color(hex: 0xF59E0B)
    public static let danger = accent
    public static let info = Color(hex: 0x3B82F6)

    // MARK: - Borders & dividers
    public static let border = Color(hex: 0x2A2A35)
    public static let divider = Color(hex: 0x1F1F27)
}

extension Color {
    /// Initializes from a 0xRRGGBB integer for compact token tables.
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}
