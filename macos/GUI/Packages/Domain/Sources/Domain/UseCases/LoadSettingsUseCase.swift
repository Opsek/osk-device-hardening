import Foundation

/// Loads persisted settings and applies the schema migration if needed.
/// Only schema v1 exists, so the migration only sets `schemaVersion`.
public struct LoadSettingsUseCase: Sendable {
    private let settingsStore: SettingsStoring

    public init(settingsStore: SettingsStoring) {
        self.settingsStore = settingsStore
    }

    public func callAsFunction() async -> AppSettings {
        let loaded = await settingsStore.load()
        guard loaded.schemaVersion == AppSettings.currentSchemaVersion else {
            return migrate(loaded, to: AppSettings.currentSchemaVersion)
        }
        return loaded
    }

    private func migrate(_ settings: AppSettings, to targetVersion: Int) -> AppSettings {
        // A new schema version adds a branch on `settings.schemaVersion` here.
        var migrated = settings
        migrated.schemaVersion = targetVersion
        return migrated
    }
}
