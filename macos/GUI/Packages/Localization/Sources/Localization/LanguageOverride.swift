import Foundation

/// Persists and applies a user-selected language override at the app bundle
/// level. macOS reads `AppleLanguages` from `UserDefaults.standard` at app
/// launch. UI strings that the system loads change only after a restart.
/// SwiftUI views re-render localized strings when they look up the bundle
/// resources by key.
public enum LanguageOverride {
    public static let appleLanguagesKey = "AppleLanguages"

    /// Applies `code` as the preferred language for the next launch.
    /// Existing SwiftUI views show the change only after they re-render.
    /// System-loaded UI elements, such as menus and alerts, need a restart.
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
