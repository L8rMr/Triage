using System.Diagnostics;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using Microsoft.Win32;
using Triage.Guard;

namespace Triage.XRay;

/// Who made a file. Kind: "system" (Microsoft), "signed", "unsigned", "broken" (changed since it was signed), or "unknown" (couldn't be read).
public sealed record Maker(string Kind, string Who = "")
{
    public string Say => Kind switch { "system" => "Microsoft, and the signature is intact", "signed" => $"{Who}, and the signature is intact", "unsigned" => "Nobody signed it, so there's no way to tell who made it", "broken" => $"Changed since {(Who.Length > 0 ? Who : "its maker")} signed it", _ => "Windows wouldn't let Triage read it" };
}
/// A process somewhere in the family. Gone: it has finished, so only its number is left.
public sealed record Kin(int Pid, string Name, double Started, bool Gone = false);
public sealed record Talk(string To, int Port, string State);
public sealed record Loaded(string Path, Maker By);

/// Everything there is to know about one running process, from Windows itself. Nothing is looked up online, and nothing is kept.
public sealed class Scan
{
    public int Pid; public string Name = "", Path = "", Folder = "", Command = "", User = "", About = "", Version = "", Hash = "";
    public double Started; public bool Admin, Locked; public Maker By = new("unknown");
    /// From the one that started it, up to the first.
    public List<Kin> From = new(); public List<Kin> Kids = new(); public List<Talk> Talks = new(); public List<(int port, bool everyone)> Ports = new();
    public List<string> Services = new(), StartsBy = new(); public List<Loaded> Inside = new(); public int Modules;
}

/// Words for a scan. Pure, so every case is tested. The Mac has the same (XRay.swift): change both together.
public static class XRaySay
{
    public static string Ago(double secs) { var m = secs / 60; return secs < 60 ? "just now" : m < 60 ? N(m, "minute") : m < 1440 ? N(m / 60, "hour") : N(m / 1440, "day"); static string N(double v, string w) => $"{(int)v} {w}{((int)v == 1 ? "" : "s")} ago"; }
    public static string Headline(Scan s, double now)
    {
        var by = s.From.FirstOrDefault(k => !k.Gone); var when = s.Started > 0 ? " " + Ago(now - s.Started) : "";
        return s.Services.Count > 0 ? $"Windows runs {s.Name} for {(s.Services.Count == 1 ? s.Services[0] : $"{s.Services.Count} services")}." : by != null ? $"{by.Name} started {s.Name}{when}." : s.Started > 0 ? $"{s.Name} started{when}." : $"{s.Name} is part of Windows.";
    }
    static bool In(string path, params string[] dirs) { var p = path.Replace('/', '\\').ToLowerInvariant(); return dirs.Any(d => p.Contains(d)); }
    /// Where programs don't usually live, and where a download or a script can write without asking.
    public static bool Odd(string path) => In(path, @"\appdata\local\temp\", @"\windows\temp\", @"\downloads\", @"\$recycle.bin\", @"\users\public\", @"\programdata\temp\");
    static readonly HashSet<string> Own = new(StringComparer.OrdinalIgnoreCase) { "svchost.exe", "lsass.exe", "csrss.exe", "winlogon.exe", "services.exe", "smss.exe", "wininit.exe", "explorer.exe", "dwm.exe", "spoolsv.exe", "taskhostw.exe", "runtimebroker.exe", "conhost.exe", "sihost.exe", "ctfmon.exe", "dllhost.exe", "rundll32.exe" };
    /// Facts worth a second look, the most telling first. Not a verdict: plenty of good software does one of these.
    public static List<string> Notes(Scan s)
    {
        var l = new List<string>(); var file = s.Path.Length > 0 ? s.Path[(s.Path.LastIndexOfAny(new[] { '\\', '/' }) + 1)..] : "";
        if (Own.Contains(file) && !In(s.Path, @":\windows\system32\", @":\windows\syswow64\", @":\windows\winsxs\", @":\windows\explorer.exe")) l.Add($"It's called {file}, like a part of Windows, but it isn't where Windows keeps that.");
        if (s.By.Kind == "broken") l.Add("The file was changed after it was signed.");
        if (Odd(s.Path)) l.Add($"It runs from {(In(s.Path, @"\downloads\") ? "Downloads" : In(s.Path, "recycle") ? "the Recycle Bin" : "a folder for temporary files")}, where programs don't usually live.");
        if (s.By.Kind == "unsigned" && (s.Admin || s.StartsBy.Count > 0)) l.Add($"Nobody signed it, and it {(s.Admin ? "runs as administrator" : "starts by itself")}.");
        var strange = s.Inside.Where(m => m.By.Kind is "unsigned" or "broken" && Odd(m.Path)).ToList(); if (strange.Count > 0) l.Add($"{(strange.Count == 1 ? "A file" : $"{strange.Count} files")} from a temporary folder {(strange.Count == 1 ? "is" : "are")} loaded inside it.");
        if (s.Command.Contains("-enc", StringComparison.OrdinalIgnoreCase) && file.ToLowerInvariant() is "powershell.exe" or "pwsh.exe" && System.Text.RegularExpressions.Regex.IsMatch(s.Command, @"-e(nc|ncodedcommand)?\s+[A-Za-z0-9+/=]{40,}", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) l.Add("Its command is scrambled, so you can't read what it does.");
        if (s.Ports.Any(p => p.everyone)) l.Add($"Other computers on your network can reach it, on port {string.Join(", ", s.Ports.Where(p => p.everyone).Select(p => p.port).Distinct().OrderBy(p => p).Take(4))}.");
        return l;
    }
    public static string Port(int p) => p switch { 443 => "secure web", 80 => "web", 22 => "SSH", 53 => "names", 3389 => "Remote Desktop", 445 => "file sharing", 25 or 465 or 587 => "sending mail", 993 or 143 => "mail", 5432 => "PostgreSQL", 3306 => "MySQL", 6379 => "Redis", 27017 => "MongoDB", 5228 => "Google notifications", 8883 or 1883 => "devices", _ => "" };
    /// A number can be given to a new process after the old one ends: only an older one can be the parent.
    public static bool CouldBe(double parent, double child) => parent > 0 && child > 0 && parent <= child + 0.05;
    /// Everything on the page as text, for pasting somewhere. The command is already masked.
    public static string Text(Scan s, double now)
    {
        var b = new StringBuilder(); void L(string k, string v) { if (v.Length > 0) b.AppendLine($"{k}: {v}"); }
        b.AppendLine($"{s.Name} ({s.Pid})"); L("File", s.Path); L("Made by", s.By.Say); L("SHA-256", s.Hash); L("Command", s.Command); L("Folder", s.Folder); L("Runs as", s.User + (s.Admin ? ", administrator" : "")); L("Started by", string.Join(" < ", s.From.Select(k => k.Gone ? $"finished ({k.Pid})" : $"{k.Name} ({k.Pid})")));
        L("Services", string.Join(", ", s.Services)); L("Starts by itself", string.Join(", ", s.StartsBy)); L("Connected to", string.Join(", ", s.Talks.Select(t => $"{t.To}:{t.Port}"))); L("Listening on", string.Join(", ", s.Ports.Select(p => p.port + (p.everyone ? " (everyone)" : ""))));
        foreach (var n in Notes(s)) b.AppendLine("Worth a look: " + n); return b.ToString().TrimEnd();
    }
}

public static class XRayer
{
    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, (DateTime at, Maker by)> makers = new(StringComparer.OrdinalIgnoreCase);

    /// Null: it has finished. A second or two the first time, so never on the window's thread.
    public static Scan? Read(int pid)
    {
        if (!OperatingSystem.IsWindows()) return null;
        var all = Everyone(); if (!all.TryGetValue(pid, out var me)) return null;
        var s = new Scan { Pid = pid, Name = me.name, Started = Began(pid) };
        var h = OpenProcess(0x1000, false, pid);                        // the least there is: enough for its path, command, and who runs it
        if (h == IntPtr.Zero) s.Locked = true;
        else try { s.Path = PathOf(h); s.Command = GuardTrail.Mask(CommandOf(h)); (s.User, s.Admin) = Owner(h); } finally { CloseHandle(h); }
        s.Folder = FolderOf(pid);
        if (s.Path.Length > 0)
        {
            s.By = Made(s.Path);
            try { var v = FileVersionInfo.GetVersionInfo(s.Path); s.About = (v.FileDescription ?? "").Trim(); s.Version = v.FileVersion is { } n && n.Trim(' ', '0', '.').Length > 0 ? n.Trim() : ""; } catch { }
            try { if (new FileInfo(s.Path).Length < 500_000_000) { using var f = new FileStream(s.Path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); s.Hash = Convert.ToHexString(SHA256.HashData(f)).ToLowerInvariant(); } } catch { }
        }
        // the family
        var at = pid; var born = s.Started;
        for (var i = 0; i < 12 && all.TryGetValue(at, out var c) && c.parent > 0 && c.parent != at; i++)
        {
            var b = Began(c.parent); var known = all.TryGetValue(c.parent, out var p);
            if (!known || !XRaySay.CouldBe(b, born) && b > 0) { s.From.Add(new(c.parent, "", 0, true)); break; }
            s.From.Add(new(c.parent, c.parent == 4 ? "Windows" : p.name, b)); at = c.parent; if (b > 0) born = b;
        }
        foreach (var (k, v) in all.Where(x => x.Value.parent == pid && x.Key != pid)) { var b = Began(k); if (b <= 0 || XRaySay.CouldBe(s.Started, b)) s.Kids.Add(new(k, v.name, b)); }
        // what it's talking to
        try
        {
            foreach (var c in Tcp.Connections().Where(c => c.Pid == pid && c.State != 2)) if (!IPAddress.IsLoopback(c.Remote) && !c.Remote.Equals(IPAddress.Any) && !c.Remote.Equals(IPAddress.IPv6Any) && c.RemotePort > 0) s.Talks.Add(new((c.Remote.IsIPv4MappedToIPv6 ? c.Remote.MapToIPv4() : c.Remote).ToString(), c.RemotePort, c.State == 5 ? "connected" : c.State is 3 or 4 ? "connecting" : "closing"));
            s.Talks = s.Talks.Distinct().OrderBy(t => t.State == "connected" ? 0 : 1).ThenBy(t => t.To).ToList();
            s.Ports = Tcp.Listeners().Where(l => l.Pid == pid).Select(l => (l.Local.Port, !IPAddress.IsLoopback(l.Local.Address))).GroupBy(l => l.Item1).Select(g => (g.Key, g.Any(x => x.Item2))).OrderBy(p => p.Key).ToList();
        }
        catch { }
        try { s.Services = ServicesOf(pid); } catch { }
        try { s.StartsBy = Startup(s.Path); } catch { }
        // what's loaded inside it: Windows' own and the app's own say nothing, so only the rest
        try
        {
            using var p = Process.GetProcessById(pid); var home = s.Path.Length > 0 ? System.IO.Path.GetDirectoryName(s.Path)! : "?"; var win = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            var mods = p.Modules.Cast<ProcessModule>().Select(m => m.FileName ?? "").Where(f => f.Length > 0).ToList(); s.Modules = mods.Count;
            foreach (var f in mods.Where(f => !f.StartsWith(home, StringComparison.OrdinalIgnoreCase) && !(f.StartsWith(win, StringComparison.OrdinalIgnoreCase) && !XRaySay.Odd(f))).Distinct(StringComparer.OrdinalIgnoreCase).Take(80)) s.Inside.Add(new(f, Made(f)));
            s.Inside = s.Inside.OrderBy(m => m.By.Kind switch { "broken" => 0, "unsigned" => 1, "unknown" => 2, "signed" => 3, _ => 4 }).ThenBy(m => m.Path, StringComparer.OrdinalIgnoreCase).ToList();
        }
        catch { }
        return s;
    }

    // MARK: Who made a file

    public static Maker Made(string path)
    {
        DateTime at; try { at = File.GetLastWriteTimeUtc(path); if (!File.Exists(path)) return new("unknown"); } catch { return new("unknown"); }
        if (makers.TryGetValue(path, out var m) && m.at == at) return m.by;
        var by = Check(path); makers[path] = (at, by); return by;
    }
    static Maker Check(string path)
    {
        var r = Verify(path, null, null);
        if (r == 0) return Named(path);
        // no signature inside: most of Windows is signed in a list beside it (a catalog) instead
        if ((uint)r is 0x800B0100 or 0x800B0003 or 0x800B0001) return Catalog(path) is { } cat ? Named(cat) : new("unsigned");
        if ((uint)r == 0x80096010) return new("broken", SignerOf(path));
        return SignerOf(path) is { Length: > 0 } who ? new("signed", who + " (Windows doesn't fully trust it)") : new("unsigned");
    }
    static Maker Named(string file) { var who = SignerOf(file); return who.StartsWith("Microsoft Windows") || who is "Microsoft Corporation" or ".NET" ? new("system", who) : new("signed", who.Length > 0 ? who : "Someone"); }
    static string SignerOf(string file) { try { using var c = new X509Certificate2(X509Certificate.CreateFromSignedFile(file)); return c.GetNameInfo(X509NameType.SimpleName, false) ?? ""; } catch { return ""; } }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct FileInfo_ { public uint cb; [MarshalAs(UnmanagedType.LPWStr)] public string path; public IntPtr file, subject; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct CatInfo { public uint cb, version; [MarshalAs(UnmanagedType.LPWStr)] public string catalog; [MarshalAs(UnmanagedType.LPWStr)] public string tag; [MarshalAs(UnmanagedType.LPWStr)] public string member; public IntPtr file, hash; public uint hashSize; public IntPtr context, admin; }
    [StructLayout(LayoutKind.Sequential)] struct Trust { public uint cb; public IntPtr policy, sip; public uint ui, revocation, choice; public IntPtr info; public uint action; public IntPtr state, url; public uint flags, context; public IntPtr settings; }
    [DllImport("wintrust.dll", ExactSpelling = true)] static extern int WinVerifyTrust(IntPtr hwnd, ref Guid action, ref Trust data);
    [DllImport("wintrust.dll", CharSet = CharSet.Unicode)] static extern bool CryptCATAdminAcquireContext2(out IntPtr admin, IntPtr subsystem, string alg, IntPtr policy, uint flags);
    [DllImport("wintrust.dll")] static extern bool CryptCATAdminCalcHashFromFileHandle2(IntPtr admin, IntPtr file, ref uint size, byte[]? hash, uint flags);
    [DllImport("wintrust.dll")] static extern IntPtr CryptCATAdminEnumCatalogFromHash(IntPtr admin, byte[] hash, uint size, uint flags, ref IntPtr prev);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct CatalogInfo { public uint cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string file; }
    [DllImport("wintrust.dll", CharSet = CharSet.Unicode)] static extern bool CryptCATCatalogInfoFromContext(IntPtr cat, ref CatalogInfo info, uint flags);
    [DllImport("wintrust.dll")] static extern bool CryptCATAdminReleaseCatalogContext(IntPtr admin, IntPtr cat, uint flags);
    [DllImport("wintrust.dll")] static extern bool CryptCATAdminReleaseContext(IntPtr admin, uint flags);

    /// Nothing goes online for it (no revocation lists): this is for reading, not for deciding whether to run something.
    static int Verify(string path, string? catalog, (IntPtr admin, IntPtr file, byte[] hash)? c)
    {
        var action = new Guid("00AAC56B-CD44-11d0-8CC2-00C04FC295EE"); IntPtr info, hash = IntPtr.Zero;
        if (catalog == null) { info = Marshal.AllocHGlobal(Marshal.SizeOf<FileInfo_>()); Marshal.StructureToPtr(new FileInfo_ { cb = (uint)Marshal.SizeOf<FileInfo_>(), path = path }, info, false); }
        else
        {
            hash = Marshal.AllocHGlobal(c!.Value.hash.Length); Marshal.Copy(c.Value.hash, 0, hash, c.Value.hash.Length);
            info = Marshal.AllocHGlobal(Marshal.SizeOf<CatInfo>()); Marshal.StructureToPtr(new CatInfo { cb = (uint)Marshal.SizeOf<CatInfo>(), catalog = catalog, tag = Convert.ToHexString(c.Value.hash), member = path, file = c.Value.file, hash = hash, hashSize = (uint)c.Value.hash.Length, admin = c.Value.admin }, info, false);
        }
        try
        {
            var d = new Trust { cb = (uint)Marshal.SizeOf<Trust>(), ui = 2, revocation = 0, choice = catalog == null ? 1u : 2u, info = info, action = 1, flags = 0x1000 | 0x10 };     // from the cache only, no revocation check
            var r = WinVerifyTrust(new IntPtr(-1), ref action, ref d); d.action = 2; WinVerifyTrust(new IntPtr(-1), ref action, ref d); return r;
        }
        catch { return -1; }
        finally { if (catalog == null) Marshal.DestroyStructure<FileInfo_>(info); else Marshal.DestroyStructure<CatInfo>(info); Marshal.FreeHGlobal(info); if (hash != IntPtr.Zero) Marshal.FreeHGlobal(hash); }
    }
    static string? Catalog(string path)
    {
        foreach (var alg in new[] { "SHA256", "SHA1" })
        {
            if (!CryptCATAdminAcquireContext2(out var admin, IntPtr.Zero, alg, IntPtr.Zero, 0)) continue;
            try
            {
                using var f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); var h = f.SafeFileHandle.DangerousGetHandle(); uint n = 0;
                CryptCATAdminCalcHashFromFileHandle2(admin, h, ref n, null, 0); if (n is 0 or > 256) continue; var hash = new byte[n]; if (!CryptCATAdminCalcHashFromFileHandle2(admin, h, ref n, hash, 0)) continue;
                var prev = IntPtr.Zero; var cat = CryptCATAdminEnumCatalogFromHash(admin, hash, n, 0, ref prev); if (cat == IntPtr.Zero) continue;
                try { var i = new CatalogInfo { cb = (uint)Marshal.SizeOf<CatalogInfo>() }; if (CryptCATCatalogInfoFromContext(cat, ref i, 0) && Verify(path, i.file, (admin, h, hash)) == 0) return i.file; } finally { CryptCATAdminReleaseCatalogContext(admin, cat, 0); }
            }
            catch { }
            finally { CryptCATAdminReleaseContext(admin, 0); }
        }
        return null;
    }

    // MARK: From Windows

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Entry { public uint size, usage, pid; public IntPtr heap; public uint module, threads, parent; public int priority; public uint flags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string file; }
    [DllImport("kernel32.dll")] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
    [DllImport("kernel32.dll", EntryPoint = "Process32FirstW", CharSet = CharSet.Unicode)] static extern bool First(IntPtr snap, ref Entry e);
    [DllImport("kernel32.dll", EntryPoint = "Process32NextW", CharSet = CharSet.Unicode)] static extern bool Next(IntPtr snap, ref Entry e);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageNameW(IntPtr h, uint flags, StringBuilder name, ref uint size);
    [DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr h, out long made, out long over, out long kernel, out long user);
    [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h, int what, IntPtr buf, int size, out int need);
    [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h, IntPtr at, byte[] buf, IntPtr size, out IntPtr read);
    [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr h, uint access, out IntPtr token);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr token, int what, IntPtr buf, int size, out int need);

    public static Dictionary<int, (string name, int parent)> Everyone()
    {
        var o = new Dictionary<int, (string, int)>(); if (!OperatingSystem.IsWindows()) return o;
        var snap = CreateToolhelp32Snapshot(2, 0); if (snap == new IntPtr(-1)) return o;
        try { var e = new Entry { size = (uint)Marshal.SizeOf<Entry>() }; for (var ok = First(snap, ref e); ok; ok = Next(snap, ref e)) o[(int)e.pid] = (e.file, (int)e.parent); } finally { CloseHandle(snap); }
        return o;
    }
    public static double Began(int pid)
    {
        var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return 0;
        try { return GetProcessTimes(h, out var t, out _, out _, out _) && t > 0 ? new DateTimeOffset(DateTime.FromFileTimeUtc(t)).ToUnixTimeMilliseconds() / 1000.0 : 0; } catch { return 0; } finally { CloseHandle(h); }
    }
    static string PathOf(IntPtr h) { var b = new StringBuilder(2048); uint n = 2048; return QueryFullProcessImageNameW(h, 0, b, ref n) ? b.ToString() : ""; }
    static string CommandOf(IntPtr h)
    {
        NtQueryInformationProcess(h, 60, IntPtr.Zero, 0, out var n); if (n is <= 0 or > 200_000) return ""; var b = Marshal.AllocHGlobal(n);
        try { return NtQueryInformationProcess(h, 60, b, n, out _) == 0 && Marshal.ReadIntPtr(b, IntPtr.Size) is var p && p != IntPtr.Zero ? Marshal.PtrToStringUni(p, (ushort)Marshal.ReadInt16(b) / 2).Trim('\0', ' ') : ""; } finally { Marshal.FreeHGlobal(b); }
    }
    static (string, bool) Owner(IntPtr h)
    {
        if (!OperatingSystem.IsWindows() || !OpenProcessToken(h, 8, out var t)) return ("", false);
        var b = Marshal.AllocHGlobal(1024);
        try
        {
            var who = ""; if (GetTokenInformation(t, 1, b, 1024, out _)) { var sid = new System.Security.Principal.SecurityIdentifier(Marshal.ReadIntPtr(b)); try { who = sid.Translate(typeof(System.Security.Principal.NTAccount)).Value; } catch { who = sid.Value; } }
            return (who[(who.IndexOf('\\') + 1)..], GetTokenInformation(t, 20, b, 4, out _) && Marshal.ReadInt32(b) != 0);
        }
        catch { return ("", false); }
        finally { Marshal.FreeHGlobal(b); CloseHandle(t); }
    }
    /// The folder it's working in: written in its own memory, so only for your own programs of the same kind (64-bit).
    static string FolderOf(int pid)
    {
        if (IntPtr.Size != 8) return ""; var h = OpenProcess(0x0410, false, pid); if (h == IntPtr.Zero) return ""; var b = Marshal.AllocHGlobal(48);
        try
        {
            if (NtQueryInformationProcess(h, 0, b, 48, out _) != 0) return "";
            long At(long a) { var x = new byte[8]; return ReadProcessMemory(h, new IntPtr(a), x, 8, out _) ? BitConverter.ToInt64(x) : 0; }
            var peb = Marshal.ReadInt64(b, 8); var pars = peb != 0 ? At(peb + 0x20) : 0; if (pars == 0) return ""; var len = (int)(At(pars + 0x38) & 0xFFFF); var text = At(pars + 0x40); if (len is 0 or > 4096 || text == 0) return "";
            var s = new byte[len]; return ReadProcessMemory(h, new IntPtr(text), s, len, out _) ? Encoding.Unicode.GetString(s).TrimEnd('\\') is var d && d.EndsWith(':') ? d + "\\" : d : "";
        }
        catch { return ""; }
        finally { Marshal.FreeHGlobal(b); CloseHandle(h); }
    }
    [DllImport("advapi32.dll", EntryPoint = "OpenSCManagerW", CharSet = CharSet.Unicode)] static extern IntPtr OpenSCManager(string? machine, string? db, uint access);
    [DllImport("advapi32.dll", EntryPoint = "EnumServicesStatusExW", CharSet = CharSet.Unicode)] static extern bool EnumServicesStatusEx(IntPtr scm, int level, uint type, uint state, IntPtr buf, int size, out int need, out int count, ref int resume, string? group);
    [DllImport("advapi32.dll")] static extern bool CloseServiceHandle(IntPtr h);
    static List<string> ServicesOf(int pid) => Running().Where(s => s.pid == pid && s.shown.Length > 0).Select(s => s.shown).OrderBy(x => x).ToList();
    /// The services running inside each process, by the short names Windows uses for them.
    public static Dictionary<int, List<string>> Services() => OperatingSystem.IsWindows() ? Running().GroupBy(s => s.pid).ToDictionary(g => g.Key, g => g.Select(s => s.name).ToList()) : new();
    public static string PathFor(int pid) { if (!OperatingSystem.IsWindows()) return ""; var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return ""; try { return PathOf(h); } finally { CloseHandle(h); } }
    public static string CommandFor(int pid) { if (!OperatingSystem.IsWindows()) return ""; var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return ""; try { return CommandOf(h); } finally { CloseHandle(h); } }
    static List<(int pid, string name, string shown)> Running()
    {
        var o = new List<(int, string, string)>(); var scm = OpenSCManager(null, null, 4); if (scm == IntPtr.Zero) return o; var b = Marshal.AllocHGlobal(256_000);
        try
        {
            var resume = 0; bool more;
            do
            {
                var ok = EnumServicesStatusEx(scm, 0, 0x30, 1, b, 256_000, out _, out var n, ref resume, null); more = !ok && resume != 0 && n > 0; var step = IntPtr.Size * 2 + 40;       // two names, then nine numbers, to a multiple of 8
                for (var i = 0; i < n; i++) { var at = b + i * step; o.Add((Marshal.ReadInt32(at, IntPtr.Size * 2 + 28), Marshal.PtrToStringUni(Marshal.ReadIntPtr(at)) ?? "", Marshal.PtrToStringUni(Marshal.ReadIntPtr(at, IntPtr.Size)) ?? "")); }
            } while (more);
        }
        finally { Marshal.FreeHGlobal(b); CloseServiceHandle(scm); }
        return o;
    }
    static List<string> Startup(string path)
    {
        var o = new List<string>(); if (path.Length == 0 || !OperatingSystem.IsWindows()) return o; bool Same(string cmd) => cmd.Contains(path, StringComparison.OrdinalIgnoreCase) || Environment.ExpandEnvironmentVariables(cmd).Contains(path, StringComparison.OrdinalIgnoreCase);
        var m = new StartupModel(); m.Load(); o.AddRange(m.Items.Where(i => i.Enabled && Same(i.Program)).Select(i => $"“{i.Label}” in Startup Items"));
        using var k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services");
        if (k != null && !path.EndsWith("svchost.exe", StringComparison.OrdinalIgnoreCase)) foreach (var n in k.GetSubKeyNames()) try { using var s = k.OpenSubKey(n); if (s?.GetValue("Start") is int st && st <= 2 && Same(s.GetValue("ImagePath")?.ToString() ?? "")) o.Add($"The {(s.GetValue("DisplayName")?.ToString() is { } d && !d.StartsWith('@') ? d : n)} service"); } catch { }
        return o.Distinct().ToList();
    }
}
