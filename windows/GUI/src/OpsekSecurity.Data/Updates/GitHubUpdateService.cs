using System.Net;
using System.Text.Json;
using OpsekSecurity.Domain.Abstractions;
using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Data.Updates;

/// <summary>
/// On demand release check against the GitHub releases API. Only runs
/// from an explicit user click on the Settings page.
/// </summary>
public sealed class GitHubUpdateService(
    HttpClient httpClient,
    string repositorySlug,
    string installedVersion) : IUpdateService
{
    public async Task<UpdateCheckResult> CheckAsync(CancellationToken cancellationToken = default)
    {
        using var request = new HttpRequestMessage(
            HttpMethod.Get,
            $"https://api.github.com/repos/{repositorySlug}/releases/latest");
        request.Headers.UserAgent.ParseAdd("OpsekSecurity-Windows");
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

        using var doc = JsonDocument.Parse(await response.Content.ReadAsStringAsync(cancellationToken));
        var tag = doc.RootElement.TryGetProperty("tag_name", out var t) ? t.GetString() ?? "" : "";
        var url = doc.RootElement.TryGetProperty("html_url", out var u) ? u.GetString() : null;

        return new UpdateCheckResult(
            InstalledVersion: installedVersion,
            LatestVersion: tag,
            UpdateAvailable: IsNewer(tag, installedVersion),
            ReleaseUrl: url is null ? null : new Uri(url));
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
