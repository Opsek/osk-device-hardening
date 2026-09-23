using System.Text.Json;
using System.Text.Json.Serialization;
using OpsekSecurity.Domain.Abstractions;
using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Data.Settings;

/// <summary>
/// Persists AppSettings as JSON under %APPDATA%\Opsek Security. A missing
/// or corrupt file silently resolves to defaults; settings are never a
/// reason to fail startup.
/// </summary>
public sealed class JsonSettingsStore : ISettingsStore
{
    private static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() },
    };

    private readonly string _filePath;
    private readonly string? _legacyFilePath;

    public JsonSettingsStore(string? filePath = null, string? legacyFilePath = null)
    {
        if (filePath is not null)
        {
            _filePath = filePath;
            _legacyFilePath = legacyFilePath;
            return;
        }

        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        _filePath = Path.Combine(appData, "Opsek Security", "settings.json");
        _legacyFilePath = Path.Combine(appData, "OPSEK", "Security", "settings.json");
    }

    public AppSettings Load()
    {
        try
        {
            var migrated = MigrateLegacySettings();
            if (!File.Exists(_filePath))
            {
                return AppSettings.Defaults;
            }

            var settings = JsonSerializer.Deserialize<AppSettings>(
                File.ReadAllText(_filePath),
                Options) ?? AppSettings.Defaults;
            if (migrated)
            {
                Save(settings);
            }
            return settings;
        }
        catch (Exception ex) when (ex is JsonException or IOException or UnauthorizedAccessException)
        {
            return AppSettings.Defaults;
        }
    }

    public void Save(AppSettings settings)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(_filePath)!);
        File.WriteAllText(_filePath, JsonSerializer.Serialize(settings, Options));
    }

    public void Update(Action<MutableAppSettings> change)
    {
        var editable = MutableAppSettings.From(Load());
        change(editable);
        Save(editable.ToAppSettings());
    }

    private bool MigrateLegacySettings()
    {
        if (_legacyFilePath is null ||
            File.Exists(_filePath) ||
            !File.Exists(_legacyFilePath))
        {
            return false;
        }

        Directory.CreateDirectory(Path.GetDirectoryName(_filePath)!);
        File.Copy(_legacyFilePath, _filePath, overwrite: false);
        return true;
    }
}
