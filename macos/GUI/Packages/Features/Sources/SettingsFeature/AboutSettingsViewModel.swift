import Foundation
import Domain

/// Drives the Updates card on the Settings page: app version identity and
/// the on-demand GitHub release check.
@MainActor
public final class AboutSettingsViewModel: ObservableObject {
    public let installedVersion: String
    public let buildNumber: String

    @Published public private(set) var isChecking: Bool = false
    @Published public private(set) var lastResult: UpdateCheckResult?
    @Published public private(set) var lastError: String?

    /// Verified download state. `verifiedFile` is the installer the app
    /// checked against the signed checksums of the release. `downloadFailure`
    /// says why the app handed nothing over.
    @Published public private(set) var isDownloading: Bool = false
    @Published public private(set) var verifiedFile: URL?
    @Published public private(set) var downloadFailure: UpdateDownloadError?

    private let checkForUpdates: CheckForUpdatesUseCase
    private let downloadUpdate: DownloadVerifiedUpdateUseCase?

    public init(
        checkForUpdates: CheckForUpdatesUseCase,
        downloadUpdate: DownloadVerifiedUpdateUseCase? = nil,
        installedVersion: String,
        buildNumber: String
    ) {
        self.checkForUpdates = checkForUpdates
        self.downloadUpdate = downloadUpdate
        self.installedVersion = installedVersion
        self.buildNumber = buildNumber
    }

    /// URL of the GitHub commit page when the build number looks like a
    /// git short hash: 7 to 12 lowercase hex characters with at least one
    /// letter a-f. Nil for plain numeric or non-hash build numbers.
    public var buildCommitURL: URL? {
        let hexDigits = Set("0123456789abcdef")
        let hexLetters = Set("abcdef")
        guard (7...12).contains(buildNumber.count),
              buildNumber.allSatisfy({ hexDigits.contains($0) }),
              buildNumber.contains(where: { hexLetters.contains($0) })
        else { return nil }
        // Same repo as the update checker: `GitHubReleaseUpdateService`
        // defaults to Opsek/osk-device-hardening. The two must not disagree.
        return URL(string: "https://github.com/Opsek/osk-device-hardening/commit/\(buildNumber)")
    }

    public func checkForUpdates() async {
        isChecking = true
        lastError = nil
        verifiedFile = nil
        downloadFailure = nil
        defer { isChecking = false }
        do {
            lastResult = try await checkForUpdates()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Downloads the release installer and returns it only once it matches
    /// the signed checksums. The caller opens the returned file. On failure
    /// it returns nil, so nothing opens.
    public func downloadVerified(_ release: AppRelease) async -> URL? {
        guard !isDownloading else { return nil }
        isDownloading = true
        verifiedFile = nil
        downloadFailure = nil
        defer { isDownloading = false }
        guard let downloadUpdate else {
            downloadFailure = .verificationNotConfigured
            return nil
        }
        do {
            let file = try await downloadUpdate(release)
            verifiedFile = file
            return file
        } catch let error as UpdateDownloadError {
            downloadFailure = error
        } catch {
            downloadFailure = .network(message: error.localizedDescription)
        }
        return nil
    }
}
