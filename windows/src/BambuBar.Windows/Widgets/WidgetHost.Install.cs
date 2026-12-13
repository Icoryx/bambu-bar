using System.Diagnostics;
using System.IO;
using System.Net.Http;
using System.Reflection;
using System.Security.Cryptography;

namespace BambuBar.Widgets;

/// <summary>
/// Installing Rainmeter from the Widgets page, when the installer's "Desktop widgets" task wasn't chosen: the same
/// steps as BambuBar.iss's SetUpRainmeter. Downloads the Rainmeter installer pinned in rainmeter/version.txt (embedded
/// at build time), checks its SHA-256, installs it portably into a temporary folder, stops the Rainmeter that installer
/// starts by itself (with its example skins), and copies only what the skins need into <c>Rainmeter\</c> beside
/// BambuBar.exe: Rainmeter.exe, the top-level DLLs, Languages\1033.rmlang and Defaults\ without Skins\ and Layouts\.
/// </summary>
public sealed partial class WidgetHost
{
    private bool _installing;

    /// <summary>True while <see cref="InstallRainmeterAsync"/> runs.</summary>
    public bool InstallingRainmeter => _installing;

    /// <summary>Installs Rainmeter beside the app, then starts the widgets if any are configured. Throws with a message
    /// for the person when it can't (no connection, hash mismatch, a folder it can't write to).</summary>
    public async Task InstallRainmeterAsync()
    {
        if (_installing || RainmeterInstalled) return;
        _installing = true;
        Changed?.Invoke();
        var work = Path.Combine(Path.GetTempPath(), "BambuBar-Rainmeter-" + Guid.NewGuid().ToString("N"));
        try
        {
            var pin = ReadPin();
            Directory.CreateDirectory(work);
            var setup = Path.Combine(work, "rainmeter-setup.exe");
            await Download(pin["url"], setup, pin["sha256"]);
            var portable = Path.Combine(work, "portable");
            await Task.Run(() => InstallPortable(setup, portable));
            CopyPayload(portable, Path.GetDirectoryName(_rainmeterExe)!);
        }
        catch
        {
            // A half-copied folder would count as installed.
            TryDelete(Path.GetDirectoryName(_rainmeterExe)!);
            throw;
        }
        finally
        {
            _installing = false;
            TryDelete(work);
        }
        if (_hasWidgets) Launch();
        Changed?.Invoke();
    }

    /// <summary>rainmeter/version.txt's key=value lines (version, url, sha256, source).</summary>
    private static Dictionary<string, string> ReadPin()
    {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("rainmeter-version.txt")
            ?? throw new InvalidOperationException("This build of Bambu Bar doesn't know which Rainmeter to install.");
        using var reader = new StreamReader(stream);
        var pin = new Dictionary<string, string>(StringComparer.Ordinal);
        while (reader.ReadLine() is { } line)
        {
            var equals = line.IndexOf('=', StringComparison.Ordinal);
            if (line.StartsWith('#') || equals <= 0) continue;
            pin[line[..equals].Trim()] = line[(equals + 1)..].Trim();
        }
        if (!pin.ContainsKey("url") || !pin.ContainsKey("sha256"))
            throw new InvalidOperationException("This build of Bambu Bar doesn't know which Rainmeter to install.");
        return pin;
    }

    private static async Task Download(string url, string file, string sha256)
    {
        using var http = new HttpClient { Timeout = TimeSpan.FromMinutes(2) };
        var bytes = await http.GetByteArrayAsync(new Uri(url));
        var actual = Convert.ToHexStringLower(SHA256.HashData(bytes));
        if (!string.Equals(actual, sha256, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException($"The downloaded Rainmeter isn't the expected file (SHA-256 {actual}).");
        await File.WriteAllBytesAsync(file, bytes);
    }

    /// <summary>Runs the NSIS installer silently and portably into <paramref name="portable"/>, then stops the Rainmeter
    /// it starts from there (it may start a moment after the installer ends, so this keeps looking for a few seconds).</summary>
    private static void InstallPortable(string setup, string portable)
    {
        // NSIS: /D= comes last and unquoted. Shell execute, so Windows can ask for elevation should the installer want it.
        using (var process = Process.Start(new ProcessStartInfo(setup, $"/S /PORTABLE=1 /D={portable}") { UseShellExecute = true })
            ?? throw new InvalidOperationException("The Rainmeter installer didn't start."))
        {
            if (!process.WaitForExit(TimeSpan.FromMinutes(2))) throw new TimeoutException("The Rainmeter installer didn't finish.");
        }
        var folder = Path.GetFullPath(portable) + Path.DirectorySeparatorChar;
        for (var i = 0; i < 10; i++)
        {
            foreach (var process in Process.GetProcessesByName("Rainmeter"))
            {
                using (process)
                {
                    if (ImagePath(process)?.StartsWith(folder, StringComparison.OrdinalIgnoreCase) != true) continue;
                    try
                    {
                        process.Kill();
                        process.WaitForExit(2000);
                    }
                    catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { }
                }
            }
            Thread.Sleep(500);
        }
        if (!File.Exists(Path.Combine(portable, "Rainmeter.exe")))
            throw new InvalidOperationException("The Rainmeter installer didn't install Rainmeter.");
    }

    private static void CopyPayload(string portable, string target)
    {
        Directory.CreateDirectory(Path.Combine(target, "Languages"));
        foreach (var file in Directory.GetFiles(portable, "*.dll"))
            File.Copy(file, Path.Combine(target, Path.GetFileName(file)), true);
        File.Copy(Path.Combine(portable, "Languages", "1033.rmlang"), Path.Combine(target, "Languages", "1033.rmlang"), true);
        var defaults = Path.Combine(portable, "Defaults");
        if (Directory.Exists(defaults))
        {
            foreach (var file in Directory.GetFiles(defaults, "*", SearchOption.AllDirectories))
            {
                var relative = Path.GetRelativePath(defaults, file);
                if (relative.StartsWith("Skins" + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)
                    || relative.StartsWith("Layouts" + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) continue;
                var destination = Path.Combine(target, "Defaults", relative);
                Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
                File.Copy(file, destination, true);
            }
        }
        // Last, so Rainmeter.exe (what RainmeterInstalled looks for) only appears once everything else is there.
        File.Copy(Path.Combine(portable, "Rainmeter.exe"), Path.Combine(target, "Rainmeter.exe"), true);
        if (!File.Exists(Path.Combine(target, "Rainmeter.dll")))
            throw new InvalidOperationException("The installed Rainmeter lacks Rainmeter.dll.");
    }

    private static void TryDelete(string folder)
    {
        try { if (Directory.Exists(folder)) Directory.Delete(folder, true); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
