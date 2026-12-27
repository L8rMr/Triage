using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class SlumberSkin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), ToolsHub t => Hub(t), _ => base.Takeover(page) };
    static Thickness PageGap => new(26, 11, 22, 18);

    // MARK: Home

    public override UIElement Home(HomePage h) => new Adapt(narrow =>
    {
        var v = new StackPanel { Margin = PageGap, MaxWidth = 1500 }; var calm = HeartPage.Sentence; var line = Two((calm.StartsWith("Nothing") ? "Your PC is running easy." : calm) + " ", h.Waiting.Count > 0 ? h.Sentence : "Nothing needs you."); line.TextWrapping = TextWrapping.Wrap; line.TextTrimming = TextTrimming.None;
        v.Children.Add(Titled(HomePage.Greeting, line, new Live(() => Ui.V(0, End(Say(Vitals.Now.ToString("dddd, MMMM d"), 14, c: T.Dim)), End(Say(Vitals.Now.ToString("h:mm tt"), 14, c: T.Dim)))), 0));
        foreach (var n in h.Waiting) v.Children.Add(NeedRow(n).Also(r => r.Margin = new Thickness(1, 10, 1, 0))); if (Needs.Count > h.Waiting.Count) v.Children.Add(Link("See All in Alerts", () => h.Shell.Go("tool:alerts")).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left));
        if (h.Notices() is { Count: > 0 } notes) v.Children.Add(Rows(notes).Also(r => r.Margin = new Thickness(1, 10, 1, 0)));
        v.Children.Add(BigMirror(PulseSize.Big, narrow ? 168 : 204, narrow ? 64 : 84, narrow ? 122 : 158, 24, () => h.Shell.Go("heart")).Also(m => m.Margin = new Thickness(1, 22, 1, 0)));
        v.Children.Add(new Live(() => Meters(h, narrow)) { Margin = new Thickness(0, 12, 0, 0), HorizontalContentAlignment = HorizontalAlignment.Stretch }); if (Palette(h, narrow) is { } p) v.Children.Add(p);
        var acts = new UniformGrid { Columns = narrow ? 2 : 4, Margin = new Thickness(-4, 9, -4, 0) }; foreach (var a in h.Actions) { var b = Act(a, narrow); b.Margin = new Thickness(5, 5, 5, 4); acts.Children.Add(b); } v.Children.Add(acts); if (Slot("home", h) is FrameworkElement x) v.Children.Add(x); return Ui.Scroller(v);
    }, 800 * Grow);

    /// The mirror with its bulbs, the number big beside the pulse. It opens Heart.
    FrameworkElement BigMirror(PulseSize size, double tall, double figure, double left, double at, Action? open)
    {
        // three figures take the room of two, and "Working hard" its own line, so the pulse always starts where it did
        var big = Math.Min(1.2, Grow); var heart = size == PulseSize.Heart; var words = new Live(() =>
        {
            var f = Math.Round(Vitals.Bpm) >= 100 ? figure * 0.75 : figure; var small = heart ? 16.0 : 15; var word = Vitals.Word; var n = Say($"{Vitals.Bpm:0}", f * big / Look.TextScale, 9, Beat(Vitals.Bpm), line: Math.Round(f * 0.89) * big / Look.TextScale); n.TextTrimming = TextTrimming.None;
            var say = word.Contains(' ') ? Ui.V(0, Say("bpm", small), Say(word, small, 8)) : (FrameworkElement)Two("bpm, ", word, small); say.Margin = new Thickness(3, (heart ? 20 : 12) - f * 0.19, 0, 0); return Ui.V(0, n, say);
        }) { Margin = new Thickness(7 + at, 4, 0, 0), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        var wide = Math.Max(left * big, 7 + at + 118 * Grow); var m = Mirror(size, tall, wide, words, true); if (open == null) return m; return new Press(Part.Act, m, open, "Heart. One heartbeat for the whole computer.") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, ToolTip = "Open Heart" };
    }
    FrameworkElement Meters(HomePage h, bool narrow)
    {
        // the two you'd act on have their buttons; when something is past its mark, every reading gets a tube
        var all = h.Lines; var two = all.All(r => !r.Past) && all.Count(r => r.Id is "disk" or "mem") == 2; var list = two ? all.Where(r => r.Id is "disk" or "mem").ToList() : all; if (list.Count == 0) return new Border(); var across = Math.Min(narrow ? 2 : two ? 2 : 3, list.Count); var gap = narrow ? 20.0 : 28; var g = new Grid();
        for (var i = 0; i < across * 2 - 1; i++) g.ColumnDefinitions.Add(new ColumnDefinition { Width = i % 2 == 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(gap) }); for (var i = 0; i <= (list.Count - 1) / across; i++) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        foreach (var (r, i) in list.Select((r, i) => (r, i)))
        {
            var top = Ui.Row(Say(r.Name, 14, 8), Say(r.Id == "disk" ? $"{r.Value} {r.Of}" : r.Id == "mem" && !narrow ? $"{Said(r)} used" : Said(r), 14, r.Past ? 8 : 6, r.Past ? T.Busy : null)); var low = new DockPanel { Margin = new Thickness(0, 4, 0, 0) };
            if (two && r.Open != null) { var b = Btn(r.Id == "disk" ? narrow ? "Free Up" : "Free Up Space" : narrow ? "Apps" : "See Apps", r.Open, small: true); b.ToolTip = r.Id == "disk" ? "Free Up Space" : "See Apps"; b.Margin = new Thickness(12, 0, 1, 0); DockPanel.SetDock(b, Dock.Right); low.Children.Add(b); } low.Children.Add(new Tube(r)); var v = Ui.V(0, top, low); var tip = $"{(r.Who.Length > 0 ? r.Who + ". " : "")}{r.Tip}"; v.ToolTip = tip;
            FrameworkElement e = two ? v : new Press(Part.Act, v, r.Open, $"{r.Name}, {Said(r)}") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, ToolTip = tip }; e.Margin = new Thickness(0, i >= across ? 10 : 0, 0, 0); At(g, e, i % across * 2, i / across);
        }
        return g;
    }
    static string Hearts(HomePage.DayFacts d) => $"{d.Average:0} average, {d.High:0}{(d.HighAt is DateTime t ? $" at {t:h:mm tt}" : "")}";
    /// Four white cards in a pink palette: screen time, the heart's day, old downloads, and recent files.
    FrameworkElement? Palette(HomePage h, bool narrow)
    {
        var day = HomePage.Day(); var parts = new List<(FrameworkElement e, double w)>(); TextBlock Head(string t) => Say(t, 16, 9, Deep, line: 22);
        FrameworkElement Cell(UIElement inside, Action? go = null, string say = "") { var pad = new Border { Child = inside, Padding = new Thickness(11, 10, 11, 10) }; void Face(DrawingContext dc, Rect r, State s) { Box(dc, r, 15, B(s.Down ? T.Selection : s.Hover && go != null ? T.Hover : T.Surface)); Inner(dc, r, 15, 2, 5, A(Inside, T.Dark ? 0.4 : 0.27)); if (s.Focus) Ring(dc, In(r, 2), 13, T.Ink, 2.5); } return go == null ? new Skinned(Face, pad) : Own(Face, pad, go, say).Also(p => p.VerticalAlignment = VerticalAlignment.Stretch); }
        if (HomePage.Shown("home.screentime"))
        {
            var v = new StackPanel(); v.Children.Add(Ui.Row(Head("Screen time"), Say(Fmt.Span(day.Screen), 14, 8))); v.Children.Add(new Border { Height = 4 }); var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); if (day.Apps.Count == 0) v.Children.Add(Small("Counting the apps you use from now on.", true));
            foreach (var (a, i) in day.Apps.Take(4).Select((a, i) => (a, i))) { var c = PanOf(new[] { "heart", "files", "apps", "hardware" }[i]); var g = Cols(20, -1, 32, 56 * Grow); g.Height = 29 * Grow; At(g, new Gem(c, 12), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(a.Name), 1).Also(t => { t.ToolTip = a.Name; t.Margin = new Thickness(0, 0, 4, 0); }); At(g, new Skinned((dc, r, _) => { Box(dc, r, 9, B(T.Track)); Box(dc, new Rect(0, 0, Math.Max(9, r.Width * a.Secs / most), r.Height), 9, B(c)); }, null) { Height = 9, VerticalAlignment = VerticalAlignment.Center }, 2); At(g, End(Say(Fmt.Span(a.Secs), 14, 8)), 3); v.Children.Add(g); } parts.Add((Cell(v), 224));
            var hill = new DockPanel(); var top = Ui.V(0, Head("Heart, last 24 hours"), Small(Hearts(day))); DockPanel.SetDock(top, Dock.Top); hill.Children.Add(top); hill.Children.Add(new Hill(this, day) { MinHeight = 88, Margin = new Thickness(0, 12, 0, 6) }); parts.Add((Cell(hill, () => h.Shell.Go("tool:history"), "Heart, last 24 hours. Opens Health History."), 214));
        }
        if (HomePage.OldDownloads is var (n, bytes) && n > 0) { var t = Two("", ""); t.Inlines.Clear(); t.Foreground = B(T.Dim); t.TextWrapping = TextWrapping.Wrap; t.Inlines.Add(new System.Windows.Documents.Run(Fmt.Gb(bytes)) { FontWeight = FontWeights.ExtraBold }); t.Inlines.Add(new System.Windows.Documents.Run($" in {ToolPages.Plural(n, "file")} you haven't opened in 90 days.")); t.Margin = new Thickness(0, 5, 0, 13); parts.Add((Cell(new StackPanel { Children = { Head("Downloads"), t, Btn("Tidy Downloads", () => h.Shell.Go("tool:tidy")).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Left; b.Padding = new Thickness(12, 0, 12, 0); b.Margin = new Thickness(1, 0, 0, 0); }) } }), 162)); }
        if (HomePage.Shown("home.recent"))
        {
            var v = new StackPanel(); v.Children.Add(Head("Recent files")); v.Children.Add(new Border { Height = 4 }); if (HomePage.Recent.Count == 0) v.Children.Add(Small("Files you open show up here.", true));
            foreach (var f in HomePage.Recent.Take(4)) { var d = new DockPanel { Height = 29 * Grow }; var i = Ui.FileIcon(f.Path, false, 18); i.Margin = new Thickness(0, 0, 7, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var w = Small(f.When); w.Margin = new Thickness(5, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(Say(f.Name)); v.Children.Add(Own((dc, r, s) => { if (s.Hover || s.Down) Box(dc, In(r, 0), 9, B(s.Down ? T.Selection : T.Hover)); if (s.Focus) Ring(dc, r, 9, T.Ink, 2.5); }, d, () => h.OpenRecent(f), $"{f.Name}, {f.When}").Also(p => p.ToolTip = f.Name)); } parts.Add((Cell(v), 236));
        }
        if (parts.Count == 0) return null; var across = narrow ? Math.Min(2, parts.Count) : parts.Count; var q = new Grid(); for (var i = 0; i < across; i++) q.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(narrow ? 1 : parts[i].w, GridUnitType.Star) });
        for (var i = 0; i < parts.Count; i++) { if (i % across == 0) q.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto, MinHeight = 154 }); var last = i == parts.Count - 1 && i % across == 0 && across == 2; var e = parts[i].e; e.Margin = new Thickness(i % across == 0 ? 0 : 4, i >= across ? 8 : 0, i % across == across - 1 || last ? 0 : 4, 0); At(q, e, i % across, i / across); if (last) Grid.SetColumnSpan(e, 2); }
        return new Skinned((dc, r, _) => { Box(dc, In(r, -1), 23, B(T.Dark ? Edge : C(0xD9559B))); Box(dc, r, 22, Slant(r, 135, (T.Dark ? C(0x6B2A50) : C(0xFFC2DF), 0), (T.Dark ? C(0x541C3E) : C(0xFF9CCB), 1))); Inner(dc, r, 22, 2, 1, A(Colors.White, T.Dark ? 0.2 : 0.9), 2); }, new Border { Child = q, Padding = new Thickness(8) }) { Margin = new Thickness(2, 13, 2, 0) };
    }
    /// The last 24 hours as one soft hill, its highest moment marked in gold.
    sealed class Hill : FrameworkElement
    {
        readonly SlumberSkin k; readonly List<Point> pts = new(); public Hill(SlumberSkin k, HomePage.DayFacts d)
        {
            this.k = k; IsHitTestVisible = false; if (d.Heart.Count < 3) return; const int n = 16; for (var i = 0; i <= n; i++) { var near = d.Heart.Where(p => Math.Abs(p.at - (double)i / n) <= 0.7 / n).ToList(); if (near.Count > 0) pts.Add(new Point((double)i / n, near.Average(p => p.bpm))); }
            var top = d.Heart.MaxBy(p => p.bpm); pts.RemoveAll(p => Math.Abs(p.X - top.at) < 0.6 / n); var at = pts.FindIndex(p => p.X > top.at); var peak = new Point(top.at, top.bpm); if (at < 0) pts.Add(peak); else pts.Insert(at, peak);
        }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight; if (pts.Count < 3 || w < 40 || h < 30) return; double lo = pts.Min(p => p.Y), hi = Math.Max(lo + 12, pts.Max(p => p.Y)); var q = pts.Select(p => new Point(p.X * w, h * 0.68 - (p.Y - lo) / (hi - lo) * (h * 0.68 - 8))).ToList();
            StreamGeometry Line(bool shut)
            {
                var g = new StreamGeometry(); using (var c = g.Open())
                {
                    c.BeginFigure(shut ? new Point(q[0].X, h) : q[0], shut, shut); if (shut) c.LineTo(q[0], false, false);
                    double Lean(int i) { if (i == 0 || i == q.Count - 1) return 0; double a = (q[i].Y - q[i - 1].Y) / (q[i].X - q[i - 1].X), b = (q[i + 1].Y - q[i].Y) / (q[i + 1].X - q[i].X); return a * b <= 0 ? 0 : 2 * a * b / (a + b); }      // never past a point it goes through
                    for (var i = 0; i < q.Count - 1; i++) { var d = (q[i + 1].X - q[i].X) / 3; c.BezierTo(new Point(q[i].X + d, q[i].Y + d * Lean(i)), new Point(q[i + 1].X - d, q[i + 1].Y - d * Lean(i + 1)), q[i + 1], !shut, true); }
                    if (shut) c.LineTo(new Point(q[^1].X, h), false, false);
                }
                g.Freeze(); return g;
            }
            dc.DrawGeometry(B(k.T.Dark ? k.T.Selection : C(0xFFC9E3)), null, Line(true)); dc.DrawGeometry(null, P(k.T.Accent, 2.4), Line(false)); dc.DrawEllipse(B(C(0xFFD36B)), P(k.T.Dark ? k.T.Bg : plum, 2), q.MinBy(p => p.Y), 5, 5);
        }
    }

    // MARK: Heart

    UIElement Heart(HeartPage h) => new Adapt(narrow =>
    {
        var v = new StackPanel { Margin = PageGap, MaxWidth = 1500 }; var awake = Ui.Toggle("", Triage.Remote.RemoteServer.Shared.KeepAwake, on => Triage.Remote.RemoteServer.Shared.SetKeepAwake(on, null), "Keep Awake"); awake.ToolTip = "Your PC doesn't go to sleep by itself while this is on.";
        v.Children.Add(new HeadRow(new Live(() => Ui.V(0, Say(HeartPage.Sentence, 32, 9, T.Accent, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); }), Line1($"Health {HeartPage.Health} of 100. {HeartPage.OnFor}."))), Ui.H(10, Say("Keep Awake", 14, c: T.Dim), awake, Btn("Health History", () => h.Shell.Go("tool:history")))));
        v.Children.Add(BigMirror(PulseSize.Heart, narrow ? 190 : 226, narrow ? 80 : 112, narrow ? 146 : 190, 24, null).Also(m => m.Margin = new Thickness(1, 24, 1, 0)));
        v.Children.Add(Heading("What's driving it").Also(t => t.Margin = new Thickness(0, 16, 0, 5))); v.Children.Add(new Live(() => Rows(h.Lines.Select(r => (UIElement?)Line(r)))) { HorizontalContentAlignment = HorizontalAlignment.Stretch });
        v.Children.Add(new Live(() => { var s = new StackPanel(); if (h.Tips is { Count: > 0 } tips) s.Children.Add(Section("Try this", null, Rows(tips.Select(t => (UIElement?)Item(PanFor(t.Symbol, "speedUp", 34), t.Title, t.Detail, t.ActionLabel != null ? Btn(t.ActionLabel, () => t.Action?.Invoke(), small: true) : null, null, "plain"))))); return s; }, seconds: 6) { HorizontalContentAlignment = HorizontalAlignment.Stretch });
        v.Children.Add(Btn("Temperatures and Fans", () => h.Shell.Go("tool:sensors")).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(1, 14, 0, 4); })); if (Slot("heart.foot", h) is FrameworkElement x) v.Children.Add(x); return Ui.Scroller(v);
    }, 760 * Grow);

    // MARK: Free Up Space

    readonly HashSet<string> shown = new();
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; var v = new StackPanel { Margin = new Thickness(26, 11, 22, 6), MaxWidth = 1500 }; v.Children.Add(Titled(c.Headline, Line1(CleanPage.Hint), Btn("Measure Again", c.Refresh), 14)); if (c.Done() is FrameworkElement done) v.Children.Add(done.Also(d => d.Margin = new Thickness(0, 0, 0, 14)));
        var r = Readings.Storage("Storage", null); v.Children.Add(new Tube(r.Fraction, "disk", r.Mark)); v.Children.Add(Ui.Row(Say($"{Fmt.Gb(Math.Max(0, s.DiskTotal - s.DiskFree))} used", 14, c: T.Dim), Say($"{Fmt.Gb(s.DiskFree)} free of {Fmt.Gb(s.DiskTotal)}", 14, c: T.Dim)).Also(x => x.Margin = new Thickness(0, 6, 0, 16)));
        var rows = new List<UIElement?>(); foreach (var t in c.Groups)
        {
            var on = c.IsTicked(t); var open = shown.Contains(t.Id); var g = Cols(36, 54, -1, 0, 0); g.MinHeight = 62 * Look.Density; g.Margin = new Thickness(12, 0, 12, 0); At(g, Tick(on, c.IsPartly(t), 22, () => c.Toggle(t), t.Title), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, PanFor(t.Symbol, on ? "makeRoom" : "pinned", 38), 1).HorizontalAlignment = HorizontalAlignment.Left;
            At(g, Mid(Ui.V(0, Say(t.Title, 15, 8, wrap: true), Small(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Id == "trash" ? CleanPage.Standing(t) : t.Detail, true))), 2).Margin = new Thickness(0, 6, 12, 6); At(g, Say(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", c.Measured(t) ? 17 : 14, 8, line: 22), 3).Margin = new Thickness(0, 0, 10, 0);
            if (t.Parts.Count > 0) At(g, new Press(Part.Icon, new KitIcon(open ? "down" : "chevron", 16), () => { if (!shown.Remove(t.Id)) shown.Add(t.Id); c.RenderKeepingScroll(); }, $"{(open ? "Hide" : "See")} what's in {t.Title}") { Width = 30, Height = 30, Padding = default, VerticalAlignment = VerticalAlignment.Center, ToolTip = open ? "Hide what's in it" : "See what's in it" }, 4);
            rows.Add(new Press(Part.Line, g, () => c.Toggle(t), $"{t.Title}, {Fmt.Gb(t.Size)}. {t.Detail}") { Padding = default, ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Measure Again", c.Refresh) } } }); if (!open) continue;
            var inside = new StackPanel { Margin = new Thickness(38, 4, 0, 8) }; inside.Children.Add(Ui.Row(Small($"{ToolPages.Plural(t.Parts.Count, "thing")}, biggest first"), Ui.H(4, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))));
            foreach (var part in t.Parts.Take(300)) { var p = part; var l = Cols(34, 30, -1, 0); l.MinHeight = 36 * Grow; l.Margin = new Thickness(8, 0, 8, 0); At(l, Tick(c.PartPicked(t, p), false, 22, () => c.TogglePart(t, p), p.Name), 0).HorizontalAlignment = HorizontalAlignment.Left; At(l, Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 20), 1).HorizontalAlignment = HorizontalAlignment.Left; At(l, Say(p.Name, 14, 7), 2).Margin = new Thickness(0, 0, 10, 0); At(l, Say(Fmt.Gb(p.Size)), 3); inside.Children.Add(new Press(Part.Line, l, () => c.TogglePart(t, p), $"{p.Name}, {Fmt.Gb(p.Size)}") { Padding = default, ToolTip = p.Path, ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(p.Path)) } } }); }
            if (t.Parts.Count > 300) inside.Children.Add(Small($"And {t.Parts.Count - 300:N0} smaller things.")); rows.Add(inside);
        }
        if (rows.Count > 0) v.Children.Add(Rows(rows)); if (Slot("clean.done", c) is FrameworkElement extra) v.Children.Add(extra);
        var go = Btn(c.ButtonText, c.ClearPicked, true, "space"); go.Height = 42 * Grow; go.Padding = new Thickness(24, 0, 24, 0); go.IsEnabled = c.CanClear; if (go.Content is Panel w) foreach (var t in w.Children.OfType<TextBlock>()) t.FontSize = 15 * Look.TextScale;
        var foot = new DockPanel { Margin = new Thickness(27, 6, 24, 16), MaxWidth = 1500 }; DockPanel.SetDock(go, Dock.Right); foot.Children.Add(go); foot.Children.Add(End(Say(c.Working ?? $"{Fmt.Gb(c.PickedBytes)} ticked")).Also(t => t.Margin = new Thickness(0, 0, 14, 0))); return new FootPanel(Ui.Scroller(new LeftColumn { Child = v }), new LeftColumn { Child = foot });
    }

    // MARK: Apps

    string picked = "";
    /// The app the page is about: the one picked, else the first you could quit. Never Triage by itself.
    AppUsage? Now(AppsPage a) => a.Shown.FirstOrDefault(x => x.Id == picked) ?? a.Shown.FirstOrDefault(x => !x.IsSystem && !Vitals.IsMe(x));
    UIElement Apps(AppsPage a)
    {
        Live list = null!, head = null!; void Again() { list.Refresh(); head.Refresh(); } a.Redraw = () => list.Refresh(); list = new Live(() => new Adapt(n => Listed(a, n, Again), 680 * Grow)) { HorizontalContentAlignment = HorizontalAlignment.Stretch };
        var field = Ui.Field(a.Words, "Find an app", 136 * Math.Min(1.2, Grow)); Aid.SetSign(field, "search"); field.TextChanged += (_, _) => a.Words = field.Text; Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, a.More()), "More", 14, false); var pick = Choice(new List<(string, string)> { ("cpu", "Processor"), ("memory", "Memory") }, a.SortedBy, a.SortBy);
        var top = new Live(() => { var x = Vitals.Apps.Where(y => !y.IsSystem && !Vitals.IsMe(y)).MaxBy(y => a.SortedBy == "cpu" ? y.Cpu : y.Memory); return Ui.V(0, Say(x == null ? a.Sentence : $"{x.Name} is using the most.", 32, 9, T.Accent, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); }), x == null ? null! : Line1($"{Fmt.Ram(x.Memory)} of memory and {x.Cpu:0}% of the processor.")); });
        head = new Live(() => { if (Now(a) is not { IsSystem: false } x || Vitals.IsMe(x)) return new Border(); var b = Btn($"Quit {(x.Name.Length > 16 ? "It" : x.Name)}", () => a.Quit(x), true); b.ToolTip = $"Asks {x.Name} to close the normal way, so you can save first."; return b; });
        return Ui.Scroller(new LeftColumn { Child = new StackPanel { Margin = PageGap, MaxWidth = 1500, Children = { new HeadRow(top, Ui.H(9, field, pick, more, head)) { Margin = new Thickness(0, 0, 0, 12) }, list, Small("Quit asks an app to close the normal way, so you can save first.", true).Also(t => t.Margin = new Thickness(0, 12, 0, 0)) } } });
    }
    UIElement Listed(AppsPage a, bool narrow, Action again)
    {
        double[] w = { 46, -1, 84 * Grow, narrow ? 0.001 : 226, 84 * Grow, 86 * Grow }; var v = new StackPanel(); var h = Cols(w); h.Height = 32 * Grow; h.Margin = new Thickness(12, 0, 12, 0);
        void Head(string t, string key, int col, bool right) { var on = a.SortedBy == key; var s = Ui.H(4, Ui.Lbl(t, 11, FontWeights.ExtraBold)); if (on) s.Children.Add(Icon(a.Ascending ? "up" : "down", 9, null).Also(i => i.Width = i.Height = 13)); At(h, new Press(Part.Head, s, () => a.Sort(key), $"Sort by {t}") { On = on, Height = 30 * Grow, HorizontalContentAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left }, col); } Head("App", "name", 1, false); Head("Processor", "cpu", 2, true); Head("Memory", "memory", 4, true); v.Children.Add(h); v.Children.Add(new Dotted()); var me = Now(a); var most = Math.Max(10, a.Shown.Select(x => x.Cpu).DefaultIfEmpty(0).Max() * 1.15); var first = true;
        foreach (var x in a.Shown)
        {
            var it = x; var on = me?.Id == x.Id; if (!first) v.Children.Add(new Border { Height = 1, Background = B(T.Dark ? A(T.Line, 0.6) : C(0xF9DCEA)), Margin = new Thickness(10, 0, 10, 0) }); first = false; var g = Cols(w); g.MinHeight = 52 * Look.Density; g.Margin = new Thickness(12, 0, 12, 0); var name = x.IsSystem ? "Windows" : x.Name; At(g, x.IsSystem ? new Pan(this, "computer", PanOf("settings"), 34) : AppIcon(x.ExePath, x.Name, 34), 0).HorizontalAlignment = HorizontalAlignment.Left;
            At(g, Say(name, 14, 8), 1).Also(t => { t.Margin = new Thickness(0, 0, 8, 0); t.ToolTip = name; }); At(g, End(Say($"{x.Cpu:0}%", 14, x.Cpu > 50 ? 8 : 6, x.Cpu > 50 ? T.Busy : null)), 2); if (!narrow) At(g, new Tube(x.Cpu < 0.5 ? 0 : x.Cpu / most, "cpu"), 3).Margin = new Thickness(26, 0, 0, 0); At(g, End(Say(Fmt.Ram(x.Memory))), 4); if (!x.IsSystem) At(g, End(Btn("Quit", () => a.Quit(it), small: true)), 5).Margin = new Thickness(0, 0, 1, 0);
            v.Children.Add(new Press(Part.Line, g, () => { if (picked == it.Id || on) a.Open(it); picked = it.Id; again(); }, $"{name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0.#}% of the processor.") { On = on, Padding = default, ContextMenu = a.MenuFor(x), ToolTip = on ? "Click again to see its processes" : null }); if (!a.IsOpen(x)) continue;
            foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var proc = p; var r = Cols(w); r.MinHeight = 30 * Grow; r.Margin = new Thickness(12, 0, 12, 0); At(r, Small($"{p.Name}, {p.Pid}"), 1).ToolTip = p.Path; At(r, End(Small(Fmt.Pct(p.Cpu))), 2); At(r, End(Small(Fmt.Ram(p.Memory))), 4); if (!x.IsSystem) At(r, End(Link("End", () => a.End(it, proc))), 5); v.Children.Add(r); }
        }
        if (first) v.Children.Add(Say("No app by that name is running.", 14, c: T.Dim).Also(t => t.Margin = new Thickness(12, 14, 12, 12)));
        return new Box(Part.Card, v) { Padding = new Thickness(6, 2, 6, 6), Margin = new Thickness(1) };
    }

    // MARK: Tools

    UIElement Hub(ToolsHub t)
    {
        Live grid = null!; var find = Ui.Field(t.Query, "Find a tool", 210 * Math.Min(1.2, Grow)); Aid.SetSign(find, "search"); find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); }; var many = Tools.Categories.Sum(c => Tools.In(c).Count());
        grid = new Live(() =>
        {
            var groups = t.Groups; if (groups.Count == 0) return Empty("tools", "No tool by that name.", "Try what you want done: rename, space, internet.", null); var v = new StackPanel();
            foreach (var (name, tools) in groups) { v.Children.Add(Heading(name).Also(x => x.Margin = new Thickness(0, v.Children.Count == 0 ? 0 : 13, 0, 7))); v.Children.Add(new UniformGridAuto(186 * Grow, 9, tools.Select(d => (UIElement)Pocket(d.Symbol, name, d.Title, d.Id == "clean" && Leftovers.Total is double b and > 5e8 ? $"{Fmt.Gb(b)} to free up" : d.Blurb, () => t.Open(d)).Also(x => { x.ContextMenu = t.MenuFor(d); x.VerticalAlignment = VerticalAlignment.Stretch; })))); } return v;
        }, onTick: false) { HorizontalContentAlignment = HorizontalAlignment.Stretch };
        return Ui.Scroller(new StackPanel { Margin = PageGap, MaxWidth = 1500, Children = { Titled("Tools", Line1($"{many} tools. Click one to open it."), find), grid } });
    }

    // MARK: Settings

    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var list = new StackPanel(); foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(11, Icon(i.Icon, 13, B(T.Accent)), Ui.Lbl(i.Title, 13, FontWeights.Bold)), () => pick(i.Id), i.Title) { On = on, Height = HeightOf(Part.Nav), Margin = new Thickness(0, 0, 0, 1) }); } KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        var g = Cols(172 * Math.Min(1.2, Grow), 16, -1); g.Tag = items.FirstOrDefault(i => i.Id == now)?.Title; At(g, new Box(Part.Side, Ui.Scroller(list)) { Padding = new Thickness(6), Margin = new Thickness(1, 1, 0, 4) }, 0); At(g, Ui.Scroller(new LeftColumn { Child = new Border { Child = body, Padding = new Thickness(1, 1, 8, 16), MaxWidth = 980 } }), 2); return g;
    }
    public override UIElement? Slot(string where, PageBase? page)
    {
        if (where != "settings.first") return base.Slot(where, page); var now = CaseName; var row = Ui.H(4);
        foreach (var c in Cases) { var id = c; row.Children.Add(Own((dc, r, s) => { if (s.Hover) Box(dc, r, 99, B(T.Hover)); if (s.Focus) Ring(dc, r, 99, T.Ink, 2.5); }, new Gem(CaseDot(c), 20, c == now), () => { if (id == CaseName) return; Store.Set("slumber.case", id == Cases[0] ? null : id); Look.Reload(); }, c == now ? $"{c}, on now" : c, 42, 42).Also(p => p.ToolTip = c)); } return Setting("Case color", "Bubblegum, Grape Soda, Tangerine, or Pool Party.", row);
    }

    // MARK: Files

    public override bool OwnsFiles => true;
    public override bool FilesSays => false;
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        ((FrameworkElement)path).VerticalAlignment = VerticalAlignment.Center;
        if (!two) { ((FrameworkElement)path).MaxWidth = 420 * Grow; ((FrameworkElement)path).HorizontalAlignment = HorizontalAlignment.Left; return Titled(title, path, tools as FrameworkElement); }
        var t = Say(title, 21, 9, active ? T.Accent : T.Dim); AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); if (nav is Panel n) foreach (var p in n.Children.OfType<Press>()) p.Width = p.Height = 28; var wrap = new WrapPanel();
        if (tools is Panel q) foreach (var e in q.Children.OfType<FrameworkElement>().ToList())
        {
            q.Children.Remove(e); if (e is Press p) p.Width = p.Height = 28; else if (e is TextBox f) { f.Width = 96 * Math.Min(1.2, Grow); f.MinHeight = 0; f.Height = 30 * Grow; }
            else if (e is Box { Child: Panel v } b) { b.Height = 30; foreach (var (x, i) in v.Children.OfType<Press>().Select((x, i) => (x, i))) { x.Content = Icon(i == 0 ? "list" : "grid", 11, null); x.Width = 30; x.Height = 24; x.Padding = default; x.ToolTip = i == 0 ? "List" : "Grid"; } }
            e.Margin = new Thickness(0, 5, 5, 0); wrap.Children.Add(e);
        }
        var top = new DockPanel(); DockPanel.SetDock(nav, Dock.Left); top.Children.Add(nav); top.Children.Add(t.Also(x => x.Margin = new Thickness(9, 0, 0, 0))); return new StackPanel { Margin = new Thickness(8, 8, 4, 4), Children = { top, path, wrap } };
    }
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var two = f.Panes.Count > 1; var big = Math.Min(1.2, Grow); double side = 158 * big, look = 214 * big, gap = 14; var g = Cols(side, gap, -1, gap, look); g.Margin = new Thickness(27, 11, 23, 13); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition()); if (!two) Grid.SetColumnSpan(At(g, f.Panes[0].head, 0), 5);
        Box? places = null; if (f.Places is ScrollViewer { Content: StackPanel list } p)
        {
            // one short list: the groups get a dotted rule, and how full a drive is waits in its tip
            list.Margin = default; foreach (var i in Enumerable.Range(0, list.Children.Count)) if (list.Children[i] is TextBlock) { list.Children.RemoveAt(i); list.Children.Insert(i, new Dotted(6, 6)); } else if (list.Children[i] is Press { Content: DockPanel { Children.Count: > 1 } row } x && row.Children[0] is TextBlock note) { x.ToolTip = note.Text; note.Visibility = Visibility.Collapsed; }
            foreach (var x in list.Children.OfType<Press>()) x.Height = 34 * Grow; places = At(g, new Box(Part.Side, p) { Padding = new Thickness(6) }, 0, 1);
        }
        var mid = At(g, new Grid(), 2, 1); foreach (var ((head, body), i) in f.Panes.Select((x, i) => (x, i)))
        {
            mid.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel(); if (two) { DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); } if (i == f.Panes.Count - 1) { var foot = Ui.V(0, new Dotted(), Loose(f.Foot)); f.Foot.Margin = new Thickness(-10, -4, -6, -4); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); } d.Children.Add(body); At(mid, new Box(Part.Card, d) { Padding = new Thickness(6, 2, 6, 4), Margin = new Thickness(i > 0 ? 6 : 0, 0, i < f.Panes.Count - 1 ? 6 : 0, 0) }, i);
        }
        Box? shelf = null; if (f.Preview is { } look_) { look_.Background = Brushes.Transparent; look_.BorderThickness = default; look_.Margin = default; shelf = At(g, new Box(Part.Card, look_) { Padding = new Thickness(2) }, 4, 1); }
        void Fit()
        {
            // names first: the preview steps aside before they're cut, then the folders do
            var w = g.ActualWidth; if (w <= 0) return; var need = (two ? 720 : 430) * Grow; var folders = places != null && w - side - gap >= (two ? 580 : 380) * Grow; var room = w - (folders ? side + gap : 0); var show = shelf != null && room - look - gap >= need;
            if (places != null) places.Visibility = folders ? Visibility.Visible : Visibility.Collapsed; if (shelf != null) shelf.Visibility = show ? Visibility.Visible : Visibility.Collapsed; var wide = new[] { folders ? side : 0, folders ? gap : 0, -1, show ? gap : 0, show ? look : 0 }; for (var i = 0; i < 5; i++) if (i != 2 && Math.Abs(g.ColumnDefinitions[i].Width.Value - wide[i]) > 0.1) g.ColumnDefinitions[i].Width = new GridLength(wide[i]);
        }
        f.Refit = Fit; g.SizeChanged += (_, _) => Fit(); return g;
    }
    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        var v = new StackPanel { Margin = new Thickness(14) }; v.Children.Add(new Box(Part.Well, p.Picture) { Height = 138, Padding = new Thickness(10), Margin = new Thickness(0, 0, 0, 12) }); v.Children.Add(Say(p.Item.Name, 15, 8, wrap: true)); v.Children.Add(Small(p.Item.Size > 0 ? $"{Kinds.Say(p.Item.Kind)}, {Fmt.Bytes(p.Item.Size)}" : Kinds.Say(p.Item.Kind), true)); v.Children.Add(Small($"Changed {FilesPage.Short(p.Item.Modified)}")); v.Children.Add(new Dotted(12, 12)); v.Children.Add(Heading("Can I delete this?")); v.Children.Add(Say(p.Verdict, 14, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; t.Margin = new Thickness(0, 3, 0, 12); }));
        if (p.Level != "Don't touch") { v.Children.Add(Btn("Move to Recycle Bin", p.Trash, p.Level is "Safe to delete" or "Probably safe").Also(b => { b.HorizontalAlignment = HorizontalAlignment.Stretch; b.Padding = new Thickness(6, 0, 6, 0); })); v.Children.Add(Small("You can undo this.").Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(0, 9, 0, 10); })); }
        Press more = null!; more = Btn("More", () => Nav.Open(more, p.Menu()), small: true); var foot = new UniformGrid { Rows = 1, Margin = new Thickness(-4, 0, -4, 0) }; foreach (var b in new[] { Btn("Open", p.Open, small: true), more }) { b.HorizontalAlignment = HorizontalAlignment.Stretch; b.Margin = new Thickness(5, 0, 5, 2); foot.Children.Add(b); } v.Children.Add(foot); return Ui.Scroller(v);
    }
}
