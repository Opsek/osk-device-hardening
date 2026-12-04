using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class CheckStatusParserTests
{
    [Theory]
    [InlineData("OK", CheckStatus.Ok)]
    [InlineData("ok", CheckStatus.Ok)]
    [InlineData(" WARN ", CheckStatus.Warn)]
    [InlineData("FAIL", CheckStatus.Fail)]
    [InlineData("NA", CheckStatus.NotApplicable)]
    [InlineData("N/A", CheckStatus.NotApplicable)]
    public void Parse_KnownValues(string raw, CheckStatus expected)
    {
        Assert.Equal(expected, CheckStatusParser.Parse(raw));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("PASS")]
    [InlineData("ERROR")]
    public void Parse_UnknownValues_ReturnNull(string? raw)
    {
        Assert.Null(CheckStatusParser.Parse(raw));
    }
}
