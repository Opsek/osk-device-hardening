import SwiftUI
import XCTest
@testable import DesignSystem

@MainActor
final class ButtonLayoutTests: XCTestCase {
    func testActionsKeepLabelInsetsAndHitAreaWhenZoomed() {
        for size in [OpsekButtonSize.sm, .md] {
            for scale: CGFloat in [1, 1.25, 1.6] {
                let title = "Review 5 fixes"
                let actions = [
                    AnyView(OpsekButton(.primary, title, size: size) {}),
                    AnyView(OpsekButton(.secondary, title, size: size) {}),
                    AnyView(OpsekButton(.ghost, title, size: size) {})
                ]
                let label = Text(title).opsekFont(.labelMedium)
                let textWidth = NSHostingView(rootView: label.environment(\.opsekUIScale, scale)).fittingSize.width
                for action in actions {
                    let host = NSHostingView(rootView: action.environment(\.opsekUIScale, scale).fixedSize())
                    XCTAssertGreaterThanOrEqual(host.fittingSize.height, (size == .sm ? 30 : 36) * scale - 1)
                    XCTAssertGreaterThanOrEqual(host.fittingSize.width - textWidth, 22 * scale - 1)
                }
            }
        }
    }

    func testToolbarActionsShareACompactHeightAcrossZoomLevels() {
        let actions = [
            AnyView(OpsekButton(.tinted, "Review 5 fixes", systemImage: "checklist", size: .sm) {}),
            AnyView(OpsekButton(.tinted, "Apply", systemImage: "checkmark.shield", size: .sm) {}),
            AnyView(OpsekButton(.tinted, "Generate", systemImage: "doc.badge.plus", size: .sm) {}),
            AnyView(OpsekButton(.tinted, "Create a point", systemImage: "plus", size: .sm) {}),
            AnyView(OpsekButton(.secondary, "Clear", systemImage: "xmark.circle", size: .sm) {})
        ]
        for scale: CGFloat in [1, 1.25, 1.6] {
            for action in actions {
                let view = action.environment(\.opsekUIScale, scale).fixedSize()
                let size = NSHostingView(rootView: view).fittingSize
                XCTAssertEqual(size.height, 32 * scale, accuracy: 1)
            }
        }
    }

    func testStatusLabelsScaleWithoutCrowdingTheirText() {
        for scale: CGFloat in [1, 1.6] {
            let badge = Text("3 issues").opsekStatusLabel(foreground: OpsekColors.warning, background: .clear)
            let size = NSHostingView(rootView: badge.environment(\.opsekUIScale, scale).fixedSize()).fittingSize
            XCTAssertGreaterThanOrEqual(size.height, 21 * scale - 1)
        }
    }
}
