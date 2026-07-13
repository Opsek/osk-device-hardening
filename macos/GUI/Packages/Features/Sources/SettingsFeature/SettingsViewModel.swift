import Foundation
import SwiftUI
import Core
import Domain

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
        observationTask = Task { [weak self] in
            guard let self else { return }
            for await update in self.store.observe() {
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

    public func resetBackupPreferences() {
        update { current in
            current.backupAskBeforeApply = AppSettings.default.backupAskBeforeApply
            current.backupDefaultBehavior = AppSettings.default.backupDefaultBehavior
            current.backupRootOverride = AppSettings.default.backupRootOverride
        }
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
            set: { newValue in self.update { $0.language = newValue } }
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

    public var backupAskBeforeApply: Binding<Bool> {
        Binding(
            get: { self.settings.backupAskBeforeApply },
            set: { newValue in self.update { $0.backupAskBeforeApply = newValue } }
        )
    }

    public var backupDefaultBehavior: Binding<BackupBehavior> {
        Binding(
            get: { self.settings.backupDefaultBehavior },
            set: { newValue in self.update { $0.backupDefaultBehavior = newValue } }
        )
    }

    public var backupRootOverride: Binding<URL?> {
        Binding(
            get: { self.settings.backupRootOverride },
            set: { newValue in self.update { $0.backupRootOverride = newValue } }
        )
    }

    public var defaultToDryRun: Binding<Bool> {
        Binding(
            get: { self.settings.defaultToDryRun },
            set: { newValue in self.update { $0.defaultToDryRun = newValue } }
        )
    }

    public var confirmParanoidMode: Binding<Bool> {
        Binding(
            get: { self.settings.confirmParanoidMode },
            set: { newValue in self.update { $0.confirmParanoidMode = newValue } }
        )
    }
}
