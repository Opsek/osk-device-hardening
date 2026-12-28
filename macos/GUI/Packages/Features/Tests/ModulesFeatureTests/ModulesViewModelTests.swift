import Combine
import SwiftUI
import XCTest
import Domain
import DomainTesting
@testable import ModulesFeature

@MainActor
final class ModulesViewModelTests: XCTestCase {
    func testProfileControlsStayOutsideTheScrollingList() async throws {
        let model = makeViewModel()
        let screen = ModulesView(viewModel: model)
        let host = NSHostingView(rootView: screen)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 802, height: 500),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        let scroll = try XCTUnwrap(findScrollView(in: host))
        let document = try XCTUnwrap(scroll.documentView)
        for _ in 0..<50 where document.frame.height == 0 {
            try await Task.sleep(nanoseconds: 10_000_000)
            host.layoutSubtreeIfNeeded()
        }
        XCTAssertGreaterThan(document.frame.height, scroll.contentSize.height)
        XCTAssertEqual(scroll.scrollerStyle, .legacy, "Overflow must be visible before the first scroll")
        XCTAssertFalse(try XCTUnwrap(scroll.verticalScroller).isHidden)
        let viewport = host.convert(scroll.bounds, from: scroll)
        let fixedHeight = host.isFlipped ? viewport.minY : host.bounds.maxY - viewport.maxY
        XCTAssertGreaterThanOrEqual(fixedHeight, 48, "The profile controls must stay above the scrolling list")
        XCTAssertGreaterThan(viewport.height, 250, "Keep room for rows in the smallest window")
    }

    func testRemovingOnlyWiFiFromStrictUpdatesTheCountWithoutApplying() {
        let hardener = StubHardener()
        let model = makeViewModel(hardener: hardener)
        XCTAssertEqual(model.selectionCount, 28)
        XCTAssertFalse(model.isSelected("disable_wifi"))
        model.selectParanoidPreset()
        XCTAssertEqual(model.selectionCount, 60)
        XCTAssertTrue(model.isSelected("disable_wifi"))
        model.toggle("disable_wifi")
        XCTAssertEqual(model.presetKind, .custom)
        XCTAssertEqual(model.selectionCount, 59)
        XCTAssertFalse(model.isSelected("disable_wifi"))
        XCTAssertNil(hardener.receivedCustomRequest)
    }

    func testDashboardCannotReplaceConfirmedModulesDuringApply() async {
        let hardener = StubHardener()
        let model = makeViewModel(hardener: hardener)
        model.setSelection(["enable_firewall"])
        await model.requestApply()
        let token = model.$applyLog.dropFirst().first().sink { _ in
            XCTAssertTrue(model.isApplying)
            model.setSelection(["disable_wifi"])
        }
        defer { token.cancel() }
        await model.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: true)
        XCTAssertEqual(hardener.receivedCustomRequest?.selectedFunctionIDs, ["enable_firewall"])
    }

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
        XCTAssertFalse(vm.pendingApply?.startAtStepTwo ?? true)
        XCTAssertNil(hardener.receivedCustomRequest, "Should not have applied yet")
    }

    func testRequestApplyWithoutAskStartsAtStepTwo() async {
        var initial = AppSettings.default
        initial.backupAskBeforeApply = false
        initial.backupDefaultBehavior = .skipSnapshot
        let store = InMemorySettingsStore(initial: initial)
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        await vm.requestApply()

        // The restore point question is skipped, but the apply confirmation
        // (step 2, with Preview) still shows before anything runs.
        XCTAssertNotNil(vm.pendingApply)
        XCTAssertTrue(vm.pendingApply?.startAtStepTwo ?? false)
        XCTAssertEqual(vm.pendingApply?.initialBehavior, .skipSnapshot)
        XCTAssertNil(hardener.receivedCustomRequest)

        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)
        XCTAssertEqual(hardener.receivedCustomRequest?.backup, .skipSnapshot)
    }

    func testStrictSelectionPassesThroughTheTypedGate() async {
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener)
        try? await Task.sleep(nanoseconds: 30_000_000)

        vm.selectParanoidPreset()
        await vm.requestApply()

        XCTAssertTrue(vm.strictGateRequested)
        XCTAssertNil(vm.pendingApply)

        vm.confirmStrictGate()
        XCTAssertFalse(vm.strictGateRequested)
        XCTAssertEqual(vm.pendingApply?.count, ModuleCatalog.paranoidSelection.count)
    }

    func testPreviewChainsIntoApplyNow() async {
        let hardener = StubHardener()
        hardener.stubbedChunks = [.stdout("OPSEK_MODULE enable_firewall OK\nOPSEK_APPLY_OK\n")]
        var initial = AppSettings.default
        initial.backupAskBeforeApply = false
        initial.backupDefaultBehavior = .skipSnapshot
        let store = InMemorySettingsStore(initial: initial)
        let vm = makeViewModel(hardener: hardener, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        vm.setSelection(["enable_firewall"])
        await vm.requestApply()
        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: true)

        XCTAssertEqual(hardener.receivedCustomRequest?.dryRun, true)
        XCTAssertNotNil(vm.holdApply)
        guard let result = vm.completionResult else {
            return XCTFail("Expected a completion result")
        }
        guard case .success = result.kind else {
            return XCTFail("Expected a successful preview result")
        }
        XCTAssertTrue(vm.appliedIDs.isEmpty, "A preview never marks modules applied")

        await vm.applyNow()

        XCTAssertEqual(hardener.receivedCustomRequest?.dryRun, false)
        XCTAssertNil(vm.holdApply)
        XCTAssertTrue(vm.appliedIDs.contains("enable_firewall"))
    }

    func testConfirmPendingApplyWithDontAskAgainPersistsPreference() async {
        let store = InMemorySettingsStore(initial: with(.default) { $0.backupAskBeforeApply = true })
        let backup = StubBackupService()
        let hardener = StubHardener()
        let vm = makeViewModel(hardener: hardener, backup: backup, store: store)
        try? await Task.sleep(nanoseconds: 30_000_000)

        await vm.requestApply()
        await vm.confirmPendingApply(behavior: .createSnapshot, dontAskAgain: true, dryRun: false)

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
        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)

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

        // Out-of-order selection: the apply call must reorder to catalog order.
        vm.setSelection([
            ModuleCatalog.all.last!.id,
            ModuleCatalog.all.first!.id
        ])
        await vm.requestApply()
        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)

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
        await vm.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)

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
