namespace OpsekHardening.Data.PowerShell;

/// <summary>
/// The hardening script bytes an elevated run executes.
///
/// The bytes travel inside the wrapper, which the inline guard hashes and
/// verifies before running it, so they need no check of their own. The
/// elevated side writes them to a fresh folder only Administrators and SYSTEM
/// can write, and runs that copy. No user writable file is opened between the
/// check and the run.
/// </summary>
public sealed class HardeningScript
{
    /// <summary>PowerShell variable holding the staged script's path.</summary>
    public const string PathVariable = "$opsekScript";

    public HardeningScript(byte[] bytes)
    {
        Bytes = bytes;
    }

    public byte[] Bytes { get; }

    /// <summary>
    /// Wraps <paramref name="run"/> (code that invokes <see cref="PathVariable"/>)
    /// between staging the script and removing the staged copy.
    /// A failed staging exits before <paramref name="run"/> starts.
    /// </summary>
    internal string WrapRun(string run) =>
        StagingPrelude() +
        "try {\r\n" +
        run + "\r\n" +
        "} finally {\r\n" +
        "    Remove-Item -LiteralPath $opsekStage -Recurse -Force -ErrorAction SilentlyContinue\r\n" +
        "}\r\n";

    private string StagingPrelude() =>
        $$"""
        try {
            $opsekPreference = $ErrorActionPreference
            $ErrorActionPreference = 'Stop'
            $opsekScriptBytes = [Convert]::FromBase64String('{{Convert.ToBase64String(Bytes)}}')
            # A fresh folder under the Windows directory, readable and writable only
            # by Administrators and SYSTEM, set at creation so there is no window.
            $opsekWindows = [Environment]::GetFolderPath('Windows')
            $opsekStageRoot = [IO.Path]::Combine($opsekWindows, 'SystemTemp')
            if (-not [IO.Directory]::Exists($opsekStageRoot)) { $opsekStageRoot = [IO.Path]::Combine($opsekWindows, 'Temp') }
            $opsekStage = [IO.Path]::Combine($opsekStageRoot, 'opsek_' + [Guid]::NewGuid().ToString('N'))
            if ([IO.Directory]::Exists($opsekStage)) { throw 'staging folder already exists' }
            $opsekAcl = New-Object System.Security.AccessControl.DirectorySecurity
            $opsekAcl.SetAccessRuleProtection($true, $false)
            foreach ($opsekSid in @('S-1-5-32-544', 'S-1-5-18')) {
                $opsekAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                    (New-Object System.Security.Principal.SecurityIdentifier($opsekSid)),
                    'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
            }
            [void][IO.Directory]::CreateDirectory($opsekStage, $opsekAcl)
            {{PathVariable}} = [IO.Path]::Combine($opsekStage, '{{ScriptLocator.ScriptFileName}}')
            [IO.File]::WriteAllBytes({{PathVariable}}, $opsekScriptBytes)
            $ErrorActionPreference = $opsekPreference
        } catch {
            Write-Output "Opsek Hardening: could not stage the verified hardening script ($_); aborting."
            if ($opsekStage) { Remove-Item -LiteralPath $opsekStage -Recurse -Force -ErrorAction SilentlyContinue }
            exit 92
        }

        """;
}
