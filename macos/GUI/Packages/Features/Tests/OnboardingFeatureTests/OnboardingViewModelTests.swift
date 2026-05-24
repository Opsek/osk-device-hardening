import XCTest
import Domain
import DomainTesting
@testable import OnboardingFeature

@MainActor
final class OnboardingViewModelTests: XCTestCase {
    func testNextAndPreviousNavigateThroughSteps() async {
        let vm = makeViewModel()
        XCTAssertEqual(vm.currentStep, .permissions)
        XCTAssertTrue(vm.canGoForward)
        XCTAssertFalse(vm.canGoBack)

        vm.next()
        XCTAssertEqual(vm.currentStep, .quickAudit)
        vm.next()
        XCTAssertEqual(vm.currentStep, .dashboardPreview)
        XCTAssertTrue(vm.isLastStep)
        XCTAssertFalse(vm.canGoForward)

        // calling next on the last step is a no-op
        vm.next()
        XCTAssertEqual(vm.currentStep, .dashboardPreview)

        vm.previous()
        XCTAssertEqual(vm.currentStep, .quickAudit)
    }

    func testFinishPersistsHasCompletedOnboardingAndDismisses() async {
        let store = InMemorySettingsStore()
        let vm = makeViewModel(settingsStore: store)

        await vm.finish()

        let persisted = await store.load()
        XCTAssertTrue(persisted.hasCompletedOnboarding)
        XCTAssertTrue(vm.isDismissed)
    }

    func testSkipWithDontShowAgainPersistsCompletion() async {
        let store = InMemorySettingsStore()
        let vm = makeViewModel(settingsStore: store)
        vm.dontShowAgain = true

        await vm.skip()

        let persisted = await store.load()
        XCTAssertTrue(persisted.hasCompletedOnboarding)
        XCTAssertTrue(vm.isDismissed)
    }

    func testSkipWithoutDontShowAgainLeavesFlagFalse() async {
        let store = InMemorySettingsStore()
        let vm = makeViewModel(settingsStore: store)
        vm.dontShowAgain = false

        await vm.skip()

        let persisted = await store.load()
        XCTAssertFalse(persisted.hasCompletedOnboarding)
        XCTAssertTrue(vm.isDismissed)
    }

    func testRefreshPermissionsPopulatesMap() async {
        let permissions = StubPermissionService()
        permissions.stubbedStatuses = [
            .adminUser: .granted,
            .fullDiskAccess: .denied(remediation: .init(
                title: "x", explanation: "y", steps: [], openSettingsURL: nil
            )),
            .scriptTreeIntegrity: .granted
        ]
        let vm = makeViewModel(permissions: permissions)

        await vm.refreshPermissions()
        XCTAssertEqual(vm.permissionStatuses.count, 3)
        XCTAssertEqual(vm.permissionStatuses[.adminUser]?.isGranted, true)
        XCTAssertEqual(vm.permissionStatuses[.fullDiskAccess]?.isGranted, false)
    }

    func testRunQuickAuditSurfacesOutputOrError() async {
        let auditor = StubAuditor()
        auditor.stubbedSummary = SecurityAuditSummary(results: [
            .init(level: .success, message: "ok"),
            .init(level: .error, message: "ko")
        ])
        let vm = makeViewModel(auditor: auditor)
        await vm.runQuickAudit()
        XCTAssertEqual(vm.auditOutput?.score, 50)
        XCTAssertNil(vm.auditError)

        auditor.stubbedError = SecurityAuditError.scriptUnavailable
        await vm.runQuickAudit()
        XCTAssertNotNil(vm.auditError)
    }

    // MARK: - Helpers

    private func makeViewModel(
        permissions: PermissionChecking = StubPermissionService(),
        auditor: SecurityAuditing = StubAuditor(),
        settingsStore: SettingsStoring = InMemorySettingsStore()
    ) -> OnboardingViewModel {
        OnboardingViewModel(
            checkPermissions: CheckPermissionsUseCase(permissionService: permissions),
            runAudit: RunSecurityAuditUseCase(auditor: auditor),
            settingsStore: settingsStore
        )
    }
}
