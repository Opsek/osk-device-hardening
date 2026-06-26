import XCTest
import Domain
import DomainTesting
@testable import OnboardingFeature

@MainActor
final class OnboardingViewModelTests: XCTestCase {
    func testFinishPersistsHasCompletedOnboardingAndDismisses() async {
        let store = InMemorySettingsStore()
        let vm = makeViewModel(settingsStore: store)

        await vm.finish()

        let persisted = await store.load()
        XCTAssertTrue(persisted.hasCompletedOnboarding)
        XCTAssertTrue(vm.isDismissed)
    }

    func testRefreshPermissionsPopulatesRequiredOnly() async {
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
        // The gate only checks the two required permissions, never script-tree integrity.
        XCTAssertEqual(Set(vm.permissionStatuses.keys), Set(OnboardingViewModel.requiredPermissions))
        XCTAssertEqual(vm.permissionStatuses[.adminUser]?.isGranted, true)
        XCTAssertEqual(vm.permissionStatuses[.fullDiskAccess]?.isGranted, false)
    }

    func testGateBlocksUntilAllRequiredGranted() async {
        let permissions = StubPermissionService()
        permissions.stubbedStatuses = [
            .adminUser: .granted,
            .fullDiskAccess: .denied(remediation: .init(
                title: "x", explanation: "y", steps: [], openSettingsURL: nil
            ))
        ]
        let vm = makeViewModel(permissions: permissions)

        await vm.refreshPermissions()
        XCTAssertFalse(vm.allRequiredPermissionsGranted)

        permissions.stubbedStatuses[.fullDiskAccess] = .granted
        await vm.refreshPermissions()
        XCTAssertTrue(vm.allRequiredPermissionsGranted)
    }

    // MARK: - Helpers

    private func makeViewModel(
        permissions: PermissionChecking = StubPermissionService(),
        settingsStore: SettingsStoring = InMemorySettingsStore()
    ) -> OnboardingViewModel {
        OnboardingViewModel(
            checkPermissions: CheckPermissionsUseCase(permissionService: permissions),
            settingsStore: settingsStore
        )
    }
}
