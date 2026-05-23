import Foundation

/// The hardening profile accepted by macos/main.sh.
public enum ScriptProfile: String, Sendable, Codable, CaseIterable {
    case recommended
    case paranoid

    /// CLI flag passed to main.sh when this profile is selected.
    /// `recommended` is the default and has no flag; `paranoid` maps to `--paranoid`.
    public var cliFlag: String? {
        switch self {
        case .recommended: return nil
        case .paranoid: return "--paranoid"
        }
    }
}
