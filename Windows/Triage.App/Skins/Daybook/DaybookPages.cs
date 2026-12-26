using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class DaybookSkin
{
    public override IReadOnlyList<Extra> Extras { get; } = new[] { new Extra("line", "A line a day", "One line on Home, in your own hand. It stays on this PC."), new Extra("drawings", "Drawings", "The stickers and stems on the pages.") };
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), ToolsHub t => Hub(t), _ => base.Takeover(page) };

    // MARK: Home: today's page

    /// Four corners and the pulse across the middle; on one page they follow each other.
    static UIElement Day(Func<bool, FrameworkElement> a, Func<bool, FrameworkElement> b, PulseSize size, double tall, double top, Func<bool, FrameworkElement> c, Func<bool, FrameworkElement> d, Func<bool, bool>? skipB = null) => new Adapt(narrow =>
    {
        var pulse = Ui.Pulse(size); pulse.Height = tall; if (narrow) { pulse.Margin = new Thickness(0, 6, 0, 18); var v = new StackPanel(); v.Children.Add(Gap(a(true), 40, 28, 40)); if (size == PulseSize.Heart) v.Children.Add(Gap(b(true), 40, 16, 40)); v.Children.Add(pulse); v.Children.Add(Gap(c(true), 40, 0, 40)); if (size != PulseSize.Heart && skipB == null) v.Children.Add(Gap(b(true), 40, 20, 40)); v.Children.Add(Gap(d(true), 40, 22, 40, 24)); return Ui.Scroller(v); }
        var g = Cols(-1, -1); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto, MinHeight = top }); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition());
        At(g, Gap(a(false), 40, 28, 40, 6), 0); At(g, Gap(b(false), 40, 28, 40, 6), 1); pulse.Margin = new Thickness(0, 0, 0, 24); At(g, pulse, 0, 1); Grid.SetColumnSpan(pulse, 2); At(g, Gap(c(false), 40, 0, 40, 14), 0, 2); At(g, Gap(d(false), 40, 0, 40, 8), 1, 2);
        var f = new Fold(); Grid.SetColumnSpan(f, 2); Grid.SetRowSpan(f, 3); Panel.SetZIndex(f, -1); g.Children.Add(f); var s = Ui.Scroller(g); s.SizeChanged += (_, e) => g.MinHeight = e.NewSize.Height; return s;
    }, FoldAt);

    public override UIElement Home(HomePage h) => Day(n => Today(h), n => n ? new Border() : Now(h), PulseSize.Big, 96, 268, n => Glance(h, n), n => Garden(h, n));

    FrameworkElement Today(HomePage h)
    {
        var now = Vitals.Now; var v = new StackPanel(); v.Children.Add(Ui.H(14, Big($"{now.Day}"), Ui.V(0, Say(now.ToString("dddd, MMMM d"), 19, face: News, weight: FontWeights.Medium, line: 22), new Live(() => Say($"{Vitals.Now:h:mm tt}, week {ISOWeek.GetWeekOfYear(now)}", 13, c: T.Dim, line: 20)))).Also(x => x.Height = 60 * Grow));
        v.Children.Add(Gap(Title(HomePage.Greeting), 0, 20)); var need = h.Waiting; v.Children.Add(Gap(Taped(need.Count > 0 ? h.Sentence.TrimEnd('.') : "Nothing needs you", "Home", 0), 0, 18, 0, 4)); if (need.Count == 0) v.Children.Add(Say("Enjoy the page.", 14, c: T.Dim)); foreach (var n in need) v.Children.Add(NeedRow(n));
        if (Needs.Count > need.Count) v.Children.Add(Go("See All in Alerts", () => h.Shell.Go("tool:alerts")).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left)); if (h.Notices() is { Count: > 0 } notes) v.Children.Add(Rows(notes)); return v;
    }
    FrameworkElement Now(HomePage h) => Ui.V(0, Ui.Row(Bpm(""), Go("Heart", () => h.Shell.Go("heart"))), new Live(() => Say(HeartPage.Sentence, 22, face: News, weight: FontWeights.Normal, wrap: true)).Also(x => x.Margin = new Thickness(0, 24, 0, 24)), new System.Windows.Controls.Primitives.UniformGrid { Rows = 1, Margin = new Thickness(-14, 0, -4, 0) }.Also(u => { foreach (var a in h.Actions) u.Children.Add(Act(a, false)); }));
    FrameworkElement GlanceRow(Reading r)
    {
        var g = Cols(66 * Grow, 230, -1, 14); g.Height = 39 * Grow; At(g, Say(r.Name), 0); At(g, new Dots20(r), 1); var rest = r.Id == "battery" ? $", {char.ToLowerInvariant(r.Who.Length > 0 ? r.Who[0] : ' ')}{(r.Who.Length > 0 ? r.Who[1..] : "")}" : r.Of.StartsWith("used of") ? $" of {r.Of[8..]} used" : Rest(r); At(g, Lead(Said(r), rest), 2); if (r.Open != null) At(g, Chevron(), 3);
        return Ruled(new Press(Part.Line, g, r.Open, $"{r.Name}, {r.Value} {r.Of}. {r.Who}") { ToolTip = $"{(r.Who.Length > 0 ? r.Who + ". " : "")}{r.Tip}" });
    }
    FrameworkElement Glance(HomePage h, bool narrow)
    {
        var v = new StackPanel(); v.Children.Add(Taped("At a glance", "Space", 1)); v.Children.Add(new Live(() => { var l = new StackPanel(); foreach (var r in h.Lines) l.Children.Add(GlanceRow(r)); return l; }));
        if (HomePage.OldDownloads is var (n, bytes) && n > 0) { var row = new DockPanel { Height = 39 * Grow }; var go = Go("Tidy Downloads", () => h.Shell.Go("tool:tidy")); DockPanel.SetDock(go, Dock.Right); row.Children.Add(go); row.Children.Add(Ui.H(8, Say("Downloads", 14, true), Say($"{Fmt.Gb(bytes)} you haven't opened in 90 days", 13, c: T.Dim))); v.Children.Add(Ruled(row)); }
        if (IsOn("line")) v.Children.Add(LineToday()); if (Slot("home", h) is FrameworkElement x) v.Children.Add(x); if (!narrow) return v;
        var side = new StackPanel(); side.Children.Add(Taped("Quick actions", "Apps", 2)); foreach (var a in h.Actions) side.Children.Add(Act(a, true)); var g = Cols(-1, 30, 200 * Grow); At(g, v, 0); At(g, side, 2); return g;
    }
    /// The one place for handwriting: the line you write yourself.
    FrameworkElement LineToday()
    {
        var key = $"daybook.line.{Vitals.Now:yyyy-MM-dd}"; var t = new TextBox { Text = Demo.On ? "Quiet house, good coffee. New website today." : Store.Str(key) ?? "", FontFamily = Hand, FontSize = 21 * Look.TextScale, Foreground = B(Yours), CaretBrush = B(Yours), MaxLength = 80, Height = 30 * Grow, Padding = new Thickness(0) }; AutomationProperties.SetName(t, "A line for today");
        void Keep() { if (!Demo.On) Store.Set(key, t.Text.Trim().Length > 0 ? t.Text.Trim() : null); } t.LostKeyboardFocus += (_, _) => Keep(); t.KeyDown += (_, e) => { if (e.Key == Key.Enter) { Keep(); t.MoveFocus(new TraversalRequest(FocusNavigationDirection.Next)); } }; return Ui.V(0, Say("A line for today", 12, c: T.Dim), t).Also(v => v.Margin = new Thickness(0, 14, 0, 0));
    }
    FrameworkElement Garden(HomePage h, bool narrow)
    {
        var day = HomePage.Day(); var g = Cols(-1, 18, 196 * Math.Min(1.3, Grow)); var side = new StackPanel();
        if (HomePage.Shown("home.screentime")) { At(g, Ui.V(6, Taped($"Screen time, last 24 hours: {Fmt.Span(day.Screen)}", "Tools", 2), new Flowers(this, day.Apps.Take(4).ToList()) { Height = 246 * Math.Min(1.2, Grow) }), 0); side.Children.Add(Taped("Heart, last 24 hours", "Heart", 0)); side.Children.Add(new Press(Part.Act, new DayChart(this, day, true) { Height = 108 }, () => h.Shell.Go("tool:history"), "Heart, last 24 hours. Opens Health History.") { Margin = new Thickness(0, 4, 0, 4) }); }
        if (HomePage.Shown("home.recent"))
        {
            side.Children.Add(Taped("Recent files", "Files", 1)); side.Children.Add(new Border { Height = 2 }); foreach (var f in HomePage.Recent.Take(4)) { var row = new DockPanel { Height = 26 * Grow }; var i = Ui.FileIcon(f.Path, false, 18); i.Margin = new Thickness(0, 0, 7, 0); DockPanel.SetDock(i, Dock.Left); row.Children.Add(i); var w = Say(f.When, 12, c: T.Dim); w.Margin = new Thickness(6, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); row.Children.Add(w); row.Children.Add(Say(f.Name, 13)); side.Children.Add(new Press(Part.Line, row, () => h.OpenRecent(f), $"{f.Name}. Changed {f.When}.")); }
            if (HomePage.Recent.Count == 0) side.Children.Add(Say("Files you open show up here.", 13, c: T.Dim, wrap: true));
        }
        At(g, side, 2); return g;
    }

    static FormattedText Letters(string s, double size, Color c, bool bold = false) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(maru.Value, FontStyles.Normal, bold ? FontWeights.Bold : FontWeights.Medium, FontStretches.Normal), size * Look.TextScale, B(c), 1.25);
    /// One pressed flower an app: the middle of its bloom stands at the hours it was used.
    sealed class Flowers : FrameworkElement
    {
        // the drawing, how far down the middle of its bloom is, and where the stem meets the ground
        static readonly (string art, double bloom, double x, double y)[] plants = { ("cosmos", 0.115, 0.448, 0.991), ("cornflower", 0.14, 0.472, 0.989), ("poppy", 0.15, 0.531, 0.988), ("primrose", 0.24, 0.497, 0.969) };
        readonly DaybookSkin k; readonly List<AppSpan> apps; public Flowers(DaybookSkin k, List<AppSpan> apps) { this.k = k; this.apps = apps; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality); AutomationProperties.SetName(this, "Screen time: " + string.Join(", ", apps.Select(a => $"{a.Name} {Fmt.Span(a.Secs)}"))); }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, left = 26 * Grow, ground = h - (apps.Any(a => Letters(a.Name, 12, k.T.Ink, true).Width > (w - 26 * Grow) / Math.Max(4, apps.Count) - 2) ? 60 : 44) * Grow; if (w < 60 || ground < 60) return; var most = Math.Max(600, apps.Select(a => a.Secs).DefaultIfEmpty(0).Max()); var per = (ground - 30) / most; per = Math.Min(per, 54.0 / 3600 * (ground - 30) / 170 * 1.02 + (most < 9000 ? 1 : 0));
            var step = new[] { 900.0, 1800, 3600, 7200, 14400 }.FirstOrDefault(s => most / s <= 3.9, 21600); var dots = new Pen(B(k.Edge, 0.75), 1) { DashStyle = new DashStyle(new double[] { 1, 5 }, 0), DashCap = PenLineCap.Round }; dots.Freeze();
            for (var at = step; at * per < ground - 8; at += step) { var y = Math.Round(ground - at * per) + 0.5; dc.DrawLine(dots, new Point(left, y), new Point(w, y)); var t = Letters(step < 3600 ? $"{at / 60:0}m" : $"{at / 3600:0.#}h", 12, k.T.Dim); dc.DrawText(t, new Point(0, y - t.Height / 2)); }
            var each = (w - left) / Math.Max(4, apps.Count);
            for (var i = 0; i < apps.Count; i++)
            {
                var x = left + each * (i + 0.5); var (art, bloom, sx, sy) = plants[i % 4]; if (Art(art) is { } p) { var tall = Math.Max(26, apps[i].Secs * per / (sy - bloom)); var wide = tall * p.Width / p.Height; dc.DrawImage(p, new Rect(x - wide * sx, ground - tall * sy, wide, tall)); }
                var n = Letters(apps[i].Name, 12, k.T.Ink, true); n.MaxTextWidth = each - 2; n.MaxLineCount = 2; n.Trimming = TextTrimming.CharacterEllipsis; n.TextAlignment = TextAlignment.Center; dc.DrawText(n, new Point(x - each / 2 + 1, ground + 8)); var s = Letters(Fmt.Span(apps[i].Secs), 12, k.T.Dim); dc.DrawText(s, new Point(x - s.Width / 2, ground + h - ground - 18 * Look.TextScale));
            }
            dc.DrawLine(Ink(k.Edge, 1.2), new Point(left, ground), new Point(w, ground));
        }
    }
    /// The last 24 hours of the heart as a pen line over a wash of plum.
    sealed class DayChart : FrameworkElement
    {
        readonly DaybookSkin k; readonly HomePage.DayFacts d; readonly bool words; public DayChart(DaybookSkin k, HomePage.DayFacts d, bool words) { this.k = k; this.d = d; this.words = words; }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, low = h - 20 * Look.TextScale, top = 22 * Look.TextScale; if (w < 60 || low < top + 10) return; double lo = Math.Min(50, d.Heart.Select(p => p.bpm).DefaultIfEmpty(50).Min()), hi = Math.Max(d.High, lo + 30); double Y(double v) => low - (v - lo) / (hi - lo) * (low - top); double X(double at) => 1 + at * (w - 2);
            var dots = new Pen(B(k.Edge), 1) { DashStyle = new DashStyle(new double[] { 1, 4 }, 0), DashCap = PenLineCap.Round }; dots.Freeze();
            if (d.Heart.Count > 2)
            {
                Geometry Path(bool shut) { var g = new StreamGeometry(); using (var c = g.Open()) { var a = d.Heart[0]; c.BeginFigure(shut ? new Point(X(a.at), low) : new Point(X(a.at), Y(a.bpm)), shut, shut); foreach (var p in d.Heart) c.LineTo(new Point(X(p.at), Y(p.bpm)), !shut, true); if (shut) c.LineTo(new Point(X(d.Heart[^1].at), low), false, false); } g.Freeze(); return g; }
                dc.DrawGeometry(B(k.Tab("Heart"), 0.55), null, Path(true)); dc.DrawLine(dots, new Point(0, Y(d.Average)), new Point(w, Y(d.Average))); dc.DrawGeometry(null, Ink(k.Plum, 1.6), Path(false));
                var (px, py) = d.Heart.MaxBy(p => p.bpm) is var m ? (X(m.at), Y(m.bpm)) : (0, 0); dc.DrawEllipse(B(k.T.Bg), P(k.Plum, 1.6), new Point(px, py), 3, 3); if (d.HighAt is DateTime t) { var s = Letters($"{d.High:0} at {t:h:mm tt}", 12, k.T.Ink, true); dc.DrawText(s, new Point(px + 9 + s.Width < w ? px + 9 : px - 9 - s.Width, py - s.Height + 2)); }
                if (words) { var s = Letters($"average {d.Average:0}", 12, k.T.Dim); dc.DrawText(s, new Point(w - s.Width - 12, Y(d.Average) - s.Height - 3)); }
            }
            var now = Vitals.Now; var from = now.AddHours(-24); void Hour(string s, double x, double side) { var t = Letters(s, 12, k.T.Dim); dc.DrawText(t, new Point(Math.Clamp(x - t.Width * side, 0, Math.Max(0, w - t.Width)), low + 3)); }
            Hour(from.AddMinutes(30).ToString("h tt"), 0, 0); Hour("Now", w, 1); for (var q = from.Date; q < now; q = q.AddHours(6)) { var at = (q - from).TotalHours / 24; if (at > 0.28 && at < 0.78) Hour(q.ToString("h tt"), X(at), 0.5); } dc.DrawLine(Ink(k.Edge, 1.2), new Point(0, low), new Point(w, low));
        }
    }

    // MARK: Heart

    UIElement Heart(HeartPage h) => Day(n => Ui.V(2, Title("Heart"), Say("One heartbeat for your whole PC. It speeds up when the processor, memory, heat, disk, or battery has more to carry.", 14, c: T.Dim, wrap: true)),
        n => Ui.V(6, Bpm("Under 100 is Calm, 100 to 139 is Busy"), new Live(() => Lead($"Health {HeartPage.Health} of 100.", $" {HeartPage.OnFor}.").Also(t => t.ToolTip = HeartPage.Since))), PulseSize.Heart, 196, 126,
        n => Ui.V(4, Taped("What's driving it", "Heart", 0), new Live(() => { var v = new StackPanel(); foreach (var r in h.Lines) v.Children.Add(Ruled(Line(r))); return v; }), new Live(() => { var v = new StackPanel(); if (h.Tips is { Count: > 0 } tips) v.Children.Add(Section("Try this", null, Rows(tips.Select(t => (UIElement?)Item(Icon(t.Symbol, 16, null), t.Title, t.Detail, t.ActionLabel != null ? Btn(t.ActionLabel, () => t.Action?.Invoke(), small: true) : null, null, "plain"))))); return v; }, seconds: 6)),
        n =>
        {
            var d = HomePage.Day(); var v = new StackPanel(); v.Children.Add(Taped("Using the most right now", "Apps", 2)); v.Children.Add(Gap(new Live(() => { var l = new StackPanel(); foreach (var a in Vitals.RealApps.OrderByDescending(a => a.Cpu).Take(3)) l.Children.Add(Ruled(Busy(h.Shell, a))); return l; }), 0, 4, 0, 14));
            v.Children.Add(Ui.Row(Ui.H(12, Taped("Last 24 hours", "Heart", 1), Say($"Average {d.Average:0}", 13, c: T.Dim)), Go("Health History", () => h.Shell.Go("tool:history")))); v.Children.Add(new DayChart(this, d, false) { Height = 112, Margin = new Thickness(0, 0, 4, 0) }); if (Slot("heart.foot", h) is FrameworkElement x) v.Children.Add(x); return v;
        });
    FrameworkElement Busy(Shell shell, AppUsage a)
    {
        var g = Cols(40, -1, 78, 0); g.Height = 43 * Grow; At(g, AppIcon(a.ExePath, a.Name, 26), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.H(8, Say(a.Name, 14, true), Say($"{a.Cpu:0.#}% processor, {Fmt.Ram(a.Memory)}", 13, c: T.Dim)), 1); At(g, new Sparkline(a.History, 20, new ChartPen(Plum, 1.5)) { Height = 20, Width = 66, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center }, 2);
        At(g, Btn("Quit", () => { if (!Demo.On) { Monitor.Shared.Quit(a); shell.Toast($"Asked {a.Name} to quit"); } }, small: true).Also(b => b.ToolTip = $"Asks {a.Name} to close the normal way, so it can offer to save."), 3); return g;
    }

    // MARK: Free Up Space: the longer the tape, the more room

    string open = "";
    static readonly (string tape, int pattern)[] rolls = { ("Files", 2), ("Home", 0), ("Space", 1), ("Settings", 3), ("Heart", 0), ("Apps", 2), ("Tools", 1) };
    UIElement Space(CleanPage c)
    {
        var chosen = c.Groups.FirstOrDefault(t => t.Id == open && t.Parts.Count > 0) ?? c.Groups.FirstOrDefault(t => c.IsTicked(t) && t.Parts.Count > 0) ?? c.Groups.FirstOrDefault(t => t.Parts.Count > 0);
        UIElement Left()
        {
            var v = new StackPanel(); v.Children.Add(Title("Free Up Space")); v.Children.Add(Say(c.Working ?? (c.AllMeasured && c.Total <= 0 ? "There's nothing to clear. Enjoy the page." : "Tick what can go. Your own files go to the Recycle Bin, so you can undo that. The longer the tape, the more room you get."), 14, c: T.Dim, wrap: true).Also(t => t.Margin = new Thickness(0, 2, 0, 12))); if (c.Done() is FrameworkElement done) v.Children.Add(done);
            var most = Math.Max(1.0, c.Groups.Select(t => (double)t.Size).DefaultIfEmpty(1).Max()); var i = 0; foreach (var t in c.Groups) { var roll = rolls[i++ % rolls.Length]; v.Children.Add(Ruled(Group(c, t, most, roll.tape, roll.pattern, t == chosen))); } if (Slot("clean.done", c) is FrameworkElement extra) v.Children.Add(extra);
            var size = Fmt.Gb(c.PickedBytes); var go = Btn(c.ButtonText, c.ClearPicked, true); go.IsEnabled = c.CanClear; go.VerticalAlignment = VerticalAlignment.Bottom; v.Children.Add(Ui.Row(Ui.V(0, Say("Ticked", 13, c: T.Dim).Also(t => t.Margin = new Thickness(0, 0, 0, 8)), Ui.H(12, Big(size, size: 48), Say($"of {Fmt.Gb(c.Total)}", 13, c: T.Dim).Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(0, 0, 0, 5); }))), go).Also(r => r.Margin = new Thickness(0, 22, 0, 0))); return v;
        }
        return Book(Left, () => chosen == null ? new Border() : Inside(c, chosen));
    }
    FrameworkElement Group(CleanPage c, CleanTarget t, double most, string tape, int pattern, bool here)
    {
        var on = c.IsTicked(t); var tick = Tick(on, c.IsPartly(t), 20, () => c.Toggle(t), t.Title); tick.VerticalAlignment = VerticalAlignment.Top; tick.Margin = new Thickness(0, 2, 14, 0); var s = new StackPanel(); s.Children.Add(Ui.Row(Say(t.Title, 19, face: News, weight: FontWeights.Medium), Say(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", 19, face: News, weight: FontWeights.Medium)));
        s.Children.Add(Say(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail, 13, c: T.Dim, line: 20).Also(x => x.ToolTip = t.Detail)); s.Children.Add(new Long(new Tape(Tab(tape), pattern, -0.25), t.Size / most)); var d = new DockPanel { Margin = new Thickness(0, 10, 0, 14) }; DockPanel.SetDock(tick, Dock.Left); d.Children.Add(tick); d.Children.Add(s);
        return new Press(Part.Line, d, () => { if (t.Parts.Count == 0) { c.Toggle(t); return; } open = t.Id; c.RenderKeepingScroll(); }, $"{t.Title}, {Fmt.Gb(t.Size)}. {t.Detail}") { ToolTip = t.Parts.Count > 0 && !here ? "See what's in it" : null, ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } } };
    }
    /// A strip as long as its share of the longest.
    sealed class Long : Decorator { readonly double share; public Long(FrameworkElement tape, double share) { this.share = Math.Clamp(share, 0.02, 1); tape.HorizontalAlignment = HorizontalAlignment.Stretch; tape.VerticalAlignment = VerticalAlignment.Stretch; Child = tape; Height = 16; Margin = new Thickness(0, 6, 0, 0); } protected override Size ArrangeOverride(Size f) { Child.Arrange(new Rect(0, 0, Math.Max(12, f.Width * share), f.Height)); return f; } }
    readonly HashSet<string> all = new();
    FrameworkElement Inside(CleanPage c, CleanTarget t)
    {
        var v = new StackPanel(); v.Children.Add(Taped(t.Title, "Home", 0)); v.Children.Add(Ui.Row(Say($"{ToolPages.Plural(t.Parts.Count, "thing")}. The biggest are first. Untick any you want to keep.", 13, c: T.Dim, wrap: true), Ui.H(6, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))).Also(r => r.Margin = new Thickness(0, 10, 0, 6))); var most = all.Contains(t.Id) ? 300 : 9;
        foreach (var part in t.Parts.Take(most))
        {
            var p = part; var g = Cols(32, 30, -1, 0); g.Height = 39 * Grow; At(g, Tick(c.PartPicked(t, p), false, 20, () => c.TogglePart(t, p), p.Name), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 20), 1).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(p.Name), 2); At(g, Say(Fmt.Gb(p.Size), 13, c: T.Dim).Also(x => x.Margin = new Thickness(10, 0, 0, 0)), 3);
            v.Children.Add(Ruled(new Press(Part.Line, g, () => c.TogglePart(t, p), $"{p.Name}, {Fmt.Gb(p.Size)}") { ToolTip = p.Path, ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(p.Path)) } } }));
        }
        var left = t.Parts.Count - Math.Min(most, t.Parts.Count); if (left > 0) v.Children.Add(Ui.H(6, Say($"And {left:N0} more.", 13, c: T.Dim), most == 9 ? Go("Show them", () => { all.Add(t.Id); c.RenderKeepingScroll(); }) : null!).Also(x => x.Margin = new Thickness(0, 10, 0, 0))); return v;
    }

    // MARK: Apps: the list, and the one you picked

    string app = "";
    UIElement Apps(AppsPage a)
    {
        Live list = null!, one = null!; void Both() { list.Refresh(); one.Refresh(); } AppUsage? Picked() => a.Shown.FirstOrDefault(x => x.Id == app) ?? a.Shown.FirstOrDefault();
        list = new Live(() =>
        {
            var w = new double[] { 42, -1, 78, 70 * Grow, 66 * Grow, 66 }; var v = new StackPanel(); var h = Cols(w); h.Height = 25 * Grow; void Head(string t, string key, int col, bool right) => At(h, new Press(Part.Head, Ui.H(3, Ui.Lbl(t, 10, a.SortedBy == key ? FontWeights.Bold : FontWeights.Medium)), () => a.Sort(key), $"Sort by {t}") { On = a.SortedBy == key, Height = 24 * Grow, HorizontalContentAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left }, col);
            Head("Name", "name", 0, false); Grid.SetColumnSpan(h.Children[0], 2); At(h, Say("90 seconds", 12, c: T.Dim), 2); Head("Processor", "cpu", 3, true); Head("Memory", "memory", 4, true); v.Children.Add(new Border { Child = h, BorderBrush = B(Edge), BorderThickness = new Thickness(0, 0, 0, 1.2) }); var me = Picked();
            foreach (var x in a.Shown)
            {
                var it = x; var on = me?.Id == x.Id; var g = Cols(w); g.Height = 51 * Grow; var name = x.IsSystem ? "Windows" : x.Name; At(g, x.IsSystem ? Icon("computer", 24, null) : AppIcon(x.ExePath, x.Name, 26), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(name, 14, on), 1); At(g, new Sparkline(x.History, 20, new ChartPen(Plum, 1.5)) { Height = 20, Width = 64, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center }, 2);
                At(g, Say($"{x.Cpu:0}%", 13, on, c: x.Cpu > 50 ? T.Accent : T.Dim).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); At(g, Say(Fmt.Ram(x.Memory), 14, on).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 4); if (!x.IsSystem) At(g, Btn("Quit", () => a.Quit(it), small: true).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.Padding = new Thickness(11, 0, 11, 0); }), 5);
                v.Children.Add(Ruled(new Press(Part.Line, g, () => { app = it.Id; Both(); }, $"{name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0.#}% of the processor.") { On = on, ContextMenu = a.MenuFor(x) }));
            }
            v.Children.Add(Say($"{ToolPages.Plural(Vitals.RealApps.Count, "app")} open. {a.Sentence}", 13, c: T.Dim, wrap: true).Also(t => t.Margin = new Thickness(0, 14, 0, 0))); return v;
        });
        one = new Live(() =>
        {
            if (Picked() is not { } x) return new Border(); var s = Vitals.Snap; var name = x.IsSystem ? "Windows" : x.Name; var v = new StackPanel(); v.Children.Add(Ui.H(12, x.IsSystem ? Icon("computer", 36, null) : AppIcon(x.ExePath, x.Name, 36), Title(name))); v.Children.Add(Say(x.IsSystem ? "Windows itself. There's nothing to quit here." : $"Using {Fmt.Ram(x.Memory)} of memory and {x.Cpu:0.#}% of the processor.", 14, c: T.Dim, wrap: true).Also(t => t.Margin = new Thickness(0, 8, 0, 18)));
            v.Children.Add(Taped("Processor, last 90 seconds", "Apps", 2)); v.Children.Add(new Border { BorderBrush = B(Edge), BorderThickness = new Thickness(0, 0, 0, 1.2), Margin = new Thickness(0, 10, 0, 18), Child = new Sparkline(x.History, Math.Max(20, x.History.DefaultIfEmpty(0).Max() * 1.15), new ChartPen(Plum, 1.75, true)) { Height = 104 } }); v.Children.Add(Taped("Memory on this PC", "Heart", 0)); var r = Readings.Memory(null); var row = Cols(230, -1); row.Height = 43 * Grow; At(row, new Dots20(r), 0); At(row, Lead(Said(r), $" of {r.Of[8..]} used"), 1); v.Children.Add(Ruled(row));
            if (x.IsSystem) return v; v.Children.Add(Gap(Taped("What you can do", "Space", 1), 0, 18, 0, 2)); foreach (var (icon, t, to) in new[] { ("startup", "Stop it opening when you sign in", "tool:startup"), ("network", "See what it sends and receives", "tool:network"), ("uninstaller", "Uninstall it, with its leftovers", "tool:uninstaller") }) { var d = new DockPanel { Height = 43 * Grow }; var i = Icon(icon, 14, null); i.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var ch = Chevron(); DockPanel.SetDock(ch, Dock.Right); d.Children.Add(ch); d.Children.Add(Say(t)); v.Children.Add(Ruled(new Press(Part.Line, d, () => a.Shell.Go(to), t))); }
            var shown = a.IsOpen(x); v.Children.Add(Ui.Row(Ui.H(12, Btn($"Quit {(name.Length > 16 ? "It" : name)}", () => a.Quit(x)), Say("It can ask you to save your work first.", 13, c: T.Dim)), Link(shown ? "Hide its parts" : $"Its {x.Processes.Count} parts", () => { a.Open(x); }).Also(l => l.Visibility = x.Processes.Count > 0 ? Visibility.Visible : Visibility.Collapsed)).Also(f => f.Margin = new Thickness(0, 18, 0, 6)));
            if (shown) foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var proc = p; var g = Cols(-1, 56, 70, 0); g.MinHeight = 28; At(g, Say($"{p.Name}, {p.Pid}", 13, c: T.Dim).Also(t => t.ToolTip = p.Path), 0); At(g, Say(Fmt.Pct(p.Cpu), 13, c: T.Dim), 1); At(g, Say(Fmt.Ram(p.Memory), 13, c: T.Dim), 2); At(g, Link("End", () => a.End(x, proc)), 3); v.Children.Add(g); } return v;
        });
        return Book(() =>
        {
            Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, a.More()), "More", 14, false); a.Redraw = Both; var field = Ui.Field(a.Words, "Find an app", 110); field.TextChanged += (_, _) => a.Words = field.Text;
            return Ui.V(4, Ui.Row(Title("Apps"), Ui.H(8, Choice(new List<(string, string)> { ("memory", "Memory"), ("cpu", "Processor"), ("name", "Name") }, a.SortedBy, a.SortBy), more)), Ui.Row(Say(a.Load == "all" ? "Every app that's open. Click one to see more." : "Some are hidden. More shows them all.", 14, c: T.Dim), field), Loose(list));
        }, () => Loose(one));
    }
    static T Loose<T>(T e) where T : FrameworkElement { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; return e; }

    // MARK: Tools: an index over both pages

    UIElement Hub(ToolsHub t)
    {
        FrameworkElement Group((string group, List<ToolDef> tools) g)
        {
            var v = new StackPanel { Margin = new Thickness(0, 0, 0, 18) }; v.Children.Add(Gap(Taped(g.group, g.group switch { "Make room" => "Space", "Speed up" => "Apps", "Files and PDFs" => "Files", _ => "Tools" }, g.group switch { "Make room" => 1, "Speed up" => 2, "Files and PDFs" => 0, _ => 1 }), 0, 0, 0, 4)); var u = Cols(-1, 20, -1);
            for (var i = 0; i < g.tools.Count; i++) { var d = g.tools[i]; if (i % 2 == 0) u.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); var e = Tile(d.Symbol, d.Title, d.Id == "clean" && Leftovers.Total is double b and > 5e8 ? $"{Fmt.Gb(b)} could go" : d.Blurb, () => t.Open(d)); e.Height = (g.tools.Count > 8 ? 50 : 56) * Grow; e.ContextMenu = t.MenuFor(d); At(u, Ruled(e), i % 2 * 2, i / 2); } v.Children.Add(u); return v;
        }
        Live left = null!, right = null!; bool L((string group, List<ToolDef>) g) => g.group is "Make room" or "Speed up"; StackPanel Some(bool l) { var v = new StackPanel(); foreach (var g in t.Groups.Where(g => L(g) == l)) v.Children.Add(Group(g)); return v; }
        left = new Live(() => Some(true).Also(v => { if (t.Groups.Count == 0) v.Children.Add(Empty("tools", "No tool by that name", "Try what you want done: rename, space, internet.", null)); }), onTick: false); right = new Live(() => Some(false), onTick: false);
        var find = Ui.Field(t.Query, "Find a tool"); find.Height = 36 * Grow; find.HorizontalAlignment = HorizontalAlignment.Stretch; Aid.SetSign(find, "search"); find.TextChanged += (_, _) => { t.Query = find.Text; left.Refresh(); right.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        var fern = Drawings ? new Grid { Width = 190, Height = 134, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 6, 0, -20), IsHitTestVisible = false, Children = { Pressed("fern", 134).Also(i => { i.HorizontalAlignment = HorizontalAlignment.Right; i.Margin = new Thickness(0, 0, 20, 0); i.RenderTransformOrigin = new Point(0.5, 1); i.RenderTransform = new RotateTransform(-8); }), Pressed("lavender", 104).Also(i => { i.HorizontalAlignment = HorizontalAlignment.Center; i.VerticalAlignment = VerticalAlignment.Bottom; i.RenderTransformOrigin = new Point(0.5, 1); i.RenderTransform = new RotateTransform(-52); }) } } : null;
        return Book(() => Ui.V(0, Title("Tools"), Say("Everything Triage can do. Right-click one to give it a tab.", 14, c: T.Dim, wrap: true).Also(x => x.Margin = new Thickness(0, 2, 0, 20)), Loose(left), fern == null ? null! : Loose(fern)), () => Ui.V(0, Loose(find).Also(f => f.Margin = new Thickness(0, 0, 0, 36)), Loose(right)));
    }

    // MARK: Settings: the list on the left, the section on the right

    static string About(string id) => id switch { "appearance" => "Theme, cover, evening", "phone" => "What your phone can see and do", "alerts" => "What's worth telling you", "tray" => "The small panel by the clock", "files" => "How folders open", "ai" => "Helpers, and what they may do", "privacy" => "What's kept, and where", "advanced" => "For the curious", "plan" => "Your plan and key", _ => "" };
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        UIElement List(bool narrow)
        {
            if (narrow) return Ui.V(12, Title("Settings"), new WrapPanel { Margin = new Thickness(-4, 0, 0, 14) }.Also(w => { foreach (var i in items) w.Children.Add(new Press(Part.Nav, Ui.Lbl(i.Title, 13, i.Id == now ? FontWeights.Bold : FontWeights.Medium), () => pick(i.Id), i.Title) { On = i.Id == now, Height = 32 * Grow, Padding = new Thickness(10, 0, 10, 0) }); }));
            var v = new StackPanel(); foreach (var i in items) { var on = i.Id == now; var d = new DockPanel { Height = 55 * Grow }; var icon = Icon(i.Icon, 14, null); icon.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(icon, Dock.Left); d.Children.Add(icon); var c = Chevron(); DockPanel.SetDock(c, Dock.Right); d.Children.Add(c); d.Children.Add(Ui.V(0, Say(i.Title, 14, true, line: 19), Say(About(i.Id), 13, c: T.Dim, line: 19)).Also(x => x.VerticalAlignment = VerticalAlignment.Center)); v.Children.Add(Ruled(new Press(Part.Line, d, () => pick(i.Id), i.Title) { On = on })); }
            KeyboardNavigation.SetDirectionalNavigation(v, KeyboardNavigationMode.Contained); return Ui.V(12, Title("Settings"), v);
        }
        var name = items.FirstOrDefault(i => i.Id == now)?.Title ?? "Settings"; var hold = new Border { Child = body }; FrameworkElement Section(bool narrow) => narrow ? Loose(hold) : Ui.V(12, Title(name), Loose(hold));
        return new Adapt(narrow => { if (narrow) return Leaf(Ui.V(0, List(true), Section(true))); var g = Cols(-1, -1); At(g, Leaf(List(false), true), 0); At(g, Leaf(Section(false)), 1); var f = At(g, new Fold(), 0); Grid.SetColumnSpan(f, 2); Panel.SetZIndex(f, -1); return g; }, FoldAt);
    }
    public override UIElement? Slot(string where, PageBase? page)
    {
        if (where != "appearance") return base.Slot(where, page); var now = Store.Str("daybook.cover") ?? "plum"; var u = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1, Margin = new Thickness(-8, 8, -8, 0) };
        foreach (var (id, name, color) in Covers)
        {
            void Pick() { if (id == now) return; Store.Set("daybook.cover", id == "plum" ? null : id); Look.Reload(); }
            var book = new Grid { Width = 64, Height = 90, HorizontalAlignment = HorizontalAlignment.Center }; book.Children.Add(new Border { Width = 58, Height = 76, Background = B(Edge), CornerRadius = new CornerRadius(3, 8, 8, 3), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(3, 3, 0, 0) }); book.Children.Add(new Border { Width = 58, Height = 76, Background = B(Under), CornerRadius = new CornerRadius(3, 8, 8, 3), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(2, 2, 0, 0) });
            book.Children.Add(new Border { Width = 6, Height = 12, Background = B(More("ribbon", C(0xD9622B))), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(40, 73, 0, 0) }); foreach (var b in new[] { B(C(color)), Cloth }) book.Children.Add(new Border { Width = 58, Height = 76, Background = b, CornerRadius = new CornerRadius(3, 8, 8, 3), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top });
            book.Children.Add(new Border { Width = 34, Height = 18, Background = B(C(0xFBF6EA)), CornerRadius = new CornerRadius(2), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(14, 16, 0, 0) }); u.Children.Add(new Press(Part.Act, Ui.V(4, book, Ui.H(5, new Box { Part = Part.Radio, On = id == now, Width = 16, Height = 16 }, Say(name, 13, id == now)).Also(h => h.HorizontalAlignment = HorizontalAlignment.Center)), Pick, name + " cover") { HorizontalContentAlignment = HorizontalAlignment.Center });
        }
        return Section("Cover", null, u);
    }

    // MARK: Files: places and the picked file on the left, the folder on the right

    public override bool OwnsFiles => true;
    public override bool FilesSays => false;
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        // the cover has back and forward; one page needs only Up, beside the name
        var t = Title(title, two ? 22 : 34); t.TextWrapping = TextWrapping.NoWrap; if (two && !active) t.Foreground = B(T.Dim); TextBox? filter = null; if (tools is Panel p) { filter = p.Children.OfType<TextBox>().FirstOrDefault(); if (filter != null) p.Children.Remove(filter); p.Margin = default; foreach (var b in p.Children.OfType<FrameworkElement>()) b.Margin = default; } if (nav is Panel n && n.Children.Count == 3 && !two) { n.Children.RemoveAt(0); n.Children.RemoveAt(0); ((FrameworkElement)n.Children[0]).Margin = default; }
        FrameworkElement name = t; if (two) name = WithPlaces(t); var top = new DockPanel(); var right = Ui.H(0, nav, tools); right.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(right, Dock.Right); top.Children.Add(right); top.Children.Add(name); var under = new DockPanel { Margin = new Thickness(0, 4, 0, 6) }; if (filter != null) { filter.Width = two ? 100 : 150; filter.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(filter, Dock.Right); under.Children.Add(filter); } ((FrameworkElement)path).VerticalAlignment = VerticalAlignment.Center; under.Children.Add(path);
        if (two) { var v = Ui.V(2, Loose(name), Loose(right), under); right.HorizontalAlignment = HorizontalAlignment.Left; right.Margin = new Thickness(-6, 0, 0, 0); return v; } return Ui.V(0, top, under).Also(v => v.Uid = "head");
    }
    /// The folder's name, with the places in it, for when the page that lists them is away.
    FrameworkElement WithPlaces(TextBlock name)
    {
        Press b = null!; b = new Press(Part.Act, Ui.H(6, name, new Sketch(14, 12, 12, new Sketch.Stroke("M2 4l4 4.2L10 4", 1.5, T.Ink))), () => { var m = new ContextMenu(); var part = ""; foreach (var p in Nav.Places()) { if (p.Section != part) m.Items.Add(new Separator()); part = p.Section; m.Items.Add(Shell.Menu(p.Name, () => TriageApplication.Current.Main?.Go(p.Route))); } Nav.Open(b, m); }, "Go to another place") { HorizontalAlignment = HorizontalAlignment.Left, HorizontalContentAlignment = HorizontalAlignment.Left }; return b;
    }
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var two = f.Panes.Count > 1; var g = Cols(-1, -1); var fold = At(g, new Fold(), 0); Grid.SetColumnSpan(fold, 2);
        FrameworkElement Folder(int i) { var (head, body) = f.Panes[i]; var d = new DockPanel(); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); body.Margin = new Thickness(-8, 0, -8, 0); if (i == f.Panes.Count - 1) { DockPanel.SetDock(f.Foot, Dock.Bottom); d.Children.Add(Loose(f.Foot)); } d.Children.Add(body); return new Border { Child = d, Padding = new Thickness(40, 24, 40, 10) }; }
        if (two) { At(g, Folder(0), 0); At(g, Folder(1), 1); return g; }
        var left = new DockPanel(); if (f.Preview is { } look) { look.Background = null; look.BorderThickness = default; look.Width = double.NaN; look.MinHeight = 200; look.Margin = default; DockPanel.SetDock(look, Dock.Bottom); left.Children.Add(look); }
        if (f.Places is ScrollViewer { Content: StackPanel list })
        {
            var a = new StackPanel(); var b = new StackPanel(); var to = a; foreach (var e in list.Children.Cast<UIElement>().ToList()) { list.Children.Remove(e); if (e is TextBlock) { to = b; continue; } to.Children.Add(e); if (e is Press p) { p.Margin = new Thickness(-8, 0, 0, 0); if (p.On && Ui.Find<TextBlock>(p) == null && p.Content is DockPanel { Children.Count: > 0 } row && row.Children[^1] is Panel h && h.Children.OfType<TextBlock>().FirstOrDefault() is { } w) w.FontWeight = FontWeights.Bold; } }
            var c = Cols(-1, 24, -1); At(c, Ui.V(8, Taped("Places", "Files", 1), a), 0); At(c, Ui.V(8, Taped("This PC", "Settings", 2), b), 2); foreach (FrameworkElement e in c.Children) e.VerticalAlignment = VerticalAlignment.Top; left.Children.Add(Ui.Scroller(new Border { Child = c, Padding = new Thickness(0, 0, 8, 0) }));
        }
        var l = At(g, new Border { Child = left, Padding = new Thickness(40, 28, 32, 16) }, 0); var r = At(g, Folder(0), 1); var slim = false; var head0 = f.Panes[0].head;
        void Fit() { var now = g.ActualWidth > 0 && g.ActualWidth < FoldAt; g.ColumnDefinitions[0].Width = now ? new GridLength(0) : new GridLength(1, GridUnitType.Star); g.ColumnDefinitions[0].MaxWidth = 700; l.Visibility = fold.Visibility = now ? Visibility.Collapsed : Visibility.Visible; if (now == slim) return; slim = now; if (head0 is StackPanel { Uid: "head" } v && v.Children[0] is DockPanel top) { if (now && top.Children[^1] is TextBlock t) { top.Children.Remove(t); top.Children.Add(WithPlaces(t)); } else if (!now && top.Children[^1] is Press p && Ui.Find<TextBlock>(p) is { } back) { Loose(back); top.Children.Remove(p); top.Children.Add(back); } } }
        g.SizeChanged += (_, _) => Fit(); Fit(); return g;
    }
    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        var shot = new Border { Background = B(T.Dark ? C(0xE8E2D4) : C(0xFFFEFA)), Padding = new Thickness(10), Width = 200, Height = 158, Child = new Border { Background = B(Tab("Home"), 0.45), Child = p.Picture, ClipToBounds = true }, Effect = Soft(9, 3, 0.35), RenderTransformOrigin = new Point(0.5, 0.5), RenderTransform = new RotateTransform(-1.4) };
        var pic = new Grid { Width = 208, Height = 172, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Children = { shot, new Tape(Tab("Tools"), 0, -4) { Width = 70, Height = 24, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, -6, 0, 0) } } }; var v = new StackPanel { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(26, 6, 0, 0) };
        v.Children.Add(Say(p.Item.Name, 19, face: News, weight: FontWeights.Medium).Also(t => t.ToolTip = p.Item.Name)); v.Children.Add(Say(p.Item.Size > 0 ? $"{Kinds.Say(p.Item.Kind)}, {Fmt.Bytes(p.Item.Size)}" : Kinds.Say(p.Item.Kind), 13, c: T.Dim, line: 20)); v.Children.Add(Say($"Changed {FilesPage.Short(p.Item.Modified)}", 13, c: T.Dim, line: 20)); void B2(FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 8, 0, 0); v.Children.Add(b); }
        FrameworkElement more = null!; more = IconButton("more", () => Nav.Open(more, p.Menu()), "More", 14, false); B2(Ui.H(6, Btn("Open", p.Open, small: true), more)); if (p.Level != "Don't touch") B2(Btn("Move to Recycle Bin", p.Trash, small: true)); var g = Cols(0, -1); At(g, pic, 0); At(g, v, 1);
        var ask = new DockPanel { Margin = new Thickness(0, 12, 0, 0) }; if (Drawings) { var cup = Pressed("sticker-cup", 30); cup.Margin = new Thickness(2, 6, 14, 0); cup.VerticalAlignment = VerticalAlignment.Top; DockPanel.SetDock(cup, Dock.Left); ask.Children.Add(cup); } ask.Children.Add(Ui.V(0, Say("Can I delete this?", 13, true, Yours), Say(p.Verdict, 13, wrap: true, line: 20).Also(t => { t.MaxHeight = 80; t.ToolTip = p.Verdict; }))); return Ui.V(0, g, ask).Also(x => x.Margin = new Thickness(0, 16, 0, 0));
    }
}
