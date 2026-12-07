import Foundation

/// Where the elevated audit writes its live transcript.
///
/// The score never comes from this file. The final summary is parsed from the
/// elevated command's own stdout, which reaches the app through the osascript
/// pipe and cannot be swapped by another process of the same user. The file
/// only feeds the live rows while the run is in flight.
///
/// Root creates the directory inside the elevated command, under the sticky
/// `/private/tmp`. `mkdir` without `-p` fails when the path already exists,
/// so a directory planted by the user aborts the run instead of receiving the
/// transcript. The sticky bit stops the user from renaming or replacing
/// root's directory afterwards. `LogFileTailer` reads the transcript only
/// once the directory and the file are root-owned.
struct AuditTranscript {
    let directory: URL

    var file: URL { directory.appendingPathComponent("audit.log") }

    init(
        id: UUID = UUID(),
        base: URL = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
    ) {
        directory = base.appendingPathComponent("opsek-audit-\(id.uuidString)", isDirectory: true)
    }

    /// Shell command run as root. Creates the directory, tees the script
    /// output into it for the live view, removes it, and exits 0 so
    /// `do shell script` returns the output even when main.sh exits with the
    /// failing check count.
    func elevatedCommand(running scriptCommand: String) -> String {
        let dir = OsascriptEscaper.posixQuote(directory.path)
        let log = OsascriptEscaper.posixQuote(file.path)
        return "umask 022; /bin/mkdir -m 0755 \(dir) || exit 1; "
            + "\(scriptCommand) 2>&1 | /usr/bin/tee \(log); "
            + "/bin/rm -rf \(dir); exit 0"
    }

    /// `do shell script` turns LF into CR in the text it returns.
    static func normalizeLineEndings(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }
}
