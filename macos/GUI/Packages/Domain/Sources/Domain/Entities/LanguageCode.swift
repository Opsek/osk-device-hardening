import Foundation

/// Language presented in the Settings > General language picker.
/// Only `.english` is selectable today; the others are listed so the UI can
/// surface them as disabled with a "Coming soon" badge and we wire localized
/// resources without changing the model later.
public enum LanguageCode: String, Sendable, Codable, CaseIterable {
    case english = "en"
    case french = "fr"
    case spanish = "es"
    case german = "de"

    /// AppleLanguages-compatible identifier written into UserDefaults when the
    /// user overrides the system language at app launch.
    public var appleLanguagesIdentifier: String { rawValue }

    /// Display name shown in the picker. Always returned in the language
    /// it represents (autoglottonym), so users can find their language even
    /// when the current UI language differs.
    public var displayName: String {
        switch self {
        case .english: return "English"
        case .french: return "Français"
        case .spanish: return "Español"
        case .german: return "Deutsch"
        }
    }

    /// Whether the user can actually pick this language today.
    public var isAvailable: Bool {
        switch self {
        case .english: return true
        case .french, .spanish, .german: return false
        }
    }
}
