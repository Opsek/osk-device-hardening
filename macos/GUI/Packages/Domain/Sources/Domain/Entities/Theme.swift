import Foundation

/// Appearance preference. `.system` follows the macOS appearance. `.light`
/// and `.dark` override it at the app level only.
public enum Theme: String, Sendable, Codable, CaseIterable {
    case system
    case light
    case dark
}
