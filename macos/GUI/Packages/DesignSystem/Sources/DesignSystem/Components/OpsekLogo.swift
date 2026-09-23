import SwiftUI

/// Renders the Opsek iris alone (no wordmark). Use when the wordmark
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
        OpsekMark(size: 20)
        OpsekMark(size: 32)
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
