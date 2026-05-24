import XCTest
import Domain
@testable import Data

final class GitHubReleaseUpdateServiceTests: XCTestCase {
    private let owner = "Opsek"
    private let repo = "OSs-security"

    func testDecodeMinimalRelease() throws {
        let json = """
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/Opsek/OSs-security/releases/tag/v0.2.0",
          "body": "Bug fixes",
          "published_at": "2026-05-24T10:00:00Z",
          "assets": []
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "0.2.0")
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/OSs-security/releases/tag/v0.2.0")
        XCTAssertNil(release.assetURL)
        XCTAssertEqual(release.notes, "Bug fixes")
        XCTAssertNotNil(release.publishedAt)
    }

    func testDecodePrefersDMGAsset() throws {
        let json = """
        {
          "tag_name": "0.3.0",
          "html_url": "https://example.com/release",
          "assets": [
            { "browser_download_url": "https://example.com/release/source.tar.gz" },
            { "browser_download_url": "https://example.com/release/OSsSecurity.dmg" },
            { "browser_download_url": "https://example.com/release/OSsSecurity.dmg.sha256" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.assetURL?.absoluteString, "https://example.com/release/OSsSecurity.dmg")
    }

    func testDecodeFallsBackToFirstAssetWhenNoDMG() throws {
        let json = """
        {
          "tag_name": "0.3.0",
          "html_url": "https://example.com/release",
          "assets": [
            { "browser_download_url": "https://example.com/release/source.tar.gz" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.assetURL?.absoluteString, "https://example.com/release/source.tar.gz")
    }

    func testDecodeFallsBackToReleasesPageWhenHTMLURLMissing() throws {
        let json = """
        { "tag_name": "0.1.0", "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/OSs-security/releases")
    }

    func testDecodeStripsLeadingVFromTag() throws {
        let json = """
        { "tag_name": "v1.2.3", "html_url": "https://example.com", "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "1.2.3")
    }

    func testDecodeMissingTagDefaultsToZeroVersion() throws {
        let json = """
        { "html_url": "https://example.com", "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "0.0.0")
    }
}
