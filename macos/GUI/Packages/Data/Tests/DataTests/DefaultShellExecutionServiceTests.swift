import XCTest
import Domain
@testable import Data

final class DefaultShellExecutionServiceTests: XCTestCase {
    private var service: DefaultShellExecutionService!

    override func setUp() {
        super.setUp()
        service = DefaultShellExecutionService()
    }

    func testRunEchoReturnsStdoutAndZeroExit() async throws {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/echo"),
            arguments: ["hello"]
        )
        let result = try await service.run(invocation)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdout, "hello\n")
        XCTAssertEqual(result.stderr, "")
    }

    func testRunFalseReturnsNonZeroExitWithoutThrowing() async throws {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/usr/bin/false")
        )
        let result = try await service.run(invocation)
        XCTAssertEqual(result.exitCode, 1)
    }

    func testRunMissingExecutableThrowsScriptNotFound() async {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/nonexistent/binary")
        )
        do {
            _ = try await service.run(invocation)
            XCTFail("Expected scriptNotFound error")
        } catch ShellExecutionError.scriptNotFound(let url) {
            XCTAssertEqual(url.path, "/nonexistent/binary")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testStreamEmitsChunksInOrder() async throws {
        // printf without trailing newline so we see three discrete emissions
        // produced by readabilityHandler. Some chunks may coalesce but the
        // assembled content must remain in order.
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "printf one; printf two; printf three"]
        )

        var assembled = ""
        for try await chunk in service.stream(invocation) {
            switch chunk {
            case .stdout(let text):
                assembled.append(text)
            case .stderr:
                continue
            }
        }
        XCTAssertEqual(assembled, "onetwothree")
    }

    func testStreamMissingExecutableFinishesWithError() async {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/nonexistent/binary")
        )
        do {
            for try await _ in service.stream(invocation) {
                XCTFail("Should not emit chunks for missing executable")
            }
            XCTFail("Stream should have thrown")
        } catch ShellExecutionError.scriptNotFound {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // Race regression test: a short-lived process that prints a known number
    // of lines then exits must never lose any of them. The last line or two
    // can race the termination handler and land after `continuation.finish()`;
    // running many short cycles in a row surfaces the race if it regresses.
    func testStreamShortRunDoesNotTruncateTail() async throws {
        let expectedLineCount = 50
        let cycles = 20
        let script = (1...expectedLineCount).map { "echo line\($0)" }.joined(separator: "; ")

        for _ in 0..<cycles {
            let invocation = ScriptInvocation(
                executable: URL(fileURLWithPath: "/bin/sh"),
                arguments: ["-c", script]
            )
            var assembled = ""
            for try await chunk in service.stream(invocation) {
                if case .stdout(let text) = chunk {
                    assembled.append(text)
                }
            }
            let received = assembled
                .split(separator: "\n", omittingEmptySubsequences: true)
                .count
            XCTAssertEqual(
                received,
                expectedLineCount,
                "Expected every line in this cycle; got \(received). Output:\n\(assembled)"
            )
        }
    }
}

final class DefaultShellExecutionServiceInstallTests: XCTestCase {
    private func makeSourceTree() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("opsek-src-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try "#!/bin/bash\n".write(to: root.appendingPathComponent("main.sh"), atomically: true, encoding: .utf8)
        return root
    }

    func testElevatedRunFromInstalledTreeInstallsFirstAndDropsWorkingDirectory() throws {
        let source = try makeSourceTree()
        defer { try? FileManager.default.removeItem(at: source) }
        let install = ScriptTreeInstall(sourceRoot: source)
        let service = DefaultShellExecutionService(scriptTree: install)
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/Library/Opsek/macos/main.sh"),
            arguments: ["--checks-only", "--yes"],
            workingDirectory: URL(fileURLWithPath: "/Library/Opsek/macos"),
            elevated: true
        )

        let effective = try service.effectiveProcess(for: invocation)

        XCTAssertEqual(effective.executable.path, "/usr/bin/osascript")
        XCTAssertNil(effective.workingDirectory, "the installed directory may not exist before the install step")
        let script = effective.arguments.last ?? ""
        XCTAssertTrue(script.contains("/bin/mv"), "install step missing: \(script)")
        XCTAssertTrue(script.contains("cd /Library/Opsek/macos"))
        XCTAssertTrue(script.contains("/Library/Opsek/macos/main.sh --checks-only --yes"))
    }

    func testElevatedRunWithoutSourceTreeThrowsScriptNotFound() {
        let missing = URL(fileURLWithPath: "/nonexistent/opsek-src")
        let service = DefaultShellExecutionService(scriptTree: ScriptTreeInstall(sourceRoot: missing))
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/Library/Opsek/macos/main.sh"),
            elevated: true
        )
        XCTAssertThrowsError(try service.effectiveProcess(for: invocation)) { error in
            guard case ShellExecutionError.scriptNotFound(let url) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(url.path, "/nonexistent/opsek-src/main.sh")
        }
    }

    func testElevatedRunOutsideTheTreeIsUnchanged() throws {
        let service = DefaultShellExecutionService(scriptTree: ScriptTreeInstall(sourceRoot: URL(fileURLWithPath: "/tmp")))
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/rm"),
            arguments: ["-rf", "/var/backups/macos_hardening/backup_20260101_010101"],
            elevated: true
        )
        let effective = try service.effectiveProcess(for: invocation)
        let script = effective.arguments.last ?? ""
        XCTAssertFalse(script.contains("/bin/mv"), "no install step for commands that do not use the tree")
    }

    func testUnelevatedRunIsNeverWrapped() throws {
        let service = DefaultShellExecutionService(scriptTree: ScriptTreeInstall(sourceRoot: URL(fileURLWithPath: "/tmp")))
        let invocation = ScriptInvocation(executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["hi"])
        let effective = try service.effectiveProcess(for: invocation)
        XCTAssertEqual(effective.executable.path, "/bin/echo")
        XCTAssertEqual(effective.arguments, ["hi"])
    }
}

final class ScriptLocatorElevatedTests: XCTestCase {
    func testElevatedMainScriptIsInstalledCopyWhenSourceExists() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("opsek-loc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "#!/bin/bash\n".write(to: root.appendingPathComponent("main.sh"), atomically: true, encoding: .utf8)
        let locator = ScriptLocator(bundleURL: nil, debugFallbackURL: root)

        XCTAssertEqual(locator.locateMainScript()?.path, root.appendingPathComponent("main.sh").path)
        XCTAssertEqual(locator.locateElevatedMainScript()?.path, "/Library/Opsek/macos/main.sh")
    }

    func testElevatedMainScriptIsNilWithoutSourceTree() {
        let locator = ScriptLocator(bundleURL: nil, debugFallbackURL: nil)
        XCTAssertNil(locator.locateElevatedMainScript())
    }
}

final class DefaultShellExecutionServiceEnvironmentTests: XCTestCase {
    func testElevatedProcessGetsOnlyPinnedPath() throws {
        let service = DefaultShellExecutionService(scriptTree: nil)
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/usr/bin/true"),
            elevated: true
        )
        let effective = try service.effectiveProcess(for: invocation)
        XCTAssertEqual(effective.environment, ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"])
        XCTAssertTrue(effective.arguments[1].contains("/usr/bin/env -i "))
    }

    func testElevatedProcessNeverCarriesCallerVariables() throws {
        let service = DefaultShellExecutionService(scriptTree: nil)
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/usr/bin/true"),
            environment: ["BASH_ENV": "/tmp/x.sh"],
            elevated: true
        )
        let effective = try service.effectiveProcess(for: invocation)
        XCTAssertEqual(effective.environment, ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"])
        XCTAssertFalse(effective.arguments[1].contains("BASH_ENV"))
    }

    func testUnelevatedProcessEnvironmentIsUnchanged() throws {
        let service = DefaultShellExecutionService(scriptTree: nil)
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/usr/bin/true"),
            environment: ["FOO": "bar"]
        )
        let effective = try service.effectiveProcess(for: invocation)
        XCTAssertEqual(effective.environment, ["FOO": "bar"])
    }
}
