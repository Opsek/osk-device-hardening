using Microsoft.Win32;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Device;

/// <summary>
/// Reads the machine identity from the registry. Falls back to a neutral
/// DeviceInfo on non Windows hosts so the net8.0 test suite can load the
/// type anywhere.
/// </summary>
public sealed class WindowsDeviceInfoService : IDeviceInfoService
{
    private readonly Lazy<DeviceInfo> _current = new(Read);

    public DeviceInfo Current => _current.Value;

    private static DeviceInfo Read()
    {
        if (!OperatingSystem.IsWindows())
        {
            return DeviceInfo.Unknown;
        }

        try
        {
            using var key = Registry.LocalMachine.OpenSubKey(
                @"SOFTWARE\Microsoft\Windows NT\CurrentVersion");

            var productName = key?.GetValue("ProductName") as string ?? "Windows";
            var displayVersion = key?.GetValue("DisplayVersion") as string ?? "";
            var edition = key?.GetValue("EditionID") as string ?? "";
            var build = key?.GetValue("CurrentBuildNumber") as string ?? "";

            // The registry still reports "Windows 10" on Windows 11; the
            // build number is the reliable discriminator (22000+).
            if (int.TryParse(build, out var buildNumber) && buildNumber >= 22000)
            {
                productName = productName.Replace("Windows 10", "Windows 11");
            }

            var osName = string.IsNullOrEmpty(displayVersion)
                ? productName
                : $"{productName} {displayVersion}";

            return new DeviceInfo(
                OsName: osName,
                Edition: edition,
                BuildNumber: build,
                DeviceName: Environment.MachineName,
                Processor: ReadProcessorName());
        }
        catch (Exception ex) when (ex is System.Security.SecurityException or IOException)
        {
            return DeviceInfo.Unknown;
        }
    }

    private static string ReadProcessorName()
    {
        if (!OperatingSystem.IsWindows())
        {
            return "";
        }

        using var key = Registry.LocalMachine.OpenSubKey(
            @"HARDWARE\DESCRIPTION\System\CentralProcessor\0");
        return (key?.GetValue("ProcessorNameString") as string)?.Trim() ?? "";
    }
}
