import Foundation

/// Escapes a shell command string so it can be safely embedded inside an
/// AppleScript `do shell script "..."` literal. AppleScript string literals
/// use `"` as delimiter and `\` as escape character, identical to the C
/// convention, so we only need to escape backslash and double-quote.
///
/// The output is the *inner* content of the AppleScript string — callers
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

    /// Builds the full `osascript -e 'do shell script "<escaped>" with administrator privileges'`
    /// argv suitable for handing to `/usr/bin/osascript`.
    ///
    /// `do shell script` inherits a very minimal PATH (essentially `/usr/bin:/bin`).
    /// macOS hardening commands like `defaults`, `spctl`, `socketfilterfw` live
    /// across `/usr/bin`, `/usr/sbin` and sometimes `/usr/local/bin`, so we
    /// need a fuller PATH at runtime.
    ///
    /// **Why `/usr/bin/env PATH=... /bin/sh -c <posix-quoted-command>` instead
    /// of `export PATH && <command>`**:
    /// the `&&` form concatenates the user-controlled `shellCommand` into the
    /// outer shell string, so any future code that lets an untrusted value
    /// reach this function would expose the entire command line to shell
    /// metacharacter interpretation. With `/usr/bin/env ... /bin/sh -c`, the
    /// PATH/`/bin/sh` argv is fixed at build time and `shellCommand` is
    /// posix-quoted into a single argument that `sh -c` parses on its own —
    /// adversarial tokens stay inside that argument and cannot influence the
    /// outer invocation.
    static func buildAdminInvocation(shellCommand: String) -> (
        executable: URL,
        arguments: [String]
    ) {
        let envWrapped = "/usr/bin/env PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin /bin/sh -c \(posixQuote(shellCommand))"
        let escaped = escape(envWrapped)
        let script = "do shell script \"\(escaped)\" with administrator privileges"
        return (
            executable: URL(fileURLWithPath: "/usr/bin/osascript"),
            arguments: ["-e", script]
        )
    }

    /// Quotes a single argv element for inclusion in a POSIX shell command
    /// line. Wraps in single quotes and escapes embedded single quotes.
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
