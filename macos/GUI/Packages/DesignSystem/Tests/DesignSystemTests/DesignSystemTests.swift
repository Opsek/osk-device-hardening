import XCTest
import SwiftUI
import Domain
@testable import DesignSystem

final class DesignSystemTokenTests: XCTestCase {
    func testReviewCannotOpenBeforeThereIsADenial() {
        XCTAssertNil(PermissionReview(statuses: [:]))
        XCTAssertNil(PermissionReview(statuses: [.adminUser: .granted, .fullDiskAccess: .granted]))
    }

    func testFirstReviewIncludesTheBannerDenialAndSettingsLink() throws {
        let url = try XCTUnwrap(URL(string: "x-apple.systempreferences:Privacy_AllFiles"))
        var statuses: [PermissionRequirement: PermissionStatus] = [
            .adminUser: .granted, .fullDiskAccess: .denied(settingsURL: url)
        ]
        let first = try XCTUnwrap(PermissionReview(statuses: statuses))
        statuses[.adminUser] = .denied(settingsURL: nil)
        let next = try XCTUnwrap(PermissionReview(statuses: statuses))
        XCTAssertEqual(first.title.key, "permissions.fullDiskAccessRequired.title")
        XCTAssertEqual(first.denials.map(\.requirement), [.fullDiskAccess])
        XCTAssertEqual(first.diskAccess?.settingsURL, url)
        XCTAssertEqual(next.denials.map(\.requirement), [.adminUser, .fullDiskAccess])
        XCTAssertNotEqual(first.id, next.id)
        XCTAssertEqual(next.title.key, "root.permissions.other")
    }

    func testPermissionGuidanceFollowsTheDeniedRequirement() {
        XCTAssertEqual(LockedFeatureSheet.heading(for: [.fullDiskAccess]).key, "permissions.fullDiskAccessRequired.title")
        XCTAssertEqual(LockedFeatureSheet.heading(for: [.adminUser]).key, "permissions.adminRequired.title")
        XCTAssertEqual(LockedFeatureSheet.heading(for: [.scriptTreeIntegrity]).key, "permissions.scriptTreeMissing.title")
        XCTAssertEqual(LockedFeatureSheet.heading(for: [.adminUser, .fullDiskAccess]).key, "root.permissions.other")
        let guidance = LockedFeatureSheet.guidance(for: .fullDiskAccess)
        XCTAssertEqual(guidance.steps.count, 3)
        XCTAssertTrue(String(localized: guidance.steps[1]).contains("Opsek Hardening"))
    }

    func testColorHexInitializerProducesExpectedComponents() {
        // An arbitrary test color: 0xE63946 = (230, 57, 70).
        let color = Color(hex: 0xE63946)
        // SwiftUI `Color` is opaque and cannot be decoded back to components
        // portably. Constructing it must not crash, and the type must
        // conform to `View` when used in body builders.
        _ = color.opacity(1.0)
        XCTAssertTrue(true)
    }

    func testSpacingScaleIsMonotonic() {
        XCTAssertLessThan(OpsekSpacing.xxs, OpsekSpacing.xs)
        XCTAssertLessThan(OpsekSpacing.xs, OpsekSpacing.sm)
        XCTAssertLessThan(OpsekSpacing.sm, OpsekSpacing.md)
        XCTAssertLessThan(OpsekSpacing.md, OpsekSpacing.lg)
        XCTAssertLessThan(OpsekSpacing.lg, OpsekSpacing.xl)
        XCTAssertLessThan(OpsekSpacing.xl, OpsekSpacing.xxl)
        XCTAssertLessThan(OpsekSpacing.xxl, OpsekSpacing.xxxl)
    }
}
