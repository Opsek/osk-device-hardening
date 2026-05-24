import Foundation
import Core
import Domain

/// `UpdateChecking` implementation that calls the GitHub Releases API.
/// Only reads — never writes — and uses no authentication.
///
/// Endpoint: `https://api.github.com/repos/{owner}/{repo}/releases/latest`
/// Docs:    https://docs.github.com/rest/releases/releases#get-the-latest-release
public final class GitHubReleaseUpdateService: UpdateChecking {
    private let owner: String
    private let repo: String
    private let urlSession: URLSession
    private let logger = AppLogger(category: .general)

    public init(
        owner: String = "Opsek",
        repo: String = "OSs-security",
        urlSession: URLSession = .shared
    ) {
        self.owner = owner
        self.repo = repo
        self.urlSession = urlSession
    }

    public func fetchLatest() async throws -> AppRelease {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = "/repos/\(owner)/\(repo)/releases/latest"
        guard let url = components.url else {
            throw UpdateCheckError.network(message: "could not build releases URL")
        }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("OPSEK-Security-GUI", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            logger.warning("Update check network error: \(error.localizedDescription)")
            throw UpdateCheckError.network(message: error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse {
            switch http.statusCode {
            case 200: break
            case 404: throw UpdateCheckError.noPublishedRelease
            default:
                throw UpdateCheckError.network(message: "HTTP \(http.statusCode)")
            }
        }

        do {
            return try Self.decode(data, owner: owner, repo: repo)
        } catch {
            throw UpdateCheckError.decoding(message: error.localizedDescription)
        }
    }

    /// Exposed for unit tests so they can feed canned JSON without going
    /// over the network.
    static func decode(_ data: Data, owner: String, repo: String) throws -> AppRelease {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(GitHubRelease.self, from: data)

        let version = payload.tag_name?.trimmingCharacters(in: .whitespaces) ?? "0.0.0"
        let normalisedVersion = version.lowercased().hasPrefix("v")
            ? String(version.dropFirst())
            : version

        let pageURL = payload.html_url.flatMap(URL.init(string:))
            ?? URL(string: "https://github.com/\(owner)/\(repo)/releases")!

        // Prefer a .dmg asset; fall back to any download url.
        let assetURL = payload.assets?
            .first(where: { ($0.browser_download_url ?? "").lowercased().hasSuffix(".dmg") })
            .flatMap { $0.browser_download_url.flatMap(URL.init(string:)) }
            ?? payload.assets?.first.flatMap { $0.browser_download_url.flatMap(URL.init(string:)) }

        return AppRelease(
            version: normalisedVersion,
            pageURL: pageURL,
            assetURL: assetURL,
            notes: payload.body,
            publishedAt: payload.published_at
        )
    }
}

// MARK: - Wire format

private struct GitHubRelease: Decodable {
    let tag_name: String?
    let html_url: String?
    let body: String?
    let published_at: Date?
    let assets: [Asset]?

    struct Asset: Decodable {
        let browser_download_url: String?
    }
}
