import Foundation
import Core
import Domain

/// Incrementally reads a growing log file and parses complete lines into
/// check rows. Used by the streaming audit, whose elevated process writes
/// into a temp file (the elevation wrapper buffers stdout, so the file is
/// the only live view of the script's progress).
///
/// Not thread-safe by itself; the audit stream drives it from one task.
final class LogFileTailer {
    private let url: URL
    private var offset: UInt64 = 0
    private var lineBuffer = ""

    init(url: URL) {
        self.url = url
    }

    /// Reads whatever the script appended since the last call and returns
    /// the rows parsed from newly completed lines. Missing file (process
    /// not started yet, or prompt cancelled) reads as no news.
    func drainNewRows() -> [SecurityCheckResult] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: offset)) != nil,
              let data = try? handle.readToEnd(), !data.isEmpty else { return [] }
        offset += UInt64(data.count)

        // Lossy decoding keeps partial UTF-8 sequences from stalling the
        // tail; the final authoritative parse re-reads the whole file.
        lineBuffer += String(decoding: data, as: UTF8.self)

        var rows: [SecurityCheckResult] = []
        while let newline = lineBuffer.firstIndex(of: "\n") {
            let line = String(lineBuffer[..<newline])
            lineBuffer = String(lineBuffer[lineBuffer.index(after: newline)...])
            if let row = ChecksOutputParser.parseLine(ANSIStripper.strip(line)) {
                rows.append(row)
            }
        }
        return rows
    }
}
