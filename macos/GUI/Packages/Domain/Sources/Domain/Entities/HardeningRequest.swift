import Foundation

/// Parameters selected in the dashboard for a hardening run.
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
