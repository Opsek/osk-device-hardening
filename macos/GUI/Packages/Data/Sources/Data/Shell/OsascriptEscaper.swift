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
    /// explicitly export a complete PATH before the command runs. Without
    /// this, scripts crash mid-run with exit code 127 (command not found).
    static func buildAdminInvocation(shellCommand: String) -> (
        executable: URL,
        arguments: [String]
    ) {
        let exportedPath = "export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        let fullCommand = "\(exportedPath) && \(shellCommand)"
        let escaped = escape(fullCommand)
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
