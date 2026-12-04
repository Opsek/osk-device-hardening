using System.Net;
using System.Runtime.InteropServices;
using System.Text.Json;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Updates;

/// <summary>
/// On demand release check against the GitHub releases API. Only runs
/// from an explicit user click on the Settings page. Installers are
/// downloaded by the app and returned only once they match the release's
/// signed SHA256SUMS (see <see cref="ReleaseChecksumVerifier"/>).
/// </summary>
public sealed class GitHubUpdateService(
    HttpClient httpClient,
    string repositorySlug,
    string installedVersion,
    byte[]? signingKeyDer,
    string? downloadsDirectory,
    string architectureTag) : IUpdateService
{
    public const string ChecksumsName = "SHA256SUMS";
    public const string SignatureName = "SHA256SUMS.sig";

    private static readonly string[] InstallerExtensions = [".zip", ".msix", ".msi", ".exe"];

    /// <summary>Upper bound for the whole verified download. HttpClient.Timeout
    /// stops at the response headers, so a stalled body would hang otherwise.
    /// Generous, so a large installer on a slow link still completes.</summary>
    private static readonly TimeSpan DownloadTimeout = TimeSpan.FromMinutes(30);

    public GitHubUpdateService(HttpClient httpClient, string repositorySlug, string installedVersion)
        : this(
            httpClient,
            repositorySlug,
            installedVersion,
            ReleaseSigningKey.PublicKeyDer,
            DefaultDownloadsDirectory(),
            RuntimeInformation.OSArchitecture == Architecture.Arm64 ? "win-arm64" : "win-x64")
    {
    }

    public async Task<UpdateCheckResult> CheckAsync(CancellationToken cancellationToken = default)
    {
        using var request = new HttpRequestMessage(
            HttpMethod.Get,
            $"https://api.github.com/repos/{repositorySlug}/releases/latest");
        request.Headers.UserAgent.ParseAdd("OpsekHardening-Windows");
        request.Headers.Accept.ParseAdd("application/vnd.github+json");

        using var response = await httpClient.SendAsync(request, cancellationToken);
        // GitHub answers 404 on releases/latest while the repository has no
        // published release. That is not an error for the user.
        if (response.StatusCode == HttpStatusCode.NotFound)
        {
            return new UpdateCheckResult(
                InstalledVersion: installedVersion,
                LatestVersion: "",
                UpdateAvailable: false,
                ReleaseUrl: null,
                NoReleasePublished: true);
        }

        response.EnsureSuccessStatusCode();

        return Parse(await response.Content.ReadAsStringAsync(cancellationToken));
    }

    internal UpdateCheckResult Parse(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        var tag = root.TryGetProperty("tag_name", out var t) ? t.GetString() ?? "" : "";

        return new UpdateCheckResult(
            InstalledVersion: installedVersion,
            LatestVersion: tag,
            UpdateAvailable: IsNewer(tag, installedVersion),
            // Built from the configured repository, never taken from html_url:
            // the feed must not be able to send the user elsewhere.
            ReleaseUrl: ReleasePageUrl(repositorySlug, tag),
            Installer: FindInstaller(root));
    }

    /// <summary>The installer for this architecture (name contains win-x64 or
    /// win-arm64), plus the checksums and signature found by their fixed names.
    /// Only HTTPS assets count.</summary>
    private ReleaseInstaller? FindInstaller(JsonElement root)
    {
        if (!root.TryGetProperty("assets", out var assets) || assets.ValueKind != JsonValueKind.Array)
        {
            return null;
        }

        var named = new List<(string Name, Uri Url)>();
        foreach (var asset in assets.EnumerateArray())
        {
            var name = asset.TryGetProperty("name", out var n) ? n.GetString() : null;
            var raw = asset.TryGetProperty("browser_download_url", out var u) ? u.GetString() : null;
            if (string.IsNullOrEmpty(name) ||
                !Uri.TryCreate(raw, UriKind.Absolute, out var url) ||
                url.Scheme != Uri.UriSchemeHttps)
            {
                continue;
            }

            named.Add((name, url));
        }

        var installer = named.FirstOrDefault(a =>
            a.Name.Contains(architectureTag, StringComparison.OrdinalIgnoreCase) &&
            InstallerExtensions.Any(ext => a.Name.EndsWith(ext, StringComparison.OrdinalIgnoreCase)));
        if (installer.Url is null)
        {
            return null;
        }

        return new ReleaseInstaller(
            installer.Name,
            installer.Url,
            named.FirstOrDefault(a => a.Name == ChecksumsName).Url,
            named.FirstOrDefault(a => a.Name == SignatureName).Url);
    }

    public async Task<string> DownloadVerifiedAsync(ReleaseInstaller installer, CancellationToken cancellationToken = default)
    {
        if (signingKeyDer is null)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.VerificationNotConfigured);
        }

        var name = SafeFileName(installer.Name);
        if (name.Length == 0 || installer.ChecksumsUrl is null || installer.SignatureUrl is null)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.UnsignedRelease);
        }

        if (string.IsNullOrEmpty(downloadsDirectory))
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.FileSystem, "no Downloads folder");
        }

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(DownloadTimeout);
        var ct = timeout.Token;

        var temporary = Path.Combine(Path.GetTempPath(), $"opsek-update-{Guid.NewGuid():N}.part");
        try
        {
            var checksums = await FetchAsync(installer.ChecksumsUrl, ct);
            var signature = await FetchAsync(installer.SignatureUrl, ct);
            var expected = ReleaseChecksumVerifier.SignedDigest(name, checksums, signature, signingKeyDer);

            using (var response = await SendAsync(installer.Url, HttpCompletionOption.ResponseHeadersRead, ct))
            await using (var file = File.Create(temporary))
            {
                await response.Content.CopyToAsync(file, ct);
            }

            await ReleaseChecksumVerifier.VerifyFileAsync(temporary, expected, ct);

            Directory.CreateDirectory(downloadsDirectory);
            var destination = UniqueDestination(name, downloadsDirectory);
            File.Move(temporary, destination);
            MarkFromInternet(destination, installer.Url);
            return destination;
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.Network, "the download timed out");
        }
        catch (HttpRequestException ex)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.Network, ex.Message);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            throw new UpdateDownloadException(UpdateDownloadFailure.FileSystem, ex.Message);
        }
        finally
        {
            TryDelete(temporary);
        }
    }

    private async Task<byte[]> FetchAsync(Uri url, CancellationToken ct)
    {
        using var response = await SendAsync(url, HttpCompletionOption.ResponseContentRead, ct);
        return await response.Content.ReadAsByteArrayAsync(ct);
    }

    /// <summary>Marks the file as downloaded from the internet (Mark of the
    /// Web), as a browser would, so Windows checks what is extracted or run
    /// from it. Best effort: the verified file stays usable without it.</summary>
    internal static void MarkFromInternet(string path, Uri source)
    {
        try
        {
            File.WriteAllText(path + ":Zone.Identifier", $"[ZoneTransfer]\r\nZoneId=3\r\nHostUrl={source}\r\n");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or NotSupportedException)
        {
        }
    }

    private async Task<HttpResponseMessage> SendAsync(Uri url, HttpCompletionOption completion, CancellationToken ct)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.UserAgent.ParseAdd("OpsekHardening-Windows");
        var response = await httpClient.SendAsync(request, completion, ct);
        if (response.StatusCode == HttpStatusCode.NotFound)
        {
            response.Dispose();
            throw new UpdateDownloadException(UpdateDownloadFailure.UnsignedRelease);
        }

        if (!response.IsSuccessStatusCode)
        {
            var status = (int)response.StatusCode;
            response.Dispose();
            throw new UpdateDownloadException(UpdateDownloadFailure.Network, $"HTTP {status}");
        }

        return response;
    }

    internal static Uri ReleasePageUrl(string repositorySlug, string tag) =>
        new(tag.Trim().Length == 0
            ? $"https://github.com/{repositorySlug}/releases"
            : $"https://github.com/{repositorySlug}/releases/tag/{Uri.EscapeDataString(tag.Trim())}");

    /// <summary>The asset name comes from the feed: keep the file name only.</summary>
    internal static string SafeFileName(string name)
    {
        var last = name.Replace('\\', '/').Split('/').LastOrDefault() ?? "";
        return last is "." or ".." || last.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 ? "" : last;
    }

    /// <summary><paramref name="name"/>, or "name (2)", "name (3)"... when a file with that name exists.</summary>
    internal static string UniqueDestination(string name, string directory)
    {
        var candidate = Path.Combine(directory, name);
        var stem = Path.GetFileNameWithoutExtension(name);
        var extension = Path.GetExtension(name);
        for (var index = 2; File.Exists(candidate); index++)
        {
            candidate = Path.Combine(directory, $"{stem} ({index}){extension}");
        }

        return candidate;
    }

    private static string? DefaultDownloadsDirectory()
    {
        var profile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        return profile.Length == 0 ? null : Path.Combine(profile, "Downloads");
    }

    private static void TryDelete(string path)
    {
        try
        {
            File.Delete(path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
        }
    }

    internal static bool IsNewer(string latestTag, string installed)
    {
        var latest = Normalize(latestTag);
        var current = Normalize(installed);
        if (Version.TryParse(latest, out var lv) && Version.TryParse(current, out var cv))
        {
            return lv > cv;
        }

        // Unparseable tags: only a differing tag counts as an update.
        return latestTag.Length > 0 &&
               !string.Equals(latestTag, installed, StringComparison.OrdinalIgnoreCase);
    }

    private static string Normalize(string version)
    {
        var v = version.Trim().TrimStart('v', 'V');
        // "1.0" parses, "1" does not; pad single numbers.
        return v.Contains('.') ? v : (v.Length > 0 ? v + ".0" : v);
    }
}
