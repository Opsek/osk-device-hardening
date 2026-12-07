using System.Security.Cryptography;
using System.Text;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Updates;

/// <summary>
/// Verifies a downloaded release file against the release's SHA256SUMS.
/// SHA256SUMS.sig authenticates that file: an ECDSA P-256 signature over
/// SHA-256, in DER form, made with one of the release keys pinned in
/// <see cref="ReleaseSigningKey"/>. See docs/RELEASING.md.
/// </summary>
internal static class ReleaseChecksumVerifier
{
    /// <summary>Checks that the signature over <paramref name="checksums"/> verifies
    /// under one of <paramref name="publicKeysDer"/>, then returns the lowercase SHA-256
    /// hex the signed file lists for exactly <paramref name="assetName"/>.</summary>
    public static string SignedDigest(
        string assetName,
        byte[] checksums,
        byte[] signature,
        IReadOnlyList<byte[]> publicKeysDer)
    {
        if (!publicKeysDer.Any(key => SignatureIsValid(checksums, signature, key)))
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.BadSignature);
        }

        var digests = Parse(Encoding.UTF8.GetString(checksums));
        // Missing, or listed twice: either way the signed file does not name
        // one digest for this installer.
        if (!digests.TryGetValue(assetName, out var entries) || entries.Count != 1)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.AssetNotListed);
        }

        return entries[0];
    }

    /// <summary>Throws ChecksumMismatch unless the file hashes to <paramref name="expectedDigest"/>.</summary>
    public static async Task VerifyFileAsync(string path, string expectedDigest, CancellationToken ct = default)
    {
        string actual;
        try
        {
            actual = await Sha256HexAsync(path, ct);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.FileSystem, ex.Message);
        }

        if (!string.Equals(actual, expectedDigest, StringComparison.OrdinalIgnoreCase))
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.ChecksumMismatch);
        }
    }

    /// <summary>Parses sha256sum and shasum lines: 64 hex digits, a space, an optional
    /// second space or '*', then the name. Malformed lines are ignored.</summary>
    public static Dictionary<string, List<string>> Parse(string text)
    {
        var result = new Dictionary<string, List<string>>(StringComparer.Ordinal);
        foreach (var raw in text.Split('\n'))
        {
            var line = raw.TrimEnd('\r');
            if (line.Length < 66 || line[64] != ' ')
            {
                continue;
            }

            var digest = line[..64].ToLowerInvariant();
            if (!digest.All(Uri.IsHexDigit))
            {
                continue;
            }

            var name = line[65..];
            if (name.StartsWith(' ') || name.StartsWith('*'))
            {
                name = name[1..];
            }

            if (name.Length == 0)
            {
                continue;
            }

            if (!result.TryGetValue(name, out var list))
            {
                result[name] = list = [];
            }

            list.Add(digest);
        }

        return result;
    }

    public static async Task<string> Sha256HexAsync(string path, CancellationToken ct = default)
    {
        await using var stream = File.OpenRead(path);
        var hash = await SHA256.HashDataAsync(stream, ct);
        return Convert.ToHexString(hash).ToLowerInvariant();
    }

    private static bool SignatureIsValid(byte[] data, byte[] signature, byte[] publicKeyDer)
    {
        try
        {
            using var key = ECDsa.Create();
            key.ImportSubjectPublicKeyInfo(publicKeyDer, out _);
            return key.KeySize == 256 && key.VerifyData(
                data,
                signature,
                HashAlgorithmName.SHA256,
                DSASignatureFormat.Rfc3279DerSequence);
        }
        catch (CryptographicException)
        {
            return false;
        }
    }
}
