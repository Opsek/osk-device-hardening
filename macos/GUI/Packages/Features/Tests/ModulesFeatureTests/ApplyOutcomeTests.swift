import XCTest
import Domain
import DomainTesting
@testable import ModulesFeature

@MainActor
final class ApplyOutcomeTests: XCTestCase {
    private func run(_ ids: Set<String>, _ stdout: String, stderr: String = "") async -> ModulesViewModel {
        let stub = StubHardener()
        stub.stubbedChunks = [.stdout(stdout), .stderr(stderr)]
        let model = ModulesViewModel(
            applyCustom: ApplyCustomModulesUseCase(hardener: stub),
            backupService: StubBackupService(), settingsStore: InMemorySettingsStore()
        )
        model.setSelection(ids)
        await model.requestApply()
        await model.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)
        return model
    }

    func testOnlyConfirmsTheActualSnapshotInTheListing() async {
        let path = "/var/backups/macos_hardening/backup_20261218_120015"
        let url = URL(fileURLWithPath: path)
        let marker = "OPSEK_SNAPSHOT " + path
        for line in [marker, "", marker + "\r" + marker, marker + "_missing"] {
            let backup = StubBackupService()
            backup.stubbedSnapshots = [Snapshot(id: url, timestamp: .distantPast, fileCount: 1,
                totalSizeBytes: 512, rollbackScriptPath: url.appendingPathComponent("rollback_hardening_20261218_120015.sh"))]
            let stub = StubHardener()
            stub.stubbedChunks = [.stdout("OPSEK_MODULE enable_firewall OK\r\(line)\rOPSEK_APPLY_OK"), .stderr(marker)]
            let model = ModulesViewModel(applyCustom: ApplyCustomModulesUseCase(hardener: stub),
                backupService: backup, settingsStore: InMemorySettingsStore())
            model.setSelection(["enable_firewall"])
            await model.requestApply()
            await model.confirmPendingApply(behavior: .createSnapshot, dontAskAgain: false, dryRun: false)
            XCTAssertEqual(model.lastSnapshotPath, line == marker ? path : nil)
            if line != marker {
                XCTAssertEqual(model.completionResult?.kind, .warning)
            }
        }
    }

    func testPartialRunLeavesOnlyFailuresPending() async {
        let model = await run(["enable_firewall", "enable_gatekeeper"], """
        OPSEK_MODULE enable_firewall FAILED
        OPSEK_MODULE enable_gatekeeper OK
        OPSEK_APPLY_FAILED failures=1
        """)
        XCTAssertEqual(model.appliedIDs, ["enable_gatekeeper"])
        XCTAssertEqual(model.lastApplyCount, 1)
        XCTAssertEqual(model.selectionCount, 1)
        XCTAssertEqual(model.completionResult?.kind, .warning)
        XCTAssertEqual(model.completionResult?.failedSteps, [ModuleCatalog.module(with: "enable_firewall")!.localizedName])
        await model.requestApply()
        XCTAssertEqual(model.pendingApply?.count, 1)
    }

    func testMissingInconsistentOrStderrOnlyConfirmationIsNotSuccess() async {
        let valid = "OPSEK_MODULE enable_firewall OK\nOPSEK_APPLY_OK"
        for stdout in ["", "OPSEK_APPLY_OK", "OPSEK_MODULE enable_firewall OK",
                       valid + "\nOPSEK_APPLY_FAILED failures=1",
                       "OPSEK_MODULE enable_firewall FAILED\nOPSEK_APPLY_OK"] {
            let model = await run(["enable_firewall"], stdout, stderr: valid)
            XCTAssertTrue(model.appliedIDs.isEmpty)
            XCTAssertTrue(model.hasSelection)
            XCTAssertNotNil(model.applyError)
        }
    }

    func testManualFileVaultIsNotApplied() async {
        let model = await run(["enable_filevault"], "OPSEK_MODULE enable_filevault MANUAL\rOPSEK_APPLY_OK")
        XCTAssertTrue(model.appliedIDs.isEmpty)
        XCTAssertEqual(model.lastApplyCount, 0)
        XCTAssertEqual(model.completionResult?.kind, .warning)
        XCTAssertEqual(model.completionResult?.failedSteps.count, 1)
        XCTAssertEqual(model.applyDone, 1)
    }

    func testPresetCountsOnlyRunnableModules() async {
        let extras = Set(ModuleCatalog.paranoidSelection.subtracting(ModuleCatalog.recommendedSelection).sorted().prefix(5))
        let lines = extras.map { "OPSEK_MODULE \($0) OK" } + ["OPSEK_APPLY_OK"]
        let model = await run(extras, lines.joined(separator: "\r"))
        XCTAssertEqual(model.appliedIDs, extras)
        model.selectRecommendedPreset()
        await model.requestApply()
        XCTAssertEqual(model.selectionCount, ModuleCatalog.recommendedSelection.count)
        XCTAssertEqual(model.selectionCount, model.pendingApply?.count)
        XCTAssertEqual(ModuleGroup.allCases.map { model.selectionCount(in: $0) }.reduce(0,+), model.selectionCount)
        model.resetSelection()
        XCTAssertEqual(model.selectionCount, 0)
    }

    func testKeyboardSummaryDescribesChanges() {
        let summary = ModuleCatalog.module(with: "secure_keyboard_settings")!.summary.lowercased()
        for term in ["repeat", "navigation", "correction", "capitalization", "substitutions"] {
            XCTAssertTrue(summary.contains(term))
        }
    }

    func testRescanCannotAddModulesDuringConfirmationOrPreview() async {
        for preview in [false, true] {
            let stub = StubHardener()
            stub.stubbedChunks = [.stdout("OPSEK_MODULE enable_firewall OK\nOPSEK_APPLY_OK")]
            let model = ModulesViewModel(applyCustom: ApplyCustomModulesUseCase(hardener: stub),
                backupService: StubBackupService(), settingsStore: InMemorySettingsStore())
            model.setSelection(["enable_firewall"])
            await model.requestApply()
            if preview {
                await model.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: true)
                XCTAssertNotNil(model.holdApply)
                stub.receivedCustomRequest = nil
            }
            model.setSelection(["enable_gatekeeper"])
            if preview {
                await model.applyNow()
            } else {
                await model.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)
            }
            XCTAssertNil(stub.receivedCustomRequest)
        }
    }

    func testFailureInPostApplyScanOverridesModuleSuccess() async {
        let stub = StubHardener()
        stub.stubbedChunks = [.stdout("OPSEK_MODULE enable_firewall OK\nOPSEK_APPLY_OK")]
        let model = ModulesViewModel(applyCustom: ApplyCustomModulesUseCase(hardener: stub),
            backupService: StubBackupService(), settingsStore: InMemorySettingsStore(),
            failedChecks: { _ in ["enable_firewall"] })
        model.setSelection(["enable_firewall"])
        await model.requestApply()
        await model.confirmPendingApply(behavior: .skipSnapshot, dontAskAgain: false, dryRun: false)
        XCTAssertEqual(model.completionResult?.kind, .warning)
        XCTAssertTrue(model.appliedIDs.isEmpty)
        XCTAssertTrue(model.hasSelection)
    }
}
