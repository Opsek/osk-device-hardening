import Foundation

/// Fetches the latest published release from the upstream feed (eg. GitHub).
/// Implementations live in the Data layer; the Domain stays transport-agnostic.
public protocol UpdateChecking: Sendable {
    func fetchLatest() async throws -> AppRelease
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
