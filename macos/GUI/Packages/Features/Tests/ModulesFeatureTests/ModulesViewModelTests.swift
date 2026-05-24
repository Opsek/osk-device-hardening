import XCTest
import Domain
import DomainTesting
@testable import ModulesFeature

@MainActor
final class ModulesViewModelTests: XCTestCase {
    func testDefaultSelectionIsRecommendedPreset() {
        let vm = makeViewModel()
        XCTAssertEqual(vm.selectedIDs, ModuleCatalog.recommendedSelection)
    }

    func testTogglingAddsAndRemovesModule() {
        let vm = makeViewModel()
        vm.setSelection([])
        XCTAssertFalse(vm.isSelected("enable_firewall"))

        vm.toggle("enable_firewall")
        XCTAssertTrue(vm.isSelected("enable_firewall"))

        vm.toggle("enable_firewall")
        XCTAssertFalse(vm.isSelected("enable_firewall"))
    }

    func testPresetSelectorsLoadCatalogSets() {
        let vm = makeViewModel()
        vm.selectParanoidPreset()
        XCTAssertEqual(vm.selectedIDs, ModuleCatalog.paranoidSelection)
        vm.selectRecommendedPreset()
        XCTAssertEqual(vm.selectedIDs, ModuleCatalog.recommendedSelection)
        vm.resetSelection()
        XCTAssertTrue(vm.selectedIDs.isEmpty)
    }

    func testRequestApplyWithAskBeforeApplyOpensPendingApply() async {
        let store = InMemorySettingsStore(initial: with(.default) { $0.backupAskBeforeApply = true })
        let backup = StubBackupService()
        backup.stubbedPlannedPath = URL(fileURLWithPath: "/var/backups/macos_hardening/backup_99")
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, backup: backup, store: store)
        // Bootstrap settings from the store (observe loop fires on first iteration).
        try? await Task.sleep(nanoseconds: 30_000_000)

        await vm.requestApply()

        XCTAssertNotNil(vm.pendingApply)
        XCTAssertEqual(vm.pendingApply?.plannedSnapshotPath.path, "/var/backups/macos_hardening/backup_99")
        XCTAssertEqual(vm.pendingApply?.count, vm.selectionCount)
        XCTAssertNil(hardener.receivedCustomRequest, "Should not have applied yet")
    }

    func testRequestApplyWithoutAskRunsImmediately() async {
        var initial = AppSettings.default
        initial.backupAskBeforeApply = false
        initial.backupDefaultBehavior = .skipSnapshot
        let store = InMemorySettingsStore(initial: initial)
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        await vm.requestApply()

        XCTAssertNil(vm.pendingApply)
        XCTAssertEqual(hardener.receivedCustomRequest?.backup, .skipSnapshot)
    }

    func testConfirmPendingApplyWithDontAskAgainPersistsPreference() async {
        let store = InMemorySettingsStore(initial: with(.default) { $0.backupAskBeforeApply = true })
        let backup = StubBackupService()
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, backup: backup, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        await vm.requestApply()
        await vm.confirmPendingApply(behavior: .createSnapshot, dontAskAgain: true)

        try? await Task.sleep(nanoseconds: 50_000_000)
        let persisted = await store.load()
        XCTAssertFalse(persisted.backupAskBeforeApply)
        XCTAssertEqual(persisted.backupDefaultBehavior, .createSnapshot)
    }

    func testApplyStreamsChunksIntoLogLines() async {
        let hardener = StubHardener()
        hardener.stubbedChunks = [
            .stdout("[INFO] starting custom apply\n"),
            .stdout("[SUCCESS] enable_firewall\n"),
            .stderr("[WARNING] sound device gone\n")
        ]
        var initial = AppSettings.default
        initial.backupAskBeforeApply = false
        let store = InMemorySettingsStore(initial: initial)
        let vm = makeViewModel(hardener: hardener, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        vm.setSelection(["enable_firewall"])
        await vm.requestApply()

        XCTAssertEqual(vm.applyLog.map(\.text), [
            "[INFO] starting custom apply",
            "[SUCCESS] enable_firewall",
            "[WARNING] sound device gone"
        ])
        XCTAssertEqual(vm.applyLog.map(\.kind), [.info, .success, .warning])
    }

    func testApplyForwardsSelectedFunctionIDsInCatalogOrder() async {
        let hardener = StubHardener()
        var initial = AppSettings.default
        initial.backupAskBeforeApply = false
        let store = InMemorySettingsStore(initial: initial)
        let vm = makeViewModel(hardener: hardener, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        // Out-of-order selection — the apply call must reorder to catalog order.
        vm.setSelection([
            ModuleCatalog.all.last!.id,
            ModuleCatalog.all.first!.id
        ])
        await vm.requestApply()

        let expectedOrder = ModuleCatalog.all
            .filter { id in id.id == ModuleCatalog.all.first!.id || id.id == ModuleCatalog.all.last!.id }
            .map(\.id)
        XCTAssertEqual(hardener.receivedCustomRequest?.selectedFunctionIDs, expectedOrder)
    }

    func testApplySurfacesErrorInsteadOfCrashing() async {
        let hardener = StubHardener()
        hardener.stubbedError = NSError(domain: "test", code: 42, userInfo: [NSLocalizedDescriptionKey: "boom"])
        var initial = AppSettings.default
        initial.backupAskBeforeApply = false
        let store = InMemorySettingsStore(initial: initial)
        let vm = makeViewModel(hardener: hardener, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        await vm.requestApply()

        XCTAssertEqual(vm.applyError, "boom")
        XCTAssertFalse(vm.isApplying)
    }

    // MARK: - Helpers

    private func makeViewModel(
        hardener: HardeningApplying = StubHardener(),
        backup: BackupServicing = StubBackupService(),
        store: SettingsStoring = InMemorySettingsStore()
    ) -> ModulesViewModel {
        ModulesViewModel(
            applyCustom: ApplyCustomModulesUseCase(hardener: hardener),
            backupService: backup,
            settingsStore: store
        )
    }
}

private func with<T>(_ value: T, _ mutate: (inout T) -> Void) -> T {
    var copy = value
    mutate(&copy)
    return copy
}
