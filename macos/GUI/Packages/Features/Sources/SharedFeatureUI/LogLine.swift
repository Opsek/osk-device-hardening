import Foundation
import SwiftUI
import DesignSystem

/// One classified line in a streaming log buffer. Identity is monotonic so
/// LazyVStack/ForEach can recycle rows reliably (the previous per-line
/// `UUID()` defeated row reuse and caused per-chunk recomputation).
public struct LogLine: Identifiable, Equatable, Sendable {
    public enum Kind: Sendable, Equatable {
        case success
        case warning
        case error
        case info
        case plain
    }

    public let id: UInt64
    public let text: String
    public let kind: Kind

    public init(id: UInt64, text: String, kind: Kind) {
        self.id = id
        self.text = text
        self.kind = kind
    }

    /// Maps the line kind to a brand color. Lives here so call sites stay
    /// decoupled from the design system rules.
    public var color: Color {
        switch kind {
        case .success: return OpsekColors.success
        case .warning: return OpsekColors.warning
        case .error:   return OpsekColors.danger
        case .info:    return OpsekColors.info
        case .plain:   return OpsekColors.textSecondary
        }
    }

    /// Classifies a raw line based on the `[SUCCESS]` / `[WARN]` / `[ERROR]`
    /// / `[INFO]` tags emitted by macos/utils/logging.sh.
    public static func classify(_ raw: String) -> Kind {
        let upper = raw.uppercased()
        // Precedence: when a line carries multiple tags, the most severe wins.
        // Error beats warning beats success so a failure is never masked by an
        // earlier success token on the same line.
        if upper.contains("[ERROR]") || upper.contains("[FAIL]") || upper.contains("[FAILED]") {
            return .error
        }
        if upper.contains("[WARNING]") || upper.contains("[WARN]") {
            return .warning
        }
        if upper.contains("[SUCCESS]") || upper.contains("[OK]") || upper.contains("[PASS]") {
            return .success
        }
        if upper.contains("[INFO]") {
            return .info
        }
        return .plain
    }
}
