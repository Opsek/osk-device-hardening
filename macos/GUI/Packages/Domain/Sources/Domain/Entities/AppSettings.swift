import Foundation

/// Aggregate of every user preference persisted by the app. Stored as a
/// single JSON blob in UserDefaults to keep migrations and atomic reads
/// straightforward.
public struct AppSettings: Sendable, Equatable, Codable {
    // MARK: - General
    public var language: LanguageCode
    public var theme: Theme
    public var showInMenuBar: Bool
    public var launchAtLogin: Bool

    // MARK: - Onboarding & lifecycle
    public var hasCompletedOnboarding: Bool
    public var schemaVersion: Int

    // MARK: - Behavior — backup
    public var backupAskBeforeApply: Bool
    public var backupDefaultBehavior: BackupBehavior

    // MARK: - Behavior — apply
    public var defaultToDryRun: Bool
    public var confirmParanoidMode: Bool

    // MARK: - Logs & backups
    public var logVerbosity: LogVerbosity
    public var logRetentionDays: Int
    public var snapshotRetentionDays: Int

    // MARK: - Privacy (security tool — defaults OFF, exposed for transparency)
    public var telemetryEnabled: Bool
    public var crashReportsEnabled: Bool

    // MARK: - Advanced
    public var scriptPathOverride: URL?
    public var backupRootOverride: URL?

    /// Current schema version. Bump when adding non-optional fields that
    /// cannot be migrated by simple defaulting.
    public static let currentSchemaVersion: Int = 1

    public static let `default` = AppSettings(
        language: .english,
        theme: .system,
        showInMenuBar: false,
        launchAtLogin: false,
        hasCompletedOnboarding: false,
        schemaVersion: AppSettings.currentSchemaVersion,
        backupAskBeforeApply: true,
        backupDefaultBehavior: .createSnapshot,
        defaultToDryRun: false,
        confirmParanoidMode: true,
        logVerbosity: .standard,
        logRetentionDays: 30,
        snapshotRetentionDays: 30,
        telemetryEnabled: false,
        crashReportsEnabled: false,
        scriptPathOverride: nil,
        backupRootOverride: nil
    )

    public init(
        language: LanguageCode,
        theme: Theme,
        showInMenuBar: Bool,
        launchAtLogin: Bool,
        hasCompletedOnboarding: Bool,
        schemaVersion: Int,
        backupAskBeforeApply: Bool,
        backupDefaultBehavior: BackupBehavior,
        defaultToDryRun: Bool,
        confirmParanoidMode: Bool,
        logVerbosity: LogVerbosity,
        logRetentionDays: Int,
        snapshotRetentionDays: Int,
        telemetryEnabled: Bool,
        crashReportsEnabled: Bool,
        scriptPathOverride: URL?,
        backupRootOverride: URL?
    ) {
        self.language = language
        self.theme = theme
        self.showInMenuBar = showInMenuBar
        self.launchAtLogin = launchAtLogin
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.schemaVersion = schemaVersion
        self.backupAskBeforeApply = backupAskBeforeApply
        self.backupDefaultBehavior = backupDefaultBehavior
        self.defaultToDryRun = defaultToDryRun
        self.confirmParanoidMode = confirmParanoidMode
        self.logVerbosity = logVerbosity
        self.logRetentionDays = logRetentionDays
        self.snapshotRetentionDays = snapshotRetentionDays
        self.telemetryEnabled = telemetryEnabled
        self.crashReportsEnabled = crashReportsEnabled
        self.scriptPathOverride = scriptPathOverride
        self.backupRootOverride = backupRootOverride
    }
}
