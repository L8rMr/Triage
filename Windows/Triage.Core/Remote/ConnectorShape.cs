using System.Globalization;

namespace Triage.Remote;

/// What an AI app is told: the phone's own answers, without what only a screen needs. Pure (the smoke test).
/// The Mac has the same shapes (Sources/Triage/ConnectorShape.swift): change both together.
public static class ConnectorShape
{
    public static double Num(object? v) { try { return v == null ? 0 : v is bool b ? (b ? 1 : 0) : Convert.ToDouble(v, CultureInfo.InvariantCulture) is var d && double.IsFinite(d) ? d : 0; } catch { return 0; } }
    static object? G(D d, string k) => d.TryGetValue(k, out var v) ? v : null;
    static double One(object? v) => Math.Round(Num(v), 1, MidpointRounding.AwayFromZero);
    public static List<D> L(object? v) => v is System.Collections.IEnumerable e and not string ? e.OfType<D>().ToList() : new();
    static string F(double d) => d.ToString("0.0", CultureInfo.InvariantCulture);
    public static string Size(object? v)
    {
        var b = Math.Max(0, Num(v));
        foreach (var (d, n) in new[] { (1e12, "TB"), (1e9, "GB"), (1e6, "MB"), (1e3, "KB") }) if (b >= d) return b / d >= 100 ? $"{Math.Round(b / d):0} {n}" : $"{F(b / d)} {n}";
        return $"{(long)b} bytes";
    }
    /// Memory is counted the way the computer itself counts it: 16 GB of memory is 16, not 17.2.
    public static string Mem(object? v) => F(Num(v) / 1_073_741_824) + " GB";
    public static string When(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).ToLocalTime().ToString("yyyy-MM-dd'T'HH:mm:sszzz", CultureInfo.InvariantCulture);
    public static double? Date(string s) => DateTimeOffset.TryParseExact(s, new[] { "yyyy-MM-dd'T'HH:mm:sszzz", "yyyy-MM-dd'T'HH:mmzzz", "yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd'T'HH:mm'Z'", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm" },
        CultureInfo.InvariantCulture, s.EndsWith('Z') ? DateTimeStyles.AssumeUniversal : DateTimeStyles.AssumeLocal, out var d) ? d.ToUnixTimeMilliseconds() / 1000.0 : null;

    /// What the phone would be told, in words that fit an AI app.
    public static string Said(string s) => s.StartsWith("With View only") ? "Triage shows AI apps this person's own folders only, never AppData or anything hidden." : s.Replace(" from the phone", " this way");

    public static D Overview(D v, D i)
    {
        var o = new D
        {
            ["computer"] = G(i, "name"), ["model"] = G(i, "model"), ["chip"] = G(i, "chip"), ["system"] = G(i, "os"), ["on_since"] = When(Num(G(i, "boot"))), ["now"] = When(Time.Now),
            ["processor_percent"] = One(G(v, "cpu")),
            ["memory"] = new D { ["used"] = Mem(G(v, "memUsed")), ["total"] = Mem(G(v, "memTotal")), ["swap"] = Mem(G(v, "swap")) },
            ["disk"] = new D { ["free"] = Size(G(v, "diskFree")), ["total"] = Size(G(v, "diskTotal")) },
            ["network"] = new D { ["down"] = Size(G(v, "netIn")) + "/s", ["up"] = Size(G(v, "netOut")) + "/s" },
            ["heat"] = new[] { "normal", "warm", "hot", "very hot" }[Math.Clamp((int)Num(G(v, "thermal")), 0, 3)],
            ["kept_awake"] = G(v, "keepAwake") ?? false,
            ["busiest"] = L(G(v, "top")).Select(a => new D { ["app"] = G(a, "name"), ["processor_percent"] = One(G(a, "cpu")), ["memory"] = Mem(G(a, "memory")) }).ToList(),
            ["heart_rate_bpm"] = (int)Math.Round(Num(G(v, "bpm"))),
        };
        if (G(v, "health") is { } h) { o["health_out_of_100"] = h; o["status"] = G(v, "status"); }
        o["strain"] = L(G(v, "factors")).Where(f => Num(G(f, "stress")) >= 0.35).OrderByDescending(f => Num(G(f, "stress"))).Select(f =>
        {
            var x = new D { ["what"] = G(f, "label"), ["reading"] = G(f, "reading"), ["strain_percent"] = (int)Math.Round(Num(G(f, "stress")) * 100) };
            if (G(f, "cause") is string { Length: > 0 } c) x["mostly"] = c;
            return x;
        }).ToList();
        if (G(v, "battery") is D b) o["battery"] = new D { ["percent"] = G(b, "percent"), ["charging"] = G(b, "charging"), ["plugged_in"] = G(b, "onAC") };
        return o;
    }

    public static D Apps(List<D> l, bool memory, int most) => new()
    {
        ["apps"] = l.OrderByDescending(a => Num(G(a, memory ? "memory" : "cpu"))).Take(most).Select(a => new D
        {
            ["app"] = G(a, "name"), ["processor_percent"] = One(G(a, "cpu")), ["memory"] = Mem(G(a, "memory")), ["processes"] = G(a, "processes") ?? 1, ["part_of_system"] = G(a, "system") ?? false,
        }).ToList(),
        ["running"] = l.Count,
    };
    public static D Processes(D d) => new() { ["app"] = G(d, "name"), ["processes"] = L(G(d, "processes")).Take(60).Select(p => new D { ["pid"] = G(p, "pid"), ["name"] = G(p, "title") ?? G(p, "name"), ["processor_percent"] = One(G(p, "cpu")), ["memory"] = Mem(G(p, "memory")) }).ToList() };

    /// The app with this name: exactly, or the only one it could mean.
    public static D Pick(string name, List<D> apps)
    {
        var w = name.Trim().ToLowerInvariant(); static string N(D d) => (G(d, "name")?.ToString() ?? "").ToLowerInvariant();
        if (apps.FirstOrDefault(a => N(a) == w) is { } x) return x;
        var near = w.Length < 3 ? new() : apps.Where(a => N(a).Contains(w)).ToList();
        if (near.Count == 1) return near[0];
        throw new RemoteError(near.Count == 0 ? $"No app called {ConnectorStore.Plain(name, 80)} is running." : $"Which one: {string.Join(", ", near.Take(8).Select(a => G(a, "name")))}?");
    }

    public static D History(List<(double t, double cpu, double mem, string? top)> l, double from, double to)
    {
        var o = new D { ["from"] = When(from), ["to"] = When(to), ["readings"] = l.Count };
        if (l.Count == 0) { o["note"] = "No readings then: the computer was off or asleep, or Triage wasn't open. Readings are kept for two weeks."; return o; }
        static D Row((double t, double cpu, double mem, string? top) x) => new() { ["time"] = When(x.t), ["processor_percent"] = One(x.cpu), ["memory_percent"] = One(x.mem), ["busiest"] = x.top ?? "" };
        o["busiest_moment"] = Row(l.MaxBy(x => x.cpu)); o["fullest_memory"] = Row(l.MaxBy(x => x.mem));
        o["average_processor_percent"] = One(l.Average(x => x.cpu));
        o["most_often_busiest"] = l.Where(x => x.top != null).GroupBy(x => x.top!).OrderByDescending(g => g.Count()).ThenBy(g => g.Key, StringComparer.Ordinal).Take(6).Select(g => new D { ["app"] = g.Key, ["percent_of_readings"] = (int)Math.Round(100.0 * g.Count() / l.Count) }).ToList();
        // the busiest reading of each stretch, so a spike is never averaged away
        o["timeline"] = l.Chunk(Math.Max(1, (int)Math.Ceiling(l.Count / 48.0))).Select(c => Row(c.MaxBy(x => x.cpu))).ToList();
        var gaps = l.Zip(l.Skip(1)).Where(p => p.Second.t - p.First.t > 600).Take(10).Select(p => new D { ["from"] = When(p.First.t), ["to"] = When(p.Second.t) }).ToList();
        if (gaps.Count > 0) o["no_readings"] = gaps;
        return o;
    }

    public static D Network(D d) => new()
    {
        ["apps"] = L(G(d, "apps")).Where(a => Num(G(a, "received")) + Num(G(a, "sent")) > 0).Take(40).Select(a => new D { ["app"] = G(a, "name"), ["down"] = Size(G(a, "down")) + "/s", ["up"] = Size(G(a, "up")) + "/s", ["received"] = Size(G(a, "received")), ["sent"] = Size(G(a, "sent")) }).ToList(),
        ["available"] = G(d, "available") ?? true,
    };
    public static D Servers(D d) => new()
    {
        ["listening"] = L(G(d, "listeners")).Take(100).Select(a => new D { ["port"] = G(a, "port"), ["app"] = G(a, "app"), ["command"] = G(a, "command"), ["pid"] = G(a, "pid"), ["reachable_from"] = G(a, "local") is true ? "this computer only" : "other computers too" }).ToList(),
        ["containers"] = L(G(d, "containers")).Take(100).Select(a => new D { ["name"] = G(a, "name"), ["image"] = G(a, "image"), ["running"] = G(a, "running"), ["status"] = G(a, "status"), ["ports"] = G(a, "ports") }).ToList(),
        ["docker"] = G(d, "docker") ?? false,
    };
    public static D Storage(D s, D v) => new()
    {
        ["can_be_cleared"] = L(G(s, "targets")).Where(t => Num(G(t, "size")) > 0).OrderByDescending(t => Num(G(t, "size"))).Select(t => new D
        {
            ["id"] = G(t, "id"), ["what"] = G(t, "title"), ["about"] = G(t, "detail"), ["size"] = Size(G(t, "size")), ["safe"] = G(t, "safe") ?? false, ["how"] = G(t, "id") as string == "trash" ? "only the person can empty it" : "clear_space",
        }).ToList(),
        ["volumes"] = L(G(v, "volumes")).Select(x => new D { ["name"] = G(x, "name"), ["free"] = Size(G(x, "free")), ["total"] = Size(G(x, "total")) }).ToList(),
        ["drives"] = L(G(v, "drives")).Select(x => new D { ["name"] = G(x, "name"), ["size"] = Size(G(x, "size")), ["health"] = G(x, "summary"), ["notes"] = G(x, "notes") ?? new List<string>() }).ToList(),
    };
    public static D Startup(D d) => new()
    {
        ["items"] = L(G(d, "items")).Take(150).Select(a => new D { ["name"] = G(a, "label"), ["program"] = G(a, "program"), ["by"] = G(a, "vendor"), ["on"] = G(a, "enabled") ?? true, ["running"] = G(a, "running") ?? false }).ToList(), ["login_items"] = G(d, "login") ?? new List<string>(),
    };
    public static D Report(D d) => new()
    {
        ["summary"] = G(d, "headline"), ["sections"] = L(G(d, "sections")).Select(s => new D { ["title"] = G(s, "title"), ["note"] = G(s, "note"), ["rows"] = L(G(s, "rows")).Take(60).Select(r => new D { ["what"] = G(r, "title"), ["about"] = G(r, "sub"), ["value"] = G(r, "value") }).ToList() }).ToList(),
    };
    public static D File(D d)
    {
        var o = new D { ["name"] = G(d, "name"), ["path"] = G(d, "path") };
        if (G(d, "dir") is true || G(d, "type") as string == "public.folder") o["folder"] = true; else if (G(d, "size") != null) o["size"] = Size(G(d, "size"));
        if (G(d, "modified") != null) o["changed"] = When(Num(G(d, "modified")));
        return o;
    }
}
