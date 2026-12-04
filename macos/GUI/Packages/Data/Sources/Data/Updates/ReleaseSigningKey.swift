import Foundation

/// Public half of the Opsek release signing key (ECDSA P-256), as base64
/// SubjectPublicKeyInfo DER. The app trusts a downloaded installer only when
/// the release's `SHA256SUMS.sig` verifies against this key.
///
/// Empty until the maintainers generate the key (see `docs/RELEASING.md`).
/// While it is empty the update button refuses every download. A value that is
/// not valid base64 counts as empty here; the tests reject it before release.
/// The Windows app pins the same value in
/// `ReleaseSigningKey.cs`; the two must stay identical.
enum ReleaseSigningKey {
    static let publicKeyBase64 = ""

    static var publicKeyDER: Data? {
        publicKeyBase64.isEmpty ? nil : Data(base64Encoded: publicKeyBase64)
    }
}
