import Foundation

/// Downloads a release installer and returns it only once it matches the
/// release's signed checksums. Runs from an explicit user click.
public struct DownloadVerifiedUpdateUseCase: Sendable {
    private let updater: UpdateChecking

    public init(updater: UpdateChecking) {
        self.updater = updater
    }

    public func callAsFunction(_ release: AppRelease) async throws -> URL {
        try await updater.downloadVerified(release)
    }
}
