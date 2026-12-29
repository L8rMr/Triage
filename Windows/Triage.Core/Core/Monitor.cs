using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;

namespace Triage;

public sealed class BatteryInfo
{
    public double Percent;
    public bool Charging, OnAC;
    public int? MinutesLeft, Cycles;
    public double? Health;
}

public sealed class SystemSnapshot
{
    public double Cpu;
    public ulong MemUsed, MemTotal = Platform.PhysicalMemory, MemApp, MemWired, MemCompressed, SwapUsed;
    public int PressureLevel = 1;
    public double NetIn, NetOut;
    public long DiskFree, DiskTotal;
    public BatteryInfo? Battery;
    public int Thermal;          // 0 nominal, 1 fair, 2 serious, 3 critical
    public double MemFraction => MemTotal > 0 ? (double)MemUsed / MemTotal : 0;
    public double DiskUsedFraction => DiskTotal > 0 ? (double)(DiskTotal - DiskFree) / DiskTotal : 0;
}

public sealed class ProcUsage
{
    public int Pid;
    public string Name = "";
    public double Cpu;
    public ulong Memory;
    public string Path = "";
}

public sealed class AppUsage
{
    public string Id = "";
    public string Name = "";
    public string? ExePath;
    public double Cpu;
    public ulong Memory;
    public List<ProcUsage> Processes = new();
    public double[] History = Array.Empty<double>();
    public bool IsSystem => Id == "windows";
    /// Only background services (a VPN, an antivirus, a media server): they have no window, and ending one takes an administrator.
    public bool Service;
    public bool CanQuit => !IsSystem && !Service;
}

/// Reads the whole PC every 1.5 s while something is looking (5 s otherwise) and turns it into a heartbeat.
public sealed class Monitor
{
    public static readonly Monitor Shared = new();
    public const int HistoryLength = 60;

    public SystemSnapshot Snap { get; private set; } = new();
    public List<double> CpuHistory { get; } = new();
    public List<double> MemHistory { get; } = new();
    public List<double> NetInHistory { get; } = new();
    public List<double> NetOutHistory { get; } = new();
    public List<AppUsage> Apps { get; private set; } = new();
    public HeartReading? Heart { get; private set; }
    public double Bpm { get; private set; } = 60;
    public List<double> BpmHistory { get; } = new();
    public Dictionary<string, List<double>> FactorHistory { get; } = new();

    /// Fires after every reading (on a worker thread).
    public event Action? Ticked;
    /// Set by screens that show per-app numbers live.
    public static volatile bool LiveApps;
    /// Set by the UI while a window is open.
    public static volatile bool Showing;

    readonly SystemStats stats = new();
    readonly ProcessSampler sampler = new();
    readonly Dictionary<string, List<double>> appHistory = new();
    readonly object gate = new();
    Timer? timer;
    int ticks, logTicks = 39;

    Monitor() { }

    /// True while background readings are off and nothing's showing them: the numbers are from the last reading.
    public volatile bool Paused;

    // An AI app is asking (the connector): readings come as often as with a window open, for a minute after each question.
    double askedUntil, appsAt; int ticking;
    bool Asked => Time.Now < Volatile.Read(ref askedUntil);
    /// Waits for readings from right now: two of them, because an app's share of the processor is the difference. A few
    /// seconds at most, and none at all when they're already coming in.
    public void Fresh()
    {
        var t = timer; if (t == null) return;
        var live = Asked && Time.Now - Volatile.Read(ref appsAt) < 3;
        Volatile.Write(ref askedUntil, Time.Now + 60);
        if (live) return;
        var until = Time.Now + 5;
        for (var n = 0; n < 2; n++)
        {
            var was = Volatile.Read(ref appsAt);
            if (n > 0) Thread.Sleep(900);
            t.Change(0, Timeout.Infinite);
            while (Volatile.Read(ref appsAt) == was && Time.Now < until) Thread.Sleep(40);
        }
    }

    public void Start()
    {
        if (timer != null) return;
        timer = new Timer(_ => Tick(), null, 0, Timeout.Infinite);
        AppTime.Shared.Start();
    }

    void Tick()
    {
        if (Interlocked.Exchange(ref ticking, 1) == 1) return;       // one's under way, and it sets the next
        try { Reading(); } finally { Volatile.Write(ref ticking, 0); }
    }
    void Reading()
    {
        // Background readings off: nothing is read while no window is open and no phone is watching; look again in a
        // second, so readings pick up the moment a window opens (heart.bgrate 0 = Off in Settings › Heart & Readings)
        if (!(Showing || Remote.RemoteServer.Watching || Asked) && Store.Dbl("heart.bgrate", 5) <= 0 && !Watch.Needed)      // an alert someone turned on needs the readings
        {
            Paused = true;
            timer?.Change(TimeSpan.FromSeconds(1), Timeout.InfiniteTimeSpan);
            return;
        }
        Paused = false;
        try
        {
            ticks++;
            var wantApps = ticks % 3 == 1 || Apps.Count == 0 || LiveApps || Asked;
            var s = stats.Snapshot();
            var a = wantApps ? sampler.Sample() : null;
            Apply(s, a);
            if (a != null) Volatile.Write(ref appsAt, Time.Now);
            if (a != null && Past.PastLog.On) Past.PastLog.Shared.Take(a.Where(x => x.CanQuit).Select(x => (x.Id, x.Name)).ToList(), Remote.AiAlerts.IdleSeconds(), Time.Now);
        }
        catch { }
        try { Watch.Shared.Read(this); } catch { }
        var showing = Showing || Remote.RemoteServer.Watching || Asked;
        var next = showing ? Store.Dbl("heart.rate", 1.5) : Store.Dbl("heart.bgrate", 5) is > 0 and var bg ? bg : 10;
        timer?.Change(TimeSpan.FromSeconds(next), Timeout.InfiniteTimeSpan);
    }

    void Apply(SystemSnapshot s, List<AppUsage>? fresh)
    {
        lock (gate)
        {
            Snap = s;
            Push(CpuHistory, s.Cpu);
            Push(MemHistory, s.MemFraction * 100);
            Push(NetInHistory, s.NetIn);
            Push(NetOutHistory, s.NetOut);
            if (fresh != null)
            {
                var seen = new HashSet<string>();
                foreach (var app in fresh)
                {
                    if (!appHistory.TryGetValue(app.Id, out var h)) appHistory[app.Id] = h = new();
                    Push(h, app.Cpu);
                    app.History = h.ToArray();
                    seen.Add(app.Id);
                }
                Apps = fresh;
                foreach (var k in appHistory.Keys.Where(k => !seen.Contains(k)).ToList()) appHistory.Remove(k);
            }
            var reading = Cardiologist.Read(s, Apps);
            Heart = reading;
            Bpm = BpmHistory.Count == 0 ? reading.Bpm : Bpm * 0.6 + reading.Bpm * 0.4;     // ease, don't jump
            Push(BpmHistory, Bpm);
            foreach (var f in reading.Factors)
            {
                if (!FactorHistory.TryGetValue(f.Id, out var h)) FactorHistory[f.Id] = h = new();
                Push(h, f.Stress);
            }
            logTicks++;
            if (logTicks % 40 == 0)
                HealthLog.Shared.Add(new HealthSample(Time.Now, Bpm, s.Cpu, s.MemFraction * 100, reading.Health, TopByCPU.FirstOrDefault()?.Name));
        }
        Ticked?.Invoke();
    }

    static void Push(List<double> a, double v)
    {
        a.Add(v);
        if (a.Count > HistoryLength) a.RemoveRange(0, a.Count - HistoryLength);
    }

    public List<AppUsage> TopByCPU
    {
        get { lock (gate) return Apps.OrderByDescending(a => a.Cpu).ThenByDescending(a => a.Memory).ToList(); }
    }

    public int ProcessCount { get { lock (gate) return Apps.Sum(a => a.Processes.Count); } }

    public T Read<T>(Func<Monitor, T> f) { lock (gate) return f(this); }

    public const string VmId = "vm:wsl";

    public void Quit(AppUsage app, bool force = false)
    {
        if (!app.CanQuit) return;
        Tally.Count(force ? "apps.forced" : "apps.quit");
        // the VM can't be ended like an app: ask WSL to shut it down (Docker Desktop restarts it when it next needs it)
        if (app.Id == VmId)
        {
            try { Process.Start(new ProcessStartInfo("wsl.exe", "--shutdown") { CreateNoWindow = true, UseShellExecute = false }); } catch { }
            return;
        }
        var procs = app.Processes.Select(p => { try { return Process.GetProcessById(p.Pid); } catch { return null; } }).OfType<Process>().ToList();
        try
        {
            if (force) { foreach (var proc in procs) try { proc.Kill(); } catch { } return; }
            // Quit asks the app's windows to close and lets it end its own helpers (killing a helper mid-write can
            // corrupt a document or profile). Only an app with no window at all is ended, since nothing else can.
            var windowed = procs.Where(p => { try { return p.MainWindowHandle != IntPtr.Zero; } catch { return false; } }).ToList();
            if (windowed.Count > 0) foreach (var proc in windowed) try { proc.CloseMainWindow(); } catch { }
            else foreach (var proc in procs) try { proc.Kill(); } catch { }
        }
        finally { foreach (var proc in procs) proc.Dispose(); }
    }
}

/// Whole-machine numbers.
public sealed class SystemStats
{
    ulong lastIdle, lastKernel, lastUser;
    (long inB, long outB, long t)? lastNet;
    int n;
    BatteryInfo? cachedBattery;
    (long free, long total) cachedDisk;
    int? cycles; double? health;

    public SystemSnapshot Snapshot()
    {
        var s = new SystemSnapshot();
        n++;
        s.Cpu = CpuLoad();
        Memory(s);
        Network(s);
        if (n % 4 == 1 || cachedDisk.total == 0) cachedDisk = Disk();
        (s.DiskFree, s.DiskTotal) = cachedDisk;
        if (n % 4 == 1 || cachedBattery == null) cachedBattery = Battery();
        s.Battery = cachedBattery;
        s.Thermal = Thermal.State;
        return s;
    }

    double CpuLoad()
    {
        if (Platform.Win)
        {
            if (!GetSystemTimes(out var idle, out var kernel, out var user)) return 0;
            ulong I = idle.Value, K = kernel.Value, U = user.Value;
            double load = 0;
            if (lastKernel > 0)
            {
                var di = I - lastIdle; var dk = K - lastKernel; var du = U - lastUser;
                var total = dk + du;                       // kernel time includes idle
                load = total > 0 ? Math.Clamp(100.0 * (total - di) / total, 0, 100) : 0;
            }
            lastIdle = I; lastKernel = K; lastUser = U;
            return load;
        }
        try
        {
            var p = File.ReadLines("/proc/stat").First().Split(' ', StringSplitOptions.RemoveEmptyEntries).Skip(1).Select(ulong.Parse).ToArray();
            ulong idle2 = p[3] + p[4], total2 = (ulong)p.Aggregate(0UL, (a, b) => a + b);
            double load = 0;
            if (lastKernel > 0 && total2 > lastKernel) load = 100.0 * (1 - (double)(idle2 - lastIdle) / (total2 - lastKernel));
            lastIdle = idle2; lastKernel = total2;
            return load;
        }
        catch { return 0; }
    }

    static void Memory(SystemSnapshot s)
    {
        if (!Platform.Win) { s.MemUsed = s.MemTotal / 2; s.MemApp = s.MemUsed; return; }
        var m = new Platform.MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<Platform.MEMORYSTATUSEX>() };
        if (!Platform.GlobalMemoryStatusEx(ref m)) return;
        s.MemTotal = m.ullTotalPhys;
        s.MemUsed = m.ullTotalPhys - m.ullAvailPhys;
        var pi = new PERFORMANCE_INFORMATION { cb = (uint)Marshal.SizeOf<PERFORMANCE_INFORMATION>() };
        if (GetPerformanceInfo(ref pi, pi.cb))
        {
            var page = (ulong)pi.PageSize;
            s.MemWired = (ulong)pi.KernelNonpaged * page;
            var commit = (ulong)pi.CommitTotal * page;
            s.SwapUsed = commit > s.MemTotal ? commit - s.MemTotal : 0;      // committed memory beyond RAM lives in the page file
            s.MemApp = s.MemUsed > s.MemWired ? s.MemUsed - s.MemWired : s.MemUsed;
        }
        s.MemCompressed = Compression.Bytes;
        // Windows' own "memory load" stands in for macOS's pressure level
        s.PressureLevel = m.dwMemoryLoad >= 95 ? 4 : m.dwMemoryLoad >= 85 ? 2 : 1;
    }

    void Network(SystemSnapshot s)
    {
        try
        {
            long inB = 0, outB = 0;
            foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus != OperationalStatus.Up || ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                var st = ni.GetIPStatistics();
                inB += st.BytesReceived; outB += st.BytesSent;
            }
            var t = Stopwatch.GetTimestamp();
            if (lastNet is var (li, lo, lt))
            {
                var dt = (double)(t - lt) / Stopwatch.Frequency;
                if (dt > 0)
                {
                    s.NetIn = inB >= li ? (inB - li) / dt : 0;
                    s.NetOut = outB >= lo ? (outB - lo) / dt : 0;
                }
            }
            lastNet = (inB, outB, t);
        }
        catch { }
    }

    static (long, long) Disk()
    {
        try
        {
            var root = Platform.Win ? Path.GetPathRoot(Environment.SystemDirectory)! : "/";
            var d = new DriveInfo(root);
            return (d.AvailableFreeSpace, d.TotalSize);
        }
        catch { return (0, 0); }
    }

    BatteryInfo? Battery()
    {
        if (!Platform.Win) return null;
        if (!GetSystemPowerStatus(out var p) || p.BatteryFlag == 128 || p.BatteryFlag == 255 || p.BatteryLifePercent == 255) return null;
        // cycle count and wear come from WMI: slow, so once in a while
        if (n % 200 == 1)
        {
            try
            {
                var o = Platform.PowerShell("$c=(Get-CimInstance -Namespace root/wmi -ClassName BatteryCycleCount -EA SilentlyContinue | Select -First 1).CycleCount; " +
                                            "$f=(Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity -EA SilentlyContinue | Select -First 1).FullChargedCapacity; " +
                                            "$d=(Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData -EA SilentlyContinue | Select -First 1).DesignedCapacity; " +
                                            "Write-Output \"$c|$f|$d\"", 8000).Trim().Split('|');
                if (o.Length == 3)
                {
                    if (int.TryParse(o[0], out var c) && c > 0) cycles = c;
                    if (double.TryParse(o[1], out var f) && double.TryParse(o[2], out var d) && d > 0) health = Math.Min(100, f / d * 100);
                }
            }
            catch { }
        }
        return new BatteryInfo
        {
            Percent = p.BatteryLifePercent,
            OnAC = p.ACLineStatus == 1,
            Charging = (p.BatteryFlag & 8) != 0,
            MinutesLeft = p.BatteryLifeTime != uint.MaxValue && p.BatteryLifeTime > 0 ? (int)(p.BatteryLifeTime / 60) : null,
            Cycles = cycles,
            Health = health,
        };
    }

    [StructLayout(LayoutKind.Sequential)]
    struct FILETIME64 { public uint Low, High; public ulong Value => ((ulong)High << 32) | Low; }
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out FILETIME64 idle, out FILETIME64 kernel, out FILETIME64 user);

    [StructLayout(LayoutKind.Sequential)]
    struct PERFORMANCE_INFORMATION
    {
        public uint cb;
        public UIntPtr CommitTotal, CommitLimit, CommitPeak, PhysicalTotal, PhysicalAvailable, SystemCache, KernelTotal, KernelPaged, KernelNonpaged, PageSize;
        public uint HandleCount, ProcessCount, ThreadCount;
    }
    [DllImport("psapi.dll")] static extern bool GetPerformanceInfo(ref PERFORMANCE_INFORMATION pi, uint cb);

    [StructLayout(LayoutKind.Sequential)]
    struct SYSTEM_POWER_STATUS { public byte ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag; public uint BatteryLifeTime, BatteryFullLifeTime; }
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS s);
}

/// Memory Compression shows up as a process; its working set is the compressed store.
static class Compression
{
    public static ulong Bytes;
}

/// Windows has no public "thermal state"; a throttled processor (current speed well under max) stands in for heat.
public static class Thermal
{
    public static int State;
}

/// Every process, grouped into apps the way a person thinks of them (all of Chrome's helpers are "Google Chrome").
public sealed class ProcessSampler
{
    readonly Dictionary<(int pid, long created), ulong> lastCPU = new();
    long lastWall;
    (ulong idle, ulong all) lastHost;
    /// The whole PC over the same moment as the last sample, for checking that the apps add up to it.
    public double Whole { get; private set; }
    readonly Dictionary<string, string> names = new(StringComparer.OrdinalIgnoreCase);
    readonly Dictionary<(int, long), string> paths = new();
    readonly Dictionary<string, string> mains = new(StringComparer.OrdinalIgnoreCase);
    readonly double cores = Math.Max(Environment.ProcessorCount, 1);

    public List<AppUsage> Sample() => Platform.Win ? SampleWindows() : SamplePortable();

    unsafe List<AppUsage> SampleWindows()
    {
        var size = 1 << 20;
        IntPtr buf;
        while (true)
        {
            buf = Marshal.AllocHGlobal(size);
            var st = NtQuerySystemInformation(5, buf, size, out var need);
            if (st == 0) break;
            Marshal.FreeHGlobal(buf);
            if (st != unchecked((int)0xC0000004)) return new();   // STATUS_INFO_LENGTH_MISMATCH: grow and retry
            size = Math.Max(need + 65536, size * 2);
        }
        var groups = new Dictionary<string, AppUsage>();
        var found = new List<(int pid, int parent, long created, string name, string path, uint session, double cpu, ulong mem)>();
        var now = Stopwatch.GetTimestamp();
        var wall = lastWall > 0 ? (double)(now - lastWall) / Stopwatch.Frequency * 1e7 : 0;     // in 100 ns units
        var seen = new HashSet<(int, long)>();
        GetSystemTimes(out var hIdle, out var hKernel, out var hUser);
        (ulong idle, ulong all) host = (hIdle.Value, hKernel.Value + hUser.Value);      // kernel time includes idle
        ulong compressed = 0;
        try
        {
            var p = (byte*)buf;
            while (true)
            {
                var next = *(uint*)p;
                var created = *(long*)(p + 32);
                var user = *(long*)(p + 40);
                var kernel = *(long*)(p + 48);
                var nameLen = *(ushort*)(p + 56);
                var namePtr = *(IntPtr*)(p + 64);
                var pid = (int)*(IntPtr*)(p + 80);
                var parent = (int)*(IntPtr*)(p + 88);
                var session = *(uint*)(p + 100);
                var privateWS = (ulong)*(long*)(p + 8);
                var ws = (ulong)*(UIntPtr*)(p + 144);
                var name = namePtr == IntPtr.Zero ? (pid == 0 ? "System Idle Process" : "System") : new string((char*)namePtr, 0, nameLen / 2);
                if (pid != 0)
                {
                    var key = (pid, created);
                    seen.Add(key);
                    var cpuT = (ulong)(user + kernel);
                    double cpu = 0;
                    if (wall > 0 && lastCPU.TryGetValue(key, out var prev) && cpuT >= prev) cpu = (cpuT - prev) / wall * 100 / cores;
                    lastCPU[key] = cpuT;
                    if (name == "Memory Compression") compressed = ws;
                    if (!paths.TryGetValue(key, out var path)) paths[key] = path = ImagePath(pid) ?? "";
                    var mem = privateWS > 0 ? privateWS : ws;
                    found.Add((pid, parent, created, name, path, session, cpu, mem));
                }
                if (next == 0) break;
                p += next;
            }
        }
        finally { Marshal.FreeHGlobal(buf); }
        var byPid = new Dictionary<int, (int parent, long created, string name, string path, uint session)>();
        foreach (var f in found) byPid[f.pid] = (f.parent, f.created, f.name, f.path, f.session);
        foreach (var f in found)
        {
            var g = Group(f.path, f.name, f.session);
            // A web page inside an app, and the console behind a program, count as that app's: up to whoever started it.
            // (A parent has to be older than its child: Windows gives a finished program's number to a new one.)
            if (IsHelper(f.name))
            {
                var (up, born) = (f.parent, f.created);
                for (var i = 0; i < 8 && byPid.TryGetValue(up, out var q) && q.created <= born; i++)
                {
                    if (!IsHelper(q.name)) { var o = Group(q.path, q.name, q.session); if (o.key != "windows") g = o; break; }
                    (up, born) = (q.parent, q.created);
                }
            }
            if (!groups.TryGetValue(g.key, out var app))
                groups[g.key] = app = new AppUsage { Id = g.key, Name = g.display, ExePath = g.exe, Service = g.key != "windows" && g.key != Monitor.VmId };
            if (f.session != 0) app.Service = false;
            app.Cpu += f.cpu;
            app.Memory += f.mem;
            app.Processes.Add(new ProcUsage { Pid = f.pid, Name = f.name, Cpu = f.cpu, Memory = f.mem, Path = f.path });
        }
        foreach (var k in lastCPU.Keys.Where(k => !seen.Contains(k)).ToList()) { lastCPU.Remove(k); paths.Remove(k); }
        lastWall = now;
        Compression.Bytes = compressed;
        // What's left between the programs and the whole PC: hardware interrupts, and programs that came and went between
        // two readings. Without it the list never quite adds up to the number at the top.
        if (wall > 0 && host.all > lastHost.all && host.idle >= lastHost.idle)
        {
            var all = (double)(host.all - lastHost.all);
            Whole = Math.Clamp(100 * (all - (host.idle - lastHost.idle)) / all, 0, 100);
            var rest = Whole - groups.Values.Sum(a => a.Cpu);
            if (rest > 0 && groups.TryGetValue("windows", out var win))
            {
                win.Cpu += rest;
                win.Processes.Add(new ProcUsage { Pid = 0, Name = "Interrupts and short jobs", Cpu = rest });
            }
        }
        lastHost = host;
        foreach (var a in groups.Values) a.Processes.Sort((x, y) => y.Cpu != x.Cpu ? y.Cpu.CompareTo(x.Cpu) : y.Memory.CompareTo(x.Memory));
        return groups.Values.ToList();
    }

    [StructLayout(LayoutKind.Sequential)]
    struct FILETIME64 { public uint Low, High; public readonly ulong Value => ((ulong)High << 32) | Low; }
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out FILETIME64 idle, out FILETIME64 kernel, out FILETIME64 user);

    static readonly string WinDir = Environment.GetFolderPath(Environment.SpecialFolder.Windows);

    (string key, string display, string? exe) Group(string path, string name, uint session)
    {
        // The Linux virtual machine behind WSL and Docker Desktop. Windows hides its path, so it used to vanish into
        // "Windows", yet it often holds more memory than any app.
        var low = name.ToLowerInvariant();
        if (low.StartsWith("vmmem")) return (Monitor.VmId, "WSL and Docker (Linux virtual machine)", null);
        // Windows itself: the kernel, anything living in C:\Windows, and Windows' own antivirus. A service from anyone else
        // (Tailscale, Docker, NVIDIA, a media server) is listed under its own name: they used to vanish into "Windows".
        if (path.Length == 0 || path.StartsWith(WinDir + "\\", StringComparison.OrdinalIgnoreCase) || path.Contains("\\Windows Defender", StringComparison.OrdinalIgnoreCase))
        {
            // except apps people open themselves that happen to live there
            var n = Path.GetFileNameWithoutExtension(name).ToLowerInvariant();
            if (session != 0 && UserFacingSystemApps.Contains(n)) return ("exe:" + path.ToLowerInvariant(), Display(path, name), path);
            return ("windows", "Windows", null);
        }
        // group an app's helpers under the app: C:\Program Files\Google\Chrome\Application\chrome.exe, its crashpad, etc.
        var dir = AppRoot(path);
        var key = "app:" + dir.ToLowerInvariant();
        if (!mains.TryGetValue(key, out var main)) mains[key] = main = MainExe(dir, path);
        if (!names.TryGetValue(key, out var display)) names[key] = display = Display(main, name);
        // Windows parts that live outside C:\Windows (Program Files\WindowsApps, Windows Defender, ...) and only call
        // themselves "Microsoft® Windows® Operating System": they're Windows too, not a second Windows row
        if (IsWindowsItself(display)) return ("windows", "Windows", null);
        return (key, display, main);
    }

    internal static bool IsWindowsItself(string display)
    {
        var d = display.Replace("®", "").Replace("(R)", "").Trim();
        return d.Equals("Microsoft Windows Operating System", StringComparison.OrdinalIgnoreCase)
            || d.Equals("Windows Operating System", StringComparison.OrdinalIgnoreCase);
    }

    static readonly HashSet<string> UserFacingSystemApps = new() { "notepad", "mspaint", "explorer", "taskmgr", "calc", "cmd", "regedit", "mmc", "snippingtool", "powershell", "powershell_ise", "wscript", "cscript", "mshta", "ftp", "ssh" };

    /// Never an app of its own: part of whichever program started it.
    internal static bool IsHelper(string name) => name.Equals("msedgewebview2.exe", StringComparison.OrdinalIgnoreCase) || name.Equals("conhost.exe", StringComparison.OrdinalIgnoreCase) || name.Equals("OpenConsole.exe", StringComparison.OrdinalIgnoreCase);

    /// The folder that holds the whole app: one level under Program Files / AppData\Local\Programs, else the exe's folder.
    static string AppRoot(string path)
    {
        var dir = Path.GetDirectoryName(path) ?? path;
        var roots = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs"),
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
        };
        foreach (var r in roots.Where(r => r.Length > 0))
        {
            if (!dir.StartsWith(r + "\\", StringComparison.OrdinalIgnoreCase)) continue;
            var rest = dir[(r.Length + 1)..].Split('\\');
            // Vendor\Product for big vendors (Google\Chrome, Microsoft\Edge), else just the first folder
            var depth = rest.Length > 1 && new[] { "google", "microsoft", "mozilla", "adobe", "jetbrains", "nvidia corporation", "amd" }.Contains(rest[0].ToLowerInvariant()) ? 2 : 1;
            return Path.Combine(r, string.Join('\\', rest.Take(depth)));
        }
        return dir;
    }

    static string MainExe(string root, string fallback)
    {
        try
        {
            var folder = Path.GetFileName(root).ToLowerInvariant();
            // the app's folder and one level down: enough to find Chrome\Application\chrome.exe, cheap enough to do once
            var files = Directory.EnumerateFiles(root, "*.exe").Concat(Directory.EnumerateDirectories(root).Take(30).SelectMany(d =>
            {
                try { return Directory.EnumerateFiles(d, "*.exe").Take(30); } catch { return Enumerable.Empty<string>(); }
            }));
            foreach (var f in files.Take(200))
            {
                var n = Path.GetFileNameWithoutExtension(f).ToLowerInvariant();
                if (n == folder || folder.StartsWith(n) || n.StartsWith(folder)) return f;
            }
        }
        catch { }
        return fallback;
    }

    string Display(string exe, string name)
    {
        if (names.TryGetValue(exe, out var d)) return d;
        string? n = null;
        try
        {
            var v = FileVersionInfo.GetVersionInfo(exe);
            n = !string.IsNullOrWhiteSpace(v.FileDescription) && v.FileDescription.Length < 50 ? v.FileDescription : v.ProductName;
        }
        catch { }
        if (string.IsNullOrWhiteSpace(n)) n = Path.GetFileNameWithoutExtension(name);
        n = n!.Replace("®", "").Replace("™", "").Replace("(R)", "").Replace("(TM)", "").Trim();
        names[exe] = n;
        return n;
    }

    static string? ImagePath(int pid)
    {
        var h = OpenProcess(0x1000, false, pid);       // PROCESS_QUERY_LIMITED_INFORMATION
        if (h == IntPtr.Zero) return null;
        try
        {
            var sb = new System.Text.StringBuilder(1024);
            var len = sb.Capacity;
            return QueryFullProcessImageName(h, 0, sb, ref len) ? sb.ToString() : null;
        }
        finally { CloseHandle(h); }
    }

    List<AppUsage> SamplePortable()
    {
        var groups = new Dictionary<string, AppUsage>();
        foreach (var p in Process.GetProcesses())
        {
            try
            {
                var key = "proc:" + p.ProcessName;
                if (!groups.TryGetValue(key, out var a)) groups[key] = a = new AppUsage { Id = key, Name = p.ProcessName };
                var mem = (ulong)p.WorkingSet64;
                a.Memory += mem;
                a.Processes.Add(new ProcUsage { Pid = p.Id, Name = p.ProcessName, Memory = mem });
            }
            catch { }
        }
        return groups.Values.ToList();
    }

    [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int cls, IntPtr buf, int len, out int need);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, int flags, System.Text.StringBuilder sb, ref int size);
}
