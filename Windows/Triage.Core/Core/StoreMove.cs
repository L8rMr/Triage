using System.Diagnostics;

namespace Triage;

/// Moving from the Microsoft Store copy to the GitHub (direct) copy on the same PC, keeping everything: the Pro key,
/// settings, paired phones, and this PC's identity keys (so phones see the same computer and don't pair again).
///
/// The Store copy runs with Windows' write virtualization, so what it saved under %APPDATA%\Triage actually sits in its
/// package's LocalCache. Moving = copying that over %APPDATA%\Triage (newer copies of the same files win), then closing
/// the Store copy and, if you say so, uninstalling it. The two must never run together: they'd answer as one computer.
public static class StoreMove
{
    /// From Windows/Store/store.json (Partner Center's reserved identity).
    public const string PackageName = "RetroGamingInsider.Triage";
    public const string Family = "RetroGamingInsider.Triage_4drpkgeccqaw4";

    /// The Store copy's saved data, or null when there's none on this PC.
    public static string? Folder
    {
        get
        {
            try
            {
                var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
                var f = Path.Combine(local, "Packages", Family, "LocalCache", "Roaming", "Triage");
                return Directory.Exists(f) && Directory.EnumerateFileSystemEntries(f).Any() ? f : null;
            }
            catch { return null; }
        }
    }

    /// Already moved once (asked or not, we don't ask again on our own).
    public static bool Done => Store.Bool("storemove.done");

    /// Worth offering: this is the direct copy, the Store copy has data here, and it hasn't been moved yet.
    public static bool Offer => !Flavor.IsStore && !Done && Folder != null;

    /// The Store copy's running processes (its exe lives under WindowsApps).
    public static List<Process> StoreProcesses()
    {
        var mine = Environment.ProcessId;
        var list = new List<Process>();
        foreach (var p in Process.GetProcessesByName("Triage"))
        {
            try
            {
                if (p.Id == mine) continue;
                var path = p.MainModule?.FileName ?? "";
                if (path.Contains(@"\WindowsApps\", StringComparison.OrdinalIgnoreCase) || path.Contains(PackageName, StringComparison.OrdinalIgnoreCase)) list.Add(p);
            }
            catch { }   // can't read it: not ours to judge
        }
        return list;
    }

    public static bool StoreRunning => StoreProcesses().Count > 0;

    /// Closes the Store copy (it saves as it goes, so nothing is lost). True when none is left running.
    public static bool QuitStore()
    {
        foreach (var p in StoreProcesses())
        {
            try { p.CloseMainWindow(); if (!p.WaitForExit(1500)) p.Kill(true); p.WaitForExit(3000); } catch { }
        }
        return !StoreRunning;
    }

    /// Copies the Store copy's data into this copy's folder. Returns how many files, or an error to show.
    public static (int Files, string? Error) Copy()
    {
        var from = Folder;
        if (from == null) return (0, "There's nothing from the Microsoft Store version on this PC.");
        if (StoreRunning) return (0, "The Microsoft Store version is still open. Close it first.");
        var to = Store.Dir;
        var n = 0;
        try
        {
            foreach (var src in Directory.EnumerateFiles(from, "*", new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = 0 }))
            {
                var rel = Path.GetRelativePath(from, src);
                if (rel.EndsWith(".lock", StringComparison.OrdinalIgnoreCase) || rel.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase)) continue;
                var dst = Path.Combine(to, rel);
                Directory.CreateDirectory(Path.GetDirectoryName(dst)!);
                // the Store copy's version wins, unless this copy changed the file after the Store copy last did
                if (File.Exists(dst) && File.GetLastWriteTimeUtc(dst) > File.GetLastWriteTimeUtc(src) && Done) continue;
                File.Copy(src, dst, overwrite: true);
                n++;
            }
        }
        catch (Exception e) { return (n, "Couldn't copy everything: " + e.Message); }
        Store.Reload();      // settings.json was just replaced: read it fresh before marking the move done in it
        Store.Set("storemove.done", true);
        Store.Set("storemove.at", DateTimeOffset.UtcNow.ToUnixTimeSeconds());
        return (n, null);
    }

    /// Uninstalls the Store copy for this user, the same as Settings › Apps › Uninstall. Windows deletes its package data
    /// with it, so call this only after Copy. Needs no administrator rights. Null when it worked.
    public static string? Uninstall()
    {
        try
        {
            var psi = new ProcessStartInfo("powershell.exe",
                $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"Get-AppxPackage -Name '{PackageName}' | Remove-AppxPackage\"")
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardError = true };
            using var p = Process.Start(psi)!;
            var err = p.StandardError.ReadToEnd();
            p.WaitForExit(60_000);
            return p.ExitCode == 0 ? null : (err.Trim().Length > 0 ? err.Trim() : "Windows didn't remove it.");
        }
        catch (Exception e) { return e.Message; }
    }

    /// Whether the Store copy is installed at all (its data folder can outlive it only briefly).
    public static bool StoreInstalled
    {
        get
        {
            try { return Directory.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages", Family)); }
            catch { return false; }
        }
    }
}
