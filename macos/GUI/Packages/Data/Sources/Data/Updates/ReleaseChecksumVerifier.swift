import Foundation
import CryptoKit
import Domain

/// Verifies a downloaded release file against the release's `SHA256SUMS`,
/// itself authenticated by `SHA256SUMS.sig`: an ECDSA P-256 / SHA-256
/// signature (DER) made with one of the release keys pinned in
/// `ReleaseSigningKey`. See `docs/RELEASING.md` for the producing side.
enum ReleaseChecksumVerifier {
    /// Checks that the signature over `checksums` verifies under one of
    /// `publicKeys`, then returns the lowercase SHA-256 hex the signed file
    /// lists for exactly `assetName`.
    static func signedDigest(
        for assetName: String,
        checksums: Data,
        signature: Data,
        publicKeys: [P256.Signing.PublicKey]
    ) throws -> String {
        guard
            let ecdsa = try? P256.Signing.ECDSASignature(derRepresentation: signature),
            publicKeys.contains(where: { $0.isValidSignature(ecdsa, for: checksums) })
        else {
            throw UpdateDownloadError.badSignature
        }

        guard let text = String(data: checksums, encoding: .utf8) else {
            throw UpdateDownloadError.badSignature
        }
        let digests = parse(text)
        guard let entries = digests[assetName], entries.count == 1, let digest = entries.first else {
            // Missing, or listed twice: either way the signed file does not
            // name one digest for this installer.
            throw UpdateDownloadError.assetNotListed
        }
        return digest
    }

    /// Throws `checksumMismatch` unless the file hashes to `expectedDigest`.
    static func verifyFile(at url: URL, expectedDigest: String) throws {
        let actual: String
        do {
            actual = try sha256Hex(ofFileAt: url)
        } catch {
            throw UpdateDownloadError.fileSystem(message: error.localizedDescription)
        }
        guard actual == expectedDigest.lowercased() else {
            throw UpdateDownloadError.checksumMismatch
        }
    }

    /// `sha256sum` / `shasum -a 256` lines: `<64 hex> <space><space or *><name>`.
    /// Malformed lines are ignored. A name maps to every digest listed for it.
    static func parse(_ text: String) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            guard line.count >= 66 else { continue }
            let digest = String(line.prefix(64)).lowercased()
            guard digest.allSatisfy({ $0.isHexDigit }) else { continue }
            let rest = line.dropFirst(64)
            guard rest.first == " " else { continue }
            var name = rest.dropFirst()
            if name.first == " " || name.first == "*" { name = name.dropFirst() }
            guard !name.isEmpty else { continue }
            result[String(name), default: []].append(digest)
        }
        return result
    }

    static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
