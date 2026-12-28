import SwiftUI
import XCTest
import SharedFeatureUI

@MainActor
final class ModalScrollTests: XCTestCase {
    func testTallModalShowsScrollerWithoutClippingContent() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 480),
                              styleMask: .borderless, backing: .buffered, defer: true)
        let host = NSHostingView(rootView: Color.clear.opsekModal(isPresented: .constant(true)) {
            Color.clear.frame(width: 600, height: 800)
        }.opsekModalHost())
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        let scroll = try XCTUnwrap(findScrollView(in: host))
        for _ in 0..<50 where scroll.contentSize.height != 440 {
            try await Task.sleep(nanoseconds: 10_000_000)
            host.layoutSubtreeIfNeeded()
        }
        XCTAssertEqual(scroll.contentSize.height, 440)
        XCTAssertGreaterThanOrEqual(scroll.contentSize.width, 600)
        XCTAssertEqual(scroll.scrollerStyle, .legacy)
        XCTAssertFalse(try XCTUnwrap(scroll.verticalScroller).isHidden)
    }

    func testModalDimsTheContentAboveThePage() throws {
        func topPixel(showing: Bool) throws -> NSColor {
            let pane = VStack(spacing: 0) {
                Color.white.frame(height: 40)
                Color.white.opsekModal(isPresented: .constant(showing)) { Color.clear.frame(width: 80, height: 80) }
            }
            let host = NSHostingView(rootView: pane.opsekModalHost())
            host.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try XCTUnwrap(bitmap.colorAt(x: 10, y: 10)?.usingColorSpace(.deviceRGB))
        }
        XCTAssertGreaterThan(try topPixel(showing: false).brightnessComponent, 0.95)
        XCTAssertLessThan(try topPixel(showing: true).brightnessComponent, 0.8)
    }
}
