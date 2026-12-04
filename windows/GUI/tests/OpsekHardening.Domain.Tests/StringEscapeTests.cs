using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class StringEscapeTests
{
    [Fact]
    public void NoString_ShowsAnEscapeSequenceAsText()
    {
        var all = StringTables.English.Values
            .Concat(StringTables.French.Values)
            .Concat(StringTables.Spanish.Values)
            .Concat(StringTables.Portuguese.Values)
            .Concat(StringTables.German.Values);
        Assert.DoesNotContain(all, v => v.Contains("\\u", StringComparison.Ordinal));
    }
}
