import Foundation

/// What the user asked the GUI to apply. The dashboard builds this from
/// the button clicked (Recommended / Paranoid), the dry-run preference,
/// and the backup decision (snapshot or skip).
public struct HardeningRequest: Sendable, Equatable {
    public let profile: ScriptProfile
    public let dryRun: Bool
    public let backup: BackupBehavior

    public init(
        profile: ScriptProfile,
        dryRun: Bool = false,
        backup: BackupBehavior = .createSnapshot
    ) {
        self.profile = profile
        self.dryRun = dryRun
        self.backup = backup
    }
}
