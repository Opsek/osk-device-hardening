using System;
using System.IO;
using Microsoft.UI.Xaml;
using OpsekSecurity.Localization;

namespace OpsekSecurity.App;

public partial class App : Application
{
    private MainWindow? _window;

    public App()
    {
        try
        {
            InitializeComponent();
            UnhandledException += OnUnhandledException;
        }
        catch (Exception ex)
        {
            WriteCrashLog("App.ctor", ex);
            throw;
        }
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        try
        {
            var container = new AppDependencyContainer();
            Loc.Configure(container.Settings.Load().Language);

            _window = new MainWindow(container);
            _window.Activate();
        }
        catch (Exception ex)
        {
            WriteCrashLog("OnLaunched", ex);
            throw;
        }
    }

    private void OnUnhandledException(object sender, Microsoft.UI.Xaml.UnhandledExceptionEventArgs e)
    {
        WriteCrashLog("UnhandledException", e.Exception);
        e.Handled = false;
    }

    private static void WriteCrashLog(string where, Exception ex)
    {
        try
        {
            var logDirectory = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "Opsek Security",
                "Logs");
            Directory.CreateDirectory(logDirectory);
            var path = Path.Combine(logDirectory, "application-crash.log");
            File.AppendAllText(
                path,
                $"{DateTime.Now:o} [{where}] {ex}\n\n");
        }
        catch
        {
            // Best effort only: never mask the original failure.
        }
    }
}
