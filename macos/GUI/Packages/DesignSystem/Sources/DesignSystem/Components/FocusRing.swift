import SwiftUI

public extension View {
    /// Draws a keyboard focus ring just outside the view when `isFocused` is
    /// true. Custom `.buttonStyle(.plain)` controls suppress AppKit's default
    /// ring, so Full Keyboard Access users would otherwise get no visible focus
    /// indicator. The ring sits 2pt outside the edge so it stays visible even
    /// on a same-colored fill.
    func focusRing(_ isFocused: Bool, cornerRadius: CGFloat) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .inset(by: -2)
                .stroke(OpsekColors.accent, lineWidth: 2)
                .opacity(isFocused ? 1 : 0)
        )
    }
}
