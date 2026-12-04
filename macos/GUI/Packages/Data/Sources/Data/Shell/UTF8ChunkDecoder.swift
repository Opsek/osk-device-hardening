import Foundation

/// Turns pipe reads into text without losing characters.
///
/// A read can end in the middle of a multibyte UTF-8 character (every audit
/// row prints a ✓ or ✗). Decoding each read on its own then fails, and the
/// whole read used to be dropped. The decoder keeps an unfinished character's
/// bytes for the next read, and decodes anything invalid as U+FFFD instead of
/// discarding it.
///
/// Not thread safe: callers serialise access (the stream's pipe queue).
final class UTF8ChunkDecoder {
    private var pending = Data()

    /// Text for every complete character received so far.
    func decode(_ chunk: Data) -> String {
        pending.append(chunk)
        let bytes = [UInt8](pending)
        let complete = Self.completeLength(bytes)
        pending = Data(bytes[complete...])
        return String(decoding: bytes[..<complete], as: UTF8.self)
    }

    /// Whatever is still held back, for the end of the stream.
    func flush() -> String {
        defer { pending = Data() }
        return String(decoding: pending, as: UTF8.self)
    }

    /// Length of `bytes` without an unfinished character at its end.
    static func completeLength(_ bytes: [UInt8]) -> Int {
        guard !bytes.isEmpty else { return 0 }
        // A UTF-8 character is at most 4 bytes, so only the last 3 can be
        // the start of an unfinished one.
        for back in 1...min(3, bytes.count) {
            let byte = bytes[bytes.count - back]
            if byte & 0xC0 == 0x80 {
                continue  // continuation byte: keep looking for the lead byte
            }
            let length = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
            return back < length ? bytes.count - back : bytes.count
        }
        return bytes.count
    }
}
