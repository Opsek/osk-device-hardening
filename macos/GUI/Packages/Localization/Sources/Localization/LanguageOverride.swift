import Foundation

/// Persists and applies a user-selected language override at the app bundle
/// level. macOS reads `AppleLanguages` from `UserDefaults.standard` at app
/// launch; changing it requires a restart to take full effect on UI strings
/// loaded by the system, though SwiftUI views re-render localized strings on
/// the fly when the bundle resources are looked up by key.
public enum LanguageOverride {
    public static let appleLanguagesKey = "AppleLanguages"

    /// Applies `code` as the preferred language for the next launch.
    /// Existing in-memory SwiftUI views may need to be re-rendered for the
    /// change to be visible immediately; for system-loaded UI elements
    /// (menus, alerts) a restart is required.
    public static func apply(_ code: String, defaults: UserDefaults = .standard) {
        defaults.set([code], forKey: appleLanguagesKey)
    }

    /// Clears the override so the bundle falls back to the system language.
    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: appleLanguagesKey)
    }

    /// Returns the currently effective override (first entry of `AppleLanguages`)
    /// or `nil` if none is set.
    public static func current(defaults: UserDefaults = .standard) -> String? {
        let value = defaults.array(forKey: appleLanguagesKey) as? [String]
        return value?.first
    }
}
