import Foundation
import Domain

/// Parses the stdout of `main.sh --checks` into `SecurityCheckResult` rows.
///
/// Expected line shape (from macos/utils/logging.sh):
///   `[2026-05-24 01:23:45] [SUCCESS] ✓ CIS 2.6.1 - FileVault is enabled`
///   `[2026-05-24 01:23:45] [WARNING] ⚠ Bluetooth advertising still on`
///   `[2026-05-24 01:23:45] [ERROR] ✗ Gatekeeper disabled`
///
/// ANSI color escape sequences (CSI ... m) are stripped before parsing so the
/// matcher works on raw terminal output. Lines that don't match the expected
/// shape are dropped silently, since the script also emits banners, blanks and
/// trailing summaries that we don't want to count.
public enum ChecksOutputParser {
    public static func parse(_ raw: String) -> SecurityAuditSummary {
        let cleaned = stripANSI(raw)
        let lines = cleaned.split(whereSeparator: { $0.isNewline })

        var results: [SecurityCheckResult] = []
        for line in lines {
            if let parsed = parseLine(String(line)) {
                results.append(parsed)
            }
        }
        return SecurityAuditSummary(results: results)
    }

    // MARK: - Helpers

    /// Removes ANSI CSI escape sequences like `\u{1B}[0;31m` and `\u{1B}[0m`.
    static func stripANSI(_ raw: String) -> String {
        var output = ""
        output.reserveCapacity(raw.count)
        var iterator = raw.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            if scalar == UnicodeScalar(0x1B), let next = iterator.next(), next == "[" {
                // Skip until a final byte in 0x40...0x7E (CSI terminator)
                while let final = iterator.next() {
                    if final.value >= 0x40 && final.value <= 0x7E {
                        break
                    }
                }
            } else {
                output.unicodeScalars.append(scalar)
            }
        }
        return output
    }

    /// Returns nil if `line` does not match the expected shape. Public so the
    /// streaming audit can parse rows incrementally as the script prints them.
    public static func parseLine(_ line: String) -> SecurityCheckResult? {
        var remainder = Substring(line).drop(while: { $0.isWhitespace })
        guard !remainder.isEmpty else { return nil }

        // Optional checkmark/cross emojis that some scripts prepend before
        // the bracketed prefix.
        if let leading = remainder.first, !["[", " ", "\t"].contains(leading) {
            // Only consume non-bracket leaders if a '[' follows shortly.
            if let bracket = remainder.firstIndex(of: "["), bracket < remainder.index(remainder.startIndex, offsetBy: 4, limitedBy: remainder.endIndex) ?? remainder.endIndex {
                remainder = remainder[bracket...]
            } else {
                return nil
            }
        }

        // Expect: [TIMESTAMP] [LEVEL] message
        guard remainder.first == "[",
              let endTs = remainder.firstIndex(of: "]") else { return nil }
        let timestampString = String(remainder[remainder.index(after: remainder.startIndex)..<endTs])

        remainder = remainder[remainder.index(after: endTs)...]
            .drop(while: { $0.isWhitespace })

        guard remainder.first == "[",
              let endLevel = remainder.firstIndex(of: "]") else { return nil }
        let levelString = String(remainder[remainder.index(after: remainder.startIndex)..<endLevel])
        guard let level = mapLevel(levelString) else { return nil }

        remainder = remainder[remainder.index(after: endLevel)...]
            .drop(while: { $0.isWhitespace })
        // Strip leading status glyphs that the script prepends: ✓ ⚠ ✗
        if let first = remainder.first, ["✓", "✗", "⚠", "•"].contains(first) {
            remainder = remainder.dropFirst().drop(while: { $0.isWhitespace })
        }

        let message = String(remainder).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return nil }

        return SecurityCheckResult(
            level: level,
            message: message,
            timestamp: timestampFormatter.date(from: timestampString),
            criticality: CheckCriticalityCatalog.criticality(for: message),
            category: CheckCategoryCatalog.category(for: message)
        )
    }

    static func mapLevel(_ raw: String) -> SecurityCheckLevel? {
        switch raw.uppercased() {
        case "SUCCESS", "OK", "PASS": return .success
        case "WARNING", "WARN": return .warning
        case "ERROR", "FAIL", "FAILED": return .error
        case "INFO": return .info
        default: return nil
        }
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}
