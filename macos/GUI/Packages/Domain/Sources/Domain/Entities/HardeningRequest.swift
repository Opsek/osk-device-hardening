import Foundation

/// Parameters of a profile-based hardening run. The Modules screen sends a
/// `CustomHardeningRequest` instead.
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
