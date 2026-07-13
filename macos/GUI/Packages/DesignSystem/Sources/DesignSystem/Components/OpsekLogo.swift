import SwiftUI

/// Renders the official OPSEK lockup (iris pictogram + "opsek" wordmark).
///
/// The image asset lives in the app target's Assets.xcassets and is
/// auto-themed via two vector SVG variants in `OpsekLogo.imageset`: the
/// light-appearance variant uses a slate wordmark, the dark-appearance
/// variant uses a cream wordmark. AppKit picks the right one when the
/// system appearance toggles, so the call site just renders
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
        let logo = Image("OpsekLogo", bundle: .main)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("OPSEK"))
        // Only attach a hint when there is one, rather than announcing an
        // empty string to VoiceOver.
        if let accessibilityHint {
            logo.accessibilityHint(Text(accessibilityHint))
        } else {
            logo
        }
    }
}

/// Renders the OPSEK iris alone (no wordmark). Use when the wordmark
/// is redundant or doesn't fit: small status dots, repeated lists,
/// the menu bar status icon, hero moments where the iris speaks for
/// itself.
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

#if canImport(PreviewsMacros)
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
#endif
