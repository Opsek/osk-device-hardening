import Foundation
import Core
import Domain
import Data

/// Composition root for Data services and Domain use cases.
@MainActor
public final class AppDependencyContainer {
    public let shellService: ShellExecuting
    public let backupService: BackupServicing
    public let permissionService: PermissionChecking
    public let settingsStore: SettingsStoring
    public let auditService: SecurityAuditing
    public let hardeningService: HardeningApplying
    public let mdmService: MDMGenerating
    public let updateService: UpdateChecking

    public let listSnapshots: ListSnapshotsUseCase
    public let checkPermissions: CheckPermissionsUseCase
    public let loadSettings: LoadSettingsUseCase
    public let runSecurityAudit: RunSecurityAuditUseCase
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

        // Restore runs the rollback found under this root as root, so it is
        // pinned to the root-owned default. No user-writable setting can
        // choose it.
        let backup = DefaultBackupService(backupRoot: DefaultBackupService.defaultBackupRoot, shell: shell)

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

    /// App version from Info.plist (exposed here to keep Bundle.main out of view models).
    public var installedVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    var releaseTag: String? {
        Bundle.main.infoDictionary?["OpsekReleaseTag"] as? String
    }

    var sourceCommit: String? {
        Bundle.main.infoDictionary?["OpsekSourceCommit"] as? String
    }

    public var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }
}
