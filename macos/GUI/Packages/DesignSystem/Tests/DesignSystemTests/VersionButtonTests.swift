import AppKit
import SwiftUI
import XCTest
import Domain
@testable import DesignSystem

@MainActor
final class VersionButtonTests: XCTestCase {
    private func hostButton(
        tag: String? = nil,
        scale: CGFloat = 1,
        open: @escaping (URL) -> Bool = { _ in XCTFail("Unexpected navigation"); return false },
        write: @escaping (String) -> Bool
    ) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: OpsekChrome.railWidth * scale - 24, height: 54 * scale),
                              styleMask: .borderless, backing: .buffered, defer: true)
        let ref = BuildReference(version: "2.3.4", build: "c5f1d7d", releaseTag: tag)
        let button = VersionButton(reference: ref, open: open, write: write)
        window.contentView = NSHostingView(rootView: button.environment(\.opsekUIScale, scale))
        // Give the offscreen window a window number for local mouse events.
        window.alphaValue = 0
        window.orderBack(nil)
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    private func click(_ window: NSWindow, x: CGFloat) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: window.frame.height / 2), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
            try await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    private func appearance(of window: NSWindow) throws -> Data {
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        // Compare rendered pixels only, excluding encoding metadata and row padding.
        let pixels = try XCTUnwrap(bitmap.bitmapData)
        var data = Data()
        for row in 0..<bitmap.pixelsHigh {
            data.append(pixels.advanced(by: row * bitmap.bytesPerRow), count: bitmap.pixelsWide * bitmap.bitsPerPixel / 8)
        }
        return data
    }

    func testCopyTargetGrowsWithTheSidebarAtMaximumZoom() async throws {
        var opened = [URL]()
        var copied = [String]()
        let window = hostButton(scale: 1.6, open: { opened.append($0); return true }) {
            copied.append($0)
            return true
        }
        defer { window.orderOut(nil) }
        try await Task.sleep(nanoseconds: 100_000_000)
        try await click(window, x: window.frame.width - 42)
        XCTAssertTrue(opened.isEmpty)
        XCTAssertEqual(copied, ["https://github.com/Opsek/osk-device-hardening/commit/c5f1d7d"])
        try await click(window, x: 120)
        XCTAssertEqual(opened.map { $0.absoluteString }, copied)
    }

    func testClickOnVersionDoesNotWriteToClipboard() async throws {
        var opened = [URL]()
        var writes = [String]()
        let window = hostButton(open: { opened.append($0); return true }) { writes.append($0); return true }
        defer { window.orderOut(nil) }
        try await Task.sleep(nanoseconds: 100_000_000)
        try await click(window, x: 70)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertEqual(opened.map { $0.absoluteString }, ["https://github.com/Opsek/osk-device-hardening/commit/c5f1d7d"])
    }

    func testReleaseClickAndCopyUseTheSameTaggedPage() async throws {
        var opened = [URL]()
        var writes = [String]()
        let window = hostButton(tag: "v2.3.4", open: { opened.append($0); return true }) {
            writes.append($0)
            return true
        }
        defer { window.orderOut(nil) }
        try await Task.sleep(nanoseconds: 100_000_000)
        try await click(window, x: 70)
        XCTAssertTrue(writes.isEmpty)
        try await click(window, x: 156)
        XCTAssertEqual(opened.map { $0.absoluteString }, ["https://github.com/Opsek/osk-device-hardening/releases/tag/v2.3.4"])
        XCTAssertEqual(writes, opened.map { $0.absoluteString })
    }

    func testCopyIconWritesCommitURLThenRestoresLabel() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let window = hostButton { VersionButton.copy($0, to: board) }
        defer { window.orderOut(nil) }
        try await Task.sleep(nanoseconds: 100_000_000)
        let initial = try appearance(of: window)
        XCTAssertNil(board.string(forType: .string))
        try await click(window, x: 156)
        XCTAssertEqual(board.string(forType: .string), "https://github.com/Opsek/osk-device-hardening/commit/c5f1d7d")
        XCTAssertNotEqual(try appearance(of: window), initial)
        try await Task.sleep(nanoseconds: 2_150_000_000)
        XCTAssertEqual(try appearance(of: window), initial)
    }

    func testIconRetriesAndFailureReplacesSuccess() async throws {
        var attempts = 0
        let window = hostButton { _ in
            attempts += 1
            return attempts == 1
        }
        defer { window.orderOut(nil) }
        try await Task.sleep(nanoseconds: 100_000_000)
        let initial = try appearance(of: window)
        try await click(window, x: 156)
        let success = try appearance(of: window)
        try await click(window, x: 156)
        let failure = try appearance(of: window)
        XCTAssertEqual(attempts, 2)
        XCTAssertNotEqual(success, initial)
        XCTAssertNotEqual(failure, initial)
        XCTAssertNotEqual(failure, success)
    }
}
