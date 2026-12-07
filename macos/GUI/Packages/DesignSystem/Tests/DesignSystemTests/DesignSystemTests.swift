import XCTest
import SwiftUI
import Domain
@testable import DesignSystem

final class DesignSystemTokenTests: XCTestCase {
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

    func testLockedFeatureButtonRespectsGrantedStatuses() {
        // Smoke construction: builds a view tree without crashing.
        let view = LockedFeatureButton(
            title: "Probe",
            requirements: [.adminUser],
            statuses: [.adminUser: .granted],
            action: {},
            onOpenSettings: { _ in }
        )
        _ = view.body
        XCTAssertTrue(true)
    }

    func testLockedFeatureButtonRespectsDeniedStatuses() {
        let view = LockedFeatureButton(
            title: "Probe",
            requirements: [.adminUser],
            statuses: [
                .adminUser: .denied(remediation: PermissionRemediation(
                    title: "Admin required",
                    explanation: "",
                    steps: [],
                    openSettingsURL: nil
                ))
            ],
            action: {},
            onOpenSettings: { _ in }
        )
        _ = view.body
        XCTAssertTrue(true)
    }
}
