using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using Triage.Past;

namespace Triage.App;

/// Rewind: pick a stretch of time, and see what the PC was doing.
public sealed class RewindPage : PageBase
{
    List<PastWindow>? asks; List<Beat>? beats; List<string> shut = new(); PastWindow? now; string find = "", show = "main"; bool busy, picking; DateTime day; double hour; Live? list; int turn;
    public RewindPage(Shell s) : base(s) { Loaded += (_, _) => { if (asks == null) Begin(); }; }
    static DateTime Clock => Demo.On ? Demo.Now : DateTime.Now;
    static double U(DateTime d) => new DateTimeOffset(d).ToUnixTimeMilliseconds() / 1000.0;
    void Begin()
    {
        day = Clock.Date; hour = Math.Max(0, Math.Floor(Clock.TimeOfDay.TotalHours * 4) / 4 - 0.5);
        if (Demo.On) { asks = PastSay.Asks(RewindDemo.Beats, Clock); beats = RewindDemo.Beats; now = asks.First(a => a.Id == "night"); Render(); return; }
        Task.Run(() => { var t = Time.Now; return PastSay.Asks(PastLog.Shared.Since(t - PastLog.Keep).Concat(Crashes.Read(14).Select(c => new Beat(U(c.When), "crash", c.Bad ? "The PC went down" : c.App))).ToList(), Clock); })
            .ContinueWith(t => { asks = t.IsCompletedSuccessfully ? t.Result : PastSay.Asks(new(), Clock); Look(asks[0]); }, TaskScheduler.FromCurrentSynchronizationContext());
    }
    void Look(PastWindow w)
    {
        now = w; if (Demo.On) { Render(); return; } busy = true; var mine = ++turn; Render();
        Task.Run(() => { var l = PastReader.Read(w.From, w.To, out var s); return (l, s); }).ContinueWith(t => { if (mine != turn) return; busy = false; (beats, shut) = t.IsCompletedSuccessfully ? t.Result : (new(), new()); Render(); }, TaskScheduler.FromCurrentSynchronizationContext());
    }
    void Pick() { picking = true; var at = day.AddHours(hour); Look(new("pick", $"Around {at:t}", U(at.AddMinutes(-30)), U(at.AddMinutes(30)))); }

    protected override UIElement Build()
    {
        if (asks == null || now is not { } w) return ToolPages.Page("rewind", "Looking at what happened.", null, null, new UIElement?[] { Ui.Waiting("Reading Windows' own logs") });
        var opts = asks.Select(a => (a.Id, a.Name)).ToList(); opts.Add(("pick", "Pick a time"));
        var body = new List<UIElement?> { new Adapt(narrow => Ui.Segments(opts, picking ? "pick" : w.Id, id => { if (id == "pick") Pick(); else { picking = false; Look(asks.First(a => a.Id == id)); } }).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left)) };
        if (picking)
        {
            var when = Ui.T(Words(day.AddHours(hour)), 14, FontWeights.SemiBold); when.VerticalAlignment = VerticalAlignment.Center; when.MinWidth = 190;
            body.Add(Ui.H(12, Ui.Btn("Day Before", () => { day = day.AddDays(-1); Pick(); }), day < Clock.Date ? Ui.Btn("Day After", () => { day = day.AddDays(1); Pick(); }) : null!, when,
                Ui.Slide(0, 23.75, hour, v => day.AddHours(v).ToString("t"), v => { hour = v; when.Text = Words(day.AddHours(v)); }, 320, "Time of day", v => { hour = v; Pick(); }, 0.25)).Also(h => h.Margin = new Thickness(0, 14, 0, 0)));
        }
        var span = $"{Words(PastSay.At(w.From))} to {(PastSay.At(w.From).Date == PastSay.At(w.To).Date ? PastSay.At(w.To).ToString("t") : Words(PastSay.At(w.To)))}";
        if (busy) { body.Add(new Border { Height = 18 }); body.Add(Ui.Waiting("Reading Windows' own logs")); return ToolPages.Page("rewind", "Looking at what happened.", span, null, body); }
        var field = Ui.Field(find, "Filter", 140); Aid.SetSign(field, "filter"); field.TextChanged += (_, _) => { find = field.Text; list?.Refresh(); };
        list = new Live(Lines, 0, false); body.Add(list);
        return ToolPages.Page("rewind", PastSay.Headline(In), span, Ui.H(8, field, Ui.Segments(new List<(string, string)> { ("main", "What mattered"), ("all", "Everything") }, show, v => { show = v; list?.Refresh(); })), body);
    }
    static string Words(DateTime d) => (d.Date == Clock.Date ? "Today" : d.Date == Clock.Date.AddDays(-1) ? "Yesterday" : d.ToString("dddd, MMM d")) + ", " + d.ToString("t");
    List<Beat> In => (beats ?? new()).Where(b => now is { } w && b.T >= w.From && b.T <= w.To).ToList();

    UIElement Lines()
    {
        var v = new StackPanel(); var q = find.Trim(); var all = In; var l = PastSay.Fold(all.Where(b => show == "all" || q.Length > 0 || b.Weight >= 2)).Where(b => q.Length == 0 || b.Title.Contains(q, StringComparison.OrdinalIgnoreCase) || b.Detail.Contains(q, StringComparison.OrdinalIgnoreCase)).ToList();
        if (HealthLog.Shared.Samples is { } h && !Demo.On && h.Where(s => now is { } w && s.T >= w.From && s.T <= w.To).Select(s => (s.T, s.Bpm)).ToList() is { Count: > 3 } pts) v.Children.Add(Ui.Section("Heart rate", null, Ui.Area(pts, "heart", null, null, 70)));
        if (l.Count == 0) v.Children.Add(Ui.Note(q.Length > 0 ? "Nothing in this stretch matches that." : all.Count > 0 ? "Nothing that matters. Everything shows the small things too." : "Nothing was written down for this stretch. The PC may have been off, or Triage wasn't open."));
        foreach (var g in l.Take(500).GroupBy(b => PastSay.At(b.T) is var d ? new DateTime(d.Year, d.Month, d.Day, d.Hour, 0, 0) : default)) v.Children.Add(Ui.Section(Words(g.Key), null, Ui.Rows(g.Select(b => (UIElement?)Ui.Setting(b.Title, b.Detail.Length > 0 ? b.Detail : null, Ui.T(PastSay.At(b.T).ToString("T"), 12, color: b.Weight >= 7 ? Look.Warn : Look.Secondary))))));
        if (l.Count > 500) v.Children.Add(Ui.Note($"And {l.Count - 500:N0} more. Type in the filter to find one."));
        var end = Ui.H(8, Ui.Btn("Copy All", () => { ClipboardStore.Shared.CopyText(PastSay.Text(l)); Shell.Toast("Copied."); }), Ui.Btn("Forget", () => { if (Demo.On || !Ui.Confirm("Forget what Triage wrote down?", "When apps opened and closed, and when you came and went. Windows' own logs stay.", "Forget", "Rewind", danger: true)) return; PastLog.Shared.Forget(); Begin(); }).Also(b => b.ToolTip = "Only what Triage wrote down. Windows' own logs stay.")); end.HorizontalAlignment = HorizontalAlignment.Left;
        v.Children.Add(Ui.Section("Where this comes from", "Windows' own logs, plus what Triage writes down while it's open. It keeps two weeks, on this PC only." + (shut.Count > 0 ? $" {string.Join(", ", shut)} is on this PC too, but only an administrator can read it." : ""), Ui.Check("Write down when apps open and close, and when you come and go", PastLog.On, on => PastLog.On = on), end));
        return v;
    }
}

/// The made-up night in the pictures.
static class RewindDemo
{
    static double At(int days, int h, int m, int s = 0) => new DateTimeOffset(Demo.Now.Date.AddDays(days).AddHours(h).AddMinutes(m).AddSeconds(s)).ToUnixTimeSeconds();
    public static readonly List<Beat> Beats = new()
    {
        new(At(-1, 22, 14), "away", PastSay.Left), new(At(-1, 22, 31), "agent", "Claude Code started in website", "Add the sign-up page"), new(At(-1, 23, 2), "agent", "Your phone got an alert", "Claude Code is finished"), new(At(-1, 23, 40), "power", "The PC went to sleep", "Nobody had used it for a while."),
        new(At(0, 3, 12, 4), "power", "The PC woke up", "A timer: Windows Update."), new(At(0, 3, 14, 40), "change", "Windows installed an update", "2026-12 Cumulative Update for Windows 11 (KB5072033)"), new(At(0, 3, 21), "power", "The PC was told to restart", "By MoUsoCoreWorker, for SYSTEM."), new(At(0, 3, 23, 9), "power", "The PC started up"), new(At(0, 3, 26), "busy", "The PC was working hard", "128 bpm. Antimalware Service was using the most."), new(At(0, 3, 58), "power", "The PC went to sleep", "Nobody had used it for a while."),
        new(At(0, 7, 5), "power", "The PC woke up", "By a device."), new(At(0, 7, 6), "away", PastSay.Back, "After 9 hours."), new(At(0, 7, 8), "app", "Google Chrome opened"),
    };
}
