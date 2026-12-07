namespace OpsekHardening.Data.RestorePoints;

/// <summary>Shared elevated PowerShell fragments for System Restore.</summary>
internal static class RestorePointPowerShell
{
    internal const string EnableProtectionBody =
        """
        try {
            Enable-ComputerRestore -Drive 'C:\' -ErrorAction Stop | Out-Null
            Write-Output '{"event":"restoreprotection","status":"enabled"}'
        } catch {
            $m = "$($_.Exception.Message)" -replace '[\\\r\n\t"]', ' '
            Write-Output ('{"event":"restoreprotection","status":"failed","message":"' + $m + '"}')
        }
        """;

    /// <summary>
    /// DisableSR=1, set by policy, means off. Otherwise System Restore lists
    /// each protected volume under SPP\Clients, for example
    /// "\\?\Volume{...}\:(C%3A)", and removes the entry when protection is
    /// turned off. Windows 11 does not set DisableSR when protection is turned
    /// off, and GetSystemState is unreliable, so the SPP entry decides.
    /// </summary>
    internal const string QueryProtectionBody =
        """
        $enabled = $false
        try {
            $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
            $disableSr = (Get-ItemProperty -Path $key -Name DisableSR -ErrorAction SilentlyContinue).DisableSR
            if ($disableSr -ne 1) {
                $spp = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SPP\Clients'
                $volumes = (Get-ItemProperty -Path $spp -ErrorAction SilentlyContinue).'{09F7EDC5-294E-4180-AF6A-FB0E6A0E9513}'
                $enabled = [bool](@($volumes) -match '\(C%3A\)')
            }
        } catch { }
        Write-Output ('{"event":"restoreprotection","enabled":' + ($(if ($enabled) { 'true' } else { 'false' })) + '}')
        """;

    /// <summary>
    /// Shared fragment that enables protection, temporarily clears the default
    /// creation throttle, then runs Checkpoint-Computer. Emits exactly one
    /// restorepoint event and restores the machine-wide throttle afterward.
    /// Success requires a higher sequence number, not only a matching description.
    /// Expects $description and $marker to be set by the caller.
    /// </summary>
    internal const string CreateCheckpointBody =
        """
        try {
            Enable-ComputerRestore -Drive 'C:\' -ErrorAction SilentlyContinue | Out-Null
        } catch { }
        $beforeSeq = 0
        $beforePoint = Get-ComputerRestorePoint -ErrorAction SilentlyContinue |
            Sort-Object SequenceNumber -Descending | Select-Object -First 1
        if ($null -ne $beforePoint) {
            $beforeSeq = [int]$beforePoint.SequenceNumber
        }
        $frequencyExisted = $false
        $previousFrequency = $null
        try {
            $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
            if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
            $frequencyProperty = Get-ItemProperty -Path $key -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue
            if ($null -ne $frequencyProperty) {
                $frequencyExisted = $true
                $previousFrequency = $frequencyProperty.SystemRestorePointCreationFrequency
            }
            New-ItemProperty -Path $key -Name SystemRestorePointCreationFrequency -PropertyType DWord -Value 0 -Force | Out-Null
        } catch { }
        $throttled = $false
        try {
            Checkpoint-Computer -Description $description -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop `
                -WarningAction Continue -WarningVariable +opsekWarn
            if ($opsekWarn -match 'cannot be created') {
                $throttled = $true
                Write-Output '{"event":"restorepoint","status":"skipped","message":"A restore point already exists for today; Windows allows only one every 24 hours."}'
            }
        } catch {
            $m = "$($_.Exception.Message)" -replace '[\\\r\n\t"]', ' '
            Write-Output ('{"event":"restorepoint","status":"skipped","message":"' + $m + '"}')
            $throttled = $true
        } finally {
            try {
                if ($frequencyExisted) {
                    New-ItemProperty -Path $key -Name SystemRestorePointCreationFrequency -PropertyType DWord -Value $previousFrequency -Force | Out-Null
                } else {
                    Remove-ItemProperty -Path $key -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue
                }
            } catch { }
        }
        if (-not $throttled) {
            $createdSeq = 0
            foreach ($attempt in 1..8) {
                $newest = Get-ComputerRestorePoint -ErrorAction SilentlyContinue |
                    Sort-Object SequenceNumber -Descending | Select-Object -First 1
                if ($null -ne $newest -and
                    [int]$newest.SequenceNumber -gt $beforeSeq -and
                    ($marker -eq '' -or $newest.Description -eq $marker)) {
                    $createdSeq = [int]$newest.SequenceNumber
                    break
                }
                Start-Sleep -Milliseconds 500
            }
            if ($createdSeq -gt 0) {
                Write-Output ('{"event":"restorepoint","status":"created","sequence":' + $createdSeq + '}')
            } else {
                Write-Output '{"event":"restorepoint","status":"skipped","message":"Windows did not register a new restore point."}'
            }
        }
        """;

    /// <summary>
    /// WMI Restore only stages the operation. Microsoft requires the caller to
    /// restart Windows for the restoration to run.
    /// </summary>
    internal static string RestoreBody(int sequenceNumber) =>
        $$"""
        try {
            $target = Get-ComputerRestorePoint -ErrorAction Stop |
                Where-Object { [int]$_.SequenceNumber -eq {{sequenceNumber}} } |
                Select-Object -First 1
            if ($null -eq $target) {
                throw 'Restore point {{sequenceNumber}} no longer exists.'
            }
            $wmi = Get-WmiObject -List -Namespace root\default -Class SystemRestore
            $result = $wmi.Restore({{sequenceNumber}})
            $code = -1
            if ($result -is [int] -or $result -is [long] -or $result -is [uint32]) {
                $code = [int]$result
            } elseif ($null -ne $result.ReturnValue) {
                $code = [int]$result.ReturnValue
            }
            if ($code -eq 0) {
                & shutdown.exe /r /t 15 /f /d p:0:0 /c "System Restore requested by Opsek Hardening"
                if ($LASTEXITCODE -eq 0) {
                    Write-Output '{"event":"restorereboot","status":"started","restartSeconds":15}'
                } else {
                    Write-Output '{"event":"restorereboot","status":"failed","message":"Restore was staged, but Windows could not schedule the required restart."}'
                }
            } else {
                Write-Output ('{"event":"restorereboot","status":"failed","message":"Restore returned code ' + $code + '"}')
            }
        } catch {
            $m = "$($_.Exception.Message)" -replace '[\\\r\n\t"]', ' '
            Write-Output ('{"event":"restorereboot","status":"failed","message":"' + $m + '"}')
        }
        """;
}
