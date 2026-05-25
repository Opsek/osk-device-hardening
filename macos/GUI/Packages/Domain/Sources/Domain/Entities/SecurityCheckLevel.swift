import Foundation

/// Severity of a single check parsed from `main.sh --checks` output.
/// Maps 1:1 to the human-readable tags emitted by macos/utils/logging.sh.
public enum SecurityCheckLevel: String, Sendable, Codable, CaseIterable, Identifiable {
    case success    // [SUCCESS]. check passed
    case warning    // [WARNING]. degraded but not failing
    case error      // [ERROR]  . failed; remediation needed
    case info       // [INFO]   . neutral, not counted toward the score

    public var id: String { rawValue }
}
