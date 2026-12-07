import SwiftUI

/// GitHub mark (the octocat silhouette) from the design handoff, where it is
/// an inline SVG next to the "GitHub" link of the About card. SF Symbols has
/// no GitHub glyph, so this shape reproduces the handoff path. Its elliptical
/// arcs are expanded to cubic Béziers, with at most 0.002pt radial error on
/// the 24×24 canvas. The expansion keeps `GitHubMarkShape` a dependency-free
/// `Shape`.
struct GitHubMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 12, y: 2.2))
        path.addCurve(to: CGPoint(x: 2.1217, y: 10.5996), control1: CGPoint(x: 7.0922, y: 2.1964), control2: CGPoint(x: 2.9071, y: 5.755))
        path.addCurve(to: CGPoint(x: 8.84, y: 21.69), control1: CGPoint(x: 1.3362, y: 15.4441), control2: CGPoint(x: 4.1825, y: 20.1427))
        path.addCurve(to: CGPoint(x: 9.52, y: 21.21), control1: CGPoint(x: 9.34, y: 21.78), control2: CGPoint(x: 9.52, y: 21.47))
        path.addLine(to: CGPoint(x: 9.52, y: 19.51))
        path.addCurve(to: CGPoint(x: 6.15, y: 18.17), control1: CGPoint(x: 6.74, y: 20.11), control2: CGPoint(x: 6.15, y: 18.17))
        path.addCurve(to: CGPoint(x: 5.04, y: 16.7), control1: CGPoint(x: 5.7, y: 17.01), control2: CGPoint(x: 5.04, y: 16.7))
        path.addCurve(to: CGPoint(x: 5.11, y: 16.09), control1: CGPoint(x: 4.14, y: 16.08), control2: CGPoint(x: 5.11, y: 16.09))
        path.addCurve(to: CGPoint(x: 6.64, y: 17.12), control1: CGPoint(x: 6.11, y: 16.16), control2: CGPoint(x: 6.64, y: 17.12))
        path.addCurve(to: CGPoint(x: 9.55, y: 17.95), control1: CGPoint(x: 7.53, y: 18.64), control2: CGPoint(x: 8.98, y: 18.2))
        path.addCurve(to: CGPoint(x: 10.18, y: 16.61), control1: CGPoint(x: 9.64, y: 17.3), control2: CGPoint(x: 9.9, y: 16.86))
        path.addCurve(to: CGPoint(x: 5.62, y: 11.67), control1: CGPoint(x: 7.96, y: 16.36), control2: CGPoint(x: 5.62, y: 15.5))
        path.addCurve(to: CGPoint(x: 6.65, y: 8.99), control1: CGPoint(x: 5.62, y: 10.58), control2: CGPoint(x: 6.01, y: 9.69))
        path.addCurve(to: CGPoint(x: 6.75, y: 6.35), control1: CGPoint(x: 6.55, y: 8.74), control2: CGPoint(x: 6.2, y: 7.72))
        path.addCurve(to: CGPoint(x: 9.5, y: 7.37), control1: CGPoint(x: 6.75, y: 6.35), control2: CGPoint(x: 7.59, y: 6.08))
        path.addCurve(to: CGPoint(x: 14.5, y: 7.37), control1: CGPoint(x: 11.1373, y: 6.9274), control2: CGPoint(x: 12.8627, y: 6.9274))
        path.addCurve(to: CGPoint(x: 17.25, y: 6.35), control1: CGPoint(x: 16.41, y: 6.08), control2: CGPoint(x: 17.25, y: 6.35))
        path.addCurve(to: CGPoint(x: 17.35, y: 8.99), control1: CGPoint(x: 17.8, y: 7.72), control2: CGPoint(x: 17.45, y: 8.74))
        path.addCurve(to: CGPoint(x: 18.38, y: 11.67), control1: CGPoint(x: 17.99, y: 9.69), control2: CGPoint(x: 18.38, y: 10.58))
        path.addCurve(to: CGPoint(x: 13.81, y: 16.6), control1: CGPoint(x: 18.38, y: 15.51), control2: CGPoint(x: 16.04, y: 16.35))
        path.addCurve(to: CGPoint(x: 14.49, y: 18.45), control1: CGPoint(x: 14.17, y: 16.91), control2: CGPoint(x: 14.49, y: 17.52))
        path.addLine(to: CGPoint(x: 14.49, y: 21.2))
        path.addCurve(to: CGPoint(x: 15.18, y: 21.68), control1: CGPoint(x: 14.49, y: 21.47), control2: CGPoint(x: 14.67, y: 21.78))
        path.addCurve(to: CGPoint(x: 21.8667, y: 10.5889), control1: CGPoint(x: 19.8252, y: 20.1205), control2: CGPoint(x: 22.6561, y: 15.4248))
        path.addCurve(to: CGPoint(x: 12, y: 2.2), control1: CGPoint(x: 21.0772, y: 5.7529), control2: CGPoint(x: 16.9, y: 2.2013))
        path.closeSubpath()
        // The path uses the 24×24 canvas of the handoff. Scale it to fit.
        let scale = min(rect.width / 24, rect.height / 24)
        return path.applying(CGAffineTransform(scaleX: scale, y: scale))
    }
}

/// Tintable GitHub mark, sized like the neighbouring SF Symbol icons.
struct GitHubMark: View {
    var size: CGFloat = 16

    var body: some View {
        GitHubMarkShape()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
