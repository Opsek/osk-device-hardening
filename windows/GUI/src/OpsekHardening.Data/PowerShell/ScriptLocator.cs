namespace OpsekHardening.Data.PowerShell;

/// <summary>
/// Provides windows/hardening-windows.ps1. The script is embedded in this
/// assembly at build time and read from there, never from a file on disk:
/// every folder the app runs from (beside the exe, a dev checkout) can be
/// written by the logged-in user, so a file there could be replaced before
/// an elevated run.
/// </summary>
public static class ScriptLocator
{
    public const string ScriptFileName = "hardening-windows.ps1";

    /// <summary>LogicalName of the EmbeddedResource in OpsekHardening.Data.csproj.</summary>
    internal const string ResourceName = "OpsekHardening.Data." + ScriptFileName;

    public static HardeningScript ReadHardeningScript()
    {
        using var stream = typeof(ScriptLocator).Assembly.GetManifestResourceStream(ResourceName)
            ?? throw new InvalidOperationException($"{ScriptFileName} is not embedded in this build.");
        using var buffer = new MemoryStream();
        stream.CopyTo(buffer);
        return new HardeningScript(buffer.ToArray());
    }
}
