import XCTest
import Domain
@testable import Data

final class HardeningInvocationBuilderTests: XCTestCase {
    // MARK: - arguments(for:)

    func testRecommendedDefaultArgs() {
        let args = HardeningInvocationBuilder.arguments(
            for: HardeningRequest(profile: .recommended)
        )
        XCTAssertEqual(args, ["--yes"])
    }

    func testParanoidAddsFlag() {
        let args = HardeningInvocationBuilder.arguments(
            for: HardeningRequest(profile: .paranoid)
        )
        XCTAssertEqual(args, ["--yes", "--paranoid"])
    }

    func testLockdownToggleAdded() {
        let args = HardeningInvocationBuilder.arguments(
            for: HardeningRequest(profile: .recommended, lockdown: true)
        )
        XCTAssertEqual(args, ["--yes", "--lockdown"])
    }

    func testDryRunAdded() {
        let args = HardeningInvocationBuilder.arguments(
            for: HardeningRequest(profile: .paranoid, dryRun: true)
        )
        XCTAssertEqual(args, ["--yes", "--paranoid", "--dry-run"])
    }

    func testFullCombo() {
        let args = HardeningInvocationBuilder.arguments(
            for: HardeningRequest(profile: .paranoid, lockdown: true, dryRun: true)
        )
        XCTAssertEqual(args, ["--yes", "--paranoid", "--lockdown", "--dry-run"])
    }

    // MARK: - wrapper rendering

    func testSkipBackupWrapperIncludesMainScriptInvocation() {
        let wrapper = HardeningInvocationBuilder.renderSkipBackupWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/opt/ossec/macos"),
            arguments: ["--yes", "--paranoid"]
        )
        XCTAssertTrue(wrapper.contains("/opt/ossec/macos/main.sh"))
        XCTAssertTrue(wrapper.contains("--yes --paranoid"))
        XCTAssertTrue(wrapper.contains("backup_file() { :; }"))
        XCTAssertTrue(wrapper.contains("OSSEC_GUI_SKIP_BACKUP=1"))
        XCTAssertTrue(wrapper.hasPrefix("#!/usr/bin/env bash"))
        XCTAssertTrue(wrapper.contains("exec "))
    }

    func testSkipBackupWrapperQuotesPathsWithSpaces() {
        let wrapper = HardeningInvocationBuilder.renderSkipBackupWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/path with spaces/macos"),
            arguments: ["--yes"]
        )
        XCTAssertTrue(wrapper.contains("'/path with spaces/macos/main.sh'"))
    }

    // MARK: - Custom modules wrapper

    func testCustomWrapperSourcesUtilsAndInvokesEachSelectedFunction() {
        let wrapper = HardeningInvocationBuilder.renderCustomModulesWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/opt/ossec/macos"),
            request: CustomHardeningRequest(
                selectedFunctionIDs: ["enable_firewall", "enable_gatekeeper"],
                backup: .createSnapshot,
                dryRun: false
            )
        )
        XCTAssertTrue(wrapper.contains("source \"$SCRIPT_DIR/utils/common.sh\""))
        XCTAssertTrue(wrapper.contains("source \"$SCRIPT_DIR/utils/logging.sh\""))
        XCTAssertTrue(wrapper.contains("source \"$SCRIPT_DIR/utils/backup.sh\""))
        XCTAssertTrue(wrapper.contains("init_environment"))
        XCTAssertTrue(wrapper.contains("__opsec_run_one enable_firewall"))
        XCTAssertTrue(wrapper.contains("__opsec_run_one enable_gatekeeper"))
        // Snapshot enabled => the no-op block must not appear.
        XCTAssertFalse(wrapper.contains("backup_file() { :; }"))
    }

    func testCustomWrapperWithSkipBackupOverridesBackupFile() {
        let wrapper = HardeningInvocationBuilder.renderCustomModulesWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/opt/ossec/macos"),
            request: CustomHardeningRequest(
                selectedFunctionIDs: ["enable_firewall"],
                backup: .skipSnapshot,
                dryRun: false
            )
        )
        XCTAssertTrue(wrapper.contains("backup_file() { :; }"))
    }

    func testCustomWrapperRespectsDryRunFlag() {
        let dry = HardeningInvocationBuilder.renderCustomModulesWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/opt/ossec/macos"),
            request: CustomHardeningRequest(
                selectedFunctionIDs: ["enable_firewall"],
                backup: .createSnapshot,
                dryRun: true
            )
        )
        XCTAssertTrue(dry.contains("DRY_RUN=true"))

        let live = HardeningInvocationBuilder.renderCustomModulesWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/opt/ossec/macos"),
            request: CustomHardeningRequest(
                selectedFunctionIDs: ["enable_firewall"],
                backup: .createSnapshot,
                dryRun: false
            )
        )
        XCTAssertTrue(live.contains("DRY_RUN=false"))
    }

    func testCustomWrapperQuotesPathsWithSpaces() {
        let wrapper = HardeningInvocationBuilder.renderCustomModulesWrapper(
            scriptTreeRoot: URL(fileURLWithPath: "/path with spaces/macos"),
            request: CustomHardeningRequest(
                selectedFunctionIDs: ["enable_firewall"],
                backup: .createSnapshot,
                dryRun: false
            )
        )
        XCTAssertTrue(wrapper.contains("'/path with spaces/macos'"))
    }
}
