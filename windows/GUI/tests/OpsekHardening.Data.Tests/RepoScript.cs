namespace OpsekHardening.Data.Tests;

/// <summary>
/// The repository copy of windows/hardening-windows.ps1, found by walking up
/// from the test output folder. Tests only: the app reads the embedded copy.
/// </summary>
internal static class RepoScript
{
    public static string Path { get; } = Locate();

    private static string Locate()
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            var candidate = System.IO.Path.Combine(dir.FullName, "windows", "hardening-windows.ps1");
            if (File.Exists(candidate))
            {
                return candidate;
            }
        }

        throw new FileNotFoundException("windows/hardening-windows.ps1 not found above the test output folder.");
    }
}
