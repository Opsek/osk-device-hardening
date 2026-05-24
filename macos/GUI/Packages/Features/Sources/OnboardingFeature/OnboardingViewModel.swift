import Foundation
import SwiftUI
import Core
import Domain

/// Orchestrates the 3-step onboarding flow.
///
/// Persistence rules:
///   - Completing all 3 steps → hasCompletedOnboarding = true.
///   - Skipping with `dontShowAgain` checked → hasCompletedOnboarding = true.
///   - Skipping with the checkbox unchecked → leaves the flag false so the
///     wizard reappears on next launch (matches the user's explicit ask).
@MainActor
public final class OnboardingViewModel: ObservableObject {
    public enum Step: Int, CaseIterable, Equatable {
        case permissions
        case quickAudit
        case dashboardPreview

        public var ordinal: Int { rawValue + 1 }
        public static var total: Int { Step.allCases.count }
    }

    @Published public var currentStep: Step = .permissions
    @Published public var dontShowAgain: Bool = true

    @Published public private(set) var permissionStatuses: [PermissionRequirement: PermissionStatus] = [:]
    @Published public private(set) var auditOutput: RunSecurityAuditUseCase.Output?
    @Published public private(set) var isAuditing: Bool = false
    @Published public private(set) var auditError: String?

    @Published public private(set) var isDismissed: Bool = false

    private let checkPermissions: CheckPermissionsUseCase
    private let runAudit: RunSecurityAuditUseCase
    private let settingsStore: SettingsStoring
    private let logger = AppLogger(category: .settings)

    public init(
        checkPermissions: CheckPermissionsUseCase,
        runAudit: RunSecurityAuditUseCase,
        settingsStore: SettingsStoring
    ) {
        self.checkPermissions = checkPermissions
        self.runAudit = runAudit
        self.settingsStore = settingsStore
    }

    // MARK: - Navigation

    public var canGoBack: Bool { currentStep != .permissions }
    public var canGoForward: Bool { currentStep != .dashboardPreview }
    public var isLastStep: Bool { currentStep == .dashboardPreview }

    public func next() {
        guard let nextIndex = Step.allCases.firstIndex(of: currentStep).map({ $0 + 1 }),
              nextIndex < Step.allCases.count else { return }
        currentStep = Step.allCases[nextIndex]
    }

    public func previous() {
        guard let prevIndex = Step.allCases.firstIndex(of: currentStep).map({ $0 - 1 }),
              prevIndex >= 0 else { return }
        currentStep = Step.allCases[prevIndex]
    }

    // MARK: - Actions

    public func refreshPermissions() async {
        permissionStatuses = await checkPermissions()
    }

    public func runQuickAudit() async {
        isAuditing = true
        auditError = nil
        defer { isAuditing = false }
        do {
            auditOutput = try await runAudit()
        } catch {
            auditError = error.localizedDescription
        }
    }

    public func finish() async {
        await markCompleted()
        isDismissed = true
    }

    public func skip() async {
        if dontShowAgain {
            await markCompleted()
        }
        isDismissed = true
    }

    // MARK: - Internals

    private func markCompleted() async {
        var settings = await settingsStore.load()
        guard !settings.hasCompletedOnboarding else { return }
        settings.hasCompletedOnboarding = true
        do {
            try await settingsStore.save(settings)
        } catch {
            // Worst case: the wizard reappears on the next launch. Log so
            // the failure is at least observable instead of silently lost.
            logger.error("Onboarding completion persistence failed: \(error.localizedDescription)")
        }
    }
}
