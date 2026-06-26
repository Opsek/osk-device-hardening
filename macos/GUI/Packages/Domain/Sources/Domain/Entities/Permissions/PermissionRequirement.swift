import Foundation

/// A single capability the GUI may depend on. Surfaced to the user as a
/// banner or via `LockedFeatureButton` when not granted.
public enum PermissionRequirement: String, Sendable, Hashable, CaseIterable {
    /// The current macOS account is a member of the `admin` group.
    /// Hardening actions cannot run without it.
    case adminUser
    /// The app can open and read a TCC-protected path (the TCC database),
    /// proving it holds Full Disk Access. Required to tail system logs and to
    /// read backup directories with strict perms.
    case fullDiskAccess
    /// The hardening script tree (main.sh, utils/, modules/) exists at the
    /// path resolved by ScriptLocator.
    case scriptTreeIntegrity
}
