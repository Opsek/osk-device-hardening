using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;
using OpsekHardening.DesignSystem;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Features.Dashboard;
using OpsekHardening.Features.Modules;
using OpsekHardening.Features.RestorePoints;
using OpsekHardening.Features.Settings;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;
using Windows.UI;
using WinRT.Interop;

namespace OpsekHardening.App;

/// <summary>
/// App shell: dark chrome rail on the left, one page host on the right.
/// Pages are constructed once and swapped, so each screen keeps its state
/// while the app runs.
/// </summary>
public sealed partial class MainWindow : Window
{
    private readonly AppDependencyContainer _container;
    private readonly DashboardPage _dashboardPage;
    private readonly ModulesPage _modulesPage;
    private readonly RestorePointsPage _restorePointsPage;
    private readonly SettingsPage _settingsPage;

    public MainWindow(AppDependencyContainer container)
    {
        _container = container;
        InitializeComponent();

        Title = "Opsek Hardening";
        ApplyWindowIcon();
        // The window keeps the plain overlapped chrome. Mica,
        // ExtendsContentIntoTitleBar and HWND subclassing fail fast in
        // Microsoft.UI.Input.dll on VMware SVGA and in some Remote Display
        // sessions. RootGrid paints the background.
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1240, 860));
        AppWindow.Changed += OnAppWindowChanged;
        RootGrid.ActualThemeChanged += (_, _) =>
        {
            UpdateTitleBarButtons();
            UpdateMaximizeInset();
        };
        UpdateTitleBarButtons();
        UpdateMaximizeInset();

        RailKicker.Text = Loc.T("rail.kicker").ToUpperInvariant();
        RailVersion.Text = $"v{AppDependencyContainer.InstalledVersion}";

        NavDashboardLabel.Text = Loc.T("rail.dashboard");
        NavModulesLabel.Text = Loc.T("rail.modules");
        NavRestorePointsLabel.Text = Loc.T("rail.restorePoints");
        NavSettingsLabel.Text = Loc.T("rail.settings");

        _dashboardPage = new DashboardPage(container.DashboardViewModel);
        _modulesPage = new ModulesPage(container.ModulesViewModel);
        _restorePointsPage = new RestorePointsPage(container.RestorePointsViewModel);
        _settingsPage = new SettingsPage(container.SettingsViewModel);

        // "Fix N findings" hands the failing modules to the Modules screen.
        _dashboardPage.FixFindingsRequested += ids =>
        {
            container.ModulesViewModel.PreselectFailing(ids);
            ShowPage(NavModules, _modulesPage);
        };

        // When an apply on the Modules screen ends, the score may no longer match
        // the system. After a real apply, the dashboard runs a new scan. In every
        // other case, such as after a preview, the dashboard is marked stale
        // until the next scan.
        container.ModulesViewModel.Apply.PropertyChanged += OnApplyEngineChanged;

        var settings = container.Settings.Load();
        ApplyTheme(settings.Theme);
        container.SettingsViewModel.ThemeChanged += ApplyTheme;
        container.SettingsViewModel.LanguageChanged += OnLanguageChanged;

        ShowPage(NavDashboard, _dashboardPage);
    }

    /// <summary>
    /// In an unpackaged WinUI app, the PE ApplicationIcon covers Explorer. The
    /// window and the taskbar use the .ico path given to AppWindow.SetIcon.
    /// See https://learn.microsoft.com/windows/apps/develop/title-bar.
    /// </summary>
    private void ApplyWindowIcon()
    {
        try
        {
            var ico = Path.Combine(AppContext.BaseDirectory, "Assets", "AppIcon.ico");
            if (File.Exists(ico))
            {
                AppWindow.SetIcon(ico);
            }
        }
        catch
        {
            // Keep the default system icon if the asset is missing.
        }
    }

    private async void OnApplyEngineChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName != nameof(HardeningApplyEngine.IsApplying)
            || _container.ModulesViewModel.Apply.IsApplying)
        {
            return;
        }

        var lastRun = _container.ModulesViewModel.Apply.LastRun;
        if (lastRun is { WasDryRun: false })
        {
            await _container.DashboardViewModel.RunAuditCommand.ExecuteAsync(null);
            return;
        }

        _container.DashboardViewModel.MarkStale();
    }

    private async void OnLogoClicked(object sender, RoutedEventArgs e) =>
        await Windows.System.Launcher.LaunchUriAsync(new Uri("https://www.opsek.io/"));

    private void OnNavClicked(object sender, RoutedEventArgs e)
    {
        var button = (ToggleButton)sender;
        UserControl page = button.Name switch
        {
            nameof(NavModules) => _modulesPage,
            nameof(NavRestorePoints) => _restorePointsPage,
            nameof(NavSettings) => _settingsPage,
            _ => _dashboardPage,
        };
        ShowPage(button, page);
    }

    private void ShowPage(ToggleButton active, UserControl page)
    {
        foreach (var button in new[] { NavDashboard, NavModules, NavRestorePoints, NavSettings })
        {
            button.IsChecked = ReferenceEquals(button, active);
        }

        PageHost.Content = page;
        if (page is RestorePointsPage restorePointsPage)
        {
            _ = restorePointsPage.RefreshOnShowAsync();
        }
    }

    private void ApplyTheme(AppTheme theme)
    {
        RootGrid.RequestedTheme = theme switch
        {
            AppTheme.Light => ElementTheme.Light,
            AppTheme.Dark => ElementTheme.Dark,
            _ => ElementTheme.Default,
        };
        UpdateTitleBarButtons();
        UpdateMaximizeInset();
    }

    private async void OnLanguageChanged(AppLanguage language)
    {
        Loc.Configure(language);

        var dialog = new ContentDialog
        {
            XamlRoot = RootGrid.XamlRoot,
            // Follow the app theme, not the Windows theme. Copy the theme that
            // ApplyTheme set: the root grid's ActualTheme does not report it.
            RequestedTheme = RootGrid.RequestedTheme,
            Title = Loc.T("settings.restartTitle"),
            Content = Loc.T("settings.restartBody"),
            PrimaryButtonText = Loc.T("settings.restartNow"),
            CloseButtonText = Loc.T("settings.restartLater"),
            DefaultButton = ContentDialogButton.Primary,
        };

        var result = await dialog.ShowAsync();
        if (result != ContentDialogResult.Primary)
        {
            return;
        }

        try
        {
            var exe = Environment.ProcessPath;
            if (!string.IsNullOrWhiteSpace(exe))
            {
                System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(exe)
                {
                    UseShellExecute = true,
                    WorkingDirectory = AppContext.BaseDirectory,
                });
            }
        }
        catch
        {
            // Exit anyway. The user can relaunch the app from the Desktop folder.
        }

        Application.Current.Exit();
    }

    /// <summary>
    /// Updates the system title bar theme, then sets the caption button colors
    /// when the window extends content into the title bar. In that mode the
    /// caption glyphs stay white unless the app sets them, and white glyphs are
    /// invisible on a light background. The window does not set
    /// ExtendsContentIntoTitleBar, so the color part returns early.
    /// </summary>
    private void UpdateTitleBarButtons()
    {
        UpdateSystemTitleBarTheme();
        if (!ExtendsContentIntoTitleBar || !AppWindowTitleBar.IsCustomizationSupported())
        {
            return;
        }

        var titleBar = AppWindow.TitleBar;
        titleBar.ButtonBackgroundColor = Colors.Transparent;
        titleBar.ButtonInactiveBackgroundColor = Colors.Transparent;

        if (ResolveTheme() == ElementTheme.Light)
        {
            // Near Opsek text primary so glyphs read on the light strip.
            var ink = Color.FromArgb(255, 0x20, 0x27, 0x28);
            titleBar.ButtonForegroundColor = ink;
            titleBar.ButtonHoverForegroundColor = ink;
            titleBar.ButtonPressedForegroundColor = ink;
            titleBar.ButtonInactiveForegroundColor = Color.FromArgb(255, 0x99, 0x99, 0x99);
            titleBar.ButtonHoverBackgroundColor = Color.FromArgb(0x18, 0x20, 0x27, 0x28);
            titleBar.ButtonPressedBackgroundColor = Color.FromArgb(0x28, 0x20, 0x27, 0x28);
        }
        else
        {
            titleBar.ButtonForegroundColor = Colors.White;
            titleBar.ButtonHoverForegroundColor = Colors.White;
            titleBar.ButtonPressedForegroundColor = Colors.White;
            titleBar.ButtonInactiveForegroundColor = Color.FromArgb(255, 0x66, 0x66, 0x66);
            titleBar.ButtonHoverBackgroundColor = Color.FromArgb(0x18, 0xFF, 0xFF, 0xFF);
            titleBar.ButtonPressedBackgroundColor = Color.FromArgb(0x28, 0xFF, 0xFF, 0xFF);
        }
    }

    /// <summary>
    /// The window keeps the standard Windows title bar, which DWM paints
    /// light unless the window asks for dark mode. Follow the app theme.
    /// </summary>
    private void UpdateSystemTitleBarTheme()
    {
        // Windows 11 (the minimum version) supports the attribute. A failure
        // comes back as an HRESULT and leaves the title bar light.
        var hwnd = WindowNative.GetWindowHandle(this);
        var useDark = ResolveTheme() == ElementTheme.Dark ? 1 : 0;
        var hr = DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, ref useDark, sizeof(int));
        if (hr != 0)
        {
            System.Diagnostics.Debug.WriteLine($"DwmSetWindowAttribute(DWMWA_USE_IMMERSIVE_DARK_MODE) failed: 0x{hr:X8}");
        }
    }

    /// <summary>
    /// The theme the window shows: the root grid's theme, or the application
    /// theme while the grid still reports Default.
    /// </summary>
    private ElementTheme ResolveTheme()
    {
        var theme = RootGrid.ActualTheme;
        if (theme == ElementTheme.Default)
        {
            theme = Application.Current.RequestedTheme == ApplicationTheme.Dark
                ? ElementTheme.Dark
                : ElementTheme.Light;
        }

        return theme;
    }

    private const int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);

    /// <summary>
    /// Empty, and nothing wires it. Live Composition scaling is off because it
    /// fails fast on VMware SVGA, with or without 3D acceleration.
    /// </summary>
    private void OnScaleHostSizeChanged(object sender, SizeChangedEventArgs e)
    {
    }

    private void OnAppWindowChanged(AppWindow sender, AppWindowChangedEventArgs args)
    {
        if (args.DidSizeChange || args.DidPresenterChange)
        {
            UpdateMaximizeInset();
        }
    }

    /// <summary>
    /// A maximized window sits with its top resize border above the monitor
    /// edge, which clips the extended title bar and the first row of the shell.
    /// Pad the shell down by that border while maximized so nothing is lost, and
    /// drop the padding again when the window is restored. The standard caption
    /// keeps the client area below it, so without an extended title bar there
    /// is nothing to recover and the padding would only show as a strip between
    /// the caption and the shell.
    /// </summary>
    private void UpdateMaximizeInset()
    {
        var inset = 0.0;
        if (ExtendsContentIntoTitleBar
            && AppWindow.Presenter is OverlappedPresenter { State: OverlappedPresenterState.Maximized })
        {
            var hwnd = WindowNative.GetWindowHandle(this);
            var dpi = GetDpiForWindow(hwnd);
            var scale = dpi == 0 ? 1.0 : dpi / 96.0;
            var borderPhysical = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
            inset = borderPhysical / scale;
        }

        // Fill the maximize inset so the strip above the shell is not bare
        // white behind the caption buttons.
        RootGrid.Background = ThemeBrushes.Get(RootGrid, "OpsekBackgroundBrush");
        RootGrid.Padding = new Thickness(0, inset, 0, 0);
    }

    private const int SM_CYSIZEFRAME = 33;
    private const int SM_CXPADDEDBORDER = 92;

    [DllImport("user32.dll")]
    private static extern uint GetDpiForWindow(IntPtr hwnd);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetricsForDpi(int nIndex, uint dpi);

    // MARK: Minimum window size (1000 x 660 DIP)

    private const uint WM_GETMINMAXINFO = 0x0024;
    private SubclassProc? _minSizeProc;

    private delegate IntPtr SubclassProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, IntPtr id, IntPtr data);

    [DllImport("comctl32.dll")]
    private static extern bool SetWindowSubclass(IntPtr hWnd, SubclassProc proc, IntPtr id, IntPtr data);

    [DllImport("comctl32.dll")]
    private static extern IntPtr DefSubclassProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    private struct MinMaxInfo
    {
        public Windows.Graphics.PointInt32 Reserved;
        public Windows.Graphics.PointInt32 MaxSize;
        public Windows.Graphics.PointInt32 MaxPosition;
        public Windows.Graphics.PointInt32 MinTrackSize;
        public Windows.Graphics.PointInt32 MaxTrackSize;
    }

    /// <summary>Stops the window from shrinking below 1000 x 660 DIP. Nothing calls it,
    /// so no minimum size applies.</summary>
    private void InstallMinimumSizeGuard()
    {
        var hwnd = WindowNative.GetWindowHandle(this);
        // Keep the delegate in a field so the GC never collects the subclass.
        _minSizeProc = (h, msg, w, l, _, _) =>
        {
            if (msg == WM_GETMINMAXINFO)
            {
                var scale = GetDpiForWindow(h) / 96.0;
                var info = Marshal.PtrToStructure<MinMaxInfo>(l);
                info.MinTrackSize.X = (int)(1000 * scale);
                info.MinTrackSize.Y = (int)(660 * scale);
                Marshal.StructureToPtr(info, l, fDeleteOld: false);
            }

            return DefSubclassProc(h, msg, w, l);
        };
        SetWindowSubclass(hwnd, _minSizeProc, IntPtr.Zero, IntPtr.Zero);
    }

    /// <summary>
    /// True when the system product or manufacturer names a known hypervisor.
    /// VMware and Hyper-V SVGA stacks often trip a WinUI input fail-fast when
    /// Mica or advanced composition runs. Nothing calls this method.
    /// </summary>
    private static bool IsLikelyVirtualDisplay()
    {
        try
        {
            var product = Microsoft.Win32.Registry.GetValue(
                @"HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\SystemInformation",
                "SystemProductName",
                "") as string ?? "";
            var manufacturer = Microsoft.Win32.Registry.GetValue(
                @"HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\SystemInformation",
                "SystemManufacturer",
                "") as string ?? "";
            var blob = (product + " " + manufacturer).ToLowerInvariant();
            return blob.Contains("vmware")
                   || blob.Contains("virtualbox")
                   || blob.Contains("hyper-v")
                   || blob.Contains("kvm")
                   || blob.Contains("qemu")
                   || blob.Contains("xen")
                   || blob.Contains("virtual machine");
        }
        catch
        {
            return false;
        }
    }
}
