import Foundation
import SwiftUI
import Core
import Domain
import Localization

/// Settings screen view model. Manages the editable `AppSettings` value and persists changes via `store`.
@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public private(set) var settings: AppSettings
    /// Last persistence error surfaced to the UI. Cleared after a successful save.
    @Published public private(set) var lastPersistError: String?

    private let store: SettingsStoring
    private let logger = AppLogger(category: .settings)
    private var observationTask: Task<Void, Never>?

    public init(store: SettingsStoring, initialSettings: AppSettings = .default) {
        self.store = store
        self.settings = initialSettings
        startObserving()
    }

    deinit {
        observationTask?.cancel()
    }

    // MARK: - Lifecycle

    public func bootstrap() async {
        let loaded = await store.load()
        settings = loaded
    }

    private func startObserving() {
        // Capture the store, not self: a strong self across the never-ending
        // for-await would keep the view model alive for the whole stream and
        // make deinit (which cancels this task) unreachable.
        let store = store
        observationTask = Task { [weak self] in
            for await update in store.observe() {
                guard let self else { return }
                // Ignore updates that match the current value to avoid feedback loops.
                if update != self.settings {
                    self.settings = update
                }
            }
        }
    }

    // MARK: - Mutations

    public func update(_ mutation: (inout AppSettings) -> Void) {
        var next = settings
        mutation(&next)
        guard next != settings else { return }
        settings = next
        persist(next)
    }

    /// Clears `hasCompletedOnboarding` so the onboarding flow can be replayed.
    public func replayOnboarding() {
        update { $0.hasCompletedOnboarding = false }
    }

    private func persist(_ value: AppSettings) {
        Task { [store, logger] in
            do {
                try await store.save(value)
                await MainActor.run { self.lastPersistError = nil }
            } catch {
                logger.error("Settings persistence failed: \(error.localizedDescription)")
                await MainActor.run { self.lastPersistError = error.localizedDescription }
            }
        }
    }

    // MARK: - Bindings

    public var language: Binding<LanguageCode> {
        Binding(
            get: { self.settings.language },
            set: { newValue in
                self.update { $0.language = newValue }
                // Actually apply the choice: without this the picker only
                // persisted settings.language and nothing set AppleLanguages,
                // so the UI language never changed. Full effect on
                // system-loaded strings (menus, alerts) needs a relaunch.
                LanguageOverride.apply(newValue.rawValue)
            }
        )
    }

    public var theme: Binding<Theme> {
        Binding(
            get: { self.settings.theme },
            set: { newValue in self.update { $0.theme = newValue } }
        )
    }

    public var showInMenuBar: Binding<Bool> {
        Binding(
            get: { self.settings.showInMenuBar },
            set: { newValue in self.update { $0.showInMenuBar = newValue } }
        )
    }
}
