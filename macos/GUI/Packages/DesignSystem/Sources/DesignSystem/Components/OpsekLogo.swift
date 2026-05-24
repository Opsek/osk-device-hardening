import SwiftUI

/// Renders the official OPSEK lockup (iris pictogram + "opsek" wordmark).
///
/// The image asset lives in the app target's Assets.xcassets and is
/// auto-themed: the light-appearance variant uses the slate wordmark
/// (`H-FullColor.png`) and the dark-appearance variant uses the white
/// wordmark (`H-FullColor-White.png`). AppKit picks the right one when
/// the system appearance toggles, so the call site just renders
/// `OpsekLogo()` and forgets about themes.
///
/// Sizes are expressed via `height` (the natural lockup is wider than
/// tall). 28pt is the sidebar default; 64pt fits the Settings → About
/// hero; 120pt+ is reserved for the onboarding welcome moment.
public struct OpsekLogo: View {
    public let height: CGFloat
    public let accessibilityHint: String?

    public init(height: CGFloat = 28, accessibilityHint: String? = nil) {
        self.height = height
        self.accessibilityHint = accessibilityHint
    }

    public var body: some View {
        Image("OpsekLogo", bundle: .main)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .accessibilityLabel(Text("OPSEK"))
            .accessibilityHint(Text(accessibilityHint ?? ""))
    }
}

/// Renders the OPSEK iris alone (no wordmark). Use when the wordmark
/// is redundant or doesn't fit — small status dots, repeated lists,
/// the menu bar status icon. Falls back to the smoke (monochrome
/// slate) variant since the orange iris alone would over-power most
/// dense contexts.
public struct OpsekMark: View {
    public let size: CGFloat

    public init(size: CGFloat = 20) {
        self.size = size
    }

    public var body: some View {
        Image("OpsekMark", bundle: .main)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
        OpsekLogo(height: 28)
        OpsekLogo(height: 64)
        OpsekLogo(height: 120)
        OpsekMark(size: 32)
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
