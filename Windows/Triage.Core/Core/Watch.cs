using System.Net.Sockets;
using Triage.Remote;

namespace Triage;

/// Alerts you pick yourself: watches this PC with the rules in WatchRules.cs, shows an alert here, and sends it to every
/// paired phone. Health History's old "stays over 120 bpm" switch is the heart rate row here. Mac: Sources/Triage/Watch.swift.
public sealed class Watch
{
    public static readonly Watch Shared = new();
    readonly object gate = new();
    readonly Dictionary<string, WatchState> states = new();
    readonly Dictionary<string, double?> now = new();       // the last reading of each, for the page
    List<WatchPost> waiting;
    List<Told> recent;
    int posting; double nextPost, nextNet, nextHeat;
    bool? online; double? downSince; bool toldDown; int probing;

    public sealed class Told { public double T { get; set; } public string Title { get; set; } = ""; public string Text { get; set; } = ""; public string Where { get; set; } = ""; }

    /// Shows an alert on this PC (the app sets it: title, words).
    public Action<string, string>? Local;
    /// And to the addresses you added (Webhooks.cs). Set by the app.
    public Action<string, string, string, double>? Hook;
    /// Sends one to the phones; answers whether every way out has taken it. Swapped in tests.
    public Func<WatchPost, Task<bool>> Deliver = p => AiAlerts.Shared.SendEverywhere(p);
    /// Is the internet there? Swapped in tests.
    public Func<bool> Probe = Reach;
    /// Is there a phone to send to, and may it? Swapped in tests.
    public Func<bool> Phones = () => RemoteServer.Shared.DevicesSnapshot().Count > 0 && License.IsUnlocked;

    Watch()
    {
        waiting = Store.Load<List<WatchPostFile>>("alerts-waiting.json")?.Select(f => f.Post()).ToList() ?? new();
        recent = Store.Load<List<Told>>("alerts-recent.json") ?? new();
        if (Store.Bool("alerts.high") && !Store.Has("watch.heart.on")) Store.Set("watch.heart.on", true);      // the old switch never did anything: now it does
        foreach (var k in WatchKind.All) states[k.Id] = new() { ToldAt = Store.Dbl($"watch.{k.Id}.at", 0), Told = Store.Bool($"watch.{k.Id}.told") };
    }

    // MARK: Settings

    public static bool On(string id) => Store.Bool($"watch.{id}.on");
    public static int Limit(WatchKind k) => (int)Store.Dbl($"watch.{k.Id}.limit", k.Limit);
    public static int For(WatchKind k) => (int)Store.Dbl($"watch.{k.Id}.for", k.For);
    public static bool ToPhones => Store.Bool("watch.phones", true);
    /// Background readings can be turned off in Settings: an alert needs them.
    public static bool Needed => WatchKind.All.Any(k => On(k.Id));

    // MARK: Readings

    /// For tests: made-up readings only.
    public volatile bool Pretend;

    /// After every reading of the PC (a worker thread), whether or not a window is open.
    public void Read(Monitor m)
    {
        if (Pretend) return;
        var t = Time.Now;
        double cpu = 0, mem = 0, bpm = 0, free = -1; BatteryInfo? bat = null; List<AppUsage> apps = new();
        m.Read(x => { cpu = x.Snap.Cpu; mem = x.Snap.MemFraction * 100; bpm = x.Bpm; free = x.Snap.DiskTotal > 0 ? x.Snap.DiskFree / 1e9 : -1; bat = x.Snap.Battery; apps = x.Apps.ToList(); return 0; });
        if (On("hot") && t >= nextHeat) { nextHeat = t + 20; try { var h = Sensors.Hottest(); lock (gate) now["hot"] = h; } catch { } }
        if (On("net") && t >= nextNet) { nextNet = t + 30; CheckNet(); }
        double? heat, net; lock (gate) { heat = now.GetValueOrDefault("hot"); net = online is bool o ? (o ? 0 : 1) : null; }
        Step(t, new() { ["cpu"] = cpu, ["mem"] = mem, ["heart"] = bpm, ["disk"] = free >= 0 ? free : null, ["hot"] = heat, ["net"] = net,
            ["battery"] = bat is { OnAC: false, Charging: false } b ? b.Percent : null }, apps, bat?.MinutesLeft);
        if (t >= nextPost) { nextPost = t + 60; _ = Post(); }
    }

    public void Step(double t, Dictionary<string, double?> values, List<AppUsage> apps, int? minutesLeft)
    {
        var tell = new List<(WatchKind k, string title, string message)>();
        lock (gate)
        {
            foreach (var k in WatchKind.All)
            {
                var v = values.GetValueOrDefault(k.Id);
                now[k.Id] = v;
                if (!On(k.Id)) { if (states[k.Id].Since != null) states[k.Id] = new() { ToldAt = states[k.Id].ToldAt }; continue; }
                var s = states[k.Id]; var was = s.Told;
                if (k.Id == "net" && v == 1) downSince ??= t;
                var yes = s.Step(t, v, k, Limit(k), For(k));
                if (s.Told != was) { Store.Set($"watch.{k.Id}.told", s.Told); Store.Set($"watch.{k.Id}.at", s.ToldAt); }
                if (yes)
                {
                    var (a, b) = WatchWords.Alert(k, v ?? 0, Limit(k), For(k), k.Id is "disk" or "battery" or "net" ? null : Behind(k.Id, apps), "PC", minutesLeft);
                    if (k.Id == "net") toldDown = true;
                    tell.Add((k, a, b));
                }
                if (k.Id == "net" && v == 0)
                {
                    if (toldDown && downSince is double d) { var (a, b) = WatchWords.Back(t - d, Local_(d)); tell.Add((k, a, b)); waiting.RemoveAll(x => x.Id.StartsWith("watch-net-")); }      // "it's back" says it all
                    downSince = null; toldDown = false;
                }
            }
        }
        foreach (var (k, a, b) in tell) Tell(k.Id, a, b, t);
    }

    static DateTime Local_(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime;

    /// The app using the most of it. Windows' own parts only when nothing else comes close to mattering.
    static Blame? Behind(string id, List<AppUsage> apps)
    {
        if (id == "mem") return apps.Where(a => !a.IsSystem).OrderByDescending(a => a.Memory).FirstOrDefault() is { } m && m.Memory > 500_000_000 ? new(m.Name, Fmt.Mem(m.Memory)) : null;
        return apps.OrderByDescending(a => a.Cpu).FirstOrDefault() is { } c && c.Cpu >= 5 ? new(c.Name, Fmt.Pct(c.Cpu)) : null;
    }

    // MARK: The internet

    void CheckNet()
    {
        if (Interlocked.Exchange(ref probing, 1) == 1) return;
        _ = Task.Run(() => { try { var up = Probe(); lock (gate) online = up; } catch { } finally { probing = 0; } });
    }

    /// Up if any of three well-known addresses answers. Two are plain numbers, so a broken DNS server isn't "down" by itself.
    static bool Reach()
    {
        foreach (var host in new[] { "1.1.1.1", "8.8.8.8", "www.microsoft.com" })
            try { using var c = new TcpClient(); if (c.ConnectAsync(host, 443).Wait(3000) && c.Connected) return true; } catch { }
        return false;
    }

    // MARK: Telling

    void Tell(string kind, string title, string message, double t)
    {
        try { Local?.Invoke(title, message); } catch { }
        if (kind != "test") { Tally.Count("alerts"); try { Hook?.Invoke(kind, title, message, t); } catch { } }
        var send = ToPhones && Phones();
        lock (gate)
        {
            recent.Insert(0, new Told { T = t, Title = title, Text = message, Where = send ? "Here and on your phone" : "Here" });
            if (recent.Count > 20) recent.RemoveRange(20, recent.Count - 20);
            Store.Save("alerts-recent.json", recent);
            if (!send) return;
            waiting = WatchPost.Fresh(waiting.Append(new WatchPost { Id = $"watch-{kind}-{Guid.NewGuid():D}".ToLowerInvariant(), Title = title, Message = message, At = t }), t);
            Keep();
        }
        _ = Post();
    }

    void Keep() => Store.Save("alerts-waiting.json", waiting.Select(WatchPostFile.From).ToList());

    /// Sends what's waiting, oldest first. What can't get out stays, and is tried again every minute.
    public async Task Post()
    {
        if (Interlocked.Exchange(ref posting, 1) == 1) return;
        try
        {
            while (true)
            {
                List<WatchPost> l; lock (gate) { l = WatchPost.Fresh(waiting, Time.Now); if (l.Count != waiting.Count) { waiting = l; Keep(); } }
                if (l.Count == 0) return;
                var stuck = false;
                foreach (var p in l)
                {
                    var done = false; try { done = await Deliver(p); } catch { }
                    lock (gate) { if (done) waiting.RemoveAll(x => x.Id == p.Id); Keep(); }
                    stuck |= !done;
                }
                lock (gate) if (stuck || waiting.Count == 0) return;      // anything new while this ran goes around once more
            }
        }
        finally { posting = 0; }
    }

    public int Waiting { get { lock (gate) return waiting.Count; } }

    /// For tests: as if Triage had just been installed.
    public void Forget() { lock (gate) { waiting.Clear(); recent.Clear(); Keep(); foreach (var k in WatchKind.All) { states[k.Id] = new(); foreach (var x in new[] { "told", "on" }) Store.Set($"watch.{k.Id}.{x}", false); Store.Set($"watch.{k.Id}.at", 0); } downSince = null; toldDown = false; online = null; } }

    // MARK: The page, here and on the phones

    public Report Report()
    {
        var r = new Report { Live = 5 };
        List<Told> past; int stuck; Dictionary<string, double?> v;
        lock (gate) { past = recent.Take(8).ToList(); stuck = waiting.Count; v = new(now); }
        var on = WatchKind.All.Count(k => On(k.Id));
        (r.Headline, r.Tone) = on == 0 ? ("Nothing is being watched yet. Turn on what you want to hear about", "plain") : ($"Watching {on} thing{Reports.S(on)}", "ok");
        r.Sections.Add(new("Tell me when", WatchKind.All.Select(k => new RRow(k.Id, k.Title, Now(k, v.GetValueOrDefault(k.Id)), On: On(k.Id), Flip: $"on:{k.Id}:{(On(k.Id) ? 0 : 1)}", Picks: On(k.Id) ? Picks(k) : null)).ToList(),
            "You hear about it once, then not again until it has calmed down, and never twice in half an hour."));
        var phones = RemoteServer.Shared.DevicesSnapshot().Count; var pro = License.IsUnlocked;
        var where = new List<RRow> { new("phones", "Send to my phones too", !pro ? "Part of the full version. Alerts still show on this PC." : phones == 0 ? "No phone is paired yet. Alerts still show on this PC." : RemoteServer.Shared.DevicesSnapshot().Any(d => !d.IsAndroid) && !Cloud.CloudKitWeb.Shared.HasToken
            ? "To reach an iPhone while Triage is closed on it, sign in to iCloud in Settings, Phone." : "iPhone, iPad, and Android, even with Triage closed.", On: ToPhones, Flip: $"phones:{(ToPhones ? 0 : 1)}") };
        if (stuck > 0) where.Add(new("stuck", $"{stuck} alert{Reports.S(stuck)} waiting to go out", AiPrefs.QuietNow() ? "Held until your quiet hours end." : "This PC couldn't reach your phones. It keeps trying for 12 hours.", Tone: "warn"));
        where.Add(new("test", "Try it", "Shows an alert here and on every phone.", Act: new("test", "Send a Test", "")));
        r.Sections.Add(new("Where they go", where, "Quiet hours in Settings, AI, hold these for your phones too. If the internet is down, your phones hear about it once it's back."));
        if (past.Count > 0) r.Sections.Add(new("Lately", past.Select((p, i) => new RRow($"past{i}", p.Title, $"{p.Text} {Reports.Day(Local_(p.T))}")).ToList()));
        return r;
    }

    static string Now(WatchKind k, double? v) => k.Id switch
    {
        "net" => v == 1 ? "It's down right now" : v == 0 ? "It's up right now" : "Checked every 30 seconds",
        "hot" => v is double h ? h >= 3 ? "Very hot right now" : h >= 2 ? "Hot right now" : "Cool right now" : On("hot") ? "This PC doesn't share its temperatures" : "From the graphics and mainboard sensors",
        "battery" => v is double b ? $"{b:0}% right now" : "Only when it isn't plugged in",
        "disk" => v is double d ? $"{d:0.#} GB free right now" : "",
        "heart" => v is double p ? $"{p:0} bpm right now" : "",
        _ => v is double x ? $"{x:0}% right now" : "",
    };

    static List<RPick> Picks(WatchKind k)
    {
        var l = new List<RPick>();
        if (k.Limits.Length > 0) l.Add(new(k.What, k.LimitText(Limit(k)), k.Limits.Select(x => new RChoice($"limit:{k.Id}:{x}", k.LimitText(x))).ToList()));
        if (k.Minutes.Length > 0) l.Add(new("For", WatchKind.ForText(For(k)), k.Minutes.Select(x => new RChoice($"for:{k.Id}:{x}", WatchKind.ForText(x))).ToList()));
        return l;
    }

    /// A switch, a choice, or the test button, from here or from a phone. Only what the page offers is taken.
    public string Act(string id)
    {
        var p = id.Split(':');
        if (id == "test") { Test(); return Phones() ? "Test sent" : "Shown on this PC"; }
        if (id is "phones:0" or "phones:1") { Store.Set("watch.phones", id == "phones:1"); return id == "phones:1" ? "Alerts go to your phones too" : "Alerts stay on this PC"; }
        if (p.Length == 3 && WatchKind.Of(p[1]) is { } k && int.TryParse(p[2], out var n))
        {
            if (p[0] == "on" && n is 0 or 1) { Store.Set($"watch.{k.Id}.on", n == 1); lock (gate) states[k.Id] = new(); Store.Set($"watch.{k.Id}.told", false); return n == 1 ? $"Watching: {k.Title}" : $"Stopped watching: {k.Title}"; }
            if (p[0] == "limit" && k.Limits.Contains(n) || p[0] == "for" && k.Minutes.Contains(n))
            {
                Store.Set($"watch.{k.Id}.{p[0]}", n); lock (gate) states[k.Id] = new(); Store.Set($"watch.{k.Id}.told", false);
                return $"{k.Title}: {(k.Limits.Length > 0 ? $"{k.What.ToLowerInvariant()} {k.LimitText(Limit(k))}" : "")}{(k.Minutes.Length > 0 ? $" for {WatchKind.ForText(For(k))}" : "")}".Replace(":  for", ": for");
            }
        }
        throw new RemoteError("That isn't something Triage can do");
    }

    void Test() => Tell("test", "Test alert", "This is how Triage will let you know.", Time.Now);
}

/// How a waiting alert is kept between runs.
public sealed class WatchPostFile
{
    public string Id { get; set; } = ""; public string Title { get; set; } = ""; public string Message { get; set; } = ""; public double At { get; set; }
    public bool Link { get; set; } public bool Push { get; set; } public bool Cloud { get; set; } public bool Kept { get; set; } public bool Note { get; set; }
    public WatchPost Post() => new() { Id = Id, Title = Title, Message = Message, At = At, Link = Link, Push = Push, Cloud = Cloud, Kept = Kept, Note = Note };
    public static WatchPostFile From(WatchPost p) => new() { Id = p.Id, Title = p.Title, Message = p.Message, At = p.At, Link = p.Link, Push = p.Push, Cloud = p.Cloud, Kept = p.Kept, Note = p.Note };
}
