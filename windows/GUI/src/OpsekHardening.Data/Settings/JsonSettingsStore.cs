using System.Text.Json;
using System.Text.Json.Serialization;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Settings;

/// <summary>
/// Persists AppSettings as JSON under %APPDATA%\Opsek Hardening. A missing
/// or corrupt file gives the defaults without an error. Settings are never
/// a reason to fail startup.
/// </summary>
public sealed class JsonSettingsStore : ISettingsStore
{
    private static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() },
    };

    private readonly string _filePath;

    public JsonSettingsStore(string? filePath = null)
    {
        _filePath = filePath ?? Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "Opsek Hardening",
            "settings.json");
    }

    public AppSettings Load()
    {
        try
        {
            if (!File.Exists(_filePath))
            {
                return AppSettings.Defaults;
            }

            return JsonSerializer.Deserialize<AppSettings>(
                File.ReadAllText(_filePath),
                Options) ?? AppSettings.Defaults;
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
}
