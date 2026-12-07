using System;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;
using Microsoft.Win32;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Localization;
using Windows.System;

namespace OpsekHardening.Features.Shared;

/// <summary>
/// Opens the right UI for disk encryption. On hardware that does not
/// qualify, Home often has no Device Encryption page in Settings, so the GUI
/// hides the Settings action there and opens the Microsoft docs instead. Pro
/// opens BitLocker Drive Encryption in Control Panel.
/// </summary>
public static class DiskEncryptionSettingsLauncher
{
    public static bool Handles(string? settingsUri) =>
        string.Equals(settingsUri, WindowsSettingsTargets.DiskEncryption, StringComparison.Ordinal);

    /// <summary>
    /// True when this edition has a native target in Settings or Control Panel.
    /// Settings omits Home Device Encryption when its prerequisites fail. That is
    /// common on VMs, so Home uses the docs only.
    /// </summary>
    public static bool CanOpenNativeSettings(string? editionId = null) =>
        !WindowsEdition.IsHome(editionId ?? ReadEditionId());

    public static async Task OpenAsync(string? editionId = null)
    {
        editionId ??= ReadEditionId();
        if (!CanOpenNativeSettings(editionId))
        {
            await Launcher.LaunchUriAsync(new Uri(MicrosoftSupportLinks.BitLockerOverview()));
            return;
        }

        OpenBitLockerControlPanel();
        await Task.CompletedTask;
    }

    public static void OpenBitLockerControlPanel()
    {
        var control = Path.Combine(Environment.SystemDirectory, "control.exe");
        Process.Start(new ProcessStartInfo
        {
            FileName = control,
            Arguments = "/name Microsoft.BitLockerDriveEncryption",
            UseShellExecute = true,
        });
    }

    public static string ReadEditionId()
    {
        try
        {
            using var key = Registry.LocalMachine.OpenSubKey(
                @"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
            return key?.GetValue("EditionID") as string ?? "";
        }
        catch
        {
            return "";
        }
    }
}
