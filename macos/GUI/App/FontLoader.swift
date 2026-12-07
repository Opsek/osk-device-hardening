import AppKit
import CoreText

/// Registers the bundled Inter / JetBrains Mono TTFs with Core Text.
///
/// `ATSApplicationFontsPath` in Info.plist is unreliable on macOS, so every
/// font file in the app bundle is registered explicitly at launch,
/// process-scoped. Calling it more than once is safe. Core Text skips fonts
/// that are already registered and reports each as a soft error, which the
/// loader only logs.
enum OpsekFontLoader {
    static func registerBundledFonts() {
        // Group-based resources land flat in Contents/Resources/. The
        // "Fonts" subdirectory variant covers folder-reference packaging.
        var urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        urls += Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        for url in urls {
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                let description = error?.takeRetainedValue().localizedDescription ?? "unknown error"
                NSLog("OpsekFontLoader: could not register \(url.lastPathComponent): \(description)")
            }
        }
    }
}
