using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace Triage;

// MARK: - Disk Map

public sealed record DiskNode(string Path, string Name, long Size, bool Dir);

/// The biggest things inside a folder, measured in the background (a treemap draws them).
public sealed class DiskMapModel
{
    public string Root { get; private set; } = Platform.Home;
    public List<DiskNode> Nodes { get; private set; } = new();
    public bool Loading { get; private set; }
    public int Scanned;
    public event Action? Changed;
    CancellationTokenSource? cts;
    readonly System.Collections.Concurrent.ConcurrentDictionary<string, (DateTime at, List<DiskNode> nodes)> cache = new(StringComparer.OrdinalIgnoreCase);

    public void Load(string root, bool force = false)
    {
        Root = root;
        if (!force && cache.TryGetValue(root, out var c) && (DateTime.Now - c.at).TotalMinutes < 10) { Nodes = c.nodes; Loading = false; Changed?.Invoke(); return; }
        cts?.Cancel();
        var my = cts = new CancellationTokenSource();
        Loading = true; Scanned = 0; Nodes = new();
        Changed?.Invoke();
        Task.Run(() =>
        {
            var list = new List<DiskNode>();
            IEnumerable<string> kids;
            try { kids = Directory.EnumerateFileSystemEntries(root).ToList(); } catch { kids = Array.Empty<string>(); }
            foreach (var k in kids)
            {
                if (my.IsCancellationRequested) return;
                var dir = Directory.Exists(k);
                if (dir && (File.GetAttributes(k) & FileAttributes.ReparsePoint) != 0) continue;
                long size = dir ? DirSize(k, my.Token) : SafeLen(k);
                Interlocked.Increment(ref Scanned);
                list.Add(new DiskNode(k, Path.GetFileName(k), size, dir));
                Nodes = list.OrderByDescending(n => n.Size).ToList();
                Changed?.Invoke();
            }
            if (my.IsCancellationRequested) return;
            Nodes = list.OrderByDescending(n => n.Size).ToList();
            cache[root] = (DateTime.Now, Nodes);
            Loading = false;
            Changed?.Invoke();
        });
    }

    long DirSize(string d, CancellationToken ct)
    {
        long t = 0;
        try
        {
            var opts = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
            foreach (var f in new DirectoryInfo(d).EnumerateFiles("*", opts))
            {
                if (ct.IsCancellationRequested) break;
                t += f.Length;
                Interlocked.Increment(ref Scanned);
            }
        }
        catch { }
        return t;
    }

    static long SafeLen(string f) { try { return new FileInfo(f).Length; } catch { return 0; } }
}

// MARK: - Duplicates

public sealed record DupFile(string Path, long Size, double Modified);

/// Same size → same first 64 KB → same full hash: only true copies make a group.
public sealed class DupModel
{
    public string Root = Platform.Home;
    public double MinMB = 1;
    public List<List<DupFile>> Groups { get; private set; } = new();
    public bool Scanning { get; private set; }
    public string Status { get; private set; } = "";
    public long Wasted => Groups.Sum(g => g.Skip(1).Sum(f => f.Size));
    public event Action? Changed;
    CancellationTokenSource? cts;

    public void Stop() { cts?.Cancel(); Scanning = false; Status = "Stopped"; Changed?.Invoke(); }

    public void Scan()
    {
        cts?.Cancel();
        var my = cts = new CancellationTokenSource();
        Scanning = true; Groups = new(); Status = "Listing files…";
        Changed?.Invoke();
        Task.Run(() =>
        {
            var min = (long)(MinMB * 1_000_000);
            var bySize = new Dictionary<long, List<FileInfo>>();
            var n = 0;
            var opts = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint | FileAttributes.System };
            try
            {
                foreach (var f in new DirectoryInfo(Root).EnumerateFiles("*", opts))
                {
                    if (my.IsCancellationRequested) return;
                    if (f.Length < min || f.FullName.Contains(@"\AppData\") || f.FullName.Contains(@"\node_modules\") || f.FullName.Contains(@"\.git\")) continue;
                    if (!bySize.TryGetValue(f.Length, out var l)) bySize[f.Length] = l = new();
                    l.Add(f);
                    if (++n % 2000 == 0) { Status = $"Listed {n:N0} files…"; Changed?.Invoke(); }
                }
            }
            catch { }
            var candidates = bySize.Values.Where(l => l.Count > 1).ToList();
            var groups = new List<List<DupFile>>();
            var done = 0;
            foreach (var same in candidates)
            {
                if (my.IsCancellationRequested) return;
                foreach (var byHead in same.GroupBy(f => Hash(f.FullName, 65536)).Where(g => g.Key != null && g.Count() > 1))
                foreach (var byFull in byHead.GroupBy(f => Hash(f.FullName, long.MaxValue)).Where(g => g.Key != null && g.Count() > 1))
                    groups.Add(byFull.OrderBy(f => f.CreationTime).Select(f => new DupFile(f.FullName, f.Length, Time.Of(f.LastWriteTime))).ToList());
                if (++done % 20 == 0) { Status = $"Comparing… {done} of {candidates.Count}"; Groups = groups.OrderByDescending(g => g[0].Size * (g.Count - 1)).ToList(); Changed?.Invoke(); }
            }
            Groups = groups.OrderByDescending(g => g[0].Size * (g.Count - 1)).ToList();
            Status = Groups.Count == 0 ? "No duplicates found" : $"{Groups.Count} sets of duplicates";
            Scanning = false;
            Changed?.Invoke();
        });
    }

    static string? Hash(string path, long limit)
    {
        try
        {
            using var f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1 << 16);
            using var sha = SHA256.Create();
            var buf = new byte[1 << 16];
            long read = 0;
            int n;
            while (read < limit && (n = f.Read(buf, 0, (int)Math.Min(buf.Length, limit - read))) > 0) { sha.TransformBlock(buf, 0, n, null, 0); read += n; }
            sha.TransformFinalBlock(Array.Empty<byte>(), 0, 0);
            return Convert.ToHexString(sha.Hash!);
        }
        catch { return null; }
    }
}

// MARK: - Forgotten files

public sealed record ForgottenItem(string Path, long Size, double Touched);

/// Big files nobody has opened in months (last access, else last change).
public sealed class ForgottenModel
{
    public int Months = 12, MinMB = 50;
    public List<ForgottenItem> Items { get; private set; } = new();
    public bool Searching { get; private set; }
    public event Action? Changed;

    public void Run()
    {
        if (Searching) return;
        Searching = true; Items = new(); Changed?.Invoke();
        Task.Run(() =>
        {
            var cutoff = DateTime.Now.AddMonths(-Months);
            var min = MinMB * 1_000_000L;
            var list = new List<ForgottenItem>();
            var opts = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint | FileAttributes.System | FileAttributes.Hidden };
            try
            {
                foreach (var f in new DirectoryInfo(Platform.Home).EnumerateFiles("*", opts))
                {
                    if (f.Length < min || f.FullName.Contains(@"\AppData\")) continue;
                    var touched = f.LastAccessTime > f.LastWriteTime ? f.LastAccessTime : f.LastWriteTime;
                    if (touched >= cutoff) continue;
                    list.Add(new ForgottenItem(f.FullName, f.Length, Time.Of(touched)));
                    if (list.Count % 25 == 0) { Items = list.ToList(); Changed?.Invoke(); }
                }
            }
            catch { }
            Items = list;
            Searching = false;
            Changed?.Invoke();
        });
    }
}

// MARK: - Uninstaller

public sealed class InstalledApp
{
    public string Id = "", Name = "";
    public string? Version, Publisher, Location, Uninstall, QuietUninstall, Icon;
    public long Size, LeftoverBytes;
    public double? LastUsed, Installed;
    public bool SystemComponent;
    public List<string> Leftovers = new();
}

/// Installed programs (the same list Settings › Apps shows), with leftovers in AppData and how big each really is.
public sealed class UninstallModel
{
    public List<InstalledApp> Apps { get; private set; } = new();
    public bool Loading { get; private set; }
    public event Action? Changed;

    public void Load()
    {
        if (Loading || !Platform.Win) return;
        Loading = true; Changed?.Invoke();
        Task.Run(() =>
        {
            var list = new Dictionary<string, InstalledApp>(StringComparer.OrdinalIgnoreCase);
            void Read(RegistryKey hive, string path)
            {
                using var root = hive.OpenSubKey(path);
                if (root == null) return;
                foreach (var name in root.GetSubKeyNames())
                {
                    using var k = root.OpenSubKey(name);
                    var dn = k?.GetValue("DisplayName") as string;
                    if (k == null || string.IsNullOrWhiteSpace(dn)) continue;
                    if (k.GetValue("SystemComponent") is int sc && sc == 1) continue;
                    if (k.GetValue("ParentKeyName") != null || (k.GetValue("ReleaseType") as string)?.Contains("Update") == true) continue;
                    var app = new InstalledApp
                    {
                        Id = $"{hive.Name}\\{path}\\{name}", Name = dn.Trim(), Version = k.GetValue("DisplayVersion") as string,
                        Publisher = k.GetValue("Publisher") as string, Location = (k.GetValue("InstallLocation") as string)?.Trim('"'),
                        Uninstall = k.GetValue("UninstallString") as string, QuietUninstall = k.GetValue("QuietUninstallString") as string,
                        Icon = (k.GetValue("DisplayIcon") as string)?.Split(',')[0].Trim('"'),
                    };
                    if (k.GetValue("EstimatedSize") is int kb) app.Size = kb * 1024L;
                    if (k.GetValue("InstallDate") is string idt && DateTime.TryParseExact(idt, "yyyyMMdd", null, System.Globalization.DateTimeStyles.None, out var inst)) app.Installed = Time.Of(inst);
                    if (app.Uninstall == null) continue;
                    list.TryAdd(app.Name + "|" + app.Version, app);
                }
            }
            Read(Registry.LocalMachine, @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall");
            Read(Registry.LocalMachine, @"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall");
            Read(Registry.CurrentUser, @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall");
            var apps = list.Values.OrderBy(a => a.Name, StringComparer.OrdinalIgnoreCase).ToList();
            Apps = apps; Changed?.Invoke();
            // sizes and leftovers take longer: fill them in as they come
            // A folder only counts as an app's own when no other app claims it and it isn't a shared place: NVIDIA's
            // drivers all point at "NVIDIA Corporation", so each showed that whole 50 GB folder as its size.
            var shared = apps.Where(a => a.Location != null).GroupBy(a => a.Location!.TrimEnd('\\'), StringComparer.OrdinalIgnoreCase)
                             .Where(g => g.Count() > 1).Select(g => g.Key).ToHashSet(StringComparer.OrdinalIgnoreCase);
            foreach (var a in apps)
            {
                if (a.Location != null && Directory.Exists(a.Location) && !shared.Contains(a.Location.TrimEnd('\\')) && !Common(a.Location))
                {
                    a.Size = Math.Max(a.Size, FS.Size(a.Location, 50_000));
                    // last opened: the newest access time on its programs (nothing when there are none, never 1970)
                    try
                    {
                        var used = Directory.EnumerateFiles(a.Location, "*.exe").Select(f => File.GetLastAccessTimeUtc(f)).Where(t => t.Year > 2000).DefaultIfEmpty().Max();
                        a.LastUsed = used == default ? null : Time.Of(used.ToLocalTime());
                    }
                    catch { }
                }
                foreach (var root in new[] { Places.AppData, Places.LocalAppData })
                {
                    foreach (var guess in Guesses(a))
                    {
                        var p = Path.Combine(root, guess);
                        if (Directory.Exists(p) && !a.Leftovers.Contains(p, StringComparer.OrdinalIgnoreCase)) { a.Leftovers.Add(p); a.LeftoverBytes += FS.Size(p, 50_000); }
                    }
                }
            }
            Loading = false;
            Changed?.Invoke();
        });
    }

    /// Places many apps share (Program Files, the Windows folder, a drive's root…): never one app's size.
    static bool Common(string dir)
    {
        var d = dir.TrimEnd('\\');
        if (d.Length <= 3) return true;
        var common = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
            Environment.GetFolderPath(Environment.SpecialFolder.Windows), Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
            Environment.GetFolderPath(Environment.SpecialFolder.CommonProgramFiles), Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
            Places.AppData, Places.LocalAppData,
        };
        return common.Any(c => !string.IsNullOrEmpty(c) && string.Equals(c.TrimEnd('\\'), d, StringComparison.OrdinalIgnoreCase));
    }

    /// Is the app's uninstall entry (its Id: hive\\path\\name) still in the registry?
    static bool StillInstalled(string id)
    {
        try
        {
            var i = id.IndexOf('\\'); if (i < 0) return false;
            var hive = id[..i] switch
            {
                "HKEY_LOCAL_MACHINE" => Registry.LocalMachine,
                "HKEY_CURRENT_USER" => Registry.CurrentUser,
                _ => null,
            };
            if (hive == null) return false;
            using var k = hive.OpenSubKey(id[(i + 1)..]);
            return k != null;
        }
        catch { return true; }      // can't tell: keep the data
    }

    /// Folder names many apps share: never one app's leftovers.
    static readonly HashSet<string> Shared = new(StringComparer.OrdinalIgnoreCase)
    {
        "Python", "Microsoft", "Google", "Apple", "Mozilla", "Adobe", "Intel", "NVIDIA", "AMD", "Common", "Common Files",
        "Temp", "Packages", "Programs", "Update", "Updater", "Installer", "Java", "Oracle", "npm", "pip", "Steam", "Docker",
    };

    static IEnumerable<string> Guesses(InstalledApp a) => GuessesAll(a).Where(g => g.Length >= 4 && !Shared.Contains(g) && !Shared.Contains(Path.GetFileName(g)));

    static IEnumerable<string> GuessesAll(InstalledApp a)
    {
        var n = Regex.Replace(a.Name, @"\s*\(.*?\)|\s+\d+(\.\d+)*$|\s+x64$|\s+64-bit$", "").Trim();
        yield return n;
        if (a.Publisher is string p && p.Length > 1) yield return Path.Combine(p.Split(' ', ',')[0], n);
        if (a.Location != null) yield return Path.GetFileName(a.Location.TrimEnd('\\'));
    }

    /// Runs the app's own uninstaller (that's the only clean way on Windows); leftovers go to the Recycle Bin afterwards.
    public void Uninstall(InstalledApp a)
    {
        var cmd = a.Uninstall ?? throw new RemoteError("This app has no uninstaller");
        string exe, args;
        if (cmd.StartsWith('"')) { var end = cmd.IndexOf('"', 1); exe = cmd[1..end]; args = cmd[(end + 1)..].Trim(); }
        else if (cmd.Contains(".exe ", StringComparison.OrdinalIgnoreCase)) { var i = cmd.IndexOf(".exe ", StringComparison.OrdinalIgnoreCase) + 4; exe = cmd[..i]; args = cmd[i..].Trim(); }
        else { exe = cmd; args = ""; }
        if (exe.EndsWith("msiexec.exe", StringComparison.OrdinalIgnoreCase)) args = Regex.Replace(args, @"/I\b", "/X", RegexOptions.IgnoreCase);
        var p = Process.Start(new ProcessStartInfo(exe, args) { UseShellExecute = true });
        Task.Run(() =>
        {
            p?.WaitForExit(30 * 60_000);
            // Leftovers only once the app is really gone: its uninstall entry has left the registry. A cancelled
            // uninstaller, or one that relaunched itself from Temp (NSIS) and is still running, keeps the app's data.
            var gone = false;
            for (var i = 0; i < 120 && !gone; i++)
            {
                gone = !StillInstalled(a.Id);
                if (!gone) System.Threading.Thread.Sleep(10_000);
            }
            if (gone) Tally.Count("apps.gone");
            if (gone) foreach (var l in a.Leftovers) try { Platform.Recycle(l); } catch { }
            Apps = Apps.Where(x => x != a).ToList();
            Changed?.Invoke();
        });
    }
}

// MARK: - Startup

public sealed class StartupItem
{
    public string Id = "", Label = "", Program = "", Scope = "", Kind = "", Vendor = "";
    public bool Enabled, Running, CanToggle;
    internal string? RegPath, ValueName, ApprovedKey, FilePath;
    internal RegistryKey? Hive;
}

/// What starts with Windows: the Run keys, the Startup folders (Task Manager's Startup tab), on/off like Task Manager does it.
public sealed class StartupModel
{
    public List<StartupItem> Items { get; private set; } = new();

    public void Load()
    {
        if (!Platform.Win) return;
        var items = new List<StartupItem>();
        var running = Process.GetProcesses().Select(p => { try { return p.ProcessName.ToLowerInvariant(); } catch { return ""; } }).ToHashSet();
        void Reg(RegistryKey hive, string path, string approved, string scope)
        {
            using var k = hive.OpenSubKey(path);
            if (k == null) return;
            foreach (var v in k.GetValueNames())
            {
                var cmd = k.GetValue(v)?.ToString() ?? "";
                var exe = Exe(cmd);
                items.Add(new StartupItem
                {
                    Id = $"{hive.Name}\\{path}\\{v}", Label = v, Program = exe, Scope = scope, Kind = "Registry",
                    Enabled = Approved(hive, approved, v), Running = running.Contains(Path.GetFileNameWithoutExtension(exe).ToLowerInvariant()),
                    CanToggle = !Flavor.IsStore && (hive == Registry.CurrentUser || IsAdmin), Vendor = Vendor(exe), Hive = hive, RegPath = path, ValueName = v, ApprovedKey = approved,
                });
            }
        }
        Reg(Registry.CurrentUser, @"Software\Microsoft\Windows\CurrentVersion\Run", @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run", "You");
        Reg(Registry.LocalMachine, @"Software\Microsoft\Windows\CurrentVersion\Run", @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run", "All users");
        Reg(Registry.LocalMachine, @"Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run", @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32", "All users");
        foreach (var (dir, scope, hive) in new[]
                 {
                     (Environment.GetFolderPath(Environment.SpecialFolder.Startup), "You", Registry.CurrentUser),
                     (Environment.GetFolderPath(Environment.SpecialFolder.CommonStartup), "All users", Registry.LocalMachine),
                 })
        {
            if (!Directory.Exists(dir)) continue;
            foreach (var f in Directory.EnumerateFiles(dir).Where(f => !f.EndsWith("desktop.ini", StringComparison.OrdinalIgnoreCase)))
            {
                var name = Path.GetFileName(f);
                items.Add(new StartupItem
                {
                    Id = f, Label = Path.GetFileNameWithoutExtension(f), Program = f, Scope = scope, Kind = "Startup folder",
                    Enabled = Approved(hive, @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder", name),
                    CanToggle = !Flavor.IsStore && (hive == Registry.CurrentUser || IsAdmin), Vendor = "", Hive = hive,
                    ApprovedKey = @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder", ValueName = name, FilePath = f,
                });
            }
        }
        Items = items.OrderBy(i => i.Label, StringComparer.OrdinalIgnoreCase).ToList();
    }

    static bool IsAdmin
    {
        get
        {
            try { using var id = System.Security.Principal.WindowsIdentity.GetCurrent(); return new System.Security.Principal.WindowsPrincipal(id).IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator); }
            catch { return false; }
        }
    }

    static string Exe(string cmd)
    {
        cmd = Environment.ExpandEnvironmentVariables(cmd.Trim());
        if (cmd.StartsWith('"')) { var e = cmd.IndexOf('"', 1); return e > 0 ? cmd[1..e] : cmd.Trim('"'); }
        var i = cmd.IndexOf(".exe", StringComparison.OrdinalIgnoreCase);
        return i > 0 ? cmd[..(i + 4)] : cmd.Split(' ')[0];
    }

    static string Vendor(string exe)
    {
        try { return FileVersionInfo.GetVersionInfo(exe).CompanyName ?? ""; } catch { return ""; }
    }

    /// StartupApproved: first byte 2 (or missing) = on, 3 = off.
    static bool Approved(RegistryKey hive, string key, string name)
    {
        try
        {
            using var k = hive.OpenSubKey(key);
            return k?.GetValue(name) is not byte[] b || b.Length == 0 || (b[0] & 1) == 0;
        }
        catch { return true; }
    }

    public void SetEnabled(StartupItem i, bool on)
    {
        using var k = i.Hive!.CreateSubKey(i.ApprovedKey!, true);
        var b = new byte[12];
        b[0] = (byte)(on ? 2 : 3);
        if (!on) BitConverter.GetBytes(DateTime.UtcNow.ToFileTimeUtc()).CopyTo(b, 4);
        k.SetValue(i.ValueName!, b, RegistryValueKind.Binary);
        i.Enabled = on;
    }

    public void Remove(StartupItem i)
    {
        if (Flavor.IsStore) throw new InvalidOperationException("Remove it in Windows Settings › Apps › Startup.");
        if (i.FilePath != null) Platform.Recycle(i.FilePath);
        else if (i.RegPath != null) { using var k = i.Hive!.OpenSubKey(i.RegPath, true); k?.DeleteValue(i.ValueName!, false); }
        Items.Remove(i);
    }
}

// MARK: - Network by app

public sealed class NetApp { public string Name = ""; public double Down, Up; public long Received, Sent; public int Connections; }

/// Who's talking to the internet: live connections per app (Windows keeps per-app byte counts behind admin rights,
/// so traffic is estimated by sharing the PC's total over each app's open connections).
public sealed class NetworkModel
{
    public List<NetApp> Apps { get; private set; } = new();
    public bool Available => Platform.Win;

    public void Sample()
    {
        if (!Platform.Win) return;
        var conns = Tcp.Connections().Where(c => c.State == 5 && !IPAddress.IsLoopback(c.Remote)).ToList();      // ESTABLISHED
        var byPid = conns.GroupBy(c => c.Pid).ToDictionary(g => g.Key, g => g.Count());
        var total = byPid.Values.Sum();
        var snap = Monitor.Shared.Snap;
        var apps = new Dictionary<string, NetApp>();
        foreach (var (pid, n) in byPid)
        {
            var name = Tcp.ProcessName(pid);
            if (!apps.TryGetValue(name, out var a)) apps[name] = a = new NetApp { Name = name };
            a.Connections += n;
            var share = total > 0 ? (double)n / total : 0;
            a.Down += snap.NetIn * share; a.Up += snap.NetOut * share;
        }
        Apps = apps.Values.OrderByDescending(a => a.Down + a.Up).ThenByDescending(a => a.Connections).ToList();
    }
}

// MARK: - Dev servers & ports

public sealed class Listener { public int Pid; public string Command = "", App = "", Host = ""; public int Port; public bool LocalOnly; }
public sealed class Container { public string Id = "", Name = "", Image = "", Status = "", Ports = ""; public bool Running; }

public sealed class PortsModel
{
    public List<Listener> Listeners { get; private set; } = new();
    public List<Container> Containers { get; private set; } = new();
    public string? DockerPath { get; private set; }

    public void Refresh()
    {
        if (!Platform.Win) return;
        Listeners = Tcp.Listeners().Where(l => l.Pid > 4).Select(l => new Listener
        {
            Pid = l.Pid, Port = l.Local.Port, Host = l.Local.Address.ToString(), LocalOnly = IPAddress.IsLoopback(l.Local.Address),
            Command = Tcp.ProcessPath(l.Pid) ?? "", App = Tcp.ProcessName(l.Pid),
        }).GroupBy(l => (l.Pid, l.Port)).Select(g => g.First()).OrderBy(l => l.Port).ToList();
        DockerPath ??= FindDocker();
        if (DockerPath != null)
        {
            var o = Platform.Run(DockerPath, "ps -a --format \"{{.ID}}|{{.Names}}|{{.Image}}|{{.Status}}|{{.Ports}}\"", 6000);
            Containers = o.Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => l.Trim().Split('|')).Where(p => p.Length >= 5)
                .Select(p => new Container { Id = p[0], Name = p[1], Image = p[2], Status = p[3], Ports = p[4], Running = p[3].StartsWith("Up") }).ToList();
        }
    }

    public static string? FindDocker()
    {
        foreach (var p in new[] { @"C:\Program Files\Docker\Docker\resources\bin\docker.exe", @"C:\ProgramData\DockerDesktop\version-bin\docker.exe" })
            if (File.Exists(p)) return p;
        var where = Platform.Run("where.exe", "docker", 3000).Split('\n').FirstOrDefault()?.Trim();
        return string.IsNullOrEmpty(where) || !File.Exists(where) ? null : where;
    }

    public void Kill(Listener l) { try { Process.GetProcessById(l.Pid).Kill(); } catch { } }
    public void DockerRun(string verb, Container c) { if (DockerPath != null) Platform.Run(DockerPath, $"{verb} {c.Id}", 30_000); }
}

/// The TCP table (GetExtendedTcpTable), IPv4 and IPv6.
public static class Tcp
{
    public sealed record Conn(IPEndPoint Local, IPAddress Remote, int State, int Pid, int RemotePort = 0);

    // read from several threads at once (the Network and Ports pages, and phones asking for the same)
    static readonly System.Collections.Concurrent.ConcurrentDictionary<int, (string name, string? path, DateTime at)> names = new();

    public static string ProcessName(int pid)
    {
        // Windows gives a finished app's number to another one, so an answer isn't kept for good
        if (names.TryGetValue(pid, out var n) && DateTime.UtcNow - n.at < TimeSpan.FromMinutes(5)) return n.name;
        if (names.Count > 2000) names.Clear();
        string name = pid == 4 ? "Windows" : $"pid {pid}"; string? path = null;
        try
        {
            using var p = Process.GetProcessById(pid);
            path = p.MainModule?.FileName;
            name = p.MainModule?.FileVersionInfo.FileDescription is { Length: > 0 and < 50 } d ? d : p.ProcessName;
        }
        catch { try { using var p = Process.GetProcessById(pid); name = p.ProcessName; } catch { } }
        names[pid] = (name, path, DateTime.UtcNow);
        return name;
    }

    public static string? ProcessPath(int pid) { ProcessName(pid); return names.TryGetValue(pid, out var n) ? n.path : null; }

    public static List<Conn> Connections() => Table(false);
    public static List<Conn> Listeners() => Table(true).Where(c => c.State == 2).ToList();

    /// Whoever has a UDP port. It has no connections, so there's no other side to name.
    public static List<Conn> Udp()
    {
        var r = new List<Conn>(); if (!OperatingSystem.IsWindows()) return r;
        foreach (var af in new[] { 2, 23 })
        {
            var size = 0; GetExtendedUdpTable(IntPtr.Zero, ref size, false, af, 1, 0); size += 4096; var buf = Marshal.AllocHGlobal(size);      // UDP_TABLE_OWNER_PID; it can grow in between
            try
            {
                if (GetExtendedUdpTable(buf, ref size, false, af, 1, 0) != 0) continue; var n = Marshal.ReadInt32(buf); var row = buf + 4;
                for (var i = 0; i < n; i++, row += af == 2 ? 12 : 28)
                {
                    var b = new byte[af == 2 ? 4 : 16]; Marshal.Copy(row, b, 0, b.Length); var at = af == 2 ? 4 : 20;
                    r.Add(new Conn(new IPEndPoint(new IPAddress(b), PortOf(Marshal.ReadInt32(row + at))), IPAddress.Any, 0, Marshal.ReadInt32(row + at + 4)));
                }
            }
            finally { Marshal.FreeHGlobal(buf); }
        }
        return r;
    }

    static List<Conn> Table(bool listeners)
    {
        var r = new List<Conn>();
        foreach (var af in new[] { 2, 23 })
        {
            var size = 0;
            GetExtendedTcpTable(IntPtr.Zero, ref size, false, af, listeners ? 3 : 5, 0);   // TCP_TABLE_OWNER_PID_LISTENER / _ALL
            var buf = Marshal.AllocHGlobal(size);
            try
            {
                if (GetExtendedTcpTable(buf, ref size, false, af, listeners ? 3 : 5, 0) != 0) continue;
                var n = Marshal.ReadInt32(buf);
                var row = buf + 4;
                for (var i = 0; i < n; i++)
                {
                    if (af == 2)
                    {
                        var state = Marshal.ReadInt32(row);
                        var la = new IPAddress((uint)Marshal.ReadInt32(row + 4));
                        var lp = PortOf(Marshal.ReadInt32(row + 8));
                        var ra = new IPAddress((uint)Marshal.ReadInt32(row + 12));
                        var pid = Marshal.ReadInt32(row + 20);
                        r.Add(new Conn(new IPEndPoint(la, lp), ra, state, pid, PortOf(Marshal.ReadInt32(row + 16))));
                        row += 24;
                    }
                    else
                    {
                        var lb = new byte[16]; Marshal.Copy(row, lb, 0, 16);
                        var lp = PortOf(Marshal.ReadInt32(row + 20));
                        var rb = new byte[16]; Marshal.Copy(row + 24, rb, 0, 16);
                        var state = Marshal.ReadInt32(row + 48);
                        var pid = Marshal.ReadInt32(row + 52);
                        r.Add(new Conn(new IPEndPoint(new IPAddress(lb), lp), new IPAddress(rb), state, pid, PortOf(Marshal.ReadInt32(row + 44))));
                        row += 56;
                    }
                }
            }
            finally { Marshal.FreeHGlobal(buf); }
        }
        return r;
    }

    static int PortOf(int raw) => ((raw & 0xFF) << 8) | ((raw >> 8) & 0xFF);

    [DllImport("iphlpapi.dll")] static extern uint GetExtendedUdpTable(IntPtr table, ref int size, bool sort, int af, int cls, uint reserved);
    [DllImport("iphlpapi.dll")] static extern uint GetExtendedTcpTable(IntPtr table, ref int size, bool sort, int af, int cls, uint reserved);
}

// MARK: - Drive health

public sealed class DriveInfoX
{
    public string Id = "", Name = "", Bus = "", Health = "", Level = "good", Summary = "", Notes = "";
    public bool Internal, Ssd;
    public long Size;
    public int? Wear, Temp;
    public long? Hours, ReadErrors;
    public double? Written;
}

public sealed record VolumeX(string Name, string Path, string Format, long Total, long Free);

/// Windows' own disk health (Storage reliability counters, the same data Settings › Storage › Disks shows).
public sealed class DriveHealthModel
{
    public List<DriveInfoX> Drives { get; private set; } = new();
    public List<VolumeX> Volumes { get; private set; } = new();
    public int RestorePoints { get; private set; }

    public void Load()
    {
        Volumes = DriveInfo.GetDrives().Where(d => d.IsReady).Select(d => new VolumeX(
            string.IsNullOrEmpty(d.VolumeLabel) ? d.Name.TrimEnd('\\') : $"{d.VolumeLabel} ({d.Name.TrimEnd('\\')})", d.Name, d.DriveFormat, d.TotalSize, d.AvailableFreeSpace)).ToList();
        if (!Platform.Win) return;
        var json = Platform.PowerShell(
            "Get-PhysicalDisk | ForEach-Object { $r = $_ | Get-StorageReliabilityCounter -EA SilentlyContinue; " +
            "[pscustomobject]@{ Id=$_.DeviceId; Name=$_.FriendlyName; Bus=\"$($_.BusType)\"; Media=\"$($_.MediaType)\"; Size=$_.Size; " +
            "Health=\"$($_.HealthStatus)\"; Op=\"$($_.OperationalStatus)\"; Wear=$r.Wear; Temp=$r.Temperature; Hours=$r.PowerOnHours; " +
            "ReadErr=$r.ReadErrorsUncorrected; WriteErr=$r.WriteErrorsUncorrected } } | ConvertTo-Json -Compress", 25_000).Trim();
        var drives = new List<DriveInfoX>();
        try
        {
            var node = JsonNode.Parse(json.Length == 0 ? "[]" : json);
            var arr = node is JsonArray a ? a : new JsonArray(node!.DeepClone());
            foreach (var n in arr.OfType<JsonObject>())
            {
                var d = new DriveInfoX
                {
                    Id = n["Id"]?.ToString() ?? "", Name = n["Name"]?.ToString() ?? "Disk", Bus = n["Bus"]?.ToString() ?? "",
                    Ssd = n["Media"]?.ToString() == "SSD" || n["Bus"]?.ToString() == "NVMe", Size = n["Size"]?.GetValue<long>() ?? 0,
                    Health = n["Health"]?.ToString() ?? "Unknown",
                };
                d.Internal = d.Bus is not ("USB" or "SD" or "MMC");
                if (n["Wear"] is JsonValue w && w.TryGetValue<int>(out var wv)) d.Wear = wv;
                if (n["Temp"] is JsonValue t && t.TryGetValue<int>(out var tv) && tv > 0) d.Temp = tv;
                if (n["Hours"] is JsonValue h && h.TryGetValue<long>(out var hv)) d.Hours = hv;
                long re = 0;
                if (n["ReadErr"] is JsonValue r && r.TryGetValue<long>(out var rv)) re += rv;
                if (n["WriteErr"] is JsonValue we && we.TryGetValue<long>(out var wev)) re += wev;
                if (re > 0) d.ReadErrors = re;
                (d.Level, d.Summary) = d.Health switch
                {
                    "Healthy" when d.Wear is > 90 => ("warning", "Healthy, but nearly worn out"),
                    "Healthy" when re > 0 => ("warning", "Healthy, with some uncorrected errors"),
                    "Healthy" => ("good", d.Wear is int ww ? $"Healthy · {ww}% of its write life used" : "Healthy"),
                    "Warning" => ("warning", "Windows reports a warning: back it up"),
                    "Unhealthy" => ("critical", "Windows reports it's failing: back up now"),
                    _ => ("unknown", "Health unknown"),
                };
                d.Notes = d.Ssd ? "SSD" : "Hard drive";
                drives.Add(d);
            }
        }
        catch { }
        Drives = drives;
        int.TryParse(Platform.PowerShell("(Get-ComputerRestorePoint -EA SilentlyContinue | Measure-Object).Count", 10_000).Trim(), out var rp);
        RestorePoints = rp;
    }
}

// MARK: - Tidy Downloads

public sealed class TidyItem
{
    public string Path = "", Name = "", Kind = "", Flags = "";
    public long Size;
    public double Added;
    public string? Source;
}

/// Sorts Downloads into folders by kind (Images, Documents, Installers…), the same buckets as the Mac's Tidy.
public static class Tidier
{
    static readonly (string kind, string[] exts)[] Buckets =
    {
        ("Images", new[] { "jpg", "jpeg", "png", "gif", "heic", "webp", "bmp", "tif", "tiff", "svg", "avif", "raw" }),
        ("Videos", new[] { "mp4", "mov", "mkv", "avi", "wmv", "m4v", "webm" }),
        ("Audio", new[] { "mp3", "m4a", "wav", "flac", "aac", "ogg", "wma" }),
        ("Documents", new[] { "pdf", "doc", "docx", "txt", "rtf", "odt", "md", "pages", "epub" }),
        ("Spreadsheets", new[] { "xls", "xlsx", "csv", "ods", "numbers" }),
        ("Presentations", new[] { "ppt", "pptx", "key", "odp" }),
        ("Installers", new[] { "exe", "msi", "msix", "appx", "iso", "dmg", "pkg" }),
        ("Archives", new[] { "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz" }),
        ("Code", new[] { "json", "xml", "yaml", "yml", "html", "css", "js", "ts", "py", "cs", "sql", "sh", "ps1" }),
        ("Fonts", new[] { "ttf", "otf", "woff", "woff2" }),
        ("Torrents", new[] { "torrent" }),
    };

    public static List<TidyItem> Plan()
    {
        var dl = Places.Downloads;
        var r = new List<TidyItem>();
        if (!Directory.Exists(dl)) return r;
        foreach (var f in new DirectoryInfo(dl).EnumerateFiles())
        {
            if ((f.Attributes & FileAttributes.Hidden) != 0 || f.Name.EndsWith(".crdownload") || f.Name.EndsWith(".part") || f.Name.EndsWith(".tmp")) continue;
            var ext = f.Extension.TrimStart('.').ToLowerInvariant();
            var kind = Buckets.FirstOrDefault(b => b.exts.Contains(ext)).kind ?? "Other";
            var flags = new List<string>();
            if (kind == "Installers" && f.CreationTime < DateTime.Now.AddDays(-30)) flags.Add("old installer");
            if (f.Length > 500_000_000) flags.Add("large");
            r.Add(new TidyItem { Path = f.FullName, Name = f.Name, Kind = kind, Size = f.Length, Added = Time.Of(f.CreationTime), Flags = string.Join(", ", flags), Source = ZoneSource(f.FullName) });
        }
        return r.OrderByDescending(i => i.Added).ToList();
    }

    /// Where a download came from: the Mark-of-the-Web stream Windows attaches.
    static string? ZoneSource(string path)
    {
        try
        {
            var z = File.ReadAllText(path + ":Zone.Identifier");
            var m = Regex.Match(z, @"(?m)^(HostUrl|ReferrerUrl)=(.+)$");
            return m.Success && Uri.TryCreate(m.Groups[2].Value.Trim(), UriKind.Absolute, out var u) ? u.Host : null;
        }
        catch { return null; }
    }

    public static List<(string from, string to)> Apply(List<TidyItem> items)
    {
        var moved = new List<(string, string)>();
        foreach (var i in items)
        {
            try
            {
                var dir = Path.Combine(Places.Downloads, i.Kind);
                Directory.CreateDirectory(dir);
                var dest = Remote.RemoteApi.UniquePath(Path.Combine(dir, i.Name));
                File.Move(i.Path, dest);
                moved.Add((i.Path, dest));
            }
            catch { }
        }
        Tally.Count("files.tidied", moved.Count);
        return moved;
    }
}

public static class FileOps
{
    public static void MoveBack(List<(string from, string to)> moved)
    {
        foreach (var (from, to) in moved)
        {
            try
            {
                if (File.Exists(to) && !File.Exists(from)) { Directory.CreateDirectory(Path.GetDirectoryName(from)!); File.Move(to, from); }
                else if (Directory.Exists(to) && !Directory.Exists(from)) Directory.Move(to, from);
            }
            catch { }
        }
    }
}

// MARK: - Folder Autopilot

public sealed class Rule
{
    public string Id { get; set; } = Guid.NewGuid().ToString().ToUpperInvariant();
    public string Name { get; set; } = "New rule";
    public bool Enabled { get; set; } = true;
    public string Folder { get; set; } = "Downloads";       // watched folder (relative to home, or absolute)
    public string Kind { get; set; } = "any";               // any, images, documents, videos, audio, archives, installers, screenshots
    public string NameContains { get; set; } = "";
    public int OlderThanDays { get; set; }
    public string Action { get; set; } = "move";            // move, trash
    public string Destination { get; set; } = "";
    public int LastCount { get; set; }
    public double? LastRun { get; set; }

    public string Sentence
    {
        get
        {
            var what = Kind == "any" ? "files" : Kind;
            var s = $"When {what}";
            if (NameContains.Length > 0) s += $" named “{NameContains}”";
            s += $" are in {Path.GetFileName(Folder.TrimEnd('\\'))}";
            if (OlderThanDays > 0) s += $" for {OlderThanDays} day{(OlderThanDays == 1 ? "" : "s")}";
            s += Action == "trash" ? ", move them to the Recycle Bin" : $", move them to {(Destination.Length > 0 ? Path.GetFileName(Destination.TrimEnd('\\')) : "…")}";
            return s;
        }
    }
}

/// Rules that keep folders tidy on their own (checked every few minutes while Triage runs).
public sealed class RuleStore
{
    public static readonly RuleStore Shared = new();
    public List<Rule> Rules { get; private set; }
    Timer? timer;
    public event Action? Changed;

    RuleStore()
    {
        Rules = Store.Load<List<Rule>>("rules.json") ?? new()
        {
            new Rule { Name = "Screenshots off the Desktop", Folder = "Desktop", Kind = "screenshots", Destination = Path.Combine(Places.Pictures, "Screenshots"), Enabled = false },
            new Rule { Name = "Old installers", Folder = "Downloads", Kind = "installers", OlderThanDays = 14, Action = "trash", Enabled = false },
        };
    }

    public void Save() { Store.Save("rules.json", Rules); Changed?.Invoke(); }

    public void Start() => timer ??= new Timer(_ => { foreach (var r in Rules.Where(r => r.Enabled)) try { Run(r, true); } catch { } }, null, TimeSpan.FromMinutes(1), TimeSpan.FromMinutes(5));

    static string Dir(string f) => Path.IsPathRooted(f) ? f : Path.Combine(Platform.Home, f);

    /// auto: the rule running by itself, which leaves alone what you put back by hand. Running it yourself means all of it.
    public List<string> Matches(Rule r, bool auto = false)
    {
        var dir = Dir(r.Folder);
        if (!Directory.Exists(dir)) return new();
        return new DirectoryInfo(dir).EnumerateFiles().Where(f =>
        {
            if ((f.Attributes & FileAttributes.Hidden) != 0 || f.Name.EndsWith(".crdownload") || f.Name.EndsWith(".part")) return false;
            if (r.NameContains.Length > 0 && !f.Name.Contains(r.NameContains, StringComparison.OrdinalIgnoreCase)) return false;
            if (r.OlderThanDays > 0 && f.CreationTime > DateTime.Now.AddDays(-r.OlderThanDays)) return false;
            var e = f.Extension.TrimStart('.').ToLowerInvariant();
            return r.Kind switch
            {
                "images" => new[] { "jpg", "jpeg", "png", "gif", "heic", "webp", "bmp" }.Contains(e),
                "documents" => new[] { "pdf", "doc", "docx", "txt", "rtf", "xlsx", "pptx", "md" }.Contains(e),
                "videos" => new[] { "mp4", "mov", "mkv", "avi", "wmv" }.Contains(e),
                "audio" => new[] { "mp3", "m4a", "wav", "flac" }.Contains(e),
                "archives" => new[] { "zip", "rar", "7z", "gz" }.Contains(e),
                "installers" => new[] { "exe", "msi", "msix", "iso" }.Contains(e),
                "screenshots" => e is "png" or "jpg" && (f.Name.StartsWith("Screenshot", StringComparison.OrdinalIgnoreCase) || f.Name.StartsWith("Screen Shot", StringComparison.OrdinalIgnoreCase)),
                _ => true,
            };
        }).Where(f => !auto || !Remote.RemoteUndo.IsResting(f.FullName)).Select(f => f.FullName).ToList();
    }

    public List<(string from, string to)> Run(Rule r, bool auto = false)
    {
        var moved = new List<(string, string)>(); var binned = 0;
        foreach (var p in Matches(r, auto))
        {
            try
            {
                if (r.Action == "trash") { Platform.Recycle(p); binned++; continue; }
                var dir = Dir(r.Destination);
                Directory.CreateDirectory(dir);
                var dest = Remote.RemoteApi.UniquePath(Path.Combine(dir, Path.GetFileName(p)));
                File.Move(p, dest);
                moved.Add((p, dest));
            }
            catch { }
        }
        Tally.Count("files.moved", moved.Count);
        r.LastCount = moved.Count + binned;
        r.LastRun = Time.Now;
        Save();
        return moved;
    }
}

// MARK: - Batch Rename

public sealed record RenamePlan(string Path, string Name, bool Clash);

public static class BatchRename
{
    public static List<RenamePlan> Plan(List<string> paths, string? pattern, string find, string replace, bool regex, string caseMode, int start, int pad)
    {
        pattern = string.IsNullOrEmpty(pattern) ? "{name}" : pattern;
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var r = new List<RenamePlan>();
        var ti = System.Globalization.CultureInfo.CurrentCulture.TextInfo;
        for (var i = 0; i < paths.Count; i++)
        {
            var p = paths[i];
            var bas = Path.GetFileNameWithoutExtension(p);
            var ext = Path.GetExtension(p);
            DateTime mod = DateTime.Now, created = DateTime.Now;
            try { mod = File.GetLastWriteTime(p); created = File.GetCreationTime(p); } catch { }
            var n = pattern.Replace("{name}", bas).Replace("{n}", (start + i).ToString().PadLeft(pad, '0'))
                .Replace("{date}", mod.ToString("yyyy-MM-dd")).Replace("{created}", created.ToString("yyyy-MM-dd"))
                .Replace("{folder}", Path.GetFileName(Path.GetDirectoryName(p)) ?? "");
            if (find.Length > 0)
            {
                try { n = regex ? Regex.Replace(n, find, replace) : n.Replace(find, replace); } catch { }
            }
            n = caseMode switch
            {
                "lower" => n.ToLowerInvariant(), "upper" => n.ToUpperInvariant(), "title" => ti.ToTitleCase(n.ToLowerInvariant()),
                "kebab" => n.ToLowerInvariant().Replace(' ', '-'), _ => n,
            };
            foreach (var c in Path.GetInvalidFileNameChars().Concat(new[] { '/', '\\', ':' })) n = n.Replace(c, '-');
            var name = n + ext;
            var dest = Path.Combine(Path.GetDirectoryName(p)!, name);
            var clash = n.Length == 0 || seen.Contains(dest) || (!dest.Equals(p, StringComparison.OrdinalIgnoreCase) && (File.Exists(dest) || Directory.Exists(dest)));
            seen.Add(dest);
            r.Add(new RenamePlan(p, name, clash));
        }
        return r;
    }

    public static (int renamed, List<string> skipped) Apply(List<RenamePlan> plan, List<(string from, string to)>? moves = null)
    {
        var renamed = 0; var skipped = new List<string>();
        foreach (var p in plan)
        {
            if (p.Clash || !Remote.RemoteApi.Trashable(p.Path)) { skipped.Add(Path.GetFileName(p.Path)); continue; }
            if (p.Name == Path.GetFileName(p.Path)) continue;
            try
            {
                var dest = Path.Combine(Path.GetDirectoryName(p.Path)!, p.Name);
                if (Directory.Exists(p.Path)) Directory.Move(p.Path, dest); else File.Move(p.Path, dest);
                renamed++;
                moves?.Add((p.Path, dest));
            }
            catch { skipped.Add(Path.GetFileName(p.Path)); }
        }
        Tally.Count("files.renamed", renamed);
        return (renamed, skipped);
    }
}
