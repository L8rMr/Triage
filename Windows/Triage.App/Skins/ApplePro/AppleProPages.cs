using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class AppleProSkin
{
    public override bool WholeRows => true;
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), FilesPage { OnPhone: false } f => Files(f), AppsPage a => Apps(a), HardwarePage h => Hardware(h), ToolsHub t => ToolsPage(t), _ => base.Takeover(page) };
    static readonly HashSet<string> later = new();
    static void Free(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; }
    static readonly GridLength Rest = new(1, GridUnitType.Star);
    /// A page whose heart line runs the full width: what's inside it keeps the page's margins, the line doesn't.
    ScrollViewer Wide(StackPanel col) { col.Margin = new Thickness(0, Up(TopRoom), 0, 28); return new ScrollAp { Content = col }; }
    void In(StackPanel col, FrameworkElement e, double above) { e.Margin = new Thickness(24, above, 32, 0); col.Children.Add(e); }
    FrameworkElement Beating(HomePage? h, PulseLine line, double tall, FrameworkElement? behind = null) { line.Height = tall; AutomationProperties.SetName(line, "Heart"); var b = new Grid { Height = tall, ClipToBounds = true, Background = Brushes.Transparent }; if (behind != null) b.Children.Add(behind); b.Children.Add(line); if (h != null) { b.Cursor = Cursors.Hand; b.ToolTip = "Open Heart"; b.MouseLeftButtonUp += (_, _) => h.Shell.Go("heart"); } return b; }

    // MARK: Home

    public override UIElement Home(HomePage h)
    {
        var shell = h.Shell; var col = new StackPanel(); var calm = BpmWord.Level(Vitals.Bpm) == 0; var rate = new Live(() => Rate(40)) { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(16, -8, 0, 0) }; In(col, TitleAp(HomePage.Greeting, Needs.Count == 0 ? h.Sentence : $"{(calm ? "Your PC is running well. " : "")}{Needs.Sentence}", rate), 0); rate.VerticalAlignment = VerticalAlignment.Top; rate.Margin = new Thickness(16, -6, 0, 0);
        var ask = h.Waiting.Where(n => !later.Contains(n.Id)).ToList(); col.Children.Add(Beating(h, Ui.Pulse(PulseSize.Big), 104).Also(e => e.Margin = new Thickness(0, 18, 0, 0))); foreach (var n in ask) In(col, NeedRow(n), 10); if (Needs.Count > h.Waiting.Count) In(col, TextLink("See All in Alerts", () => shell.Go("tool:alerts")), 8); if (h.Notices() is { Count: > 0 } news) In(col, Rows(news), 14);

        FrameworkElement Vital(string name, string link, Action open, Func<(string big, string rest, FrameworkElement bar, UIElement under)> now)
        {
            var go = TextLink(link, open); var head = Ui.Row(W(name, 13, 1), go); var v = Ui.V(0, head, new Live(() => { var x = now(); var t = W("", 22, 1, wrap: true); t.Inlines.Clear(); t.Inlines.Add(new Run(x.big)); t.Inlines.Add(new Run(" " + x.rest) { FontSize = 13 * Look.TextScale, FontWeight = FontWeights.Normal, Foreground = Dim }); t.Margin = new Thickness(0, 3, 0, 9); return Ui.V(0, t, x.bar, new Border { Child = x.under, Margin = new Thickness(0, 7, 0, 0) }); })); v.SizeChanged += (_, e) => go.Visibility = e.NewSize.Width < 178 * Big ? Visibility.Collapsed : Visibility.Visible; v.Background = Brushes.Transparent; v.Cursor = Cursors.Hand; v.MouseLeftButtonUp += (_, e) => { if (!e.Handled) open(); }; return v;
        }
        FrameworkElement Dotted(Brush b, TextBlock t) { var d = new DockPanel(); var k = new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(2), Background = b, Margin = new Thickness(0, 4 * Big, 7, 0), VerticalAlignment = VerticalAlignment.Top }; DockPanel.SetDock(k, Dock.Left); d.Children.Add(k); d.Children.Add(t); return d; }
        FrameworkElement Bar(Reading r) => new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, ToolTip = r.Tip.Length > 0 ? r.Tip : null }; var three = new List<FrameworkElement>();
        if (HomePage.Shown("home.storage")) three.Add(Vital("Storage", "Free Up Space", () => shell.Go("clean"), () => { var r = Readings.Storage("Storage", null); var could = Leftovers.Total ?? 0; var total = Math.Max(1.0, Vitals.Snap.DiskTotal); var gone = Math.Min(r.Fraction, could / total); return (r.Value, r.Of, r.Past || could <= 0 ? Bar(r) : new MeterAp(4, (r.Fraction - gone, More("meter", T.Dim)), (gone, More("meter2", T.Dim))) { ToolTip = r.Tip }, could > 5e8 ? Dotted(K("meter2"), W($"You could get {Fmt.Gb(could)} back", 12, 0, Dim, true)) : W("Plenty of room", 12, 0, Dim)); }));
        if (HomePage.Shown("home.memory")) three.Add(Vital("Memory", "See Apps", () => { Store.Set("apps.sort", "memory"); shell.Go("apps"); }, () => { var r = Readings.Memory(null); return (Fmt.Ram(Vitals.Snap.MemUsed), $"used of {Fmt.Ram(Vitals.Snap.MemTotal)}", Bar(r), W(r.Who, 12, 0, Dim, true)); }));
        if (HomePage.Shown("home.battery") && Readings.Battery(null) != null) three.Add(Vital("Battery", "Details", () => VitalDetail.Show(shell, "battery"), () => { var r = Readings.Battery(null)!; return (r.Value, char.ToLowerInvariant(r.Who[0]) + r.Who[1..].TrimEnd('.'), Bar(r), W($"Processor {Vitals.Snap.Cpu:0}%{(Vitals.Degrees is double d ? $", {d:0} °C" : "")}", 12, 0, Dim, true)); }));
        else three.Add(Vital("Processor", "See Apps", () => { Store.Set("apps.sort", "cpu"); shell.Go("apps"); }, () => { var r = Readings.Processor(null); return (r.Value, "busy", Bar(r), W(Vitals.Degrees is double d ? $"{d:0} °C" : r.Who, 12, 0, Dim)); }));
        var g = new Grid(); for (var i = 0; i < three.Count; i++) { if (i > 0) { g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(48) }); var cut = new Border { Width = 1, Background = LineB, HorizontalAlignment = HorizontalAlignment.Center, SnapsToDevicePixels = true }; Grid.SetColumn(cut, g.ColumnDefinitions.Count - 1); g.Children.Add(cut); } g.ColumnDefinitions.Add(new ColumnDefinition()); Grid.SetColumn(three[i], g.ColumnDefinitions.Count - 1); g.Children.Add(three[i]); } g.SizeChanged += (_, e) => { foreach (var c in g.ColumnDefinitions) if (c.Width.IsAbsolute) c.Width = new GridLength(e.NewSize.Width < 720 ? 32 : 48); }; In(col, g, ask.Count > 0 ? 20 : 14); In(col, Hair(), 16); if (Slot("home", h) is FrameworkElement extra) In(col, extra, 14);

        // at a glance
        In(col, W("At a Glance", 17, 2), 12); var parts = new List<FrameworkElement>(); FrameworkElement Head(string t, UIElement? right) => Ui.Row(W(t, 13, 1), right).Also(d => { d.MinHeight = Up(20); d.Margin = new Thickness(0, 0, 0, 6); }); if (HomePage.Shown("home.screentime"))
        {
            var day = HomePage.Day(); var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); var used = Ui.V(0, Head("Screen Time, Last 24 Hours", W(day.Screen >= 60 ? Fmt.Span(day.Screen) : "Starts now", 13, 0, Dim))); foreach (var a in day.Apps.Take(4)) { var row = new Grid { Height = Up(23) }; foreach (var w in new[] { new GridLength(92 * Big), Rest, new GridLength(58 * Big) }) row.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); var bar = new Grid(); bar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(0.02, a.Secs / most), GridUnitType.Star) }); bar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(0, 1 - a.Secs / most), GridUnitType.Star) }); bar.Children.Add(new Border { Height = 12, CornerRadius = new CornerRadius(3), Background = K("meter"), VerticalAlignment = VerticalAlignment.Center }); row.Children.Add(W(a.Name, 12)); Grid.SetColumn(bar, 1); row.Children.Add(bar); var n = W(Fmt.Span(a.Secs), 12, 0, Dim); n.HorizontalAlignment = HorizontalAlignment.Right; Grid.SetColumn(n, 2); row.Children.Add(n); used.Children.Add(row); } parts.Add(used); parts.Add(Ui.V(0, Head("Heart, Last 24 Hours", W(day.Heart.Count > 2 ? $"Average {day.Average:0} bpm" : "Counting starts now", 13, 0, Dim)), DayLine(day)));
        }
        { var old = HomePage.OldDownloads is { count: > 0 } x ? x : ((int count, double bytes)?)null; var down = Ui.V(0, Head("Downloads", TextLink("Tidy Downloads", () => shell.Go("tool:tidy"))), Small("tidy", old is { } y ? $"{Fmt.Gb(y.bytes)} you haven't opened in 90 days" : "Nothing old is waiting there", old is { } z ? $"{z.count:N0} file{(z.count == 1 ? "" : "s")}" : "", () => shell.Go("place:" + (Demo.On ? Demo.Downloads : Places.Downloads)), "Open Downloads")); parts.Add(down); }
        if (HomePage.Shown("home.recent")) { var v = Ui.V(0, Head("Recent Files", TextLink("See All", () => shell.Go("files")))); foreach (var f in HomePage.Recent.Take(4)) { var x = f; v.Children.Add(Small(Pane.KindOf(f.Name) switch { "Image" => "picture", "Audio" => "music", "Video" => "video", _ => "document" }, f.Name, f.When, () => h.OpenRecent(x), f.Path)); } if (HomePage.Recent.Count == 0) v.Children.Add(W("Files you open show up here.", 13, 0, Dim)); parts.Add(v); }
        In(col, new Adapt(slim => { foreach (var p in parts) Free(p); var two = new Grid(); if (slim) { var v = new StackPanel(); foreach (var p in parts) { p.Margin = new Thickness(0, v.Children.Count == 0 ? 0 : 20, 0, 0); v.Children.Add(p); } return v; } foreach (var w in new[] { Rest, new GridLength(48), Rest }) two.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); for (var i = 0; i < parts.Count; i++) { if (i % 2 == 0) two.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); parts[i].Margin = new Thickness(0, i > 1 ? 16 : 0, 0, 0); Grid.SetRow(parts[i], i / 2); Grid.SetColumn(parts[i], i % 2 * 2); two.Children.Add(parts[i]); } return two; }, 560 * Big), 8); return Wide(col);
    }
    FrameworkElement Small(string icon, string name, string when, Action open, string tip) { var d = new DockPanel { Height = Up(24) }; var i = new KitIcon(icon, 18) { Foreground = Dim, Margin = new Thickness(0, 0, 9, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var w = W(when, 13, 0, Dim); w.Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(W(name)); return new Press(Part.Act, d, open, $"{name}, {when}") { HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(6, 0, 6, 0), Margin = new Thickness(-6, 0, -6, 0), ToolTip = tip, Cursor = Cursors.Arrow }; }
    /// The heart over a day, its highest point named.
    FrameworkElement DayLine(HomePage.DayFacts day, double tall = 96)
    {
        var end = Vitals.Now; var start = end.AddHours(-24); var ticks = new List<(double, string)>(); for (var t = start.Date.AddHours(Math.Ceiling(start.TimeOfDay.TotalHours / 6) * 6); t < end; t = t.AddHours(6)) ticks.Add(((t - start).TotalHours / 24, t.ToString("h tt"))); var soft = new List<(double, double)>(); var l = day.Heart; for (var i = 0; i < l.Count; i++) { double sum = 0, w = 0; for (var j = Math.Max(0, i - 3); j <= Math.Min(l.Count - 1, i + 3); j++) { var k = 4 - Math.Abs(j - i); sum += l[j].bpm * k; w += k; } soft.Add((l[i].at, sum / w)); } var peak = soft.Count > 2 ? soft.MaxBy(p => p.Item2) : (0, 0);
        return new LineAp(soft, 45, Math.Max(125, day.High * 1.05)) { Height = tall * Math.Min(1.25, Big), Color = T.Good, Lines = new[] { 60.0, 90, 120 }, Ticks = ticks.ToArray(), Peak = soft.Count > 2 && day.HighAt is DateTime at ? (peak.Item1, peak.Item2, $"{day.High:0} at {at:h:mm tt}") : null };
    }

    // MARK: Heart

    UIElement Heart(HeartPage h)
    {
        var shell = h.Shell; var col = new StackPanel(); var rate = new Live(() => Ui.V(0, Rate(40), W($"Health {HeartPage.Health} of 100", 13, 0, Dim).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right))); In(col, TitleAp("Heart", "One heartbeat for your whole PC. It speeds up when the PC works harder.", rate), 0); rate.VerticalAlignment = VerticalAlignment.Top; rate.Margin = new Thickness(16, -8, 0, 0); col.Children.Add(Beating(null, Ui.Pulse(PulseSize.Heart), 152, new SquaresAp()).Also(e => { e.Margin = new Thickness(0, 14, 0, 0); e.ToolTip = HeartPage.About; }));
        In(col, Ui.Row(W("What's Driving It", 15, 1), Ui.H(18, TextLink("Health History", () => shell.Go("tool:history")), TextLink("Hardware", () => shell.Go("hardware")))), 18); In(col, new Live(() => Rows(h.Lines.Select(r => (UIElement?)Line(r)))), 7); In(col, new Live(() => { var t = h.Tips; return t.Count == 0 ? new Border() : Section("Try This", null, Rows(t.Select(x => (UIElement?)Item(new KitIcon(Kit.Name(x.Symbol) ?? "info", 20), x.Title, x.Detail, x.ActionLabel != null ? Btn(x.ActionLabel, () => x.Action?.Invoke()) : null, null, "plain")))); }, 6), 0);
        var day = HomePage.Day(); var lately = new Live(() => { var (lo, hi) = HeartPage.Lately90; var l = Vitals.BpmHistory; return Ui.V(6, Ui.Row(W("Last 90 Seconds", 13, 1), W($"{lo} to {hi} bpm", 13, 0, Dim)), new LineAp(l.Select((b, i) => (i / Math.Max(1.0, l.Count - 1), b)).ToList(), 45, Math.Max(125, hi * 1.05)) { Height = 96 * Math.Min(1.25, Big), Color = T.Good, Lines = new[] { 60.0, 90, 120 }, Labels = new[] { "90 seconds ago", "Now" } }); }); var last = Ui.V(6, Ui.Row(W("Last 24 Hours", 13, 1), W(day.Heart.Count > 2 ? $"Average {day.Average:0} bpm" : "Counting starts now", 13, 0, Dim)), DayLine(day)); var g = new Grid(); foreach (var w in new[] { Rest, new GridLength(48), Rest }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); g.Children.Add(lately); Grid.SetColumn(last, 2); g.Children.Add(last); In(col, g, 16);
        var awake = Store.Bool("remote.keepAwake"); In(col, Rows(new UIElement?[] { Setting("Keep awake", "This PC doesn't sleep while your phone can reach it.", Switch(awake, on => global::Triage.Remote.RemoteServer.Shared.SetKeepAwake(on, "This PC"), "Keep awake")) }), 20); if (Slot("heart.foot", h) is FrameworkElement extra) In(col, extra, 16); return Wide(col);
    }

    // MARK: Files

    public override Col[] FileColumns { get; } = { new("", 34), new("Name", 0, "name"), new("Date Modified", 158, "date"), new("Size", 82, "size", true), new("Kind", 118, "kind") };
    public override string FileDate(DateTime d) => d == default ? "" : (Vitals.Now.Date - d.Date).Days switch { 0 => $"Today, {d:t}", 1 => $"Yesterday, {d:t}", _ => d.Year == Vitals.Now.Year ? $"{d:MMM d}, {d:t}" : $"{d:MMM d, yyyy}" };
    /// Folders stay on top, with a hairline under them.
    public override UIElement? FileGroup(Item? before, Item it, string sort) => before is { Dir: true } && !it.Dir ? Hair(4, 4).Also(e => e.Margin = new Thickness(8, 4, 8, 4)) : null;

    UIElement Files(FilesPage f)
    {
        var two = f.Panes.Count > 1; var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); var lists = new Grid(); g.Children.Add(lists);
        for (var i = 0; i < f.Panes.Count; i++)
        {
            var n = i; var p = f.Panes[i]; var on = !two || n == f.ActiveIndex; if (i > 0) lists.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1) }); lists.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel { Margin = new Thickness(0, Up(52), 0, 0) }; if (i > 0) { var cut = new Border { Background = LineB, SnapsToDevicePixels = true }; Grid.SetColumn(cut, lists.ColumnDefinitions.Count - 2); lists.Children.Add(cut); }
            var way = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; var l = FilesPage.Crumbs(p.Dir); var most = two ? 2 : 4; if (l.Count > most) l = l.Skip(l.Count - most).ToList(); foreach (var ((name, to), k) in l.Select((x, k) => (x, k))) { var end = k == l.Count - 1; if (k > 0) way.Children.Add(new KitIcon("forward", 10) { Foreground = K("mark"), Margin = new Thickness(6, 0, 6, 0) }); way.Children.Add(new Press(Part.Act, W(name, 11, end && on ? 1 : 0, end && on ? null : Dim), () => p.Go(to), name) { Padding = new Thickness(2, 0, 2, 0), Height = Up(20), Cursor = Cursors.Arrow }); }
            var say = W("", 11, 0, Dim); void Count() => say.Text = Demo.On ? $"{(p.Selection.Count > 0 ? $"{p.Selection.Count} of 42 selected, " : "42 items, ")}{Fmt.Gb(Vitals.Snap.DiskFree)} free" : FilesPage.Status(p).Replace("picked", "selected"); Count(); say.Uid = "count"; var foot = new Border { Height = Up(30), BorderBrush = LineB, BorderThickness = new Thickness(0, 1, 0, 0), Child = Ui.Row(way, two && !on ? null : say.Also(t => t.Margin = new Thickness(12, 0, 0, 0))).Also(r => r.Margin = new Thickness(20, 0, 22, 0)), SnapsToDevicePixels = true }; foot.SizeChanged += (_, e) => say.Visibility = e.NewSize.Width < 330 * Big ? Visibility.Collapsed : Visibility.Visible; if (on) f.Shell.Dispatcher.BeginInvoke(() => tally = Count);
            DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); d.Children.Add(f.PaneBody(i)); d.PreviewMouseDown += (_, _) => f.Activate(n); Grid.SetColumn(d, lists.ColumnDefinitions.Count - 1); lists.Children.Add(d);
        }
        var side = new Border { SnapsToDevicePixels = true }; Grid.SetColumn(side, 1); g.Children.Add(side); void Narrow() { if (g.ActualWidth > 0) side.Visibility = !f.PreviewOn || g.ActualWidth < (two ? 1060 : f.PickedItems.Count == 1 ? 640 : 820) * Big ? Visibility.Collapsed : Visibility.Visible; } g.SizeChanged += (_, _) => Narrow(); if (f.PreviewOn) side.Child = Inspector(f); f.Picked = () => { if (f.PreviewOn) side.Child = Inspector(f); Narrow(); tally?.Invoke(); }; f.Dispatcher.BeginInvoke(() => { if (f.Shell.Page == f && Nav.IsFiles(f.Shell.Route)) (f.Shell.View as ShellAp)?.Again(); }); return g;
    }
    static Action? tally;
    FrameworkElement Inspector(FilesPage f)
    {
        var v = new StackPanel { Margin = new Thickness(16, Up(TopRoom), 16, 18) }; var l = f.PickedItems; var d = new Border { Width = 248 * Math.Min(1.25, Big), Background = B(T.Dark ? Color.FromRgb(0x23, 0x23, 0x26) : Color.FromRgb(0xF7, 0xF7, 0xF9)), BorderBrush = LineB, BorderThickness = new Thickness(1, 0, 0, 0), Child = new ScrollAp { Content = v }, SnapsToDevicePixels = true };
        if (l.Count != 1) { v.Children.Add(new KitIcon("document", 40) { Foreground = K("mark"), Margin = new Thickness(0, 60, 0, 10) }); v.Children.Add(W(l.Count == 0 ? "Pick a file to read about it here." : $"{l.Count:N0} things, {Fmt.Bytes(l.Sum(i => (double)i.Size))}", 13, 0, Dim, true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; })); return d; }
        var it = l[0]; var pic = new Border { Height = 118, Child = FileIcon(it.Path, it.Kind, it.Dir, 88).Also(e => e.HorizontalAlignment = HorizontalAlignment.Center) }; v.Children.Add(pic); if (!Demo.On && !it.Dir) Task.Run(() => Thumbs.Get(it.Path, 440)).ContinueWith(t => { if (t.IsCompletedSuccessfully && t.Result != null) pic.Child = new RoundClip(8, new Image { Source = t.Result, Stretch = Stretch.Uniform }) { HorizontalAlignment = HorizontalAlignment.Center }; }, TaskScheduler.FromCurrentSynchronizationContext());
        v.Children.Add(W(it.Name, 15, 1, wrap: true).Also(t => t.Margin = new Thickness(0, 12, 0, 0))); v.Children.Add(W($"{Kinds.Say(it.Kind)}{(it.Size > 0 ? ", " + Fmt.Bytes(it.Size) : "")}", 13, 0, Dim)); Press Full(string t, string icon, Action a) => Btn(t, a, icon: icon).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Stretch; b.Margin = new Thickness(0, 0, 0, 7); });
        if (f.Active.Dir != "::drives") { var (level, why) = FilesPage.Verdict(it.Path); var yes = level is "Safe to delete" or "Probably safe"; v.Children.Add(W("Can I Delete This?", 13, 1).Also(t => t.Margin = new Thickness(0, 16, 0, 5))); v.Children.Add(Ui.H(8, new KitIcon(yes ? "check" : "warning", 16) { Foreground = yes ? B(T.Good) : K("warnSymbol") }, W(level switch { "Safe to delete" => "Yes, you can", "Probably safe" => "Probably", "Check first" => "Look first", "Keep" => "Better not", _ => "No. Windows needs it" }, 13, 1, yes ? B(T.Good) : B(T.Busy)))); v.Children.Add(W(why, 13, 0, Dim, true).Also(t => t.Margin = new Thickness(0, 3, 0, 12))); if (level != "Don't touch") v.Children.Add(Full("Move to Recycle Bin", "trash", () => f.Trash(new() { it.Path }))); } else v.Children.Add(new Border { Height = 14 }); v.Children.Add(Full("Open", "send", () => f.Open(f.Active, it)));
        v.Children.Add(Hair(9, 9)); void Say(string n, string x) => v.Children.Add(Ui.Row(W(n, 12, 0, Dim), W(x, 12)).Also(r => r.Margin = new Thickness(0, 2, 0, 3))); if (it.Modified != default) Say("Changed", FileDate(it.Modified)); Say("Where", f.Active.Dir == "::drives" ? "This PC" : System.IO.Path.GetFileName(f.Active.Dir.TrimEnd('\\')) is { Length: > 0 } w ? w : f.Active.Dir); return d;
    }

    // MARK: Free Up Space

    static readonly HashSet<string> open = new();
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; double all = Math.Max(1, s.DiskTotal), free = s.DiskFree, tick = c.PickedBytes, could = Math.Max(0, c.Total - tick), stay = Math.Max(0, all - free - c.Total); var col = new StackPanel(); col.Children.Add(TitleAp("Free Up Space", c.Working ?? (c.AllMeasured && c.Total == 0 ? "There's nothing to clear." : $"You could get {Fmt.Gb(c.Total)} back. Your own files go to the Recycle Bin first."))); if (c.Done() is FrameworkElement done) { done.Margin = new Thickness(0, 14, 0, 0); col.Children.Add(done); }
        var go = Btn(tick > 0 && c.Working == null ? $"Free Up {Fmt.Gb(tick)}…" : c.ButtonText, c.ClearPicked, true, tall: 44); go.IsEnabled = c.CanClear; col.Children.Add(Ui.Row(W($"{Fmt.Gb(tick)} chosen", 32, 1), go).Also(r => r.Margin = new Thickness(0, 20, 0, 13))); col.Children.Add(new MeterAp(6, (stay / all, More("meter", T.Dim)), (tick / all, ButtonFill), (could / all, More("meter2", T.Dim))) { Height = 16 });
        var keys = new WrapPanel { Margin = new Thickness(0, 9, 0, 0) }; foreach (var (n, v, k) in new[] { ("In use", stay, More("meter", T.Dim)), ("Chosen", tick, ButtonFill), ("Your call", could, More("meter2", T.Dim)), ("Free", free, T.Track) }) keys.Children.Add(Ui.H(7, new Border { Width = 9, Height = 9, CornerRadius = new CornerRadius(2.5), Background = B(k) }, W($"{n}, {Fmt.Gb(v)}", 12, 0, Dim)).Also(x => x.Margin = new Thickness(0, 0, 20, 3))); col.Children.Add(keys); col.Children.Add(W("What's Taking Room", 15, 1).Also(t => t.Margin = new Thickness(0, 20, 0, 7))); var list = new List<UIElement?>();
        foreach (var t in c.Groups)
        {
            var x = t; var shown = open.Contains(t.Id) && t.Parts.Count > 0; void Flip() { if (x.Parts.Count == 0) { c.Toggle(x); return; } if (!open.Remove(x.Id)) open.Add(x.Id); c.RenderKeepingScroll(); } var g = new Grid { MinHeight = Up(55) * Look.Density, Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(30), new GridLength(34), Rest, new GridLength(112 * Big), new GridLength(84 * Big), new GridLength(88 * Big), new GridLength(22) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int i, bool r = false) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = r ? HorizontalAlignment.Right : HorizontalAlignment.Left; Grid.SetColumn(e, i); g.Children.Add(e); }
            Put(Tick(c.IsTicked(t), c.IsPartly(t), 16, () => c.Toggle(x), t.Title), 0); Put(new KitIcon(t.Id switch { "backups" => "phone", "downloads" => "tidy", "trash" => "trash", _ when t.Safe => "apps", _ => "folder" }, 20), 1); Put(Ui.V(0, W(t.Title, 13, 1), W(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} chosen, {Fmt.Gb(c.Bytes(t))}" : t.Detail, 13, 0, Dim, true)).Also(v => v.Margin = new Thickness(0, 7, 14, 7)), 2); Put(W(CleanPage.Standing(t), 13, 0, Dim), 3); Put(W($"{t.Count:N0} {(t.Id == "backups" ? "backup" : t.Id == "downloads" ? "file" : "item")}{(t.Count == 1 ? "" : "s")}", 13, 0, Dim), 4, true); Put(W(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", 13, 1), 5, true); if (t.Parts.Count > 0) Put(new KitIcon(shown ? "down" : "forward", 12) { Foreground = Dim }, 6, true); g.SizeChanged += (_, e) => { var slim = e.NewSize.Width < 640 * Big; foreach (var i in new[] { 3, 4 }) { g.ColumnDefinitions[i].Width = new GridLength(slim ? 0 : (i == 3 ? 112 : 84) * Big); foreach (FrameworkElement k in g.Children) if (Grid.GetColumn(k) == i) k.Visibility = slim ? Visibility.Collapsed : Visibility.Visible; } };
            var m = new ContextMenu(); m.Items.Add(Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Free Up Only This…", () => c.Clear(x))); m.Items.Add(Shell.Menu("Look Again", c.Refresh)); list.Add(new Press(Part.Line, g, Flip, $"{t.Title}, {Fmt.Gb(t.Size)}") { ContextMenu = m, Cursor = Cursors.Arrow }); if (!shown) continue; var parts = new StackPanel { Margin = new Thickness(64, 5, 22, 9) }; parts.Children.Add(Ui.H(16, TextLink("Choose All", () => c.SetParts(x, x.Parts.Select(p => p.Path).ToHashSet())), TextLink("Choose None", () => c.SetParts(x, new()))));
            foreach (var p in t.Parts.Take(300)) { var q = p; var d = new DockPanel { Height = Up(28), Background = Brushes.Transparent, ToolTip = p.Path }; var k = Tick(c.PartPicked(t, p), false, 16, () => c.TogglePart(x, q), p.Name); k.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(k, Dock.Left); d.Children.Add(k); var i = FileIcon(p.Path, Pane.KindOf(p.Path), !Demo.On && System.IO.Directory.Exists(p.Path), 18); i.Margin = new Thickness(0, 0, 8, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var size = W(Fmt.Gb(p.Size), 13, 0, Dim); size.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(size, Dock.Right); d.Children.Add(size); d.Children.Add(W(p.Name)); var pm = new ContextMenu(); pm.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Reveal(q.Path))); d.ContextMenu = pm; parts.Children.Add(d); } if (t.Parts.Count > 300) parts.Children.Add(W($"And {t.Parts.Count - 300:N0} smaller things.", 13, 0, Dim)); list[^1] = Ui.V(0, list[^1]!, parts);
        }
        if (list.Count > 0) col.Children.Add(Rows(list)); if (Slot("clean.done", c) is { } extra) col.Children.Add(extra); col.Children.Add(W("More Ways to Make Room", 15, 1).Also(t => t.Margin = new Thickness(0, 22, 0, 9))); var ways = new WrapPanel(); foreach (var id in new[] { "diskmap", "duplicates", "forgotten", "uninstaller", "browsers" }) { var t = Tools.Find(id)!; ways.Children.Add(TextLink(t.Title, () => c.Shell.Go(Tools.Route(t)), t.Symbol).Also(p => { p.Margin = new Thickness(0, 0, 26, 8); p.Height = Up(24); })); } col.Children.Add(ways); return Flow(col, true);
    }

    // MARK: Apps, Hardware, and Tools

    UIElement Apps(AppsPage a)
    {
        var cols = new[] { new Col("", 34), new Col("Name", 0, "name"), new Col("Processor", 88, "cpu", true), new Col("Memory", 88, "memory", true), new Col("Last 90 Seconds", 118), new Col("", 66) }; var col = new StackPanel(); var find = Ui.Field(a.Words, "Filter"); Aid.SetSign(find, "filter"); find.Width = 170 * Big; find.TextChanged += (_, _) => a.Words = find.Text; Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, a.More()), "More", 14, false); col.Children.Add(TitleAp("Apps", a.Sentence, Ui.H(8, find, more)));
        var head = TableHead(cols, a.SortedBy, a.Ascending, a.Sort); head.Margin = new Thickness(-8, 14, -8, 3); col.Children.Add(head); var rows = new Live(() =>
        {
            var v = new StackPanel { Margin = new Thickness(-8, 0, -8, 0) }; var n = 0; foreach (var x in a.Shown)
            {
                var u = x; var name = x.IsSystem ? "Windows" : x.Name; v.Children.Add(TableRow(cols, new UIElement?[] { x.IsSystem ? new KitIcon("computer", 18) : AppIcon(x.ExePath, x.Name, 18), W(name), W($"{x.Cpu:0}%", 13, 0, Dim), W(Fmt.Ram(x.Memory), 13, 0, Dim), Spark(x.History, 0, "app", 18), x.IsSystem ? null : Btn("Quit", () => a.Quit(u), tall: 22).Also(b => { b.Padding = new Thickness(10, 0, 10, 0); b.HorizontalAlignment = HorizontalAlignment.Right; }) }, false, n++ % 2 == 0).Does(null, () => a.Open(u)).Also(r => { r.ContextMenu = a.MenuFor(u); r.ToolTip = "Double-click to see its parts"; AutomationProperties.SetName(r, $"{name}, processor {x.Cpu:0}%, memory {Fmt.Ram(x.Memory)}"); }));
                if (a.IsOpen(x)) foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var q = p; v.Children.Add(TableRow(cols, new UIElement?[] { null, W($"{p.Name}, {p.Pid}", 12, 0, Dim), W(Fmt.Pct(p.Cpu), 12, 0, Dim), W(Fmt.Ram(p.Memory), 12, 0, Dim), null, x.IsSystem ? null : TextLink("End", () => a.End(u, q)).Also(b => b.HorizontalAlignment = HorizontalAlignment.Right) }, false, false).Also(r => r.ToolTip = p.Path)); }
            }
            if (v.Children.Count == 0) v.Children.Add(Empty("apps", "Nothing matches", "Try fewer letters.", null)); return v;
        }); a.Redraw = rows.Refresh; col.Children.Add(rows); return Flow(col, true);
    }

    UIElement Hardware(HardwarePage h)
    {
        var col = new StackPanel(); var copy = Btn("Copy All", () => { try { Clipboard.SetText(string.Join("\n", h.Parts.Concat(h.Wear).Select(p => $"{p.name}: {p.value}"))); h.Shell.Toast("Copied what's inside."); } catch { } }); col.Children.Add(TitleAp("Hardware", h.Sentence, copy)); col.Children.Add(new Live(() => Rows(h.Lines.Select(r => (UIElement?)Line(r)))) { Margin = new Thickness(0, 18, 0, 0) }); FrameworkElement Form(string title, List<(string name, string value)> l) => Section(title, null, l.Select(p => (UIElement?)Fact(p.name, p.value)).ToArray()); var a = Form("What's Inside", h.Parts); var b = Form("How It's Held Up", h.Wear); col.Children.Add(new Adapt(slim => { Free(a); Free(b); if (slim) return Ui.V(0, a, b); var g = new Grid(); foreach (var w in new[] { Rest, new GridLength(48), Rest }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); g.Children.Add(a); Grid.SetColumn(b, 2); g.Children.Add(b); return g; }, 700 * Big)); col.Children.Add(Ui.H(18, TextLink("Drive Health", () => h.Shell.Go("tool:diskhealth")), TextLink("Temperatures and Fans", () => h.Shell.Go("tool:sensors"))).Also(x => x.Margin = new Thickness(0, 18, 0, 0))); return Flow(col, true);
    }

    UIElement ToolsPage(ToolsHub t)
    {
        var col = new StackPanel(); var find = Ui.Field(t.Query, "Find a tool"); Aid.SetSign(find, "search"); find.Width = 200 * Big; col.Children.Add(TitleAp("Tools", "", find)); var lists = new StackPanel(); col.Children.Add(lists);
        void Fill()
        {
            lists.Children.Clear(); var groups = t.Groups; if (groups.Count == 0) lists.Children.Add(Empty("tools", "No tool by that name", "Try what you want done: rename, space, or internet.", null)); foreach (var (name, tools) in groups)
            {
                lists.Children.Add(W(AquaSkin.Title(name), 15, 1).Also(x => x.Margin = new Thickness(0, 18, 0, 6))); lists.Children.Add(Hair(0, 4)); lists.Children.Add(new Adapt(slim => { var u = new UniformGrid { Columns = slim ? 2 : 3 }; foreach (var tool in tools) { var x = tool; u.Children.Add(Tile(tool.Symbol, tool.Title, tool.Blurb, () => t.Open(x)).Also(p => p.ContextMenu = t.MenuFor(x))); } return u; }, 760 * Big));
            }
        }
        find.TextChanged += (_, _) => { t.Query = find.Text; Fill(); }; find.KeyDown += (_, e) => { if (e.Key == Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); }; Fill(); return Flow(col);
    }
}

/// Heart's quiet squares: half a second across. They never move, so the line doesn't draw them again.
sealed class SquaresAp : FrameworkElement
{
    public SquaresAp() { IsHitTestVisible = false; SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc) { double w = ActualWidth, h = ActualHeight; var b = AppleProSkin.Me.LineB.Clone(); b.Opacity = 0.6; b.Freeze(); for (var x = 24.0; x < w; x += 60) dc.DrawRectangle(b, null, new Rect(x, 0, 1, h)); for (var y = 0.0; y < h; y += 38) dc.DrawRectangle(b, null, new Rect(0, y, w, 1)); }
}
