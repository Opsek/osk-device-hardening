import Foundation
import SwiftUI
import Domain

/// App-wide observable state owned by the root scene. Holds the dependency
/// container, the current settings, the permission statuses and the most
/// recent audit score (used to tint the menu bar status icon).
@MainActor
final class AppState: ObservableObject {
    let container: AppDependencyContainer

    @Published var settings: AppSettings = .default
    @Published var permissionStatuses: [PermissionRequirement: PermissionStatus] = [:]
    @Published var latestScore: Int?
    @Published var latestAuditAt: Date?
    @Published var isReady: Bool = false

    init() {
        self.container = AppDependencyContainer()
    }

    init(container: AppDependencyContainer) {
        self.container = container
    }

    func bootstrap() async {
        settings = await container.loadSettings()
        permissionStatuses = await container.checkPermissions()
        isReady = true

        // Keep settings live: react to mutations from any feature ViewModel.
        Task { [weak self] in
            guard let self else { return }
            for await update in self.container.settingsStore.observe() {
                self.settings = update
            }
        }
    }

    func refreshPermissions() async {
        permissionStatuses = await container.checkPermissions()
    }

    /// Triggered after a successful audit so the menu bar icon and any
    /// observer of the score can update without a full bootstrap.
    func recordAudit(score: Int?, at date: Date = Date()) {
        latestScore = score
        latestAuditAt = date
    }

    var hasCriticalPermissionDenial: Bool {
        guard let admin = permissionStatuses[.adminUser] else { return false }
        return !admin.isGranted
    }

    var shouldShowOnboarding: Bool {
        isReady && !settings.hasCompletedOnboarding
    }
}
