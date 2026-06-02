import Foundation

/// Derives a coarse progress value for a hardening run from its streamed log.
///
/// The hardening script prints exactly one terminal line per function it runs,
/// ending in "completed" or "failed" (for example "✓ enable_firewall
/// completed" or "✗ enable_firewall failed"). Counting those gives a reliable
/// "functions done" count without the script having to emit a percentage.
///
/// The per-command "Command failed: <cmd>" lines end with the command itself,
/// not the word "failed", so they are not miscounted as finished functions.
public enum HardeningProgress {
    public static func completedCount(in lines: [LogLine]) -> Int {
        lines.reduce(into: 0) { count, line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasSuffix(" completed") || trimmed.hasSuffix(" failed") {
                count += 1
            }
        }
    }

    /// Clamped fraction in 0...1, or nil when the total is unknown.
    public static func fraction(done: Int, total: Int) -> Double? {
        guard total > 0 else { return nil }
        return min(max(Double(done) / Double(total), 0), 1)
    }
}
