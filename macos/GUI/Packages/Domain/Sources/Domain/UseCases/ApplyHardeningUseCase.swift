import Foundation

/// Streams the hardening run end-to-end. Thin wrapper around the
/// `HardeningApplying` repository so feature ViewModels can `for try await`
/// chunks without touching the Data layer directly.
public struct ApplyHardeningUseCase: Sendable {
    private let hardener: HardeningApplying

    public init(hardener: HardeningApplying) {
        self.hardener = hardener
    }

    public func callAsFunction(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        hardener.apply(request)
    }
}
