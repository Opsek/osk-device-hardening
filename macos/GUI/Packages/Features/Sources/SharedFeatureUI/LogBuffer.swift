import Foundation
import Core

/// Streaming buffer that converts ANSI-stripped shell output into a
/// bounded `[LogLine]` array suitable for SwiftUI display.
///
/// Behaviour:
///   - `appendChunk(_:)` accepts arbitrary text chunks emitted by the
///     hardening shell stream. The buffer splits them on `\n`, classifies
///     each complete line, and keeps any trailing partial line until the
///     next chunk completes it.
///   - `lines` returns the currently flushed lines, capped at `maxLines`.
///     Older lines are dropped first when the cap is reached.
///   - `reset()` clears the buffer between runs.
///
/// Designed to fix the F1/F2/F4 issues in the review: instead of
/// `applyLog: String` rebuilding the whole log on every chunk
/// (O(N²) string growth + view re-eval), feature ViewModels keep an
/// owned LogBuffer that grows in O(1) amortised and feeds LiveLogView
/// stable identifiers so LazyVStack reuse works.
public final class LogBuffer {
    public static let defaultMaxLines = 5_000

    /// Slack margin the buffer is allowed to grow past `maxLines` before a
    /// batched trim runs. Keeps the common append path off the O(n) trim.
    private static let trimSlack = 512

    private var flushed: [LogLine] = []
    private var partial: String = ""
    private var nextID: UInt64 = 0
    private let maxLines: Int

    /// Cumulative count of hardening functions that have reported a terminal
    /// "completed"/"failed" line this run. Tracked as lines are appended so
    /// progress never rescans the whole buffer per chunk. Not decremented when
    /// old lines are trimmed: it is run progress, not a visible-line count.
    public private(set) var completedFunctionCount: Int = 0

    public init(maxLines: Int = LogBuffer.defaultMaxLines) {
        self.maxLines = max(1, maxLines)
    }

    /// Read-only snapshot of the currently flushed lines, capped at
    /// `maxLines` (oldest dropped first). Callers should publish this to
    /// SwiftUI between chunks (eg. by reassigning a
    /// `@Published var applyLog: [LogLine]`).
    ///
    /// Internally `flushed` is allowed to grow a small slack past `maxLines`
    /// so the append path stays off the O(n) trim (see `append(text:)`); the
    /// cap is applied here on read so the published count never exceeds
    /// `maxLines`. The common case (`count <= maxLines`) stays O(1).
    public var lines: [LogLine] {
        flushed.count <= maxLines ? flushed : Array(flushed.suffix(maxLines))
    }

    /// Empties the buffer. Use between runs so a new apply starts fresh.
    public func reset() {
        flushed.removeAll(keepingCapacity: true)
        partial.removeAll(keepingCapacity: true)
        completedFunctionCount = 0
        // ID counter intentionally NOT reset. keeping it monotonic across
        // runs guarantees ForEach diffing never reuses a stale row.
    }

    /// Ingest a text chunk. Returns `true` when at least one line was
    /// flushed (so the caller can decide whether to re-publish without
    /// recomputing equality on the whole array).
    @discardableResult
    public func appendChunk(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        partial.append(text)

        var producedAny = false
        while let newlineRange = partial.range(of: "\n") {
            let lineText = String(partial[..<newlineRange.lowerBound])
            partial.removeSubrange(partial.startIndex..<newlineRange.upperBound)
            append(text: lineText)
            producedAny = true
        }
        return producedAny
    }

    /// Flushes any pending partial line (no trailing newline) as a final
    /// log entry. Call on stream completion so the very last line. which
    /// may never terminate with `\n`. is not dropped.
    @discardableResult
    public func finalize() -> Bool {
        guard !partial.isEmpty else { return false }
        append(text: partial)
        partial.removeAll(keepingCapacity: true)
        return true
    }

    private func append(text: String) {
        let kind = LogLine.classify(text)
        let line = LogLine(id: nextID, text: text, kind: kind)
        nextID &+= 1
        flushed.append(line)

        // Count a function's terminal line as it arrives (same predicate as
        // HardeningProgress) so progress is O(1) per line, not a full rescan.
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix(" completed") || trimmed.hasSuffix(" failed") {
            completedFunctionCount += 1
        }
        // Trim in batches rather than on every overflowing append. Removing a
        // single element per append makes `removeFirst` recopy the whole tail
        // each time (O(n) per line). Letting the buffer grow a slack margin and
        // dropping a block at once keeps appends O(1) amortised while the live
        // line count never drifts meaningfully above `maxLines`.
        if flushed.count > maxLines + LogBuffer.trimSlack {
            flushed.removeFirst(flushed.count - maxLines)
        }
    }
}
