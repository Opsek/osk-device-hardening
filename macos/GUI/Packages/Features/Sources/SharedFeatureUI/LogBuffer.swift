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

    private var flushed: [LogLine] = []
    private var partial: String = ""
    private var nextID: UInt64 = 0
    private let maxLines: Int

    public init(maxLines: Int = LogBuffer.defaultMaxLines) {
        self.maxLines = max(1, maxLines)
    }

    /// Read-only snapshot of the currently flushed lines. Callers should
    /// publish this to SwiftUI between chunks (eg. by reassigning a
    /// `@Published var applyLog: [LogLine]`).
    public var lines: [LogLine] { flushed }

    /// Empties the buffer. Use between runs so a new apply starts fresh.
    public func reset() {
        flushed.removeAll(keepingCapacity: true)
        partial.removeAll(keepingCapacity: true)
        // ID counter intentionally NOT reset — keeping it monotonic across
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
    /// log entry. Call on stream completion so the very last line — which
    /// may never terminate with `\n` — is not dropped.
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
        if flushed.count > maxLines {
            flushed.removeFirst(flushed.count - maxLines)
        }
    }
}
