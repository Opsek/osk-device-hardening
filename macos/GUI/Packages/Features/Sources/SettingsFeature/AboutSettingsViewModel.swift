import Foundation
import Domain
import SharedFeatureUI

/// Drives the Updates card on the Settings page: app version identity and
/// the on-demand GitHub release check.
@MainActor
public final class AboutSettingsViewModel: ObservableObject {
    public let buildReference: BuildReference
    public var installedVersion: String { buildReference.version }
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
        buildNumber: String,
        releaseTag: String? = nil,
        sourceCommit: String? = nil
    ) {
        self.checkForUpdates = checkForUpdates
        self.downloadUpdate = downloadUpdate
        self.buildReference = BuildReference(version: installedVersion, build: buildNumber,
                                             releaseTag: releaseTag, sourceCommit: sourceCommit)
        self.buildNumber = buildNumber
    }

    public var buildCommitURL: URL? {
        buildReference.commitURL
    }

    public var canCheckForUpdates: Bool { !isChecking && !isDownloading }

    public func checkForUpdates() async {
        guard canCheckForUpdates else { return }
        isChecking = true
        lastResult = nil
        lastError = nil
        verifiedFile = nil
        downloadFailure = nil
        defer { isChecking = false }
        do {
            lastResult = try await checkForUpdates()
        } catch {
            lastError = LocalizedFailure.message(for: error)
        }
    }

    /// Downloads the release installer and returns it only once it matches
    /// the signed checksums. The caller opens the returned file. On failure
    /// it returns nil, so nothing opens.
    public func downloadVerified(_ release: AppRelease) async -> URL? {
        guard !isChecking, !isDownloading else { return nil }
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
