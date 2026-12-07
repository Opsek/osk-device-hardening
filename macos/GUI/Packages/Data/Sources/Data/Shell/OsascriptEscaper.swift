import Foundation

/// Escapes a shell command string so it can be safely embedded inside an
/// AppleScript `do shell script "..."` literal. AppleScript string literals
/// use `"` as delimiter and `\` as escape character, identical to the C
/// convention, so only backslash and double-quote need escaping.
///
/// The output is the *inner* content of the AppleScript string. Callers
/// wrap it in `"..."` themselves.
enum OsascriptEscaper {
    static func escape(_ raw: String) -> String {
        var result = ""
        result.reserveCapacity(raw.count)
        for ch in raw {
            switch ch {
            case "\\": result.append("\\\\")
            case "\"": result.append("\\\"")
            default: result.append(ch)
            }
        }
        return result
    }

    /// The only PATH elevated commands see: system directories, nothing a
    /// user can write. `/usr/local/bin` is left out. It is user writable on
    /// Intel Macs with Homebrew, and no hardening command lives there.
    static let elevatedPath = "/usr/bin:/bin:/usr/sbin:/sbin"

    /// Program and arguments in front of every elevated command: an empty
    /// environment holding only the pinned PATH, then `/bin/sh -c`. Shared
    /// with the test that runs it, so the test exercises this exact prefix.
    static let cleanEnvironmentPrefix = ["/usr/bin/env", "-i", "PATH=\(elevatedPath)", "/bin/sh", "-c"]

    /// Builds the full `osascript -e 'do shell script "<escaped>" with administrator privileges'`
    /// argv suitable for handing to `/usr/bin/osascript`.
    ///
    /// `do shell script` hands the root shell the environment of the process
    /// that ran osascript, so without care the user's whole session would
    /// cross into root: `BASH_ENV` (sourced by every bash the command starts),
    /// `TMPDIR`, `PATH` and anything set with `launchctl setenv`. The command
    /// therefore runs under `/usr/bin/env -i`, which starts from an empty
    /// environment holding only the pinned `PATH`. Nothing else crosses: an
    /// elevated command that needs a variable exports it itself.
    ///
    /// `/usr/bin/env -i PATH=... /bin/sh -c <posix-quoted-command>` also keeps
    /// the command in a single argument. The env and sh argv is fixed at build
    /// time. `shellCommand` is posix-quoted into one argument that `sh -c`
    /// parses on its own, so adversarial tokens stay inside it and cannot
    /// influence the outer invocation.
    static func buildAdminInvocation(shellCommand: String) -> (
        executable: URL,
        arguments: [String]
    ) {
        let envWrapped = (cleanEnvironmentPrefix + [posixQuote(shellCommand)]).joined(separator: " ")
        let escaped = escape(envWrapped)
        let script = "do shell script \"\(escaped)\" with administrator privileges"
        return (
            executable: URL(fileURLWithPath: "/usr/bin/osascript"),
            arguments: ["-e", script]
        )
    }

    /// Quotes a single argv element for inclusion in a POSIX shell command
    /// line. An empty string becomes `''`. A string made only of letters,
    /// digits and `_-./` comes back unquoted. Anything else is wrapped in
    /// single quotes, with embedded single quotes escaped.
    static func posixQuote(_ raw: String) -> String {
        if raw.isEmpty { return "''" }
        if raw.allSatisfy({ $0.isLetter || $0.isNumber || "_-./".contains($0) }) {
            return raw
        }
        return "'" + raw.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Assembles a full POSIX shell command line from executable + args.
    /// Used as the inner payload of `do shell script`.
    static func joinShellCommand(executable: URL, arguments: [String]) -> String {
        var parts: [String] = [posixQuote(executable.path)]
        parts.append(contentsOf: arguments.map(posixQuote))
        return parts.joined(separator: " ")
    }
}
