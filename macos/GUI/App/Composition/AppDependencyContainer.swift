import Foundation
import Core
import Domain
import Data

/// Composition root. Instantiates concrete `Data` services and exposes Use
/// Cases (`Domain`) ready for consumption by feature ViewModels. One
/// instance lives for the app's lifetime; feature views borrow what they
/// need through this container.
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

    // Use cases (Domain layer)
    public let listSnapshots: ListSnapshotsUseCase
    public let checkPermissions: CheckPermissionsUseCase
    public let loadSettings: LoadSettingsUseCase
    public let runSecurityAudit: RunSecurityAuditUseCase
    public let applyHardening: ApplyHardeningUseCase
    public let applyCustomModules: ApplyCustomModulesUseCase
    public let restoreSnapshot: RestoreSnapshotUseCase
    public let purgeAllSnapshots: PurgeAllSnapshotsUseCase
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

        // Honor the user's custom backup root if one has been persisted.
        let backupRoot = Self.readBackupRootOverride(from: settings)
        let backup = DefaultBackupService(backupRoot: backupRoot, shell: shell)

        self.shellService = shell
        self.backupService = backup
        self.permissionService = permissions
        self.settingsStore = settings
        self.auditService = audit
        self.hardeningService = hardening
        self.mdmService = mdm
        self.updateService = updates

        self.listSnapshots = ListSnapshotsUseCase(backupService: backup)
        self.checkPermissions = CheckPermissionsUseCase(permissionService: permissions)
        self.loadSettings = LoadSettingsUseCase(settingsStore: settings)
        self.runSecurityAudit = RunSecurityAuditUseCase(auditor: audit)
        self.applyHardening = ApplyHardeningUseCase(hardener: hardening)
        self.applyCustomModules = ApplyCustomModulesUseCase(hardener: hardening)
        self.restoreSnapshot = RestoreSnapshotUseCase(backupService: backup)
        self.purgeAllSnapshots = PurgeAllSnapshotsUseCase(backupService: backup)
        self.deleteSnapshot = DeleteSnapshotUseCase(backupService: backup)
        self.createSnapshot = CreateSnapshotUseCase(hardener: hardening)
        self.generateMDMProfile = GenerateMDMProfileUseCase(generator: mdm)

        let installed = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        self.checkForUpdates = CheckForUpdatesUseCase(
            updater: updates,
            installedVersionProvider: { installed }
        )
    }

    /// Reads any persisted `backupRootOverride` synchronously so the backup
    /// service can be configured at composition time. Falls back to the default
    /// root when no override is stored or decoding fails.
    private static func readBackupRootOverride(from store: UserDefaultsSettingsStore) -> URL? {
        guard let data = UserDefaults.standard.data(forKey: UserDefaultsSettingsStore.storageKey) else {
            return nil
        }
        guard let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return nil
        }
        return settings.backupRootOverride
    }

    /// Convenience accessor for the value baked into the Info.plist at build
    /// time. Surfaced through the container so feature view models don't
    /// reach into Bundle.main directly.
    public var installedVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    public var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }
}
