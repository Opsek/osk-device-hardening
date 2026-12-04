import XCTest
import Domain
@testable import Data

final class GitHubReleaseUpdateServiceTests: XCTestCase {
    private let owner = "Opsek"
    private let repo = "opsek-hardening"

    func testDecodeMinimalRelease() throws {
        let json = """
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/Opsek/opsek-hardening/releases/tag/v0.2.0",
          "body": "Bug fixes",
          "published_at": "2026-05-24T10:00:00Z",
          "assets": []
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "0.2.0")
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/opsek-hardening/releases/tag/v0.2.0")
        XCTAssertNil(release.assetURL)
        XCTAssertEqual(release.notes, "Bug fixes")
        XCTAssertNotNil(release.publishedAt)
    }

    func testDecodePicksDMGAndSignedChecksums() throws {
        let json = """
        {
          "tag_name": "0.3.0",
          "html_url": "https://example.com/release",
          "assets": [
            { "name": "source.tar.gz", "browser_download_url": "https://example.com/release/source.tar.gz" },
            { "name": "OpsekHardening-0.3.0.dmg", "browser_download_url": "https://example.com/release/OpsekHardening-0.3.0.dmg" },
            { "name": "SHA256SUMS", "browser_download_url": "https://example.com/release/SHA256SUMS" },
            { "name": "SHA256SUMS.sig", "browser_download_url": "https://example.com/release/SHA256SUMS.sig" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.assetURL?.absoluteString, "https://example.com/release/OpsekHardening-0.3.0.dmg")
        XCTAssertEqual(release.assetName, "OpsekHardening-0.3.0.dmg")
        XCTAssertEqual(release.checksumsURL?.absoluteString, "https://example.com/release/SHA256SUMS")
        XCTAssertEqual(release.signatureURL?.absoluteString, "https://example.com/release/SHA256SUMS.sig")
    }

    func testDecodeOffersNoInstallerWhenNoDMG() throws {
        let json = """
        {
          "tag_name": "0.3.0",
          "assets": [
            { "name": "source.tar.gz", "browser_download_url": "https://example.com/release/source.tar.gz" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertNil(release.assetURL)
        XCTAssertNil(release.checksumsURL)
    }

    func testDecodeIgnoresNonHTTPSAssets() throws {
        let json = """
        {
          "tag_name": "0.3.0",
          "assets": [
            { "name": "OpsekHardening.dmg", "browser_download_url": "http://example.com/OpsekHardening.dmg" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertNil(release.assetURL)
    }

    func testDecodeBuildsPageURLFromTagAndIgnoresHTMLURL() throws {
        let json = """
        { "tag_name": "v0.4.0", "html_url": "https://attacker.example/phish", "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/opsek-hardening/releases/tag/v0.4.0")
    }

    func testDecodeFallsBackToReleasesPageWhenTagMissing() throws {
        let json = """
        { "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/opsek-hardening/releases")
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
