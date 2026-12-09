using System.Net;
using OpsekHardening.Data.Updates;
using Xunit;

namespace OpsekHardening.Data.Tests;

public class GitHubUpdateServiceTests
{
    [Theory]
    [InlineData("v1.1.0", "1.0.0", true)]
    [InlineData("1.1.0", "1.0.0", true)]
    [InlineData("v1.0.0", "1.0.0", false)]
    [InlineData("v0.9.0", "1.0.0", false)]
    [InlineData("v2", "1.0.0", true)]
    public void IsNewer_ComparesSemanticVersions(string latest, string installed, bool expected)
    {
        Assert.Equal(expected, GitHubUpdateService.IsNewer(latest, installed));
    }

    [Fact]
    public void IsNewer_UnparseableTag_FallsBackToInequality()
    {
        Assert.True(GitHubUpdateService.IsNewer("2026-07-release", "1.0.0"));
        Assert.False(GitHubUpdateService.IsNewer("", "1.0.0"));
        Assert.False(GitHubUpdateService.IsNewer("v1.0.0", "V1.0.0"));
    }

    [Fact]
    public async Task Check_NoReleasePublished_IsNotAnError()
    {
        using var client = new HttpClient(new StatusHandler(HttpStatusCode.NotFound));
        var service = new GitHubUpdateService(client, "Opsek/osk-device-hardening", "1.0.0");

        var result = await service.CheckAsync();

        Assert.True(result.NoReleasePublished);
        Assert.False(result.UpdateAvailable);
    }

    [Fact]
    public async Task Check_ServerError_Throws()
    {
        using var client = new HttpClient(new StatusHandler(HttpStatusCode.InternalServerError));
        var service = new GitHubUpdateService(client, "Opsek/osk-device-hardening", "1.0.0");

        await Assert.ThrowsAsync<HttpRequestException>(() => service.CheckAsync());
    }

    private sealed class StatusHandler(HttpStatusCode status) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(new HttpResponseMessage(status));
    }
}
