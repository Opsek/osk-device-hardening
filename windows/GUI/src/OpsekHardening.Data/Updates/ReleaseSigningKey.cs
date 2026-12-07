namespace OpsekHardening.Data.Updates;

/// <summary>
/// Public halves of the Opsek release signing keys (ECDSA P-256), as base64
/// SubjectPublicKeyInfo DER, one per maintainer YubiKey. The app trusts a
/// downloaded installer only when the release's SHA256SUMS.sig verifies under
/// one of these keys. See docs/RELEASING.md.
///
/// The macOS app pins the same list in ReleaseSigningKey.swift. The two lists
/// must stay identical, in the same order; the tests compare them.
///
/// While the list is empty, or if any entry is not a P-256 public key, the app
/// refuses every download, and a Release build of OpsekHardening.App fails while
/// it is empty.
/// </summary>
public static class ReleaseSigningKey
{
    public static readonly IReadOnlyList<string> PublicKeysBase64 =
    [
        "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEte0B2axf5BJG/wrhdHhC8x7bYDAiiCPdO3kjbMxBLN0oACAhpvyqdW1K/6D/XzG8JbMZ0bW+E788qxglk5ba9g==", // YubiKey 1
        "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEqneI7RvtTsG6kK/WwBfTtPk4Ary8LHygGMDsgCKaJZS+WUuuGpuwYephcQBeaq5kGHTnI0aj9iDI1lZz/Kfuvg==", // YubiKey 2
    ];

    /// <summary>DER prefix of every P-256 SubjectPublicKeyInfo with an uncompressed
    /// point: SEQUENCE, AlgorithmIdentifier (id-ecPublicKey, prime256v1), BIT STRING
    /// of 66 bytes. The 65 point bytes follow.</summary>
    private static readonly byte[] P256SpkiPrefix = Convert.FromHexString(
        "3059301306072A8648CE3D020106082A8648CE3D030107034200");

    /// <summary>The keys of <paramref name="base64Keys"/> as SubjectPublicKeyInfo DER,
    /// or null when the list is empty or any entry is not a base64 P-256 public key.</summary>
    public static IReadOnlyList<byte[]>? Decode(IReadOnlyList<string> base64Keys)
    {
        if (base64Keys.Count == 0)
        {
            return null;
        }

        var keys = new List<byte[]>(base64Keys.Count);
        foreach (var entry in base64Keys)
        {
            var buffer = new byte[entry.Length];
            if (!Convert.TryFromBase64String(entry, buffer, out var written) || !IsP256(buffer.AsSpan(0, written)))
            {
                return null;
            }

            keys.Add(buffer[..written]);
        }

        return keys;
    }

    private static bool IsP256(ReadOnlySpan<byte> der)
    {
        if (der.Length != P256SpkiPrefix.Length + 65 || !der.StartsWith(P256SpkiPrefix))
        {
            return false;
        }

        try
        {
            using var key = System.Security.Cryptography.ECDsa.Create();
            key.ImportSubjectPublicKeyInfo(der, out var read);
            return read == der.Length;
        }
        catch (System.Security.Cryptography.CryptographicException)
        {
            return false;
        }
    }
}
