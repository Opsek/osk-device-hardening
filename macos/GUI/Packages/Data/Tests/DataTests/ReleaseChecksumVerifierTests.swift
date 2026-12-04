import XCTest
import CryptoKit
import Domain
@testable import Data

final class ReleaseChecksumVerifierTests: XCTestCase {
    private let key = P256.Signing.PrivateKey()
    private let installer = Data("installer bytes".utf8)
    private var installerDigest: String {
        SHA256.hash(data: installer).map { String(format: "%02x", $0) }.joined()
    }

    private func checksums(_ lines: String...) -> Data {
        Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    private func sign(_ data: Data, with signer: P256.Signing.PrivateKey? = nil) throws -> Data {
        try (signer ?? key).signature(for: data).derRepresentation
    }

    func testSignedDigestReturnsTheListedDigest() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg", "\(String(repeating: "a", count: 64))  other.zip")

        let digest = try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums),
            publicKeyDER: key.publicKey.derRepresentation
        )

        XCTAssertEqual(digest, installerDigest)
    }

    func testSignedDigestAcceptsBinaryModeMarker() throws {
        let sums = checksums("\(installerDigest.uppercased()) *OpsekHardening.dmg")

        let digest = try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening.dmg",
            checksums: sums,
            signature: try sign(sums),
            publicKeyDER: key.publicKey.derRepresentation
        )

        XCTAssertEqual(digest, installerDigest)
    }

    func testSignatureFromAnotherKeyIsRejected() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening.dmg",
            checksums: sums,
            signature: try sign(sums, with: P256.Signing.PrivateKey()),
            publicKeyDER: key.publicKey.derRepresentation
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    func testEditedChecksumsAreRejected() throws {
        let signed = checksums("\(installerDigest)  OpsekHardening.dmg")
        let edited = checksums("\(String(repeating: "b", count: 64))  OpsekHardening.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening.dmg",
            checksums: edited,
            signature: try sign(signed),
            publicKeyDER: key.publicKey.derRepresentation
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    func testGarbageSignatureIsRejected() {
        let sums = checksums("\(installerDigest)  OpsekHardening.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening.dmg",
            checksums: sums,
            signature: Data("not a signature".utf8),
            publicKeyDER: key.publicKey.derRepresentation
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    func testInstallerMissingFromChecksumsIsRejected() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.0.0.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums),
            publicKeyDER: key.publicKey.derRepresentation
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .assetNotListed) }
    }

    func testInstallerListedTwiceIsRejected() throws {
        let sums = checksums(
            "\(installerDigest)  OpsekHardening.dmg",
            "\(String(repeating: "c", count: 64))  OpsekHardening.dmg"
        )

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening.dmg",
            checksums: sums,
            signature: try sign(sums),
            publicKeyDER: key.publicKey.derRepresentation
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .assetNotListed) }
    }

    func testParseSkipsMalformedLines() {
        let parsed = ReleaseChecksumVerifier.parse("""
        not a checksum line
        \(String(repeating: "z", count: 64))  bad-hex.dmg
        \(installerDigest)  good.dmg\r
        """)

        XCTAssertEqual(parsed, ["good.dmg": [installerDigest]])
    }

    func testVerifyFileMatchesAndMismatches() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try installer.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        XCTAssertNoThrow(try ReleaseChecksumVerifier.verifyFile(at: file, expectedDigest: installerDigest))
        XCTAssertThrowsError(try ReleaseChecksumVerifier.verifyFile(
            at: file,
            expectedDigest: String(repeating: "0", count: 64)
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .checksumMismatch) }
    }

    func testVerifyMissingFileIsAFileSystemError() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        XCTAssertThrowsError(try ReleaseChecksumVerifier.verifyFile(at: missing, expectedDigest: installerDigest)) {
            guard case .fileSystem = $0 as? UpdateDownloadError else {
                return XCTFail("Expected a file system error, got \($0)")
            }
        }
    }
}

/// End to end download path, network served by `StubURLProtocol`.
final class GitHubReleaseDownloadTests: XCTestCase {
    private let key = P256.Signing.PrivateKey()
    private let installer = Data("dmg payload".utf8)
    private var downloads: URL!
    private var session: URLSession!

    override func setUpWithError() throws {
        downloads = FileManager.default.temporaryDirectory.appendingPathComponent("opsek-dl-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        session = URLSession(configuration: config)
        StubURLProtocol.responses = [:]
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: downloads)
        StubURLProtocol.responses = [:]
    }

    private let release = AppRelease(
        version: "1.1.0",
        pageURL: URL(string: "https://github.com/Opsek/opsek-hardening/releases/tag/v1.1.0")!,
        assetURL: URL(string: "https://dl.example/OpsekHardening-1.1.0.dmg")!,
        assetName: "OpsekHardening-1.1.0.dmg",
        checksumsURL: URL(string: "https://dl.example/SHA256SUMS")!,
        signatureURL: URL(string: "https://dl.example/SHA256SUMS.sig")!
    )

    private func service(key keyDER: Data?) -> GitHubReleaseUpdateService {
        GitHubReleaseUpdateService(
            owner: "Opsek",
            repo: "opsek-hardening",
            urlSession: session,
            signingKeyDER: keyDER,
            downloadsDirectory: downloads
        )
    }

    private func publish(installerBytes: Data, listedDigestOf listed: Data? = nil) throws {
        let digest = SHA256.hash(data: listed ?? installerBytes).map { String(format: "%02x", $0) }.joined()
        let sums = Data("\(digest)  OpsekHardening-1.1.0.dmg\n".utf8)
        StubURLProtocol.responses = [
            "https://dl.example/SHA256SUMS": (200, sums),
            "https://dl.example/SHA256SUMS.sig": (200, try key.signature(for: sums).derRepresentation),
            "https://dl.example/OpsekHardening-1.1.0.dmg": (200, installerBytes),
        ]
    }

    private func savedFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: downloads.path).sorted()
    }

    func testVerifiedInstallerIsSavedToDownloads() async throws {
        try publish(installerBytes: installer)

        let local = try await service(key: key.publicKey.derRepresentation).downloadVerified(release)

        XCTAssertEqual(local.lastPathComponent, "OpsekHardening-1.1.0.dmg")
        XCTAssertEqual(try Data(contentsOf: local), installer)
    }

    func testExistingFileIsNotOverwritten() async throws {
        try publish(installerBytes: installer)
        try Data("older".utf8).write(to: downloads.appendingPathComponent("OpsekHardening-1.1.0.dmg"))

        let local = try await service(key: key.publicKey.derRepresentation).downloadVerified(release)

        XCTAssertEqual(local.lastPathComponent, "OpsekHardening-1.1.0 (2).dmg")
    }

    func testTamperedInstallerIsRejectedAndNothingIsSaved() async throws {
        try publish(installerBytes: Data("swapped".utf8), listedDigestOf: installer)

        do {
            _ = try await service(key: key.publicKey.derRepresentation).downloadVerified(release)
            XCTFail("Expected checksum mismatch")
        } catch {
            XCTAssertEqual(error as? UpdateDownloadError, .checksumMismatch)
        }
        XCTAssertEqual(try savedFiles(), [])
    }

    func testChecksumsSignedByAnotherKeyAreRejected() async throws {
        try publish(installerBytes: installer)

        do {
            _ = try await service(key: P256.Signing.PrivateKey().publicKey.derRepresentation).downloadVerified(release)
            XCTFail("Expected bad signature")
        } catch {
            XCTAssertEqual(error as? UpdateDownloadError, .badSignature)
        }
        XCTAssertEqual(try savedFiles(), [])
    }

    func testReleaseWithoutChecksumsIsRefused() async throws {
        try publish(installerBytes: installer)
        let unsigned = AppRelease(
            version: release.version,
            pageURL: release.pageURL,
            assetURL: release.assetURL,
            assetName: release.assetName
        )

        do {
            _ = try await service(key: key.publicKey.derRepresentation).downloadVerified(unsigned)
            XCTFail("Expected unsigned release")
        } catch {
            XCTAssertEqual(error as? UpdateDownloadError, .unsignedRelease)
        }
    }

    func testMissingSignatureAssetIsRefused() async throws {
        try publish(installerBytes: installer)
        StubURLProtocol.responses["https://dl.example/SHA256SUMS.sig"] = (404, Data())

        do {
            _ = try await service(key: key.publicKey.derRepresentation).downloadVerified(release)
            XCTFail("Expected unsigned release")
        } catch {
            XCTAssertEqual(error as? UpdateDownloadError, .unsignedRelease)
        }
    }

    func testNoPinnedKeyRefusesBeforeAnyRequest() async throws {
        do {
            _ = try await service(key: nil).downloadVerified(release)
            XCTFail("Expected verification not configured")
        } catch {
            XCTAssertEqual(error as? UpdateDownloadError, .verificationNotConfigured)
        }
        XCTAssertEqual(StubURLProtocol.requestedURLs, [])
    }

    func testFeedSuppliedPathIsReducedToAFileName() {
        XCTAssertEqual(GitHubReleaseUpdateService.safeFileName("../../Library/LaunchAgents/x.dmg"), "x.dmg")
        XCTAssertEqual(GitHubReleaseUpdateService.safeFileName(".."), "")
    }
}

final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responses: [String: (Int, Data)] = [:] {
        didSet { if responses.isEmpty { requestedURLs = [] } }
    }
    nonisolated(unsafe) static var requestedURLs: [String] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!.absoluteString
        Self.requestedURLs.append(url)
        let (status, body) = Self.responses[url] ?? (404, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class ReleaseSigningKeyTests: XCTestCase {
    /// Empty until the release key is pinned (docs/RELEASING.md); downloads
    /// fail closed meanwhile. Once set it must be a P-256 public key, or a bad
    /// paste would silently turn update downloads off.
    func testPinnedKeyIsEmptyOrAP256Key() throws {
        let base64 = ReleaseSigningKey.publicKeyBase64
        guard !base64.isEmpty else {
            XCTAssertNil(ReleaseSigningKey.publicKeyDER)
            return
        }
        let der = try XCTUnwrap(ReleaseSigningKey.publicKeyDER)
        XCTAssertNoThrow(try P256.Signing.PublicKey(derRepresentation: der))
    }
}
