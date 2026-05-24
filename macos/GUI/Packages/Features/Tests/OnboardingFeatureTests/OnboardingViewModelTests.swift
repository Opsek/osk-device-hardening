import XCTest
import Domain
@testable import OnboardingFeature

private final class StubPermissionService: PermissionChecking, @unchecked Sendable {
    var stubbedStatuses: [PermissionRequirement: PermissionStatus] = [:]
    func status(of requirement: PermissionRequirement) async -> PermissionStatus {
        stubbedStatuses[requirement] ?? .granted
    }
    func statuses(of requirements: [PermissionRequirement]) async -> [PermissionRequirement: PermissionStatus] {
        var map: [PermissionRequirement: PermissionStatus] = [:]
        for r in requirements { map[r] = stubbedStatuses[r] ?? .granted }
        return map
    }
}

private final class StubAuditor: SecurityAuditing, @unchecked Sendable {
    var stubbedSummary = SecurityAuditSummary(results: [])
    var stubbedError: Error?
    func runAudit() async throws -> SecurityAuditSummary {
        if let stubbedError { throw stubbedError }
        return stubbedSummary
    }
}

private final class InMemorySettingsStore: SettingsStoring, @unchecked Sendable {
    private var current: AppSettings
    private var continuations: [UUID: AsyncStream<AppSettings>.Continuation] = [:]
    private let lock = NSLock()
    init(initial: AppSettings = .default) { self.current = initial }
    func load() async -> AppSettings { current }
    func save(_ settings: AppSettings) async throws {
        current = settings
        let snap: [AsyncStream<AppSettings>.Continuation] = {
            lock.lock(); defer { lock.unlock() }; return Array(continuations.values)
        }()
        for c in snap { c.yield(settings) }
    }
    func observe() -> AsyncStream<AppSettings> {
        AsyncStream { c in
            let id = UUID()
            lock.lock(); continuations[id] = c; lock.unlock()
            c.yield(current)
        }
    }
}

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
