import Foundation
import SwiftUI
import Domain

/// App-wide observable state owned by the root scene. Holds the
/// dependency container and the values RootView needs to render
/// (settings, permission statuses).
@MainActor
final class AppState: ObservableObject {
    let container: AppDependencyContainer

    @Published var settings: AppSettings = .default
    @Published var permissionStatuses: [PermissionRequirement: PermissionStatus] = [:]
    @Published var isReady: Bool = false

    init() {
        self.container = AppDependencyContainer()
    }

    init(container: AppDependencyContainer) {
        self.container = container
    }

    func bootstrap() async {
        let loaded = await container.loadSettings()
        let statuses = await container.checkPermissions()
        settings = loaded
        permissionStatuses = statuses
        isReady = true

        // Keep settings live: react to mutations from the Settings UI even
        // when they originate from a different feature ViewModel.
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

    var hasCriticalPermissionDenial: Bool {
        guard let admin = permissionStatuses[.adminUser] else { return false }
        return !admin.isGranted
    }
}
