import XCTest
@testable import SharedFeatureUI

final class LogBufferTests: XCTestCase {
    func testDiagnosticSummaryNeverCopiesFreeFormValues() {
        let result = OperationResult(
            kind: .failure, title: "secret", message: "secret",
            facts: [.init(id: 1, label: "Path", value: "/Users/secret")],
            failedSteps: ["secret"],
            log: [
                .init(id: 0, text: "OPSEK_MODULE enable_firewall FAILED", kind: .plain),
                .init(id: 1, text: "OPSEK_MODULE secret OK", kind: .plain),
                .init(id: 2, text: "OPSEK_MODULE enable_firewall secret", kind: .plain),
                .init(id: 3, text: "OPSEK_ROLLBACK_PARTIAL secret", kind: .warning),
                .init(id: 4, text: "Failed to write /Users/secret", kind: .error)
            ]
        )
        let report = DiagnosticSummary.render(result)
        XCTAssertTrue(report.contains("enable_firewall: FAILED"))
        XCTAssertTrue(report.contains("Restore: partial"))
        XCTAssertTrue(report.contains("Errors in log: 1"))
        XCTAssertFalse(report.contains("secret"))
    }

    func testAppendsCompleteLines() {
        let buffer = LogBuffer()
        XCTAssertTrue(buffer.appendChunk("line one\nline two\n"))
        XCTAssertEqual(buffer.lines.map(\.text), ["line one", "line two"])
    }

    func testAppleScriptCarriageReturnsSeparateModuleOutcomesFromMarkers() {
        let buffer = LogBuffer()
        let failed = "[WARNING] enable_firewall failed"
        let marker = "OPSEK_APPLY_FAILED failures=1"
        XCTAssertTrue(buffer.appendChunk(failed + "\r" + marker + "\rOPSEK_CHECKS_BEGIN\rOPSEK_CHECKS_END\n"))
        XCTAssertEqual(buffer.lines.map(\.text), [failed, marker, "OPSEK_CHECKS_BEGIN", "OPSEK_CHECKS_END"])
        XCTAssertEqual(buffer.completedFunctionCount, 1)
        XCTAssertFalse(buffer.finalize())
    }

    func testMixedLineEndingsAreIndependentOfChunkBoundaries() {
        let buffer = LogBuffer()
        XCTAssertTrue(buffer.appendChunk("one\r\ntwo\r"))
        XCTAssertEqual(buffer.lines.map(\.text), ["one", "two"])
        XCTAssertFalse(buffer.appendChunk(""))
        XCTAssertFalse(buffer.appendChunk("\n"))
        XCTAssertTrue(buffer.appendChunk("\nthree\rfour\nfive"))
        XCTAssertTrue(buffer.finalize())
        XCTAssertEqual(buffer.lines.map(\.text), ["one", "two", "", "three", "four", "five"])
    }

    func testResetForgetsTrailingCarriageReturn() {
        let buffer = LogBuffer()
        buffer.appendChunk("previous\r")
        buffer.reset()
        buffer.appendChunk("\nnew\r")
        XCTAssertEqual(buffer.lines.map(\.text), ["", "new"])
    }

    func testWithholdsPartialLineUntilNewlineArrives() {
        let buffer = LogBuffer()
        XCTAssertFalse(buffer.appendChunk("partial "))
        XCTAssertTrue(buffer.lines.isEmpty)

        XCTAssertFalse(buffer.appendChunk("still partial"))
        XCTAssertTrue(buffer.lines.isEmpty)

        XCTAssertTrue(buffer.appendChunk(" line\n"))
        XCTAssertEqual(buffer.lines.map(\.text), ["partial still partial line"])
    }

    func testFinalizeFlushesTrailingPartialLine() {
        let buffer = LogBuffer()
        buffer.appendChunk("tail without newline")
        XCTAssertTrue(buffer.lines.isEmpty)

        XCTAssertTrue(buffer.finalize())
        XCTAssertEqual(buffer.lines.map(\.text), ["tail without newline"])
        XCTAssertFalse(buffer.finalize(), "Second finalize after a clean flush is a no-op")
    }

    func testIdsAreMonotonicAcrossChunks() {
        let buffer = LogBuffer()
        buffer.appendChunk("a\nb\n")
        buffer.appendChunk("c\n")
        let ids = buffer.lines.map(\.id)
        XCTAssertEqual(ids, [0, 1, 2])
    }

    func testIdsKeepIncreasingAfterReset() {
        let buffer = LogBuffer()
        buffer.appendChunk("a\nb\n")
        buffer.reset()
        buffer.appendChunk("c\n")
        // IDs must not reset. Keeping them monotonic guards against
        // ForEach reusing a row from the previous run.
        XCTAssertEqual(buffer.lines.first?.id, 2)
    }

    func testCapsLinesAtMaxAndDropsOldestFirst() {
        let buffer = LogBuffer(maxLines: 3)
        for i in 0..<10 {
            buffer.appendChunk("line\(i)\n")
        }
        XCTAssertEqual(buffer.lines.map(\.text), ["line7", "line8", "line9"])
    }

    func testClassifiesByLogTag() {
        let buffer = LogBuffer()
        buffer.appendChunk("[INFO] starting\n[SUCCESS] done\n[WARNING] careful\n[ERROR] kaboom\nplain line\n")
        XCTAssertEqual(buffer.lines.map(\.kind), [.info, .success, .warning, .error, .plain])
    }

    func testResetClearsLinesAndPartial() {
        let buffer = LogBuffer()
        buffer.appendChunk("alpha\nbeta")
        buffer.reset()
        XCTAssertTrue(buffer.lines.isEmpty)
        // The "beta" partial must be discarded. finalize after reset is a no-op.
        XCTAssertFalse(buffer.finalize())
    }

    func testCompletedFunctionCountTracksTerminalLines() {
        let buffer = LogBuffer()
        buffer.appendChunk("info: Executing: enable_firewall\n")
        buffer.appendChunk("✓ enable_firewall completed\n")
        buffer.appendChunk("✗ enable_filevault failed\n")
        // "Command failed: <cmd>" ends with the command, not "failed", so it
        // must not be counted as a finished function.
        buffer.appendChunk("Command failed: defaults write x y\n")
        XCTAssertEqual(buffer.completedFunctionCount, 2)
    }

    func testCompletedFunctionCountResets() {
        let buffer = LogBuffer()
        buffer.appendChunk("✓ a completed\n")
        XCTAssertEqual(buffer.completedFunctionCount, 1)
        buffer.reset()
        XCTAssertEqual(buffer.completedFunctionCount, 0)
    }

    func testCompletedFunctionCountSurvivesTrim() {
        // The count is cumulative run progress, so trimming old lines from the
        // bounded buffer must not lower it.
        let buffer = LogBuffer(maxLines: 2)
        buffer.appendChunk("✓ a completed\n✓ b completed\n✓ c completed\n")
        XCTAssertEqual(buffer.completedFunctionCount, 3)
    }
}
