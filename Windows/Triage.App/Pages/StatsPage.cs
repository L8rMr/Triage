using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using Triage.Guard;
using Triage.Remote;

namespace Triage.App;

/// Starts the counting behind Your Stats, and brings in what other parts of Triage already keep.
static class Stats
{
    static System.Threading.Timer? timer; static double crashesAt; static List<DateTime> crashes = new(); static readonly object gate = new();
    public static void Start()
    {
        var t = new Tally(Store.PathOf("stats.json"));
        if (t.Fresh) try { t.Remember((Store.Load<List<RemoteEvent>>("remote-log.json") ?? new()).OrderBy(e => e.T).Select(e => (e.Device, e.Action, e.T))); } catch { }
        Tally.Shared = t;
        timer = new System.Threading.Timer(_ => Fill(), null, 60_000, 600_000);
        AppDomain.CurrentDomain.ProcessExit += (_, _) => t.Save();
    }
    /// Not on the window's thread: reading Windows' crash history takes a few seconds, so that's at most once an hour.
    public static void Fill()
    {
        if (Tally.Shared is not { } t) return;
        lock (gate) try
        {
            if (Time.Now - crashesAt > 3600) { crashesAt = Time.Now; crashes = Crashes.Read().Select(c => c.When).ToList(); }
            t.Fill(HealthLog.Shared.Samples, AppTime.Shared.Days, GuardLog.Shared.Since(Time.Now - 14 * 86400).Select(e => (e.At, e.Said)), crashes);
        }
        catch (Exception e) { Store.Trouble("adding up stats", e); }
    }
}

/// Your Stats: what Triage did, by day, week, month, and year.
public sealed class StatsPage : PageBase
{
    static Tally? made; readonly Tally? tally = Demo.On ? made ??= Tally.Sample(Demo.Now) : Tally.Shared;
    static string span = "week"; static string picked = "space.deleted"; int back;
    public StatsPage(Shell s) : base(s) { Loaded += (_, _) => { if (!Demo.On) Task.Run(Stats.Fill).ContinueWith(_ => { if (IsLoaded) RenderKeepingScroll(); }, TaskScheduler.FromCurrentSynchronizationContext()); }; }
    static DateTime Now => Demo.On ? Demo.Now : DateTime.Now;
    public void Show(string to) { span = to; back = 0; Render(); }

    protected override UIElement Build()
    {
        var tabs = Ui.Segments(new List<(string, string)> { ("day", "Day"), ("week", "Week"), ("month", "Month"), ("year", "Year"), ("all", "All") }, span, Show);
        if (tally == null) return ToolPages.Page("stats", "Nothing to count yet.", null, null, Array.Empty<UIElement?>());
        var p = Tally.Period(span, back, Now); return ToolPages.Page("stats", tally.Headline(p), null, tabs, Body(tally, p));
    }

    IEnumerable<UIElement?> Body(Tally t, Span_ p)
    {
        var s = Tally.All.First(x => x.Id == picked);
        if (span != "all")
        {
            var first = Enumerable.Range(0, 2000).First(b => b == 1999 || string.CompareOrdinal(Tally.Period(span, b, Now).From, t.First) <= 0);
            void To(int b) { back = Math.Clamp(b, 0, Math.Max(first, 0)); RenderKeepingScroll(); }
            var n = Tally.Bars(span); var end = back - back % n;       // the chart turns a whole page at a time, so its bars don't slide about
            var bars = Enumerable.Range(0, n).Select(i => Tally.Period(span, end + n - 1 - i, Now)).Select(x => (x.Short, t.Sum(s, x))).ToList();
            var step = Ui.H(6); if (back < first) step.Children.Add(Ui.Btn("Earlier", () => To(back + 1))); if (back > 0) step.Children.Add(Ui.Btn("Later", () => To(back - 1)));
            yield return Ui.Row(Ui.T(p.Name, 15, FontWeights.SemiBold), step);
            yield return Ui.Section($"{Name(s)} by {span}", bars.Any(b => b.Item2 > 0) ? $"The most was {Tally.Say(s, bars.Max(b => b.Item2))}." : "Nothing yet. Pick anything below to see it here.", Ui.Bars(bars, "cpu", 130));
        }
        yield return Ui.Grid(330, 28, Tally.Groups.Select(g => Ui.Section(g, null, Ui.Rows(Tally.All.Where(x => x.Group == g).Select(x => Line(t, x, p))))));
        var began = DateTime.TryParseExact(t.Began, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d) ? d.ToString("MMMM d, yyyy") : t.Began;
        yield return Ui.Note($"Counting since {began}. Heart rate, screen time, and crashes go back a little further. Only numbers are kept, never names or what's in anything, and they stay on this PC.");
        yield return Ui.Btn("Start Over…", () => { if (!Demo.On && Ui.Confirm("Start counting from zero?", "Everything counted so far goes. You can't undo this.", "Start Over", "Your Stats", danger: true)) { t.StartOver(); back = 0; Render(); } }).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left);
    }
    /// "Quit" says enough under Apps, and not above a chart.
    static string Name(Stat s) => s.Id switch { "apps.quit" => "Apps quit", "apps.forced" => "Apps force quit", "apps.gone" => "Apps uninstalled", "files.copied" => "Files copied", "files.moved" => "Files moved", "files.renamed" => "Files renamed", "files.made" => "Files converted", "phone.time" => "Time a phone was connected", _ => s.Name };

    UIElement? Line(Tally t, Stat s, Span_ p)
    {
        var v = t.Sum(s, p); string? hint = null;
        if (span != "all") { var before = Tally.Period(span, back + 1, Now); var was = t.Sum(s, before); if (was > 0) hint = $"{before.Name}: {Tally.Say(s, was)}"; }
        var on = s.Id == picked && span != "all";
        return Ui.Item(null, s.Name, hint, Ui.T(Tally.Say(s, v), 13, on ? FontWeights.SemiBold : null, v > 0 ? null : Look.Secondary), span == "all" ? null : () => { picked = s.Id; RenderKeepingScroll(); });
    }
}
