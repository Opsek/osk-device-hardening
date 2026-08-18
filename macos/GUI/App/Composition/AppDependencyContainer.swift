import Foundation
import Core
import Domain
import Data

/// Composition root for Data services and Domain use cases.
@MainActor
public final class AppDependencyContainer {
    // Services (Data layer)
    public let shellService: ShellExecuting
    public let backupService: BackupServicing
    public let permissionService: PermissionChecking
    public let settingsStore: SettingsStoring
    public let auditService: SecurityAuditing
    public let hardeningService: HardeningApplying
    public let mdmService: MDMGenerating
    public let updateService: UpdateChecking
    public let deviceInfoService: DeviceInfoProviding

    // Use cases (Domain layer)
    public let listSnapshots: ListSnapshotsUseCase
    public let checkPermissions: CheckPermissionsUseCase
    public let loadSettings: LoadSettingsUseCase
    public let runSecurityAudit: RunSecurityAuditUseCase
    public let applyHardening: ApplyHardeningUseCase
    public let applyCustomModules: ApplyCustomModulesUseCase
    public let restoreSnapshot: RestoreSnapshotUseCase
    public let purgeAllSnapshots: PurgeAllSnapshotsUseCase
    public let purgeOldSnapshots: PurgeOldSnapshotsUseCase
    public let deleteSnapshot: DeleteSnapshotUseCase
    public let createSnapshot: CreateSnapshotUseCase
    public let generateMDMProfile: GenerateMDMProfileUseCase
    public let checkForUpdates: CheckForUpdatesUseCase

    public init() {
        let shell = DefaultShellExecutionService()
        let permissions = DefaultPermissionService()
        let settings = UserDefaultsSettingsStore()
        let audit = DefaultSecurityAuditService(shell: shell)
        let hardening = DefaultHardeningService(shell: shell)
        let mdm = DefaultMDMGenerationService(shell: shell)
        let updates = GitHubReleaseUpdateService()

        // Apply the persisted backup root override, if any; nil falls back
        // to the service's standard /var/backups root.
        let backupRoot = Self.readBackupRootOverride(from: settings)
            ?? DefaultBackupService.defaultBackupRoot
        let backup = DefaultBackupService(backupRoot: backupRoot, shell: shell)

        self.shellService = shell
        self.backupService = backup
        self.permissionService = permissions
        self.settingsStore = settings
        self.auditService = audit
        self.hardeningService = hardening
        self.mdmService = mdm
        self.updateService = updates
        self.deviceInfoService = DefaultDeviceInfoService()

        self.listSnapshots = ListSnapshotsUseCase(backupService: backup)
        self.checkPermissions = CheckPermissionsUseCase(permissionService: permissions)
        self.loadSettings = LoadSettingsUseCase(settingsStore: settings)
        self.runSecurityAudit = RunSecurityAuditUseCase(auditor: audit)
        self.applyHardening = ApplyHardeningUseCase(hardener: hardening)
        self.applyCustomModules = ApplyCustomModulesUseCase(hardener: hardening)
        self.restoreSnapshot = RestoreSnapshotUseCase(backupService: backup)
        self.purgeAllSnapshots = PurgeAllSnapshotsUseCase(backupService: backup)
        self.purgeOldSnapshots = PurgeOldSnapshotsUseCase(backupService: backup)
        self.deleteSnapshot = DeleteSnapshotUseCase(backupService: backup)
        self.createSnapshot = CreateSnapshotUseCase(hardener: hardening, backupService: backup)
        self.generateMDMProfile = GenerateMDMProfileUseCase(generator: mdm)

        let installed = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        self.checkForUpdates = CheckForUpdatesUseCase(
            updater: updates,
            installedVersionProvider: { installed }
        )
    }

    /// Returns the persisted backup root override, or nil if absent/invalid.
    private static func readBackupRootOverride(from store: UserDefaultsSettingsStore) -> URL? {
        guard let data = UserDefaults.standard.data(forKey: UserDefaultsSettingsStore.storageKey) else {
            return nil
        }
        guard let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return nil
        }
        return settings.backupRootOverride
    }

    /// App version from Info.plist (exposed here to keep Bundle.main out of view models).
    public var installedVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    public var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }
}
