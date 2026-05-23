import Foundation

/// Persists `AppSettings` and notifies observers on change. The current
/// implementation lives in the Data layer (UserDefaults-backed).
public protocol SettingsStoring: Sendable {
    func load() async -> AppSettings
    func save(_ settings: AppSettings) async throws
    /// Emits the current value on subscribe and then every time the stored
    /// settings change. Powers reactive UI bindings in feature modules.
    func observe() -> AsyncStream<AppSettings>
}
