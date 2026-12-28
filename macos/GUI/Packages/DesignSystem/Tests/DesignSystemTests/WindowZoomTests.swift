import AppKit
import SwiftUI
import XCTest
@testable import DesignSystem

@MainActor
final class WindowZoomTests: XCTestCase {
    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 660),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.alphaValue = 0
        window.contentMinSize = NSSize(width: 1000, height: 660)
        window.toolbarStyle = .unifiedCompact
        window.center()
        return window
    }

    func testSidebarLeavesTitleAreaLightAfterShrinking() throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let host = NSHostingView(rootView:
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opsekRailBackground()
                .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 32) }
                .background(Color.white)
        )
        window.contentView = host
        for width: CGFloat in [1240, 1000] {
            window.setContentSize(NSSize(width: width, height: 660))
            host.layoutSubtreeIfNeeded()
            let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            func brightness(at depth: CGFloat) throws -> CGFloat {
                let y = Int(depth * CGFloat(image.pixelsHigh) / host.bounds.height)
                return try XCTUnwrap(image.colorAt(x: 120, y: y)?.usingColorSpace(.deviceRGB)).brightnessComponent
            }
            XCTAssertGreaterThan(try brightness(at: 16), 0.9)
            XCTAssertLessThan(try brightness(at: 60), 0.3)
        }
    }

    func testOnlyFirstFocusPrimesRestoredWindow() async throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let visible = try XCTUnwrap(window.screen).visibleFrame
        window.contentView = NSHostingView(rootView: Color.clear
            .frame(minWidth: 1000, minHeight: 660)
            .background(WindowZoom()))
        window.setFrame(visible, display: false)
        window.orderBack(nil)
        window.contentView?.layoutSubtreeIfNeeded()
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(window.frame, visible)
        window.zoom(nil)
        XCTAssertLessThanOrEqual(window.frame.width, OpsekUIScale.baseWindowSize.width + 1)
        window.setContentSize(NSSize(width: 1050, height: 680))
        let custom = window.frame
        window.zoom(nil)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        try await Task.sleep(nanoseconds: 50_000_000)
        window.zoom(nil)
        XCTAssertEqual(window.frame, custom)
    }

    func testOpeningMaximizedCanZoomBackToAUsableWindow() throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let visible = try XCTUnwrap(window.screen).visibleFrame
        window.setFrame(visible, display: false)
        let maximized = window.frame
        window.orderBack(nil)
        WindowZoom.prepare(window)
        XCTAssertEqual(window.frame, maximized)
        window.zoom(nil)
        let fallback = window.frameRect(forContentRect: NSRect(origin: .zero, size: OpsekUIScale.baseWindowSize))
        XCTAssertLessThanOrEqual(window.frame.width, fallback.width + 1)
        XCTAssertLessThanOrEqual(window.frame.height, fallback.height + 1)
        XCTAssertGreaterThanOrEqual(window.frame.width, window.minSize.width)
        XCTAssertGreaterThanOrEqual(window.frame.height, window.minSize.height)
        window.zoom(nil)
        XCTAssertEqual(window.frame, maximized)
    }

    func testRestoredWindowWiderThanTheScreenFits() throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let visible = try XCTUnwrap(window.screen?.visibleFrame)
        window.setFrame(NSRect(x: visible.minX - 108, y: window.frame.minY,
                               width: visible.width + 216, height: window.frame.height), display: false)
        XCTAssertGreaterThan(window.frame.width, visible.width)
        WindowZoom.prepare(window)
        XCTAssertEqual(window.frame.minX, visible.minX)
        XCTAssertEqual(window.frame.width, visible.width)
    }

    func testDoubleZoomRestoresCustomFrame() throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let visible = try XCTUnwrap(window.screen).visibleFrame
        let custom = NSRect(x: visible.minX + 15, y: visible.minY + 9, width: 1110, height: 721)
        window.setFrame(custom, display: false)
        window.orderBack(nil)
        WindowZoom.prepare(window)
        let original = window.frame
        window.zoom(nil)
        XCTAssertNotEqual(window.frame, original)
        window.zoom(nil)
        XCTAssertEqual(window.frame, original)
    }
}
