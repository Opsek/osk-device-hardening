import SwiftUI

public extension View {
    /// Keep the outline above full-width headers and scrolling content.
    func opsekPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
        return background(OpsekColors.surfaceElevated)
            .clipShape(shape)
            .overlay(shape.strokeBorder(OpsekColors.border).allowsHitTesting(false))
    }
}
