using System.Text.RegularExpressions;
using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class ScriptMessagesTests
{
    private static string French(string message) =>
        ScriptMessages.Localize(message, key => StringTables.French.TryGetValue(key, out var text) ? text : StringTables.English[key]);

    private static string English(string message) =>
        ScriptMessages.Localize(message, key => StringTables.English[key]);

    [Fact]
    public void FixedMessage_IsTranslated()
    {
        Assert.Equal("Pare-feu entièrement activé et renforcé", French("Firewall fully enabled and hardened"));
    }

    [Fact]
    public void Values_StayAsTheScriptWroteThem()
    {
        Assert.Equal(
            "Extinction de l'écran pas réglée sur 1 minute (secteur : 0 min, batterie : 15 min)",
            French("Screen timeout not set to 1 minute (AC: 0 min, DC: 15 min)"));
        Assert.Equal(
            "Non disponible sur cette édition (Professional). Credential Guard nécessite Windows Entreprise ou Éducation.",
            French("Not available on this edition (Professional). Credential Guard needs Windows Enterprise or Education."));
    }

    [Fact]
    public void JoinedFindings_AreTranslatedOneByOne()
    {
        Assert.Equal(
            "Processus OneDrive en cours d'exécution | Synchronisation des fichiers OneDrive non désactivée par stratégie",
            French("OneDrive process running | OneDrive file sync not disabled via policy"));
    }

    [Fact]
    public void FixHint_InsideAMessage_IsTranslatedToo()
    {
        var message = "ASLR components disabled: BottomUp, HighEntropy. " + StringTables.English["script.aslr.fixHint"];

        Assert.Equal("Composants ASLR désactivés : BottomUp, HighEntropy. " + StringTables.French["script.aslr.fixHint"], French(message));
    }

    [Fact]
    public void DiskEncryption_TranslatesTheHomeLabelAndTheFinding()
    {
        var message = "Home Device Encryption on C: state=EncryptionInProgress, protection=Off, encrypted=40%, method=XtsAes128, protectors=Tpm | Encryption is still in progress.";

        Assert.Equal(
            "Chiffrement de l'appareil (Famille) sur C: state=EncryptionInProgress, protection=Off, encrypted=40%, method=XtsAes128, protectors=Tpm | Le chiffrement est encore en cours.",
            French(message));
    }

    [Fact]
    public void DiskLines_MatchTheirOwnTemplate()
    {
        Assert.Equal("script.disk.stateFull", ScriptMessages.KeyFor("BitLocker on C: state=FullyEncrypted, protection=On, encrypted=100%, method=XtsAes256, protectors=Tpm"));
        Assert.Equal("script.disk.stateShort", ScriptMessages.KeyFor("BitLocker on C: state=FullyEncrypted, protection=On, encrypted=100%"));
    }

    [Fact]
    public void ErrorText_StaysAsWritten()
    {
        Assert.Equal("Impossible de vérifier l'état de SMBv1 : Access is denied.", French("Unable to check SMBv1 status: Access is denied."));
    }

    [Fact]
    public void UnknownMessage_StaysEnglish()
    {
        Assert.Equal("A message the script does not have yet | Copilot button disabled", English("A message the script does not have yet | Copilot button disabled"));
        Assert.Equal("A message the script does not have yet | Bouton Copilot désactivé", French("A message the script does not have yet | Copilot button disabled"));
    }

    [Theory]
    [InlineData("UAC Always Notify enabled")]
    [InlineData("Windows Update service not properly configured (Status: Stopped, StartType: Manual). To fix manually: Services > Windows Update > Properties > Startup type: Automatic")]
    [InlineData("OneDrive process running | OneDrive file sync not disabled via policy")]
    [InlineData("SEHOP is explicitly disabled. To fix manually: Windows Security > App & browser control > Exploit protection settings > System settings > Structured Exception Handling Overwrite Protection (SEHOP)")]
    public void English_ReadsExactlyLikeTheScript(string message)
    {
        Assert.Equal(message, English(message));
    }

    [Fact]
    public void EveryLanguage_KeepsTheSamePlaceholders()
    {
        var tables = new Dictionary<string, IReadOnlyDictionary<string, string>>
        {
            ["French"] = StringTables.French,
            ["Spanish"] = StringTables.Spanish,
            ["Portuguese"] = StringTables.Portuguese,
            ["German"] = StringTables.German,
        };
        foreach (var (key, english) in StringTables.English.Where(e => e.Key.StartsWith("script.", StringComparison.Ordinal)))
        {
            foreach (var (language, table) in tables)
            {
                Assert.True(table.TryGetValue(key, out var text), $"{language}: {key} missing");
                Assert.True(Placeholders(english).SetEquals(Placeholders(text)), $"{language}: {key} has other placeholders");
            }
        }
    }

    [Fact]
    public void EnglishTemplates_AreUnique()
    {
        var templates = StringTables.English.Where(e => e.Key.StartsWith("script.", StringComparison.Ordinal)).Select(e => e.Value).ToList();

        Assert.Equal(templates.Count, templates.Distinct(StringComparer.Ordinal).Count());
    }

    private static HashSet<string> Placeholders(string text) =>
        Regex.Matches(text, @"\{\d+\}").Select(m => m.Value).ToHashSet();
}
