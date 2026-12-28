import Foundation
import Combine
import SwiftUI
import Domain
import DashboardFeature
import ModulesFeature
import SnapshotsFeature
import MDMFeature
import SettingsFeature

/// App-wide observable state owned by the root scene. Holds the dependency
/// container, the current settings, the permission statuses and the most
/// recent audit score (used to tint the menu bar status icon).
@MainActor
final class AppState: ObservableObject {
    let container: AppDependencyContainer

    @Published var settings: AppSettings = .default
    @Published var permissionStatuses: [PermissionRequirement: PermissionStatus] = [:]
    @Published var isReady: Bool = false

    // Feature ViewModels live for the app's lifetime so their state (audit
    // results, score, logs) survives switching sidebar tabs. RootView's detail
    // pane swaps views with a `switch`, which would otherwise rebuild a fresh,
    // empty ViewModel every time a tab is revisited.
    private(set) lazy var dashboardViewModel = DashboardViewModel(
        runAudit: container.runSecurityAudit
    )
    private(set) lazy var modulesViewModel = ModulesViewModel(
        applyCustom: container.applyCustomModules,
        backupService: container.backupService,
        settingsStore: container.settingsStore,
        failedChecks: { [audit = container.runSecurityAudit] stdout in
            guard stdout.contains("OPSEK_CHECKS_BEGIN"), stdout.contains("OPSEK_CHECKS_END") else { return [] }
            return DashboardViewModel.failingModuleIDs(in: audit.parse(stdout).summary)
        }
    )
    private(set) lazy var snapshotsViewModel = SnapshotsViewModel(
        listSnapshots: container.listSnapshots,
        restoreSnapshot: container.restoreSnapshot,
        purgeAllSnapshots: container.purgeAllSnapshots,
        purgeOldSnapshots: container.purgeOldSnapshots,
        deleteSnapshot: container.deleteSnapshot,
        createSnapshot: container.createSnapshot,
        settingsStore: container.settingsStore
    )
    private(set) lazy var mdmViewModel = MDMViewModel(
        generateProfile: container.generateMDMProfile
    )
    private(set) lazy var settingsViewModel = SettingsViewModel(
        store: container.settingsStore,
        initialSettings: settings
    )
    private(set) lazy var aboutViewModel = AboutSettingsViewModel(
        checkForUpdates: container.checkForUpdates,
        downloadUpdate: DownloadVerifiedUpdateUseCase(updater: container.updateService),
        installedVersion: container.installedVersion,
        buildNumber: container.buildNumber,
        releaseTag: container.releaseTag,
        sourceCommit: container.sourceCommit
    )

    init() {
        self.container = AppDependencyContainer()
    }

    init(container: AppDependencyContainer) {
        self.container = container
    }

    private var cancellables = Set<AnyCancellable>()

    func bootstrap() async {
        settings = await container.loadSettings()
        permissionStatuses = await container.checkPermissions()
        isReady = true

        // A current audit can invalidate previously applied module badges.
        dashboardViewModel.currentAudit
            .compactMap { $0 }
            .sink { [weak self] output in
                self?.modulesViewModel.invalidateApplied(DashboardViewModel.failingModuleIDs(in: output.summary))
            }
            .store(in: &cancellables)

        // The score is a read-only snapshot of the system: an apply changes the
        // system, so the board flags the last score as out of date instead of
        // silently recomputing it. The user re-runs the scan to refresh.
        modulesViewModel.onApplyCompleted = { [weak self] in
            self?.dashboardViewModel.markStale()
        }

        // Same after a restore point rollback: the system changed under the
        // last score, and the session's "applied" badges no longer hold.
        snapshotsViewModel.onRestoreCompleted = { [weak self] in
            guard let self else { return }
            self.dashboardViewModel.markStale()
            self.modulesViewModel.clearAppliedState()
        }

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

    var hasCriticalPermissionDenial: Bool {
        guard let admin = permissionStatuses[.adminUser] else { return false }
        return !admin.isGranted
    }

}
