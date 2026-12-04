using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

public interface ISettingsStore
{
    AppSettings Load();
    void Save(AppSettings settings);

    /// <summary>
    /// Updates a single setting from the freshest stored value, leaving every
    /// other key untouched. Writers that each own one key avoid clobbering a
    /// setting another feature changed since this view model was created.
    /// </summary>
    void Update(Action<MutableAppSettings> change);
}
