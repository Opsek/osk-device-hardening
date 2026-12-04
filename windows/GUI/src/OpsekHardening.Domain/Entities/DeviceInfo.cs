namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Identity of the machine shown in the title bar device chip.
/// </summary>
public sealed record DeviceInfo(
    string OsName,
    string Edition,
    string BuildNumber,
    string DeviceName,
    string Processor)
{
    /// <summary>Compact single line for the title bar, e.g. "DESKTOP-X1 · Windows 11 Pro 23H2".</summary>
    public string TitleBarLine => $"{DeviceName} · {OsName}";

    public static DeviceInfo Unknown { get; } = new(
        OsName: "Windows",
        Edition: "",
        BuildNumber: "",
        DeviceName: Environment.MachineName,
        Processor: "");
}
