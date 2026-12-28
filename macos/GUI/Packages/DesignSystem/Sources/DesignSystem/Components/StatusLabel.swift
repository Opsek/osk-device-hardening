import SwiftUI

/// Status labels are passive. Their end caps and insets scale with the type.
private struct StatusLabelStyle: ViewModifier {
    let foreground: Color
    let background: Color
    @Environment(\.opsekUIScale) private var scale

    func body(content: Content) -> some View {
        content
            .opsekFont(.init(size: 11.5, weight: .semibold, relativeTo: .caption))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 9 * scale)
            .padding(.vertical, 4 * scale)
            .frame(minHeight: 23 * scale)
            .background(background, in: Capsule())
    }
}

public extension View {
    func opsekStatusLabel(foreground: Color, background: Color) -> some View {
        modifier(StatusLabelStyle(foreground: foreground, background: background))
    }
}
