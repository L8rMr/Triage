using System.Globalization;
using Triage;

/// Your Stats: counting, putting back, days that add up to weeks, months, and years. The Mac has the same cases (TallyCheck.swift).
static class TallyTests
{
    public static int Run()
    {
        var bad = 0; void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} stats: {what}"); if (!ok) bad++; }
        var us = new CultureInfo("en-US"); var now = new DateTime(2026, 12, 30, 15, 0, 0); Stat S(string id) => Tally.All.First(s => s.Id == id); double T(DateTime d) => new DateTimeOffset(d).ToUnixTimeMilliseconds() / 1000.0;
        Check(Tally.All.Select(s => s.Id).Distinct().Count() == Tally.All.Length && Tally.Groups.Length == 6, $"{Tally.All.Length} things to count, in {Tally.Groups.Length} groups");

        Span_ P(string s, int b) => Tally.Period(s, b, now, us);
        Check(P("day", 0) is { From: "2026-12-30", To: "2026-12-30", Name: "Today" } && P("day", 1).Name == "Yesterday" && P("day", 2).Name == "Dec 28" && P("day", 400).Name == "Nov 25, 2025", "days: " + P("day", 400).Name);
        Check(P("week", 0) is { From: "2026-12-27", To: "2027-01-02", Name: "This week" } && P("week", 2).Name == "Dec 13 to 19" && P("week", 4).Name == "Nov 29 to Dec 5" && P("week", 52).Name.Contains("2025"), "weeks, over a new year: " + P("week", 52).Name);
        Check(Tally.Period("week", 0, now, new CultureInfo("de-DE")).From == "2026-12-28", "a week starts on Monday where it does");
        Check(P("month", 0) is { From: "2026-12-01", To: "2026-12-31" } && P("month", 10) is { From: "2026-02-01", To: "2026-02-28", Name: "February" } && P("month", 12).Name == "December 2025", "months"); Check(P("year", 0) is { From: "2026-01-01", To: "2026-12-31", Name: "This year" } && P("year", 2).Name == "2024", "years");
        Check(Tally.Period("month", 1, new DateTime(2026, 3, 31), us).From == "2026-02-01" && Enumerable.Range(0, 60).All(b => Tally.Period("day", b, new DateTime(2026, 3, 31), us).From == Tally.Day(new DateTime(2026, 3, 31).AddDays(-b))), "the end of March, and the clocks changing");

        var t = new Tally(null, now); t.Add("apps.quit", 2, now); t.Add("apps.quit", 3, now.AddDays(-1)); t.Add("apps.quit", 5, now.AddDays(-20)); t.Add("apps.quit", 7, now.AddDays(-200)); t.Add("apps.quit", 11, now.AddYears(-1)); var q = S("apps.quit");
        Check(t.Sum(q, P("day", 0)) == 2 && t.Sum(q, P("day", 1)) == 3 && t.Sum(q, P("week", 0)) == 5 && t.Sum(q, P("month", 0)) == 10 && t.Sum(q, P("year", 0)) == 17 && t.Sum(q, P("year", 1)) == 11 && t.Sum(q, P("all", 0)) == 28, "days add up to weeks, months, years, and all of it");
        t.Add("ai.secs", 10, now); t.Add("ai.n", 1, now); t.Add("ai.secs", 50, now.AddDays(-1)); t.Add("ai.n", 1, now.AddDays(-1)); t.AtLeast("space.biggest", 5, "2026-12-30"); t.AtLeast("space.biggest", 9, "2026-12-29"); t.AtLeast("space.biggest", 4, "2026-12-29");
        Check(t.Sum(S("ai.secs"), P("week", 0)) == 30 && t.Sum(S("space.biggest"), P("week", 0)) == 9 && t.Sum(S("ai.secs"), P("year", 3)) == 0, "an average, and a record"); t.Add("x", double.NaN); t.Add("space.deleted", -50, now); Check(t.Sum(S("space.deleted"), P("day", 0)) == 0, "never below nothing");

        // the app's own way in
        Tally.Count("apps.quit"); Check(Tally.Shared == null, "nothing is counted until the app starts it"); var today = Tally.Period("day", 0, DateTime.Now);
        try
        {
            var a = Tally.Shared = new Tally(null); Tally.Deleted(2e9); Tally.Deleted(1e9); Tally.PutBack(1e9, 1); Tally.Answered("allow", 12); Tally.Answered("deny", 8); Tally.Answered("choose", 99999);
            Check(a.Sum(S("space.deleted"), today) == 2e9 && a.Sum(S("space.files"), today) == 1 && a.Sum(S("space.biggest"), today) == 2e9, "deleted, and put back"); Check(a.Sum(S("ai.yes"), today) == 1 && a.Sum(S("ai.no"), today) == 1 && a.Sum(S("ai.other"), today) == 1 && a.Sum(S("ai.secs"), today) == 10, "answers, and how long they took");
            var den = Path.Combine(Path.GetTempPath(), "triage-tally-" + Guid.NewGuid().ToString("N")[..8]); Directory.CreateDirectory(den);
            try
            {
                var f = Path.Combine(den, "a.txt"); File.WriteAllText(f, new string('x', 5000)); var n0 = a.Sum(S("space.files"), today); Cleaner.Remove(f, true); Directory.CreateDirectory(Path.Combine(den, "c")); File.WriteAllText(Path.Combine(den, "c", "b"), new string('x', 3000)); Cleaner.Remove(Path.Combine(den, "c"), true);
                Check(a.Sum(S("space.deleted"), today) == 2e9 + 8000 && a.Sum(S("space.files"), today) == n0 + 2, "a cache cleared, counted by what really went");
                if (!OperatingSystem.IsWindows()) { File.WriteAllText(f, "12345"); Platform.Recycle(f); Check(a.Sum(S("space.deleted"), today) == 2e9 + 8005, "into the bin"); File.WriteAllText(f, "12345"); Platform.Unmake(f); Check(a.Sum(S("space.deleted"), today) == 2e9 + 8005, "undoing a copy isn't deleting"); }
                File.WriteAllText(f, "1"); var plan = BatchRename.Plan(new() { f }, "b", "", "", false, "keep", 1, 1); Tally.Shared = a; var r = BatchRename.Apply(plan); Check(a.Sum(S("files.renamed"), today) == r.renamed, "renamed");
                var file = Path.Combine(den, "stats.json"); var k = new Tally(file, now); k.Add("apps.quit", 4, now); k.Save(); var again = new Tally(file); Check(!again.Fresh && k.Fresh && again.Sum(q, P("day", 0)) == 4 && again.Began == "2026-12-30", "remembered"); File.WriteAllText(file, "{broken"); var hurt = new Tally(file); Check(hurt.Fresh && File.Exists(file + ".damaged"), "a damaged file is kept, not written over"); again.StartOver(); Check(new Tally(file).Sum(q, P("all", 0)) == 0, "starting over");
            }
            finally { Directory.Delete(den, true); }
        }
        finally { Tally.Shared = null; }

        // the activity log
        var l = new Tally(null, now); var at = T(now); l.Log("Phone", "Connected", at); l.Log("Phone", "Connected", at + 10); l.Log("Phone", "Disconnected", at + 60); l.Log("Phone", "Started remote desktop", at + 70); l.Log("Phone", "Picked up remote desktop on its new connection", at + 80); l.Log("Phone", "Ended remote desktop", at + 100); l.Log("Phone", "Disconnected · asleep", at + 600); l.Log("Phone", "Disconnected", at + 700); l.Log("Phone", "Sent ~/a.txt from the iPhone", at); l.Log("Phone", "Opened ~/a.txt on the iPhone", at); l.Log("Phone", "Opened Safari", at);
        Check(l.Sum(S("phone.time"), P("day", 0)) == 600 && l.Sum(S("desk.time"), P("day", 0)) == 30 && l.Sum(S("desk.n"), P("day", 0)) == 1 && l.Sum(S("phone.in"), P("day", 0)) == 1 && l.Sum(S("phone.out"), P("day", 0)) == 1, "a phone's visit, once, over two connections");
        var o = new Tally(null, now); o.Remember(new[] { ("AI alert", "Done (push)", at - 90000), ("AI alert", "Done (through iCloud)", at - 89998), ("AI alert", "Next", at), ("Phone", "Sent ~/b from the iPhone (×3)", at), ("Phone", "Connected", at) }); o.Log("Phone", "Disconnected", at + 50);
        Check(o.Sum(S("ai.sent"), P("day", 0)) == 1 && o.Sum(S("ai.sent"), P("day", 1)) == 1 && o.Sum(S("phone.in"), P("day", 0)) == 3 && o.Sum(S("phone.time"), P("day", 0)) == 0, "what the log still knew");
        for (var i = 0; i < 2; i++) o.Fill(new[] { new HealthSample(at, 60, 1, 1, 90, null), new HealthSample(at + 60, 80, 1, 1, 90, null) }, new[] { ("2026-12-30", 7200.0) }, new[] { (at, "stopped"), (at, "approved"), (at, "denied") }, new[] { now, now.AddDays(-3) });
        Check(o.Sum(S("heart.sum"), P("day", 0)) == 70 && o.Sum(S("up.time"), P("day", 0)) == 120 && o.Sum(S("apps.time"), P("day", 0)) == 7200 && o.Sum(S("guard.stopped"), P("day", 0)) == 2 && o.Sum(S("crashes"), P("month", 0)) == 2, "what the rest of Triage keeps, never twice");

        Check(Tally.Time_(0) == "0 min" && Tally.Time_(42) == "42 sec" && Tally.Time_(3599) == "1 hr" && Tally.Time_(5400) == "1 hr 30 min" && Tally.Time_(500 * 3600) == "500 hr", "times in words");
        var h = new Tally(null, now); Check(h.Headline(P("day", 0)) == "Nothing to count today yet.", h.Headline(P("day", 0))); h.Add("apps.quit", 1, now); Check(h.Headline(P("day", 0)) == "1 app quit today.", h.Headline(P("day", 0))); h.Add("space.deleted", 3e9, now.AddDays(-17)); Check(h.Headline(P("week", 2)).EndsWith("deleted from Dec 13 to 19.") && h.Headline(P("day", 17)).EndsWith("deleted on Dec 13.") && h.Headline(P("month", 0)).EndsWith("deleted this month.") && h.Headline(P("all", 0)).EndsWith("deleted so far."), h.Headline(P("week", 2)));
        var s = Tally.Sample(now); Check(Tally.All.All(x => s.Sum(x, P("year", 0)) > 0), "the made-up one has something for everything");
        var wi = s.Wire("week", 1, now); var gs = (List<D>)wi["groups"]!; var rows = gs.SelectMany(g => (List<D>)g["rows"]!).ToList(); var bars = (double[])rows[0]["bars"]!;
        Check(gs.Count == 6 && rows.Count == 32 && (string)wi["name"]! == "Last week" && bars.Length == 12 && bars[10] == s.Sum(S("space.deleted"), Tally.Period("week", 1, now)) && ((int[])wi["at"]!)[10] == 1 && (bool)wi["more"]! && System.Text.Json.JsonSerializer.Serialize(wi).Length < 40000, "what a phone is sent");
        Check(!(bool)s.Wire("all", 5, now)["more"]! && (int)s.Wire("nonsense", -4, now)["back"]! == 0 && (int)s.Wire("week", 99999, now)["back"]! == s.Furthest("week", now) && Tally.Page("day", 15).Last() == 14 && string.CompareOrdinal(Tally.Period("week", s.Furthest("week", now), now).To, s.First) >= 0 && string.CompareOrdinal(Tally.Period("week", s.Furthest("week", now) + 1, now).To, s.First) < 0, "never past the first day, whatever it asks for");
        Console.WriteLine(bad == 0 ? "stats: all good" : $"stats: {bad} bad"); return bad;
    }
}
