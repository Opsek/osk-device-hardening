# ==========================================
# WINDOWS HARDENING SCRIPT
# Run as Administrator
# ==========================================

param(
    [switch]$Audit,
    [switch]$Harden,
    [string]$Module,
    [switch]$Json,
    [switch]$Force
)

# Elevated runs load only Windows' own modules. PSModulePath is inherited from
# the user's environment, so a module planted in Documents\WindowsPowerShell
# would otherwise auto-load as Administrator on the first cmdlet call. This
# runs before any cmdlet and uses no user controlled environment variable.
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') +
    ';' + [IO.Path]::Combine($PSHOME, 'Modules')

# =========================
# HELP (DEFAULT)
# =========================
if (-not ($Audit -or $Harden -or $Module)) {
    Write-Host @"
Opsek Hardening for Windows

Usage:
  hardening-windows.ps1 -Audit
      Audit only (no changes made)

  hardening-windows.ps1 -Harden
        Apply hardening changes

  hardening-windows.ps1 -Module <Name>
        Run specific module (e.g., Firewall, UAC, DefenderHealth)

  hardening-windows.ps1 -Force
        With -Harden, auto-answer Yes to confirmation prompts (used by the Opsek Hardening app)

Examples:
  hardening-windows.ps1 -Audit
  hardening-windows.ps1 -Harden
  hardening-windows.ps1 -Harden -Force
  hardening-windows.ps1 -Module Firewall
  hardening-windows.ps1 -Audit -Module UAC
  hardening-windows.ps1 -Audit -Json     (adds machine-readable JSON event lines, used by the Opsek Hardening app)
"@ -ForegroundColor Cyan
    exit 0
}

# =========================
# MODE SELECTION
# =========================
if ($Audit -and $Harden) {
    Write-Error "Choose either -Audit or -Harden, not both."
    exit 1
}

$Global:RunMode = if ($Audit) { "AUDIT" } else { "HARDEN" }
$Global:AuditResults = @()

# Modules that threw or whose remediation failed. Any entry makes the run
# exit 1, so a scripted run (CI, scheduled task) cannot read it as success.
$Global:FailedModules = @()

function Is-Audit { $Global:RunMode -eq "AUDIT" }

# =========================
# LOGGING
# =========================
$LogDirectory = Join-Path $env:APPDATA "Opsek Hardening\Logs"
try {
    New-Item -ItemType Directory -Force -Path $LogDirectory -ErrorAction Stop | Out-Null
} catch {
    $LogDirectory = Join-Path $env:TEMP "Opsek Hardening\Logs"
    New-Item -ItemType Directory -Force -Path $LogDirectory | Out-Null
}
$LogFile = Join-Path $LogDirectory "Windows_Hardening_$(Get-Date -Format 'yyyyMMdd_HHmmss_fff').log"

function Log-Event($Message, $Severity = "INFO") {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$ts [$Severity] $Message" | Tee-Object -FilePath $LogFile -Append | Out-Host
}

function Write-Log($msg) {
    Write-Host "[*] $msg" -ForegroundColor Cyan
}

# Machine-readable event lines for the GUI. Emitted alongside the normal
# human output; consumers keep only lines that parse as JSON objects.
function Write-JsonEvent($Data) {
    if ($Json) {
        Write-Output ($Data | ConvertTo-Json -Compress -Depth 4)
    }
}

function Write-JsonSummary {
    if (-not $Json) { return }
    $results = @($Global:AuditResults)
    Write-JsonEvent @{
        event = "summary"
        ok    = @($results | Where-Object { $_.Status -eq "OK" }).Count
        warn  = @($results | Where-Object { $_.Status -eq "WARN" }).Count
        fail  = @($results | Where-Object { $_.Status -eq "FAIL" }).Count
        na    = @($results | Where-Object { $_.Status -eq "NA" }).Count
        total = $results.Count
        log   = $LogFile
    }
}

# =========================
# PRIVILEGE CHECK
# =========================
$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()
).IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)

if (-not $isAdmin) {
    Write-Error "Run as Administrator."
    exit 1
}

# =========================
# SYSTEM INFO
# =========================
$os = Get-CimInstance Win32_OperatingSystem
$osEdition = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").EditionID
if (-not $osEdition) { $osEdition = "unknown" }
$isUEFI = Test-Path "HKLM:\System\CurrentControlSet\Control\SecureBoot\State"
# Microsoft supports Credential Guard only on Enterprise and Education
# (https://learn.microsoft.com/windows/security/identity-protection/credential-guard/).
# Pro Education and SE are not supported.
$supportsCredentialGuard = ($osEdition -match '^(Enterprise|Education|IoTEnterprise|ServerRdsh)') -or
    ($os.ProductType -ne 1)
# RunAsPPL=2 turns LSA protection on without the UEFI lock. Windows enforces
# it from Windows 11 22H2 (build 22621); older builds only honour 1.
$lsaWithoutLockSupported = ([int]$os.BuildNumber -ge 22621)

Write-Log "Mode: $Global:RunMode"
Write-Log "OS: $($os.Caption) ($osEdition)"

# =========================
# CORE ENGINE
# =========================
function Invoke-Module {
    param(
        [string]$Name,
        [scriptblock]$Check,
        [scriptblock]$Apply
    )

    Write-Log $Name

    try {
        $r = & $Check
        $final = $r

        # Register the module before applying the fix so an exception in
        # $Apply cannot drop it from the console and JSON summaries.
        $entry = [PSCustomObject]@{
            Module  = $Name
            Status  = $r.Status
            Message = $r.Message
        }
        $Global:AuditResults += $entry

        Write-JsonEvent @{ event="result"; module=$Name; status=$r.Status; message=$r.Message }

        switch ($r.Status) {
            "OK" {
                Write-Host "  $($r.Message)" -ForegroundColor Green
            }
            "WARN" {
                Write-Host "  $($r.Message)" -ForegroundColor Yellow
            }
            "NA" {
                Write-Host "  $($r.Message)" -ForegroundColor DarkGray
            }
            "FAIL" {
                Write-Host "  $($r.Message)" -ForegroundColor Red
                if (-not (Is-Audit)) {
                    Write-Log "  Applying remediation..."
                    $applyResult = & $Apply
                    $changed = [bool]($applyResult -eq $true)
                    # Cast to bool so ConvertTo-Json emits true/false, not [true]/[false].
                    Write-JsonEvent ([ordered]@{
                        event   = "applied"
                        module  = $Name
                        changed = $changed
                    })
                    # Only re-check when the apply reported a change, so the
                    # log and the summary show the state after the fix.
                    if ($changed) {
                        try { $final = & $Check } catch { }
                    }

                    # A remediation failed when Apply returned $false, or when
                    # it reported a change that the re-check does not confirm.
                    $refused = @($applyResult | Where-Object { $_ -is [bool] -and -not $_ }).Count -gt 0
                    if ((-not $changed -and $refused) -or ($changed -and $final.Status -eq "FAIL")) {
                        $Global:FailedModules += $Name
                    }
                }
            }
        }

        $entry.Status = $final.Status
        $entry.Message = $final.Message

        if ($final.Status -ne $r.Status) {
            Log-Event "$Name : $($r.Status) -> $($final.Status) - $($final.Message)"
        } else {
            Log-Event "$Name : $($final.Status) - $($final.Message)"
        }
    }
    catch {
        $Global:FailedModules += $Name
        Log-Event "$Name failed: ${_}" "ERROR"
        Write-JsonEvent @{ event="error"; module=$Name; message="${_}" }
    }
}

# Exit code of the run: 1 when any module threw or failed its remediation,
# 0 otherwise. The failed modules are logged next to the per-module lines.
function Get-RunExitCode {
    $failed = @($Global:FailedModules | Select-Object -Unique)
    if ($failed.Count -eq 0) { return 0 }
    Log-Event "Failed modules ($($failed.Count)): $($failed -join ', ')" "ERROR"
    return 1
}


function Ask-YesNo($question) {
    if ($Force) {
        Write-Log "Force: answering Yes to: $question"
        return $true
    }
    do {
        $response = Read-Host "$question [Y/N]"
    } while ($response -notmatch '^[YyNn]$')
    return $response -match '^[Yy]$'
}



# =========================
# USER ACCOUNT CONTROL
# =========================

function Check-UAC {
    $v = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name ConsentPromptBehaviorAdmin -ErrorAction SilentlyContinue
    if ($v.ConsentPromptBehaviorAdmin -eq 2) {
        return @{ Status="OK"; Message="UAC Always Notify enabled" }
    }
    return @{ Status="FAIL"; Message="UAC not set to Always Notify" }
}

function Apply-UAC {
    Set-ItemProperty `
        -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name "ConsentPromptBehaviorAdmin" -Value 2
    return $true
}

# =========================
# FIREWALL
# =========================

function Check-Firewall {
    $profiles = Get-NetFirewallProfile

    $disabled = $profiles | Where-Object { -not ${_}.Enabled }
    if ($disabled) {
        return @{
            Status  = "FAIL"
            Message = "One or more firewall profiles are disabled"
        }
    }

    $public = $profiles | Where-Object { ${_}.Name -eq "Public" }
    if ($public.DefaultInboundAction -ne "Block") {
        return @{
            Status  = "FAIL"
            Message = "Public firewall inbound action is not set to Block"
        }
    }

    $noNotify = $profiles | Where-Object { -not ${_}.NotifyOnListen }
    if ($noNotify) {
        return @{
            Status  = "WARN"
            Message = "Firewall enabled but NotifyOnListen is disabled on some profiles"
        }
    }

    return @{
        Status  = "OK"
        Message = "Firewall fully enabled and hardened"
    }
}

function Apply-Firewall {
    Set-NetFirewallProfile -Profile Domain,Public,Private -Enabled True
    Set-NetFirewallProfile -Profile Public -DefaultInboundAction Block
    Set-NetFirewallProfile -Profile Domain,Public,Private -NotifyOnListen True
    return $true
}

# =========================
# EXPLOIT PROTECTION / ASLR, SEHOP
# =========================

function Check-ASLR {
    try {
        # Get system-level ASLR settings via Get-ProcessMitigation
        $mit = Get-ProcessMitigation -System -ErrorAction Stop
        $aslr = $mit.Aslr
        
        # Check all three critical ASLR components
        # Values: "ON"=enabled, "OFF"=disabled, "NOTSET"=using default (which is secure on Win10/11)
        $bottomUpOk = ($aslr.BottomUp -eq "ON" -or $aslr.BottomUp -eq 1 -or $aslr.BottomUp -eq "NOTSET" -or $aslr.BottomUp -eq 2)
        $forceRelocateOk = ($aslr.ForceRelocateImages -eq "ON" -or $aslr.ForceRelocateImages -eq 1 -or $aslr.ForceRelocateImages -eq "NOTSET" -or $aslr.ForceRelocateImages -eq 2)
        $highEntropyOk = ($aslr.HighEntropy -eq "ON" -or $aslr.HighEntropy -eq 1 -or $aslr.HighEntropy -eq "NOTSET" -or $aslr.HighEntropy -eq 2)
        
        # Build list of disabled components
        $disabled = @()
        if (-not $bottomUpOk) { $disabled += "BottomUp" }
        if (-not $forceRelocateOk) { $disabled += "ForceRelocateImages" }
        if (-not $highEntropyOk) { $disabled += "HighEntropy" }
        
        # Return status based on findings
        if ($disabled.Count -eq 0) {
            return @{
                Status  = "OK"
                Message = "ASLR is fully enabled (BottomUp, ForceRelocateImages, HighEntropy)"
            }
        } else {
            $fixMessage = if ($osEdition -eq "Core") {
                "ASLR is typically enabled by default on Windows 10/11. Manual verification: Windows Security > App & browser control (may be limited on Home edition)"
            } else {
                "To fix manually: Windows Security > App & browser control > Exploit protection settings > System settings > Randomize memory allocations (ASLR)"
            }
            
            return @{
                Status  = "FAIL"
                Message = "ASLR components disabled: $($disabled -join ', '). $fixMessage"
            }
        }
        
    } catch {
        # A check that could not run must not read as a pass
        return @{
            Status  = "WARN"
            Message = "Unable to verify ASLR status"
        }
    }
}

function Apply-ASLR {
    try {
        # Enable all three ASLR components at system level
        Set-ProcessMitigation -System -Enable BottomUp,ForceRelocateImages,HighEntropy -ErrorAction Stop
        
        Write-Log "ASLR enabled (BottomUp, ForceRelocateImages, HighEntropy)"
        Log-Event "ASLR protection enabled" "SUCCESS"
        return $true
        
    } catch {
        Write-Log "Failed to enable ASLR: ${_}"
        Log-Event "Failed to enable ASLR: ${_}" "WARNING"
        
        # Provide additional guidance
        if ($osEdition -eq "Core") {
            Write-Log "Note: ASLR is enabled by default on Windows 10/11 Home. Configuration options may be limited on Home edition"
        } else {
            Write-Log "Manual configuration: Windows Security > App & browser control > Exploit protection settings > System settings"
        }
        return $false
    }
}




function Check-SEHOP {
    try {
        # Get system-level SEHOP settings via Get-ProcessMitigation
        $mit = Get-ProcessMitigation -System -ErrorAction Stop
        $sehop = $mit.SeHop
        
        # Check SEHOP status
        # Values: "ON"=enabled, "OFF"=disabled, "NOTSET"=using default
        $sehopEnabled = ($sehop.Enable -eq "ON" -or $sehop.Enable -eq 1 -or $sehop.Enable -eq "NOTSET" -or $sehop.Enable -eq 2)
        
        if ($sehopEnabled) {
            return @{
                Status  = "OK"
                Message = "SEHOP (Structured Exception Handling Overwrite Protection) is enabled"
            }
        } else {
            $fixMessage = if ($osEdition -eq "Core") {
                "SEHOP configuration is limited on Home edition. To verify: Windows Security > App & browser control > Exploit protection settings (may require Pro/Enterprise edition)"
            } else {
                "To fix manually: Windows Security > App & browser control > Exploit protection settings > System settings > Structured Exception Handling Overwrite Protection (SEHOP)"
            }
            
            return @{
                Status  = "FAIL"
                Message = "SEHOP is explicitly disabled. $fixMessage"
            }
        }
        
    } catch {
        # On Home edition or if check fails, provide informational message
        if ($osEdition -eq "Core") {
            return @{
                Status  = "WARN"
                Message = "Unable to verify SEHOP status. SEHOP configuration may be limited on Home edition"
            }
        } else {
            return @{
                Status  = "WARN"
                Message = "Unable to verify SEHOP status: ${_}"
            }
        }
    }
}

function Apply-SEHOP {
    try {
        # Enable SEHOP at system level
        Set-ProcessMitigation -System -Enable SEHOP -ErrorAction Stop
        
        Write-Log "SEHOP (Structured Exception Handling Overwrite Protection) enabled"
        Log-Event "SEHOP protection enabled" "SUCCESS"
        return $true
        
    } catch {
        Write-Log "Failed to enable SEHOP: ${_}"
        
        # Provide edition-specific guidance
        if ($osEdition -eq "Core") {
            Write-Log "Note: SEHOP configuration may be limited on Windows Home edition. This feature is fully configurable on Pro/Enterprise editions"
            Log-Event "Failed to enable SEHOP (limited support on Home edition)" "WARNING"
        } else {
            Write-Log "Manual configuration: Windows Security > App & browser control > Exploit protection settings > System settings > SEHOP"
            Log-Event "Failed to enable SEHOP: ${_}" "WARNING"
        }
        return $false
    }
}




# =========================
# Windows Defender Health
# =========================

function Check-DefenderHealth {
    try {
        $status = Get-MpComputerStatus -ErrorAction Stop

        if ($status.AntivirusEnabled -and $status.RealTimeProtectionEnabled) {
            return @{
                Status  = "OK"
                Message = "Windows Defender is enabled and fully active"
            }
        } elseif ($status.AntivirusEnabled) {
            return @{
                Status  = "WARN"
                Message = "Windows Defender enabled but real-time protection may be disabled"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Windows Defender is disabled (may be controlled by GPO)"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Windows Defender status check unavailable on this system"
        }
    }
}

function Apply-DefenderHealth {
    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -ErrorAction Stop
        Set-MpPreference -PUAProtection Enabled -ErrorAction Stop
        Log-Event "Windows Defender real-time protection enabled" "SUCCESS"
        return $true
    } catch {
        Log-Event "Failed to enable Defender protection: ${_}" "WARNING"
        return $false
    }
}

# =========================
# WINDOWS Update
# =========================


function Check-WindowsUpdate {
    try {
        $svc = Get-Service -Name wuauserv -ErrorAction Stop
        
        # Check startup type - accept both "Automatic" and "AutomaticDelayedStart".
        # The running state is not checked: Windows stops this service when it
        # is idle and starts it again when needed.
        $startupTypeOk = ($svc.StartType -eq "Automatic") -or ($svc.StartType -eq "AutomaticDelayedStart")

        if ($startupTypeOk) {
            return @{
                Status  = "OK"
                Message = "Windows Update service is set to Automatic (StartType: $($svc.StartType))"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Windows Update service not properly configured (Status: $($svc.Status), StartType: $($svc.StartType)). To fix manually: Services > Windows Update > Properties > Startup type: Automatic"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Windows Update service unavailable: ${_}"
        }
    }
}

function Apply-WindowsUpdate {
    try {
        # Set service to Automatic startup
        Set-Service -Name wuauserv -StartupType Automatic -ErrorAction Stop
        Write-Log "Windows Update service set to Automatic startup"
        
        # Start the service if it's not running
        $svc = Get-Service -Name wuauserv
        if ($svc.Status -ne "Running") {
            Start-Service -Name wuauserv -ErrorAction Stop
            Write-Log "Windows Update service started"
        }
        
        Log-Event "Windows Update service enabled and started" "SUCCESS"
        return $true
        
    } catch {
        Write-Log "Failed to configure Windows Update service: ${_}"
        Log-Event "Windows Update setup failed: ${_}" "WARNING"
        return $false
    }
}


# =========================
# MEMORY INTEGRITY (HVCI)
# =========================

function Check-MemoryIntegrity {
    $key = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity"
    try {
        $v = Get-ItemProperty -Path $key -Name Enabled -ErrorAction SilentlyContinue
        if ($v.Enabled -eq 1) {
            # The registry value only asks for HVCI. Windows reports whether it
            # really runs: SecurityServicesRunning contains 2 when HVCI runs.
            $dg = $null
            try {
                $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction Stop
            } catch { }
            if ($null -eq $dg) {
                return @{
                    Status  = "WARN"
                    Message = "Memory Integrity (HVCI) is turned on, but Windows did not report if it runs"
                }
            }
            if (@($dg.SecurityServicesRunning) -contains 2) {
                return @{
                    Status  = "OK"
                    Message = "Memory Integrity (HVCI) is enabled and running"
                }
            }
            return @{
                Status  = "WARN"
                Message = "Memory Integrity (HVCI) is turned on but does not run. Restart the PC. If it still does not run, the CPU virtualization or a driver blocks it."
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Memory Integrity (HVCI) is disabled"
            }
        }
    } catch {
        return @{
            Status  = "FAIL"
            Message = "Memory Integrity (HVCI) not configured"
        }
    }
}

function Apply-MemoryIntegrity {
    $basePath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios"
    $hvcPath  = "$basePath\HypervisorEnforcedCodeIntegrity"

    # Ensure parent keys exist
    New-Item -Path $basePath -Force | Out-Null
    New-Item -Path $hvcPath -Force | Out-Null

    # Enable Memory Integrity
    New-ItemProperty -Path $hvcPath `
        -Name "Enabled" -PropertyType DWord -Value 1 -Force | Out-Null
    Log-Event "Memory Integrity (HVCI) enabled" "SUCCESS"
    return $true
}


# =========================
# Credential Guard
# =========================

function Check-CredentialGuard {

    if (-not $supportsCredentialGuard) {
        return @{
            Status  = "NA"
            Message = "Not available on this edition ($osEdition). Credential Guard needs Windows Enterprise or Education."
        }
    }

    try {
        $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
        if (-not $cpu.VirtualizationFirmwareEnabled) {
            return @{
                Status  = "WARN"
                Message = "CPU virtualization not enabled (Credential Guard cannot run)"
            }
        }

        $vbs = Get-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\DeviceGuard" -Name EnableVirtualizationBasedSecurity -ErrorAction SilentlyContinue
        $lsa = Get-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Lsa" -Name LsaCfgFlags -ErrorAction SilentlyContinue

        # LsaCfgFlags: 1 = on with a UEFI lock, 2 = on without the lock.
        if ($vbs.EnableVirtualizationBasedSecurity -eq 1 -and ($lsa.LsaCfgFlags -eq 1 -or $lsa.LsaCfgFlags -eq 2)) {
            return @{
                Status  = "OK"
                Message = "Credential Guard configured (reboot may be required)"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Credential Guard not configured"
            }
        }

    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check Credential Guard: ${_}"
        }
    }
}

function Apply-CredentialGuard {

    if (-not $supportsCredentialGuard) {
        Write-Log "Credential Guard is not supported on this edition ($osEdition), skipping"
        return $false
    }

    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    if (-not $cpu.VirtualizationFirmwareEnabled) {
        Write-Log "CPU virtualization not enabled, Credential Guard cannot be applied" 
        return $false
    }

    try {
        # Enable Credential Guard
        reg add "HKLM\System\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 1 /f | Out-Null
        reg add "HKLM\System\CurrentControlSet\Control\DeviceGuard" /v RequirePlatformSecurityFeatures /t REG_DWORD /d 1 /f | Out-Null
        # 2 = on without the UEFI lock, so System Restore can undo it.
        reg add "HKLM\System\CurrentControlSet\Control\Lsa" /v LsaCfgFlags /t REG_DWORD /d 2 /f | Out-Null
        Log-Event "Credential Guard policy set (reboot required)" "SUCCESS"
        return $true
    } catch {
        Log-Event "Credential Guard setup failed: ${_}" "WARNING"
        return $false
    }
}


# =========================
# Disable Office Word Macros (all users)
# =========================

function Check-WordMacros {
    $profiles = Get-CimInstance Win32_UserProfile |
                Where-Object { ${_}.LocalPath -and (Test-Path "$(${_}.LocalPath)\NTUSER.DAT") -and -not ${_}.Special }

    $allGood = $true
    foreach ($profile in $profiles) {
        $sid = $profile.SID
        $hiveLoaded = Test-Path "Registry::HKEY_USERS\$sid"

        if (-not $hiveLoaded) {
            try {
                reg load "HKU\$sid" "$($profile.LocalPath)\NTUSER.DAT" | Out-Null
            } catch {
                Write-Log "Cannot load registry for SID $sid ${_}"
                $allGood = $false
                continue
            }
        }

        try {
            $officeKey = "Registry::HKEY_USERS\$sid\Software\Microsoft\Office\16.0\Word\Security"
            $vba = Get-ItemProperty -Path $officeKey -Name "VBAWarnings" -ErrorAction SilentlyContinue
            if ($vba.VBAWarnings -ne 4) {
                $allGood = $false
            }
        } finally {
            if (-not $hiveLoaded) {
                reg unload "HKU\$sid" | Out-Null
            }
        }
    }

    if ($allGood) {
        return @{
            Status  = "OK"
            Message = "Word macros disabled for all local users"
        }
    } else {
        return @{
            Status  = "FAIL"
            Message = "Word macros not properly disabled for some users"
        }
    }
}

function Apply-WordMacros {
    Write-Log "WARNING: This setting affects ALL local user profiles."
    Write-Log "Group Policy is recommended for enterprise environments."

    $profiles = Get-CimInstance Win32_UserProfile |
                Where-Object { ${_}.LocalPath -and (Test-Path "$(${_}.LocalPath)\NTUSER.DAT") -and -not ${_}.Special }

    foreach ($profile in $profiles) {
        $sid = $profile.SID
        $hiveLoaded = Test-Path "Registry::HKEY_USERS\$sid"

        if (-not $hiveLoaded) {
            reg load "HKU\$sid" "$($profile.LocalPath)\NTUSER.DAT" | Out-Null
        }

        try {
            $officeKey = "Registry::HKEY_USERS\$sid\Software\Microsoft\Office\16.0\Word\Security"
            New-Item -Path $officeKey -Force | Out-Null
            New-ItemProperty -Path $officeKey -Name "VBAWarnings" -PropertyType DWord -Value 4 -Force | Out-Null
            Write-Log "Macros disabled for user SID: $sid"
        } finally {
            if (-not $hiveLoaded) {
                reg unload "HKU\$sid" | Out-Null
            }
        }
    }

    Log-Event "Office Word macros disabled for all local user profiles" "INFO"
    return $true
}


# =========================
# Screen Timeout Policy
# =========================

# Effective monitor timeout (VIDEOIDLE) of the active power scheme, in
# seconds, as reported by powercfg: @{ AC = <int64>; DC = <int64> }, or
# $null when it cannot be read. The registry is not a reliable source: a
# value is stored under User\PowerSchemes only once it was changed, and the
# value in force otherwise does not always match the documented defaults.
# powercfg prints the possible minimum, maximum and increment, then the
# current AC and DC indexes, each as 0x hex. The labels are localized, so
# only the order is used: the last two hex values are AC, then DC.
function Get-VideoIdleSetting {
    $output = & powercfg /query SCHEME_CURRENT 7516b95f-f776-4464-8c53-06167f40cc99 3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e 2>$null
    if ($LASTEXITCODE -ne 0 -or $null -eq $output) {
        return $null
    }
    $values = @([regex]::Matches(($output -join "`n"), '0x([0-9a-fA-F]{1,8})') | ForEach-Object {
        [Convert]::ToInt64($_.Groups[1].Value, 16)
    })
    if ($values.Count -lt 2) {
        return $null
    }
    return @{ AC = $values[-2]; DC = $values[-1] }
}

function Check-ScreenTimeout {
    try {
        $setting = Get-VideoIdleSetting
        if ($null -eq $setting) {
            throw "powercfg did not report the monitor timeout of the active power scheme"
        }
        $acValue = $setting.AC
        $dcValue = $setting.DC

        # The DC (battery) value only applies to a machine with a battery.
        # On desktops and most VMs it is never used, so it is not checked.
        $hasBattery = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue).Count -gt 0

        # Minutes, as the results table shows them; 0 means never.
        $acMinutes = [math]::Round($acValue / 60, 1)
        if ($hasBattery) {
            $dcMinutes = [math]::Round($dcValue / 60, 1)
            if ($acValue -eq 60 -and $dcValue -eq 60) {
                return @{
                    Status  = "OK"
                    Message = "Screen timeout set to 1 minute for AC and DC"
                }
            }
            return @{
                Status  = "FAIL"
                Message = "Screen timeout not set to 1 minute (AC: $acMinutes min, DC: $dcMinutes min)"
            }
        }

        if ($acValue -eq 60) {
            return @{
                Status  = "OK"
                Message = "Screen timeout set to 1 minute (no battery, so only the AC value applies)"
            }
        }
        return @{
            Status  = "FAIL"
            Message = "Screen timeout not set to 1 minute (AC: $acMinutes min; no battery, so only the AC value applies)"
        }

    } catch {
        return @{
            Status  = "FAIL"
            Message = "Unable to check screen timeout: ${_}"
        }
    }
}

function Apply-ScreenTimeout {
    $changed = $false
    try {
        $null = & powercfg /change monitor-timeout-ac 1
        $null = & powercfg /change monitor-timeout-dc 1
        $check = Check-ScreenTimeout
        if ($check.Status -eq "OK") {
            Log-Event "Screen timeout set to 1 minute for AC and DC" "INFO"
            $changed = $true
        }
    } catch {
        Log-Event "Failed to set screen timeout: $_" "ERROR"
    }
    return $changed
}



# =========================
# LSA Protection (RunAsPPL)
# =========================

function Check-LSAProtection {
    try {
        $lsa = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name RunAsPPL -ErrorAction SilentlyContinue
        # 1 = on with a UEFI lock, 2 = on without the lock (enforced from 22H2).
        if ($lsa.RunAsPPL -eq 1 -or ($lsa.RunAsPPL -eq 2 -and $lsaWithoutLockSupported)) {
            return @{
                Status  = "OK"
                Message = "LSA Protection (RunAsPPL) is enabled"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "LSA Protection (RunAsPPL) is disabled"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check LSA Protection: ${_}"
        }
    }
}

function Apply-LSAProtection {
    try {
        # Without the UEFI lock where Windows enforces it, so System Restore can
        # undo it. Windows 11 21H2 honours only 1, which also sets the lock.
        $value = if ($lsaWithoutLockSupported) { 2 } else { 1 }
        reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v RunAsPPL /t REG_DWORD /d $value /f | Out-Null
        Log-Event "LSA Protection (RunAsPPL) enabled" "SUCCESS"
        return $true
    } catch {
        Log-Event "Failed to enable LSA Protection (RunAsPPL): ${_}" "WARNING"
        return $false
    }
}

# =========================
# Secure Boot
# =========================

function Check-SecureBoot {
    try {
        if (-not $isUEFI) {
            return @{
                Status  = "WARN"
                Message = "Secure Boot not available (Legacy BIOS detected)"
            }
        } elseif (Confirm-SecureBootUEFI) {
            return @{
                Status  = "OK"
                Message = "Secure Boot is enabled"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Secure Boot is disabled. Enable in UEFI settings"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Secure Boot check failed: ${_}"
        }
    }
}

function Apply-SecureBoot {
    Write-Log "Cannot apply Secure Boot via script. Please enable in UEFI firmware settings."
    return $false
}

# =========================
# Disable SMBv1 Protocol
# =========================

function Check-SMBv1 {
    try {
        $feature = Get-WindowsOptionalFeature -Online -FeatureName "SMB1Protocol" -ErrorAction Stop
        if ($feature.State -eq "Disabled") {
            return @{
                Status  = "OK"
                Message = "SMBv1 protocol is disabled"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "SMBv1 protocol is enabled"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check SMBv1 status: ${_}"
        }
    }
}

function Apply-SMBv1 {
    try {
        Disable-WindowsOptionalFeature -Online -FeatureName "SMB1Protocol" -NoRestart
        Log-Event "SMBv1 protocol disabled" "SUCCESS"
        return $true
    } catch {
        Log-Event "Failed to disable SMBv1 protocol: ${_}" "WARNING"
        return $false
    }
}

# =========================
# Microsoft / Online Accounts Check
# =========================

function Check-OnlineAccounts {
    try {
        $users = Get-LocalUser -ErrorAction Stop | Select-Object Name, Enabled, PrincipalSource
        $onlineUsers = $users | Where-Object { ${_}.PrincipalSource -in @("MicrosoftAccount", "Domain", "Unknown") }

        if ($onlineUsers) {
            $msg = "Online / Microsoft-backed accounts detected: " + (($onlineUsers | ForEach-Object { ${_}.Name }) -join ", ")
            return @{
                Status  = "WARN"
                Message = $msg
            }
        } else {
            return @{
                Status  = "OK"
                Message = "No Microsoft / online accounts detected"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Get-LocalUser unavailable on this system. Skipping account detection"
        }
    }
}

function Apply-OnlineAccounts {
    Write-Log "No automatic remediation possible for Microsoft / online accounts. Consider migrating to local-only accounts."
    return $false
}


# =========================
# Enforce Password on Wake / Resume
# =========================

function Check-PasswordOnWake {
    try {
        $key = "HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\0e796bdb-100d-47d6-a2d5-f7d2daa51f51"
        $ac = (Get-ItemProperty -Path $key -Name "ACSettingIndex" -ErrorAction SilentlyContinue).ACSettingIndex
        $dc = (Get-ItemProperty -Path $key -Name "DCSettingIndex" -ErrorAction SilentlyContinue).DCSettingIndex

        if ($ac -eq 1 -and $dc -eq 1) {
            return @{
                Status  = "OK"
                Message = "Machine-level password on wake/resume enforced (AC & DC)"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Password on wake/resume not fully enforced"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check wake/resume password policy: ${_}"
        }
    }
}

function Apply-PasswordOnWake {
    try {
        $key = "HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\0e796bdb-100d-47d6-a2d5-f7d2daa51f51"
        New-Item -Path $key -Force | Out-Null
        New-ItemProperty -Path $key -Name "ACSettingIndex" -PropertyType DWord -Value 1 -Force | Out-Null
        New-ItemProperty -Path $key -Name "DCSettingIndex" -PropertyType DWord -Value 1 -Force | Out-Null

        Write-Log "Machine-level power policy applied (AC and DC)"
        Write-Log "WARNING: Screen saver password is user-level and requires per-user configuration."
        Write-Log "Run 'control desk.cpl' as each user to set 'Password protected' screensaver."

        Log-Event "Password on wake/resume enforced (machine-level)" "SUCCESS"
        return $true
    } catch {
        Log-Event "Failed to enforce password on wake/resume: ${_}" "WARNING"
        return $false
    }
}

# =========================
# Show File Extensions
# =========================

function Check-FileExtensions {
    try {
        $key = "HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        $value = (Get-ItemProperty -Path $key -Name "HideFileExt" -ErrorAction SilentlyContinue).HideFileExt

        if ($value -eq 0) {
            return @{
                Status  = "OK"
                Message = "File extensions are visible"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "File extensions are hidden"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check file extension visibility: ${_}"
        }
    }
}

function Apply-FileExtensions {
    try {
        $key = "HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        if (-not (Test-Path $key)) {
            New-Item -Path $key -Force | Out-Null
        }

        if (Get-ItemProperty -Path $key -Name "HideFileExt" -ErrorAction SilentlyContinue) {
            Set-ItemProperty -Path $key -Name "HideFileExt" -Value 0 -ErrorAction Stop
        } else {
            New-ItemProperty -Path $key -Name "HideFileExt" -PropertyType DWord -Value 0 -Force | Out-Null
        }

        Write-Log "Policy set: file extensions will be visible"
        Log-Event "File extension visibility enabled" "SUCCESS"
        return $true
    } catch {
        Log-Event "Failed to set file extension visibility: $(${_}.Exception.Message)" "WARNING"
        return $false
    }
}



# =========================
# Disable Windows Copilot / AI Features
# =========================

function Check-WindowsCopilot {
    $copilotKeyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot"
    $shellKeyPath   = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Shell\Copilot"

    $statusList = @()

    try {
        $copilot = Get-ItemProperty -Path $copilotKeyPath -Name "TurnOffWindowsCopilot" -ErrorAction SilentlyContinue
        if ($copilot.TurnOffWindowsCopilot -eq 1) {
            $statusList += "Copilot machine policy disabled"
        } else {
            $statusList += "Copilot machine policy enabled"
        }
    } catch {
        $statusList += "Copilot machine policy unavailable"
    }

    try {
        $button = Get-ItemProperty -Path $shellKeyPath -Name "IsCopilotAvailable" -ErrorAction SilentlyContinue
        if ($button.IsCopilotAvailable -eq 0) {
            $statusList += "Copilot button disabled"
        } else {
            $statusList += "Copilot button enabled"
        }
    } catch {
        $statusList += "Copilot button registry not available"
    }

    $fail = $statusList | Where-Object { ${_} -match "enabled" }
    if ($fail) {
        return @{
            Status  = "FAIL"
            Message = $statusList -join " | "
        }
    } else {
        return @{
            Status  = "OK"
            Message = $statusList -join " | "
        }
    }
}

function Apply-WindowsCopilot {
    $copilotKeyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot"
    $shellKeyPath   = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Shell\Copilot"
    $changed = $false

    try {
        New-Item -Path $copilotKeyPath -Force | Out-Null
        New-ItemProperty -Path $copilotKeyPath -Name "TurnOffWindowsCopilot" -PropertyType DWord -Value 1 -Force | Out-Null
        Log-Event "Copilot disabled via machine policy" "SUCCESS"
        $changed = $true
    } catch {
        Log-Event "Copilot policy not available on this Windows version" "WARNING"
    }

    try {
        New-Item -Path $shellKeyPath -Force | Out-Null
        New-ItemProperty -Path $shellKeyPath -Name "IsCopilotAvailable" -PropertyType DWord -Value 0 -Force | Out-Null
        $changed = $true
    } catch {
        Write-Log "Copilot button registry not available (older Windows version)"
    }

    return $changed
}


# =========================
# USER CONFIRMATION REQUIRED FUNCTIONS
# =========================


# =========================
# OneDrive Removal / Disable
# =========================

function Check-OneDrive {
    try {
        $oneDriveRunning = Get-Process -Name OneDrive -ErrorAction SilentlyContinue
        $oneDrivePolicy  = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive" -Name "DisableFileSyncNGSC" -ErrorAction SilentlyContinue).DisableFileSyncNGSC

        $statusList = @()
        if ($oneDriveRunning) { $statusList += "OneDrive process running" }
        if ($oneDrivePolicy -ne 1) { $statusList += "OneDrive file sync not disabled via policy" }

        if ($statusList) {
            return @{
                Status  = "FAIL"
                Message = $statusList -join " | "
            }
        } else {
            return @{
                Status  = "OK"
                Message = "OneDrive uninstalled / disabled"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check OneDrive status: ${_}"
        }
    }
}

function Apply-OneDrive {
    $changed = $false

    # Ask user before uninstall
    if (Ask-YesNo "Do you want to UNINSTALL the OneDrive client?") {
        try {
            Get-Process -Name OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 2

            $setupExes = @(
                "$env:SystemRoot\SysWOW64\OneDriveSetup.exe",
                "$env:SystemRoot\System32\OneDriveSetup.exe"
            )

            foreach ($exe in $setupExes) {
                if (Test-Path $exe) {
                    Start-Process -FilePath $exe -ArgumentList "/uninstall" -NoNewWindow -Wait -ErrorAction SilentlyContinue
                    Write-Log "   Executed: $exe /uninstall"
                    $changed = $true
                    break
                }
            }
        } catch {
            Write-Log "Failed to uninstall OneDrive: ${_}"
        }
    } else {
        Write-Log "-> Skipping OneDrive uninstall."
    }

    try {
        $key = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive"
        New-Item -Path $key -Force | Out-Null
        New-ItemProperty -Path $key -Name "DisableFileSyncNGSC" -PropertyType DWord -Value 1 -Force | Out-Null
        $changed = $true
    } catch {
        Write-Log "Failed to apply OneDrive policy: ${_}"
    }

    return $changed
}



# =========================
# Disk Encryption (BitLocker / Device Encryption)
# =========================

function Check-DiskEncryption {
    $edition = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").EditionID
    $systemDrive = (Get-CimInstance Win32_OperatingSystem).SystemDrive
    $isHome = $edition -match '^Core'
    $editionLabel = if ($isHome) { "Home Device Encryption" } else { "BitLocker" }

    try {
        if (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue) {
            $volume = Get-BitLockerVolume -MountPoint $systemDrive -ErrorAction Stop
            $volumeStatus = "$($volume.VolumeStatus)"
            $protectionStatus = "$($volume.ProtectionStatus)"
            $percentage = [int]$volume.EncryptionPercentage
            $method = "$($volume.EncryptionMethod)"
            $protectorTypes = @($volume.KeyProtector | ForEach-Object {
                "$($_.KeyProtectorType)"
            }) -join ", "
            if ([string]::IsNullOrWhiteSpace($protectorTypes)) {
                $protectorTypes = "none"
            }

            $message = "${editionLabel} on ${systemDrive} state=${volumeStatus}, protection=${protectionStatus}, encrypted=${percentage}%, method=${method}, protectors=${protectorTypes}"

            if ($protectionStatus -eq "On" -and $volumeStatus -eq "FullyEncrypted") {
                return @{ Status = "OK"; Message = $message }
            }
            if ($protectionStatus -eq "On" -and $volumeStatus -eq "EncryptionInProgress") {
                return @{ Status = "WARN"; Message = "${message} | Encryption is still in progress." }
            }
            if ($volumeStatus -eq "EncryptionInProgress" -or $volumeStatus -eq "EncryptionPaused") {
                return @{ Status = "WARN"; Message = "${message} | Encryption is incomplete." }
            }
            if ($volumeStatus -eq "DecryptionInProgress" -or $volumeStatus -eq "DecryptionPaused") {
                return @{ Status = "FAIL"; Message = "${message} | The system drive is being decrypted." }
            }
            if ($volumeStatus -eq "FullyEncrypted" -and $protectionStatus -ne "On") {
                return @{ Status = "FAIL"; Message = "${message} | The drive is encrypted but protection is suspended or waiting for activation." }
            }
            return @{ Status = "FAIL"; Message = "${message} | The system drive is not protected." }
        }

        $escapedDrive = $systemDrive.Replace('\', '\\')
        $encryptable = Get-CimInstance `
            -Namespace "root\cimv2\security\microsoftvolumeencryption" `
            -ClassName Win32_EncryptableVolume `
            -Filter "DriveLetter='${escapedDrive}'" `
            -ErrorAction Stop
        if (-not $encryptable) {
            return @{ Status = "FAIL"; Message = "${editionLabel} is unavailable for the system drive." }
        }

        $protection = $encryptable | Invoke-CimMethod -MethodName GetProtectionStatus -ErrorAction Stop
        $conversion = $encryptable | Invoke-CimMethod -MethodName GetConversionStatus -ErrorAction Stop
        $conversionNames = @{
            0 = "FullyDecrypted"
            1 = "FullyEncrypted"
            2 = "EncryptionInProgress"
            3 = "DecryptionInProgress"
            4 = "EncryptionPaused"
            5 = "DecryptionPaused"
        }
        $state = $conversionNames[[int]$conversion.ConversionStatus]
        if (-not $state) { $state = "Unknown" }
        $percentage = [int]$conversion.EncryptionPercentage
        $message = "${editionLabel} on ${systemDrive} state=${state}, protection=$($protection.ProtectionStatus), encrypted=${percentage}%"
        if ($protection.ProtectionStatus -eq 1 -and $conversion.ConversionStatus -eq 1) {
            return @{ Status = "OK"; Message = $message }
        }
        return @{ Status = "FAIL"; Message = "${message} | The system drive is not fully protected." }
    } catch {
        return @{
            Status  = "FAIL"
            Message = "Unable to determine disk encryption state on ${systemDrive}: ${_}"
        }
    }
}

function Apply-DiskEncryption {
    $edition = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").EditionID
    $docsUrl = "https://support.microsoft.com/windows/bitlocker-overview-44c0c61c-989d-4a69-8822-b95cd49b1bbf"
    if ($edition -match '^Core') {
        Write-Log "Disk encryption is a manual control on Windows Home."
        Write-Log "Open Settings > Privacy & security (Device encryption appears there when available)."
        Write-Log "Microsoft instructions: $docsUrl"
    } else {
        Write-Log "Disk encryption is a manual control in this release."
        Write-Log "Open BitLocker Drive Encryption from Control Panel and verify recovery-key storage before enabling protection."
        Write-Log "Microsoft instructions: $docsUrl"
    }
    return $false
}


# =========================
# Block USB Removable Device Installation
# =========================

function Check-BlockUSB {
    try {
        $value = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceInstall\Restrictions" -Name "DenyRemovableDevices" -ErrorAction SilentlyContinue).DenyRemovableDevices
        if ($value -eq 1) {
            return @{
                Status  = "OK"
                Message = "USB removable device installation is blocked"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "USB removable device installation is allowed"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check USB device installation policy: ${_}"
        }
    }
}

function Apply-BlockUSB {
    if (Ask-YesNo "Do you want to BLOCK installation of USB removable devices?") {
        try {
            reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeviceInstall\Restrictions" /v DenyRemovableDevices /t REG_DWORD /d 1 /f
            Log-Event "USB removable device installation blocked" "SUCCESS"
            return $true
        } catch {
            Log-Event "Failed to block USB device installation: ${_}" "WARNING"
            return $false
        }
    } else {
        Write-Log "-> Skipping USB block."
        return $false
    }
}


# =========================
# Set Secure DNS (9.9.9.9)
# =========================

function Check-SecureDNS {
    try {
        $dnsServers = Get-DnsClientServerAddress -AddressFamily IPv4

        $dnsServers | ForEach-Object {
            Write-Log "Interface $($_.InterfaceAlias) DNS: $($_.ServerAddresses -join ", ")"
        }

        $matching = @($dnsServers | Where-Object {
            ($_.ServerAddresses | Where-Object { $_.Trim() -eq "9.9.9.9" }).Count -gt 0
        })
        Write-Host "$($matching.Count)"
        if ($matching.Count -gt 0) {
            return @{
                Status  = "OK"
                Message = "At least one IPv4 interface is configured with secure DNS 9.9.9.9"
            }
        }
        else {
            return @{
                Status  = "FAIL"
                Message = "No IPv4 interface is configured with secure DNS 9.9.9.9"
            }
        }

    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check DNS settings: $_"
        }
    }
}

function Apply-SecureDNS {

    # Ask user if they want to configure secure DNS
    if (-not (Ask-YesNo "Do you want to configure secure DNS (9.9.9.9)?")) {
        Write-Log "-> Keeping current DNS configuration."
        return $false
    }

    $changed = $false
    try {
        # Retrieve all IPv4 DNS client interfaces
        $dnsAdapters = Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop

        # Retrieve full network adapter details
        $netAdapters = Get-NetAdapter -ErrorAction Stop

        foreach ($dns in $dnsAdapters) {

            # Match DNS entry with its corresponding network adapter
            $adapter = $netAdapters | Where-Object { $_.InterfaceIndex -eq $dns.InterfaceIndex }

            # Skip if adapter not found or not active
            if (-not $adapter -or $adapter.Status -ne "Up") { continue }

            # Log adapter information
            Write-Log ""
            Write-Log "Detected network interface:"
            Write-Log "   Name        : $($adapter.Name)"
            Write-Log "   Description : $($adapter.InterfaceDescription)"
            Write-Log "   Media Type  : $($adapter.MediaType)"
            Write-Log ""

            # Detect potential VPN, virtual, or tunnel adapters
            if ($adapter.InterfaceDescription -match "VPN|TAP|Tunnel|PPP|Virtual|Hyper-V") {
                Write-Log "WARNING: This interface appears to be a VPN or tunnel adapter." "WARNING"
                Write-Log "Overriding DNS may break internal name resolution." "WARNING"
                Write-Log "You may lose access to internal or corporate resources." "WARNING"
                Write-Log ""
            }

            # Prompt user for this interface
            if (Ask-YesNo "Apply secure DNS to this interface?") {
                try {
                    # Apply Quad9 DNS
                    Set-DnsClientServerAddress `
                        -InterfaceIndex $adapter.InterfaceIndex `
                        -ServerAddresses "9.9.9.9" `
                        -ErrorAction Stop

                    Log-Event "DNS successfully applied to interface $($adapter.Name)" "SUCCESS"
                    $changed = $true
                } catch {
                    Log-Event "Failed to configure DNS on $($adapter.Name): $_" "WARNING"
                }
            } else {
                Write-Log "-> Interface skipped."
            }
        }

        # Validate DNS resolution against Quad9
        Write-Log ""
        Write-Log "Validating DNS resolution..."
        $validation = Resolve-DnsName -Name "example.com" -Server "9.9.9.9" -ErrorAction SilentlyContinue

        if ($validation) {
            Log-Event "DNS validation successful." "SUCCESS"
        } else {
            Log-Event "DNS validation failed - check connectivity." "WARNING"
        }

    } catch {
        # Catch global failure
        Log-Event "DNS configuration failed: $_" "ERROR"
    }

    return $changed
}



# =========================
# Controlled Folder Access (CFA)
# =========================

function Check-CFA {
    try {
        $cfaStatus = Get-MpPreference | Select-Object -ExpandProperty EnableControlledFolderAccess
        
        # $cfaStatus 0=Disabled, 1=Enabled, 2=AuditMode
        if ($cfaStatus -eq 1) {
            return @{
                Status  = "OK"
                Message = "Controlled Folder Access is enabled"
            }
        } elseif ($cfaStatus -eq 2) {
            return @{
                Status  = "WARN"
                Message = "Controlled Folder Access is in Audit Mode"
            }
        } else {
            return @{
                Status  = "FAIL"
                Message = "Controlled Folder Access is disabled"
            }
        }
    } catch {
        return @{
            Status  = "WARN"
            Message = "Unable to check Controlled Folder Access status: ${_}"
        }
    }
}

function Apply-CFA {
    Write-Log "   WARNING: Controlled Folder Access may block legitimate applications."
    Write-Log "   Protected folders: Documents, Desktop, Downloads, Pictures, Videos, Music."
    Write-Log "   You will need to manually allow apps in: Windows Security -> Virus and threat protection -> Manage settings -> Allowed apps"

    if (Ask-YesNo "Do you really want to ENABLE Controlled Folder Access?") {
        try {
            Set-MpPreference -EnableControlledFolderAccess Enabled
            Write-Log "Controlled Folder Access enabled. REBOOT may be required for full effect."
            Log-Event "Controlled Folder Access enabled" "SUCCESS"
            return $true
        } catch {
            Log-Event "Failed to enable Controlled Folder Access: ${_}" "WARNING"
            return $false
        }
    } else {
        Write-Log "-> Skipping Controlled Folder Access."
        return $false
    }
}


# =========================
# MODULE REGISTRY
# =========================
$Modules = @(
    @{
        Name  = "User Account Control (Always Notify)"
        Alias = @("UAC")
        Check = { Check-UAC }
        Apply = { Apply-UAC }
    },
    @{
        Name  = "Windows Firewall"
        Alias = @("Firewall")
        Check = { Check-Firewall }
        Apply = { Apply-Firewall }
    },
        @{
        Name  = "ASLR Enforcement"
        Alias = @("ASLR")
        Check = { Check-ASLR }
        Apply = { Apply-ASLR }
    },
        @{
        Name  = "SEHOP Enforcement"
        Alias = @("SEHOP")
        Check = { Check-SEHOP }
        Apply = { Apply-SEHOP }
    },
    @{
        Name  = "Windows Defender Health"
        Alias = @("DefenderHealth")
        Check = { Check-DefenderHealth }
        Apply = { Apply-DefenderHealth }
    },
    @{
        Name  = "Windows Update Service"
        Alias = @("WindowsUpdate")
        Check = { Check-WindowsUpdate }
        Apply = { Apply-WindowsUpdate }
    },
    @{
        Name  = "Memory Integrity (HVCI)"
        Alias = @("MemoryIntegrity", "HVCI")
        Check = { Check-MemoryIntegrity }
        Apply = { Apply-MemoryIntegrity }
    },
    @{
        Name  = "Credential Guard"
        Alias = @("CredentialGuard")
        Check = { Check-CredentialGuard }
        Apply = { Apply-CredentialGuard }
    },
    @{
        Name  = "Disable Office Word Macros (All Users)"
        Alias = @("WordMacros")
        Check = { Check-WordMacros }
        Apply = { Apply-WordMacros }
    },
    @{
        Name  = "Screen Timeout Policy (1 minute)"
        Alias = @("ScreenTimeout")
        Check = { Check-ScreenTimeout }
        Apply = { Apply-ScreenTimeout }
    },
    @{
        Name  = "LSA Protection (RunAsPPL)"
        Alias = @("LSAProtection", "RunAsPPL")
        Check = { Check-LSAProtection }
        Apply = { Apply-LSAProtection }
    },
    @{
        Name  = "Secure Boot"
        Alias = @("SecureBoot")
        Check = { Check-SecureBoot }
        Apply = { Apply-SecureBoot }
    },
    @{
        Name  = "Disable SMBv1 Protocol"
        Alias = @("SMBv1")
        Check = { Check-SMBv1 }
        Apply = { Apply-SMBv1 }
    },
    @{
        Name  = "Microsoft / Online Accounts Detection"
        Alias = @("OnlineAccounts")
        Check = { Check-OnlineAccounts }
        Apply = { Apply-OnlineAccounts }
    },
    @{
        Name  = "Enforce Password on Wake / Resume"
        Alias = @("PasswordOnWake")
        Check = { Check-PasswordOnWake }
        Apply = { Apply-PasswordOnWake }
    },
    @{
        Name  = "Show File Extensions"
        Alias = @("FileExtensions")
        Check = { Check-FileExtensions }
        Apply = { Apply-FileExtensions }
    },
    @{
        Name  = "Disable Windows Copilot / AI Features"
        Alias = @("WindowsCopilot", "Copilot")
        Check = { Check-WindowsCopilot }
        Apply = { Apply-WindowsCopilot }
    },
    @{
        Name  = "OneDrive Removal / Disable"
        Alias = @("OneDrive")
        Check = { Check-OneDrive }
        Apply = { Apply-OneDrive }
    },
    @{
        Name  = "Disk Encryption (BitLocker / Device Encryption)"
        Alias = @("DiskEncryption", "BitLocker", "DeviceEncryption")
        Check = { Check-DiskEncryption }
        Apply = { Apply-DiskEncryption }
    },
    @{
        Name  = "Block USB Removable Device Installation"
        Alias = @("BlockUSB", "USB")
        Check = { Check-BlockUSB }
        Apply = { Apply-BlockUSB }
    },
    @{
        Name  = "Set Secure DNS (9.9.9.9)"
        Alias = @("SecureDNS")
        Check = { Check-SecureDNS }
        Apply = { Apply-SecureDNS }
    },
    @{
        Name  = "Controlled Folder Access (CFA)"
        Alias = @("CFA", "ControlledFolderAccess")
        Check = { Check-CFA }
        Apply = { Apply-CFA }
    }
)

# =========================
# MODULE FILTER
# =========================
# =========================
# MODULE FILTER & EXECUTION
# =========================


if ($Module) {
    $filtered = @($Modules | Where-Object {
        $_.Name -ieq $Module -or ($_.ContainsKey("Alias") -and @($_.Alias) -icontains $Module)
    })

    if (-not $filtered) {
        Write-Error "Module '$Module' not found."
        exit 1
    }

    Write-JsonEvent @{ event="start"; mode=$Global:RunMode; os=$os.Caption; edition=$osEdition; moduleCount=$filtered.Count }

    foreach ($m in $filtered) {
        Invoke-Module `
            -Name  $m.Name `
            -Check $m.Check `
            -Apply $m.Apply
    }

    Write-JsonSummary
    exit (Get-RunExitCode)
}

# =========================
# EXECUTION
# =========================
Write-Host "==== Opsek Hardening for Windows ====" -ForegroundColor Yellow

Write-JsonEvent @{ event="start"; mode=$Global:RunMode; os=$os.Caption; edition=$osEdition; moduleCount=$Modules.Count }

foreach ($m in $Modules) {
    Invoke-Module `
        -Name  $m.Name `
        -Check $m.Check `
        -Apply $m.Apply
}

# =========================
# AUDIT SUMMARY
# =========================
if (Is-Audit) {
    Write-Host "`n==== AUDIT SUMMARY ====" -ForegroundColor Cyan
    $Global:AuditResults | Format-Table -AutoSize
}

Write-JsonSummary

$exitCode = Get-RunExitCode
Write-Log "Execution completed"
Write-Host "Log file: $LogFile" -ForegroundColor Yellow
exit $exitCode
