using System.Net;
using System.Security.Cryptography;
using System.Text;
using OpsekHardening.Data.Updates;
using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Data.Tests;

public sealed class ReleaseUpdateVerificationTests : IDisposable
{
    private readonly ECDsa _key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
    private readonly byte[] _installer = Encoding.UTF8.GetBytes("zip payload");
    private readonly string _downloads = Path.Combine(Path.GetTempPath(), $"opsek-dl-{Guid.NewGuid():N}");

    private static readonly ReleaseInstaller Installer = new(
        "OpsekHardening-1.1.0-win-x64.zip",
        new Uri("https://dl.example/OpsekHardening-1.1.0-win-x64.zip"),
        new Uri("https://dl.example/SHA256SUMS"),
        new Uri("https://dl.example/SHA256SUMS.sig"));

    public ReleaseUpdateVerificationTests() => Directory.CreateDirectory(_downloads);

    public void Dispose()
    {
        _key.Dispose();
        Directory.Delete(_downloads, recursive: true);
    }

    private byte[] PublicKey => _key.ExportSubjectPublicKeyInfo();

    private static string Hex(byte[] data) => Convert.ToHexString(SHA256.HashData(data)).ToLowerInvariant();

    private byte[] Sign(byte[] data, ECDsa? signer = null) =>
        (signer ?? _key).SignData(data, HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence);

    private static byte[] Sums(params string[] lines) => Encoding.UTF8.GetBytes(string.Join("\n", lines) + "\n");

    // Verifier

    [Fact]
    public void SignedDigest_ReturnsTheListedDigest()
    {
        var sums = Sums($"{Hex(_installer)}  OpsekHardening-1.1.0-win-x64.zip", $"{new string('a', 64)}  other.dmg");

        var digest = ReleaseChecksumVerifier.SignedDigest(Installer.Name, sums, Sign(sums), PublicKey);

        Assert.Equal(Hex(_installer), digest);
    }

    [Fact]
    public void SignedDigest_AcceptsBinaryMarkerAndCrLf()
    {
        var sums = Encoding.UTF8.GetBytes($"{Hex(_installer).ToUpperInvariant()} *{Installer.Name}\r\n");

        Assert.Equal(Hex(_installer), ReleaseChecksumVerifier.SignedDigest(Installer.Name, sums, Sign(sums), PublicKey));
    }

    [Fact]
    public void SignedDigest_OtherKey_IsBadSignature()
    {
        var sums = Sums($"{Hex(_installer)}  {Installer.Name}");
        using var other = ECDsa.Create(ECCurve.NamedCurves.nistP256);

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Installer.Name, sums, Sign(sums, other), PublicKey));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
        Assert.True(ex.IsTamperSignal);
    }

    [Fact]
    public void SignedDigest_EditedChecksums_IsBadSignature()
    {
        var signed = Sums($"{Hex(_installer)}  {Installer.Name}");
        var edited = Sums($"{new string('b', 64)}  {Installer.Name}");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Installer.Name, edited, Sign(signed), PublicKey));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
    }

    [Fact]
    public void SignedDigest_GarbageSignature_IsBadSignature()
    {
        var sums = Sums($"{Hex(_installer)}  {Installer.Name}");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Installer.Name, sums, Encoding.UTF8.GetBytes("nope"), PublicKey));
        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void SignedDigest_MissingOrDuplicateEntry_IsAssetNotListed(bool duplicate)
    {
        var sums = duplicate
            ? Sums($"{Hex(_installer)}  {Installer.Name}", $"{new string('c', 64)}  {Installer.Name}")
            : Sums($"{Hex(_installer)}  OpsekHardening-1.0.0-win-x64.zip");

        var ex = Assert.Throws<UpdateDownloadException>(() =>
            ReleaseChecksumVerifier.SignedDigest(Installer.Name, sums, Sign(sums), PublicKey));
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

    [Fact]
    public void Parse_PicksArchitectureInstallerAndSignedChecksums_IgnoresHtmlUrl()
    {
        using var client = new HttpClient(new MapHandler([]));
        var service = Service(client, PublicKey);
        var json = """
        {
          "tag_name": "v1.1.0",
          "html_url": "https://attacker.example/phish",
          "assets": [
            { "name": "OpsekHardening-1.1.0-win-arm64.zip", "browser_download_url": "https://dl.example/arm.zip" },
            { "name": "OpsekHardening-1.1.0-win-x64.zip", "browser_download_url": "https://dl.example/x64.zip" },
            { "name": "OpsekHardening-1.1.0.dmg", "browser_download_url": "https://dl.example/mac.dmg" },
            { "name": "SHA256SUMS", "browser_download_url": "https://dl.example/SHA256SUMS" },
            { "name": "SHA256SUMS.sig", "browser_download_url": "https://dl.example/SHA256SUMS.sig" }
          ]
        }
        """;

        var result = service.Parse(json);

        Assert.Equal("https://github.com/Opsek/opsek-hardening/releases/tag/v1.1.0", result.ReleaseUrl?.ToString());
        Assert.Equal("OpsekHardening-1.1.0-win-x64.zip", result.Installer?.Name);
        Assert.Equal("https://dl.example/SHA256SUMS", result.Installer?.ChecksumsUrl?.ToString());
        Assert.Equal("https://dl.example/SHA256SUMS.sig", result.Installer?.SignatureUrl?.ToString());
    }

    [Fact]
    public void Parse_NoHttpsInstaller_HasNoInstaller()
    {
        using var client = new HttpClient(new MapHandler([]));
        var json = """
        { "tag_name": "1.1.0", "assets": [ { "name": "OpsekHardening-win-x64.zip", "browser_download_url": "http://dl.example/x.zip" } ] }
        """;

        Assert.Null(Service(client, PublicKey).Parse(json).Installer);
    }

    // Download

    private GitHubUpdateService Service(HttpClient client, byte[]? key) =>
        new(client, "Opsek/opsek-hardening", "1.0.0", key, _downloads, "win-x64");

    private Dictionary<string, (HttpStatusCode, byte[])> Publish(byte[] served, byte[]? listed = null)
    {
        var sums = Sums($"{Hex(listed ?? served)}  {Installer.Name}");
        return new()
        {
            ["https://dl.example/SHA256SUMS"] = (HttpStatusCode.OK, sums),
            ["https://dl.example/SHA256SUMS.sig"] = (HttpStatusCode.OK, Sign(sums)),
            ["https://dl.example/OpsekHardening-1.1.0-win-x64.zip"] = (HttpStatusCode.OK, served),
        };
    }

    [Fact]
    public async Task Download_VerifiedInstaller_IsSavedWithoutOverwriting()
    {
        using var client = new HttpClient(new MapHandler(Publish(_installer)));
        await File.WriteAllTextAsync(Path.Combine(_downloads, Installer.Name), "older");

        var path = await Service(client, PublicKey).DownloadVerifiedAsync(Installer);

        Assert.Equal("OpsekHardening-1.1.0-win-x64 (2).zip", Path.GetFileName(path));
        Assert.Equal(_installer, await File.ReadAllBytesAsync(path));
    }

    [Fact]
    public async Task Download_TamperedInstaller_IsRejectedAndNotSaved()
    {
        using var client = new HttpClient(new MapHandler(Publish(Encoding.UTF8.GetBytes("swapped"), _installer)));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, PublicKey).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.ChecksumMismatch, ex.Failure);
        Assert.Empty(Directory.GetFiles(_downloads));
    }

    [Fact]
    public async Task Download_OtherKey_IsBadSignature()
    {
        using var client = new HttpClient(new MapHandler(Publish(_installer)));
        using var other = ECDsa.Create(ECCurve.NamedCurves.nistP256);

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, other.ExportSubjectPublicKeyInfo()).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.BadSignature, ex.Failure);
        Assert.Empty(Directory.GetFiles(_downloads));
    }

    [Fact]
    public async Task Download_MissingSignatureAsset_IsUnsigned()
    {
        var map = Publish(_installer);
        map.Remove("https://dl.example/SHA256SUMS.sig");
        using var client = new HttpClient(new MapHandler(map));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, PublicKey).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.UnsignedRelease, ex.Failure);
        Assert.True(ex.IsTamperSignal);
    }

    [Fact]
    public async Task Download_ReleaseWithoutChecksums_IsUnsigned()
    {
        using var client = new HttpClient(new MapHandler(Publish(_installer)));

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, PublicKey).DownloadVerifiedAsync(Installer with { ChecksumsUrl = null }));

        Assert.Equal(UpdateDownloadFailure.UnsignedRelease, ex.Failure);
    }

    [Fact]
    public async Task Download_NoPinnedKey_RefusesBeforeAnyRequest()
    {
        var handler = new MapHandler(Publish(_installer));
        using var client = new HttpClient(handler);

        var ex = await Assert.ThrowsAsync<UpdateDownloadException>(() =>
            Service(client, null).DownloadVerifiedAsync(Installer));

        Assert.Equal(UpdateDownloadFailure.VerificationNotConfigured, ex.Failure);
        Assert.Empty(handler.Requested);
    }

    [Theory]
    [InlineData("../../AppData/Roaming/Microsoft/Windows/Start Menu/x.zip", "x.zip")]
    [InlineData("..\\..\\evil.exe", "evil.exe")]
    [InlineData("..", "")]
    public void SafeFileName_KeepsOnlyTheFileName(string name, string expected)
    {
        Assert.Equal(expected, GitHubUpdateService.SafeFileName(name));
    }

    [Fact]
    public void PinnedKey_IsEmptyOrAP256Key()
    {
        // Empty until the release key is pinned (docs/RELEASING.md); downloads
        // fail closed meanwhile. Once set it must import as P-256, or a bad
        // paste would silently turn update downloads off.
        if (ReleaseSigningKey.PublicKeyBase64.Length == 0)
        {
            Assert.Null(ReleaseSigningKey.PublicKeyDer);
            return;
        }

        var der = Assert.IsType<byte[]>(ReleaseSigningKey.PublicKeyDer);
        using var key = ECDsa.Create();
        key.ImportSubjectPublicKeyInfo(der, out _);
        Assert.Equal(256, key.KeySize);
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
