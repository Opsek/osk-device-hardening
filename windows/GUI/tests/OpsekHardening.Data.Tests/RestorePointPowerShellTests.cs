using OpsekHardening.Data.RestorePoints;
using Xunit;

namespace OpsekHardening.Data.Tests;

public class RestorePointPowerShellTests
{
    [Fact]
    public void CreateCheckpoint_RequiresNewSequenceAndRestoresFrequency()
    {
        var body = RestorePointPowerShell.CreateCheckpointBody;

        Assert.Contains("$beforeSeq", body);
        Assert.Contains("SequenceNumber -gt $beforeSeq", body);
        Assert.Contains("$previousFrequency", body);
        Assert.Contains("Remove-ItemProperty", body);
    }

    [Fact]
    public void QueryProtection_ReadsTheProtectedVolumesList()
    {
        var body = RestorePointPowerShell.QueryProtectionBody;

        Assert.Contains("SPP\\Clients", body);
        Assert.Contains("{09F7EDC5-294E-4180-AF6A-FB0E6A0E9513}", body);
        Assert.Contains("(C%3A", body);
        Assert.Contains("DisableSR", body);
    }

    [Fact]
    public void Restore_ValidatesTargetAndSchedulesRequiredRestart()
    {
        var body = RestorePointPowerShell.RestoreBody(42);

        Assert.Contains("SequenceNumber -eq 42", body);
        Assert.Contains("Restore point 42 no longer exists.", body);
        Assert.Contains("$code = -1", body);
        Assert.DoesNotContain("$null -eq $result) {\r\n                $code = 0", body);
        Assert.Contains("shutdown.exe /r /t 15 /f", body);
        Assert.Contains("\"restartSeconds\":15", body);
    }
}
