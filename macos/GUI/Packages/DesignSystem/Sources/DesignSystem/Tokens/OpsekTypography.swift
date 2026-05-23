import SwiftUI

/// OPSEK typography scale. Maps semantic roles to concrete Fonts so screens
/// don't reach for `Font.system(...)` directly.
public enum OpsekTypography {
    /// Hero numbers — security score, big headers.
    public static let displayLarge = Font.system(size: 56, weight: .bold, design: .rounded)

    public static let titleLarge = Font.system(size: 28, weight: .semibold, design: .default)
    public static let titleMedium = Font.system(size: 22, weight: .semibold, design: .default)
    public static let titleSmall = Font.system(size: 17, weight: .semibold, design: .default)

    public static let bodyLarge = Font.system(size: 16, weight: .regular, design: .default)
    public static let bodyMedium = Font.system(size: 14, weight: .regular, design: .default)

    public static let labelMedium = Font.system(size: 13, weight: .medium, design: .default)
    public static let labelSmall = Font.system(size: 11, weight: .medium, design: .default)

    public static let caption = Font.system(size: 12, weight: .regular, design: .default)

    /// Monospaced font reserved for log streams and code-style content.
    public static let mono = Font.system(size: 12, weight: .regular, design: .monospaced)
}
