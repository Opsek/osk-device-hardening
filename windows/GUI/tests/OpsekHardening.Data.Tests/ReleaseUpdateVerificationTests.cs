using System.Net;
using System.Security.Cryptography;
using System.Text;
using OpsekHardening.Data.Updates;
using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Data.Tests;

public sealed class ReleaseUpdateVerificationTests : IDisposable
{
    private const string Name = "OpsekHardening-1.1.0-win-x64.msi";

    private readonly ECDsa _keyA = ECDsa.Create(ECCurve.NamedCurves.nistP256);
    private readonly ECDsa _keyB = ECDsa.Create(ECCurve.NamedCurves.nistP256);
    private readonly byte[] _installer = Encoding.UTF8.GetBytes("msi payload");
    private readonly string _downloads = Path.Combine(Path.GetTempPath(), $"opsek-dl-{Guid.NewGuid():N}");

    private static readonly ReleaseInstaller Installer = Release("1.1.0", Name);

    public ReleaseUpdateVerificationTests() => Directory.CreateDirectory(_downloads);

    public void Dispose()
    {
        _keyA.Dispose();
        _keyB.Dispose();
        Directory.Delete(_downloads, recursive: true);
    }

    private static ReleaseInstaller Release(string version, string name) => new(
        version,
        name,
        new Uri($"https://dl.example/{name}"),
        new Uri("https://dl.example/SHA256SUMS"),
        new Uri("https://dl.example/SHA256SUMS.sig"));

    private static string Base64Key(ECDsa key) => Convert.ToBase64String(key.ExportSubjectPublicKeyInfo());

    private string[] Pinned => [Base64Key(_keyA), Base64Key(_keyB)];

    private IReadOnlyList<byte[]> PinnedDer => ReleaseSigningKey.Decode(Pinned)!;

    private static string Hex(byte[] data) => Convert.ToHexString(SHA256.HashData(data)).ToLowerInvariant();

    private static byte[] Sign(byte[] data, ECDsa signer) =>
        signer.SignData(data, HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence);

    private static byte[] Sums(params string[] lines) => Encoding.UTF8.GetBytes(string.Join("\n", lines) + "\n");

    // Verifier

    [Fact]
    public void SignedDigest_UnderFirstPinnedKey_Verifies()
    {
        var sums = Sums($"{Hex(_installer)}  {Name}", $"{new string('a', 64)}  other.dmg");

        var digest = ReleaseChecksumVerifier.SignedDigest(Name, sums, Sign(sums, _keyA), PinnedDer);

        Assert.Equal(Hex(_installer), digest);
    }

    [Fact]
    public void SignedDigest_UnderSecondPinnedKey_Verifies()
    {
        var sums = Sums($"{Hex(_installer)}  {Name}");

        Assert.Equal(Hex(_installer), ReleaseChecksumVerifier.SignedDigest(Name, sums, Sign(sums, _keyB), PinnedDer));
    }

    [Fact]
    public void SignedDigest_UnderAThirdKey_IsBadSignature()
    {
        var sums = Sums($"{Hex(_installer)}  {Name}");
        using var other = ECDsa.Create(ECCurve.NamedCurves.nistP256);

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Name, sums, Sign(sums, other), PinnedDer));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
        Assert.True(ex.IsTamperSignal);
    }

    [Fact]
    public void SignedDigest_NoKey_IsBadSignature()
    {
        var sums = Sums($"{Hex(_installer)}  {Name}");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Name, sums, Sign(sums, _keyA), []));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
    }

    /// <summary>Made with the commands in docs/RELEASING.md: <c>openssl pkey -pubin
    /// -in key.pem -outform DER | openssl base64 -A</c> for the key, <c>openssl dgst
    /// -sha256 -sign</c> for the signature. The macOS tests check the same vector.</summary>
    [Fact]
    public void SignedDigest_OpenSslVector_Verifies()
    {
        var sums = Encoding.UTF8.GetBytes("d95baf23a075420d6117ed0c7e5fb4b214b94c5f4e98e81aad10a9e60a22bafd  OpsekHardening-1.0.0.dmg\n");
        var signature = Convert.FromBase64String("MEUCIQDHRue8OF+6qyRQWtR+80BlSt4Fgdg9ENGIbPq9xqJsPQIgVY2LpRnFkNHnRXFTxwpfvh/aCxSTx43MFdDi1RGqQMw=");
        var keys = ReleaseSigningKey.Decode([
            Base64Key(_keyA),
            "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEu/PppZfznqW7jRl8DpmKcCr7btwH/Q6zc99jtl8FYapthIlrajD9z+FDgxAozUe1VQKEPoe0B5nzpKqGE4YrQA==",
        ]);

        Assert.NotNull(keys);
        Assert.Equal(
            "d95baf23a075420d6117ed0c7e5fb4b214b94c5f4e98e81aad10a9e60a22bafd",
            ReleaseChecksumVerifier.SignedDigest("OpsekHardening-1.0.0.dmg", sums, signature, keys));
    }

    [Fact]
    public void SignedDigest_AcceptsBinaryMarkerAndCrLf()
    {
        var sums = Encoding.UTF8.GetBytes($"{Hex(_installer).ToUpperInvariant()} *{Name}\r\n");

        Assert.Equal(Hex(_installer), ReleaseChecksumVerifier.SignedDigest(Name, sums, Sign(sums, _keyA), PinnedDer));
    }

    [Fact]
    public void SignedDigest_EditedChecksums_IsBadSignature()
    {
        var signed = Sums($"{Hex(_installer)}  {Name}");
        var edited = Sums($"{new string('b', 64)}  {Name}");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Name, edited, Sign(signed, _keyA), PinnedDer));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
    }

    [Fact]
    public void SignedDigest_GarbageSignature_IsBadSignature()
    {
        var sums = Sums($"{Hex(_installer)}  {Name}");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Name, sums, Encoding.UTF8.GetBytes("nope"), PinnedDer));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
    }

    /// <summary>The signed list must name the installer exactly: another version, a
    /// path prefix, a different case or a duplicate entry does not count.</summary>
    [Theory]
    [InlineData("OpsekHardening-1.0.0-win-x64.msi", false)]
    [InlineData("./OpsekHardening-1.1.0-win-x64.msi", false)]
    [InlineData("opsekhardening-1.1.0-win-x64.msi", false)]
    [InlineData("OpsekHardening-1.1.0-win-x64.msi ", false)]
    [InlineData(Name, true)]
    public void SignedDigest_WithoutTheExactNameOnce_IsAssetNotListed(string listed, bool duplicate)
    {
        var sums = duplicate
            ? Sums($"{Hex(_installer)}  {Name}", $"{new string('c', 64)}  {Name}")
            : Sums($"{Hex(_installer)}  {listed}");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Name, sums, Sign(sums, _keyA), PinnedDer));
        Assert.Equal(UpdateDownloadFailure.AssetNotListed, ex.Failure);
    }

    [Fact]
    public async Task VerifyFile_MatchMismatchAndMissing()
    {
        var file = Path.Combine(_downloads, "f.bin");
        await File.WriteAllBytesAsync(file, _installer);

        await ReleaseChecksumVerifier.VerifyFileAsync(file, Hex(_installer));
        var mismatch = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.VerifyFileAsync(file, new string('0', 64)));
        Assert.Equal(UpdateDownloadFailure.ChecksumMismatch, mismatch.Failure);
        var missing = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.VerifyFileAsync(Path.Combine(_downloads, "absent"), Hex(_installer)));
        Assert.Equal(UpdateDownloadFailure.FileSystem, missing.Failure);
    }

    // Release parsing

    [Theory]
    [InlineData("win-x64", "https://dl.example/x64.msi")]
    [InlineData("win-arm64", "https://dl.example/arm.msi")]
    public void Parse_PicksTheInstallerNamedForTagAndArchitecture_IgnoresHtmlUrl(string architecture, string expectedUrl)
    {
        using var client = new HttpClient(new MapHandler([]));
        var service = new GitHubUpdateService(client, "Opsek/osk-device-hardening", "1.0.0", Pinned, _downloads, architecture);
        var json = """
        {
          "tag_name": "v1.1.0",
          "html_url": "https://attacker.example/phish",
          "assets": [
            { "name": "OpsekHardening-1.0.0-win-x64.msi", "browser_download_url": "https://dl.example/old-x64.msi" },
            { "name": "OpsekHardening-1.1.0-win-x64.zip", "browser_download_url": "https://dl.example/x64.zip" },
            { "name": "OpsekHardening-1.1.0-win-arm64.msi", "browser_download_url": "https://dl.example/arm.msi" },
            { "name": "OpsekHardening-1.1.0-win-x64.msi", "browser_download_url": "https://dl.example/x64.msi" },
            { "name": "OpsekHardening-1.1.0.dmg", "browser_download_url": "https://dl.example/mac.dmg" },
            { "name": "SHA256SUMS", "browser_download_url": "https://dl.example/SHA256SUMS" },
            { "name": "SHA256SUMS.sig", "browser_download_url": "https://dl.example/SHA256SUMS.sig" }
          ]
        }
        """;

        var result = service.Parse(json);

        Assert.Equal("https://github.com/Opsek/osk-device-hardening/releases/tag/v1.1.0", result.ReleaseUrl?.ToString());
        Assert.Equal("1.1.0", result.Installer?.Version);
        Assert.Equal($"OpsekHardening-1.1.0-{architecture}.msi", result.Installer?.Name);
        Assert.Equal(expectedUrl, result.Installer?.Url.ToString());
        Assert.Equal("https://dl.example/SHA256SUMS", result.Installer?.ChecksumsUrl?.ToString());
        Assert.Equal("https://dl.example/SHA256SUMS.sig", result.Installer?.SignatureUrl?.ToString());
    }

    /// <summary>Only OpsekHardening-&lt;tag version&gt;-&lt;architecture&gt;.msi counts.</summary>
    [Theory]
    [InlineData("v1.1.0", "OpsekHardening-1.0.0-win-x64.msi")]
    [InlineData("v1.1.0", "OpsekHardening-win-x64.msi")]
    [InlineData("v1.1.0", "OpsekHardening-1.1.0-win-x64.zip")]
    [InlineData("v1.1.0", "OpsekHardening-1.1.0-win-x64.exe")]
    [InlineData("v1.1.0", "OpsekHardening-1.1.0-win-arm64.msi")]
    [InlineData("v1.1.0", "opsekhardening-1.1.0-win-x64.msi")]
    [InlineData("v9/OpsekHardening-1.0.0", "OpsekHardening-9/OpsekHardening-1.0.0-win-x64.msi")]
    [InlineData("v1.1.0-beta", "OpsekHardening-1.1.0-beta-win-x64.msi")]
    [InlineData("vv1.1.0", "OpsekHardening-v1.1.0-win-x64.msi")]
    [InlineData("", "OpsekHardening--win-x64.msi")]
    public void Parse_InstallerNotNamedForTheTag_HasNoInstaller(string tag, string assetName)
    {
        using var client = new HttpClient(new MapHandler([]));
        var json = $$"""
        { "tag_name": "{{tag}}", "assets": [ { "name": "{{assetName}}", "browser_download_url": "https://dl.example/x.msi" } ] }
        """;

        Assert.Null(Service(client, Pinned).Parse(json).Installer);
    }

    [Fact]
    public void Parse_NoHttpsInstaller_HasNoInstaller()
    {
        using var client = new HttpClient(new MapHandler([]));
        var json = """
        { "tag_name": "1.1.0", "assets": [ { "name": "OpsekHardening-1.1.0-win-x64.msi", "browser_download_url": "http://dl.example/x.msi" } ] }
        """;

        Assert.Null(Service(client, Pinned).Parse(json).Installer);
    }

    [Fact]
    public void InstallerName_FollowsTheTagVersion()
    {
        Assert.Equal("1.2.3", GitHubUpdateService.ReleaseVersion("v1.2.3"));
        Assert.Equal("1.2.3", GitHubUpdateService.ReleaseVersion("1.2.3"));
        Assert.Equal("OpsekHardening-1.2.3-win-arm64.msi", GitHubUpdateService.InstallerName("1.2.3", "win-arm64"));
        Assert.Null(GitHubUpdateService.ReleaseVersion("v"));
        Assert.Null(GitHubUpdateService.ReleaseVersion("v1..2"));
        Assert.Null(GitHubUpdateService.InstallerName("1.2.3/../x", "win-x64"));
        Assert.Null(GitHubUpdateService.InstallerName("1.2.٣", "win-x64"));
        Assert.Null(GitHubUpdateService.InstallerName("", "win-x64"));
    }

    // Download

    private GitHubUpdateService Service(HttpClient client, IReadOnlyList<string> keys) =>
        new(client, "Opsek/osk-device-hardening", "1.0.0", keys, _downloads, "win-x64");

    private Dictionary<string, (HttpStatusCode, byte[])> Publish(
        byte[] served,
        byte[]? listed = null,
        ECDsa? signer = null,
        string assetName = Name,
        string listedName = Name)
    {
        var sums = Sums($"{Hex(listed ?? served)}  {listedName}");
        return new()
        {
            ["https://dl.example/SHA256SUMS"] = (HttpStatusCode.OK, sums),
            ["https://dl.example/SHA256SUMS.sig"] = (HttpStatusCode.OK, Sign(sums, signer ?? _keyA)),
            [$"https://dl.example/{assetName}"] = (HttpStatusCode.OK, served),
        };
    }

    [Fact]
    public async Task Download_SignedByEitherPinnedKey_IsSavedWithoutOverwriting()
    {
        await File.WriteAllTextAsync(Path.Combine(_downloads, Name), "older");

        foreach (var (signer, expected) in new[] { (_keyA, "OpsekHardening-1.1.0-win-x64 (2).msi"), (_keyB, "OpsekHardening-1.1.0-win-x64 (3).msi") })
        {
            using var client = new HttpClient(new MapHandler(Publish(_installer, signer: signer)));

            var path = await Service(client, Pinned).DownloadVerifiedAsync(Installer);

            Assert.Equal(expected, Path.GetFileName(path));
            Assert.Equal(_installer, await File.ReadAllBytesAsync(path));
        }
    }

    [Fact]
    public async Task Download_SignedByAThirdKey_IsBadSignature()
    {
        using var other = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        using var client = new HttpClient(new MapHandler(Publish(_installer, signer: other)));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, Pinned).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
        Assert.Empty(Directory.GetFiles(_downloads));
    }

    [Fact]
    public async Task Download_TamperedInstaller_IsRejectedAndNotSaved()
    {
        using var client = new HttpClient(new MapHandler(Publish(Encoding.UTF8.GetBytes("swapped"), _installer)));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, Pinned).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.ChecksumMismatch, ex.Failure);
        Assert.Empty(Directory.GetFiles(_downloads));
    }

    /// <summary>A signed 1.0.0 installer served under a newer tag: its signed
    /// checksums name the 1.0.0 file, not the one this release must ship.</summary>
    [Fact]
    public async Task Download_OlderSignedInstallerUnderANewerTag_IsAssetNotListed()
    {
        using var client = new HttpClient(new MapHandler(Publish(_installer, listedName: "OpsekHardening-1.0.0-win-x64.msi")));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, Pinned).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.AssetNotListed, ex.Failure);
        Assert.Empty(Directory.GetFiles(_downloads));
    }

    [Theory]
    [InlineData("1.1.0", "OpsekHardening-1.0.0-win-x64.msi")]
    [InlineData("1.1.0", "OpsekHardening-1.1.0-win-arm64.msi")]
    [InlineData("1.1.0", "OpsekHardening-1.1.0-win-x64.zip")]
    [InlineData("1.1.0-beta", "OpsekHardening-1.1.0-beta-win-x64.msi")]
    public async Task Download_InstallerNotNamedForTheVersion_IsRefusedBeforeAnyRequest(string version, string name)
    {
        var handler = new MapHandler(Publish(_installer, assetName: name, listedName: name));
        using var client = new HttpClient(handler);

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, Pinned).DownloadVerifiedAsync(Release(version, name)));

        Assert.Equal(UpdateDownloadFailure.UnsignedRelease, ex.Failure);
        Assert.Empty(handler.Requested);
    }

    [Fact]
    public async Task Download_MissingSignatureAsset_IsUnsigned()
    {
        var map = Publish(_installer);
        map.Remove("https://dl.example/SHA256SUMS.sig");
        using var client = new HttpClient(new MapHandler(map));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, Pinned).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.UnsignedRelease, ex.Failure);
        Assert.True(ex.IsTamperSignal);
    }

    [Fact]
    public async Task Download_ReleaseWithoutChecksums_IsUnsigned()
    {
        using var client = new HttpClient(new MapHandler(Publish(_installer)));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, Pinned).DownloadVerifiedAsync(Installer with { ChecksumsUrl = null }));

        Assert.Equal(UpdateDownloadFailure.UnsignedRelease, ex.Failure);
    }

    public static TheoryData<string[]> UnusableKeyLists()
    {
        using var p384 = ECDsa.Create(ECCurve.NamedCurves.nistP384);
        using var valid = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        return new()
        {
            Array.Empty<string>(),
            new[] { Base64Key(valid), "not base64" },
            new[] { Base64Key(valid), Base64Key(p384) },
            new[] { "" },
        };
    }

    [Theory]
    [MemberData(nameof(UnusableKeyLists))]
    public async Task Download_EmptyOrInvalidKeyList_RefusesBeforeAnyRequest(string[] keys)
    {
        var handler = new MapHandler(Publish(_installer));
        using var client = new HttpClient(handler);

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, keys).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.VerificationNotConfigured, ex.Failure);
        Assert.Empty(handler.Requested);
    }

    // Pinned keys

    [Fact]
    public void Decode_TwoP256Keys()
    {
        Assert.Equal(2, ReleaseSigningKey.Decode(Pinned)?.Count);
    }

    [Theory]
    [MemberData(nameof(UnusableKeyLists))]
    public void Decode_EmptyOrInvalidList_IsNull(string[] keys)
    {
        Assert.Null(ReleaseSigningKey.Decode(keys));
    }

    [Fact]
    public void PinnedList_IsEmptyOrDistinctP256Keys()
    {
        // Empty until the release keys are pinned (docs/RELEASING.md). Until
        // then, downloads fail closed. Once the keys are set, every entry must be
        // a distinct P-256 key, or a bad paste would turn update downloads off
        // without notice.
        var pinned = ReleaseSigningKey.PublicKeysBase64;
        if (pinned.Count == 0)
        {
            Assert.Null(ReleaseSigningKey.Decode(pinned));
            return;
        }

        Assert.Equal(pinned.Count, ReleaseSigningKey.Decode(pinned)?.Count);
        Assert.Equal(pinned.Count, pinned.Distinct(StringComparer.Ordinal).Count());
    }

    [Fact]
    public void PinnedList_MatchesTheMacApp()
    {
        var swift = File.ReadAllText(RepoFile("macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift"));

        Assert.Equal(PinnedList(swift, "publicKeysBase64: [String] ="), ReleaseSigningKey.PublicKeysBase64);
    }

    /// <summary>The quoted strings of the list literal that follows
    /// <paramref name="declaration"/>, skipping comment lines.</summary>
    private static List<string> PinnedList(string source, string declaration)
    {
        var start = source.IndexOf(declaration, StringComparison.Ordinal);
        Assert.True(start >= 0, $"no {declaration} in the source");
        var open = source.IndexOf('[', start + declaration.Length);
        var close = source.IndexOf(']', open);
        return source[(open + 1)..close]
            .Split('\n')
            .Where(line => !line.TrimStart().StartsWith("//", StringComparison.Ordinal))
            .SelectMany(line => line.Split('"').Where((_, index) => index % 2 == 1))
            .ToList();
    }

    private static string RepoFile(string relative)
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            var candidate = Path.Combine(dir.FullName, relative);
            if (File.Exists(candidate))
            {
                return candidate;
            }
        }

        throw new FileNotFoundException($"{relative} not found above the test output folder.");
    }

    private sealed class MapHandler(Dictionary<string, (HttpStatusCode Status, byte[] Body)> map) : HttpMessageHandler
    {
        public List<string> Requested { get; } = [];

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var url = request.RequestUri!.ToString();
            Requested.Add(url);
            var (status, body) = map.TryGetValue(url, out var hit) ? hit : (HttpStatusCode.NotFound, []);
            return Task.FromResult(new HttpResponseMessage(status) { Content = new ByteArrayContent(body) });
        }
    }
}
