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

    // Race regression test (F3 / T-C5): a short-lived process that prints
    // a known number of lines then exits should never lose any of them.
    // Before the pipeQueue fence + terminationHandler tail drain, the last
    // 1-2 lines could land after `continuation.finish()` and silently
    // disappear. Running many short cycles in a row would surface the race
    // on at least one of them; with the fix all cycles deliver every line.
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
