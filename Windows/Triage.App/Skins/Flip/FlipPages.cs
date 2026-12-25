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

public sealed partial class FlipSkin
{
    public override IReadOnlyList<Extra> Extras { get; } = new[] { new Extra("parts", "Show the parts inside", "Off makes the plastic solid.") };
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), ToolsHub t => Hub(t), _ => base.Takeover(page) };

    // MARK: The lit keys

    internal sealed record Job(string Icon, string Title, Action<FrameworkElement> Act, bool Main = false, string? Tip = null);
    PreviewSpec? file; Func<bool> chosen = () => false; string app = "";
    internal List<Job> KeysFor(Shell shell, PageBase? page, string route)
    {
        Job To(string icon, string title, string to) => new(icon, title, _ => shell.Go(to)); var speed = new Job("speedup", "Speed Up", _ => { Store.Set("apps.sort", "cpu"); shell.Go("apps"); }); var space = To("space", "Free Up Space", "clean"); var history = To("history", "Health History", "tool:history"); var o = new List<Job>();
        switch (page)
        {
            case HomePage h: return h.Actions.Select(a => new Job(a.Icon, a.Title, a.Act, false, a.Caption)).ToList();
            case HeartPage: return new() { speed, space, To("hardware", "Hardware", "hardware"), history };
            case CleanPage c: o.Add(new("space", c.ButtonText, _ => { if (c.CanClear) c.ClearPicked(); }, c.CanClear)); o.Add(new("autopilot", "Look Again", _ => c.Refresh())); o.Add(To("diskmap", "Disk Map", "tool:diskmap")); o.Add(To("forgotten", "Forgotten Files", "tool:forgotten")); return o;
            case AppsPage a: if (Now(a) is { IsSystem: false } x) o.Add(new("close", $"Quit {(x.Name.Length > 14 ? "It" : x.Name)}", _ => a.Quit(x), true, $"Asks {x.Name} to close the normal way, so it can offer to save.")); else o.Add(speed); o.Add(To("startup", "Startup Items", "tool:startup")); o.Add(To("network", "Network by App", "tool:network")); o.Add(To("uninstaller", "App Uninstaller", "tool:uninstaller")); return o;
            case HardwarePage: return new() { To("drives", "Drive Health", "tool:diskhealth"), To("sensors", "Temperatures and Fans", "tool:sensors"), To("wifi", "Wi-Fi", "tool:wifi"), history };
            case ToolsHub: return new() { speed, space, To("tidy", "Tidy Downloads", "tool:tidy"), To("diskmap", "Disk Map", "tool:diskmap") };
            case FilesPage when file is { } f && chosen(): o.Add(new("folder", "Open", _ => f.Open(), true)); o.Add(new("rename", "Rename", _ => f.Rename())); o.Add(new("clipboard", "Copy", _ => f.Copy())); if (f.Level != "Don't touch") o.Add(new("trash", "Move to Recycle Bin", _ => f.Trash())); o.Add(new("more", "More", e => Nav.Open(e, f.Menu()))); return o;
            case FilesPage: return new() { To("tidy", "Tidy Downloads", "tool:tidy"), space, To("dupes", "Duplicate Finder", "tool:duplicates"), To("diskmap", "Disk Map", "tool:diskmap") };
            case SettingsPage: if (shell.CanUndo) o.Add(new("undo", "Undo", _ => shell.Undo())); o.Add(To("alerts", "Alerts", "tool:alerts")); o.Add(new("help", "Help", _ => Help.Show(shell))); return o;
        }
        o.Add(To("tools", "All Tools", "tools")); if (route.StartsWith("tool:") && Tools.Find(route[5..]) is { } d) { var on = Tools.Favorites.Contains(d.Id); o.Add(new(on ? "close" : "add", on ? "Unpin" : "Pin to the Side", _ => { Tools.Pin(d.Id, !on); shell.Rebuild(); })); } if (shell.CanUndo) o.Add(new("undo", "Undo", _ => shell.Undo())); else o.Add(space); o.Add(new("help", "Help", _ => Help.Show(shell))); return o;
    }

    // MARK: Home

    public override UIElement Home(HomePage h) => new Adapt(narrow =>
    {
        var v = new StackPanel { Margin = new Thickness(16, 13, narrow ? 20 : 16, 12) }; var calm = HeartPage.Sentence; var line = new TextBlock { FontFamily = Font, FontSize = 14 * Look.TextScale, FontWeight = FontWeights.Medium, Foreground = B(T.Ink), TextWrapping = TextWrapping.Wrap }; line.Inlines.Add(new System.Windows.Documents.Run((calm.StartsWith("Nothing") ? "Your PC is running easy." : calm) + " ")); line.Inlines.Add(new System.Windows.Documents.Run(h.Waiting.Count > 0 ? h.Sentence : "Nothing needs you.") { FontWeight = FontWeights.Bold });
        v.Children.Add(Ui.Row(Ui.V(0, Say(HomePage.Greeting, 25, 8, line: 28).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1)), line), new Live(() => Ui.V(0, Small(Vitals.Now.ToString("dddd, MMMM d")).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), Small(Vitals.Now.ToString("h:mm tt")).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right))).Also(x => x.VerticalAlignment = VerticalAlignment.Bottom)));
        foreach (var n in h.Waiting) v.Children.Add(Gap(NeedRow(n), 0, 9)); if (Needs.Count > h.Waiting.Count) v.Children.Add(Go("See All in Alerts", () => h.Shell.Go("tool:alerts")).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left)); if (h.Notices() is { Count: > 0 } notes) v.Children.Add(Rows(notes));
        var tall = (narrow ? 92.0 : 150) * Grow; v.Children.Add(Gap(new Press(Part.Act, Beating(PulseSize.Big, tall, 142 * Math.Min(1.2, Grow), () => Ui.V(narrow ? 0 : 8, Say($"{Vitals.Bpm:0}", narrow ? 50 : 68, 8, Colors.White, line: narrow ? 52 : 62), Pair("bpm, ", Vitals.Word)).Also(x => x.Margin = new Thickness(18, 0, 0, 0))), () => h.Shell.Go("heart"), "Heart. One heartbeat for the whole computer.") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch }, 0, 11));
        v.Children.Add(Gap(new Live(() => Meters(h, narrow)), 0, 10)); v.Children.Add(new Dotted(11, 10)); var day = Quarter(h, narrow); v.Children.Add(day); if (Slot("home", h) is FrameworkElement x) v.Children.Add(x); return Ui.Scroller(v);
    }, 860 * Math.Max(1, Grow));
    TextBlock Pair(string a, string b) { var t = Say("", 14, c: Colors.White); t.Inlines.Clear(); t.Inlines.Add(new System.Windows.Documents.Run(a) { Foreground = B(WellDim) }); t.Inlines.Add(new System.Windows.Documents.Run(b) { FontWeight = FontWeights.Bold }); return t; }
    FrameworkElement Meters(HomePage h, bool narrow)
    {
        // the two you'd act on have their buttons; with less room, or something past its mark, every reading gets a plain bar
        var all = h.Lines; var two = !narrow && all.All(r => !r.Past) ? all.Where(r => r.Id is "disk" or "mem").ToList() : all; if (two.Count == 0) two = all; var g = new Grid(); var plain = two.Count != 2 || narrow; var n = Math.Min(3, Math.Max(1, two.Count));
        for (var i = 0; i < n * 2 - 1; i++) g.ColumnDefinitions.Add(new ColumnDefinition { Width = i % 2 == 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(plain ? 16 : 30) }); for (var i = 0; i <= (two.Count - 1) / n; i++) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        foreach (var (r, i) in two.Select((r, i) => (r, i))) { var top = Ui.Row(Ui.H(8, Icon(PicOf(r.Id), 14, null), Say(r.Name, 14, 7)), Say(plain ? Said(r) : r.Id == "disk" ? $"{r.Value} {r.Of}" : $"{Said(r)} used")); top.Height = 24 * Grow; var bar = new Gauge(r); FrameworkElement low = bar; if (!plain) { var d = new DockPanel { Height = 30 * Grow }; var b = Btn(r.Id == "disk" ? "Free Up Space" : "See Apps", () => r.Open?.Invoke(), small: true); b.Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); d.Children.Add(bar); low = d; } var v = Ui.V(1, top, low); v.ToolTip = $"{(r.Who.Length > 0 ? r.Who + ". " : "")}{r.Tip}"; At<FrameworkElement>(g, plain ? new Press(Part.Act, v, r.Open, $"{r.Name}, {Said(r)}") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch } : v, i % n * 2, i / n); }
        return g;
    }
    FrameworkElement Quarter(HomePage h, bool narrow)
    {
        var day = HomePage.Day(); var parts = new List<FrameworkElement>(); FrameworkElement Head(string t, string? right) => Ui.Row(Say(t, 14, 8), right == null ? null : Say(right, 14, 8));
        if (HomePage.Shown("home.screentime"))
        {
            var v = new StackPanel(); v.Children.Add(Head("Screen time", Fmt.Span(day.Screen))); v.Children.Add(Small("Last 24 hours")); var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); foreach (var a in day.Apps.Take(4)) { var g = Cols(28, -2.1, -1, 56 * Grow); g.Height = 27 * Grow; At(g, AppIcon(null, a.Name, 20), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(a.Name).Also(t => t.ToolTip = a.Name), 1); At(g, new Gauge(a.Secs / most, "peach", null, 11), 2).Margin = new Thickness(6, 0, 0, 0); At(g, Say(Fmt.Span(a.Secs)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); v.Children.Add(g); } parts.Add(v);
            parts.Add(new Press(Part.Act, Ui.V(0, Say("Heart, last 24 hours", 14, 8), Small(Hearts(day)), new Hill(this, day) { Height = 110 }), () => h.Shell.Go("tool:history"), "Heart, last 24 hours. Opens Health History.") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Top });
        }
        if (HomePage.OldDownloads is var (n, bytes) && n > 0) parts.Add(Ui.V(0, Head("Downloads", Fmt.Gb(bytes)), Small($"{n} files you haven't opened in 90 days.", wrap: true).Also(t => t.Margin = new Thickness(0, 3, 0, 0)), Ui.H(14, new[] { "installer", "archive", "video", "picture" }.Select(i => (UIElement)Icon(i, 26, null)).ToArray()).Also(x => x.Margin = new Thickness(0, 11, 0, 12)), Btn("Tidy Downloads", () => h.Shell.Go("tool:tidy"), small: true).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left)));
        if (HomePage.Shown("home.recent"))
        {
            var v = new StackPanel(); v.Children.Add(Say("Recent files", 14, 8)); foreach (var f in HomePage.Recent.Take(4)) { var d = new DockPanel { Height = 30 * Grow }; var i = Ui.FileIcon(f.Path, false, 20); i.Margin = new Thickness(0, 0, 7, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var w = Small(f.When); w.Margin = new Thickness(6, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(Say(f.Name)); v.Children.Add(new Press(Part.Line, d, () => h.OpenRecent(f), $"{f.Name}. Changed {f.When}.") { Padding = default }); }
            if (HomePage.Recent.Count == 0) v.Children.Add(Small("Files you open show up here.", wrap: true)); parts.Add(v);
        }
        var across = narrow ? 2 : 4; var q = new Grid(); foreach (var w in narrow ? new[] { 1.0, 1 } : new[] { 1, 1.2, 0.94, 1.16 }) q.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(w, GridUnitType.Star) }); for (var i = 0; i < parts.Count; i++) { if (i % across == 0) q.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); parts[i].Margin = new Thickness(i % across == 0 ? 0 : 13, i >= across ? 14 : 0, i % across == across - 1 ? 0 : 13, 0); parts[i].VerticalAlignment = VerticalAlignment.Top; At(q, parts[i], i % across, i / across); } return q;
    }
    static string Hearts(HomePage.DayFacts d) => $"Average {d.Average:0}, highest {d.High:0}{(d.HighAt is DateTime t ? $" at {t:h:mm tt}" : "")}";
    /// The last 24 hours as a soft hill, with the line where Busy starts.
    sealed class Hill : FrameworkElement
    {
        readonly FlipSkin k; readonly HomePage.DayFacts d; public Hill(FlipSkin k, HomePage.DayFacts d) { this.k = k; this.d = d; }
        FormattedText F(string s) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(k.Font, FontStyles.Normal, FontWeights.Medium, FontStretches.Normal), 12 * Look.TextScale, B(k.T.Dim), 1.25);
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth - 12, h = ActualHeight, low = h - 21 * Look.TextScale, top = 14; if (w < 60 || low < top + 20) return; double lo = Math.Min(50, d.Heart.Select(p => p.bpm).DefaultIfEmpty(50).Min() - 4), hi = Math.Max(114, d.High + 2); double Y(double v) => low - (v - lo) / (hi - lo) * (low - top); double X(double at) => 6 + at * w; var ink = new Pen(B(k.T.Ink), 1.75) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; ink.Freeze();
            var pts = new List<Point>(); if (d.Heart.Count > 2) { const int n = 46; for (var i = 0; i <= n; i++) { var near = d.Heart.Where(p => Math.Abs(p.at - (double)i / n) <= 0.5 / n + 0.002).ToList(); if (near.Count > 0) pts.Add(new Point(X((double)i / n), Y(near.Average(p => p.bpm)))); } var m = d.Heart.MaxBy(p => p.bpm); var peak = new Point(X(m.at), Y(m.bpm)); var at = pts.FindIndex(p => p.X > peak.X); pts.RemoveAll(p => Math.Abs(p.X - peak.X) < w / n * 0.7); at = pts.FindIndex(p => p.X > peak.X); if (at < 0) pts.Add(peak); else pts.Insert(at, peak); }
            if (pts.Count > 2) { Geometry G(bool shut) { var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(shut ? new Point(pts[0].X, low) : pts[0], shut, shut); foreach (var p in pts) c.LineTo(p, !shut, true); if (shut) c.LineTo(new Point(pts[^1].X, low), false, false); } g.Freeze(); return g; } dc.DrawGeometry(B(k.T.Selection), null, G(true)); Busy(); dc.DrawGeometry(null, ink, G(false)); var m = pts.MinBy(p => p.Y); dc.DrawEllipse(B(k.Fill6("peach")), ink, m, 4, 4); dc.DrawEllipse(B(k.T.Accent), ink, pts[^1], 4, 4); } else Busy();
            void Busy() { var p = new Pen(B(k.Mark), 1.5) { DashStyle = new DashStyle(new double[] { 1.5, 3 }, 0) }; p.Freeze(); dc.DrawLine(p, new Point(6, Y(100)), new Point(6 + w, Y(100))); var t = F("Busy starts at 100"); dc.DrawText(t, new Point(6 + w - t.Width, Y(100) - t.Height)); }
            dc.DrawLine(ink, new Point(6, low), new Point(6 + w, low)); var now = Vitals.Now; var from = now.AddHours(-24); void Hour(string s, double x, double side) { var t = F(s); dc.DrawText(t, new Point(Math.Clamp(x - t.Width * side, 0, Math.Max(0, w + 12 - t.Width)), low + 4)); } Hour(from.AddMinutes(30).ToString("h tt"), 6, 0); Hour("Now", 6 + w, 1); foreach (var (f, _) in new[] { (0.35, 0), (0.68, 0) }) { var q = from.AddHours(24 * f); q = q.Date.AddHours(Math.Round(q.TimeOfDay.TotalHours)); Hour(q.ToString("h tt"), X((q - from).TotalHours / 24), 0.5); }
        }
    }

    // MARK: Heart

    UIElement Heart(HeartPage h) => Under(Titled("heart", "Heart", null, "One heartbeat for the whole computer"), new Adapt(narrow =>
    {
        var v = new StackPanel { Margin = new Thickness(16, 12, narrow ? 20 : 16, 12) }; v.Children.Add(Beating(PulseSize.Heart, (narrow ? 150 : 204) * Grow, 196 * Math.Min(1.2, Grow), () => Ui.V(narrow ? 2 : 6, Say($"{Vitals.Bpm:0}", narrow ? 78 : 104, 8, Colors.White, line: narrow ? 68 : 88), Pair("bpm, ", Vitals.Word).Also(t => { t.FontSize = 17 * Look.TextScale; t.LineHeight = 22 * Look.TextScale; }), Say($"Health {HeartPage.Health} of 100", c: WellDim)).Also(x => x.Margin = new Thickness(22, 0, 0, 0))));
        var a = Ui.V(0, Say("What it's made of", 14, 8), new Live(() => Rows(h.Lines.Select(r => (UIElement?)Line(r)))), new Live(() => { var s = new StackPanel(); if (h.Tips is { Count: > 0 } tips) s.Children.Add(Section("Try this", null, Rows(tips.Select(t => (UIElement?)Item(Icon(t.Symbol, 16, null), t.Title, t.Detail, t.ActionLabel != null ? Btn(t.ActionLabel, () => t.Action?.Invoke(), small: true) : null, null, "plain"))))); return s; }, seconds: 6)); var d = HomePage.Day(); var b = Ui.V(0, Say("Last 24 hours", 14, 8), Small(Hearts(d)), new Hill(this, d) { Height = 122 }, Small("Under 100 is Calm, 100 to 139 is Busy, 140 and up is Working hard.", wrap: true).Also(t => t.Margin = new Thickness(0, 4, 0, 0))); if (Slot("heart.foot", h) is FrameworkElement x) b.Children.Add(x);
        if (narrow) { v.Children.Add(Gap(a, 0, 12)); v.Children.Add(Gap(b, 0, 16)); } else { var g = Cols(-1, 26, 300); g.Margin = new Thickness(0, 12, 0, 0); At(g, a, 0); At(g, b, 2); v.Children.Add(g); } return Ui.Scroller(v);
    }, 860 * Grow));

    // MARK: Free Up Space

    readonly HashSet<string> shown = new();
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; var v = new StackPanel { Margin = new Thickness(22, 14, 22, 16), MaxWidth = PageWidth }; if (c.Done() is FrameworkElement done) v.Children.Add(done); var go = Btn(c.ButtonText, c.ClearPicked, true); go.Height = 40 * Grow; go.Padding = new Thickness(20, 0, 20, 0); go.IsEnabled = c.CanClear; go.VerticalAlignment = VerticalAlignment.Bottom;
        v.Children.Add(Ui.Row(Ui.V(0, Say(Fmt.Gb(c.PickedBytes), 46, 8, line: 48), Say(c.Working ?? (c.AllMeasured ? c.Total > 0 ? $"ticked, of {Fmt.Gb(c.Total)} you could free up" : "There's nothing to clear" : "Looking for what could go"))), go)); if (c.Total > 0) v.Children.Add(Gap(new Segments(this, c), 0, 14, 0, 6)); var i = 0;
        foreach (var t in c.Groups)
        {
            if (i++ > 0) v.Children.Add(new Dotted()); var on = c.IsTicked(t); var g = Cols(36, 44, -1, 0, 104 * Grow); g.Height = 62 * Grow; g.Margin = new Thickness(4, 0, 4, 0); At(g, Tick(on, c.IsPartly(t), 22, () => c.Toggle(t), t.Title), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Icon(t.Symbol, 28, null), 1).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.V(0, Say(t.Title, 15, 7), Small(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail).Also(x => x.ToolTip = t.Detail)).Also(x => x.VerticalAlignment = VerticalAlignment.Center), 2);
            var open = shown.Contains(t.Id); if (t.Parts.Count > 0) At(g, new Press(Part.Link, Ui.H(5, Ui.Lbl(open ? "Hide what's in it" : "See what's in it", 12, FontWeights.Bold), Chevron().Also(x => { if (open) { x.RenderTransformOrigin = new Point(0.5, 0.5); x.RenderTransform = new RotateTransform(90); } })), () => { if (!shown.Remove(t.Id)) shown.Add(t.Id); c.RenderKeepingScroll(); }, $"See what's in {t.Title}") { Height = 28 * Grow, VerticalAlignment = VerticalAlignment.Center }, 3); At(g, Say(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", c.Measured(t) ? 24 : 14, 8, line: 28).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right), 4);
            v.Children.Add(new Press(Part.Line, g, () => c.Toggle(t), $"{t.Title}, {Fmt.Gb(t.Size)}. {t.Detail}") { ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } } }); if (!open) continue;
            v.Children.Add(Gap(Ui.Row(Small($"{ToolPages.Plural(t.Parts.Count, "thing")}, biggest first"), Ui.H(4, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))), 40, 0, 4)); foreach (var part in t.Parts.Take(300)) { var p = part; var r = Cols(34, 30, -1, 0); r.Height = 34 * Grow; r.Margin = new Thickness(4, 0, 4, 0); At(r, Tick(c.PartPicked(t, p), false, 22, () => c.TogglePart(t, p), p.Name), 0).HorizontalAlignment = HorizontalAlignment.Left; At(r, Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 20), 1).HorizontalAlignment = HorizontalAlignment.Left; At(r, Say(p.Name), 2); At(r, Say(Fmt.Gb(p.Size)), 3); v.Children.Add(new Press(Part.Line, r, () => c.TogglePart(t, p), $"{p.Name}, {Fmt.Gb(p.Size)}") { Margin = new Thickness(36, 0, 0, 0), ToolTip = p.Path, ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(p.Path)) } } }); } if (t.Parts.Count > 300) v.Children.Add(Gap(Small($"And {t.Parts.Count - 300:N0} smaller things."), 40));
        }
        if (Slot("clean.done", c) is FrameworkElement extra) v.Children.Add(extra); v.Children.Add(Small("Your own files go to the Recycle Bin first, and you can undo that. Caches are deleted now, and your apps make new ones. The bin itself is never ticked for you.", wrap: true).Also(t => t.Margin = new Thickness(0, 12, 0, 0))); View?.Dispatcher.BeginInvoke(() => View?.Keys());
        return Under(Titled("space", "Free Up Space", null, $"{Fmt.Gb(s.DiskFree)} free of {Fmt.Gb(s.DiskTotal)}"), Ui.Scroller(new LeftColumn { Child = v }));
    }
    /// Everything that could go, side by side at its size; what's ticked is colored in.
    sealed class Segments : Grid
    {
        public Segments(FlipSkin k, CleanPage c)
        {
            Height = 34; var ink = new[] { "aqua", "lemon", "lilac", "peach", "leaf" }; var n = 0; foreach (var t in c.Groups.Where(t => t.Size > 0)) { ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(t.Size, c.Total * 0.012), GridUnitType.Star) }); var on = c.IsTicked(t); var words = k.Say(Fmt.Gb(t.Size), 13, 7, on && k.T.Dark ? FlipSkin.C(0x160B33) : null); words.Margin = new Thickness(9, 0, 4, 0); words.TextTrimming = TextTrimming.None; var b = new Press(Part.Act, new Border { Background = B(on ? k.Fill6(ink[n++ % 5]) : k.T.Surface), BorderBrush = B(k.T.Ink), BorderThickness = new Thickness(1.5), CornerRadius = new CornerRadius(9), Child = words, ClipToBounds = true }, () => c.Toggle(t), $"{t.Title}, {Fmt.Gb(t.Size)}") { ToolTip = t.Title, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Margin = new Thickness(ColumnDefinitions.Count > 1 ? 4 : 0, 0, 0, 0) }; b.SizeChanged += (_, e) => words.Visibility = e.NewSize.Width < 60 * Grow ? Visibility.Hidden : Visibility.Visible; SetColumn(b, ColumnDefinitions.Count - 1); Children.Add(b); }
        }
    }

    // MARK: Apps

    AppUsage? Now(AppsPage a) => a.Shown.FirstOrDefault(x => x.Id == app) ?? a.Shown.FirstOrDefault();
    UIElement Apps(AppsPage a)
    {
        Live list = null!; list = new Live(() => new Adapt(n => Listed(a, n, () => { list.Refresh(); View?.Keys(); }), 700 * Grow)); Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, a.More()), "More", 13, false); a.Redraw = () => { list.Refresh(); View?.Keys(); }; var field = Ui.Field(a.Words, "Find an app", 130); field.Height = 30 * Grow; field.MinHeight = 0; field.TextChanged += (_, _) => a.Words = field.Text;
        var figures = new Live(() => { var s = Vitals.Snap; FrameworkElement F(string n, string t) => Ui.H(6, Say(n, 28, 8, line: 32), Say(t).Also(x => { x.VerticalAlignment = VerticalAlignment.Bottom; x.Margin = new Thickness(0, 0, 0, 3); })); return Ui.H(36, F(Fmt.Ram(s.MemUsed).Replace(" GB", ""), $"of {Fmt.Ram(s.MemTotal)} memory used"), F($"{s.Cpu:0}%", "of the processor busy")); });
        return Under(Titled("apps", "Apps", Ui.H(8, field, Choice(new List<(string, string)> { ("memory", "Memory"), ("cpu", "Processor") }, a.SortedBy, a.SortBy), more)), Ui.Scroller(new LeftColumn { Child = new StackPanel { MaxWidth = PageWidth, Margin = new Thickness(20, 14, 20, 14), Children = { figures, Gap(list, 0, 6), Small("Quit asks each app to close the normal way, so you can save first.").Also(t => t.Margin = new Thickness(0, 12, 0, 0)) } } }));
    }
    UIElement Listed(AppsPage a, bool narrow, Action again)
    {
        double[] w = narrow ? new[] { 38, -1, 86 * Grow, 86 * Grow, 0.001, 74 } : new[] { 38, -1, 100 * Grow, 100 * Grow, 200, 74 }; var v = new StackPanel(); var h = Cols(w); h.Height = 30 * Grow; void Head(string t, string key, int col, bool right) => At(h, new Press(Part.Head, Ui.Lbl(t, 11, a.SortedBy == key ? FontWeights.ExtraBold : FontWeights.Bold), () => { a.Sort(key); }, $"Sort by {t}") { On = a.SortedBy == key, Height = 28 * Grow, HorizontalContentAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left }, col); Head("App", "name", 0, false); Grid.SetColumnSpan(h.Children[0], 2); Head("Processor", "cpu", 2, true); Head("Memory", "memory", 3, true); if (!narrow) At(h, Say("Processor, 90 seconds", 13, 7, T.Dim), 4).Margin = new Thickness(26, 0, 0, 0); v.Children.Add(new Border { Child = h, BorderBrush = B(T.Ink), BorderThickness = new Thickness(0, 0, 0, 1.5) }); var me = Now(a); var first = true;
        foreach (var x in a.Shown)
        {
            var it = x; var on = me?.Id == x.Id; if (!first) v.Children.Add(new Dotted()); first = false; var g = Cols(w); g.Height = 46 * Grow; g.Margin = new Thickness(8, 0, 8, 0); g.ColumnDefinitions[0].Width = new GridLength(30 + 8); var name = x.IsSystem ? "Windows" : x.Name; At(g, x.IsSystem ? Icon("computer", 26, null) : AppIcon(x.ExePath, x.Name, 26), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(name, 14, on ? 7 : 5), 1); At(g, Say($"{x.Cpu:0}%", 14, x.Cpu > 50 ? 7 : 5).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); At(g, Say(Fmt.Ram(x.Memory), 15, 7).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3);
            if (!narrow) At(g, Ui.V(0, new Sparkline(x.History, 20, new ChartPen(T.Ink, 1.75)) { Height = 24, Width = 146, HorizontalAlignment = HorizontalAlignment.Left }, new Border { Height = 1.5, Background = B(T.Line), Width = 146, HorizontalAlignment = HorizontalAlignment.Left }).Also(q => { q.VerticalAlignment = VerticalAlignment.Center; q.Margin = new Thickness(26, 0, 0, 0); }), 4); if (!x.IsSystem) At(g, Btn("Quit", () => a.Quit(it), small: true).Also(b => b.HorizontalAlignment = HorizontalAlignment.Right), 5);
            v.Children.Add(new Press(Part.Line, g, () => { if (app == it.Id || on) a.Open(it); app = it.Id; again(); }, $"{name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0.#}% of the processor.") { On = on, ContextMenu = a.MenuFor(x), ToolTip = on ? "Click again to see its processes" : null }); if (!a.IsOpen(x)) continue;
            foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var proc = p; var r = Cols(w); r.MinHeight = 28; r.Margin = new Thickness(8, 0, 8, 0); At(r, Small($"{p.Name}, {p.Pid}").Also(t => t.ToolTip = p.Path), 1); At(r, Small(Fmt.Pct(p.Cpu)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); At(r, Small(Fmt.Ram(p.Memory)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); if (!x.IsSystem) At(r, Link("End", () => a.End(it, proc)).Also(l => l.HorizontalAlignment = HorizontalAlignment.Right), 5); v.Children.Add(r); }
        }
        return v;
    }

    // MARK: Tools: four columns, each with its color

    UIElement Hub(ToolsHub t)
    {
        Live grid = null!; var find = Ui.Field(t.Query, "Find a tool", 180); find.Height = 30 * Grow; find.MinHeight = 0; Aid.SetSign(find, "search"); find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        grid = new Live(() => new Adapt(n =>
        {
            var groups = t.Groups; if (groups.Count == 0) return Empty("tools", "No tool by that name", "Try what you want done: rename, space, internet.", null); var across = n ? 2 : 4; var g = new Grid(); for (var i = 0; i < across; i++) g.ColumnDefinitions.Add(new ColumnDefinition());
            for (var i = 0; i < groups.Count; i++)
            {
                if (i % across == 0) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); var (name, tools) = groups[i]; var v = new StackPanel { Margin = new Thickness(i % across == 0 ? 0 : 7, i >= across ? 16 : 0, i % across == across - 1 ? 0 : 7, 0) }; v.Children.Add(new Border { Height = 28 * Grow, CornerRadius = new CornerRadius(8), BorderBrush = B(T.Ink), BorderThickness = new Thickness(1.5), Background = B(Fill6(name switch { "Make room" => "peach", "Speed up" => "lemon", "Files and PDFs" => "lilac", _ => "aqua" })), Margin = new Thickness(0, 0, 0, 6), Child = Say(name, 14, 8, T.Dark ? C(0x160B33) : null).Also(x => x.Margin = new Thickness(10, 0, 0, 0)) });
                foreach (var d in tools) v.Children.Add(Tile(d.Symbol, d.Title, d.Id == "clean" && Leftovers.Total is double b and > 5e8 ? $"{Fmt.Gb(b)} to free up" : d.Blurb, () => t.Open(d)).Also(x => x.ContextMenu = t.MenuFor(d))); At(g, v, i % across, i / across);
            }
            return g;
        }, 800 * Grow), onTick: false); return Under(Titled("tools", "Tools", find), Ui.Scroller(new Border { Child = grid, Padding = new Thickness(12, 10, 12, 10) }));
    }

    // MARK: Settings

    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var list = new StackPanel { Margin = new Thickness(8, 10, 8, 8) }; foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(10, Icon(i.Icon, 14, null), Ui.Lbl(i.Title, 13, on ? FontWeights.ExtraBold : FontWeights.Medium)), () => pick(i.Id), i.Title) { On = on, Height = 41 * Grow }); } KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        var g = Cols(164 * Math.Min(1.2, Grow), -1); At(g, new Border { BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 1.5, 0), Child = Ui.Scroller(list) }, 0); At(g, Ui.Scroller(new LeftColumn { Child = new Border { Child = body, Padding = new Thickness(24, 14, 24, 20), MaxWidth = 860 } }), 1); return g;
    }
    public override UIElement? Slot(string where, PageBase? page)
    {
        if (where != "appearance") return base.Slot(where, page); var now = Plate; var g = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1, Margin = new Thickness(-7, 4, -7, 0) }; foreach (var p in Plates) { var id = p; var on = id == now; g.Children.Add(new Press(Part.Act, Ui.V(6, new Border { Height = 118, CornerRadius = new CornerRadius(12), BorderThickness = new Thickness(on ? 3 : 1.5), BorderBrush = B(on ? T.Ink : Mark), Background = B(id switch { "Grape" => C(0xD2E7E1), "Sea Glass" => C(0xF0E4D2), "Peach Ice" => C(0xD8E0EF), _ => C(0xECD8D2) }), Child = new Toy(id) }, Ui.H(7, new Box { Part = Part.Radio, On = on, Width = 22, Height = 22 }, Say(id, 14, on ? 7 : 5)).Also(x => x.HorizontalAlignment = HorizontalAlignment.Center)), () => { if (on) return; Store.Set("flip.plate", id == "Grape" ? null : id); Look.Reload(); }, id + " faceplate") { Padding = new Thickness(7, 0, 7, 0), HorizontalContentAlignment = HorizontalAlignment.Stretch }); } return Section("Faceplate", null, g);
    }
    /// A tiny Flip in one of the faceplates.
    sealed class Toy : FrameworkElement
    {
        readonly string p; public Toy(string plate) { p = plate; } Color G(string k) => Of(p, k, Colors.Gray);
        protected override void OnRender(DrawingContext dc)
        {
            double x = Math.Round(ActualWidth / 2 - 44), y = Math.Round(ActualHeight / 2 - 48); var t = G("tint"); var solid = Color.FromRgb(t.R, t.G, t.B); var deep = G("deepEdge"); void R(double a, double b, double w, double h, double c, Color f, Color? e = null, double ew = 1.2) => Fill(dc, new Rect(x + a, y + b, w, h), f, e, c, ew);
            R(1, 4, 88, 96, 15, Color.FromArgb(70, deep.R, deep.G, deep.B)); R(0, 0, 88, 96, 15, Tokens.Blend(Colors.White, solid, p == "Clear" ? 0.8 : 0.78), deep, 1.5); R(2, 2, 84, 92, 13, Colors.Transparent, G("thinEdge"), 1.5); R(8, 8, 72, 42, 8, C(0x150C2C)); R(11, 11, 66, 36, 5, G("bg")); R(14, 14, 60, 21, 3, G("well")); R(14, 40, 40, 4, 2, G("mark"));
            var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(new Point(x + 15, y + 29), false, false); foreach (var (a, b) in new[] { (27, 29), (29, 27), (31, 29), (33, 17), (35, 32), (37, 29), (42, 26), (45, 29), (53, 29), (55, 17), (57, 32), (59, 29), (64, 26), (67, 29), (73, 29) }) o.LineTo(new Point(x + a, y + b), true, true); } g.Freeze(); dc.DrawGeometry(null, P(G("calm"), 1.6), g); foreach (var a in new[] { 7.0, 61 }) { R(a, 60, 20, 11, 4, G("bg"), deep, 1); R(a, 76, 20, 11, 4, G("bg"), deep, 1); } var c = new Point(x + 44, y + 74); dc.DrawEllipse(B(C(0xF4F0F6)), P(deep, 1), c, 13, 13); dc.DrawEllipse(B(G("accent")), P(deep, 1), c, 5, 5);
        }
    }

    // MARK: Files

    public override bool OwnsFiles => true;
    public override bool FilesSays => false;
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        if (nav is Panel n && n.Children.Count == 3 && !two) { n.Children.RemoveAt(0); n.Children.RemoveAt(0); ((FrameworkElement)n.Children[0]).Margin = default; } TextBox? filter = null; if (tools is Panel p) { filter = p.Children.OfType<TextBox>().FirstOrDefault(); if (filter != null) { p.Children.Remove(filter); filter.Height = 30 * Grow; filter.MinHeight = 0; p.Children.Add(filter); p.Children.OfType<FrameworkElement>().First().Margin = default; } } var t = Say(title, two ? 16 : 19, 8, two && !active ? T.Dim : null); AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); ((FrameworkElement)path).VerticalAlignment = VerticalAlignment.Center;
        if (two) { if (filter != null) filter.Width = 92 * Grow; return new Border { Padding = new Thickness(12, 7, 10, 7), Background = B(Band), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1.5), Child = Ui.V(5, Ui.H(8, nav, t), tools) }; }
        var d = new DockPanel { Margin = new Thickness(16, 0, 10, 0) }; var i = Icon("folder", 14, null); i.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var right = Ui.H(6, nav, tools); right.Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(right, Dock.Right); d.Children.Add(right); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t); ((FrameworkElement)path).Margin = new Thickness(10, 2, 0, 0); d.Children.Add(path); return new Border { Child = d, MinHeight = 42 * Grow, Background = B(Band), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1.5), CornerRadius = new CornerRadius(15, 15, 0, 0) };
    }
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        chosen = f.Picked; var two = f.Panes.Count > 1; var g = Cols(152 * Math.Min(1.2, Grow), -1, 0); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition()); if (!two) { var head = At(g, f.Panes[0].head, 0); Grid.SetColumnSpan(head, 3); }
        Border? side = null; if (f.Places is ScrollViewer { Content: StackPanel list } places) { list.Margin = new Thickness(8, 8, 8, 8); for (var i = 0; i < list.Children.Count; i++) if (list.Children[i] is TextBlock) { list.Children.RemoveAt(i); list.Children.Insert(i, new Dotted(7, 7)); } else if (list.Children[i] is Press { Content: DockPanel { Children.Count: > 1 } row } p && row.Children[0] is TextBlock note) { p.ToolTip = note.Text; note.Visibility = Visibility.Collapsed; } side = At(g, new Border { BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 1.5, 0), Child = places }, 0, 1); }
        var mid = At(g, new Grid(), 1, 1); foreach (var (head, body) in f.Panes) { mid.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel(); if (two) { DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); } body.Margin = new Thickness(6, 0, 6, 0); if (mid.ColumnDefinitions.Count == f.Panes.Count) { DockPanel.SetDock(f.Foot, Dock.Bottom); d.Children.Add(Loose(f.Foot)); f.Foot.Margin = new Thickness(12, 0, 12, 0); } d.Children.Add(body); At(mid, new Border { Child = d, BorderBrush = B(T.Line), BorderThickness = new Thickness(mid.ColumnDefinitions.Count > 1 ? 1.5 : 0, 0, 0, 0) }, mid.ColumnDefinitions.Count - 1); }
        if (f.Preview is { } look) { look.Width = 206 * Math.Min(1.2, Grow); look.Margin = default; look.Background = B(T.Bg); look.BorderBrush = B(T.Line); look.BorderThickness = new Thickness(1.5, 0, 0, 0); look.CornerRadius = default; At(g, look, 2, 1); }
        void Fit() { var w = g.ActualWidth; if (w <= 0) return; var tight = w < 860 * Grow; if (f.Preview is { } look) { Grid.SetColumn(look, tight ? 1 : 2); look.HorizontalAlignment = HorizontalAlignment.Right; look.Visibility = two && w < 1240 * Grow || tight && !f.Picked() ? Visibility.Collapsed : Visibility.Visible; } if (side != null) { side.Visibility = two && w < 1000 * Grow ? Visibility.Collapsed : Visibility.Visible; g.ColumnDefinitions[0].Width = new GridLength(side.IsVisible || side.Visibility == Visibility.Visible ? 152 * Math.Min(1.2, Grow) : 0); } }
        f.Refit = () => { Fit(); View?.Dispatcher.BeginInvoke(() => View?.Keys()); }; g.SizeChanged += (_, _) => Fit(); View?.Dispatcher.BeginInvoke(() => View?.Keys()); return g;
    }
    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        file = p; var v = new StackPanel { Margin = new Thickness(14, 14, 14, 10) }; v.Children.Add(new Border { Height = 150, CornerRadius = new CornerRadius(12), Background = B(Band), Child = p.Picture, Margin = new Thickness(0, 0, 0, 12) }); v.Children.Add(Say(p.Item.Name, 15, 8, wrap: true)); v.Children.Add(Small(p.Item.Size > 0 ? $"{Kinds.Say(p.Item.Kind)}, {Fmt.Bytes(p.Item.Size)}" : Kinds.Say(p.Item.Kind))); v.Children.Add(Small($"Changed {FilesPage.Short(p.Item.Modified)}").Also(t => t.Margin = new Thickness(0, 6, 0, 0))); v.Children.Add(new Dotted(10, 8)); v.Children.Add(Say("Can I delete this?", 14, 8)); v.Children.Add(Small(p.Verdict, T.Ink, true)); return Ui.Scroller(v);
    }
}
