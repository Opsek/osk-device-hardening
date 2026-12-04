namespace OpsekHardening.Data.Updates;

/// <summary>
/// Public half of the Opsek release signing key (ECDSA P-256), as base64
/// SubjectPublicKeyInfo DER. The app trusts a downloaded installer only when
/// the release's SHA256SUMS.sig verifies against this key.
///
/// Empty until the maintainers generate the key (see docs/RELEASING.md).
/// While it is empty the update button refuses every download. A value that is
/// not valid base64 counts as empty here; the tests reject it before release.
/// The macOS app pins the same value in
/// ReleaseSigningKey.swift; the two must stay identical.
/// </summary>
public static class ReleaseSigningKey
{
    public const string PublicKeyBase64 = "";

    public static byte[]? PublicKeyDer
    {
        get
        {
            var buffer = new byte[PublicKeyBase64.Length];
            return PublicKeyBase64.Length > 0 && Convert.TryFromBase64String(PublicKeyBase64, buffer, out var written)
                ? buffer[..written]
                : null;
        }
    }
}
