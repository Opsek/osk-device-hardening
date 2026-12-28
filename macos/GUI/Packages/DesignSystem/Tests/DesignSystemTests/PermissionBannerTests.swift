import SwiftUI
import XCTest
import Domain
@testable import DesignSystem

@MainActor
final class PermissionBannerTests: XCTestCase {
    private func makeBanner(multiple: Bool = false) throws -> PermissionBanner {
        let url = try XCTUnwrap(URL(string: "x-apple.systempreferences:Privacy_AllFiles"))
        var statuses: [PermissionRequirement: PermissionStatus] = [.fullDiskAccess: .denied(settingsURL: url)]
        if multiple {
            for requirement in [PermissionRequirement.adminUser, .scriptTreeIntegrity] {
                statuses[requirement] = .denied(settingsURL: nil)
            }
        }
        let review = try XCTUnwrap(PermissionReview(statuses: statuses))
        return PermissionBanner(review: review, onReview: { XCTFail() }, onOpenSettings: { _ in XCTFail() })
    }

    private func size(_ view: some View, at scale: CGFloat) -> CGSize {
        NSHostingView(rootView: view.environment(\.opsekUIScale, scale)).fittingSize
    }

    func testBannerFitsMinimumAndMaximizedWindowWithMultipleDenials() throws {
        for multiple in [false, true] {
            let banner = try makeBanner(multiple: multiple)
            for window in [CGSize(width: 1000, height: 660), CGSize(width: 2560, height: 1378)] {
                let scale = OpsekUIScale.scale(for: window)
                let width = window.width - OpsekChrome.railWidth * scale
                let fitted = size(banner.frame(width: width).fixedSize(horizontal: false, vertical: true), at: scale)
                XCTAssertEqual(fitted.width, width, accuracy: 1)
                XCTAssertGreaterThan(fitted.height, 45 * scale)
                XCTAssertLessThanOrEqual(fitted.height, (multiple ? 150 : 104) * scale)
            }
        }
    }

    func testActionsAndShieldFollowWindowZoom() throws {
        let banner = try makeBanner()
        let actions = size(banner.actions, at: 1)
        let shield = size(banner.symbol, at: 1)
        XCTAssertGreaterThanOrEqual(actions.height, 28)
        XCTAssertLessThanOrEqual(actions.height, 32)
        for scale: CGFloat in [1.25, 1.6] {
            let zoomed = size(banner.actions, at: scale)
            XCTAssertEqual(zoomed.height, actions.height * scale, accuracy: 2)
            XCTAssertEqual(zoomed.width, actions.width * scale, accuracy: 12)
            XCTAssertEqual(size(banner.symbol, at: scale).height, shield.height * scale, accuracy: 3)
        }
    }

    func testActionsFitBesideMessageAndStackWhenConstrained() throws {
        let banner = try makeBanner()
        for scale: CGFloat in [1, 1.6] {
            let row = size(banner.actions, at: scale)
            let available = (OpsekUIScale.baseWindowSize.width - OpsekChrome.railWidth) * scale
            XCTAssertLessThan(row.width, available * 0.45)
            let stacked = size(banner.actions.frame(width: row.width - 20), at: scale)
            XCTAssertGreaterThanOrEqual(stacked.height, row.height * 2)
        }
    }
}
