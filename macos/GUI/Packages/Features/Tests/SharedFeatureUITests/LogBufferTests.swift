import XCTest
@testable import SharedFeatureUI

final class LogBufferTests: XCTestCase {
    func testAppendsCompleteLines() {
        let buffer = LogBuffer()
        XCTAssertTrue(buffer.appendChunk("line one\nline two\n"))
        XCTAssertEqual(buffer.lines.map(\.text), ["line one", "line two"])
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
        // IDs must NOT reset — keeping them monotonic guards against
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
        // The "beta" partial must be discarded — finalize after reset is a no-op.
        XCTAssertFalse(buffer.finalize())
    }
}
