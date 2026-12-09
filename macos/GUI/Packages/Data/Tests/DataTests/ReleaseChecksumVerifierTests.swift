import XCTest
import CryptoKit
import Domain
@testable import Data

private func base64Key(_ key: P256.Signing.PrivateKey) -> String {
    key.publicKey.derRepresentation.base64EncodedString()
}

private func hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

final class ReleaseChecksumVerifierTests: XCTestCase {
    private let keyA = P256.Signing.PrivateKey()
    private let keyB = P256.Signing.PrivateKey()
    private let installer = Data("installer bytes".utf8)
    private var installerDigest: String { hex(installer) }
    private var pinned: [P256.Signing.PublicKey] { [keyA.publicKey, keyB.publicKey] }

    private func checksums(_ lines: String...) -> Data {
        Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    private func sign(_ data: Data, with signer: P256.Signing.PrivateKey) throws -> Data {
        try signer.signature(for: data).derRepresentation
    }

    func testSignatureUnderFirstPinnedKeyVerifies() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg", "\(String(repeating: "a", count: 64))  other.zip")

        let digest = try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums, with: keyA),
            publicKeys: pinned
        )

        XCTAssertEqual(digest, installerDigest)
    }

    func testSignatureUnderSecondPinnedKeyVerifies() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg")

        let digest = try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums, with: keyB),
            publicKeys: pinned
        )

        XCTAssertEqual(digest, installerDigest)
    }

    func testSignatureUnderAThirdKeyIsRejected() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums, with: P256.Signing.PrivateKey()),
            publicKeys: pinned
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    func testNoKeyVerifiesNothing() throws {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums, with: keyA),
            publicKeys: []
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    /// Made with the commands in docs/RELEASING.md:
    /// `openssl pkey -pubin -in key.pem -outform DER | openssl base64 -A` for
    /// the key, `openssl dgst -sha256 -sign` for the signature. The Windows
    /// tests check the same vector.
    func testOpenSSLVectorVerifies() throws {
        let sums = Data("d95baf23a075420d6117ed0c7e5fb4b214b94c5f4e98e81aad10a9e60a22bafd  OpsekHardening-1.0.0.dmg\n".utf8)
        let signature = try XCTUnwrap(Data(base64Encoded: "MEUCIQDHRue8OF+6qyRQWtR+80BlSt4Fgdg9ENGIbPq9xqJsPQIgVY2LpRnFkNHnRXFTxwpfvh/aCxSTx43MFdDi1RGqQMw="))
        let keys = try XCTUnwrap(ReleaseSigningKey.publicKeys(from: [
            base64Key(keyA),
            "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEu/PppZfznqW7jRl8DpmKcCr7btwH/Q6zc99jtl8FYapthIlrajD9z+FDgxAozUe1VQKEPoe0B5nzpKqGE4YrQA==",
        ]))

        let digest = try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.0.0.dmg",
            checksums: sums,
            signature: signature,
            publicKeys: keys
        )

        XCTAssertEqual(digest, "d95baf23a075420d6117ed0c7e5fb4b214b94c5f4e98e81aad10a9e60a22bafd")
    }

    func testSignedDigestAcceptsBinaryModeMarker() throws {
        let sums = checksums("\(installerDigest.uppercased()) *OpsekHardening-1.1.0.dmg")

        let digest = try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums, with: keyA),
            publicKeys: pinned
        )

        XCTAssertEqual(digest, installerDigest)
    }

    func testEditedChecksumsAreRejected() throws {
        let signed = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg")
        let edited = checksums("\(String(repeating: "b", count: 64))  OpsekHardening-1.1.0.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: edited,
            signature: try sign(signed, with: keyA),
            publicKeys: pinned
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    func testGarbageSignatureIsRejected() {
        let sums = checksums("\(installerDigest)  OpsekHardening-1.1.0.dmg")

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: Data("not a signature".utf8),
            publicKeys: pinned
        )) { XCTAssertEqual($0 as? UpdateDownloadError, .badSignature) }
    }

    /// The signed list must name the installer exactly: another version, a
    /// path prefix or a different case does not count.
    func testChecksumsWithoutTheExactNameAreRejected() throws {
        for listed in ["OpsekHardening-1.0.0.dmg", "./OpsekHardening-1.1.0.dmg", "opsekhardening-1.1.0.dmg", "OpsekHardening-1.1.0.dmg "] {
            let sums = checksums("\(installerDigest)  \(listed)")

            XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
                for: "OpsekHardening-1.1.0.dmg",
                checksums: sums,
                signature: try sign(sums, with: keyA),
                publicKeys: pinned
            ), listed) { XCTAssertEqual($0 as? UpdateDownloadError, .assetNotListed) }
        }
    }

    func testInstallerListedTwiceIsRejected() throws {
        let sums = checksums(
            "\(installerDigest)  OpsekHardening-1.1.0.dmg",
            "\(String(repeating: "c", count: 64))  OpsekHardening-1.1.0.dmg"
        )

        XCTAssertThrowsError(try ReleaseChecksumVerifier.signedDigest(
            for: "OpsekHardening-1.1.0.dmg",
            checksums: sums,
            signature: try sign(sums, with: keyA),
            publicKeys: pinned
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
    private let keyA = P256.Signing.PrivateKey()
    private let keyB = P256.Signing.PrivateKey()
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

    private func release(version: String = "1.1.0", assetName: String = "OpsekHardening-1.1.0.dmg") -> AppRelease {
        AppRelease(
            version: version,
            pageURL: URL(string: "https://github.com/Opsek/osk-device-hardening/releases/tag/v\(version)")!,
            assetURL: URL(string: "https://dl.example/\(assetName)")!,
            assetName: assetName,
            checksumsURL: URL(string: "https://dl.example/SHA256SUMS")!,
            signatureURL: URL(string: "https://dl.example/SHA256SUMS.sig")!
        )
    }

    private var pinned: [String] { [base64Key(keyA), base64Key(keyB)] }

    private func service(keys: [String]) -> GitHubReleaseUpdateService {
        GitHubReleaseUpdateService(
            owner: "Opsek",
            repo: "osk-device-hardening",
            urlSession: session,
            signingKeysBase64: keys,
            downloadsDirectory: downloads
        )
    }

    /// Serves `assetName` with `installerBytes`, and a `SHA256SUMS` listing
    /// `listedName` with the digest of `listed`, signed by `signer`.
    private func publish(
        installerBytes: Data,
        listedDigestOf listed: Data? = nil,
        assetName: String = "OpsekHardening-1.1.0.dmg",
        listedName: String = "OpsekHardening-1.1.0.dmg",
        signer: P256.Signing.PrivateKey? = nil
    ) throws {
        let sums = Data("\(hex(listed ?? installerBytes))  \(listedName)\n".utf8)
        StubURLProtocol.responses = [
            "https://dl.example/SHA256SUMS": (200, sums),
            "https://dl.example/SHA256SUMS.sig": (200, try (signer ?? keyA).signature(for: sums).derRepresentation),
            "https://dl.example/\(assetName)": (200, installerBytes),
        ]
    }

    private func savedFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: downloads.path).sorted()
    }

    private func assertRefused(
        _ release: AppRelease,
        keys: [String],
        with expected: UpdateDownloadError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await service(keys: keys).downloadVerified(release)
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? UpdateDownloadError, expected, file: file, line: line)
        }
        XCTAssertEqual(try savedFiles(), [], file: file, line: line)
    }

    func testInstallerSignedByEitherPinnedKeyIsSaved() async throws {
        for signer in [keyA, keyB] {
            try publish(installerBytes: installer, signer: signer)

            let local = try await service(keys: pinned).downloadVerified(release())

            XCTAssertEqual(local.lastPathComponent, "OpsekHardening-1.1.0.dmg")
            XCTAssertEqual(try Data(contentsOf: local), installer)
            try FileManager.default.removeItem(at: local)
        }
    }

    func testChecksumsSignedByAThirdKeyAreRejected() async throws {
        try publish(installerBytes: installer, signer: P256.Signing.PrivateKey())

        await assertRefused(release(), keys: pinned, with: .badSignature)
    }

    func testExistingFileIsNotOverwritten() async throws {
        try publish(installerBytes: installer)
        try Data("older".utf8).write(to: downloads.appendingPathComponent("OpsekHardening-1.1.0.dmg"))

        let local = try await service(keys: pinned).downloadVerified(release())

        XCTAssertEqual(local.lastPathComponent, "OpsekHardening-1.1.0 (2).dmg")
    }

    func testTamperedInstallerIsRejectedAndNothingIsSaved() async throws {
        try publish(installerBytes: Data("swapped".utf8), listedDigestOf: installer)

        await assertRefused(release(), keys: pinned, with: .checksumMismatch)
    }

    /// A signed installer of 1.0.0 served under a newer tag: its signed
    /// checksums name the 1.0.0 file, not the one this release must ship.
    func testOlderSignedInstallerUnderANewerTagIsRejected() async throws {
        try publish(installerBytes: installer, listedName: "OpsekHardening-1.0.0.dmg")

        await assertRefused(release(), keys: pinned, with: .assetNotListed)
    }

    func testInstallerNotNamedForTheReleaseVersionIsRefusedBeforeAnyRequest() async throws {
        for assetName in ["OpsekHardening-1.0.0.dmg", "OpsekHardening.dmg", "OpsekHardening-1.1.0.pkg"] {
            try publish(installerBytes: installer, assetName: assetName, listedName: assetName)

            await assertRefused(release(assetName: assetName), keys: pinned, with: .unsignedRelease)
            XCTAssertEqual(StubURLProtocol.requestedURLs, [], assetName)
        }
    }

    func testReleaseVersionThatIsNotDigitsAndDotsIsRefused() async throws {
        let name = "OpsekHardening-1.1.0-beta.dmg"
        try publish(installerBytes: installer, assetName: name, listedName: name)

        await assertRefused(release(version: "1.1.0-beta", assetName: name), keys: pinned, with: .unsignedRelease)
    }

    func testReleaseWithoutChecksumsIsRefused() async throws {
        try publish(installerBytes: installer)
        let signed = release()
        let unsigned = AppRelease(
            version: signed.version,
            pageURL: signed.pageURL,
            assetURL: signed.assetURL,
            assetName: signed.assetName
        )

        await assertRefused(unsigned, keys: pinned, with: .unsignedRelease)
    }

    func testMissingSignatureAssetIsRefused() async throws {
        try publish(installerBytes: installer)
        StubURLProtocol.responses["https://dl.example/SHA256SUMS.sig"] = (404, Data())

        await assertRefused(release(), keys: pinned, with: .unsignedRelease)
    }

    func testEmptyKeyListRefusesBeforeAnyRequest() async throws {
        try publish(installerBytes: installer)

        await assertRefused(release(), keys: [], with: .verificationNotConfigured)
        XCTAssertEqual(StubURLProtocol.requestedURLs, [])
    }

    func testInvalidKeyEntryRefusesBeforeAnyRequest() async throws {
        try publish(installerBytes: installer)
        let p384 = P384.Signing.PrivateKey().publicKey.derRepresentation.base64EncodedString()

        for keys in [[base64Key(keyA), "not base64"], [base64Key(keyA), p384], [""]] {
            await assertRefused(release(), keys: keys, with: .verificationNotConfigured)
        }
        XCTAssertEqual(StubURLProtocol.requestedURLs, [])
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
    func testEmptyListIsNotConfigured() {
        XCTAssertNil(ReleaseSigningKey.publicKeys(from: []))
    }

    func testTwoP256KeysParse() {
        let keys = ReleaseSigningKey.publicKeys(from: [base64Key(P256.Signing.PrivateKey()), base64Key(P256.Signing.PrivateKey())])
        XCTAssertEqual(keys?.count, 2)
    }

    func testAnyInvalidEntryDisablesTheList() {
        let valid = base64Key(P256.Signing.PrivateKey())
        let p384 = P384.Signing.PrivateKey().publicKey.derRepresentation.base64EncodedString()

        XCTAssertNil(ReleaseSigningKey.publicKeys(from: [valid, "not base64"]))
        XCTAssertNil(ReleaseSigningKey.publicKeys(from: [valid, p384]))
        XCTAssertNil(ReleaseSigningKey.publicKeys(from: [valid, ""]))
    }

    /// Empty until the release keys are pinned (docs/RELEASING.md). Until then,
    /// downloads fail closed. Once set, every entry must be a distinct P-256
    /// key, or a bad paste would silently turn update downloads off.
    func testPinnedListIsEmptyOrDistinctP256Keys() {
        let pinned = ReleaseSigningKey.publicKeysBase64
        guard !pinned.isEmpty else {
            XCTAssertNil(ReleaseSigningKey.publicKeys(from: pinned))
            return
        }
        XCTAssertEqual(ReleaseSigningKey.publicKeys(from: pinned)?.count, pinned.count)
        XCTAssertEqual(Set(pinned).count, pinned.count, "a key is pinned twice")
    }

    /// The Windows app must pin the same keys, in the same order.
    func testPinnedListMatchesTheWindowsApp() throws {
        var repo = URL(fileURLWithPath: #filePath)
        for _ in 0..<7 { repo.deleteLastPathComponent() } // macos/GUI/Packages/Data/Tests/DataTests/<file>
        let file = repo.appendingPathComponent("windows/GUI/src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs")
        let source = try String(contentsOf: file, encoding: .utf8)

        XCTAssertEqual(try Self.pinnedList(in: source, declaration: "PublicKeysBase64 ="), ReleaseSigningKey.publicKeysBase64)
    }

    /// The quoted strings of the list literal that follows `declaration`,
    /// skipping comment lines.
    static func pinnedList(in source: String, declaration: String) throws -> [String] {
        let start = try XCTUnwrap(source.range(of: declaration), "no \(declaration) in the source")
        let rest = source[start.upperBound...]
        let open = try XCTUnwrap(rest.firstIndex(of: "["))
        let close = try XCTUnwrap(rest[open...].firstIndex(of: "]"))
        return rest[rest.index(after: open)..<close]
            .split(whereSeparator: \.isNewline)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .flatMap { line in line.split(separator: "\"", omittingEmptySubsequences: false).enumerated().compactMap { $0.offset % 2 == 1 ? String($0.element) : nil } }
    }
}
