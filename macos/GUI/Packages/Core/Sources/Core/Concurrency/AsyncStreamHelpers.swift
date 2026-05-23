import Foundation

/// Bridges a callback-based reader (FileHandle.readabilityHandler style) into
/// an AsyncThrowingStream. Used by DefaultShellExecutionService to expose
/// stdout/stderr as an async sequence.
public func makeBufferedStream<Element: Sendable>() -> (
    stream: AsyncThrowingStream<Element, Error>,
    continuation: AsyncThrowingStream<Element, Error>.Continuation
) {
    var capturedContinuation: AsyncThrowingStream<Element, Error>.Continuation!
    let stream = AsyncThrowingStream<Element, Error> { continuation in
        capturedContinuation = continuation
    }
    return (stream, capturedContinuation)
}
