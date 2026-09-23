namespace OpsekSecurity.Data.PowerShell;

/// <summary>
/// Finds windows/hardening-windows.ps1. The deployed app carries the
/// script next to the executable; a dev build falls back to walking up
/// to the repository layout.
/// </summary>
public static class ScriptLocator
{
    public const string ScriptFileName = "hardening-windows.ps1";

    public static string LocateHardeningScript()
    {
        var baseDir = AppContext.BaseDirectory;

        var candidates = new List<string>
        {
            Path.Combine(baseDir, ScriptFileName),
            Path.Combine(baseDir, "Scripts", ScriptFileName),
        };

        // Dev layout: windows/GUI/src/<proj>/bin/<cfg>/<tfm>/ up to windows/.
        var dir = new DirectoryInfo(baseDir);
        for (var i = 0; i < 8 && dir is not null; i++, dir = dir.Parent)
        {
            candidates.Add(Path.Combine(dir.FullName, ScriptFileName));
            candidates.Add(Path.Combine(dir.FullName, "windows", ScriptFileName));
        }

        var found = candidates.FirstOrDefault(File.Exists);
        if (found is null)
        {
            throw new FileNotFoundException(
                $"Could not locate {ScriptFileName}. Deploy it next to the app executable " +
                "or run from within the repository.");
        }

        return Path.GetFullPath(found);
    }
}
