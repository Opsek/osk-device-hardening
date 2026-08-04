import AppKit
import CoreText

/// Registers the bundled Inter / JetBrains Mono TTFs with Core Text.
///
/// `ATSApplicationFontsPath` in Info.plist is unreliable on macOS, so every
/// font file in the app bundle is registered explicitly at launch,
/// process-scoped. Safe to call multiple times — Core Text deduplicates
/// already-registered fonts (it reports them as a soft error, logged only).
enum OpsekFontLoader {
    static func registerBundledFonts() {
        // Group-based resources land flat in Contents/Resources/; the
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
