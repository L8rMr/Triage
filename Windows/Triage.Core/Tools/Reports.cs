using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using Microsoft.Win32;
using Triage.Remote;

namespace Triage;

// Tools that are a report: GPU, fans, and sensors; the camera and mic; crashes; and browsers. Each is a headline, then
// sections of rows, some with a button. The PC draws it (Pages/ReportPage.cs) and the phones draw the very same rows
// from the wire (toolReport), so a new one needs nothing new on the phone. Mac: Sources/Triage/Reports.swift.

public sealed record RAct(string Id, string Label, string Ask, bool Danger = false);
/// A choice on a row: "Over 90%". Picking an option runs it like a button.
public sealed record RChoice(string Id, string Label);
public sealed record RPick(string Label, string Value, List<RChoice> Options);
/// On: draws a switch, and flipping it runs Flip.
public sealed record RRow(string Id, string Title, string Sub = "", string Value = "", double? Bar = null, string Tone = "plain", RAct? Act = null, bool? On = null, string Flip = "", List<RPick>? Picks = null);
public sealed record RSection(string Title, List<RRow> Rows, string Note = "");

public sealed class Report
{
    public string Headline = "", Tone = "ok";      // ok, warn, bad
    public double Live;                            // seconds between readings; 0: only when asked
    public List<RSection> Sections = new();

    public D Wire() => new()
    {
        ["headline"] = Headline, ["tone"] = Tone, ["live"] = Live,
        ["sections"] = Sections.Select(s => new D
        {
            ["title"] = s.Title, ["note"] = s.Note,
            ["rows"] = s.Rows.Take(200).Select(r =>
            {
                var d = new D { ["id"] = r.Id, ["title"] = r.Title, ["sub"] = r.Sub, ["value"] = r.Value, ["tone"] = r.Tone };
                if (r.Bar is double b && double.IsFinite(b)) d["bar"] = Math.Clamp(b, 0, 1);
                if (r.Act is { } a) d["act"] = new D { ["id"] = a.Id, ["label"] = a.Label, ["ask"] = a.Ask, ["danger"] = a.Danger };
                if (r.On is bool on) { d["on"] = on; d["flip"] = r.Flip; }
                if (r.Picks is { Count: > 0 } picks) d["picks"] = picks.Select(p => new D { ["label"] = p.Label, ["value"] = p.Value, ["options"] = p.Options.Select(o => new D { ["id"] = o.Id, ["label"] = o.Label }).ToList() }).ToList();
                return d;
            }).ToList(),
        }).ToList(),
    };
}

public static class Reports
{
    public static readonly string[] Ids = { "sensors", "privacy", "crashes", "browsers", "game", "alerts", "exposure" };
    static readonly Dictionary<string, object> gates = Ids.ToDictionary(i => i, _ => new object());
    /// For the pictures in the build: made-up rows, nothing from the machine it runs on.
    public static Func<string, Report?>? Sample;

    public static Report Build(string id)
    {
        if (!gates.TryGetValue(id, out var gate)) throw new RemoteError("This PC doesn't have that tool yet. Update Triage on it.");
        if (Sample?.Invoke(id) is { } s) return s;
        lock (gate)      // the page and a phone can ask at once
            return id switch { "sensors" => Sensors.Report(), "privacy" => CameraMic.Report(), "crashes" => Crashes.Report(), "game" => GameStats.Shared.Report(), "alerts" => Watch.Shared.Report(), "exposure" => Triage.Exposure.ExposureReport.Make(), _ => Browsers.Report() };
    }

    /// Runs a row's button. The id is matched against what's really there: it never names a path to touch.
    public static string Act(string tool, string id)
    {
        if (tool == "game") return GameStats.Act(id);
        if (tool == "alerts") return Watch.Shared.Act(id);
        if (tool == "exposure") return Triage.Exposure.ExposureReport.Act(id);
        if (tool != "browsers") throw new RemoteError("That isn't something Triage can do");
        lock (gates["browsers"]) return Browsers.Act(id);
    }

    internal static string Day(DateTime t) => t.ToString("MMM d, h:mm tt", System.Globalization.CultureInfo.GetCultureInfo("en-US"));
    internal static string Lasted(double s) => s < 10 ? "a moment" : s < 90 ? $"{s:0} s" : s < 5400 ? $"{s / 60:0} min" : $"{s / 3600:0.#} h";
    internal static string S(int n) => n == 1 ? "" : "s";
}

// MARK: - GPU, fans, and sensors

/// Windows' own counters for the graphics chip and each app's share of it, plus NVIDIA's library for its temperature and
/// fan. Windows has no safe way to read the case and processor fans: that takes a driver, which Triage won't install.
public static class Sensors
{
    public sealed record Gpu(string Name, string Driver, double Total);

    public sealed record Quick(double? Load, double? Memory, double Total, int? Temp, int? Fan);
    /// Just the numbers, without which app: cheap enough for once a second over a game.
    public static Quick ReadQuick()
    {
        if (!Platform.Win) return new(null, null, 0, null, null);
        lock (one)
        {
            var (load, _, mem, _) = Counters.Read(apps: false);
            var nv = Nvml.Read(); var c = Cards();
            var best = nv.OrderByDescending(x => x.Total).FirstOrDefault();
            return new(load, mem, best?.Total ?? (c.Count > 0 ? c.Max(x => x.Total) : 0), best?.Temp, best?.Fan);
        }
    }
    static readonly object one = new();      // the counters are shared by the page, the overlay, and phones

    public static Report Report() { lock (one) return Make(); }

    /// For the heat alert: 3 very hot, 2 hot, 0 fine, null when this PC doesn't share a temperature.
    public static double? Hottest()
    {
        if (!Platform.Win) return null;
        lock (one)
        {
            Counters.Read(apps: false);
            var l = Nvml.Read().Where(x => x.Temp != null).Select(x => x.Temp >= 92 ? 3.0 : x.Temp >= 82 ? 2 : 0).ToList();
            if (Counters.Zone() is double z) l.Add(z >= 98 ? 3 : z >= 85 ? 2 : 0);
            return l.Count > 0 ? l.Max() : null;
        }
    }
    static double? degrees; static DateTime degreesAt; static int reading;
    /// The hottest temperature this PC shares, in °C, for the Heat line. Read on a worker at most every 10 seconds; null until
    /// the first reading, and for good on a PC that shares none.
    public static double? Degrees
    {
        get
        {
            if (Platform.Win && (DateTime.UtcNow - degreesAt).TotalSeconds > 10 && Interlocked.Exchange(ref reading, 1) == 0)
            {
                degreesAt = DateTime.UtcNow;
                Task.Run(() =>
                {
                    try { lock (one) { Counters.Read(apps: false); var l = Nvml.Read().Where(x => x.Temp != null).Select(x => (double)x.Temp!).ToList(); if (Counters.Zone() is double z) l.Add(z); degrees = l.Count > 0 ? l.Max() : null; } }
                    catch { }
                    finally { reading = 0; }
                });
            }
            return degrees;
        }
    }

    static Report Make()
    {
        var r = new Report { Live = 2 };
        if (!Platform.Win) { r.Headline = "Only on Windows"; return r; }
        var (load, apps, dedicated, shared) = Counters.Read();
        var cards = Cards();
        var nv = Nvml.Read();
        var rows = new List<RRow>();
        if (load is double l) rows.Add(new("load", "Usage", "The busiest part of the graphics chip", Fmt.Pct(l), l / 100, l > 90 ? "warn" : "plain"));
        var total = nv.Count > 0 ? nv.Max(x => x.Total) : cards.Count > 0 ? cards.Max(c => c.Total) : 0;
        if (dedicated is double m) rows.Add(new("mem", "Graphics memory", total > 0 ? $"of {Fmt.Mem(total)}" : "", Fmt.Mem(m), total > 0 ? m / total : null, total > 0 && m / total > 0.92 ? "warn" : "plain"));
        if (shared is double sh && sh > 50_000_000) rows.Add(new("shared", "Borrowed from RAM", "", Fmt.Mem(sh)));
        foreach (var a in apps.Take(6)) rows.Add(new("app" + a.name, a.name, "Graphics use", Fmt.Pct(a.share), a.share / 100));
        r.Sections.Add(new(cards.Count > 0 ? string.Join(" + ", cards.Select(c => c.Name).Distinct()) : "Graphics", rows, rows.Count == 0 ? "Windows didn't report any graphics activity." : cards.FirstOrDefault()?.Driver is { Length: > 0 } d ? $"Driver {d}" : ""));

        var fans = nv.Where(x => x.Fan != null).Select((x, i) => new RRow($"fan{i}", "Graphics fan", x.Name, x.Fan == 0 ? "Off" : $"{x.Fan}%", x.Fan / 100.0, x.Fan > 90 ? "warn" : "plain")).ToList();
        r.Sections.Add(new("Fans", fans, fans.Count > 0 ? "Read only. Case and processor fans need a special driver on Windows, so they aren't here." : "Windows doesn't share fan speeds without a special driver. NVIDIA cards are the exception."));

        var temps = nv.Where(x => x.Temp != null).Select((x, i) => (id: $"gpu{i}", name: "Graphics", sub: x.Name, c: (double)x.Temp!, warm: 82.0, hot: 92.0)).ToList();
        if (Counters.Zone() is double z) temps.Add(("zone", "Mainboard", "The sensor Windows uses to protect the PC", z, 85, 98));
        r.Sections.Add(new("Temperatures", temps.Select(t => new RRow(t.id, t.name, t.sub, $"{t.c:0} °C", t.c / 110, t.c >= t.hot ? "bad" : t.c >= t.warm ? "warn" : "plain")).ToList(),
            temps.Count > 0 ? "Drive temperatures are in Drive Health." : "This PC doesn't share its temperatures with Windows. Drive temperatures are in Drive Health."));

        var hot = temps.FirstOrDefault(t => t.c >= t.hot);
        if (hot.name != null) { r.Tone = "bad"; r.Headline = $"{hot.name} is running hot at {hot.c:0} °C"; }
        else if (load > 90) { r.Tone = "warn"; r.Headline = apps.Count > 0 ? $"The graphics chip is flat out, mostly for {apps[0].name}" : "The graphics chip is flat out"; }
        else r.Headline = temps.Count > 0 ? $"Running fine. {temps[0].name} is at {temps[0].c:0} °C" : "Running fine";
        return r;
    }

    [SupportedOSPlatform("windows")]
    static List<Gpu> ReadCards()
    {
        var list = new List<Gpu>();
        using var k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}");
        foreach (var n in k?.GetSubKeyNames() ?? Array.Empty<string>())
        {
            try
            {
                using var c = k!.OpenSubKey(n);
                if (c?.GetValue("DriverDesc") is not string name || name.Contains("Basic Display") || name.Contains("Remote Display")) continue;
                double total = c.GetValue("HardwareInformation.qwMemorySize") switch { long q => q, byte[] { Length: 8 } b => BitConverter.ToInt64(b), _ => 0 };
                list.Add(new(name, $"{c.GetValue("DriverVersion")} from {c.GetValue("DriverDate")}", total));
            }
            catch { }      // a key this account can't read: skip that card
        }
        return list;
    }
    static List<Gpu>? cards;
    static List<Gpu> Cards() => cards ??= OperatingSystem.IsWindows() ? ReadCards() : new();

    static class Counters
    {
        static IntPtr q, engines, memory, share, zone;
        static bool tried;
        const uint Double = 0x200, More = 0x800007D2;
        [StructLayout(LayoutKind.Sequential)] struct Item { public IntPtr Name; public uint Status; public double Value; }

        static void Open()
        {
            if (tried) return;
            tried = true;
            if (PdhOpenQuery(null, 0, out q) != 0) { q = 0; return; }
            if (PdhAddEnglishCounter(q, @"\GPU Engine(*)\Utilization Percentage", 0, out engines) != 0) engines = 0;
            if (PdhAddEnglishCounter(q, @"\GPU Adapter Memory(*)\Dedicated Usage", 0, out memory) != 0) memory = 0;
            if (PdhAddEnglishCounter(q, @"\GPU Adapter Memory(*)\Shared Usage", 0, out share) != 0) share = 0;
            if (PdhAddEnglishCounter(q, @"\Thermal Zone Information(*)\Temperature", 0, out zone) != 0) zone = 0;
            PdhCollectQueryData(q);
            Thread.Sleep(250);      // a rate needs two looks
        }

        static List<(string name, double v)> All(IntPtr c)
        {
            var r = new List<(string, double)>();
            if (c == 0) return r;
            uint size = 0, n = 0;
            if (PdhGetFormattedCounterArray(c, Double, ref size, ref n, 0) != More || size == 0) return r;
            var buf = Marshal.AllocHGlobal((int)size);
            try
            {
                if (PdhGetFormattedCounterArray(c, Double, ref size, ref n, buf) != 0) return r;
                var step = Marshal.SizeOf<Item>();
                for (var i = 0; i < n; i++)
                {
                    var x = Marshal.PtrToStructure<Item>(buf + i * step);
                    if (x.Status <= 1 && double.IsFinite(x.Value)) r.Add((Marshal.PtrToStringUni(x.Name) ?? "", x.Value));
                }
            }
            finally { Marshal.FreeHGlobal(buf); }
            return r;
        }

        public static (double? load, List<(string name, double share)> apps, double? dedicated, double? shared) Read(bool apps = true)
        {
            Open();
            if (q == 0) return (null, new(), null, null);
            PdhCollectQueryData(q);
            var e = All(engines).Where(x => x.v > 0).ToList();
            var (load, byPid) = Split(e);
            var list = !apps ? new() : byPid.GroupBy(x => Tcp.ProcessName(x.Key)).Select(g => (name: g.Key, share: Math.Min(100, g.Sum(x => x.Value)))).Where(x => x.share >= 0.5).OrderByDescending(x => x.share).ToList();
            var m = All(memory); var s = All(share);
            return (engines == 0 ? null : load, list, m.Count > 0 ? m.Max(x => x.v) : null, s.Count > 0 ? s.Max(x => x.v) : null);
        }

        public static double? Zone()
        {
            var z = All(zone).Select(x => x.v > 200 ? x.v - 273.15 : x.v).Where(c => c is > 15 and < 125).ToList();
            return z.Count > 0 ? z.Max() : null;
        }

        [DllImport("pdh.dll", CharSet = CharSet.Unicode, EntryPoint = "PdhOpenQueryW")] static extern uint PdhOpenQuery(string? src, IntPtr data, out IntPtr q);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode, EntryPoint = "PdhAddEnglishCounterW")] static extern uint PdhAddEnglishCounter(IntPtr q, string path, IntPtr data, out IntPtr c);
        [DllImport("pdh.dll")] static extern uint PdhCollectQueryData(IntPtr q);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode, EntryPoint = "PdhGetFormattedCounterArrayW")] static extern uint PdhGetFormattedCounterArray(IntPtr c, uint fmt, ref uint size, ref uint count, IntPtr buf);
    }

    /// "pid_1234_luid_0x0_0x1_phys_0_eng_3_engtype_3D": a chip has several engines (3D, video, copying). The chip is as busy
    /// as its busiest engine, the way Task Manager counts it, and so is each app.
    public static (double load, Dictionary<int, double> byPid) Split(IEnumerable<(string name, double v)> engines)
    {
        var chip = new Dictionary<string, double>();
        var app = new Dictionary<(int, string), double>();
        foreach (var (name, v) in engines)
        {
            var m = Regex.Match(name, @"^pid_(\d+)_(.+)$");
            if (!m.Success) continue;
            var pid = int.Parse(m.Groups[1].Value); var eng = m.Groups[2].Value;
            chip[eng] = chip.GetValueOrDefault(eng) + v;
            app[(pid, eng)] = app.GetValueOrDefault((pid, eng)) + v;
        }
        return (Math.Min(100, chip.Count > 0 ? chip.Values.Max() : 0), app.GroupBy(x => x.Key.Item1).ToDictionary(g => g.Key, g => g.Max(x => x.Value)));
    }

    /// NVIDIA's own library, which comes with its driver. Not there: no NVIDIA card, nothing to show.
    static class Nvml
    {
        public sealed record Card(string Name, int? Temp, int? Fan, double Total);
        static bool? up;
        [StructLayout(LayoutKind.Sequential)] struct Mem { public ulong Total, Free, Used; }

        public static List<Card> Read()
        {
            var r = new List<Card>();
            try
            {
                up ??= NativeLibrary.TryLoad(Path.Combine(Environment.SystemDirectory, "nvml.dll"), out _) && nvmlInit_v2() == 0;
                if (up != true || nvmlDeviceGetCount_v2(out var n) != 0) return r;
                for (uint i = 0; i < n; i++)
                {
                    if (nvmlDeviceGetHandleByIndex_v2(i, out var h) != 0) continue;
                    var name = new byte[96];
                    nvmlDeviceGetName(h, name, 96);
                    r.Add(new(System.Text.Encoding.ASCII.GetString(name).TrimEnd('\0'), nvmlDeviceGetTemperature(h, 0, out var t) == 0 ? (int)t : null,
                        nvmlDeviceGetFanSpeed(h, out var f) == 0 ? (int)f : null, nvmlDeviceGetMemoryInfo(h, out var m) == 0 ? m.Total : 0));
                }
            }
            catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException or BadImageFormatException) { up = false; }
            return r;
        }
        [DllImport("nvml.dll")] static extern int nvmlInit_v2();
        [DllImport("nvml.dll")] static extern int nvmlDeviceGetCount_v2(out uint n);
        [DllImport("nvml.dll")] static extern int nvmlDeviceGetHandleByIndex_v2(uint i, out IntPtr h);
        [DllImport("nvml.dll")] static extern int nvmlDeviceGetName(IntPtr h, byte[] name, uint len);
        [DllImport("nvml.dll")] static extern int nvmlDeviceGetTemperature(IntPtr h, int sensor, out uint t);
        [DllImport("nvml.dll")] static extern int nvmlDeviceGetFanSpeed(IntPtr h, out uint pct);
        [DllImport("nvml.dll")] static extern int nvmlDeviceGetMemoryInfo(IntPtr h, out Mem m);
    }
}

// MARK: - The camera and mic

/// Windows writes down, for each app, when it last turned the camera or mic on and off (Settings › Privacy shows the same).
/// Triage only reads it: never any sound or picture.
public static class CameraMic
{
    public sealed record Use(string Kind, string App, DateTime Start, DateTime? End);
    const string Root = @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\";

    [SupportedOSPlatform("windows")]
    static List<Use> ReadWin()
    {
        var r = new List<Use>();
        foreach (var (key, kind) in new[] { ("webcam", "camera"), ("microphone", "mic") })
        {
            using var k = Registry.CurrentUser.OpenSubKey(Root + key);
            if (k == null) continue;
            foreach (var n in k.GetSubKeyNames().Where(n => n != "NonPackaged")) Add(k, n, StoreName(n), kind);
            using var np = k.OpenSubKey("NonPackaged");
            foreach (var n in np?.GetSubKeyNames() ?? Array.Empty<string>()) Add(np!, n, ExeName(n), kind);
        }
        return r;

        void Add(RegistryKey k, string sub, string app, string kind)
        {
            using var a = k.OpenSubKey(sub);
            if (a?.GetValue("LastUsedTimeStart") is long s && s > 0 && When(s, a.GetValue("LastUsedTimeStop") as long? ?? 0) is { } w) r.Add(new(kind, app, w.start, w.end));
        }
    }

    /// Windows file times; a stop of 0 means it's still on.
    public static (DateTime start, DateTime? end)? When(long start, long stop)
    {
        try { return (DateTime.FromFileTime(start), stop == 0 ? (DateTime?)null : DateTime.FromFileTime(Math.Max(start, stop))); } catch { return null; }
    }
    /// "Microsoft.WindowsCamera_8wekyb3d8bbwe" → "Windows Camera"
    public static string StoreName(string n)
    {
        var s = n.Split('_')[0].Split('.').Last();
        return Regex.Replace(s, "(?<=[a-z])(?=[A-Z])", " ");
    }
    /// "C:#Program Files#Zoom#bin#Zoom.exe" → the name in the file, or "Zoom"
    public static string ExeName(string n)
    {
        var p = n.Replace('#', '\\');
        try { if (Platform.Win && File.Exists(p) && FileVersionInfo.GetVersionInfo(p).FileDescription is { Length: > 0 and < 50 } d) return d; } catch { }
        return p.Split('\\').Last() is var f && f.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? f[..^4] : f;
    }

    public static Report Report() => Make(OperatingSystem.IsWindows() ? ReadWin() : new());

    public static Report Make(List<Use> all)
    {
        var r = new Report { Live = 4 };
        var now = all.Where(u => u.End == null).OrderBy(u => u.App).ToList();
        r.Tone = now.Count > 0 ? "warn" : "ok";
        r.Headline = now.Count > 0 ? string.Join(". ", now.Select(u => $"{u.App} has the {u.Kind} on")) : "Nothing is using your camera or mic";
        static string Kind(Use u) => u.Kind == "camera" ? "Camera" : "Microphone";
        if (now.Count > 0) r.Sections.Add(new("On right now", now.Select(u => new RRow($"now{u.Kind}{u.App}", u.App, Kind(u), "since " + Reports.Day(u.Start), Tone: "warn")).ToList()));
        var past = all.Where(u => u.End != null).OrderByDescending(u => u.Start).Take(100).ToList();
        r.Sections.Add(new("Last time each app used it", past.Select((u, i) => new RRow($"p{i}", u.App, $"{Kind(u)} · {Reports.Day(u.Start)}", Reports.Lasted((u.End!.Value - u.Start).TotalSeconds))).ToList(),
            past.Count == 0 ? "No app has used the camera or mic yet." : "From Windows' own record. Turn an app's access off in Windows Settings › Privacy."));
        return r;
    }
}

// MARK: - Crash history

public static class Crashes
{
    public sealed record Crash(string App, DateTime When, string Kind, string Why, bool Bad = false);

    public static List<Crash> Read(int days = 60)
    {
        if (!Platform.Win) return new();
        var ms = (long)days * 86_400_000;
        string Q(string log, string who) => Platform.Run("wevtutil.exe", $"qe {log} /q:\"*[System[({who}) and TimeCreated[timediff(@SystemTime) <= {ms}]]]\" /f:xml /c:300 /rd:true", 12_000);
        var all = Parse(Q("Application", "(Provider[@Name='Application Error'] and EventID=1000) or (Provider[@Name='Application Hang'] and EventID=1002)"))
            .Concat(Parse(Q("System", "(Provider[@Name='Microsoft-Windows-Kernel-Power'] and EventID=41) or (Provider[@Name='Microsoft-Windows-WER-SystemErrorReporting'] and EventID=1001)"))).ToList();
        // a blue screen is written down twice, once as "Windows didn't shut down properly": keep the one that says why
        return all.Where(c => !(c.Kind == "Lost power or froze" && all.Any(o => o.Bad && o.Kind == "Blue screen" && Math.Abs((o.When - c.When).TotalMinutes) < 10)))
            .OrderByDescending(c => c.When).ToList();
    }

    /// Windows' event log as XML, one <Event> after another.
    public static List<Crash> Parse(string xml)
    {
        var r = new List<Crash>();
        XElement root;
        try { root = XElement.Parse("<all>" + Regex.Replace(xml, @"[\x00-\x08\x0B\x0C\x0E-\x1F]", "") + "</all>"); } catch { return r; }
        foreach (var e in root.Elements())
        {
            var ns = e.Name.Namespace; var sys = e.Element(ns + "System");
            if (sys == null || !DateTime.TryParse(sys.Element(ns + "TimeCreated")?.Attribute("SystemTime")?.Value, null, System.Globalization.DateTimeStyles.RoundtripKind, out var at)) continue;
            at = at.ToLocalTime();
            var id = sys.Element(ns + "EventID")?.Value;
            var data = e.Element(ns + "EventData")?.Elements(ns + "Data").ToList() ?? new();
            string D(int i, string name) => data.FirstOrDefault(x => x.Attribute("Name")?.Value == name)?.Value ?? (i < data.Count ? data[i].Value : "");
            static string App(string f) => f.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? f[..^4] : f.Length > 0 ? f : "An app";
            switch (id)
            {
                case "1000": r.Add(new(App(D(0, "AppName")), at, "Crashed", Why(D(6, "ExceptionCode"), D(3, "ModuleName")))); break;
                case "1002": r.Add(new(App(D(0, "AppName")), at, "Froze", "It stopped answering and was closed.")); break;
                case "41":
                    var code = D(0, "BugcheckCode");
                    r.Add(code is "" or "0" ? new("The whole PC", at, "Lost power or froze", "It went off without shutting down: a power cut, a held power button, overheating, or a freeze.", true)
                        : new("The whole PC", at, "Blue screen", Stop(long.TryParse(code, out var c) ? c : 0), true));
                    break;
                case "1001": r.Add(new("The whole PC", at, "Blue screen", Stop(System.Convert.ToInt64(Regex.Match(D(0, "param1"), "0x([0-9a-fA-F]+)") is { Success: true } m ? m.Groups[1].Value[..Math.Min(15, m.Groups[1].Value.Length)] : "0", 16)), true)); break;
            }
        }
        return r;
    }

    public static string Why(string code, string module)
    {
        var c = code.ToLowerInvariant().Replace("0x", "").TrimStart('0');
        var where = module.Length > 0 && !module.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) && !Regex.IsMatch(module, "^(ntdll|kernelbase|ucrtbase|combase|unknown)", RegexOptions.IgnoreCase) ? $" (in {module})" : "";
        return c switch
        {
            "c0000005" => $"It reached for memory that wasn't its own{where}: a bug in the app, or something plugged into it.",
            "c0000409" or "80000003" => $"It noticed something was wrong and stopped itself{where}.",
            "c0000374" => $"Its memory got corrupted{where}: a bug in the app, or something plugged into it.",
            "c00000fd" => "It got stuck in a loop and ran out of room.",
            "e0434352" => "It hit an error it didn't handle: a bug in the app.",
            "c0000135" or "c0000142" => "A piece it needs is missing. Reinstalling the app usually fixes it.",
            "c0000006" => "It couldn't read its own files. Check the drive in Drive Health.",
            _ => c.Length == 0 ? $"It stopped unexpectedly{where}." : $"It stopped unexpectedly{where}. Code {code}.",
        };
    }

    public static string Stop(long code) => code switch
    {
        0x116 or 0x117 or 0x119 => "The graphics driver stopped answering. Update it, and check the card isn't overheating.",
        0x124 => "The hardware reported a fault: often overheating, overclocking, or a failing part.",
        0x1A or 0x50 or 0x4E or 0x109 => "Something was wrong in memory: a bad driver, or RAM that's failing. Windows Memory Diagnostic can test it.",
        0xD1 or 0x0A or 0x3B or 0x7E or 0x1E or 0x139 => "A driver did something it shouldn't. Update drivers, starting with anything you added lately.",
        0x133 or 0x101 => "The processor got stuck waiting, usually on a drive or its driver.",
        0x7A or 0x77 or 0xF4 or 0x24 => "Windows couldn't read its drive. Check Drive Health and back up.",
        0xEF or 0x9F => "A part of Windows or a sleeping device didn't wake up properly.",
        0 => "Windows hit an error it couldn't recover from.",
        _ => $"Windows hit an error it couldn't recover from (code 0x{code:X}).",
    };

    public static Report Report() => Make(Read());

    public static Report Make(List<Crash> all)
    {
        var r = new Report();
        var pc = all.Where(c => c.Bad).ToList();
        var week = all.Count(c => c.When > DateTime.Now.AddDays(-7));
        r.Tone = pc.Count > 0 ? "bad" : week >= 3 ? "warn" : "ok";
        r.Headline = pc.Count > 0 ? $"The whole PC went down {(pc.Count == 1 ? "once" : $"{pc.Count} times")} in 60 days" : all.Count == 0 ? "No crashes in 60 days" : week == 0 ? "Nothing crashed this week" : $"{week} crash{(week == 1 ? "" : "es")} this week";
        var by = all.Where(c => !c.Bad).GroupBy(c => c.App).Where(g => g.Count() > 1).OrderByDescending(g => g.Count()).Take(5).ToList();
        if (by.Count > 0) r.Sections.Add(new("Crashes the most", by.Select(g => new RRow("top" + g.Key, g.Key, "", $"{g.Count()} times", (double)g.Count() / by[0].Count())).ToList(), "An update usually fixes an app that keeps crashing."));
        r.Sections.Add(new("Last 60 days", all.Take(150).Select((c, i) => new RRow($"c{i}", c.App, $"{c.Kind}. {c.Why}", Reports.Day(c.When), Tone: c.Bad ? "bad" : "plain")).ToList(),
            all.Count == 0 ? "Windows writes it down when an app or the PC crashes. There's nothing there." : "From Windows' own event log."));
        return r;
    }
}

// MARK: - Browsers

public static class Browsers
{
    public sealed record Browser(string Id, string Name, string Exe, string Data, string Cache, bool Firefox = false, bool Single = false);
    /// Tests point these somewhere else.
    public static string Local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), Roaming = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
    public static Func<string, bool> Running = exe => { var p = Process.GetProcessesByName(exe); foreach (var x in p) x.Dispose(); return p.Length > 0; };

    public static Browser[] All => new Browser[]
    {
        new("chrome", "Google Chrome", "chrome", Path.Combine(Local, "Google", "Chrome", "User Data"), ""),
        new("edge", "Microsoft Edge", "msedge", Path.Combine(Local, "Microsoft", "Edge", "User Data"), ""),
        new("brave", "Brave", "brave", Path.Combine(Local, "BraveSoftware", "Brave-Browser", "User Data"), ""),
        new("vivaldi", "Vivaldi", "vivaldi", Path.Combine(Local, "Vivaldi", "User Data"), ""),
        new("opera", "Opera", "opera", Path.Combine(Roaming, "Opera Software", "Opera Stable"), Path.Combine(Local, "Opera Software", "Opera Stable"), Single: true),
        new("firefox", "Firefox", "firefox", Path.Combine(Roaming, "Mozilla", "Firefox", "Profiles"), Path.Combine(Local, "Mozilla", "Firefox", "Profiles"), Firefox: true),
    };

    static IEnumerable<string> Dirs(string p) { try { return Directory.Exists(p) ? Directory.GetDirectories(p) : Array.Empty<string>(); } catch { return Array.Empty<string>(); } }
    static JsonObject? Read(string f) { try { return JsonNode.Parse(File.ReadAllText(f)) as JsonObject; } catch { return null; } }

    public static List<(string dir, string name)> Profiles(Browser b)
    {
        var dirs = b.Single && !Dirs(b.Data).Any(d => File.Exists(Path.Combine(d, "Preferences"))) ? new[] { b.Data } : Dirs(b.Data);
        if (b.Firefox) return dirs.Where(d => File.Exists(Path.Combine(d, "prefs.js"))).Select(d => (d, Path.GetFileName(d) is var n && n.Contains('.') ? n[(n.IndexOf('.') + 1)..] : Path.GetFileName(d))).ToList();
        return dirs.Where(d => File.Exists(Path.Combine(d, "Preferences")) && Path.GetFileName(d) is not ("System Profile" or "Guest Profile"))
            .Select(d => (d, Read(Path.Combine(d, "Preferences"))?["profile"]?["name"]?.ToString() ?? Path.GetFileName(d))).OrderBy(x => x.Item2).ToList();
    }

    /// Only ever folders that hold copies of web pages: never bookmarks, passwords, history, or open tabs.
    public static List<string> Caches(Browser b)
    {
        var c = new List<string>();
        if (b.Firefox) c.AddRange(Dirs(b.Cache).SelectMany(p => new[] { "cache2", "startupCache", "jumpListCache" }.Select(x => Path.Combine(p, x))));
        else
        {
            foreach (var p in Profiles(b).Select(p => p.dir).Concat(b.Cache.Length > 0 ? new[] { b.Cache } : Array.Empty<string>()))
                c.AddRange(new[] { "Cache", "Code Cache", "GPUCache", Path.Combine("Service Worker", "CacheStorage"), Path.Combine("Service Worker", "ScriptCache") }.Select(x => Path.Combine(p, x)));
            c.AddRange(new[] { "ShaderCache", "GrShaderCache", "GraphiteDawnCache" }.Select(x => Path.Combine(b.Data, x)));
        }
        return c.Where(Directory.Exists).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
    }

    public static List<string> Cookies(Browser b, string profile) =>
        (b.Firefox ? new[] { "cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm" } : new[] { Path.Combine("Network", "Cookies"), Path.Combine("Network", "Cookies-journal"), "Cookies", "Cookies-journal" })
            .Select(x => Path.Combine(profile, x)).Where(File.Exists).ToList();

    static long Size(string p)
    {
        try
        {
            if (File.Exists(p)) return new FileInfo(p).Length;
            return new DirectoryInfo(p).EnumerateFiles("*", new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint }).Sum(f => f.Length);
        }
        catch { return 0; }
    }

    public static List<(string name, bool reach)> Extensions(Browser b, string profile)
    {
        static IEnumerable<string> Strs(JsonNode? n) => (n as JsonArray)?.Where(x => x is JsonValue v && v.TryGetValue<string>(out _)).Select(x => x!.ToString()) ?? Array.Empty<string>();
        if (b.Firefox)
            return ((Read(Path.Combine(profile, "extensions.json"))?["addons"] as JsonArray) ?? new()).OfType<JsonObject>()
                .Where(a => a["type"]?.ToString() == "extension" && a["location"]?.ToString() == "app-profile")
                .Select(a => (a["defaultLocale"]?["name"]?.ToString() ?? a["id"]?.ToString() ?? "Extension", EverySite(Strs((a["userPermissions"] as JsonObject)?["origins"])))).ToList();
        var r = new List<(string, bool)>();
        foreach (var e in Dirs(Path.Combine(profile, "Extensions")))
        {
            var v = Dirs(e).OrderBy(d => Version.TryParse(Path.GetFileName(d).Split('_')[0], out var x) ? x : new Version(0, 0)).LastOrDefault();
            if (v == null || Read(Path.Combine(v, "manifest.json")) is not { } m || m["theme"] != null) continue;
            var n = m["name"]?.ToString() ?? Path.GetFileName(e);
            if (n.StartsWith("__MSG_") && n.EndsWith("__"))      // the name is in its translations
                n = Read(Path.Combine(v, "_locales", m["default_locale"]?.ToString() ?? "en", "messages.json"))?.FirstOrDefault(x => x.Key.Equals(n[6..^2], StringComparison.OrdinalIgnoreCase)).Value?["message"]?.ToString() ?? Path.GetFileName(e);
            var sites = Strs(m["host_permissions"]).Concat(Strs(m["permissions"])).Concat(((m["content_scripts"] as JsonArray) ?? new()).OfType<JsonObject>().SelectMany(c => Strs(c["matches"])));
            r.Add((n, EverySite(sites)));
        }
        return r.OrderBy(x => x.Item1, StringComparer.OrdinalIgnoreCase).ToList();
    }
    public static bool EverySite(IEnumerable<string> s) => s.Any(x => x is "<all_urls>" or "*://*/*" or "http://*/*" or "https://*/*");

    public static Report Report()
    {
        var r = new Report(); long total = 0; var nosy = 0;
        foreach (var b in All.Where(b => Directory.Exists(b.Data)))
        {
            var c = Caches(b).Sum(Size); total += c;
            var rows = new List<RRow> { new($"cache:{b.Id}", "Cache", "Saved copies of pages and pictures. Sites load a little slower the first time after clearing.", Fmt.Bytes(c),
                Act: c > 1_000_000 ? new($"cache:{b.Id}", "Clear", $"Clear {b.Name}'s cache? It frees {Fmt.Bytes(c)}. Bookmarks, passwords, and history stay.") : null) };
            var ps = Profiles(b);
            foreach (var (dir, name) in ps)
            {
                var who = ps.Count > 1 ? $" · {name}" : ""; var ck = Cookies(b, dir); var pid = $"{b.Id}:{Path.GetFileName(dir)}";
                if (ck.Count > 0) rows.Add(new($"cookies:{pid}", "Cookies" + who, "What keeps you signed in to sites.", Fmt.Bytes(ck.Sum(Size)),
                    Act: new($"cookies:{pid}", "Clear", $"Clear {b.Name}'s cookies{who}? You'll be signed out of every site there. They go to the Recycle Bin, so you can put them back.", true)));
                foreach (var (x, i) in Extensions(b, dir).Select((x, i) => (x, i)))
                {
                    if (x.reach) nosy++;
                    rows.Add(new($"ext{pid}{i}", x.name, $"Extension{who}" + (x.reach ? " · can read every site you visit" : ""), Tone: x.reach ? "warn" : "plain"));
                }
            }
            r.Sections.Add(new(b.Name, rows, (Running(b.Exe) ? $"Close {b.Name} before clearing. " : "") + $"Remove an extension from {b.Name}'s own Extensions page."));
        }
        r.Headline = r.Sections.Count == 0 ? "No browsers found" : $"{Fmt.Bytes(total)} of cache" + (nosy > 0 ? $". {nosy} extension{Reports.S(nosy)} can read every site" : "");
        r.Tone = total > 5_000_000_000 ? "warn" : "ok";
        return r;
    }

    public static string Act(string id)
    {
        var p = id.Split(':', 3);
        if (p.Length < 2 || p[0] is not ("cache" or "cookies") || All.FirstOrDefault(b => b.Id == p[1]) is not { } b) throw new RemoteError("That browser isn't here anymore");
        if (Running(b.Exe)) throw new RemoteError($"Close {b.Name} first, then try again." + (b.Id == "edge" ? " (It can keep running in the background: end it in Apps.)" : ""));
        if (p[0] == "cache")
        {
            long freed = 0; var stuck = 0;
            foreach (var d in Caches(b))
                foreach (var e in new DirectoryInfo(d).EnumerateFileSystemInfos())
                {
                    var n = Size(e.FullName);
                    // a shortcut to somewhere else goes, never what it points at
                    try { if (e is DirectoryInfo di) di.Delete(!di.Attributes.HasFlag(FileAttributes.ReparsePoint)); else e.Delete(); freed += n; } catch { stuck++; }
                }
            if (freed == 0 && stuck > 0) throw new RemoteError($"Windows says {b.Name}'s files are still in use. Close it, then try again.");
            if (freed > 0) Tally.Deleted(freed);
            return $"Freed {Fmt.Bytes(freed)}";
        }
        // the profile has to be one this browser really has: the phone can't point at another folder
        var dir = p.Length < 3 ? null : Profiles(b).Select(x => x.dir).FirstOrDefault(d => Path.GetFileName(d) == p[2]);
        if (dir == null) throw new RemoteError("That profile isn't here anymore");
        foreach (var f in Cookies(b, dir)) Platform.Recycle(f);
        return "Cookies moved to the Recycle Bin";
    }
}
