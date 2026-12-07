import Foundation

/// Fetches the latest published release from the upstream feed, such as
/// GitHub. Implementations live in the Data layer, so the Domain stays
/// transport-agnostic.
public protocol UpdateChecking: Sendable {
    func fetchLatest() async throws -> AppRelease

    /// Downloads the release installer, verifies it against the release's
    /// signed checksums and returns the local file. Throws
    /// `UpdateDownloadError` and leaves nothing on disk when the file cannot
    /// be verified.
    func downloadVerified(_ release: AppRelease) async throws -> URL
}

public enum UpdateCheckError: Error, Sendable, LocalizedError {
    case network(message: String)
    case decoding(message: String)
    case noPublishedRelease

    public var errorDescription: String? {
        switch self {
        case .network(let message):
            return "Could not reach the update server: \(message)"
        case .decoding(let message):
            return "The release feed could not be parsed: \(message)"
        case .noPublishedRelease:
            return "No published release found yet."
        }
    }
}

/// Why a release installer was not handed to the user. `verificationNotConfigured`
/// is a limit of this build. `unsignedRelease` means the release has nothing
/// signed to verify. The three cases after it mean verification ran and
/// failed. Such a failure points at a tampered release.
public enum UpdateDownloadError: Error, Sendable, Equatable {
    /// This build has no pinned release signing key.
    case verificationNotConfigured
    /// The release has no installer, no `SHA256SUMS` or no `SHA256SUMS.sig`.
    case unsignedRelease
    /// `SHA256SUMS.sig` does not verify against the pinned key.
    case badSignature
    /// The signed checksums do not list the installer.
    case assetNotListed
    /// The downloaded installer does not match its signed checksum.
    case checksumMismatch
    case network(message: String)
    case fileSystem(message: String)

    /// True when the app blocked the release: verification failed, or the
    /// release has no signed installer to verify. Nothing is offered instead.
    public var isTamperSignal: Bool {
        switch self {
        case .unsignedRelease, .badSignature, .assetNotListed, .checksumMismatch: return true
        default: return false
        }
    }
}
