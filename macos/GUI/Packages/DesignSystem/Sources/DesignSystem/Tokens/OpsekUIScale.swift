import SwiftUI

/// Window-driven zoom for the whole interface.
///
/// The design handoff is drawn at a 1240x820 window; its 12.5px body reads
/// right at that size but turns microscopic when the window fills a 27 inch
/// display. The root view measures the window and publishes a scale factor
/// through the environment; every `.opsekFont` and `.opsekNumeral`, plus the
/// structural widths that read it, grow with the window in real time.
/// Fonts scale as real point sizes, so text stays crisp at any factor.
public enum OpsekUIScale {
    /// The size the handoff was designed at (the app's default window).
    public static let baseWindowSize = CGSize(width: 1240, height: 820)
    /// Upper bound so a fullscreen 5K window doesn't turn into a kiosk.
    public static let maxScale: CGFloat = 1.6

    /// Scale for a live window size: 1 at the design size and below,
    /// proportional above it, capped at `maxScale`. The smaller dimension
    /// wins so content never outgrows the window's height.
    public static func scale(for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        let proportional = min(
            size.width / baseWindowSize.width,
            size.height / baseWindowSize.height
        )
        return min(max(proportional, 1), maxScale)
    }
}

private struct OpsekUIScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

public extension EnvironmentValues {
    /// Current window zoom factor. Injected at the root; defaults to 1 so
    /// previews and sheets render at design size.
    var opsekUIScale: CGFloat {
        get { self[OpsekUIScaleKey.self] }
        set { self[OpsekUIScaleKey.self] = newValue }
    }
}

/// Big standalone numerals (the 54pt score, the 30pt counters). Follows
/// Dynamic Type and the window zoom, like `.opsekFont`.
private struct OpsekNumeralFont: ViewModifier {
    @Environment(\.opsekUIScale) private var uiScale
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight

    init(size: CGFloat, weight: Font.Weight) {
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: scaledSize * uiScale, weight: weight))
    }
}

public extension View {
    func opsekNumeral(_ size: CGFloat, weight: Font.Weight = .bold) -> some View {
        modifier(OpsekNumeralFont(size: size, weight: weight))
    }
}
