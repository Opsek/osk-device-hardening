import Foundation
import Domain

/// In-memory `SettingsStoring` fake for tests. Mirrors the streaming
/// semantics of `UserDefaultsSettingsStore`: every save broadcasts the new
/// value to active observers, and `observe()` immediately emits the
/// current value to new subscribers.
public final class InMemorySettingsStore: SettingsStoring, @unchecked Sendable {
    private var current: AppSettings
    private var continuations: [UUID: AsyncStream<AppSettings>.Continuation] = [:]
    private let lock = NSLock()

    public init(initial: AppSettings = .default) {
        self.current = initial
    }

    public func load() async -> AppSettings { current }

    public func save(_ settings: AppSettings) async throws {
        current = settings
        let snapshot: [AsyncStream<AppSettings>.Continuation] = {
            lock.lock(); defer { lock.unlock() }
            return Array(continuations.values)
        }()
        for c in snapshot { c.yield(settings) }
    }

    public func observe() -> AsyncStream<AppSettings> {
        AsyncStream { continuation in
            let id = UUID()
            lock.lock()
            continuations[id] = continuation
            lock.unlock()
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.continuations.removeValue(forKey: id)
                self.lock.unlock()
            }
        }
    }
}
