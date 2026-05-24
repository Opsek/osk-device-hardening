import Foundation

/// What the user asked the GUI to apply. The dashboard builds this from
/// the button clicked (Recommended / Paranoid), the Lockdown toggle, the
/// dry-run preference, and the backup decision (snapshot or skip).
public struct HardeningRequest: Sendable, Equatable {
    public let profile: ScriptProfile
    public let lockdown: Bool
    public let dryRun: Bool
    public let backup: BackupBehavior

    public init(
        profile: ScriptProfile,
        lockdown: Bool = false,
        dryRun: Bool = false,
        backup: BackupBehavior = .createSnapshot
    ) {
        self.profile = profile
        self.lockdown = lockdown
        self.dryRun = dryRun
        self.backup = backup
    }
}
