import SwiftUI
import XCTest
import DesignSystem
import Domain
import DomainTesting
@testable import SettingsFeature

@MainActor
final class SettingsLayoutTests: XCTestCase {
    func testWindowZoomFollowsTheLimitingDimensionFromDesignSize() {
        XCTAssertEqual(OpsekUIScale.scale(for: CGSize(width: 1000, height: 660)), 1)
        XCTAssertEqual(OpsekUIScale.scale(for: CGSize(width: 1240, height: 860)), 1)
        let fullscreen = OpsekUIScale.scale(for: CGSize(width: 2560, height: 1408))
        XCTAssertGreaterThan(fullscreen, 1)
        XCTAssertEqual(fullscreen, 1.6)
        XCTAssertEqual(OpsekUIScale.scale(for: CGSize(width: 1550, height: 1300)), 1.25)
        XCTAssertEqual(OpsekUIScale.scale(for: CGSize(width: 2400, height: 1075)), 1.25)
        XCTAssertEqual(OpsekUIScale.scale(for: CGSize(width: 2560, height: 790)), 1)
    }

    func testSelectorsHaveMatchingControlWidths() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 802, height: 520),
                              styleMask: .borderless, backing: .buffered, defer: true)
        let model = SettingsViewModel(store: InMemorySettingsStore())
        let host = NSHostingView(rootView: SettingsView(viewModel: model))
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        func menus(_ view: NSView) -> [NSPopUpButton] {
            if let menu = view as? NSPopUpButton { return [menu] }
            return view.subviews.flatMap { menus($0) }
        }
        for _ in 0..<50 where menus(host).count < 2 {
            try await Task.sleep(nanoseconds: 10_000_000)
            host.layoutSubtreeIfNeeded()
        }
        let widths = menus(host).map { $0.frame.width }
        XCTAssertEqual(widths.count, 2)
        XCTAssertEqual(Set(widths).count, 1)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(widths.min()), 160)
        let appearance = try XCTUnwrap(menus(host).first { $0.numberOfItems == Theme.allCases.count })
        XCTAssertFalse((appearance.accessibilityLabel() ?? "").isEmpty)
        appearance.selectItem(at: 2)
        XCTAssertTrue(appearance.sendAction(appearance.action, to: appearance.target))
        XCTAssertEqual(model.settings.theme, .dark)
    }

    func testNativePopupHitAreasScaleWithTheWindow() throws {
        func menus(_ view: NSView) -> [NSPopUpButton] {
            if let popup = view as? NSPopUpButton { return [popup] }
            return view.subviews.flatMap { menus($0) }
        }
        let model = SettingsViewModel(store: InMemorySettingsStore())
        for scale: CGFloat in [1, 1.25, 1.6] {
            let frame = NSRect(x: 0, y: 0, width: 1100 * scale, height: 800 * scale)
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
            let host = NSHostingView(rootView: SettingsView(viewModel: model).environment(\.opsekUIScale, scale))
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            let controls = menus(host)
            XCTAssertEqual(controls.count, 2)
            for menu in controls {
                XCTAssertGreaterThanOrEqual(menu.frame.height, 30 * scale - 1)
                XCTAssertGreaterThanOrEqual(menu.frame.width, 175 * scale)
                XCTAssertNotNil(menu.selectedItem)
                // On macOS 15 the button's own frame is a few points larger than the field.
                let field = try XCTUnwrap(menu.superview)
                for y in [CGFloat(3), field.bounds.height - 3] {
                    let point = field.convert(NSPoint(x: field.bounds.midX, y: y), to: host.superview)
                    XCTAssertTrue(host.hitTest(point) === menu)
                }
                XCTAssertFalse((menu.accessibilityLabel() ?? "").isEmpty)
            }
        }
    }

    func testSettingsUseOneColumnFromMinimumSizeToFullZoom() async throws {
        let cases: [(CGFloat, CGFloat)] = [
            (802, 1), (1042, 1), (1107, 1), (1108, 1), (1200, 1), (1500, 1),
            (1266, 1.15), (1267, 1.15), (2300, 1.15), (2243, 1.6)
        ]
        for (width, scale) in cases {
            let frame = NSRect(x: 0, y: 0, width: width, height: 700)
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
            let model = SettingsViewModel(store: InMemorySettingsStore())
            let about = AboutSettingsViewModel(
                checkForUpdates: CheckForUpdatesUseCase(updater: LayoutUpdater()) { "1.0.0" },
                installedVersion: "1.0.0", buildNumber: "c5f1d7d"
            )
            let host = NSHostingView(rootView: SettingsView(viewModel: model, aboutViewModel: about)
                .environment(\.opsekUIScale, scale))
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            func findSwitch(_ view: NSView) -> NSSwitch? {
                if let toggle = view as? NSSwitch { return toggle }
                return view.subviews.lazy.compactMap { findSwitch($0) }.first
            }
            for _ in 0..<50 where findSwitch(host)?.frame.width ?? 0 == 0 {
                try await Task.sleep(nanoseconds: 10_000_000)
                host.layoutSubtreeIfNeeded()
            }
            let toggle = try XCTUnwrap(findSwitch(host))
            let edge = host.convert(toggle.bounds, from: toggle).maxX
            XCTAssertEqual(edge, width - 24 - 17, accuracy: 6)
        }
    }
}

private struct LayoutUpdater: UpdateChecking {
    func fetchLatest() async throws -> AppRelease { throw CancellationError() }
    func downloadVerified(_ release: AppRelease) async throws -> URL { throw CancellationError() }
}
