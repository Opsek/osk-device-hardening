using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

public interface ISettingsStore
{
    AppSettings Load();
    void Save(AppSettings settings);

    /// <summary>
    /// Loads the stored settings, applies <paramref name="change"/> and saves
    /// the result. Each caller changes only the keys it owns, so a key that
    /// another screen saved in the meantime is kept.
    /// </summary>
    void Update(Action<MutableAppSettings> change);
}
