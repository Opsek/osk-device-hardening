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
    /// The handoff's raw pixel sizes (12.5px body, 9.5px mono) are browser
    /// mockup values, too small as real macOS points. Everything renders at
    /// least this much larger, preserving the mockup's proportions exactly,
    /// like viewing it at 125% zoom.
    public static let baselineBoost: CGFloat = 1.25
    /// Window-growth ceiling (relative, before the boost): a fullscreen
    /// 27 inch display tops out at 1.6 x 1.25 = 2x the mockup.
    public static let maxScale: CGFloat = 1.6

    /// Scale for a live window size: `baselineBoost` at the design size and
    /// below, growing proportionally with the window above it. The smaller
    /// dimension wins so content never outgrows the window's height.
    public static func scale(for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return baselineBoost }
        let proportional = min(
            size.width / baseWindowSize.width,
            size.height / baseWindowSize.height
        )
        return min(max(proportional, 1), maxScale) * baselineBoost
    }
}

/// Fixed chrome metrics shared between the shell and the components that
/// must compensate for them (the modal host centers on the whole window,
/// not just the content pane beside the rail).
public enum OpsekChrome {
    /// Navigation rail width at scale 1.
    public static let railWidth: CGFloat = 208
}

private struct OpsekUIScaleKey: EnvironmentKey {
    // Surfaces that never receive the root injection (native sheets,
    // previews, the onboarding cover) still get the readable baseline.
    static let defaultValue: CGFloat = OpsekUIScale.baselineBoost
}

public extension EnvironmentValues {
    /// Current window zoom factor. Injected at the root; defaults to the
    /// baseline boost so detached surfaces stay readable.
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
