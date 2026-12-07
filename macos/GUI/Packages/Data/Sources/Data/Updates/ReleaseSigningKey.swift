import Foundation
import CryptoKit

/// Public halves of the Opsek release signing keys (ECDSA P-256), as base64
/// SubjectPublicKeyInfo DER, one per maintainer YubiKey. The app trusts a
/// downloaded installer only when the release's `SHA256SUMS.sig` verifies
/// under one of these keys. See `docs/RELEASING.md`.
///
/// The Windows app pins the same list in `ReleaseSigningKey.cs`. The two
/// lists must stay identical, in the same order; the tests compare them.
///
/// While the list is empty, or if any entry is not a P-256 public key, the
/// app refuses every download, and `package-dmg.sh` refuses to build a DMG
/// while it is empty.
enum ReleaseSigningKey {
    static let publicKeysBase64: [String] = [
        "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEte0B2axf5BJG/wrhdHhC8x7bYDAiiCPdO3kjbMxBLN0oACAhpvyqdW1K/6D/XzG8JbMZ0bW+E788qxglk5ba9g==", // YubiKey 1
        "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEqneI7RvtTsG6kK/WwBfTtPk4Ary8LHygGMDsgCKaJZS+WUuuGpuwYephcQBeaq5kGHTnI0aj9iDI1lZz/Kfuvg==", // YubiKey 2
    ]

    /// The keys of `base64Keys`, or nil when the list is empty or any entry
    /// is not a base64 P-256 SubjectPublicKeyInfo.
    static func publicKeys(from base64Keys: [String]) -> [P256.Signing.PublicKey]? {
        guard !base64Keys.isEmpty else { return nil }
        var keys: [P256.Signing.PublicKey] = []
        for entry in base64Keys {
            guard let der = Data(base64Encoded: entry),
                  let key = try? P256.Signing.PublicKey(derRepresentation: der)
            else { return nil }
            keys.append(key)
        }
        return keys
    }
}
