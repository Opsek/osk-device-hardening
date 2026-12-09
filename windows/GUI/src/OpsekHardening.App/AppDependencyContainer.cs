using System.Reflection;
using OpsekHardening.Data.Audit;
using OpsekHardening.Data.Device;
using OpsekHardening.Data.Hardening;
using OpsekHardening.Data.RestorePoints;
using OpsekHardening.Data.Settings;
using OpsekHardening.Data.Updates;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Features.Dashboard;
using OpsekHardening.Features.Modules;
using OpsekHardening.Features.RestorePoints;
using OpsekHardening.Features.Settings;
using OpsekHardening.Localization;

namespace OpsekHardening.App;

/// <summary>
/// Composition root built by hand, one instance per app launch. It creates
/// the services first, then the use cases, then the view models.
/// </summary>
public sealed class AppDependencyContainer
{
    /// <summary>
    /// InformationalVersion from Directory.Build.props, cut at the first "+".
    /// "1.0.0" when the attribute is missing.
    /// </summary>
    public static string InstalledVersion { get; } = ReadInformationalVersion();

    private const string RepositorySlug = "Opsek/osk-device-hardening";

    private static readonly HttpClient SharedHttpClient = new();

    public AppDependencyContainer()
    {
        Settings = new JsonSettingsStore();
        // View models read strings in their constructors, so the language
        // must be set before any of them is created.
        Loc.Configure(Settings.Load().Language);
        DeviceInfo = new WindowsDeviceInfoService();

        var auditService = new HardeningScriptAuditService();
        var applyService = new HardeningScriptApplyService();
        var restorePointService = new SystemRestorePointService();
        var updateService = new GitHubUpdateService(SharedHttpClient, RepositorySlug, InstalledVersion);

        var runAudit = new RunSecurityAuditUseCase(auditService);
        var applyModules = new ApplyModulesUseCase(applyService);
        var restorePoints = new ManageRestorePointsUseCase(restorePointService);
        var checkForUpdates = new CheckForUpdatesUseCase(updateService);
        var downloadUpdate = new DownloadVerifiedUpdateUseCase(updateService);

        DashboardViewModel = new DashboardViewModel(runAudit, applyModules, Settings, DeviceInfo.Current);
        ModulesViewModel = new ModulesViewModel(applyModules, Settings);
        RestorePointsViewModel = new RestorePointsViewModel(restorePoints);
        SettingsViewModel = new SettingsViewModel(Settings, checkForUpdates, InstalledVersion, downloadUpdate);
    }

    private static string ReadInformationalVersion()
    {
        var info = typeof(AppDependencyContainer).Assembly
            .GetCustomAttribute<AssemblyInformationalVersionAttribute>()
            ?.InformationalVersion;
        if (string.IsNullOrWhiteSpace(info))
        {
            return "1.0.0";
        }

        var plus = info.IndexOf('+');
        return plus >= 0 ? info[..plus] : info;
    }

    public ISettingsStore Settings { get; }

    public IDeviceInfoService DeviceInfo { get; }

    public DashboardViewModel DashboardViewModel { get; }

    public ModulesViewModel ModulesViewModel { get; }

    public RestorePointsViewModel RestorePointsViewModel { get; }

    public SettingsViewModel SettingsViewModel { get; }
}
