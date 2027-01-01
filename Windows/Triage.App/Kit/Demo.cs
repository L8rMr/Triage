using System;
using System.Collections.Generic;
using System.Linq;
using Triage.Remote;

namespace Triage.App;

/// The sample story for the build's pictures (`--shots`): one computer, one morning, the same in every theme and on every platform.
/// Nothing here is used when a person runs Triage.
public static class Demo
{
    public static bool On;
    public static readonly DateTime Now = new(2026, 12, 25, 9, 41, 0);
    public const double Bpm = 78;
    const ulong G = 1073741824, M = 1048576;
    static string H => @"C:\Users\Alex";
    public static string Downloads => H + @"\Downloads";

    public static readonly SystemSnapshot Snap = new()
    {
        Cpu = 18, MemUsed = 23 * G, MemTotal = 36 * G, SwapUsed = 0, NetIn = 1_800_000, NetOut = 240_000, DiskFree = 268_000_000_000, DiskTotal = 994_000_000_000,
        Battery = new BatteryInfo { Percent = 82, OnAC = false, Cycles = 141, Health = 94 },
    };
    public static readonly HeartReading Heart = new()
    {
        Stress = 0.11,
        Factors = { new("cpu", "HR", "Processor", 0.18, "18%", "Visual Studio", "good"), new("mem", "BP", "Memory", 0.1, "64% used", "Visual Studio", "warn"), new("thermal", "TEMP", "Heat", 0, "Cool", null, "heat"), new("disk", "SpO₂", "Disk space", 0, "27% free", null, "cpu"), new("battery", "PWR", "Battery", 0, "82% on battery", null, "mem") },
    };

    static AppUsage A(string name, double cpu, double gb, int procs, double wobble) => new()
    {
        Id = name.ToLowerInvariant(), Name = name, Cpu = cpu, Memory = (ulong)(gb * G), History = Wave(cpu, wobble).ToArray(),
        Processes = Enumerable.Range(0, procs).Select(i => new ProcUsage { Pid = 900_000 + name.GetHashCode(StringComparison.Ordinal) % 5000 + i, Name = name.Replace(" ", ""), Cpu = cpu / procs, Memory = (ulong)(gb * G / procs) }).ToList(),
    };
    public static readonly List<AppUsage> Apps = new()
    {
        A("Visual Studio", 9, 4.2, 6, 2), A("Firefox", 4, 1.9, 14, 1), A("Photos", 2, 1.1, 2, 0.4), A("Slack", 1, 0.87, 8, 0.2), A("Spotify", 1, 0.4, 5, 0.2), A("Mail", 0.2, 0.37, 2, 0.05),
        A("Calendar", 0.1, 0.23, 1, 0.02), A("OneNote", 0.1, 0.16, 1, 0.02), A("Calculator", 0, 0.09, 1, 0), new() { Id = "windows", Name = "Windows", Cpu = 1.6, Memory = 9 * G, History = Wave(1.6, 0.4).ToArray(), Processes = { new() { Pid = 4, Name = "System" } } },
    };

    /// A steady line that wanders a little, the same every time.
    public static List<double> Wave(double middle, double by, int n = 60) => Enumerable.Range(0, n).Select(i => middle + by * (0.55 * Math.Sin(i / 6.3) + 0.3 * Math.Sin(i / 2.1 + 1) + 0.15 * Math.Sin(i * 1.7))).ToList();

    public static List<PlaceItem> Places() => new()
    {
        new("Alex", "place:" + H, "home", "", "", false), new("Desktop", $@"place:{H}\Desktop", "computer", "", "", false), new("Documents", $@"place:{H}\Documents", "document", "", "", false), new("Downloads", "place:" + Downloads, "download", "", "", false),
        new("Pictures", $@"place:{H}\Pictures", "picture", "", "", false), new("Music", $@"place:{H}\Music", "music", "", "", false), new("Videos", $@"place:{H}\Videos", "video", "", "", false),
        new("This PC", "place:::drives", "computer", "268 GB free", "This PC", false), new("Network", @"place:\\", "network", "", "Network", false), new("Recycle Bin", "place:::trash", "trash", "2.2 GB", "Network", false),
    };

    static Item F(string name, string kind, double size, DateTime when, bool dir = false) => new() { Path = $@"{Downloads}\{name}", Name = name, Kind = kind, Size = (long)size, Modified = when, Dir = dir };
    public static List<Item> Files(string dir) => dir.EndsWith("Downloads") ? new()
    {
        F("Taxes 2025", "Folder", 22e6, new(2026, 12, 2), true), F("Invoices 2026", "Folder", 14e6, new(2026, 12, 19), true),
        F("Movie night edit.mp4", "Video", 2.1e9, new(2026, 8, 2)), F("Screen recording.mp4", "Video", 1.32e9, new(2026, 12, 24, 15, 0, 0)), F("Map data 2025.zip", "Archive", 1.1e9, new(2026, 7, 14)), F("Client photos.zip", "Archive", 980e6, new(2026, 8, 14)),
        F("Printer setup.exe", "Program", 639.6e6, new(2026, 7, 8)), F("Podcast ep 12.wav", "Audio", 432e6, new(2026, 12, 24, 11, 0, 0)), F("Conference talk.mp4", "Video", 388e6, new(2026, 5, 20)), F("Slides draft.pptx", "Presentation", 50.3e6, new(2026, 12, 23)),
        F("Lease signed.pdf", "PDF document", 1.5e6, new(2026, 12, 25, 9, 12, 0)), F("Logo final.png", "Image", 820e3, new(2026, 12, 25, 8, 50, 0)), F("Budget 2027.xlsx", "Spreadsheet", 96e3, new(2026, 12, 24, 17, 0, 0)),
    } : new() { F("Desktop", "Folder", 0, new(2026, 12, 25), true), F("Documents", "Folder", 0, new(2026, 12, 24), true), F("Downloads", "Folder", 0, new(2026, 12, 25), true), F("Pictures", "Folder", 0, new(2026, 12, 20), true) };

    public static readonly List<RecentFile> Recent = new() { new(Downloads + @"\Lease signed.pdf", "Lease signed.pdf", "9:12 AM"), new(Downloads + @"\Logo final.png", "Logo final.png", "8:50 AM"), new(Downloads + @"\Budget 2027.xlsx", "Budget 2027.xlsx", "Yesterday"), new(Downloads + @"\Podcast ep 12.wav", "Podcast ep 12.wav", "Yesterday") };

    public static List<CleanTarget> Targets()
    {
        CleanTarget T(string id, string title, string detail, bool safe, double size, int n, params (string, double)[] parts) => new() { Id = id, Symbol = id switch { "backups" => "iphone", "downloads" => "arrow.down.circle", "appcache" => "square.stack.3d.up", _ => "trash" }, Title = title, Detail = detail, Safe = safe, Size = (long)size, Count = n, Parts = parts.Select(p => new CleanPart(Downloads + "\\" + p.Item1, p.Item1, (long)p.Item2)).ToList() };
        return new()
        {
            T("backups", "Old iPhone backups", "Backups from phones you no longer use. Look before you clear them.", false, 11.8e9, 2, ("Alex's iPhone 13", 7.1e9), ("Old iPhone", 4.7e9)),
            T("downloads", "Old downloads", "31 files in Downloads you haven't opened in 90 days.", false, 6.4e9, 31, ("Movie night edit.mp4", 2.1e9), ("Map data 2025.zip", 1.1e9), ("Client photos.zip", 980e6), ("Printer setup.exe", 639.6e6), ("Conference talk.mp4", 388e6)),
            T("appcache", "App caches", "Copies apps keep to open faster. They make new ones when they need them.", true, 3.1e9, 18, ("Slack", 1.4e9), ("Spotify", 1.1e9), ("Teams", 0.6e9)),
            T("trash", "Recycle Bin", "Things you already threw away.", false, 2.2e9, 57),
        };
    }

    public static readonly List<(Triage.Remote.ConnectorApp app, bool on)> ConnectorApps = new()
    {
        (new("claude-desktop", "Claude", Array.Empty<string>(), "json", "", "", ""), true), (new("claude", "Claude Code", Array.Empty<string>(), "claude", "", "", ""), true), (new("cursor", "Cursor", Array.Empty<string>(), "json", "", "", ""), false),
    };
    static Triage.Remote.ConnectorStore? connector;
    public static Triage.Remote.ConnectorStore Connector
    {
        get
        {
            if (connector is { } c) return c;
            c = new(_ => null, (_, _) => { }, null); c.Turn(true); c.TurnScripts(true); c.Met("claude-desktop", "Claude", Time.Now - 20); c.Met("claude", "Claude Code", Time.Now - 20);
            c.Set("claude", x => { x.Levels = new() { ["names"] = "allow", ["apps"] = "ask", ["servers"] = "ask", ["tidy"] = "ask" }; x.Folders = new() { Triage.Platform.Home + @"\Projects\website" }; });
            return connector = c;
        }
    }
    public static readonly Triage.Remote.Ask ConnectorAsk = new("ask-l-demo2", "Claude", "permission", "Claude wants to clear space", "Clear:\nDeveloper caches, 6.2 GB, deleted for good: npm, pip, NuGet, Yarn, and Gradle download caches. They download again when a project needs them.\nOld downloads, 4.1 GB, to the Recycle Bin: Things in Downloads you haven't opened in 90 days.", "", new(), false, false, Triage.Remote.Connector.Session_);
    public static readonly Triage.Remote.Ask GuardAsk = new("ask-l-demo4", "Claude Code", "permission", "Claude Code wants to delete a lot at once", "rm -rf dist public uploads\n\nYour rule: Delete a lot, or for good", "website", new(), false, false) { Guard = true };
    public static readonly Triage.Remote.Ask ConnectorQuestion = new("ask-c-demo3", "Claude Code", "choice", "Claude Code has a question", "When should the new prices go live?", "", new() { new("When should the new prices go live?", false, new() { "Today", "Friday", "After the weekend" }) }, false, false, Triage.Remote.Connector.Session_);
    public static readonly List<Triage.Remote.Ask> Asks = new() { new("ask-l-demo", "Claude Code", "permission", "Claude Code wants to run", "git push origin main\nnpm run deploy", @"C:\Projects\website", new(), false, false, "", "Put the new website online") };

    /// Heart over 24 hours: average 72, highest 112 at 4:10 PM.
    public static List<(double at, double bpm)> Day()
    {
        var o = new List<(double, double)>(); var bumps = new (double at, double high, double wide)[] { (0.02, 12, 0.02), (0.08, 11, 0.02), (0.22, 14, 0.03), (0.268, 38.6, 0.011), (0.33, 9, 0.012), (0.44, 12, 0.025), (0.98, 14, 0.03) };
        for (var i = 0; i <= 288; i++) { var x = i / 288.0; var y = 69.0 - (x is > 0.5 and < 0.92 ? 3 : 0) + 0.8 * Math.Sin(i * 0.9) + 0.6 * Math.Sin(i * 0.37); foreach (var b in bumps) y += b.high * Math.Exp(-0.5 * Math.Pow((x - b.at) / b.wide, 2)); o.Add((x, i == 288 ? 78 : Math.Min(y, 112))); }
        return o;
    }
    public static List<(double, double)> Used => new() { (0, 0.038), (0.063, 0.112), (0.205, 0.284), (0.318, 0.337), (0.426, 0.471), (0.963, 1) };
    public static List<AppSpan> Top => new() { new("vs", "Visual Studio", 11_400), new("firefox", "Firefox", 6_480), new("slack", "Slack", 3_960), new("photos", "Photos", 1_560) };

    public static List<HealthSample> History()
    {
        var t = new DateTimeOffset(Now).ToUnixTimeSeconds();
        return Day().Select((p, i) => new HealthSample(t - 86_400 * (1 - p.at), p.bpm, 12 + (p.bpm - 66) * 1.4, 60 + 5 * Math.Sin(i / 30.0), 92 - (int)((p.bpm - 66) / 2), i % 3 == 0 ? "Firefox" : "Visual Studio")).ToList();
    }
}
