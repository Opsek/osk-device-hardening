using System.Diagnostics;
using System.Text.Json;
using OpsekSecurity.Data.PowerShell;
using OpsekSecurity.Domain.Abstractions;
using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Data.RestorePoints;

/// <summary>
/// System Restore integration through elevated PowerShell one shots.
/// The app already runs as administrator; every operation remains behind
/// an explicit navigation or confirmation action.
/// </summary>
public sealed class SystemRestorePointService : IRestorePointService
{
    public async Task<IReadOnlyList<RestorePoint>> ListAsync(CancellationToken cancellationToken = default)
    {
        const string body =
            """
            $points = @(Get-ComputerRestorePoint | ForEach-Object {
                @{
                    sequence    = $_.SequenceNumber
                    description = "$($_.Description)"
                    type        = [int]$_.RestorePointType
                    created     = $_.ConvertToDateTime($_.CreationTime).ToUniversalTime().ToString('o')
                }
            })
            Write-Output ('{"event":"restorepoints","points":' + (ConvertTo-Json @($points) -Compress) + '}')
            """;

        await using var session = ElevatedPowerShellSession.Start(body);
        var points = new List<RestorePoint>();
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            if (TryParsePoints(line, out var parsed))
            {
                points = parsed;
            }
        }

        return points
            .OrderByDescending(p => p.CreatedAt)
            .ToList();
    }

    public async Task<RestorePointInventory> ListWithProtectionAsync(CancellationToken cancellationToken = default)
    {
        const string body =
            """
            $enabled = $false
            try {
                $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
                $disableSr = (Get-ItemProperty -Path $key -Name DisableSR -ErrorAction SilentlyContinue).DisableSR
                if ($disableSr -ne 1) {
                    $enabled = $true
                }
            } catch { }
            Write-Output ('{"event":"restoreprotection","enabled":' + ($(if ($enabled) { 'true' } else { 'false' })) + '}')

            $points = @(Get-ComputerRestorePoint | ForEach-Object {
                @{
                    sequence    = $_.SequenceNumber
                    description = "$($_.Description)"
                    type        = [int]$_.RestorePointType
                    created     = $_.ConvertToDateTime($_.CreationTime).ToUniversalTime().ToString('o')
                }
            })
            Write-Output ('{"event":"restorepoints","points":' + (ConvertTo-Json @($points) -Compress) + '}')

            try {
                $wmi = Get-WmiObject -List -Namespace root\default -Class SystemRestore
                $result = $wmi.GetLastRestoreStatus()
                $code = -1
                if ($result -is [int] -or $result -is [long] -or $result -is [uint32]) {
                    $code = [int]$result
                } elseif ($null -ne $result.ReturnValue) {
                    $code = [int]$result.ReturnValue
                }
                $registry = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -ErrorAction SilentlyContinue
                $detail = "$($registry.RestoreErrorContext)" -replace '[\\\r\n\t"]', ' '
                Write-Output ('{"event":"lastrestore","code":' + $code + ',"detail":"' + $detail + '"}')
            } catch { }
            """;

        await using var session = ElevatedPowerShellSession.Start(body);
        var points = new List<RestorePoint>();
        var protectionEnabled = false;
        RestoreOperationOutcome? lastRestoreOutcome = null;
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            if (TryParseProtectionEnabled(line, out var enabled))
            {
                protectionEnabled = enabled;
            }

            if (TryParsePoints(line, out var parsed))
            {
                points = parsed;
            }

            if (TryParseLastRestoreOutcome(line, out var parsedOutcome))
            {
                lastRestoreOutcome = parsedOutcome;
            }
        }

        return new RestorePointInventory(
            points.OrderByDescending(p => p.CreatedAt).ToList(),
            protectionEnabled,
            lastRestoreOutcome);
    }

    public async Task<string?> CreateAsync(string description, CancellationToken cancellationToken = default)
    {
        var escaped = ElevatedPowerShellSession.EscapeSingleQuoted(description);
        var body =
            $"$description = '{escaped}'\r\n" +
            $"$marker = '{escaped}'\r\n" +
            RestorePointPowerShell.CreateCheckpointBody;

        await using var session = ElevatedPowerShellSession.Start(body);
        string? failure = null;
        var sawOutcome = false;
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            if (Audit.AuditJsonParser.ParseLine(line) is Audit.ParsedLine.RestorePoint rp)
            {
                sawOutcome = true;
                failure = rp.Created ? null : (rp.Message ?? "Restore point creation was skipped.");
            }
        }

        return sawOutcome ? failure : "No response from PowerShell.";
    }

    public async Task<bool> IsProtectionEnabledAsync(CancellationToken cancellationToken = default)
    {
        await using var session = ElevatedPowerShellSession.Start(RestorePointPowerShell.QueryProtectionBody);
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            if (TryParseProtectionEnabled(line, out var enabled))
            {
                return enabled;
            }
        }

        return false;
    }

    public async Task<string?> EnableProtectionAsync(CancellationToken cancellationToken = default)
    {
        await using var session = ElevatedPowerShellSession.Start(RestorePointPowerShell.EnableProtectionBody);
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            if (TryParseProtectionStatus(line, out var enabled, out var message))
            {
                return enabled ? null : (message ?? "Could not enable system protection.");
            }
        }

        return "No response from PowerShell.";
    }

    public async Task<string?> RestoreAsync(int sequenceNumber, CancellationToken cancellationToken = default)
    {
        await using var session = ElevatedPowerShellSession.Start(
            RestorePointPowerShell.RestoreBody(sequenceNumber));
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            if (TryParseRestoreOutcome(line, out var started, out var message))
            {
                return started ? null : (message ?? "Restore could not start.");
            }
        }

        return "No response from PowerShell.";
    }

    public Task OpenSystemRestoreUiAsync()
    {
        Process.Start(new ProcessStartInfo
        {
            FileName = "rstrui.exe",
            UseShellExecute = true,
        });
        return Task.CompletedTask;
    }

    private static bool TryParsePoints(string rawLine, out List<RestorePoint> points)
    {
        points = [];
        var line = rawLine.Trim();
        if (line.Length < 2 || line[0] != '{' || !line.Contains("\"restorepoints\""))
        {
            return false;
        }

        try
        {
            using var doc = JsonDocument.Parse(line);
            var root = doc.RootElement;
            if (!root.TryGetProperty("points", out var pointsProp))
            {
                return false;
            }

            if (pointsProp.ValueKind == JsonValueKind.Array)
            {
                foreach (var element in pointsProp.EnumerateArray())
                {
                    if (ParsePoint(element) is { } p)
                    {
                        points.Add(p);
                    }
                }
            }
            else if (pointsProp.ValueKind == JsonValueKind.Object &&
                     ParsePoint(pointsProp) is { } single)
            {
                points.Add(single);
            }

            return true;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static bool TryParseProtectionEnabled(string rawLine, out bool enabled)
    {
        enabled = false;
        var line = rawLine.Trim();
        if (!line.Contains("\"restoreprotection\"") || !line.Contains("\"enabled\""))
        {
            return false;
        }

        try
        {
            using var doc = JsonDocument.Parse(line);
            enabled = doc.RootElement.TryGetProperty("enabled", out var prop) &&
                        prop.ValueKind == JsonValueKind.True;
            return true;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static bool TryParseProtectionStatus(string rawLine, out bool enabled, out string? message)
    {
        enabled = false;
        message = null;
        var line = rawLine.Trim();
        if (!line.Contains("\"restoreprotection\""))
        {
            return false;
        }

        try
        {
            using var doc = JsonDocument.Parse(line);
            var root = doc.RootElement;
            if (!root.TryGetProperty("status", out var status) ||
                status.ValueKind != JsonValueKind.String)
            {
                return false;
            }

            enabled = status.GetString() == "enabled";
            if (root.TryGetProperty("message", out var msg) && msg.ValueKind == JsonValueKind.String)
            {
                message = msg.GetString();
            }

            return true;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static bool TryParseRestoreOutcome(string rawLine, out bool started, out string? message)
    {
        started = false;
        message = null;
        var line = rawLine.Trim();
        if (!line.Contains("\"restorereboot\""))
        {
            return false;
        }

        try
        {
            using var doc = JsonDocument.Parse(line);
            var root = doc.RootElement;
            if (!root.TryGetProperty("status", out var status) ||
                status.ValueKind != JsonValueKind.String)
            {
                return false;
            }

            started = status.GetString() == "started";
            if (root.TryGetProperty("message", out var msg) && msg.ValueKind == JsonValueKind.String)
            {
                message = msg.GetString();
            }

            return true;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static bool TryParseLastRestoreOutcome(
        string rawLine,
        out RestoreOperationOutcome? outcome)
    {
        outcome = null;
        var line = rawLine.Trim();
        if (!line.Contains("\"lastrestore\""))
        {
            return false;
        }

        try
        {
            using var doc = JsonDocument.Parse(line);
            var root = doc.RootElement;
            if (!root.TryGetProperty("code", out var code) ||
                code.ValueKind != JsonValueKind.Number)
            {
                return false;
            }

            var status = code.GetInt32() switch
            {
                0 => RestoreOperationStatus.Failed,
                1 => RestoreOperationStatus.Succeeded,
                2 => RestoreOperationStatus.Interrupted,
                _ => RestoreOperationStatus.Unknown,
            };
            var detail = root.TryGetProperty("detail", out var detailProperty) &&
                         detailProperty.ValueKind == JsonValueKind.String
                ? detailProperty.GetString()
                : null;
            outcome = new RestoreOperationOutcome(
                status,
                string.IsNullOrWhiteSpace(detail) ? null : detail);
            return true;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static RestorePoint? ParsePoint(JsonElement element)
    {
        if (!element.TryGetProperty("sequence", out var seq) ||
            seq.ValueKind != JsonValueKind.Number)
        {
            return null;
        }

        var description = element.TryGetProperty("description", out var d) &&
                          d.ValueKind == JsonValueKind.String
            ? d.GetString() ?? ""
            : "";

        var createdAt = element.TryGetProperty("created", out var c) &&
                        c.ValueKind == JsonValueKind.String &&
                        DateTimeOffset.TryParse(c.GetString(), out var parsed)
            ? parsed
            : DateTimeOffset.MinValue;

        var kind = element.TryGetProperty("type", out var t) &&
                   t.ValueKind == JsonValueKind.Number
            ? MapKind(t.GetInt32())
            : RestorePointKind.Unknown;

        return new RestorePoint(seq.GetInt32(), description, createdAt, kind);
    }

    private static RestorePointKind MapKind(int wmiType) => wmiType switch
    {
        0 => RestorePointKind.ApplicationInstall,
        1 => RestorePointKind.ApplicationUninstall,
        10 => RestorePointKind.DeviceDriverInstall,
        12 => RestorePointKind.ModifySettings,
        13 => RestorePointKind.CancelledOperation,
        _ => RestorePointKind.Unknown,
    };
}
