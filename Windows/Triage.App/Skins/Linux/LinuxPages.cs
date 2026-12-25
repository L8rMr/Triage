using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class LinuxSkin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), HardwarePage w => Inside(w), ToolsHub t => Hub(t), _ => base.Takeover(page) };

    // MARK: Cards

    /// A card you can press all of.
    Press CardKey(UIElement inside, Action? act, string name, double pad = 15)
    {
        var box = new Box { Part = Part.Card, Padding = new Thickness(pad), Child = inside }; var over = new Border { CornerRadius = new CornerRadius(12), IsHitTestVisible = false }; var g = new Grid { Children = { box, over } }; var p = new Press(Part.Act, g, act, name) { Cursor = act == null ? Cursors.Arrow : Cursors.Hand, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }; p.Changed += s => { over.Background = B(s.Down ? Chosen : s.Hover && act != null ? Tint(0.03, 0.04) : Colors.Transparent); over.BorderThickness = new Thickness(s.Focus ? 2 : 0); over.BorderBrush = B(OrangeText); }; return p;
    }
    FrameworkElement CardHead(string icon, Color c, string name, FrameworkElement? end) { var d = new DockPanel { MinHeight = 22 }; if (end != null) { DockPanel.SetDock(end, Dock.Right); d.Children.Add(end); } d.Children.Add(Ui.H(10, Icon(icon, 14, B(c)), Say(name, 14.67, true))); return d; }
    static FrameworkElement Pair(FrameworkElement a, FrameworkElement b, bool stack) { if (stack) return Ui.V(12, a, b); var g = Cols(-1, 12, -1); At(g, a, 0); At(g, b, 2); return g; }

    // MARK: Home

    public override UIElement Home(HomePage h) => Middle(new Adapt(narrow =>
    {
        var v = new StackPanel(); var calm = HeartPage.Sentence.StartsWith("Nothing"); var date = Dim(Vitals.Now.ToString("dddd, MMMM d")); date.VerticalAlignment = VerticalAlignment.Bottom; date.Margin = new Thickness(12, 0, 0, 3);
        v.Children.Add(Ui.Row(Say(HomePage.Greeting, 26.5, true, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1)), date)); v.Children.Add(Gap(Dim(h.Waiting.Count > 0 ? $"{h.Sentence} {(calm ? "Everything else is running fine." : HeartPage.Sentence)}" : calm ? $"{Vitals.Computer} is on and doing well." : HeartPage.Sentence, wrap: true), 0, 2, 0, 12));
        var asks = h.Waiting.Select(n => (UIElement?)NeedRow(n)).ToList(); if (Needs.Count > h.Waiting.Count) asks.Add(Item2(Icon("alerts", 14, null), "See All in Alerts", null, null, () => h.Shell.Go("tool:alerts"), "plain", "chevron")); if (asks.Count > 0) v.Children.Add(Gap(Rows(asks), 0, 1, 0, 11));
        v.Children.Add(new Live(() => { var past = h.Lines.Where(r => r.Past).ToList(); return past.Count == 0 ? new Border() : Gap(Rows(past.Select(r => (UIElement?)VitalRow(r, null))), 0, 1, 0, 11); })); if (h.Notices() is { Count: > 0 } notes) v.Children.Add(Gap(Rows(notes), 0, 1, 0, 11));

        // the heart, whole
        var pulse = Ui.Pulse(PulseSize.Big); var says = new Live(() => Cols(28, -1, 20).Also(g => { At(g, Icon("heart", 18, B(Orange)).Also(i => i.Width = i.Height = 18), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.H(10, Say($"{Vitals.Bpm:0} bpm", 26.5, true), Dim($"{Vitals.Word}. {(calm ? "Nothing is working hard." : HeartPage.Sentence)}").Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(0, 0, 0, 3); })), 1); At(g, Right(Go()), 2); })) { Margin = new Thickness(16, 10, 16, 0) };
        v.Children.Add(CardKey(new RoundClip(12, new StackPanel { Children = { says, Trace(pulse, 104) } }), () => h.Shell.Go("heart"), "Heart. One heartbeat for the whole computer.", 0));

        var two = new List<FrameworkElement>(); FrameworkElement Vital2(string id, string icon, string name, Func<(string main, string of, string end, double f)> read, Action open) => CardKey(new Live(() => { var (main, of, end, f) = read(); return Ui.V(0, CardHead(icon, Vital(id), name, Go()), Gap(Ui.Row(Ui.H(8, Say(main, 20, true), Dim(of).Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(0, 0, 0, 2); })), Small(end).Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(8, 0, 0, 3); })), 0, 4, 0, 9), new Gauge(f, Vital(id))); }), open, name);
        if (HomePage.Shown("home.storage")) two.Add(Vital2("disk", "storage", "Storage", () => { var s = Vitals.Snap; return ($"{Fmt.Gb(s.DiskFree)} free", $"of {Fmt.Gb(s.DiskTotal)}", $"{Fmt.Gb(Math.Max(0, s.DiskTotal - s.DiskFree))} used", s.DiskUsedFraction); }, () => h.Shell.Go("clean")));
        if (HomePage.Shown("home.memory")) two.Add(Vital2("mem", "memory", "Memory", () => { var s = Vitals.Snap; return ($"{Fmt.Ram(s.MemUsed)} used", $"of {Fmt.Ram(s.MemTotal)}", $"{Fmt.Ram(s.MemTotal > s.MemUsed ? s.MemTotal - s.MemUsed : 0)} free", s.MemFraction); }, () => { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); }));
        if (two.Count == 2) v.Children.Add(Gap(Pair(two[0], two[1], narrow), 0, 12)); else if (two.Count == 1) v.Children.Add(Gap(two[0], 0, 12));

        var low = Glance(h); if (low.Count > 0) v.Children.Add(Gap(Say("At a Glance", 14.67, true), 0, 20, 0, 10)); for (var i = 0; i < low.Count; i += 2) v.Children.Add(Gap(i + 1 < low.Count ? Pair(low[i], low[i + 1], narrow) : low[i], 0, i == 0 ? 0 : 12)); if (Slot("home", h) is FrameworkElement extra) v.Children.Add(Gap(extra, 0, 12)); return v;
    }, 620 * Big), 762);

    List<FrameworkElement> Glance(HomePage h)
    {
        var o = new List<FrameworkElement>(); var day = HomePage.Day();
        if (HomePage.Shown("home.screentime"))
        {
            var v = new StackPanel(); v.Children.Add(CardHead("forgotten", Vital("time"), "Screen Time, 24 Hours", Say(day.Screen >= 60 ? Fmt.Span(day.Screen) : "Counting", 14.67, true))); var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()) * 1.12;
            foreach (var a in day.Apps.Take(4)) { var g = Cols(32, 0, -1, 0); g.Height = 28 * Big; At(g, AppIcon(null, a.Name, 20), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(a.Name), 1).MinWidth = 90 * Big; At(g, new Gauge(a.Secs / most, Vital("time"), 7), 2).Margin = new Thickness(12, 0, 12, 0); At(g, Small(Fmt.Span(a.Secs)).Also(t => { t.MinWidth = 46 * Big; t.TextAlignment = TextAlignment.Right; }), 3); v.Children.Add(g); } if (day.Apps.Count == 0) v.Children.Add(Dim("It starts counting now", wrap: true)); ((FrameworkElement)v.Children[0]).Margin = new Thickness(0, 0, 0, 4); o.Add(CardKey(v, null, $"Screen time, {Fmt.Span(day.Screen)}").Also(p => p.Focusable = false));
            o.Add(CardKey(Ui.V(6, CardHead("heart", Orange, "Heart, 24 Hours", Say($"Average {day.Average:0}", 14.67, true)), new Hours(this, day) { Height = 112 * Math.Min(1.2, Big) }), () => h.Shell.Go("tool:history"), "Heart, 24 hours. Opens Health History."));
        }
        if (HomePage.OldDownloads is var (n, bytes)) o.Add(CardKey(Ui.V(8, CardHead("download", Vital("disk"), "Downloads", Say(Fmt.Gb(bytes), 14.67, true)), Dim(n == 0 ? "Everything here was opened lately" : $"{n} files you haven't opened in 90 days", wrap: true), new Key(this, "Tidy Downloads", () => h.Shell.Go("tool:tidy")) { HorizontalAlignment = HorizontalAlignment.Left }), () => h.Shell.Go("tool:tidy"), "Downloads. Opens Tidy Downloads."));
        if (HomePage.Shown("home.recent"))
        {
            var v = new StackPanel(); v.Children.Add(Gap(CardHead("folder", Vital("mem"), "Recent Files", null), 15, 15, 15, 5)); foreach (var f in HomePage.Recent.Take(4)) { var d = new DockPanel(); var pic = Ui.FileIcon(f.Path, false, 20); pic.Margin = new Thickness(2, 0, 12, 0); DockPanel.SetDock(pic, Dock.Left); d.Children.Add(pic); var w = Small(f.When); w.Margin = new Thickness(8, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(Say(f.Name)); v.Children.Add(new Press(Part.Line, d, () => h.OpenRecent(f), $"{f.Name}. Changed {f.When}.") { Padding = new Thickness(15, 0, 15, 0), Height = 30 * Big, ToolTip = f.Name }); }
            if (HomePage.Recent.Count == 0) v.Children.Add(Gap(Dim("Files you open show up here", wrap: true), 15)); v.Children.Add(new Border { Height = 9 }); o.Add(new Box { Part = Part.Card, Child = new RoundClip(12, v) });
        }
        return o;
    }
    /// One bar an hour, from the lowest to the highest, with a dotted line at the average and the peak named.
    sealed class Hours : FrameworkElement
    {
        readonly LinuxSkin k; readonly HomePage.DayFacts d; public Hours(LinuxSkin k, HomePage.DayFacts d) { this.k = k; this.d = d; IsHitTestVisible = false; }
        FormattedText F(string s, bool bold = false) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(k.Font, FontStyles.Normal, bold ? FontWeights.Bold : FontWeights.Normal, FontStretches.Normal), 12.5 * Look.TextScale, B(bold ? k.T.Ink : k.T.Dim), 1.25);
        protected override void OnRender(DrawingContext dc)
        {
            var avg = F($"{d.Average:0}"); double w = ActualWidth - avg.Width - 12, foot = avg.Height + 6, h = ActualHeight - foot; if (w < 80 || h < 30) return; var now = Vitals.Now; double lo = Math.Min(d.Average - 6, d.Heart.Select(p => p.bpm).DefaultIfEmpty(60).Min() - 3), hi = Math.Max(d.High, d.Average + 12), top = 6; double Y(double v) => h - 4 - (v - lo) / (hi - lo) * (h - 4 - top); const int n = 24; double X(int i) => 3 + (w - 6) * i / (n - 1.0);
            var dots = new Pen(B(k.T.Dim), 1) { DashStyle = new DashStyle(new double[] { 2, 4 }, 0) }; dots.Freeze(); var ay = Math.Round(Y(d.Average)) + 0.5; dc.DrawLine(dots, new Point(0, ay), new Point(w, ay)); dc.DrawText(avg, new Point(ActualWidth - avg.Width, ay - avg.Height / 2));
            var peak = d.Heart.Count > 0 ? d.Heart.MaxBy(p => p.bpm) : default; var pi = -1; for (var i = 0; i < n; i++) { var here = d.Heart.Where(p => p.at >= (double)i / n && p.at <= (i + 1.0) / n).ToList(); if (here.Count == 0) continue; if (peak.at >= (double)i / n && peak.at <= (i + 1.0) / n && pi < 0) pi = i; double a = Y(here.Max(p => p.bpm)), b = Y(here.Min(p => p.bpm)); if (b - a < 12) { var m = (a + b) / 2; a = Math.Max(top, m - 6); b = a + 12; } dc.DrawRoundedRectangle(B(k.Orange), null, new Rect(X(i) - 3, a, 6, b - a), 3, 3); }
            if (pi >= 0 && d.High > d.Average + 4) { var t = F($"{d.High:0}{(d.HighAt is DateTime at ? $" at {at:h:mm tt}" : "")}", true); var x = X(pi) + 9; if (x + t.Width > w) x = X(pi) - 9 - t.Width; dc.DrawText(t, new Point(x, Math.Max(0, Y(d.High) - 3))); }
            var last = F("Now"); var edge = w - last.Width; dc.DrawText(last, new Point(edge, h + 4)); var used = -10.0; for (var i = 0; i < n; i += 6) { var t = F(now.AddHours(i - n + 1).ToString("h tt")); var x = i == 0 ? 0 : X(i) - t.Width / 2; if (x < used + 8 || x + t.Width > edge - 8) continue; dc.DrawText(t, new Point(x, h + 4)); used = x + t.Width; }
        }
    }

    // MARK: Heart

    UIElement Heart(HeartPage h)
    {
        var v = new StackPanel(); var pulse = Ui.Pulse(PulseSize.Heart); AutomationProperties.SetName(pulse, "Heart"); var says = new Live(() =>
        {
            var word = new TextBlock { FontFamily = Font, FontSize = 14.67 * Look.TextScale, Foreground = B(T.Dim), VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 4), TextTrimming = TextTrimming.CharacterEllipsis }; word.Inlines.Add(new System.Windows.Documents.Run($"{Vitals.Word}. ") { FontWeight = FontWeights.Bold, Foreground = B(T.Ink) }); word.Inlines.Add(new System.Windows.Documents.Run(HeartPage.Sentence)); var end = Dim($"Health {HeartPage.Health} of 100. {HeartPage.OnFor}."); var g = Cols(0, -1, 0); At(g, Say($"{Vitals.Bpm:0} bpm", 26.5, true), 0); At(g, word, 1).Margin = new Thickness(11, 0, 8, 4); At(g, end, 2).Margin = new Thickness(0, 6, 0, 0); g.SizeChanged += (_, e) => end.Visibility = e.NewSize.Width < 560 * Big ? Visibility.Collapsed : Visibility.Visible; return g;
        }) { Margin = new Thickness(17, 12, 17, 0) };
        v.Children.Add(new Box { Part = Part.Card, Child = new RoundClip(12, new StackPanel { Children = { says, Trace(pulse, 122) } }), Margin = new Thickness(0, 2, 0, 0) }); v.Children.Add(Section("What's driving it", null, new Live(() => Rows(h.Lines.Select(r => (UIElement?)VitalRow(r, r.Id switch { "cpu" => Vitals.Cpu, "mem" => Vitals.Mem, _ => null }))))));
        v.Children.Add(new Live(() => h.Tips is { Count: > 0 } tips ? Section("Try this", null, Rows(tips.Select(t => (UIElement?)Item2(Icon(t.Symbol, 14, null), t.Title, t.Detail, t.ActionLabel != null ? Button(t.ActionLabel, () => t.Action?.Invoke(), false, null, true) : null, null, "plain", null)))) : new Border(), 6));
        var d = HomePage.Day(); var kept = r2(); FrameworkElement r2() => Rows(new UIElement?[] { Item2(Icon("history", 14, null), "Health History", d.Heart.Count > 2 ? $"Average {d.Average:0} in the last 24 hours, highest {d.High:0}{(d.HighAt is DateTime t ? $" at {t:h:mm tt}" : "")}" : "Days, weeks, and months", null, () => h.Shell.Go("tool:history"), "plain", "chevron"), Item2(Icon("sensors", 14, null), "Temperatures and Fans", "How hot, how fast", null, () => h.Shell.Go("tool:sensors"), "plain", "chevron") }); v.Children.Add(Gap(kept, 0, 14)); if (Slot("heart.foot", h) is FrameworkElement x) v.Children.Add(Gap(x, 0, 12)); return Middle(v, 676);
    }

    // MARK: Free Up Space

    readonly HashSet<string> shown = new();
    /// The drive in three parts: in use, what's ticked, and free.
    sealed class Parts : FrameworkElement
    {
        readonly LinuxSkin k; readonly double use, tick; public Parts(LinuxSkin k, double use, double tick) { this.k = k; this.use = use; this.tick = tick; Height = 15; }
        protected override void OnRender(DrawingContext dc) { var r = new Rect(RenderSize); dc.PushClip(new RectangleGeometry(r, 4, 4)); var a = r.Width * use; var b = tick > 0 ? Math.Max(6, r.Width * tick) : 0; dc.DrawRectangle(B(k.TrackC), null, new Rect(a + b + (b > 0 ? 2 : 0), 0, Math.Max(0, r.Width - a - b), r.Height)); dc.DrawRectangle(B(k.Vital("disk")), null, new Rect(0, 0, Math.Max(0, a - (b > 0 ? 2 : 0)), r.Height)); if (b > 0) dc.DrawRectangle(B(k.Orange), null, new Rect(a, 0, b, r.Height)); dc.Pop(); }
    }
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; var v = new StackPanel(); var total = Math.Max(1, s.DiskTotal); var used = Math.Max(0, s.DiskTotal - s.DiskFree); v.Children.Add(Ui.H(9, Say($"{Fmt.Gb(s.DiskFree)} free", 26.5, true), Dim($"of {Fmt.Gb(s.DiskTotal)}.{(c.Total > 0 ? $" {Fmt.Gb(c.Total)} could go." : "")}").Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(0, 0, 0, 4); })));
        v.Children.Add(Gap(new Parts(this, Math.Max(0.0, used - c.PickedBytes) / total, c.PickedBytes / (double)total), 0, 12, 0, 10)); FrameworkElement Key2(Color col, string a, string b) => Ui.H(7, new Border { Width = 9, Height = 9, CornerRadius = new CornerRadius(2.5), Background = B(col), VerticalAlignment = VerticalAlignment.Center }, Say(a), Dim(b)).Also(x => x.Margin = new Thickness(0, 0, 20, 0)); v.Children.Add(new WrapPanel { Children = { Key2(Vital("disk"), "In use", Fmt.Gb(Math.Max(0, used - c.PickedBytes))), Key2(Orange, "Ticked below", Fmt.Gb(c.PickedBytes)), Key2(T.Track, "Free", Fmt.Gb(s.DiskFree)) } });
        if (c.Done() is FrameworkElement done) v.Children.Add(Gap(done, 0, 16)); if (c.Total == 0 && c.AllMeasured) { v.Children.Add(Empty("space", "Nothing to Clear", "Triage looks again when you come back", new Key(this, "Look Again", c.Refresh))); return Middle(v, 676); }
        var rows = new List<UIElement?>(); foreach (var t in c.Groups)
        {
            var open = shown.Contains(t.Id); var g = Cols(37, 28, -1, 0, 86 * Big, 24); g.MinHeight = 57 * Look.Density; At(g, Tick(c.IsTicked(t), c.IsPartly(t), 20, () => c.Toggle(t), t.Title), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Icon(t.Symbol, 14, null), 1).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.V(0, Say(Caps(t.Title)), Small(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail, true)).Also(x => { x.VerticalAlignment = VerticalAlignment.Center; x.Margin = new Thickness(0, 7, 10, 7); }), 2); var how = At(g, Verdict(CleanPage.Standing(t), t.Id == "trash" ? "warn" : t.Safe ? "good" : "warm"), 3); how.MinWidth = 118 * Big; At(g, Right(Say(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", 14.67, c.Measured(t))), 4); if (t.Parts.Count > 0) At(g, Right(Go(open ? "down" : "chevron")), 5); g.SizeChanged += (_, e) => how.Visibility = e.NewSize.Width < 560 * Big ? Visibility.Collapsed : Visibility.Visible;
            rows.Add(new Press(Part.Line, g, () => { if (t.Parts.Count == 0) { c.Toggle(t); return; } if (!shown.Remove(t.Id)) shown.Add(t.Id); c.RenderKeepingScroll(); }, $"{t.Title}, {Fmt.Gb(t.Size)}. {t.Detail}") { ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } } }); if (!open) continue;
            rows.Add(Ui.Row(Small($"{ToolPages.Plural(t.Parts.Count, "thing")}, biggest first").Also(x => x.Margin = new Thickness(37, 0, 0, 0)), Ui.H(4, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))).Also(r => r.MinHeight = 38)); foreach (var part in t.Parts.Take(300)) { var p = part; var r = Cols(37, 28, -1, 0, 24); r.Height = 38 * Big; At(r, Tick(c.PartPicked(t, p), false, 20, () => c.TogglePart(t, p), p.Name), 0).HorizontalAlignment = HorizontalAlignment.Left; At(r, Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 18), 1).HorizontalAlignment = HorizontalAlignment.Left; At(r, Say(p.Name), 2); At(r, Dim(Fmt.Gb(p.Size)), 3); rows.Add(new Press(Part.Line, r, () => c.TogglePart(t, p), $"{p.Name}, {Fmt.Gb(p.Size)}") { ToolTip = p.Path, ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(p.Path)) } } }); } if (t.Parts.Count > 300) rows.Add(Small($"And {t.Parts.Count - 300:N0} smaller things").Also(x => x.Margin = new Thickness(37, 8, 0, 8)));
        }
        v.Children.Add(Section("What can go", "Tick what you don't need. Click a group to see what's inside.", Rows(rows))); v.Children.Add(Gap(Small("Your own files go to the Recycle Bin first, and you can undo it. Caches are deleted now, and your apps make new ones.", true), 2, 8, 0, 0)); if (Slot("clean.done", c) is FrameworkElement extra) v.Children.Add(Gap(extra, 0, 12));
        var n = c.PickedTargets.Count; var words = new TextBlock { FontFamily = Font, FontSize = 14.67 * Look.TextScale, Foreground = B(T.Dim), VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis }; if (n == 0) words.Text = c.Working ?? "Tick a group to start"; else { words.Inlines.Add(new System.Windows.Documents.Run($"{Fmt.Gb(c.PickedBytes)} ticked") { FontWeight = FontWeights.Bold, Foreground = B(T.Ink) }); words.Inlines.Add(new System.Windows.Documents.Run($", in {ToolPages.Plural(n, "group")}")); }
        var go = new Key(this, c.CanClear ? c.ButtonText + "…" : c.Working ?? "Free Up Space…", c.ClearPicked, Kind.Suggested).Round(); go.IsEnabled = c.CanClear; var foot = Ui.Row(words, go); foot.MinHeight = 62; foot.Tag = "foot"; var all = Under(Middle(v, 676), foot); foot.MaxWidth = 676 * Math.Min(1.3, Big); return all;
    }

    // MARK: Apps

    UIElement Apps(AppsPage a)
    {
        Live list = null!; list = new Live(() => new Adapt(n => Listed(a, n), 640 * Big)); a.Redraw = () => list.Refresh(); var field = Ui.Field(a.Words, "Find an app", 190 * Math.Min(1.2, Big)); Aid.SetSign(field, "search"); field.TextChanged += (_, _) => a.Words = field.Text; Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, a.More()), "More", 14, false);
        return Middle(Ui.V(0, PageHead(new PageSpec { Name = "Apps", Sentence = a.Sentence, Note = "Quit asks an app to close the normal way, so you can save first.", Actions = Ui.H(6, field, more) }), list), 860);
    }
    UIElement Listed(AppsPage a, bool narrow)
    {
        var w = new[] { 38, -1, 96 * Big, 96 * Big, narrow ? 0.001 : 126, 88 * Big }; var v = new StackPanel(); var h = Cols(w); h.Height = 30 * Big; h.Margin = new Thickness(12, 0, 12, 0); void Head(string t, string key, int col, bool right) { var on = a.SortedBy == key; var row = Ui.H(6, Ui.Lbl(t, 11, FontWeights.Bold)); if (on) row.Children.Add(Icon(a.Ascending ? "up" : "down", 9, null).Also(x => x.Width = x.Height = 11)); At(h, new Press(Part.Head, row, () => a.Sort(key), $"Sort by {t}") { On = on, HorizontalAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left, Padding = default }, col); } Head("Name", "name", 1, false); Head("Processor", "cpu", 2, true); Head("Memory", "memory", 3, true); if (!narrow) At(h, Small("90 seconds", bold: true), 4).Margin = new Thickness(24, 0, 0, 0); v.Children.Add(h); var rows = new List<UIElement?>();
        foreach (var x in a.Shown)
        {
            var it = x; var g = Cols(w); g.Height = 46 * Look.Density * Big; At(g, x.IsSystem ? Icon("computer", 24, null) : AppIcon(x.ExePath, x.Name, 24), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(x.IsSystem ? "Windows" : x.Name), 1).Margin = new Thickness(0, 0, 8, 0); At(g, Right(Say($"{x.Cpu:0.#}%", 14.67, x.Cpu > 50)), 2); At(g, Right(Say(Fmt.Ram(x.Memory))), 3); if (!narrow) At(g, new Sparkline(x.History, 20, new ChartPen(Vital("cpu"), 1.75, true)) { Width = 96, Height = 24, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center }, 4).Margin = new Thickness(24, 0, 0, 0); if (!x.IsSystem) At(g, Right(new Key(this, "Quit", () => a.Quit(it))), 5);
            rows.Add(new Press(Part.Line, g, () => a.Open(it), $"{x.Name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0.#}% of the processor.") { ContextMenu = a.MenuFor(x) }); if (!a.IsOpen(x)) continue; var inner = new StackPanel { Margin = new Thickness(0, 4, 0, 6) };
            foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var proc = p; var r = Cols(w); r.MinHeight = 32; At(r, Small($"{p.Name}, {p.Pid}").Also(t => t.ToolTip = p.Path), 1); At(r, Right(Small(Fmt.Pct(p.Cpu))), 2); At(r, Right(Small(Fmt.Ram(p.Memory))), 3); if (!x.IsSystem) At(r, Right(Link("End", () => a.End(it, proc))), 5); inner.Children.Add(r); } rows.Add(inner);
        }
        if (rows.Count == 0) v.Children.Add(Empty("apps", "No App by That Name", "Try fewer letters", null)); else v.Children.Add(Rows(rows)); return v;
    }

    // MARK: Hardware

    UIElement Inside(HardwarePage w)
    {
        FrameworkElement Facts(string name, List<(string name, string value)> l) => Section(name, null, Rows(l.Select(f => { var g = Cols(-1, -1.6); g.MinHeight = 44 * Look.Density; At(g, Dim(f.name), 0); At(g, Right(Say(f.value, wrap: true).Also(t => t.TextAlignment = TextAlignment.Right)), 1).Margin = new Thickness(12, 6, 0, 6); return (UIElement?)g; })));
        var v = new StackPanel(); v.Children.Add(PageHead(new PageSpec { Name = "Hardware", Sentence = w.Sentence, Note = $"{HeartPage.OnFor}." })); v.Children.Add(new Live(() => Rows(w.Lines.Select(r => (UIElement?)VitalRow(r, r.Id switch { "cpu" => Vitals.Cpu, "mem" => Vitals.Mem, _ => null }))))); v.Children.Add(new Live(() => Ui.V(0, Facts("What's inside", w.Parts), Facts("How it's held up", w.Wear)), 6)); return Middle(v, 676);
    }

    // MARK: Tools

    UIElement Hub(ToolsHub t)
    {
        Live grid = null!; var find = Ui.Field(t.Query, "Find a tool", 220 * Math.Min(1.2, Big)); Aid.SetSign(find, "search"); find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        grid = new Live(() => new Adapt(narrow =>
        {
            var groups = t.Groups; if (groups.Count == 0) return Empty("tools", "No Tool by That Name", "Try what you want done: rename, space, internet", null); FrameworkElement Group((string group, List<ToolDef> tools) g) => Ui.V(9, Say(Caps(g.group), 14.67, true), Rows(g.tools.Select(d => (UIElement?)Tile(d.Symbol, d.Title, d.Id == "clean" && Leftovers.Total is double b and > 5e8 ? $"{Fmt.Gb(b)} could go" : d.Blurb, () => t.Open(d)).Also(x => x.ContextMenu = t.MenuFor(d)))));
            if (narrow) return Ui.V(18, groups.Select(g => (UIElement)Group(g)).ToArray()); var a = new StackPanel(); var z = new StackPanel(); double ha = 0, hz = 0; foreach (var g in groups) { var left = g.group is "Make room" or "Files and PDFs"; var to = left ? a : z; if (to.Children.Count > 0) to.Children.Add(new Border { Height = 18 }); to.Children.Add(Group(g)); if (left) ha++; else hz++; } if (ha == 0 || hz == 0) return ha == 0 ? z : a; var o = Cols(-1, 17, -1); At(o, a, 0); At(o, z, 2); return o;
        }, 620 * Big), onTick: false);
        find.HorizontalAlignment = HorizontalAlignment.Center; return Middle(Ui.V(8, find, grid), 762, 2);
    }

    // MARK: Files

    public override bool OwnsFiles => true; public override bool FilesSays => false;
    bool filtering;
    /// A folder's header in pieces, for the bar along the top.
    sealed class FolderHead : Grid { public StackPanel Nav = null!; public Border Path = null!; public TextBox Filter = null!; public FrameworkElement Add = null!, View = null!, Panes = null!, Preview = null!; }
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        if (path is not ScrollViewer { Content: StackPanel crumbs } roll || tools is not StackPanel { Children: [TextBox filter, FrameworkElement add, FrameworkElement view, FrameworkElement panes, FrameworkElement preview, FrameworkElement more] } old)
        {
            var words = Ui.V(0, Say(title, 20, true), path); if (path is TextBlock p) p.TextWrapping = TextWrapping.Wrap; var acts = (FrameworkElement)tools; return new Adapt(tight => { Loose(acts); Loose(words); acts.VerticalAlignment = VerticalAlignment.Center; acts.Margin = tight ? new Thickness(0, 8, 0, 0) : new Thickness(14, 0, 0, 0); acts.HorizontalAlignment = tight ? HorizontalAlignment.Left : HorizontalAlignment.Right; return tight ? Ui.V(0, words, acts) : Ui.Row(words, acts); }, at: Wide(acts) + 220 * Big) { Margin = new Thickness(0, 0, 0, 10) };
        }
        old.Children.Clear(); var parts = crumbs.Children.OfType<TextBlock>().ToList(); foreach (var (c, i) in parts.Select((c, i) => (c, i))) { var last = i == parts.Count - 1; if (c.Text == "›") { c.Text = "/"; c.Margin = new Thickness(8, 0, 8, 0); } c.FontSize = 14.67 * Look.TextScale; c.LineHeight = 20 * Look.TextScale; c.VerticalAlignment = VerticalAlignment.Center; if (last) { c.Foreground = B(two && !active ? T.Dim : T.Ink); c.FontWeight = FontWeights.Bold; c.Text = title; } if (i < parts.Count - (two ? 1 : 3)) c.Visibility = Visibility.Collapsed; }
        var bar = new DockPanel { Margin = new Thickness(14, 0, 2, 0) }; more.Width = 28; more.Height = 28; DockPanel.SetDock(more, Dock.Right); bar.Children.Add(more); roll.VerticalAlignment = VerticalAlignment.Center; bar.Children.Add(roll); var steps = (StackPanel)nav; if (steps.Children.Count > 2) steps.Children.RemoveAt(2); filter.Width = double.NaN; filter.HorizontalAlignment = HorizontalAlignment.Stretch;
        return new FolderHead { Nav = steps, Path = new Border { Background = B(Chosen), CornerRadius = new CornerRadius(9), Height = 34, Child = bar, VerticalAlignment = VerticalAlignment.Center }, Filter = filter, Add = add, View = view, Panes = panes, Preview = preview };
    }
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var page = TriageApplication.Current?.Main?.Page as FilesPage; var heads = f.Panes.Select(p => p.head as FolderHead).ToList(); if (heads.Any(h => h == null)) return null; var two = f.Panes.Count > 1; var side = 164 * Math.Min(1.25, Big); var g = Cols(side, -1, 0); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(47) }); g.RowDefinitions.Add(new RowDefinition()); g.Tag = "files"; g.Loaded += (_, _) => View?.Covered(); g.Unloaded += (_, _) => View?.Covered(); var shell = TriageApplication.Current?.Main;
        T Handle<T>(T e) where T : FrameworkElement { if (shell != null) Caption.Drag(e, shell); return e; }
        // your folders, in a pane of their own
        FrameworkElement? left = null; if (f.Places is ScrollViewer { Content: StackPanel list } places)
        {
            list.Margin = new Thickness(6, 6, 6, 6); var first = true; foreach (var e in list.Children.Cast<UIElement>().ToList()) { if (e is TextBlock) { var at = list.Children.IndexOf(e); list.Children.RemoveAt(at); if (first) list.Children.Insert(at, Small("Computer", bold: true).Also(t => t.Margin = new Thickness(12, 12, 0, 7))); first = false; } else if (e is Press p) { p.Margin = new Thickness(0, 0, 0, 2); if (p.Content is DockPanel { Children: [TextBlock note, ..] }) { p.ToolTip = note.Text; note.Visibility = Visibility.Collapsed; } } }
            var d = new DockPanel(); var name = Handle(new Border { Height = 47, Background = Brushes.Transparent, Child = Say("Files", 14.67, true).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center) }); DockPanel.SetDock(name, Dock.Top); d.Children.Add(name); d.Children.Add(places); left = At(g, new Border { Background = B(Places_), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 1, 0), Child = d }, 0); Grid.SetRowSpan(left, 2);
        }
        Press folders = null!; folders = (Press)IconButton("folder", () => { var m = new ContextMenu(); foreach (var p in Nav.Places()) { var r = p.Route; m.Items.Add(Shell.Menu(p.Name, () => shell?.Go(r))); } Nav.Open(folders, m); }, "Show folders", 14, false);

        // the header bar: where you are, and what you can do about it
        var strips = new Dictionary<FolderHead, Border>();
        var lead = heads[Math.Clamp(page?.ActiveIndex ?? 0, 0, heads.Count - 1)]!; Border bar; { var ends = Ui.H(2); if (!two) ends.Children.Add(Funnel(heads[0]!)); foreach (var e in new[] { lead.View, lead.Panes, lead.Preview }) ends.Children.Add(e); if (two) lead.Preview.IsEnabled = false; foreach (FrameworkElement e in ends.Children) e.VerticalAlignment = VerticalAlignment.Center; var starts = Ui.H(2, folders); if (!two) starts.Children.Add(heads[0]!.Nav); starts.Children.Add(lead.Add); var row = Cols(0, -1, 0); row.Margin = new Thickness(7, 0, 122, 0); At(row, starts, 0); if (!two) At(row, heads[0]!.Path, 1).Margin = new Thickness(6, 0, 8, 0); At(row, ends, 2); bar = At(g, Handle(new Border { Background = B(HeaderBar), Child = row }), 1); Grid.SetColumnSpan(bar, 2); }
        FrameworkElement Funnel(FolderHead h) { Press b = null!; b = (Press)IconButton("filter", () => { filtering = !filtering; if (!filtering) h.Filter.Text = ""; b.On = filtering; Show(h, true); }, "Filter this folder", 14, filtering || h.Filter.Text.Length > 0); return b; }
        void Show(FolderHead h, bool focus) { if (!strips.TryGetValue(h, out var s)) return; s.Visibility = filtering || h.Filter.Text.Length > 0 ? Visibility.Visible : Visibility.Collapsed; if (focus && filtering) s.Dispatcher.BeginInvoke(() => h.Filter.Focus(), System.Windows.Threading.DispatcherPriority.Input); }

        var mid = At(g, new Grid { Background = B(View_) }, 1, 1); foreach (var ((_, body), i) in f.Panes.Select((p, i) => (p, i)))
        {
            var h = heads[i]!; mid.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel(); if (two) { var own = Cols(0, -1, 0); own.Height = 42; own.Margin = new Thickness(7, 0, 7, 0); At(own, h.Nav, 0); At(own, h.Path, 1).Margin = new Thickness(6, 0, 6, 0); At(own, Funnel(h), 2); DockPanel.SetDock(own, Dock.Top); d.Children.Add(own); } var strip = new Border { Child = h.Filter, Padding = new Thickness(12, 2, 12, 8), Background = B(HeaderBar) }; strips[h] = strip; DockPanel.SetDock(strip, Dock.Top); d.Children.Add(strip); Show(h, false);
            body.Margin = default; body.AddHandler(ScrollViewer.ScrollChangedEvent, new ScrollChangedEventHandler((_, e) => { if (e.OriginalSource is ScrollViewer { Parent: DockPanel { Children: [Border top, ..] } } s) { var m = new Thickness(0, 0, s.ComputedVerticalScrollBarVisibility == Visibility.Visible ? 20 : 8, 0); if (top.Margin != m) top.Margin = m; } })); d.Children.Add(body); At(mid, new Border { Child = d, BorderBrush = B(T.Line), BorderThickness = new Thickness(i > 0 ? 1 : 0, 0, 0, 0) }, i);
        }
        FrameworkElement? look = null; if (f.Preview is { } pre) { pre.Width = double.NaN; pre.Margin = default; pre.Background = Brushes.Transparent; pre.BorderThickness = default; look = At(g, new Border { Child = pre, Width = 254 * Math.Min(1.15, Big), Background = B(T.Bg), BorderBrush = B(T.Line), BorderThickness = new Thickness(1, 0, 0, 0) }, 2, 1); }
        void Fit() { var w = g.ActualWidth; if (w <= 0) return; if (look != null) look.Visibility = two || w < 840 * Big ? Visibility.Collapsed : Visibility.Visible; var away = left == null || w < (two ? 960 : 740) * Big; if (left != null) left.Visibility = away ? Visibility.Collapsed : Visibility.Visible; folders.Visibility = away ? Visibility.Visible : Visibility.Collapsed; g.ColumnDefinitions[0].Width = new GridLength(away ? 0 : side); foreach (var h in heads) h!.Path.ToolTip = page?.Summary; }
        f.Refit = Fit; g.SizeChanged += (_, _) => Fit(); Fit(); return g;
    }
    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        var v = new StackPanel { Margin = new Thickness(12, 16, 12, 16) }; v.Children.Add(new Border { Height = 132, Child = p.Picture }); v.Children.Add(Say(p.Item.Name, 17.33, true, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(0, 8, 0, 0); })); v.Children.Add(Dim(p.Item.Size > 0 ? $"{Kinds.Say(p.Item.Kind)}, {Fmt.Bytes(p.Item.Size)}" : Kinds.Say(p.Item.Kind)).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(0, 2, 0, 12); }));
        v.Children.Add(Rows(new UIElement?[] { Ui.Row(Dim("Changed"), Say(FilesPage.Short(p.Item.Modified))).Also(r => r.Height = 34 * Big) })); var cut = p.Verdict.IndexOf(". ", StringComparison.Ordinal); var say = new TextBlock { FontFamily = Font, FontSize = 14.67 * Look.TextScale, LineHeight = 19 * Look.TextScale, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, Foreground = B(T.Ink), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 9, 0, 10) }; if (cut > 0) { say.Inlines.Add(new System.Windows.Documents.Run(p.Verdict[..(cut + 1)]) { FontWeight = FontWeights.Bold }); say.Inlines.Add(new System.Windows.Documents.Run(p.Verdict[(cut + 1)..])); } else say.Text = p.Verdict;
        v.Children.Add(Gap(Rows(new UIElement?[] { Ui.H(12, Icon("help", 14, null), Say("Can I delete this?")).Also(x => x.Height = 40 * Big), say }), 0, 9, 0, 0)); v.Children.Add(Gap(new Key(this, "Open", p.Open), 0, 12)); if (p.Level != "Don't touch") v.Children.Add(Gap(new Key(this, "Move to Recycle Bin", p.Trash), 0, 8)); return Ui.Scroller(v);
    }
}
