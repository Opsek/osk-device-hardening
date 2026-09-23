using OpsekSecurity.Data.Audit;
using OpsekSecurity.Domain.Entities;
using Xunit;

namespace OpsekSecurity.Data.Tests;

public class AuditJsonParserTests
{
    [Fact]
    public void ParseLine_ResultLine_MapsStatusAndCatalogGroup()
    {
        var line = """{"event":"result","module":"Windows Firewall","status":"FAIL","message":"One or more firewall profiles are disabled"}""";

        var parsed = Assert.IsType<ParsedLine.Result>(AuditJsonParser.ParseLine(line));
        Assert.Equal("Windows Firewall", parsed.CheckResult.ModuleName);
        Assert.Equal(CheckStatus.Fail, parsed.CheckResult.Status);
        Assert.Equal(ModuleGroup.Network, parsed.CheckResult.Group);
        Assert.Contains("firewall profiles", parsed.CheckResult.Message);
    }

    [Fact]
    public void ParseLine_UnknownModule_HasNullGroup()
    {
        var line = """{"event":"result","module":"Future Module","status":"OK","message":"fine"}""";

        var parsed = Assert.IsType<ParsedLine.Result>(AuditJsonParser.ParseLine(line));
        Assert.Null(parsed.CheckResult.Group);
    }

    [Fact]
    public void ParseLine_StartLine()
    {
        var line = """{"event":"start","mode":"AUDIT","os":"Microsoft Windows 11 Pro","edition":"Professional","moduleCount":22}""";

        var parsed = Assert.IsType<ParsedLine.Start>(AuditJsonParser.ParseLine(line));
        Assert.Equal(22, parsed.ModuleCount);
        Assert.Equal("Professional", parsed.Edition);
    }

    [Fact]
    public void ParseLine_SummaryLine()
    {
        var line = """{"event":"summary","ok":15,"warn":3,"fail":4,"total":22,"log":"C:\\Temp\\h.log"}""";

        var parsed = Assert.IsType<ParsedLine.Summary>(AuditJsonParser.ParseLine(line));
        Assert.Equal(15, parsed.Ok);
        Assert.Equal(4, parsed.Fail);
        Assert.Equal(@"C:\Temp\h.log", parsed.LogPath);
    }

    [Fact]
    public void ParseLine_AppliedAndErrorLines()
    {
        var legacy = Assert.IsType<ParsedLine.Applied>(
            AuditJsonParser.ParseLine("""{"event":"applied","module":"Windows Firewall"}"""));
        Assert.True(legacy.Changed);

        var skipped = Assert.IsType<ParsedLine.Applied>(
            AuditJsonParser.ParseLine("""{"event":"applied","module":"Secure Boot","changed":false}"""));
        Assert.False(skipped.Changed);

        var arrayFalse = Assert.IsType<ParsedLine.Applied>(
            AuditJsonParser.ParseLine("""{"event":"applied","module":"Secure Boot","changed":[false]}"""));
        Assert.False(arrayFalse.Changed);

        var changed = Assert.IsType<ParsedLine.Applied>(
            AuditJsonParser.ParseLine("""{"event":"applied","module":"Windows Firewall","changed":true}"""));
        Assert.True(changed.Changed);

        var error = Assert.IsType<ParsedLine.Error>(
            AuditJsonParser.ParseLine("""{"event":"error","module":"X","message":"boom"}"""));
        Assert.Equal("boom", error.Message);
    }

    [Fact]
    public void ParseLine_RestorePointLines()
    {
        var created = Assert.IsType<ParsedLine.RestorePoint>(
            AuditJsonParser.ParseLine("""{"event":"restorepoint","status":"created"}"""));
        Assert.True(created.Created);

        var skipped = Assert.IsType<ParsedLine.RestorePoint>(
            AuditJsonParser.ParseLine("""{"event":"restorepoint","status":"skipped","message":"throttled"}"""));
        Assert.False(skipped.Created);
        Assert.Equal("throttled", skipped.Message);
    }

    [Theory]
    [InlineData("")]
    [InlineData("[*] Windows Firewall")]
    [InlineData("  One or more firewall profiles are disabled")]
    [InlineData("==== Opsek Security Windows Hardening ====")]
    [InlineData("{not json}")]
    [InlineData("""{"noEvent":true}""")]
    [InlineData("""{"event":"result","module":"X","status":"BOGUS","message":"m"}""")]
    public void ParseLine_NonEventLines_ReturnNull(string line)
    {
        Assert.Null(AuditJsonParser.ParseLine(line));
    }
}
