using OpsekSecurity.Data.Settings;
using OpsekSecurity.Domain.Entities;
using Xunit;

namespace OpsekSecurity.Data.Tests;

public class JsonSettingsStoreTests : IDisposable
{
    private readonly string _dir = Path.Combine(Path.GetTempPath(), $"opsek_tests_{Guid.NewGuid():N}");

    private string FilePath => Path.Combine(_dir, "settings.json");

    [Fact]
    public void Load_MissingFile_ReturnsDefaults()
    {
        var store = new JsonSettingsStore(FilePath);
        Assert.Equal(AppSettings.Defaults, store.Load());
    }

    [Fact]
    public void SaveThenLoad_RoundTrips()
    {
        var store = new JsonSettingsStore(FilePath);
        var settings = new AppSettings
        {
            Theme = AppTheme.Dark,
            Language = AppLanguage.French,
            RestorePoints = RestorePointPolicy.Always,
            ConfirmStrict = false,
        };

        store.Save(settings);

        Assert.Equal(settings, store.Load());
    }

    [Fact]
    public void Load_CorruptFile_ReturnsDefaults()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(FilePath, "{not valid json");

        var store = new JsonSettingsStore(FilePath);
        Assert.Equal(AppSettings.Defaults, store.Load());
    }

    [Fact]
    public void Update_ChangesOnlyTheRequestedKey()
    {
        var store = new JsonSettingsStore(FilePath);
        store.Save(new AppSettings
        {
            Theme = AppTheme.Dark,
            RestorePoints = RestorePointPolicy.Never,
            ConfirmStrict = false,
        });

        store.Update(s => s.RestorePoints = RestorePointPolicy.Always);

        var loaded = store.Load();
        Assert.Equal(RestorePointPolicy.Always, loaded.RestorePoints);
        Assert.Equal(AppTheme.Dark, loaded.Theme);
        Assert.False(loaded.ConfirmStrict);
    }

    [Fact]
    public void Load_MigratesLegacySettingsToProductFolder()
    {
        var legacyPath = Path.Combine(_dir, "OPSEK", "Security", "settings.json");
        var newPath = Path.Combine(_dir, "Opsek Security", "settings.json");
        var legacyStore = new JsonSettingsStore(legacyPath);
        legacyStore.Save(new AppSettings { Theme = AppTheme.Dark });

        var store = new JsonSettingsStore(newPath, legacyPath);
        var loaded = store.Load();

        Assert.Equal(AppTheme.Dark, loaded.Theme);
        Assert.True(File.Exists(newPath));
        Assert.DoesNotContain("HasCompletedOnboarding", File.ReadAllText(newPath));
    }

    public void Dispose()
    {
        if (Directory.Exists(_dir))
        {
            Directory.Delete(_dir, recursive: true);
        }
    }
}
