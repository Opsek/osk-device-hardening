import SwiftUI
import XCTest
import DesignSystem

@MainActor
final class ScrollIndicatorTests: XCTestCase {
    func testScrollBarFollowsOverflowOnResize() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                              styleMask: .borderless, backing: .buffered, defer: true)
        let host = NSHostingView(rootView: ScrollView {
            Color.clear.frame(height: 200).opsekScrollIndicators()
        })
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()

        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        let scroll = try XCTUnwrap(findScrollView(in: host))
        let document = try XCTUnwrap(scroll.documentView)
        for height: CGFloat in [300, 120, 300] {
            window.setContentSize(NSSize(width: 400, height: height))
            let overflows = height < 200
            for _ in 0..<50 {
                host.layoutSubtreeIfNeeded()
                if document.frame.height == 200, scroll.bounds.height == height,
                   scroll.verticalScroller?.isHidden == !overflows { break }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            XCTAssertEqual(scroll.bounds.height, height)
            XCTAssertEqual(document.frame.height, 200)
            XCTAssertEqual(scroll.scrollerStyle, .legacy)
            XCTAssertEqual(try XCTUnwrap(scroll.verticalScroller).isHidden, !overflows)
        }
    }
}
