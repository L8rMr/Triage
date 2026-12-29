using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using Triage.Guard;
using Triage.Remote;

namespace Triage.Past;

/// Something that happened. Kind: "power", "away", "app", "crash", "change" (installed, updated, set to start by itself), "net", "in"
/// (somebody signed in from elsewhere), "alarm" (Defender), "phone", "agent", "busy", "file" (turned up in Downloads), "run" (a program, from
/// Sysmon when it's there).
public sealed record Beat(double T, string Kind, string Title, string Detail = "")
{
    /// How much it says about a moment: the most telling one makes the headline.
    public int Weight => Kind switch { "alarm" => 9, "in" => 8, "crash" => 7, "change" => 6, "power" => Title.EndsWith("woke up") || Title.EndsWith("went to sleep") ? 3 : 5, "agent" => 4, "away" => 3, "phone" => 3, "busy" => 2, "file" => 2, "net" => 1, "app" => 1, _ => 0 };
}
public sealed record PastWindow(string Id, string Name, double From, double To);

/// Words for a stretch of time. Pure, so every case is tested. The Mac has the same (Past.swift): change both together.
public static class PastSay
{
    public static readonly (string id, string name)[] Kinds = { ("power", "On, off, and asleep"), ("away", "Coming and going"), ("app", "Apps"), ("crash", "Crashes"), ("change", "Changes to the computer"), ("net", "Networks"), ("in", "Sign-ins from elsewhere"), ("alarm", "Security warnings"), ("phone", "Phones"), ("agent", "AI agents"), ("busy", "Working hard"), ("file", "Downloads"), ("run", "Programs") };
    static string N(int n, string one) => $"{n:N0} {one}{(n == 1 ? "" : "s")}";
    public static string Lasted(double s) => s < 90 ? "a minute" : s < 5400 ? N((int)Math.Round(s / 60), "minute") : s < 36 * 3600 ? N((int)Math.Round(s / 3600), "hour") : N((int)Math.Round(s / 86400), "day");

    /// The same thing over and over is one line that says how often.
    public static List<Beat> Fold(IEnumerable<Beat> beats, double gap = 600)
    {
        var o = new List<Beat>(); var times = new Dictionary<(string, string), (int at, double last, int n)>();
        foreach (var b in beats.OrderBy(b => b.T))
        {
            var k = (b.Kind, b.Title);
            if (times.TryGetValue(k, out var h) && b.T - h.last <= gap) { times[k] = (h.at, b.T, h.n + 1); continue; }
            times[k] = (o.Count, b.T, 1); o.Add(b); if (h.n > 1) o[h.at] = Often(o[h.at], h.n);
        }
        foreach (var h in times.Values) if (h.n > 1) o[h.at] = Often(o[h.at], h.n);
        return o;
        static Beat Often(Beat b, int n) => b with { Detail = $"{N(n, "time")}. {b.Detail}".TrimEnd(' ') };
    }

    /// The two or three things that say the most, in the order they happened.
    public static string Headline(List<Beat> beats, string nothing = "Nothing much happened.")
    {
        var top = Restarts(beats).Where(b => b.Weight > 0).GroupBy(b => (b.Kind, b.Title)).Select(g => g.First()).OrderByDescending(b => b.Weight).ThenByDescending(b => b.T).Take(3).OrderBy(b => b.T).Select(b => b.Title).ToList();
        if (top.Count == 0) return nothing; string Low(string s) => s.StartsWith("The PC") || s.StartsWith("The Mac") || s.StartsWith("You ") || s.StartsWith("Your ") || s.StartsWith("Somebody") || s.StartsWith("An app ") || s.StartsWith("A new ") ? char.ToLowerInvariant(s[0]) + s[1..] : s;
        return top.Count == 1 ? top[0] + "." : top.Count == 2 ? $"{top[0]}, then {Low(top[1])}." : $"{top[0]}, {Low(top[1])}, then {Low(top[2])}.";
    }

    /// Down and up again within a quarter of an hour is a restart, and that's what people call it.
    static List<Beat> Restarts(List<Beat> beats)
    {
        var o = new List<Beat>();
        foreach (var b in beats.OrderBy(b => b.T))
        {
            bool Down(Beat x) => x.Kind == "power" && b.T - x.T < 900 && (x.Title.EndsWith("shut down") || x.Title.EndsWith("told to restart"));
            if (b.Kind == "power" && b.Title.EndsWith("started up") && o.Any(Down)) { o.RemoveAll(Down); o.Add(b with { Title = b.Title.Replace("started up", "restarted") }); } else o.Add(b);
        }
        return o;
    }

    /// The stretches people ask about: while you were away, last night, right before it went down.
    public static List<PastWindow> Asks(List<Beat> beats, DateTime now)
    {
        double U(DateTime d) => new DateTimeOffset(d).ToUnixTimeMilliseconds() / 1000.0; var o = new List<PastWindow>(); var t = U(now);
        var back = beats.Where(b => b.Kind == "away" && b.Title == Back && b.T <= t).MaxBy(b => b.T); var left = back == null ? null : beats.Where(b => b.Kind == "away" && b.Title == Left && b.T < back.T).MaxBy(b => b.T);
        if (back != null && left != null) o.Add(new("away", "While you were away", left.T, back.T + 60));
        var six = now.Date.AddHours(6); if (now < six) six = six.AddDays(-1); o.Add(new("night", "Last night", U(six.Date.AddDays(-1).AddHours(22)), U(six)));
        var down = beats.Where(b => b.Kind == "crash" && b.T <= t).MaxBy(b => b.T); if (down != null) o.Add(new("crash", down.Title.StartsWith("The PC") || down.Title.StartsWith("The Mac") ? "Before it went down" : "Before the last crash", down.T - 1200, down.T + 60));
        o.Add(new("hour", "The last hour", t - 3600, t)); return o;
    }
    public const string Left = "You stepped away", Back = "You came back";

    public static string Text(List<Beat> beats) => string.Join("\n", beats.OrderBy(b => b.T).Select(b => $"{At(b.T):yyyy-MM-dd HH:mm:ss}\t{b.Title}{(b.Detail.Length > 0 ? "\t" + b.Detail : "")}"));
    public static DateTime At(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime;
}

/// What Triage writes down as it goes, for what Windows doesn't: apps opening and closing, and coming and going. Two weeks, on this computer only.
public sealed class PastLog
{
    public static readonly PastLog Shared = new(Path.Combine(Store.Dir, "past.jsonl")); public const double Keep = 14 * 86400, Gone = 300;
    /// Tools › Rewind.
    public static bool On { get => Store.Bool("past.keep", true); set => Store.Set("past.keep", value); }
    readonly string file; readonly object gate = new(); Dictionary<string, (string name, int missed)>? here; double? leftAt; double lastAt; int since;
    public PastLog(string file) => this.file = file;

    /// Each reading of the running apps. idle: seconds since anybody touched it, or null when it can't say.
    public void Take(IReadOnlyCollection<(string id, string name)> apps, double? idle, double now)
    {
        lock (gate)
        {
            // asleep, or readings were off: what changed in between can't be timed, so start over
            if (lastAt > 0 && now - lastAt > 180) here = null; lastAt = now;
            if (here == null) here = apps.GroupBy(a => a.id).ToDictionary(g => g.Key, g => (g.First().name, 0));
            else
            {
                var ids = apps.Select(a => a.id).ToHashSet();
                foreach (var a in apps) { if (!here.ContainsKey(a.id)) Add(new(now, "app", $"{a.name} opened")); here[a.id] = (a.name, 0); }
                // one reading can miss an app: gone twice is closed
                foreach (var id in here.Keys.Where(k => !ids.Contains(k)).ToList()) { var (name, missed) = here[id]; if (missed == 0) here[id] = (name, 1); else { here.Remove(id); Add(new(now, "app", $"{name} closed")); } }
            }
            if (idle is not double i) return;
            if (leftAt == null && i >= Gone) { leftAt = now - i; Add(new(leftAt.Value, "away", PastSay.Left)); }
            else if (leftAt is double l && i < 60) { leftAt = null; Add(new(now - i, "away", PastSay.Back, $"After {PastSay.Lasted(now - i - l)}.")); }
        }
    }
    void Add(Beat b)
    {
        try { File.AppendAllText(file, JsonSerializer.Serialize(b) + "\n"); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return; }
        if (++since % 400 != 1) return; var l = Since(b.T - Keep); try { File.WriteAllLines(file, l.Select(x => JsonSerializer.Serialize(x))); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
    public List<Beat> Since(double t)
    {
        lock (gate)
        {
            var o = new List<Beat>(); try { foreach (var l in File.ReadLines(file)) try { if (JsonSerializer.Deserialize<Beat>(l) is { } b && b.T >= t) o.Add(b); } catch (JsonException) { } } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
            return o;
        }
    }
    public void Forget() { lock (gate) try { File.Delete(file); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } }
}

public static class PastReader
{
    /// Everything between two times, from Windows' own logs and what Triage has. A second or two: never on the window's thread. shut: logs that
    /// are there but only an administrator may read.
    public static List<Beat> Read(double from, double to, out List<string> shut)
    {
        var o = new List<Beat>(); var no = new List<string>(); o.AddRange(PastLog.Shared.Since(from));
        o.AddRange(Busy(HealthLog.Shared.Samples)); o.AddRange((Store.Load<List<RemoteEvent>>("remote-log.json") ?? new()).Select(Phone).OfType<Beat>());
        try
        {
            var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            foreach (var r in GuardTrail.All(home, GuardLog.Shared, from)) o.Add(new(r.Began, "agent", $"{r.From} started in {r.Project}", r.Title.Length > 160 ? r.Title[..160] + "…" : r.Title));
            foreach (var e in GuardLog.Shared.Since(from).Where(e => e.Said is "stopped" or "denied")) o.Add(new(e.At, "agent", $"{e.From} was stopped", e.What.Length > 160 ? e.What[..160] + "…" : e.What));
            foreach (var f in new DirectoryInfo(Path.Combine(home, "Downloads")).EnumerateFiles().Where(f => f.Name != "desktop.ini")) o.Add(new(new DateTimeOffset(f.CreationTimeUtc).ToUnixTimeSeconds(), "file", $"{f.Name} was downloaded", ""));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        if (OperatingSystem.IsWindows())
        {
            string Z(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffZ", CultureInfo.InvariantCulture);
            var got = Logs.AsParallel().WithDegreeOfParallelism(4).Select(l =>
            {
                var x = Platform.Run("wevtutil.exe", $"qe \"{l.log}\" \"/q:*[System[({string.Join(" or ", l.ids.Select(i => "EventID=" + i))}) and TimeCreated[@SystemTime>='{Z(from)}' and @SystemTime<='{Z(to)}']]]\" /f:xml /c:{l.most} /rd:true", 15_000);
                return (l.log, x);
            }).ToList();
            foreach (var (log, x) in got) o.AddRange(Parse(x));
            foreach (var c in Crashes.Parse(string.Concat(got.Where(g => g.log is "Application" or "System").Select(g => g.x)))) o.Add(new(new DateTimeOffset(c.When).ToUnixTimeSeconds(), "crash", c.Bad ? "The PC went down" : $"{c.App} {(c.Kind == "Froze" ? "froze" : "crashed")}", $"{(c.Bad ? c.Kind + ". " : "")}{c.Why}"));
            foreach (var l in Logs.Where(l => l.shut)) if (Platform.Run("wevtutil.exe", $"gl \"{l.log}\"", 5_000).Contains("enabled: true") && Platform.Run("wevtutil.exe", $"qe \"{l.log}\" /c:1 /f:text", 5_000).Trim().Length == 0) no.Add(l.name);
        }
        shut = no; return o.Where(b => b.T >= from && b.T <= to).GroupBy(b => (Math.Round(b.T), b.Kind, b.Title)).Select(g => g.First()).OrderBy(b => b.T).ToList();
    }
    static readonly (string log, int[] ids, int most, bool shut, string name)[] Logs =
    {
        ("System", new[] { 1, 12, 13, 19, 20, 41, 42, 107, 506, 507, 1001, 1074, 7040, 7045 }, 500, false, ""), ("Application", new[] { 1000, 1002, 1033, 1034 }, 300, false, ""),
        ("Microsoft-Windows-NetworkProfile/Operational", new[] { 10000, 10001 }, 200, false, ""), ("Microsoft-Windows-TerminalServices-LocalSessionManager/Operational", new[] { 21, 25 }, 100, false, ""),
        ("Microsoft-Windows-Windows Defender/Operational", new[] { 1116, 5001 }, 100, false, ""), ("Microsoft-Windows-Sysmon/Operational", new[] { 1 }, 1500, true, "Sysmon"),
    };

    /// When the heart jumped, and who was behind it: the start of each busy stretch.
    public static IEnumerable<Beat> Busy(List<HealthSample> l)
    {
        var up = false; foreach (var s in l) { if (!up && s.Bpm >= 120) { up = true; yield return new(s.T, "busy", "The PC was working hard", $"{s.Bpm:0} bpm.{(s.Top is { Length: > 0 } a ? $" {a} was using the most." : "")}"); } else if (up && s.Bpm < 100) up = false; }
    }
    static Beat? Phone(RemoteEvent e) => e.Device == "AI alert" ? new(e.T, "agent", "Your phone got an alert", e.Action) : new(e.T, "phone", e.Action switch { "Connected" => $"{e.Device} connected", "Disconnected" => $"{e.Device} disconnected", _ => $"{e.Device}: {e.Action}" });

    /// Windows' event log as XML, one <Event> after another. Pure.
    public static List<Beat> Parse(string xml)
    {
        var o = new List<Beat>(); XElement root; try { root = XElement.Parse("<all>" + Regex.Replace(xml, @"[\x00-\x08\x0B\x0C\x0E-\x1F]", "") + "</all>"); } catch (System.Xml.XmlException) { return o; }
        foreach (var e in root.Elements())
        {
            var ns = e.Name.Namespace; var sys = e.Element(ns + "System"); if (sys == null || !DateTimeOffset.TryParse(sys.Element(ns + "TimeCreated")?.Attribute("SystemTime")?.Value, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var when)) continue;
            var t = when.ToUnixTimeMilliseconds() / 1000.0; var id = sys.Element(ns + "EventID")?.Value ?? ""; var from = (sys.Element(ns + "Provider")?.Attribute("Name")?.Value ?? "").Replace("Microsoft-Windows-", "");
            var all = e.Descendants().Where(x => !x.HasElements && x.Ancestors(ns + "System").FirstOrDefault() == null && x.Name.LocalName != "System").ToList();
            string D(string name, int i = -1) => (all.FirstOrDefault(x => x.Attribute("Name")?.Value == name || x.Name.LocalName == name) ?? (i >= 0 && i < all.Count ? all[i] : null))?.Value.Trim() ?? "";
            void Add(string kind, string title, string detail = "") => o.Add(new(t, kind, title, detail));
            switch (from, id)
            {
                case ("Kernel-General", "12"): Add("power", "The PC started up"); break;
                case ("Kernel-General", "13"): Add("power", "The PC shut down"); break;
                case ("Kernel-Power", "42"): case ("Kernel-Power", "506"): Add("power", "The PC went to sleep", Slept(D("Reason"), id)); break;
                case ("Kernel-Power", "107"): case ("Kernel-Power", "507"): Add("power", "The PC woke up"); break;
                case ("Power-Troubleshooter", "1"): Add("power", "The PC woke up", Woke(D("WakeSourceType"), D("WakeSourceText"))); break;
                case ("User32", "1074"): Add("power", D("param5", 4).Contains("restart", StringComparison.OrdinalIgnoreCase) ? "The PC was told to restart" : "The PC was told to shut down", $"By {App(D("param1", 0))}{(D("param7", 6).Split('\\')[^1] is { Length: > 0 } u ? $", for {u}" : "")}.{(D("param3", 2) is { Length: > 0 } y && !y.StartsWith("Other") && !y.StartsWith("No title") ? $" {y}." : "")}"); break;
                case ("WindowsUpdateClient", "19"): Add("change", "Windows installed an update", D("updateTitle", 0)); break;
                case ("WindowsUpdateClient", "20"): Add("change", "An update from Windows didn't install", D("updateTitle", 1)); break;
                case ("Service Control Manager", "7045"): Add("change", $"A new service was added: {D("ServiceName", 0)}", GuardTrail.Mask(D("ImagePath", 1))); break;
                case ("Service Control Manager", "7040") when D("param3", 2).Contains("auto", StringComparison.OrdinalIgnoreCase) && D("param4", 3) is not ("BITS" or "TrustedInstaller"): Add("change", $"{D("param1", 0)} was set to start by itself"); break;
                case ("MsiInstaller", "1033"): Add("change", $"{D("", 0)} was installed", D("", 1) is { Length: > 0 } v ? $"Version {v}." : ""); break;
                case ("MsiInstaller", "1034"): Add("change", $"{D("", 0)} was removed"); break;
                case ("NetworkProfile", "10000"): Add("net", $"Connected to {D("Name", 0)}"); break;
                case ("NetworkProfile", "10001"): Add("net", $"Disconnected from {D("Name", 0)}"); break;
                case ("TerminalServices-LocalSessionManager", "21"): case ("TerminalServices-LocalSessionManager", "25"):
                    var at = D("Address"); var who = D("User").Split('\\')[^1]; if (at is "" or "LOCAL") Add("away", $"{(who.Length > 0 ? who : "Somebody")} signed in"); else Add("in", $"Somebody signed in from {at}", $"As {who}, with Remote Desktop."); break;
                case ("Windows Defender", "1116"): Add("alarm", $"Defender found {D("Threat Name")}", D("Path").Replace("file:_", "")); break;
                case ("Windows Defender", "5001"): Add("alarm", "Defender's live protection was turned off"); break;
                case ("Sysmon", "1"): Add("run", $"{App(D("Image"))} ran", GuardTrail.Mask(D("CommandLine") is { Length: > 300 } c ? c[..300] + "…" : D("CommandLine")) + (D("ParentImage") is { Length: > 0 } p ? $" Started by {App(p)}." : "")); break;
            }
        }
        // Windows says it woke up in two places: keep the one that says why
        return o.Where(b => !(b.Title == "The PC woke up" && b.Detail.Length == 0 && o.Any(x => x != b && x.Title == b.Title && x.Detail.Length > 0 && Math.Abs(x.T - b.T) < 120))).OrderBy(b => b.T).ToList();
    }
    static string App(string path) { var f = path.Split(" (")[0].Split('\\')[^1]; return f.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? f[..^4] : f.Length > 0 ? f : "something"; }
    static string Slept(string reason, string id) => id == "506" ? "" : reason switch { "0" => "The power button, the lid, or the Start menu.", "2" => "The battery was low.", "4" => "An app asked it to.", "7" => "Nobody had used it for a while.", _ => "" };
    static string Woke(string type, string text) => type switch { "1" => "The power button.", "3" => "It was finishing going into deep sleep.", "5" => text.Length > 0 ? $"By {text}." : "By a device.", "6" => text.Length > 0 ? $"A timer: {text.Split('\n')[0].Trim().TrimEnd('.')}." : "A timer.", _ => text.Length > 0 ? $"By {text}." : "" };
}
