import Foundation

/// One release published on the upstream releases page, such as GitHub
/// Releases. The type stays minimal so the data layer can fill it from any
/// release feed.
public struct AppRelease: Sendable, Equatable {
    /// The version string as published, for example "0.2.0". No leading "v".
    public let version: String
    /// The user-facing release URL (page to download the asset from).
    public let pageURL: URL
    /// Direct link to the release installer, `OpsekHardening-<version>.dmg`.
    /// Nil when the release has no asset with that name.
    public let assetURL: URL?
    /// File name of the installer, as listed in the release checksums.
    public let assetName: String?
    /// `SHA256SUMS` asset of the release, nil when the release has none.
    public let checksumsURL: URL?
    /// `SHA256SUMS.sig` asset of the release, nil when the release has none.
    public let signatureURL: URL?
    /// Free-form release notes / changelog body if the source provides one.
    public let notes: String?
    public let publishedAt: Date?

    public init(
        version: String,
        pageURL: URL,
        assetURL: URL? = nil,
        assetName: String? = nil,
        checksumsURL: URL? = nil,
        signatureURL: URL? = nil,
        notes: String? = nil,
        publishedAt: Date? = nil
    ) {
        self.version = version
        self.pageURL = pageURL
        self.assetURL = assetURL
        self.assetName = assetName
        self.checksumsURL = checksumsURL
        self.signatureURL = signatureURL
        self.notes = notes
        self.publishedAt = publishedAt
    }
}

/// Result returned by `CheckForUpdatesUseCase`. Carries the installed
/// version, the latest remote release, and the result of the semver
/// comparison, so the UI does not repeat the comparison.
public struct UpdateCheckResult: Sendable, Equatable {
    public let installedVersion: String
    public let latest: AppRelease
    public let isUpdateAvailable: Bool

    public init(installedVersion: String, latest: AppRelease, isUpdateAvailable: Bool) {
        self.installedVersion = installedVersion
        self.latest = latest
        self.isUpdateAvailable = isUpdateAvailable
    }
}
