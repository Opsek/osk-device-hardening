import Foundation
import SwiftUI
import Domain

/// Drives the Settings screen. Owns the in-flight `AppSettings` value,
/// debounces persistence, and exposes per-field bindings so SwiftUI controls
/// can wire to it without each tab knowing about `SettingsStoring`.
@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public private(set) var settings: AppSettings

    private let store: SettingsStoring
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
        }
    }

    private func persist(_ value: AppSettings) {
        Task { [store] in
            try? await store.save(value)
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
