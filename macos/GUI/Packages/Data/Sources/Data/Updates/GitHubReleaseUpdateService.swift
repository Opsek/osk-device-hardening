import Foundation
import CoreServices
import Core
import Domain

/// `UpdateChecking` implementation that calls the GitHub Releases API.
/// Only reads, never writes, and uses no authentication. Installers are
/// downloaded by the app and returned only once they match the release's
/// signed `SHA256SUMS` (see `ReleaseChecksumVerifier`).
///
/// Endpoint: `https://api.github.com/repos/{owner}/{repo}/releases/latest`
/// Docs:    https://docs.github.com/rest/releases/releases#get-the-latest-release
public final class GitHubReleaseUpdateService: UpdateChecking {
    private let owner: String
    private let repo: String
    private let urlSession: URLSession
    private let signingKeyDER: Data?
    private let downloadsDirectory: URL?
    private let logger = AppLogger(category: .general)

    public convenience init(
        owner: String = "Opsek",
        repo: String = "opsek-hardening",
        urlSession: URLSession = .shared
    ) {
        self.init(
            owner: owner,
            repo: repo,
            urlSession: urlSession,
            signingKeyDER: ReleaseSigningKey.publicKeyDER,
            downloadsDirectory: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        )
    }

    /// Test seam: the pinned key and the destination folder are injected.
    init(
        owner: String,
        repo: String,
        urlSession: URLSession,
        signingKeyDER: Data?,
        downloadsDirectory: URL?
    ) {
        self.owner = owner
        self.repo = repo
        self.urlSession = urlSession
        self.signingKeyDER = signingKeyDER
        self.downloadsDirectory = downloadsDirectory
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
        request.setValue("OpsekHardening-macOS", forHTTPHeaderField: "User-Agent")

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

        // The page link is built from the configured repository, never taken
        // from html_url: the feed must not be able to send the user elsewhere.
        let pageURL = Self.releasePageURL(owner: owner, repo: repo, tag: payload.tag_name)

        // Only HTTPS assets count. The installer is the first .dmg; the
        // checksums and their signature are found by their fixed names.
        let assets = (payload.assets ?? []).compactMap { asset -> (name: String, url: URL)? in
            guard let name = asset.name, !name.isEmpty,
                  let raw = asset.browser_download_url, let url = URL(string: raw),
                  url.scheme?.lowercased() == "https"
            else { return nil }
            return (name, url)
        }
        let dmg = assets.first { $0.name.lowercased().hasSuffix(".dmg") }

        return AppRelease(
            version: normalisedVersion,
            pageURL: pageURL,
            assetURL: dmg?.url,
            assetName: dmg?.name,
            checksumsURL: assets.first { $0.name == Self.checksumsName }?.url,
            signatureURL: assets.first { $0.name == Self.signatureName }?.url,
            notes: payload.body,
            publishedAt: payload.published_at
        )
    }

    static let checksumsName = "SHA256SUMS"
    static let signatureName = "SHA256SUMS.sig"

    static func releasePageURL(owner: String, repo: String, tag: String?) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "github.com"
        let trimmed = tag?.trimmingCharacters(in: .whitespaces) ?? ""
        components.path = trimmed.isEmpty
            ? "/\(owner)/\(repo)/releases"
            : "/\(owner)/\(repo)/releases/tag/\(trimmed)"
        return components.url ?? URL(string: "https://github.com/\(owner)/\(repo)/releases")!
    }

    // MARK: - Verified download

    public func downloadVerified(_ release: AppRelease) async throws -> URL {
        guard let signingKeyDER else {
            throw UpdateDownloadError.verificationNotConfigured
        }
        guard let assetURL = release.assetURL,
              let assetName = release.assetName.map(Self.safeFileName), !assetName.isEmpty,
              let checksumsURL = release.checksumsURL,
              let signatureURL = release.signatureURL
        else {
            throw UpdateDownloadError.unsignedRelease
        }
        guard let downloadsDirectory else {
            throw UpdateDownloadError.fileSystem(message: "no Downloads folder")
        }

        let checksums = try await fetch(checksumsURL)
        let signature = try await fetch(signatureURL)
        let expected = try ReleaseChecksumVerifier.signedDigest(
            for: assetName,
            checksums: checksums,
            signature: signature,
            publicKeyDER: signingKeyDER
        )

        let temporary: URL
        let response: URLResponse
        do {
            (temporary, response) = try await urlSession.download(for: request(assetURL))
        } catch {
            throw UpdateDownloadError.network(message: error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: temporary) }
        try Self.requireSuccess(response)

        try ReleaseChecksumVerifier.verifyFile(at: temporary, expectedDigest: expected)

        let destination = Self.uniqueDestination(for: assetName, in: downloadsDirectory)
        do {
            try FileManager.default.moveItem(at: temporary, to: destination)
        } catch {
            throw UpdateDownloadError.fileSystem(message: error.localizedDescription)
        }
        Self.markQuarantined(destination, from: assetURL)
        logger.info("Verified update \(assetName) saved to \(destination.path)")
        return destination
    }

    private func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("OpsekHardening-macOS", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func fetch(_ url: URL) async throws -> Data {
        do {
            let (data, response) = try await urlSession.data(for: request(url))
            try Self.requireSuccess(response)
            return data
        } catch let error as UpdateDownloadError {
            throw error
        } catch {
            throw UpdateDownloadError.network(message: error.localizedDescription)
        }
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        switch http.statusCode {
        case 200: return
        case 404: throw UpdateDownloadError.unsignedRelease
        default: throw UpdateDownloadError.network(message: "HTTP \(http.statusCode)")
        }
    }

    /// Marks the file as downloaded from the internet, as a browser would, so
    /// Gatekeeper checks the installer's signature and notarization when it is
    /// opened. Best effort: the verified file stays usable without it.
    static func markQuarantined(_ file: URL, from source: URL) {
        var values = URLResourceValues()
        values.quarantineProperties = [
            kLSQuarantineAgentNameKey as String: "Opsek Hardening",
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
            kLSQuarantineDataURLKey as String: source,
        ]
        var target = file
        try? target.setResourceValues(values)
    }

    /// The asset name comes from the feed: keep the last path component only.
    static func safeFileName(_ name: String) -> String {
        let last = (name as NSString).lastPathComponent
        return last == "." || last == ".." ? "" : last
    }

    /// `name`, or `name (2)`, `name (3)`... when a file with that name exists.
    static func uniqueDestination(for name: String, in directory: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = directory.appendingPathComponent(name)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let numbered = "\(base) (\(index))"
            candidate = directory.appendingPathComponent(ext.isEmpty ? numbered : "\(numbered).\(ext)")
            index += 1
        }
        return candidate
    }
}

// MARK: - Wire format

private struct GitHubRelease: Decodable {
    let tag_name: String?
    let body: String?
    let published_at: Date?
    let assets: [Asset]?

    struct Asset: Decodable {
        let name: String?
        let browser_download_url: String?
    }
}
