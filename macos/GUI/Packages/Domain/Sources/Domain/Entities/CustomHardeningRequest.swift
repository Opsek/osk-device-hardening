import Foundation

/// Per-module hardening request issued from the Modules tab. Carries the
/// IDs (= bash function names) the user selected plus the same backup and
/// dry-run knobs as the profile-based `HardeningRequest`.
public struct CustomHardeningRequest: Sendable, Equatable {
    /// Bash function names to invoke, in order. Duplicates are allowed but
    /// the implementation may deduplicate before generating the wrapper.
    public let selectedFunctionIDs: [String]
    public let backup: BackupBehavior
    public let dryRun: Bool

    public init(
        selectedFunctionIDs: [String],
        backup: BackupBehavior = .createSnapshot,
        dryRun: Bool = false
    ) {
        self.selectedFunctionIDs = selectedFunctionIDs
        self.backup = backup
        self.dryRun = dryRun
    }
}
