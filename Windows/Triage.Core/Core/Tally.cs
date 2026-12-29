using System.Globalization;
using System.Text.Json;

namespace Triage;

/// One thing that's counted. How: "sum", "max" (the biggest of its days), or "avg" (Id divided by Per). Kind: "bytes", "count", "time", "bpm".
public sealed record Stat(string Id, string Group, string Name, string Kind = "count", string How = "sum", string Per = "");

/// One day, week, month, or year. Back: how many before this one.
public sealed record Span_(string From, string To, string Name, string Short);

/// Your Stats: what Triage did, counted by day and kept for good. Numbers only: never a name, a path, or a word of anything,
/// and it stays on this computer. The Mac has the same (Tally.swift): change both together.
public sealed class Tally
{
    static string Bin => OperatingSystem.IsWindows() ? "Recycle Bin" : "Trash";
    static readonly string Pc = "This PC";
    public static readonly Stat[] All =
    {
        new("space.deleted", "Space", "Deleted", "bytes"), new("space.files", "Space", "Files and folders deleted"), new("space.copies", "Space", "Duplicates deleted"), new("space.biggest", "Space", "Biggest thing deleted", "bytes", "max"), new("space.emptied", "Space", $"Emptied from the {Bin}", "bytes"),
        new("apps.quit", "Apps", "Quit"), new("apps.forced", "Apps", "Force quit"), new("apps.gone", "Apps", "Uninstalled"), new("apps.time", "Apps", "Screen time", "time"),
        new("files.copied", "Files", "Copied"), new("files.moved", "Files", "Moved"), new("files.renamed", "Files", "Renamed"), new("files.tidied", "Files", "Downloads tidied"), new("files.made", "Files", "Converted"), new("pdf.saved", "Files", "PDFs saved"), new("clips", "Files", "Copies kept in Clipboard"),
        new("ai.sent", "AI agents", "Notifications sent to your phone"), new("ai.yes", "AI agents", "Requests you approved"), new("ai.no", "AI agents", "Requests you denied"), new("ai.other", "AI agents", "Questions you answered"), new("ai.secs", "AI agents", "How long you took to answer", "time", "avg", "ai.n"), new("guard.stopped", "AI agents", "Stopped by Agent Guard"), new("ai.used", "AI agents", "Times an AI used Triage"),
        new("phone.time", "Phone", "Time connected", "time"), new("desk.n", "Phone", "Remote Desktop sessions"), new("desk.time", "Phone", "Time in Remote Desktop", "time"), new("phone.in", "Phone", "Files sent from your phone"), new("phone.out", "Phone", "Files opened on your phone"),
        new("heart.sum", Pc, "Average heart rate", "bpm", "avg", "heart.n"), new("up.time", Pc, "Time Triage was running", "time"), new("alerts", Pc, "Alerts"), new("crashes", Pc, "Crashes"),
    };
    public static readonly string[] Groups = All.Select(s => s.Group).Distinct().ToArray();

    sealed class Kept { public string Began { get; set; } = ""; public SortedDictionary<string, Dictionary<string, double>> Days { get; set; } = new(StringComparer.Ordinal); }
    readonly string? file; readonly object gate = new(); Kept kept = new(); bool dirty; Timer? timer; readonly Dictionary<string, (double at, int deep)> open = new();
    /// Nothing is counted until the app starts it, so tests and pictures never add to yours.
    public static Tally? Shared { get; set; }
    public event Action? Changed;
    public bool Fresh { get; private set; }
    public string Began { get { lock (gate) return kept.Began; } }

    /// file: null keeps it in memory (tests, pictures).
    public Tally(string? file, DateTime? now = null)
    {
        this.file = file;
        // a file that can't be read is kept beside the new one, never written over
        if (file != null && File.Exists(file)) try { kept = JsonSerializer.Deserialize<Kept>(File.ReadAllText(file)) ?? new(); } catch (Exception e) { Store.Trouble("reading stats.json", e); try { File.Copy(file, file + ".damaged", true); } catch { } }
        if (kept.Began == "") { kept.Began = Day(now ?? DateTime.Now); Fresh = true; dirty = true; }
    }
    public static string Day(DateTime d) => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    static DateTime Local(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime;

    // MARK: Counting

    public static void Count(string id, double n = 1) => Shared?.Add(id, n);
    public void Add(string id, double n = 1, DateTime? at = null)
    {
        if (n == 0 || double.IsNaN(n) || double.IsInfinity(n)) return;
        lock (gate) { var d = Of(Day(at ?? DateTime.Now)); d[id] = d.GetValueOrDefault(id) + n; dirty = true; Later(); }
        Changed?.Invoke();
    }
    /// The bigger of the two: for records, and for what's worked out again from somewhere else.
    public void AtLeast(string id, double n, string day) { lock (gate) { if (n <= 0 || kept.Days.GetValueOrDefault(day)?.GetValueOrDefault(id) >= n) return; Of(day)[id] = n; dirty = true; Later(); } }
    Dictionary<string, double> Of(string day) { if (!kept.Days.TryGetValue(day, out var d)) kept.Days[day] = d = new(); return d; }

    public static void Deleted(double bytes, int things = 1) { if (Shared is not { } t || things <= 0) return; t.Add("space.files", things); t.Add("space.deleted", bytes); if (things == 1) t.AtLeast("space.biggest", bytes, Day(DateTime.Now)); }
    /// Undo put it back.
    public static void PutBack(double bytes, int things) { if (Shared is not { } t || things <= 0) return; t.Add("space.files", -things); t.Add("space.deleted", -bytes); }
    public static void Answered(string answer, double secs) { if (Shared is not { } t) return; t.Add(answer switch { "allow" => "ai.yes", "deny" => "ai.no", _ => "ai.other" }); if (secs is > 0 and < 7200) { t.Add("ai.secs", secs); t.Add("ai.n"); } }

    /// Everything a phone does here is already written in the activity log, so that's where it's counted.
    public void Log(string device, string action, double at)
    {
        var when = Local(at);
        void Begin(string k) { lock (gate) open[k] = open.TryGetValue(k, out var o) ? (o.at, o.deep + 1) : (at, 1); }
        void End(string k, string id)
        {
            double secs;
            lock (gate) { if (!open.TryGetValue(k, out var o)) return; if (o.deep > 1) { open[k] = (o.at, o.deep - 1); return; } open.Remove(k); secs = at - o.at; }
            if (secs is > 0 and < 86400) Add(id, secs, when);
        }
        if (action == "Connected") Begin("p" + device);
        else if (action.StartsWith("Disconnected")) End("p" + device, "phone.time");
        else if (action == "Started remote desktop") { Add("desk.n", 1, when); lock (gate) open["desk"] = (at, 1); }
        else if (action == "Ended remote desktop" || action.StartsWith("Remote desktop stopped")) End("desk", "desk.time");
        else if (action.StartsWith("Sent ") && action.EndsWith(" from the iPhone")) Add("phone.in", 1, when);
        else if (action.StartsWith("Opened ") && action.EndsWith(" on the iPhone")) Add("phone.out", 1, when);
    }
    /// The first time only: what the log still remembers from before there were stats. Oldest first.
    public void Remember(IEnumerable<(string device, string action, double at)> log)
    {
        var told = ("", 0.0);
        foreach (var (device, action, at) in log)
        {
            var m = System.Text.RegularExpressions.Regex.Match(action, @"^(.*) \(×(\d+)\)$"); var a = m.Success ? m.Groups[1].Value : action; var n = m.Success ? int.Parse(m.Groups[2].Value) : 1;
            if (device == "AI alert")
            {
                // one alert that went two ways is two lines there
                a = System.Text.RegularExpressions.Regex.Replace(a, @" \((push|kept for your phone|through iCloud)\)$", "");
                if (a != told.Item1 || at - told.Item2 > 30) Add("ai.sent", 1, Local(at)); told = (a, at);
            }
            else if (device == "Alert") { }
            else for (var i = 0; i < Math.Min(n, 100); i++) Log(device, a, at);
        }
        lock (gate) open.Clear();
    }
    /// What other parts of Triage keep for a while. Worked out again each time, so nothing is counted twice.
    public void Fill(IEnumerable<HealthSample> health, IEnumerable<(string day, double secs)> screen, IEnumerable<(double at, string said)> guard, IEnumerable<DateTime> crashes)
    {
        foreach (var g in health.GroupBy(h => Day(Local(h.T)))) { AtLeast("heart.n", g.Count(), g.Key); AtLeast("heart.sum", g.Sum(h => h.Bpm), g.Key); AtLeast("up.time", g.Count() * 60, g.Key); }
        foreach (var (d, s) in screen) AtLeast("apps.time", s, d);
        foreach (var g in guard.Where(e => e.said is "stopped" or "denied" or "nobody").GroupBy(e => Day(Local(e.at)))) AtLeast("guard.stopped", g.Count(), g.Key);
        foreach (var g in crashes.GroupBy(Day)) AtLeast("crashes", g.Count(), g.Key);
        Changed?.Invoke();
    }

    // MARK: Keeping

    void Later() { if (file != null) timer ??= new Timer(_ => Save(), null, 5000, Timeout.Infinite); }
    public void Save()
    {
        if (file == null) return;
        lock (gate)
        {
            timer?.Dispose(); timer = null; if (!dirty) return;
            try { File.WriteAllText(file + ".tmp", JsonSerializer.Serialize(kept)); File.Move(file + ".tmp", file, true); dirty = false; } catch (Exception e) { Store.Trouble("saving stats.json", e); }
        }
    }
    public void StartOver() { lock (gate) { kept = new() { Began = Day(DateTime.Now) }; dirty = true; } Save(); Changed?.Invoke(); }

    // MARK: Reading

    public double Sum(Stat s, Span_ p)
    {
        lock (gate)
        {
            double a = 0, b = 0;
            foreach (var (d, v) in kept.Days)
            {
                if (string.CompareOrdinal(d, p.From) < 0) continue; if (string.CompareOrdinal(d, p.To) > 0) break;
                var x = v.GetValueOrDefault(s.Id); if (s.How == "max") a = Math.Max(a, x); else a += x; if (s.How == "avg") b += v.GetValueOrDefault(s.Per);
            }
            return s.How == "avg" ? b > 0 ? a / b : 0 : Math.Max(0, a);
        }
    }
    public string First { get { lock (gate) return kept.Days.Keys.FirstOrDefault() ?? kept.Began; } }

    /// span: "day", "week", "month", "year", or "all".
    public static Span_ Period(string span, int back, DateTime now, CultureInfo? c = null)
    {
        c ??= CultureInfo.CurrentCulture; var t = now.Date;
        string Md(DateTime d) => d.ToString(d.Year == t.Year ? "MMM d" : "MMM d, yyyy", c);
        switch (span)
        {
            case "day": var d = t.AddDays(-back); return new(Day(d), Day(d), back == 0 ? "Today" : back == 1 ? "Yesterday" : Md(d), d.ToString("%d", c));
            case "week":
                var w = t.AddDays(-(((int)t.DayOfWeek - (int)c.DateTimeFormat.FirstDayOfWeek + 7) % 7) - 7 * back); var e = w.AddDays(6);
                return new(Day(w), Day(e), back == 0 ? "This week" : back == 1 ? "Last week" : w.Month == e.Month && e.Year == t.Year ? $"{w.ToString("MMM d", c)} to {e.Day}" : $"{Md(w)} to {Md(e)}", w.ToString("M/d", CultureInfo.InvariantCulture));
            case "month": var m = new DateTime(t.Year, t.Month, 1).AddMonths(-back); return new(Day(m), Day(m.AddMonths(1).AddDays(-1)), back == 0 ? "This month" : back == 1 ? "Last month" : m.ToString(m.Year == t.Year ? "MMMM" : "MMMM yyyy", c), m.ToString("MMM", c));
            case "year": var y = t.Year - back; return new($"{y:0000}-01-01", $"{y:0000}-12-31", back == 0 ? "This year" : back == 1 ? "Last year" : $"{y}", $"{y}");
            default: return new("0000-00-00", "9999-99-99", "All time", "");
        }
    }
    public static int Bars(string span) => span switch { "day" => 14, "year" => 5, _ => 12 };

    public static string Say(Stat s, double v) => s.Kind switch { "bytes" => Fmt.Bytes((long)v), "time" => Time_(v), "bpm" => v < 1 ? "None yet" : $"{v:0} bpm", _ => v.ToString("N0") };
    public static string Time_(double s)
    {
        if (s < 1) return "0 min"; if (s < 60) return $"{s:0} sec"; var m = (long)Math.Round(s / 60); if (m < 60) return $"{m} min";
        return m % 60 == 0 || m >= 6000 ? $"{m / 60:N0} hr" : $"{m / 60} hr {m % 60} min";
    }
    /// The one thing worth saying about it.
    public string Headline(Span_ p)
    {
        var when = p.Name is "Today" or "Yesterday" ? p.Name.ToLowerInvariant() : p.Name.StartsWith("This ") || p.Name.StartsWith("Last ") ? p.Name.ToLowerInvariant() : p.Name == "All time" ? "so far" : "in " + p.Name;
        if (p.Name.Any(char.IsDigit) && p.From != p.To && p.Name.Contains(" to ")) when = "from " + p.Name; else if (p.From == p.To && when.StartsWith("in ")) when = "on " + p.Name;
        double V(string id) => Sum(All.First(s => s.Id == id), p);
        if (V("space.deleted") >= 1_000_000) return $"{Fmt.Bytes((long)V("space.deleted"))} deleted {when}.";
        foreach (var (id, one, many) in new[] { ("ai.sent", "notification from your AI", "notifications from your AI"), ("files.copied", "file copied", "files copied"), ("apps.quit", "app quit", "apps quit"), ("clips", "copy kept", "copies kept") })
            if (V(id) is >= 1 and var n) return $"{n:N0} {(n == 1 ? one : many)} {when}.";
        return V("apps.time") >= 60 ? $"{Time_(V("apps.time"))} of screen time {when}." : $"Nothing to count {when} yet.";
    }

    /// "Quit" says enough under Apps, and not above a chart.
    public static string Title(Stat s) => s.Id switch { "apps.quit" => "Apps quit", "apps.forced" => "Apps force quit", "apps.gone" => "Apps uninstalled", "files.copied" => "Files copied", "files.moved" => "Files moved", "files.renamed" => "Files renamed", "files.made" => "Files converted", "phone.time" => "Time a phone was connected", _ => s.Name };
    /// How far back there's anything.
    public int Furthest(string span, DateTime now)
    {
        var first = First; var days = DateTime.TryParseExact(first, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var f) ? Math.Max(0, (int)(now - f).TotalDays) : 0;
        var b = span switch { "day" => days + 1, "week" => days / 7 + 2, "month" => days / 28 + 2, "year" => days / 365 + 2, _ => 0 };
        while (b > 0 && string.CompareOrdinal(Period(span, b, now).To, first) < 0) b--;
        return b;
    }
    /// The bars on the chart around one period, oldest first. It turns a whole page at a time, so they don't slide about.
    public static int[] Page(string span, int back) { var n = Bars(span); var end = back - back % n; return Enumerable.Range(0, n).Select(i => end + n - 1 - i).ToArray(); }

    // MARK: For the phone

    /// Everything one page shows, ready to draw. The Mac sends the same.
    public D Wire(string span, int back, DateTime now)
    {
        if (span is not ("day" or "week" or "month" or "year" or "all")) span = "week";
        var all = span == "all"; var most = Furthest(span, now); back = Math.Clamp(back, 0, most);
        var p = Period(span, back, now); var was = Period(span, back + 1, now); var at = all ? Array.Empty<int>() : Page(span, back); var bars = at.Select(b => Period(span, b, now)).ToArray();
        return new()
        {
            ["span"] = span, ["back"] = back, ["name"] = p.Name, ["headline"] = Headline(p), ["began"] = Began, ["more"] = !all && back < most, ["labels"] = bars.Select(b => b.Short).ToArray(), ["names"] = bars.Select(b => b.Name).ToArray(), ["at"] = at,
            ["groups"] = Groups.Select(g => new D
            {
                ["title"] = g, ["rows"] = All.Where(s => s.Group == g).Select(s =>
                {
                    double v = Sum(s, p), before = all ? 0 : Sum(s, was); var l = bars.Select(b => Sum(s, b)).ToArray();
                    return new D { ["id"] = s.Id, ["name"] = s.Name, ["title"] = Title(s), ["value"] = Say(s, v), ["some"] = v > 0, ["was"] = before > 0 ? $"{was.Name}: {Say(s, before)}" : "", ["bars"] = l, ["says"] = l.Select(x => Say(s, x)).ToArray(), ["most"] = Say(s, l.DefaultIfEmpty(0).Max()) };
                }).ToList(),
            }).ToList(),
        };
    }

    // MARK: Pictures

    /// Made up, for the website's pictures.
    public static Tally Sample(DateTime now)
    {
        var t = new Tally(null, now.AddDays(-400)); var r = new Random(7);
        for (var i = 400; i >= 0; i--)
        {
            var d = now.AddDays(-i); var k = Day(d); var busy = d.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday ? 0.5 : 1; void A(string id, double most) { var v = Math.Floor(r.NextDouble() * most * busy); if (v > 0) t.Add(id, v, d); }
            if (r.Next(3) > 0 || i == 0) { A("space.deleted", 6e9); A("space.files", 60); t.AtLeast("space.biggest", 1e9 + r.NextDouble() * 2e9, k); } if (r.Next(6) == 0) { A("space.copies", 30); A("space.emptied", 9e9); }
            A("apps.quit", 9); if (r.Next(5) == 0) A("apps.forced", 3); if (r.Next(20) == 0) t.Add("apps.gone", 1, d); t.Add("apps.time", (3 + r.NextDouble() * 5) * 3600 * busy, d);
            A("files.copied", 40); A("files.moved", 25); A("files.renamed", 12); A("files.tidied", 14); A("files.made", 5); A("pdf.saved", 3); A("clips", 60);
            A("ai.sent", 22); A("ai.yes", 14); A("ai.no", 3); A("ai.other", 4); t.Add("ai.secs", 200 + r.Next(300), d); t.Add("ai.n", 10, d); A("guard.stopped", 3); A("ai.used", 18);
            A("phone.time", 5400); A("desk.n", 4); A("desk.time", 2400); A("phone.in", 5); A("phone.out", 9); t.Add("heart.sum", (66 + r.Next(14)) * 600, d); t.Add("heart.n", 600, d); t.Add("up.time", 36000 * busy, d); A("alerts", 2); if (r.Next(9) == 0) t.Add("crashes", 1, d);
        }
        return t;
    }
}
