import Foundation
import Core
import Domain
import Data

/// Composition root. Instantiates concrete `Data` services and exposes Use
/// Cases (`Domain`) ready for consumption by feature ViewModels. The app
/// keeps one instance for its lifetime and feature views borrow what they
/// need through this container.
@MainActor
public final class AppDependencyContainer {
    // Services (Data layer)
    public let shellService: ShellExecuting
    public let backupService: BackupServicing
    public let permissionService: PermissionChecking
    public let settingsStore: SettingsStoring

    // Use cases (Domain layer)
    public let listSnapshots: ListSnapshotsUseCase
    public let checkPermissions: CheckPermissionsUseCase
    public let loadSettings: LoadSettingsUseCase

    public init() {
        let shell = DefaultShellExecutionService()
        let backup = DefaultBackupService(shell: shell)
        let permissions = DefaultPermissionService()
        let settings = UserDefaultsSettingsStore()

        self.shellService = shell
        self.backupService = backup
        self.permissionService = permissions
        self.settingsStore = settings

        self.listSnapshots = ListSnapshotsUseCase(backupService: backup)
        self.checkPermissions = CheckPermissionsUseCase(permissionService: permissions)
        self.loadSettings = LoadSettingsUseCase(settingsStore: settings)
    }
}
