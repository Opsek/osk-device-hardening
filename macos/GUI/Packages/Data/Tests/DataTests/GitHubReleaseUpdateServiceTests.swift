import XCTest
import Domain
@testable import Data

final class GitHubReleaseUpdateServiceTests: XCTestCase {
    private let owner = "Opsek"
    private let repo = "osk-device-hardening"

    func testDecodeMinimalRelease() throws {
        let json = """
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/Opsek/osk-device-hardening/releases/tag/v0.2.0",
          "body": "Bug fixes",
          "published_at": "2026-05-24T10:00:00Z",
          "assets": []
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "0.2.0")
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/osk-device-hardening/releases/tag/v0.2.0")
        XCTAssertNil(release.assetURL)
        XCTAssertEqual(release.notes, "Bug fixes")
        XCTAssertNotNil(release.publishedAt)
    }

    func testDecodePicksTheInstallerNamedForTheTagAndSignedChecksums() throws {
        let json = """
        {
          "tag_name": "v0.3.0",
          "html_url": "https://example.com/release",
          "assets": [
            { "name": "source.tar.gz", "browser_download_url": "https://example.com/release/source.tar.gz" },
            { "name": "OpsekHardening-0.2.0.dmg", "browser_download_url": "https://example.com/release/OpsekHardening-0.2.0.dmg" },
            { "name": "OpsekHardening.dmg", "browser_download_url": "https://example.com/release/OpsekHardening.dmg" },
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
            { "name": "OpsekHardening-0.3.0.dmg", "browser_download_url": "http://example.com/OpsekHardening-0.3.0.dmg" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertNil(release.assetURL)
    }

    /// Only `OpsekHardening-<tag version>.dmg` counts: a DMG named for another
    /// version, or not named by the rule, is no installer for this release.
    func testDecodeOffersNoInstallerNamedForAnotherVersion() throws {
        let json = """
        {
          "tag_name": "v1.1.0",
          "assets": [
            { "name": "OpsekHardening-1.0.0.dmg", "browser_download_url": "https://example.com/OpsekHardening-1.0.0.dmg" },
            { "name": "OpsekHardening.dmg", "browser_download_url": "https://example.com/OpsekHardening.dmg" },
            { "name": "opsekhardening-1.1.0.dmg", "browser_download_url": "https://example.com/opsekhardening-1.1.0.dmg" },
            { "name": "OpsekHardening-1.1.0.dmg.zip", "browser_download_url": "https://example.com/OpsekHardening-1.1.0.dmg.zip" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "1.1.0")
        XCTAssertNil(release.assetURL)
        XCTAssertNil(release.assetName)
    }

    /// A tag that is not "v" plus digits and dots gives no installer, even
    /// when an asset carries the name the tag spells out.
    func testDecodeOffersNoInstallerForATagThatIsNotAVersion() throws {
        for (tag, name) in [
            ("v9/OpsekHardening-1.0.0", "OpsekHardening-9/OpsekHardening-1.0.0.dmg"),
            ("v1.1.0-beta", "OpsekHardening-1.1.0-beta.dmg"),
            ("v1..0", "OpsekHardening-1..0.dmg"),
            ("vv1.1.0", "OpsekHardening-v1.1.0.dmg"),
        ] {
            let json = """
            {
              "tag_name": "\(tag)",
              "assets": [
                { "name": "\(name)", "browser_download_url": "https://example.com/installer.dmg" }
              ]
            }
            """.data(using: .utf8)!

            let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
            XCTAssertNil(release.assetURL, tag)
        }
    }

    func testInstallerNameFollowsTheTagVersion() {
        XCTAssertEqual(GitHubReleaseUpdateService.releaseVersion(fromTag: "v1.2.3"), "1.2.3")
        XCTAssertEqual(GitHubReleaseUpdateService.releaseVersion(fromTag: "1.2.3"), "1.2.3")
        XCTAssertEqual(GitHubReleaseUpdateService.installerName(forVersion: "1.2.3"), "OpsekHardening-1.2.3.dmg")
        XCTAssertNil(GitHubReleaseUpdateService.releaseVersion(fromTag: nil))
        XCTAssertNil(GitHubReleaseUpdateService.releaseVersion(fromTag: "v"))
        XCTAssertNil(GitHubReleaseUpdateService.releaseVersion(fromTag: "v1.2.3\n"))
        XCTAssertNil(GitHubReleaseUpdateService.installerName(forVersion: "1.2.3/../x"))
        XCTAssertNil(GitHubReleaseUpdateService.installerName(forVersion: "1.2.\u{0663}"))
        XCTAssertNil(GitHubReleaseUpdateService.installerName(forVersion: ""))
    }

    func testDecodeBuildsPageURLFromTagAndIgnoresHTMLURL() throws {
        let json = """
        { "tag_name": "v0.4.0", "html_url": "https://attacker.example/phish", "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/osk-device-hardening/releases/tag/v0.4.0")
    }

    func testDecodeFallsBackToReleasesPageWhenTagMissing() throws {
        let json = """
        { "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Opsek/osk-device-hardening/releases")
    }

    func testDecodeStripsLeadingVFromTag() throws {
        let json = """
        { "tag_name": "v1.2.3", "html_url": "https://example.com", "assets": [] }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "1.2.3")
    }

    func testDecodeMissingTagDefaultsToZeroVersionWithoutInstaller() throws {
        let json = """
        {
          "html_url": "https://example.com",
          "assets": [
            { "name": "OpsekHardening-0.0.0.dmg", "browser_download_url": "https://example.com/OpsekHardening-0.0.0.dmg" }
          ]
        }
        """.data(using: .utf8)!

        let release = try GitHubReleaseUpdateService.decode(json, owner: owner, repo: repo)
        XCTAssertEqual(release.version, "0.0.0")
        XCTAssertNil(release.assetURL)
    }
}
