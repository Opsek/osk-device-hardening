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
}
