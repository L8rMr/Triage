using Triage;
using Triage.Past;

/// Rewind: the words, the stretches people ask about, what Triage writes down, Windows' logs, and (on Windows) the real ones.
static class PastTests
{
    public static int Run()
    {
        var bad = 0; void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} rewind: {what}"); if (!ok) bad++; }
        Beat B(double t, string kind, string title, string detail = "") => new(t, kind, title, detail);
        var fold = PastSay.Fold(new[] { B(0, "app", "Chrome opened"), B(60, "app", "Slack opened"), B(120, "app", "Chrome opened"), B(300, "app", "Chrome opened"), B(5000, "app", "Chrome opened") });
        Check(fold.Count == 3 && fold[0].Detail == "3 times." && fold[1].Detail == "" && fold[2].Detail == "", "the same thing over and over is one line: " + string.Join(" | ", fold.Select(f => f.Title + " " + f.Detail)));
        Check(PastSay.Headline(new()) == "Nothing much happened." && PastSay.Headline(new() { B(1, "run", "cmd ran") }) == "Nothing much happened.", "nothing");
        var head = PastSay.Headline(new() { B(1, "app", "Chrome opened"), B(2, "power", "The PC woke up"), B(3, "change", "Windows installed an update"), B(4, "power", "The PC went to sleep") }); Check(head == "The PC woke up, Windows installed an update, then the PC went to sleep.", head);
        Check(PastSay.Headline(new() { B(2, "crash", "Chrome crashed") }) == "Chrome crashed.", "one thing"); Check(PastSay.Lasted(40) == "a minute" && PastSay.Lasted(1500) == "25 minutes" && PastSay.Lasted(3 * 3600) == "3 hours" && PastSay.Lasted(3 * 86400) == "3 days", "how long");

        var now = new DateTime(2026, 12, 29, 9, 30, 0); double U(DateTime d) => new DateTimeOffset(d).ToUnixTimeSeconds();
        var asks = PastSay.Asks(new() { B(U(now.AddHours(-9)), "away", PastSay.Left), B(U(now.AddHours(-1)), "away", PastSay.Back), B(U(now.AddDays(-2)), "crash", "Chrome crashed") }, now);
        Check(string.Join(",", asks.Select(a => a.Id)) == "away,night,crash,hour" && asks[0].From == U(now.AddHours(-9)) && PastSay.At(asks[1].From).Hour == 22 && PastSay.At(asks[1].To) == now.Date.AddHours(6), "what people ask about"); Check(PastSay.At(PastSay.Asks(new(), now.Date.AddHours(2))[0].To) == now.Date.AddDays(-1).AddHours(6), "at two in the morning, last night is the one before");

        var f = Path.Combine(Path.GetTempPath(), "triage-past-" + Guid.NewGuid().ToString("N")[..8]); var log = new PastLog(f); (string, string) A(string n) => (n, n); const double t0 = 1_800_000_000;
        log.Take(new[] { A("Chrome") }, 1, t0); log.Take(new[] { A("Chrome"), A("Slack") }, 1, t0 + 5); log.Take(new[] { A("Slack") }, 1, t0 + 10); log.Take(new[] { A("Chrome"), A("Slack") }, 1, t0 + 15); log.Take(new[] { A("Slack") }, 1, t0 + 20); log.Take(new[] { A("Slack") }, 1, t0 + 25);
        var got = log.Since(0); Check(got.Select(b => b.Title).SequenceEqual(new[] { "Slack opened", "Chrome closed" }), "opened and closed, and not when one reading missed it: " + string.Join(", ", got.Select(b => b.Title)));
        for (var i = 30; i <= 700; i += 5) log.Take(new[] { A("Slack") }, i - 25, t0 + i); log.Take(new[] { A("Slack") }, 2, t0 + 705); got = log.Since(t0 + 26); var left = got.FirstOrDefault(b => b.Title == PastSay.Left) ?? log.Since(0).First(b => b.Title == PastSay.Left); Check(Math.Abs(left.T - (t0 + 25)) < 6 && log.Since(0).Last() is { Title: PastSay.Back } bk && bk.Detail == "After 11 minutes.", "stepped away, and came back: " + log.Since(0).Last());
        log.Take(new[] { A("Word") }, 1, t0 + 9000); Check(log.Since(t0 + 8000).Count == 0, "after a sleep nothing is guessed"); Check(new PastLog(f).Since(0).Count == log.Since(0).Count, "kept"); log.Forget(); Check(log.Since(0).Count == 0, "and forgotten");
        Check(PastReader.Busy(new() { new(1, 70, 1, 1, 90, "A"), new(2, 130, 1, 1, 90, "Chrome"), new(3, 140, 1, 1, 90, "B"), new(4, 80, 1, 1, 90, "B"), new(5, 125, 1, 1, 90, null) }).Select(b => b.T).SequenceEqual(new double[] { 2, 5 }), "each busy stretch once");

        static string E(string provider, int id, string data, string at = "2026-12-29T03:12:00.0000000Z") => $"<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><System><Provider Name='{provider}'/><EventID>{id}</EventID><TimeCreated SystemTime='{at}'/></System>{data}</Event>";
        static string D(params (string n, string v)[] l) => "<EventData>" + string.Concat(l.Select(x => $"<Data{(x.n.Length > 0 ? $" Name='{x.n}'" : "")}>{x.v}</Data>")) + "</EventData>";
        Beat P(string xml) => PastReader.Parse(xml).Single();
        Check(P(E("Microsoft-Windows-Kernel-General", 12, D(("StartTime", "x")))) is { Kind: "power", Title: "The PC started up" } && PastReader.Parse("nonsense <").Count == 0 && PastReader.Parse(E("Whoever", 12, "")).Count == 0, "started up");
        Check(P(E("Microsoft-Windows-Kernel-Power", 42, D(("Reason", "7")))).Detail.StartsWith("Nobody"), "why it slept"); var two = PastReader.Parse(E("Microsoft-Windows-Kernel-Power", 107, D()) + E("Microsoft-Windows-Power-Troubleshooter", 1, D(("WakeSourceType", "5"), ("WakeSourceText", "USB Mouse")), "2026-12-29T03:12:20Z")); Check(two.Count == 1 && two[0].Detail == "By USB Mouse.", "why it woke, once");
        Check(P(E("User32", 1074, D(("param1", @"C:\Windows\System32\MoUsoCoreWorker.exe (PC)"), ("param2", "PC"), ("param3", "Operating System: Service pack (Planned)"), ("param4", "x"), ("param5", "restart"), ("param6", ""), ("param7", @"NT AUTHORITY\SYSTEM")))) is { Title: "The PC was told to restart" } r && r.Detail == "By MoUsoCoreWorker, for SYSTEM. Operating System: Service pack (Planned).", "who restarted it");
        Check(P(E("Microsoft-Windows-WindowsUpdateClient", 19, D(("updateTitle", "KB1")))) is { Kind: "change", Detail: "KB1" } && P(E("Service Control Manager", 7045, D(("ServiceName", "Foo"), ("ImagePath", @"C:\foo.exe")))).Title.EndsWith("Foo") && P(E("MsiInstaller", 1033, D(("", "Git"), ("", "2.5"), ("", "1033")))) is { Title: "Git was installed", Detail: "Version 2.5." }, "what was installed");
        Check(PastReader.Parse(E("Service Control Manager", 7040, D(("param1", "BITS"), ("param2", "demand start"), ("param3", "auto start"), ("param4", "BITS")))).Count == 0 && P(E("Service Control Manager", 7040, D(("param1", "Foo"), ("param2", "demand start"), ("param3", "auto start"), ("param4", "Foo")))).Title.StartsWith("Foo was set"), "set to start by itself, and not Windows' own back and forth");
        string S(string from) => $"<UserData><EventXML xmlns='Event_NS'><User>PC\\alex</User><SessionID>2</SessionID><Address>{from}</Address></EventXML></UserData>"; Check(P(E("Microsoft-Windows-TerminalServices-LocalSessionManager", 21, S("203.0.113.9"))) is { Kind: "in", Title: "Somebody signed in from 203.0.113.9" } && P(E("Microsoft-Windows-TerminalServices-LocalSessionManager", 21, S("LOCAL"))) is { Kind: "away", Title: "alex signed in" }, "who signed in, and from where");
        var key = "ghp" + "_" + string.Concat(Enumerable.Range(0, 36).Select(i => "aB3dE5gH7jK9"[i * 7 % 12])); Check(P(E("Microsoft-Windows-Sysmon", 1, D(("Image", @"C:\a\git.exe"), ("CommandLine", $"git push {key}"), ("ParentImage", @"C:\b\cmd.exe")))) is { Kind: "run", Title: "git ran" } g && !g.Detail.Contains(key) && g.Detail.EndsWith("Started by cmd."), "a program, with the key in it hidden");
        if (!OperatingSystem.IsWindows()) { Console.WriteLine(bad == 0 ? "rewind: all good" : $"rewind: {bad} bad"); return bad; }

        var w = System.Diagnostics.Stopwatch.StartNew(); var real = PastReader.Read(Time.Now - 7 * 86400, Time.Now, out var shut); Console.WriteLine($"     {real.Count} in {w.ElapsedMilliseconds} ms, shut: {string.Join(",", shut)}; {string.Join(", ", real.GroupBy(b => b.Kind).Select(k => $"{k.Key} {k.Count()}"))}"); foreach (var b in real.Where(b => b.Kind != "run").TakeLast(12)) Console.WriteLine($"       {PastSay.At(b.T):MM-dd HH:mm:ss} {b.Kind} | {b.Title} | {(b.Detail.Length > 110 ? b.Detail[..110] : b.Detail)}");
        Check(real.Any(b => b.Title == "The PC started up"), "this PC started up in the last week"); Check(real.All(b => b.Title.Trim().Length > 3 && !b.Title.Contains("  ") && !b.Title.EndsWith(": ")), "every line says something"); Console.WriteLine("     " + PastSay.Headline(real)); Console.WriteLine(bad == 0 ? "rewind: all good" : $"rewind: {bad} bad"); return bad;
    }
}
