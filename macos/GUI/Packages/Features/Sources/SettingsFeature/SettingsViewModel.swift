import Foundation
import SwiftUI
import Core
import Domain

/// Drives the Settings screen. Owns the in-flight `AppSettings` value,
/// debounces persistence, and exposes per-field bindings so SwiftUI controls
/// can wire to it without each tab knowing about `SettingsStoring`.
@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public private(set) var settings: AppSettings
    /// Last persistence error surfaced to the UI. Cleared on the next
    /// successful save. Used by the Settings screen to flash a banner so
    /// the user does not silently lose preferences.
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
                // Avoid feedback loops: only assign if it's a genuine
                // external mutation that differs from our current state.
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

    /// Clears the onboarding-completed flag so the permission gate is shown
    /// again. Persisted via UserDefaults, which survives reinstall, so this is
    /// the only reliable way for a user to replay onboarding.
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
