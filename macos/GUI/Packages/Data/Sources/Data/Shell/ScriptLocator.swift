import Foundation
import Domain

/// Resolves the on-disk location of the macos hardening script tree.
/// Strategy is layered: an explicit user override wins, then a sibling
/// directory next to the app bundle (release builds), then the dev-time
/// path computed from #filePath (debug builds run from Xcode).
public struct ScriptLocator: Sendable {
    private let settings: AppSettings?
    private let bundleURL: URL?
    private let debugFallbackURL: URL?

    public init(
        settings: AppSettings? = nil,
        bundleURL: URL? = Bundle.main.bundleURL,
        debugFallbackURL: URL? = Self.devFallback()
    ) {
        self.settings = settings
        self.bundleURL = bundleURL
        self.debugFallbackURL = debugFallbackURL
    }

    public func locateMainScript() -> URL? {
        let candidates: [URL?] = [
            settings?.scriptPathOverride,
            siblingScriptTreeMainScript(),
            debugFallbackURL.map { $0.appendingPathComponent("main.sh") }
        ]
        return candidates
            .compactMap { $0 }
            .first(where: { FileManager.default.fileExists(atPath: $0.path) })
    }

    /// main.sh inside the root-owned tree elevated runs use. The file need not
    /// exist yet: the shell service installs the source tree there before an
    /// elevated command that uses it (see `ScriptTreeInstall`). Nil when the app
    /// has no source tree to install.
    public func locateElevatedMainScript(
        installedRoot: URL = ScriptTreeInstall.defaultInstalledRoot
    ) -> URL? {
        guard locateMainScript() != nil else { return nil }
        return installedRoot.appendingPathComponent("main.sh")
    }

    public func locateScriptTreeRoot() -> URL? {
        if let override = settings?.scriptPathOverride {
            return override.deletingLastPathComponent()
        }
        if let sibling = siblingScriptTreeRoot() {
            return sibling
        }
        return debugFallbackURL
    }

    // MARK: - Internals

    private func siblingScriptTreeRoot() -> URL? {
        guard let bundleURL else { return nil }
        // /Applications/OSsSecurity.app/Contents/Resources/macos/
        let candidate = bundleURL
            .appendingPathComponent("Contents/Resources/macos", isDirectory: true)
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    private func siblingScriptTreeMainScript() -> URL? {
        siblingScriptTreeRoot()?.appendingPathComponent("main.sh")
    }

    /// Resolves the script tree path at dev time by walking up from
    /// `#filePath` to the repo's `macos/` directory. Gated by `#if DEBUG`
    /// so the absolute developer path is **not** baked into release Mach-O
    /// binaries. In release builds this always returns nil and the
    /// app falls back to the in-bundle `Contents/Resources/macos` tree.
    public static func devFallback() -> URL? {
        #if DEBUG
        // From macos/GUI/Packages/Data/Sources/Data/Shell/ScriptLocator.swift
        // back to the repo's macos/ root.
        let here = URL(fileURLWithPath: #filePath)
        let repoMacos = here
            .deletingLastPathComponent() // .../Shell
            .deletingLastPathComponent() // .../Data
            .deletingLastPathComponent() // .../Sources
            .deletingLastPathComponent() // .../Data (package)
            .deletingLastPathComponent() // .../Packages
            .deletingLastPathComponent() // .../GUI
            .deletingLastPathComponent() // .../macos
        guard FileManager.default.fileExists(atPath: repoMacos.path),
              repoMacos.lastPathComponent == "macos" else {
            return nil
        }
        return repoMacos
        #else
        return nil
        #endif
    }
}
