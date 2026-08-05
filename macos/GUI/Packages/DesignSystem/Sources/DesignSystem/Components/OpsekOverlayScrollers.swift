#if os(macOS)
import AppKit
import SwiftUI

/// Forces the enclosing NSScrollView to draw its scroller as an overlay,
/// floating above the content, so the scroll bar never consumes layout
/// width. This is the handoff's `scrollbar-gutter: stable` behavior: rows
/// keep the exact same position whether or not a scroll bar is visible.
///
/// Attach it to the ScrollView's *content* (the view inside the ScrollView),
/// not to the ScrollView itself: the finder walks up the AppKit superview
/// chain to reach the NSScrollView that SwiftUI created around the content.
private struct OverlayScrollerFinder: NSViewRepresentable {
    final class FinderView: NSView {
        private weak var scrollView: NSScrollView?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            applyOverlayStyle()
            // The system resets scrollerStyle on every preferred-style
            // change (plugging a mouse, the "Show scroll bars" setting),
            // so re-apply whenever that happens.
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(applyOverlayStyle),
                name: NSScroller.preferredScrollerStyleDidChangeNotification,
                object: nil
            )
        }

        @objc fileprivate func applyOverlayStyle() {
            var current: NSView? = self
            while let view = current {
                if let found = view as? NSScrollView {
                    scrollView = found
                    break
                }
                current = view.superview
            }
            guard let scrollView else { return }
            scrollView.scrollerStyle = .overlay
            scrollView.autohidesScrollers = true
        }
    }

    func makeNSView(context: Context) -> FinderView { FinderView() }

    func updateNSView(_ nsView: FinderView, context: Context) {
        nsView.applyOverlayStyle()
    }
}

public extension View {
    /// Keeps the enclosing scroll bar from pushing content: overlay
    /// scrollers, stable layout. Apply to the content INSIDE a ScrollView.
    func opsekOverlayScrollers() -> some View {
        background(OverlayScrollerFinder().frame(width: 0, height: 0))
    }
}
#endif
