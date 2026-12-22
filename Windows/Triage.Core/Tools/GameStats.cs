using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace Triage;

/// How the overlay looks and where it sits. One for every game, plus a game's own once you change something for it.
public sealed record OverlayLayout
{
    /// In the order they're shown.
    public List<string> Stats { get; init; } = new() { "fps", "low1", "cpu", "gpu", "gputemp" };
    public string Spot { get; init; } = "tl";          // tl, tc, tr, bl, bc, br, or free
    public double X { get; init; } = 0.02;             // for free: how far across and down, 0 to 1
    public double Y { get; init; } = 0.02;
    public double Size { get; init; } = 14;
    public double Back { get; init; } = 0.6;           // how solid the background is
    public bool Stacked { get; init; }

    public static readonly (string Id, string Name)[] Spots = { ("tl", "Top left"), ("tc", "Top center"), ("tr", "Top right"), ("br", "Bottom right"), ("bc", "Bottom center"), ("bl", "Bottom left") };
    public static readonly (string Id, string Label, string Name)[] All =
    {
        ("fps", "FPS", "FPS"), ("low1", "1% LOW", "1% lows (the stutters)"), ("ms", "FRAME", "Frame time"), ("cpu", "CPU", "Processor"), ("gpu", "GPU", "Graphics"),
        ("vram", "VRAM", "Graphics memory"), ("ram", "RAM", "Memory"), ("gputemp", "GPU °C", "Graphics temperature"), ("fan", "FAN", "Graphics fan"), ("down", "DOWN", "Download"), ("up", "UP", "Upload"),
    };
    public static readonly (string Id, string Name, string[] Stats)[] Presets =
    {
        ("fps", "Just FPS", new[] { "fps" }), ("basic", "Basic", new[] { "fps", "low1", "cpu", "gpu", "gputemp" }), ("all", "Everything", All.Select(a => a.Id).ToArray()),
    };

    public OverlayLayout NextSpot()
    {
        var i = Array.FindIndex(Spots, s => s.Id == Spot);
        return this with { Spot = Spots[(i + 1) % Spots.Length].Id };
    }

    public OverlayLayout Toggle(string id, bool on)
    {
        var l = Stats.Where(s => s != id).ToList();
        if (on) l.Add(id);
        return this with { Stats = l };
    }
    public OverlayLayout Move(string id, int by)
    {
        var l = Stats.ToList(); var i = l.IndexOf(id);
        if (i < 0 || i + by < 0 || i + by >= l.Count) return this;
        l.RemoveAt(i); l.Insert(i + by, id);
        return this with { Stats = l };
    }

    /// Where the bar's corner goes on a screen, in the same units it's measured in. Always fully on the screen.
    public (double x, double y) Place(double left, double top, double width, double height, double w, double h, double margin)
    {
        var x = Spot switch { "free" => left + X * width, "tl" or "bl" => left + margin, "tc" or "bc" => left + (width - w) / 2, _ => left + width - w - margin };
        var y = Spot switch { "free" => top + Y * height, "bl" or "bc" or "br" => top + height - h - margin, _ => top + margin };
        return (Math.Clamp(x, left, Math.Max(left, left + width - w)), Math.Clamp(y, top, Math.Max(top, top + height - h)));
    }

    static string Key(string? game) => game == null ? "overlay.layout" : "overlay.layout." + game.ToLowerInvariant();
    static OverlayLayout? Saved(string? game)
    {
        try
        {
            var l = Store.Str(Key(game)) is { Length: > 0 } s ? JsonSerializer.Deserialize<OverlayLayout>(s) : null;
            // a stat from a newer Triage, or a damaged setting
            return l == null ? null : l with { Stats = (l.Stats ?? new()).Where(x => All.Any(a => a.Id == x)).Distinct().ToList(), Size = Math.Clamp(l.Size, 10, 32), Back = Math.Clamp(l.Back, 0, 1) };
        }
        catch { return null; }
    }
    public static bool HasOwn(string game) => Saved(game) != null;
    public static OverlayLayout For(string? game) => (game == null ? null : Saved(game)) ?? Saved(null) ?? new();
    public void Save(string? game) => Store.Set(Key(game), JsonSerializer.Serialize(this));
    public static void Forget(string game) => Store.Set(Key(game), (string?)null);

    /// Games the overlay has been on for, newest first.
    public static List<string> Games => (Store.Str("overlay.games") ?? "").Split('|', StringSplitOptions.RemoveEmptyEntries).ToList();
    public static void Played(string game)
    {
        if (game.Contains('|')) return;
        var l = Games; if (l.Count > 0 && l[0].Equals(game, StringComparison.OrdinalIgnoreCase)) return;
        l.RemoveAll(x => x.Equals(game, StringComparison.OrdinalIgnoreCase)); l.Insert(0, game);
        Store.Set("overlay.games", string.Join("|", l.Take(12)));
    }
}

/// One reading for the overlay and the phone's second screen. Its own quick counters: Triage's main ones slow down when its
/// window is closed, which is just when a game is running.
public sealed class GameStats
{
    public static readonly GameStats Shared = new();
    public sealed record Now(string? Game, int Pid, FrameStats.Reading? Frames, double Cpu, double RamUsed, double RamTotal, Sensors.Quick Gpu, double Down, double Up)
    {
        public (string text, string tone) Show(string id) => id switch
        {
            "fps" => Frames is { } f ? ($"{f.Fps:0}", f.Fps < 30 ? "bad" : f.Fps < 50 ? "warn" : "ok") : ("–", "plain"),
            "low1" => Frames is { } f ? ($"{f.Low1:0}", f.Low1 < 25 ? "warn" : "plain") : ("–", "plain"),
            "ms" => Frames is { } f ? ($"{f.FrameMs:0.0} ms", "plain") : ("–", "plain"),
            "cpu" => ($"{Cpu:0}%", Cpu > 95 ? "warn" : "plain"),
            "gpu" => Gpu.Load is double g ? ($"{g:0}%", "plain") : ("–", "plain"),
            "vram" => Gpu.Memory is double m ? (Gpu.Total > 0 ? $"{m / 1073741824:0.0}/{Gpu.Total / 1073741824:0} GB" : $"{m / 1073741824:0.0} GB", Gpu.Total > 0 && m / Gpu.Total > 0.95 ? "warn" : "plain") : ("–", "plain"),
            "ram" => ($"{RamUsed / 1073741824:0.0}/{RamTotal / 1073741824:0} GB", RamTotal > 0 && RamUsed / RamTotal > 0.93 ? "warn" : "plain"),
            "gputemp" => Gpu.Temp is int t ? ($"{t}°", t >= 90 ? "bad" : t >= 83 ? "warn" : "plain") : ("–", "plain"),
            "fan" => Gpu.Fan is int n ? ($"{n}%", "plain") : ("–", "plain"),
            "down" => (Rate(Down), "plain"),
            "up" => (Rate(Up), "plain"),
            _ => ("", "plain"),
        };
        static string Rate(double b) => b * 8 >= 1_000_000 ? $"{b * 8 / 1_000_000:0.0} Mb/s" : $"{b * 8 / 1000:0} kb/s";
    }

    readonly object gate = new();
    long idle, busy, netIn, netOut, netAt;
    double cpu, down, up;
    Sensors.Quick gpu = new(null, null, 0, null, null);
    long slowAt;
    DateTime wanted;
    Now? last;
    long lastAt;

    /// Safe to call from anywhere, as often as you like: the slower counters are read once a second at most.
    public Now Read()
    {
        lock (gate)
        {
            var t = Environment.TickCount64;
            if (last != null && t - lastAt < 400) return last;
            var pid = 0;
            if (Platform.Win) GetWindowThreadProcessId(GetForegroundWindow(), out pid);
            if (t - slowAt >= 950)
            {
                slowAt = t;
                if (Platform.Win && GetSystemTimes(out var i, out var k, out var u))
                {
                    var b = k + u;           // the kernel's time includes idling
                    if (busy > 0 && b > busy) cpu = Math.Clamp(100.0 * (b - busy - (i - idle)) / (b - busy), 0, 100);
                    (idle, busy) = (i, b);
                }
                var (rx, tx) = Net();
                if (netAt > 0 && rx >= netIn && tx >= netOut) { var s = (t - netAt) / 1000.0; down = (rx - netIn) / s; up = (tx - netOut) / s; }
                (netIn, netOut, netAt) = (rx, tx, t);
                gpu = Sensors.ReadQuick();
            }
            double used = 0, total = 0;
            if (Platform.Win)
            {
                var m = new Platform.MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<Platform.MEMORYSTATUSEX>() };
                if (Platform.GlobalMemoryStatusEx(ref m)) { total = m.ullTotalPhys; used = m.ullTotalPhys - m.ullAvailPhys; }
            }
            var f = pid > 0 && pid != Environment.ProcessId ? FrameWatch.Shared.Read(pid) : null;
            lastAt = t;
            return last = new(pid > 0 ? Name(pid) : null, pid, f, cpu, used, total, gpu, down, up);
        }
    }

    int namePid; string? name;
    string? Name(int pid)
    {
        if (pid == namePid) return name;
        namePid = pid;
        try { using var p = Process.GetProcessById(pid); name = p.ProcessName; } catch { name = null; }
        return name;
    }

    NetworkInterface[]? cards; long cardsAt;
    (long rx, long tx) Net()
    {
        try
        {
            if (cards == null || Environment.TickCount64 - cardsAt > 30_000)
            {
                cards = NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType is NetworkInterfaceType.Ethernet or NetworkInterfaceType.Wireless80211
                    && !n.Description.Contains("Virtual", StringComparison.OrdinalIgnoreCase)).ToArray();
                cardsAt = Environment.TickCount64;
            }
            long r = 0, s = 0;
            foreach (var c in cards) { var x = c.GetIPStatistics(); r += x.BytesReceived; s += x.BytesSent; }
            return (r, s);
        }
        catch { cards = null; return (0, 0); }
    }

    // MARK: The phone as a second screen

    /// Set by the app: shows or hides the bar on the PC, and says whether it's showing.
    public static Func<bool>? OverlayOn;
    public static Action<string>? Overlay;

    /// Listening for frames only while the overlay or a phone is looking.
    public void Want()
    {
        wanted = DateTime.UtcNow;
        if (FrameWatch.Shared.Running || !FrameWatch.Allowed() || !FrameWatch.Shared.Start()) return;
        Task.Run(async () =>
        {
            while ((DateTime.UtcNow - wanted).TotalSeconds < 12) await Task.Delay(3000);
            FrameWatch.Shared.Stop();
        });
    }

    public Report Report()
    {
        Want();
        var n = Read(); var on = OverlayOn?.Invoke() ?? false;
        var r = new Report { Live = 1 };
        r.Headline = n.Frames is { } f ? $"{n.Game}: {f.Fps:0} FPS" : FrameWatch.Allowed() ? "Waiting for a game. Bring it to the front on the PC" : "FPS needs a one-time setup on the PC: Tools › Game Overlay";
        r.Tone = n.Frames is { } g ? (g.Fps < 30 ? "bad" : g.Fps < 50 ? "warn" : "ok") : "plain";
        r.Sections.Add(new("Right now", OverlayLayout.All.Select(s =>
        {
            var (text, tone) = n.Show(s.Id);
            double? bar = s.Id switch { "cpu" => n.Cpu / 100, "gpu" => n.Gpu.Load / 100, "ram" => n.RamTotal > 0 ? n.RamUsed / n.RamTotal : null, "vram" => n.Gpu.Total > 0 ? n.Gpu.Memory / n.Gpu.Total : null, "gputemp" => n.Gpu.Temp / 110.0, "fan" => n.Gpu.Fan / 100.0, _ => null };
            return new RRow(s.Id, s.Name, "", text, bar, tone);
        }).Where(x => x.Value != "–" || x.Id is "fps" or "low1").ToList()));
        r.Sections.Add(new("On the PC's screen", new()
        {
            new("overlay", "Overlay", on ? "Showing over the game" : "Hidden", Act: new("overlay", on ? "Hide" : "Show", "")),
            new("spot", "Where it sits", "Each tap moves it to the next spot", Act: new("spot", "Move", "")),
        }));
        return r;
    }

    public static string Act(string id)
    {
        if (id is not ("overlay" or "spot") || Overlay == null) throw new RemoteError("That isn't something Triage can do");
        Overlay(id);
        return id == "spot" ? "Moved the overlay" : "Overlay switched";
    }

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
}
