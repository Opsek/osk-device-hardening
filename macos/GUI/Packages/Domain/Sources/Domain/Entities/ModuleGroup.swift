import Foundation

/// Top-level grouping used by the Modules tab. Maps each hardening function
/// in the catalog to a semantic area so the UI can render four sections
/// rather than one flat list of every module.
public enum ModuleGroup: String, Sendable, Codable, CaseIterable, Hashable {
    case system
    case network
    case security
    case privacy

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .network: return "Network"
        case .security: return "Security & Access"
        case .privacy: return "Privacy"
        }
    }

    public var systemImage: String {
        switch self {
        case .system: return "cpu"
        case .network: return "network"
        case .security: return "lock.shield"
        case .privacy: return "hand.raised"
        }
    }

    public var ordinal: Int {
        switch self {
        case .system: return 0
        case .security: return 1
        case .network: return 2
        case .privacy: return 3
        }
    }
}
