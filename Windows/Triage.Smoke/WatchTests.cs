namespace Triage;

/// The rules for alerts you pick yourself. The Mac runs the same cases (WatchRules.selfCheck).
public static class WatchTests
{
    public static int Run()
    {
        var bad = 0;
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} alerts: {what}"); if (!ok) bad++; }
        WatchKind K(string id) => WatchKind.Of(id)!;
        // feeds a value every `every` seconds for `secs`; answers when it told you
        List<double> Feed(WatchState s, WatchKind k, int limit, int mins, ref double t, double secs, double every, Func<double, double?> v)
        {
            var told = new List<double>(); var from = t;
            for (; t < from + secs; t += every) if (s.Step(t, v(t - from), k, limit, mins)) told.Add(t - from);
            return told;
        }
        foreach (var every in new[] { 1.5, 5, 30 })
        {
            double t = 1_000_000; var s = new WatchState();
            var a = Feed(s, K("cpu"), 90, 5, ref t, 3600, every, _ => 97);
            Check(a.Count == 1 && a[0] is >= 300 and <= 331, $"busy for an hour, read every {every} s: told once, at {(a.Count > 0 ? a[0] : -1):0} s");
            Check(Feed(s, K("cpu"), 90, 5, ref t, 600, every, _ => 10).Count == 0, "quiet while it's calm");
            var b = Feed(s, K("cpu"), 90, 5, ref t, 1200, every, _ => 97);
            Check(b.Count == 1 && b[0] is >= 295 and <= 400, "busy again after a calm stretch: told again");
        }
        {
            double t = 1_000_000; var s = new WatchState();
            Check(Feed(s, K("cpu"), 90, 5, ref t, 290, 5, _ => 100).Count == 0, "4 minutes 50 isn't 5");
            Check(Feed(s, K("cpu"), 90, 5, ref t, 200, 5, _ => 5).Count == 0 && s.Since == null, "calm in between starts the count over");
            s = new(); t = 2_000_000;
            var a = Feed(s, K("cpu"), 90, 5, ref t, 420, 1.5, x => x % 60 < 1.5 ? 80 : 100);
            Check(a.Count == 1, "one lower reading a minute doesn't hide a busy processor");
            s = new(); t = 3_000_000;
            Check(Feed(s, K("cpu"), 90, 5, ref t, 3600, 5, x => x % 120 < 60 ? 100 : 20).Count == 0, "a minute on, a minute off isn't 5 minutes over");
            s = new(); t = 4_000_000;
            Feed(s, K("cpu"), 90, 1, ref t, 70, 5, _ => 100); Feed(s, K("cpu"), 90, 1, ref t, 120, 5, _ => 0);
            var again = Feed(s, K("cpu"), 90, 1, ref t, 3600, 5, x => x % 300 < 150 ? 100 : 0);
            Check(again.Count is 1 or 2 && again[0] >= 30 * 60 - 200, $"coming and going: never twice in half an hour ({string.Join(", ", again.Select(x => $"{x:0}"))} s)");
            s = new(); t = 5_000_000;
            Feed(s, K("cpu"), 90, 5, ref t, 200, 5, _ => 100); t += 8 * 3600;
            Check(Feed(s, K("cpu"), 90, 5, ref t, 200, 5, _ => 100).Count == 0, "a night asleep doesn't count as busy");
            t -= 7200; Check(Feed(s, K("cpu"), 90, 5, ref t, 200, 5, _ => 100).Count == 0 && Feed(s, K("cpu"), 90, 5, ref t, 200, 5, _ => 100).Count == 1, "the clock going back an hour or two only starts the count over");
        }
        {
            double t = 1_000_000; var s = new WatchState();
            Check(Feed(s, K("disk"), 10, 0, ref t, 5, 5, _ => 9.4).Count == 1, "under 10 GB: told at once");
            Check(Feed(s, K("disk"), 10, 0, ref t, 86_400, 60, _ => 9.1).Count == 0, "still under a day later: not again");
            Feed(s, K("disk"), 10, 0, ref t, 60, 5, _ => 11); Check(Feed(s, K("disk"), 10, 0, ref t, 60, 5, _ => 9.9).Count == 0, "hovering around 10 GB isn't news");
            Feed(s, K("disk"), 10, 0, ref t, 60, 5, _ => 30); Check(Feed(s, K("disk"), 10, 0, ref t, 60, 5, _ => 8).Count == 1, "freed up, then full again: told again");
            var after = new WatchState { Told = true, ToldAt = t }; t += 3600;
            Check(Feed(after, K("disk"), 10, 0, ref t, 60, 5, _ => 8).Count == 0, "restarting Triage doesn't repeat it");
            s = new();
            Check(Feed(s, K("battery"), 20, 0, ref t, 60, 5, _ => null).Count == 0 && Feed(s, K("battery"), 20, 0, ref t, 60, 5, _ => 19.6).Count == 1, "battery: only when it isn't plugged in");
            Feed(s, K("battery"), 20, 0, ref t, 7200, 5, _ => null); Check(Feed(s, K("battery"), 20, 0, ref t, 60, 5, _ => 12).Count == 1, "charged a while, then low again: told again");
            s = new(); Check(Feed(s, K("hot"), 2, 2, ref t, 300, 5, _ => 1).Count == 0 && Feed(s, K("hot"), 2, 2, ref t, 300, 5, _ => 3).Count == 1, "warm isn't hot, very hot is");
            s = new(); Check(Feed(s, K("net"), 1, 2, ref t, 600, 30, _ => 1).Count == 1 && Feed(s, K("net"), 1, 2, ref t, 60, 30, _ => 0).Count == 0 && !s.Told, "internet down for 2 minutes, then back");
            s = new(); Check(!s.Step(1, double.NaN, K("cpu"), 90, 0) && !s.Step(2, double.PositiveInfinity, K("cpu"), 90, 0), "nonsense readings say nothing");
        }
        {
            foreach (var k in WatchKind.All)
            {
                Check((k.Limits.Length == 0 || k.Limits.Contains(k.Limit)) && (k.Minutes.Length == 0 || k.Minutes.Contains(k.For)), $"{k.Id}: starts on a choice it offers");
                var (ti, m) = WatchWords.Alert(k, k.Limit + 1, k.Limit, k.For, new("Google Chrome", "62%"), "PC");
                Check(ti.Length is > 0 and <= 80 && m.Length is > 0 and <= 240 && !m.Contains("  "), $"{k.Id}: “{ti}” “{m}”");
            }
            Check(WatchWords.Alert(K("cpu"), 95, 90, 1, null, "PC") == ("Processor over 90% for 1 minute", "No single app stands out: it's spread across many."), "one minute, no app");
            Check(WatchWords.Alert(K("battery"), 19.6, 20, 0, null, "Mac", 95).message == "About 1 hour and 35 minutes left, and it isn't plugged in.", "battery time left");
            Check(WatchWords.Alert(K("battery"), 19.6, 20, 0, null, "Mac").title == "Battery at 19%", "battery rounds down");
            Check(WatchWords.Alert(K("disk"), 9.44, 10, 0, null, "PC").title == "Only 9.4 GB of space left", "disk");
            var noon = new DateTime(2026, 12, 22, 15, 2, 0);
            Check(WatchWords.Back(12 * 60 + 10, noon) == ("The internet is back", "It was down for 12 minutes, from 3:02 PM."), "back again");
            Check(WatchWords.Late("x", 0, 60, noon) == "x" && WatchWords.Late("x", 0, 600, noon) == "At 3:02 PM: x", "a late alert says when it happened");
            var l = Enumerable.Range(0, 15).Select(i => new WatchPost { Id = $"{i}", At = 100_000 - i * 3600 });
            var f = WatchPost.Fresh(l, 100_000);
            Check(f.Count == 10 && f[^1].Id == "0" && WatchPost.Fresh(l, 100_000 + 13 * 3600).Count == 0, "waiting alerts: the newest ten, nothing older than 12 hours");
        }
        return bad;
    }
}
