import SwiftUI

/// Window-driven zoom for the whole interface.
///
/// The design handoff is drawn at a 1240x860 window. At that size the app
/// renders at the handoff's exact values. The root view measures the window
/// and publishes a scale factor through the environment. Every `.opsekFont`
/// and `.opsekNumeral`, plus the structural widths that read the factor,
/// grow with the window in real time.
/// Fonts scale as real point sizes, so text stays crisp at any factor.
public enum OpsekUIScale {
    /// The size the handoff was designed at (the app's default window).
    public static let baseWindowSize = CGSize(width: 1240, height: 860)
    /// No baseline boost: at the design size everything renders at the
    /// handoff's exact pixel values.
    public static let baselineBoost: CGFloat = 1.0
    /// Window-growth ceiling: a fullscreen 27 inch display tops out at 1.6x
    /// the handoff.
    public static let maxScale: CGFloat = 1.6

    /// Scale for a live window size: 1.0 at the design size and below,
    /// growing proportionally with the window above it. The smaller
    /// dimension wins so content never outgrows the window's height.
    public static func scale(for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return baselineBoost }
        let proportional = min(
            size.width / baseWindowSize.width,
            size.height / baseWindowSize.height
        )
        return min(max(proportional, 1), maxScale)
    }
}

/// Fixed chrome metrics shared between the shell and the components that
/// must compensate for them (the modal host centers on the whole window,
/// not just the content pane beside the rail).
public enum OpsekChrome {
    /// Navigation rail width at scale 1.
    public static let railWidth: CGFloat = 198
}

public extension View {
    /// Keep the dark sidebar out of the native title bar in light mode.
    func opsekRailBackground() -> some View {
        background(
            LinearGradient(
                colors: [OpsekColors.chromeTop, OpsekColors.chromeBottom],
                startPoint: .top,
                endPoint: .bottom
            ),
            ignoresSafeAreaEdges: []
        )
    }
}

private struct OpsekUIScaleKey: EnvironmentKey {
    // Surfaces outside the root injection render at the design size: native
    // sheets and previews. In-window `opsekModal` overlays inherit the root
    // scale.
    static let defaultValue: CGFloat = OpsekUIScale.baselineBoost
}

public extension EnvironmentValues {
    /// Current window zoom factor, injected at the root. The default of 1.0
    /// makes detached surfaces render at the handoff's exact sizes.
    var opsekUIScale: CGFloat {
        get { self[OpsekUIScaleKey.self] }
        set { self[OpsekUIScaleKey.self] = newValue }
    }
}

/// Big standalone numerals (the 54pt score, the 30pt counters) in Inter
/// ExtraBold, per the handoff. Follows Dynamic Type and the window zoom,
/// like `.opsekFont`.
private struct OpsekNumeralFont: ViewModifier {
    @Environment(\.opsekUIScale) private var uiScale
    @ScaledMetric private var scaledSize: CGFloat
    private let fontName: String

    init(size: CGFloat, weight: Font.Weight) {
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
        fontName = OpsekFontName.resolve(design: .default, weight: weight)
    }

    func body(content: Content) -> some View {
        content.font(.custom(fontName, size: scaledSize * uiScale))
    }
}

public extension View {
    func opsekNumeral(_ size: CGFloat, weight: Font.Weight = .heavy) -> some View {
        modifier(OpsekNumeralFont(size: size, weight: weight))
    }
}
