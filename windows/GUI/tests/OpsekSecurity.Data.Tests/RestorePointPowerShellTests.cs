using OpsekSecurity.Data.RestorePoints;
using Xunit;

namespace OpsekSecurity.Data.Tests;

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
