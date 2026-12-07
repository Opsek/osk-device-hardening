import Foundation
import Core
import Domain

/// Incrementally reads a growing log file and parses complete lines into
/// check rows. Used by the streaming audit, whose elevated process tees its
/// output into a root-owned transcript (the elevation wrapper buffers stdout,
/// so the file is the only live view of the script's progress).
///
/// The file is trusted only when its directory is owned by `ownerUID` and
/// writable by that owner alone, and the opened file is owned by `ownerUID`
/// too. The handle then stays open for the whole run, so later reads keep
/// following that file even if the path is removed and recreated.
///
/// Not thread-safe by itself. The audit stream drives it from one task.
final class LogFileTailer {
    private let url: URL
    private let ownerUID: uid_t
    private var handle: FileHandle?
    private var lineBuffer = ""

    init(url: URL, ownerUID: uid_t = 0) {
        self.url = url
        self.ownerUID = ownerUID
    }

    deinit {
        try? handle?.close()
    }

    /// Reads whatever the script appended since the last call and returns
    /// the rows parsed from newly completed lines. A missing or untrusted
    /// file (process not started yet, prompt cancelled, or a path planted by
    /// someone else) reads as no news.
    func drainNewRows() -> [SecurityCheckResult] {
        guard let handle = openTrustedHandle(),
              let data = try? handle.readToEnd(), !data.isEmpty else { return [] }

        // Lossy decoding keeps partial UTF-8 sequences from stalling the
        // tail. The final summary is parsed from the process output instead.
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

    private func openTrustedHandle() -> FileHandle? {
        if let handle { return handle }
        guard Self.isLockedDirectory(url.deletingLastPathComponent().path, ownerUID: ownerUID),
              let opened = try? FileHandle(forReadingFrom: url) else { return nil }
        var info = stat()
        guard fstat(opened.fileDescriptor, &info) == 0,
              info.st_uid == ownerUID,
              (info.st_mode & S_IFMT) == S_IFREG else {
            try? opened.close()
            return nil
        }
        handle = opened
        return opened
    }

    /// True when `path` is a real directory (not a symlink) owned by
    /// `ownerUID` and not writable by group or others.
    static func isLockedDirectory(_ path: String, ownerUID: uid_t) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFDIR else { return false }
        return info.st_uid == ownerUID && (info.st_mode & 0o022) == 0
    }
}
