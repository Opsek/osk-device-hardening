#if os(macOS)
import AppKit
import SwiftUI

private struct ScrollIndicatorFinder: NSViewRepresentable {
    final class FinderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let notification = NSScroller.preferredScrollerStyleDidChangeNotification
            NotificationCenter.default.removeObserver(self, name: notification, object: nil)
            guard window != nil else { return }
            applyStyle()
            // AppKit can reset the style when the user connects a mouse.
            NotificationCenter.default.addObserver(
                self, selector: #selector(applyStyle), name: notification, object: nil
            )
        }

        @objc fileprivate func applyStyle() {
            guard let scrollView = enclosingScrollView else { return }
            // Legacy scrollers stay visible at rest. Autohiding only removes
            // them when the entire document fits in the viewport.
            if scrollView.scrollerStyle != .legacy { scrollView.scrollerStyle = .legacy }
            if !scrollView.autohidesScrollers { scrollView.autohidesScrollers = true }
            if let bar = scrollView.verticalScroller, bar.controlSize != .small {
                bar.controlSize = .small
            }
        }
    }

    func makeNSView(context: Context) -> FinderView { FinderView() }

    func updateNSView(_ nsView: FinderView, context: Context) {
        nsView.applyStyle()
    }
}

public extension View {
    /// Apply to the content inside a ScrollView to show overflow before the first scroll.
    func opsekScrollIndicators() -> some View {
        background(ScrollIndicatorFinder().frame(width: 0, height: 0))
    }
}

/// Keep page cards aligned with the fixed toolbar. The scroller occupies
/// part of the trailing page margin, so its width never moves the cards.
public struct OpsekPageScrollView<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        GeometryReader { page in
            ScrollView {
                content
                    .frame(width: max(0, page.size.width - 2 * OpsekSpacing.xl), alignment: .leading)
                    .padding(.leading, OpsekSpacing.xl)
                    .padding(.bottom, OpsekSpacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opsekScrollIndicators()
            }
        }
    }
}
#endif
