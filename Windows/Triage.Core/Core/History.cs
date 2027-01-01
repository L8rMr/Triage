using System.Runtime.InteropServices;
using System.Text;

namespace Triage;

public sealed record HealthSample(double T, double Bpm, double Cpu, double Mem, int Health, string? Top);

/// A reading about once a minute, kept two weeks: the Health History chart and Home's "last 24 hours".
public sealed class HealthLog
{
    public static readonly HealthLog Shared = new();
    readonly object gate = new();
    List<HealthSample> samples;

    HealthLog() { samples = Store.Load<List<HealthSample>>("health-log.json") ?? new(); }

    public List<HealthSample> Samples { get { lock (gate) return samples.ToList(); } }

    public void Add(HealthSample s)
    {
        lock (gate)
        {
            samples.Add(s);
            var cutoff = Time.Now - 14 * 86_400;
            samples.RemoveAll(x => x.T < cutoff);
            Store.Save("health-log.json", samples);
        }
    }
}

public sealed class AppDay
{
    public string Day { get; set; } = "";
    public Dictionary<string, double> Seconds { get; set; } = new();
    public Dictionary<string, string> Names { get; set; } = new();
    /// The same seconds by hour of the day, so "the last 24 hours" can span midnight (days from before this have none).
    public Dictionary<int, Dictionary<string, double>> Hours { get; set; } = new();
    /// Which ten-minute stretches of the day someone was using the PC (0 to 143).
    public List<int> Tens { get; set; } = new();
}

public sealed record AppSpan(string Id, string Name, double Secs);

/// Screen time per app: whichever app has the foreground window, counted while the person is actually there.
public sealed class AppTime
{
    public static readonly AppTime Shared = new();
    readonly object gate = new();
    List<AppDay> days;
    Timer? timer;
    DateTime lastSave = DateTime.MinValue;

    AppTime() { days = Store.Load<List<AppDay>>("app-time.json") ?? new(); }

    public void Start()
    {
        if (timer != null || !Platform.Win) return;
        timer = new Timer(_ => Sample(), null, 2000, 2000);
    }

    static string Key(DateTime d) => d.ToString("yyyy-MM-dd");

    /// Every day it still has, for Your Stats.
    public List<(string day, double secs)> Days { get { lock (gate) return days.Select(d => (d.Day, d.Seconds.Values.Sum())).ToList(); } }

    public AppDay? Today { get { lock (gate) return days.FirstOrDefault(d => d.Day == Key(DateTime.Now)); } }

    /// The last seven days (Mon … Today), seconds per day.
    public List<(string label, double secs)> Week
    {
        get
        {
            lock (gate)
            {
                var r = new List<(string, double)>();
                for (var i = 6; i >= 0; i--)
                {
                    var d = DateTime.Now.Date.AddDays(-i);
                    var day = days.FirstOrDefault(x => x.Day == Key(d));
                    r.Add((i == 0 ? "Today" : d.ToString("ddd"), day?.Seconds.Values.Sum() ?? 0));
                }
                return r;
            }
        }
    }

    /// The last 24 hours up to `now`: seconds in all, the apps used most, and when the PC was in use (as parts of the 24 hours, 0 to 1).
    public (double total, List<AppSpan> top, List<(double from, double to)> used) Last24(DateTime now, int n)
    {
        lock (gate)
        {
            var sum = new Dictionary<string, double>(); var names = new Dictionary<string, string>(); var used = new List<(double, double)>();
            var start = now.AddHours(-24);
            foreach (var back in new[] { 1, 0 })
            {
                var d = days.FirstOrDefault(x => x.Day == Key(now.AddDays(-back)));
                if (d == null) continue;
                foreach (var (h, apps) in d.Hours.Where(h => back == 0 || h.Key > now.Hour))
                    foreach (var (id, s) in apps) { sum[id] = sum.GetValueOrDefault(id) + s; names[id] = d.Names.GetValueOrDefault(id, id); }
                if (back == 0 && d.Hours.Count == 0) foreach (var (id, s) in d.Seconds) { sum[id] = s; names[id] = d.Names.GetValueOrDefault(id, id); }
                foreach (var t in d.Tens.OrderBy(t => t))
                {
                    var from = (now.Date.AddDays(-back).AddMinutes(t * 10) - start).TotalHours / 24; var to = from + 1 / 144.0;
                    if (to <= 0) continue;
                    from = Math.Max(0, from); to = Math.Min(1, to);
                    if (used.Count > 0 && from - used[^1].Item2 < 0.002) used[^1] = (used[^1].Item1, to); else used.Add((from, to));
                }
            }
            return (sum.Values.Sum(), sum.OrderByDescending(k => k.Value).Take(n).Select(k => new AppSpan(k.Key, names[k.Key], k.Value)).ToList(), used);
        }
    }

    public List<AppSpan> Top(AppDay? day, int n)
    {
        if (day == null) return new();
        lock (gate)
            return day.Seconds.OrderByDescending(k => k.Value).Take(n)
                .Select(k => new AppSpan(k.Key, day.Names.GetValueOrDefault(k.Key, k.Key), k.Value)).ToList();
    }

    void Sample()
    {
        try
        {
            if (IdleSeconds() > 120) return;          // nobody's there
            var h = GetForegroundWindow();
            if (h == IntPtr.Zero) return;
            GetWindowThreadProcessId(h, out var pid);
            if (pid == 0) return;
            string id, name;
            try
            {
                using var p = System.Diagnostics.Process.GetProcessById((int)pid);
                var path = p.MainModule?.FileName ?? p.ProcessName;
                id = path.ToLowerInvariant();
                name = Name(path, p.ProcessName);
            }
            catch { return; }
            if (name.Equals("explorer", StringComparison.OrdinalIgnoreCase) || name == "Windows Explorer") name = "File Explorer";
            lock (gate)
            {
                var k = Key(DateTime.Now);
                var day = days.FirstOrDefault(d => d.Day == k);
                if (day == null) { day = new AppDay { Day = k }; days.Add(day); days.RemoveAll(d => d.Day.CompareTo(Key(DateTime.Now.AddDays(-30))) < 0); }
                day.Seconds[id] = day.Seconds.GetValueOrDefault(id) + 2;
                day.Names[id] = name;
                var t = DateTime.Now;
                if (!day.Hours.TryGetValue(t.Hour, out var hour)) day.Hours[t.Hour] = hour = new();
                hour[id] = hour.GetValueOrDefault(id) + 2;
                var ten = t.Hour * 6 + t.Minute / 10;
                if (!day.Tens.Contains(ten)) day.Tens.Add(ten);
                if ((DateTime.Now - lastSave).TotalSeconds > 60) { Store.Save("app-time.json", days); lastSave = DateTime.Now; }
            }
        }
        catch { }
    }

    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, string> names = new();

    static string Name(string path, string fallback)
    {
        if (names.TryGetValue(path, out var n)) return n;
        try
        {
            var v = System.Diagnostics.FileVersionInfo.GetVersionInfo(path);
            n = !string.IsNullOrWhiteSpace(v.FileDescription) && v.FileDescription.Length < 50 ? v.FileDescription : v.ProductName;
        }
        catch { }
        if (string.IsNullOrWhiteSpace(n)) n = fallback;
        return names[path] = n!.Trim();
    }

    static double IdleSeconds()
    {
        var li = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        return GetLastInputInfo(ref li) ? (Environment.TickCount - (int)li.dwTime) / 1000.0 : 0;
    }

    [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO li);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
}

/// The PC's own system processes: never ranked as an "app".
public static class WinFacts
{
    static readonly HashSet<string> system = new(StringComparer.OrdinalIgnoreCase)
    {
        "windows", "system", "registry", "svchost", "csrss", "wininit", "winlogon", "services", "lsass", "smss", "dwm", "fontdrvhost",
        "searchindexer", "searchhost", "msmpeng", "memory compression", "spoolsv", "audiodg", "wudfhost", "runtimebroker", "sihost",
        "ctfmon", "taskhostw", "dllhost", "conhost", "wmiprvse", "searchprotocolhost", "searchfilterhost", "startmenuexperiencehost",
        "shellexperiencehost", "textinputhost", "lockapp", "securityhealthservice", "msedgewebview2", "system idle process", "secure system",
    };

    public static bool IsSystem(string name) => system.Contains(name) || system.Contains(Path.GetFileNameWithoutExtension(name));
}
