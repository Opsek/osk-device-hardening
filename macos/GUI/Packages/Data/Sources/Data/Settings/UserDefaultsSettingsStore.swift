import Foundation
import Core
import Domain

/// UserDefaults-backed implementation of `SettingsStoring`. Stores
/// `AppSettings` as a single JSON blob to make migrations atomic and to
/// avoid scattering keys across the defaults domain.
public final class UserDefaultsSettingsStore: SettingsStoring, @unchecked Sendable {
    public static let storageKey = "io.opsek.hardening.settings"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let logger = AppLogger(category: .settings)

    /// Continuations subscribed via `observe()`. Guarded by `lock`.
    private var continuations: [UUID: AsyncStream<AppSettings>.Continuation] = [:]
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.decoder = JSONDecoder()
    }

    // MARK: - SettingsStoring

    public func load() async -> AppSettings {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .default
        }
        do {
            return try AppSettings.decodeWithMigration(from: data, decoder: decoder)
        } catch SettingsMigrationError.unsupportedSchemaVersion(let v) {
            // A newer install wrote a payload this binary cannot understand
            // (for example, the user downgraded the app). Defaults are the
            // safe choice. Do NOT overwrite the persisted blob, so a
            // re-upgrade still picks up the original preferences.
            logger.warning("Settings schema v\(v) is newer than supported (v\(AppSettings.currentSchemaVersion)); falling back to defaults without overwrite")
            return .default
        } catch {
            logger.warning("Failed to decode settings, returning defaults: \(error.localizedDescription)")
            return .default
        }
    }

    public func save(_ settings: AppSettings) async throws {
        let data = try encoder.encode(settings)
        defaults.set(data, forKey: Self.storageKey)
        broadcast(settings)
    }

    public func observe() -> AsyncStream<AppSettings> {
        AsyncStream { continuation in
            let id = UUID()

            lock.lock()
            continuations[id] = continuation
            lock.unlock()

            // Emit the current value immediately so subscribers can build
            // their initial state without a separate load() call.
            Task { [weak self] in
                guard let self else { return }
                let current = await self.load()
                continuation.yield(current)
            }

            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.continuations.removeValue(forKey: id)
                self.lock.unlock()
            }
        }
    }

    // MARK: - Internals

    private func broadcast(_ settings: AppSettings) {
        lock.lock()
        let snapshot = Array(continuations.values)
        lock.unlock()
        for continuation in snapshot {
            continuation.yield(settings)
        }
    }
}
