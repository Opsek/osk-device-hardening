using System.Security.AccessControl;
using System.Security.Principal;
using OpsekHardening.Data.PowerShell;
using Xunit;

namespace OpsekHardening.Data.Tests;

/// <summary>
/// The elevated run's wrapper and output live in a folder a same-user,
/// non elevated process cannot read or write, so it can neither swap the
/// wrapper nor add results the app would show.
/// </summary>
public class RunDirectoryTests
{
    [Fact]
    public void RunDirectory_IsOnlyForAdministratorsAndSystem()
    {
        // Creating it needs Windows and an elevated run, like the app itself.
        if (!OperatingSystem.IsWindows() ||
            !new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
        {
            return;
        }

        var path = ElevatedPowerShellSession.CreateRunDirectory(Guid.NewGuid().ToString("N"));
        try
        {
            var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            Assert.StartsWith(windows, path, StringComparison.OrdinalIgnoreCase);

            var security = new DirectoryInfo(path).GetAccessControl();
            Assert.True(security.AreAccessRulesProtected);
            var sids = security.GetAccessRules(includeExplicit: true, includeInherited: true, typeof(SecurityIdentifier))
                .Cast<FileSystemAccessRule>()
                .Select(rule => rule.IdentityReference.Value)
                .Distinct()
                .Order()
                .ToArray();
            Assert.Equal(new[] { "S-1-5-18", "S-1-5-32-544" }, sids);
        }
        finally
        {
            Directory.Delete(path);
        }
    }

    [Fact]
    public void RunDirectory_IsNeverReused()
    {
        if (!OperatingSystem.IsWindows() ||
            !new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
        {
            return;
        }

        var stamp = Guid.NewGuid().ToString("N");
        var path = ElevatedPowerShellSession.CreateRunDirectory(stamp);
        try
        {
            Assert.Throws<IOException>(() => ElevatedPowerShellSession.CreateRunDirectory(stamp));
        }
        finally
        {
            Directory.Delete(path);
        }
    }
}
