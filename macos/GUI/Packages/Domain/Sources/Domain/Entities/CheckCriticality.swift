import Foundation

/// Severity / impact of a security check, used to weight its contribution
/// to the overall posture score. A failing FileVault check should hurt the
/// score more than a failing spell-check setting, even though both surface
/// as "warning" in the raw shell output.
public enum CheckCriticality: String, Sendable, Codable, CaseIterable, Equatable {
    /// Defenses that prevent data loss, malware execution or network
    /// exposure when absent. FileVault, Firewall, Gatekeeper, SSH state.
    case critical

    /// Meaningful posture controls that aren't single-points-of-failure
    /// but still matter on a security-conscious machine. Remote services,
    /// guest account, screensaver password, Bluetooth posture.
    case important

    /// Hygiene / opinionated defaults whose absence does not materially
    /// change the threat model. Spotlight suggestions, telemetry,
    /// keyboard polish settings.
    case cosmetic

    /// Catalog lookup failed (new check the catalog doesn't know about).
    /// Treated as weight 1.0 by the scoring engine so an unmapped check
    /// behaves identically to the previous flat-weight algorithm.
    case unknown

    /// Multiplier applied to the level-of-result base weight (success=1.0,
    /// warning=0.5, error=0.0). Critical failures move the score 3x more
    /// than cosmetic ones.
    public var weight: Double {
        switch self {
        case .critical:  return 3.0
        case .important: return 2.0
        case .cosmetic:  return 1.0
        case .unknown:   return 1.0
        }
    }
}
