import XCTest
@testable import Data

final class UTF8ChunkDecoderTests: XCTestCase {
    private let text = "✓ ok ✗ é 😀\n"

    func testEverySplitPointKeepsTheText() {
        let bytes = Array(text.utf8)
        for cut in 0...bytes.count {
            let decoder = UTF8ChunkDecoder()
            let out = decoder.decode(Data(bytes[..<cut])) + decoder.decode(Data(bytes[cut...])) + decoder.flush()
            XCTAssertEqual(out, text, "split at byte \(cut)")
        }
    }

    func testByteByByteKeepsTheText() {
        let decoder = UTF8ChunkDecoder()
        var out = ""
        for byte in text.utf8 {
            out += decoder.decode(Data([byte]))
        }
        XCTAssertEqual(out + decoder.flush(), text)
    }

    func testUnfinishedCharacterWaitsForTheNextRead() {
        let decoder = UTF8ChunkDecoder()
        XCTAssertEqual(decoder.decode(Data([0xE2])), "")
        XCTAssertEqual(decoder.decode(Data([0x9C, 0x93])), "✓")
    }

    func testInvalidBytesAreReplacedNotDropped() {
        let decoder = UTF8ChunkDecoder()
        XCTAssertEqual(decoder.decode(Data([0x61, 0xFF, 0x62])) + decoder.flush(), "a\u{FFFD}b")
    }
}
