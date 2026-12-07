using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.CompilerServices;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using OpsekHardening.Domain;

namespace OpsekHardening.Data.PowerShell;

/// <summary>
/// Runs a PowerShell script body in an elevated process, started with the
/// runas verb, while streaming its output live.
///
/// An elevated process launched with ShellExecute cannot hand its stdout
/// back to its parent, so the wrapper script redirects every stream to a
/// file which this class tails on a short interval. The wrapper and that
/// file live in a fresh folder only Administrators and SYSTEM can write
/// (<see cref="CreateRunDirectory"/>): a same-user process can neither swap
/// the wrapper nor add results the app would show.
///
/// Windows PowerShell 5.1 redirects files as UTF-16LE by default, so the
/// tailer sniffs the BOM and decodes with a stateful decoder that
/// survives reads splitting a multi byte sequence.
/// </summary>
public sealed class ElevatedPowerShellSession : IAsyncDisposable
{
    private static readonly TimeSpan PollInterval = TimeSpan.FromMilliseconds(120);

    private readonly Process _process;
    private readonly string _runDirectory;
    private readonly string _wrapperPath;
    private readonly string _outputPath;

    private ElevatedPowerShellSession(Process process, string runDirectory, string wrapperPath, string outputPath)
    {
        _process = process;
        _runDirectory = runDirectory;
        _wrapperPath = wrapperPath;
        _outputPath = outputPath;
    }

    public int ExitCode => _process.HasExited ? _process.ExitCode : -1;

    /// <summary>
    /// Writes the wrapper, starts the elevated process with the runas verb and
    /// returns once the process is running.
    /// </summary>
    /// <exception cref="ElevationCancelledException">User dismissed the UAC prompt.</exception>
    public static ElevatedPowerShellSession Start(string scriptBody)
    {
        var runDirectory = CreateRunDirectory(Guid.NewGuid().ToString("N"));
        var outputPath = Path.Combine(runDirectory, "output.log");
        var wrapperPath = Path.Combine(runDirectory, "wrapper.ps1");

        // Pre-create the output file so the tailer can open it immediately.
        File.WriteAllBytes(outputPath, Array.Empty<byte>());

        var wrapper =
            "& {\r\n" +
            scriptBody + "\r\n" +
            $"}} *>> '{EscapeSingleQuoted(outputPath)}'\r\n";
        // No BOM: the guard decodes these bytes itself and never runs the file.
        var wrapperBytes = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false).GetBytes(wrapper);
        File.WriteAllBytes(wrapperPath, wrapperBytes);

        // The integrity check is a second line of defense behind the admin-only
        // folder. The wrapper runs elevated, so a rewrite between the write and
        // the start would turn a hardening run into code execution as
        // Administrator. The hash comes from the bytes in memory, not from a
        // second read of the file. The guard runs inline through -Command,
        // because another process cannot rewrite a command line after the
        // process starts. A second file could be rewritten.
        var expectedHash = Convert.ToHexString(SHA256.HashData(wrapperBytes));
        var guard = BuildIntegrityGuard(wrapperPath, expectedHash);

        var startInfo = new ProcessStartInfo
        {
            FileName = FindWindowsPowerShell(),
            Arguments = $"-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command \"{guard}\"",
            UseShellExecute = true,
            Verb = "runas",
            WindowStyle = ProcessWindowStyle.Hidden,
        };

        try
        {
            var process = Process.Start(startInfo)
                ?? throw new InvalidOperationException("PowerShell did not start.");
            return new ElevatedPowerShellSession(process, runDirectory, wrapperPath, outputPath);
        }
        catch (Win32Exception ex) when (ex.NativeErrorCode == 1223) // ERROR_CANCELLED
        {
            DeleteRunFiles(runDirectory, wrapperPath, outputPath);
            throw new ElevationCancelledException();
        }
    }

    /// <summary>
    /// A fresh folder for one run's wrapper and output, under the Windows
    /// directory (SystemTemp, else Temp). Only Administrators and SYSTEM can
    /// read and write it. The access rules are set at creation, with
    /// inheritance cut. The app runs as Administrator, so it can create and
    /// read the folder. A non-elevated process of the same user cannot read,
    /// change or add to it. Throws when the folder cannot be created that way.
    /// </summary>
    internal static string CreateRunDirectory(string stamp)
    {
        if (!OperatingSystem.IsWindows())
        {
            throw new PlatformNotSupportedException("Elevated PowerShell runs need Windows.");
        }

        // From the known folder, never from %SystemRoot% or another inherited variable.
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        var root = Path.Combine(windows, "SystemTemp");
        if (!Directory.Exists(root))
        {
            root = Path.Combine(windows, "Temp");
        }

        var path = Path.Combine(root, $"opsek_run_{stamp}");
        var security = new DirectorySecurity();
        security.SetAccessRuleProtection(isProtected: true, preserveInheritance: false);
        foreach (var sid in new[] { WellKnownSidType.BuiltinAdministratorsSid, WellKnownSidType.LocalSystemSid })
        {
            security.AddAccessRule(new FileSystemAccessRule(
                new SecurityIdentifier(sid, null),
                FileSystemRights.FullControl,
                InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit,
                PropagationFlags.None,
                AccessControlType.Allow));
        }

        // CreateDirectory with a security descriptor keeps an existing folder
        // as it is, so never reuse one.
        if (Directory.Exists(path))
        {
            throw new IOException($"Run folder {path} already exists.");
        }

        security.CreateDirectory(path);
        return path;
    }

    /// <summary>
    /// Streams complete output lines until the process has exited and the
    /// file is fully drained. Cancellation stops reading. It does not kill the
    /// elevated process, which runs to completion unobserved.
    /// </summary>
    public async IAsyncEnumerable<string> ReadLinesAsync(
        [EnumeratorCancellation] CancellationToken cancellationToken = default)
    {
        using var stream = new FileStream(
            _outputPath,
            FileMode.Open,
            FileAccess.Read,
            FileShare.ReadWrite | FileShare.Delete);

        Decoder? decoder = null;
        var pending = new StringBuilder();
        var byteBuffer = new byte[8192];
        var bomBuffer = new List<byte>(4);

        while (true)
        {
            cancellationToken.ThrowIfCancellationRequested();

            var exitedBeforeRead = _process.HasExited;
            int read;
            while ((read = await stream.ReadAsync(byteBuffer, cancellationToken)) > 0)
            {
                var offset = 0;
                if (decoder is null)
                {
                    // Collect up to 4 bytes before committing to an encoding.
                    while (offset < read && bomBuffer.Count < 4)
                    {
                        bomBuffer.Add(byteBuffer[offset++]);
                    }

                    if (bomBuffer.Count < 4 && !exitedBeforeRead)
                    {
                        continue;
                    }

                    decoder = CreateDecoder(bomBuffer, out var bomLength);
                    var leftover = bomBuffer.Skip(bomLength).ToArray();
                    if (leftover.Length > 0)
                    {
                        AppendDecoded(decoder, leftover, leftover.Length, pending);
                    }
                }

                if (offset < read)
                {
                    AppendDecoded(decoder, byteBuffer.AsSpan(offset, read - offset).ToArray(), read - offset, pending);
                }

                foreach (var line in DrainLines(pending))
                {
                    yield return line;
                }
            }

            if (exitedBeforeRead)
            {
                break;
            }

            await Task.Delay(PollInterval, cancellationToken);
        }

        // Flush a trailing line with no newline terminator.
        var tail = pending.ToString();
        if (tail.Length > 0)
        {
            yield return tail.TrimEnd('\r');
        }

        await _process.WaitForExitAsync(cancellationToken);
    }

    public ValueTask DisposeAsync()
    {
        _process.Dispose();
        DeleteRunFiles(_runDirectory, _wrapperPath, _outputPath);
        return ValueTask.CompletedTask;
    }

    private static void DeleteRunFiles(string runDirectory, string wrapperPath, string outputPath)
    {
        TryDelete(wrapperPath);
        TryDelete(outputPath);
        try
        {
            Directory.Delete(runDirectory);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
        }
    }

    public static string EscapeSingleQuoted(string value) => value.Replace("'", "''");

    /// <summary>
    /// Points module auto-loading at Windows' own module folders only. The
    /// elevated process inherits the user's environment, and Windows
    /// PowerShell 5.1 searches Documents\WindowsPowerShell\Modules first, so
    /// without this a module planted there loads as Administrator on the
    /// first cmdlet call. Built from $PSHOME and the Program Files known
    /// folder, never from an inherited variable. No double quotes.
    /// </summary>
    internal const string SystemModulePathCommand =
        "$env:PSModulePath=[IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'),'WindowsPowerShell\\Modules')+';'+[IO.Path]::Combine($PSHOME,'Modules');";

    /// <summary>
    /// Inline guard run through -Command. It resets the module path before any
    /// cmdlet runs, reads the wrapper once, checks the SHA-256 of those bytes
    /// against the hash of the bytes the app wrote, and runs the same bytes
    /// from memory. Hashing a file and then running it opens it twice, and a
    /// same-user process that holds an oplock can serve different content to
    /// each open. Here the file is never opened again after the check.
    /// Another process cannot rewrite a command line after the process starts,
    /// so the inline guard keeps the trust anchor out of any file. The guard
    /// contains no double quotes, so it is safe inside the ProcessStartInfo
    /// "..." argument. The path is escaped for single quotes.
    /// </summary>
    internal static string BuildIntegrityGuard(string wrapperPath, string expectedHash)
    {
        var escapedPath = EscapeSingleQuoted(wrapperPath);
        return
            SystemModulePathCommand +
            "$f='" + escapedPath + "';" +
            "$e='" + expectedHash + "';" +
            "try{$b=[IO.File]::ReadAllBytes($f)}catch{[Console]::Error.WriteLine('Opsek Hardening: wrapper missing; aborting.');exit 91};" +
            "$a=[BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b)).Replace('-','');" +
            "if($a -ne $e){[Console]::Error.WriteLine('Opsek Hardening: wrapper integrity check failed; aborting.');exit 90};" +
            "& ([scriptblock]::Create([Text.Encoding]::UTF8.GetString($b)));exit $LASTEXITCODE";
    }

    private static string FindWindowsPowerShell()
    {
        var system32 = Environment.GetFolderPath(Environment.SpecialFolder.System);
        var candidate = Path.Combine(system32, "WindowsPowerShell", "v1.0", "powershell.exe");
        return File.Exists(candidate) ? candidate : "powershell.exe";
    }

    private static Decoder CreateDecoder(List<byte> head, out int bomLength)
    {
        if (head.Count >= 2 && head[0] == 0xFF && head[1] == 0xFE)
        {
            bomLength = 2;
            return Encoding.Unicode.GetDecoder();
        }

        if (head.Count >= 3 && head[0] == 0xEF && head[1] == 0xBB && head[2] == 0xBF)
        {
            bomLength = 3;
            return Encoding.UTF8.GetDecoder();
        }

        bomLength = 0;
        return Encoding.UTF8.GetDecoder();
    }

    private static void AppendDecoded(Decoder decoder, byte[] bytes, int count, StringBuilder pending)
    {
        var chars = new char[decoder.GetCharCount(bytes, 0, count, flush: false)];
        var written = decoder.GetChars(bytes, 0, count, chars, 0, flush: false);
        pending.Append(chars, 0, written);
    }

    private static IEnumerable<string> DrainLines(StringBuilder pending)
    {
        var text = pending.ToString();
        var lastNewline = text.LastIndexOf('\n');
        if (lastNewline < 0)
        {
            yield break;
        }

        pending.Clear();
        pending.Append(text[(lastNewline + 1)..]);

        foreach (var line in text[..lastNewline].Split('\n'))
        {
            yield return line.TrimEnd('\r');
        }
    }

    private static void TryDelete(string path)
    {
        try
        {
            File.Delete(path);
        }
        catch (IOException)
        {
        }
        catch (UnauthorizedAccessException)
        {
        }
    }
}
