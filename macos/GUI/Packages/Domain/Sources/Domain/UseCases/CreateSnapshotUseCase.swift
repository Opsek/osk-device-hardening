import Foundation

/// Captures the current system state as a standalone restore point, without
/// applying any hardening. Backs the "Create snapshot" button on the Snapshots
/// tab so users can save a checkpoint on demand.
public struct CreateSnapshotUseCase: Sendable {
    private let hardener: HardeningApplying

    public init(hardener: HardeningApplying) {
        self.hardener = hardener
    }

    public func callAsFunction() async throws {
        try await hardener.createSnapshot()
    }
}
