import Foundation

/// Streams a per-module hardening run end-to-end. Thin wrapper around the
/// `HardeningApplying` repository so feature ViewModels can `for try await`
/// chunks without touching the Data layer directly.
public struct ApplyCustomModulesUseCase: Sendable {
    private let hardener: HardeningApplying

    public init(hardener: HardeningApplying) {
        self.hardener = hardener
    }

    public func callAsFunction(_ request: CustomHardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        hardener.applyCustom(request)
    }
}
