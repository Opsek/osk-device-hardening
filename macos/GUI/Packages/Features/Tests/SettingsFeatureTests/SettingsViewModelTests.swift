import XCTest
import Domain
import DomainTesting
@testable import SettingsFeature

@MainActor
final class SettingsViewModelTests: XCTestCase {
    func testBootstrapLoadsCurrentStoreValue() async {
        var preset = AppSettings.default
        preset.theme = .dark
        let store = InMemorySettingsStore(initial: preset)
        let viewModel = SettingsViewModel(store: store)
        await viewModel.bootstrap()

        XCTAssertEqual(viewModel.settings.theme, .dark)
    }

    func testUpdatingSettingPersistsThroughStore() async {
        let store = InMemorySettingsStore()
        let viewModel = SettingsViewModel(store: store)
        await viewModel.bootstrap()

        viewModel.update { $0.backupAskBeforeApply = false }

        // Allow the persistence Task to run.
        try? await Task.sleep(nanoseconds: 50_000_000)
        let persisted = await store.load()
        XCTAssertFalse(persisted.backupAskBeforeApply)
    }

    func testResetBackupPreferencesRestoresDefaults() async {
        var preset = AppSettings.default
        preset.backupAskBeforeApply = false
        preset.backupDefaultBehavior = .skipSnapshot
        let store = InMemorySettingsStore(initial: preset)
        let viewModel = SettingsViewModel(store: store)
        await viewModel.bootstrap()

        viewModel.resetBackupPreferences()

        XCTAssertTrue(viewModel.settings.backupAskBeforeApply)
        XCTAssertEqual(viewModel.settings.backupDefaultBehavior, .createSnapshot)
    }

    func testBindingsRoundTripValues() async {
        let store = InMemorySettingsStore()
        let viewModel = SettingsViewModel(store: store)
        await viewModel.bootstrap()

        viewModel.language.wrappedValue = .french
        XCTAssertEqual(viewModel.settings.language, .french)

        viewModel.theme.wrappedValue = .light
        XCTAssertEqual(viewModel.settings.theme, .light)

        viewModel.defaultToDryRun.wrappedValue = true
        XCTAssertEqual(viewModel.settings.defaultToDryRun, true)
    }

    func testUpdateIsNoOpWhenValueUnchanged() async {
        let store = InMemorySettingsStore()
        let viewModel = SettingsViewModel(store: store)
        await viewModel.bootstrap()
        let baseline = viewModel.settings

        viewModel.update { _ in /* mutate nothing */ }
        XCTAssertEqual(viewModel.settings, baseline)
    }
}
