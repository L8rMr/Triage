using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class TriageClassicSkin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), HardwarePage h => Hardware(h), ToolsHub t => Hub(t), _ => base.Takeover(page) };
    const double Gap = 14;
    static string Pc => "PC";

    // MARK: Home

    public override UIElement Home(HomePage h)
    {
        var shell = h.Shell; var col = new StackPanel(); void In(UIElement e, double above) { ((FrameworkElement)e).Margin = new Thickness(0, above, 0, 0); col.Children.Add(e); }
        // the date, and this computer's name with the others you can go to
        FrameworkElement name = null!; name = new Press(Part.Link, Ui.H(3, Ui.Lbl(Vitals.Computer, 13), new KitIcon("down", 12)), () => Nav.Open(name, Nav.Computers(shell)), $"{Vitals.Computer}. This PC, and your phones") { Height = Up(20), Padding = default };
        In(Ui.H(12, new Live(() => W(Vitals.Now.ToString("dddd, MMMM d", CultureInfo.CurrentCulture), 13, ink: Dim), seconds: 30), name), 0);
        In(new Live(() => W(HomePage.Greeting, 30, FontWeights.Bold, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1)), seconds: 30), 4);
        In(new Live(() => W(Easy(), 14, ink: Dim, wrap: true), seconds: 6), 4);

        var ask = h.Waiting; if (ask.Count == 0) In(StripBox(Ui.H(10, Icon("ok", 13, B(T.Good)), W("Nothing to fix right now", 13, ink: Dim)).Also(x => { x.VerticalAlignment = VerticalAlignment.Center; foreach (FrameworkElement e in x.Children) e.VerticalAlignment = VerticalAlignment.Center; })), 22);
        for (var i = 0; i < ask.Count; i++) In(NeedRow(ask[i]), i == 0 ? 22 : 8); if (Needs.Count > ask.Count) In(Link("See All in Alerts", () => shell.Go("tool:alerts")).Also(l => l.HorizontalAlignment = HorizontalAlignment.Left), 4);
        if (h.Notices() is { Count: > 0 } news) In(Rows(news), 14);

        var big = new List<UIElement> { HeartCard(shell) }; if (HomePage.Shown("home.storage")) big.Add(StorageCard(shell)); if (HomePage.Shown("home.memory")) big.Add(MemoryCard(shell)); In(new TilesTc(228, Gap, big), 22);
        In(Caps("At a glance"), 22); In(Glance(h), 10);
        In(Caps("Quick actions"), 22); In(new TilesTc(200, 12, h.Actions.Select(a => (UIElement)Act(a, false))), 10);
        In(Caps("Jump to"), 22); In(Jump(h), 10); return Flow(col);
    }
    /// "Your PC is running easy. Nothing needs you right now."
    static string Easy()
    {
        var need = Needs.Count switch { 0 => "Nothing needs you right now.", 1 => "1 thing needs you.", var n => $"{n} things need you." }; return BpmWord.Level(Vitals.Bpm) switch { 0 => $"Your {Pc} is running easy. {need}", 1 => $"Your {Pc} is busy. {(Needs.Count == 0 ? HeartPage.Sentence : need)}", _ => $"Your {Pc} is working hard. {(Needs.Count == 0 ? HeartPage.Sentence : need)}" };
    }

    /// A heading, a big figure in the reading's color, something drawn, a line about it, and where it leads.
    Press BigCard(string title, Func<(string value, Color color, string note, string link)> now, FrameworkElement drawn, Action go)
    {
        Press p = null!; var value = new Live(() => { var x = now(); var v = new Viewbox { StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left, Child = W(x.value, 30, FontWeights.SemiBold, Say(x.color, true), mono: true) }; if (p != null) AutomationProperties.SetName(p, $"{title}, {x.value}. {x.note}. {x.link}"); return v; }); drawn.Margin = new Thickness(0, 6, 0, 0);
        var foot = new Live(() => { var x = now(); return Ui.V(5, W(x.note, 12, ink: Dim), W(x.link + " \u2192", 12, FontWeights.SemiBold, AccentInk_)); }) { Margin = new Thickness(0, 10, 0, 0) }; var first = now();
        return p = new Press(Part.Tile, new StackPanel { Margin = new Thickness(18), Children = { Caps(title), value.Also(v => v.Margin = new Thickness(0, 5, 0, 0)), new Border { Height = 38, Child = drawn }, foot } }, go, $"{title}, {first.value}. {first.note}. {first.link}") { VerticalContentAlignment = VerticalAlignment.Top };
    }
    Press HeartCard(Shell shell) => BigCard("Heart", () => ($"{Vitals.Bpm:0} bpm", Beat(Vitals.Bpm), Status, BpmWord.Level(Vitals.Bpm) > 0 ? "See why" : "Open"), Ui.Pulse(PulseSize.Big).Also(l => l.Height = 32), () => shell.Go("heart"));
    Press StorageCard(Shell shell)
    {
        (double part, Color c) Look_() { var r = Readings.Storage("Storage", null); return (r.Fraction, (double)Vitals.Snap.DiskFree / Math.Max(1, Vitals.Snap.DiskTotal) < 0.12 || r.Past ? r.Past ? T.Warn : Series("heat") : Series("good")); }
        return BigCard("Storage", () => (Fmt.Gb(Vitals.Snap.DiskFree), Look_().c, $"free of {Fmt.Gb(Vitals.Snap.DiskTotal)}", "Free up space"), new Live(() => { var x = Look_(); return new BarTc(x.part, x.c); }, seconds: 10) { VerticalAlignment = VerticalAlignment.Center, HorizontalContentAlignment = HorizontalAlignment.Stretch }, () => shell.Go("clean"));
    }
    Press MemoryCard(Shell shell) => BigCard("Memory", () => { var s = Vitals.Snap; var r = Readings.Memory(null); return (Fmt.Ram(s.MemUsed), r.Past || s.MemFraction > 0.85 ? T.Warn : Series("mem"), $"of {Fmt.Ram(s.MemTotal)}{(s.SwapUsed > 0 ? $", and {Fmt.Ram(s.SwapUsed)} on disk" : "")}", "See apps"); },
        new Live(() => new SparkTc(Vitals.Mem, 100, Series("mem")) { Height = 30 }) { HorizontalContentAlignment = HorizontalAlignment.Stretch }, () => { Store.Set("apps.sort", "memory"); shell.Go("apps"); });

    // MARK: At a glance

    /// A card with a big soft circle in its corner. `go`: it opens something, and says so with a small arrow.
    FrameworkElement GlanceCard(string title, string icon, Color tint, UIElement inside, Action? go = null, FrameworkElement? own = null, string say = "")
    {
        var head = Ui.Row(Ui.H(7, Chip(icon, tint, 22, own), Caps(title).Also(t => t.VerticalAlignment = VerticalAlignment.Center)), go == null ? null : new Sketch(11, 12, 12, new Sketch.Stroke("M2.500 9.500L9.500 2.500M4 2.500H9.500V8", 1.3)) { Foreground = Quiet });
        var g = new Grid { MinHeight = 206 * Look.Density, Children = { new CircleTc(tint), new StackPanel { Margin = new Thickness(16), Children = { head, new Border { Child = inside, Margin = new Thickness(0, 10, 0, 0) } } } } };
        return go == null ? new Box { Part = Part.Card, Child = g } : new Press(Part.Tile, g, go, $"{title}. {say}".TrimEnd()) { VerticalContentAlignment = VerticalAlignment.Stretch };
    }
    TextBlock Figure(string text, double size = 28) => W(text, size, FontWeights.Bold);
    /// "71 bpm average": the figure, and quiet words on its line.
    FrameworkElement Said(string figure, string words) { var t = Figure(figure); t.Inlines.Clear(); t.Inlines.Add(new System.Windows.Documents.Run(figure)); t.Inlines.Add(new System.Windows.Documents.Run("  " + words) { FontFamily = Font, FontSize = 12 * Look.TextScale, FontWeight = FontWeights.Normal, Foreground = Dim }); return t; }
    static Sketch Little(params Sketch.Stroke[] s) => new(TriageClassicSkin.Up(14), 16, 16, s) { HorizontalAlignment = HorizontalAlignment.Center };

    UIElement Glance(HomePage h)
    {
        var shell = h.Shell; var l = new List<UIElement>(); if (HomePage.Shown("home.screentime")) { l.Add(ScreenTime()); l.Add(HeartDay(shell)); }
        l.Add(UpTime()); l.Add(YourPc(shell)); l.Add(Hungriest(shell)); if (HomePage.Shown("home.battery") && Vitals.Snap.Battery is { } b) l.Add(Battery(shell, b)); if (HomePage.Shown("home.recent")) l.Add(Recent(h)); return new TilesTc(292, Gap, l);
    }
    FrameworkElement ScreenTime()
    {
        var d = HomePage.Day(); var tint = Series("time"); var v = Ui.V(8, d.Screen < 60 ? Figure("Just started") : Said(Fmt.Span(d.Screen), "in the last 24 hours")); if (d.Apps.Count == 0) v.Children.Add(W("Counting the apps you use from now on. Check back in a bit.", 12, ink: Dim, wrap: true)); var most = Math.Max(1, d.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max());
        foreach (var a in d.Apps.Take(3))
        {
            var g = new Grid(); foreach (var w in new[] { new GridLength(26), new GridLength(1.1, GridUnitType.Star), new GridLength(1, GridUnitType.Star), new GridLength(58 * Big) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
            Put(AppIcon(Demo.On ? null : a.Id, a.Name, 18).Also(i => i.HorizontalAlignment = HorizontalAlignment.Left), 0); Put(W(a.Name, 12).Also(t => t.Margin = new Thickness(0, 0, 8, 0)), 1);
            var ink = new LinearGradientBrush(tint, Soft(tint, 0.45), 0); ink.Freeze(); var room = new Grid { Height = 8 }; var part = Math.Clamp(a.Secs / most, 0.05, 1); room.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(part, GridUnitType.Star) }); room.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(0, 1 - part), GridUnitType.Star) }); room.Children.Add(new Border { Background = ink, CornerRadius = new CornerRadius(4) }); Put(room, 2);
            Put(W(Fmt.Span(a.Secs), 11, ink: Dim, mono: true).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); v.Children.Add(g);
        }
        var week = Demo.On ? new List<(string label, double secs)> { ("Sat", 9_000), ("Sun", 5_400), ("Mon", 24_100), ("Tue", 27_300), ("Wed", 22_000), ("Thu", 18_700), ("Today", 2_400) } : AppTime.Shared.Week; if (week.Any(x => x.secs > 0)) v.Children.Add(new BarsTc(week, tint) { Height = 40 + ChartWords.Height });
        return GlanceCard("Screen time", "forgotten", tint, v, own: Little(new Sketch.Stroke("M4 2H12M4 14H12", 1.5), new Sketch.Stroke("M5 2.500V4.500C5 6.300 8 7 8 8C8 9 5 9.700 5 11.500V13.500H11V11.500C11 9.700 8 9 8 8C8 7 11 6.300 11 4.500V2.500Z", 1.2), new Sketch.Stroke("M5.800 13.200C5.800 11.600 7.200 11.200 8 10.600C8.800 11.200 10.200 11.600 10.200 13.200Z")).Also(k => k.Foreground = Say(tint, true)));
    }
    FrameworkElement HeartDay(Shell shell)
    {
        var d = HomePage.Day(); var c = Beat(Vitals.Bpm); var calm = d.Heart.Count == 0 ? 0 : 100.0 * d.Heart.Count(p => BpmWord.Level(p.bpm) == 0) / d.Heart.Count; var start = Vitals.Now.AddHours(-24); var v = Ui.V(8, Said($"{d.Average:0}", "bpm average"));
        if (d.Heart.Count > 2)
        {
            var from = d.Heart[0].at; var wide = Math.Max(1e-6, d.Heart[^1].at - from); var marks = new List<(double, string)>(); for (var t = start.Date.AddHours(Math.Ceiling(start.TimeOfDay.TotalHours / 6) * 6); t < Vitals.Now; t = t.AddHours(6)) { var x = ((t - start).TotalHours / 24 - from) / wide; if (x is > 0 and < 1) marks.Add((x, t.ToString("h tt"))); }
            v.Children.Add(new AreaTc(d.Heart.Select(p => (p.at, p.bpm)).ToList(), c, Math.Min(55, d.Heart.Min(p => p.bpm) - 4)) { Height = 62 + ChartWords.Height, Labels = marks.ToArray(), Read = (at, bpm) => $"{bpm:0} bpm at {start.AddHours(at * 24):h:mm tt}" });
        }
        else v.Children.Add(Ui.Pulse(PulseSize.Big).Also(p => p.Height = 44));
        FrameworkElement Stat(string k, string x) => Ui.V(1, Caps(k, 10), W(x, 13, FontWeights.SemiBold)); var stats = Ui.H(20, Stat("Calm", $"{calm:0}%")); if (d.HighAt is DateTime high) stats.Children.Add(Stat("Peak", $"{d.High:0} at {high:h:mm tt}")); v.Children.Add(stats);
        return GlanceCard("Heart, last 24 hours", "heart", c, v, () => shell.Go("heart"), Little(new Sketch.Stroke("M1.500 8.500H4.500L6.500 3L9.300 13L11.300 8.500H14.500", 1.6)).Also(k => k.Foreground = Say(c, true)), $"Average {d.Average:0}, highest {d.High:0}");
    }
    FrameworkElement UpTime()
    {
        var up = Vitals.Uptime; var days = up / 86_400; var tint = days > 7 ? Series("heat") : Series("good"); var power = new KitIcon("startup", Up(20)) { Foreground = Say(tint, true) }; var ring = new Grid { Width = Up(60), Height = Up(60), Children = { new RingTc(days / 14, tint), power } }; var when = Vitals.Now.AddSeconds(-up);
        return GlanceCard("Up and running", "startup", tint, Ui.V(9, Ui.H(15, ring, Ui.V(0, Figure(Fmt.Span(up)), W($"since {when:MMM d} at {when:h:mm tt}", 12, ink: Dim)).Also(x => x.VerticalAlignment = VerticalAlignment.Center)), W($"\u2248 {(long)(up / 60 * Math.Max(Vitals.Bpm, 40)):N0} heartbeats since then", 12, FontWeights.Medium, Say(tint)), W(days > 7 ? "A restart would clear out what's stuck in the background." : "Fresh enough. No restart needed.", 12, ink: Dim, wrap: true)));
    }
    static string Age(DateTime set) { var now = Vitals.Now; var m = (now.Year - set.Year) * 12 + now.Month - set.Month; return m < 1 ? $"{Math.Max(1, (now - set).Days)} days" : m < 24 ? $"{m} month{(m == 1 ? "" : "s")}" : m % 12 >= 6 ? $"{m / 12}½ years" : $"{m / 12} years"; }
    FrameworkElement YourPc(Shell shell)
    {
        var tint = Series("pc"); var s = Vitals.Snap; DateTime? set = Demo.On ? new DateTime(2024, 3, 14) : Platform.SetupDate is double d ? DateTimeOffset.FromUnixTimeSeconds((long)d).LocalDateTime : null; var v = Ui.V(5, set is DateTime a ? Said(Age(a), "old") : W(Platform.Model, 20, FontWeights.Bold)); if (set is DateTime b) v.Children.Add(W($"Set up {b:MMMM d, yyyy}", 12, ink: Dim).Also(t => t.Margin = new Thickness(0, -3, 0, 3)));
        foreach (var (icon, text) in new[] { ("processor", Demo.On ? "12 cores, 3.8 GHz" : Platform.Chip), ("memory", $"{Fmt.Ram(s.MemTotal)} memory, {(Demo.On ? 12 : Environment.ProcessorCount)} threads"), ("storage", $"{Fmt.Gb(s.DiskTotal)} disk, {s.DiskUsedFraction * 100:0}% used"), ("computer", Demo.On ? "Windows 11 Pro 25H2, Studio PC" : $"{Platform.OSName}, {Platform.Model}") }) { var row = new DockPanel(); var i = new KitIcon(icon, 14) { Foreground = Dim, Margin = new Thickness(0, 0, 9, 0) }; DockPanel.SetDock(i, Dock.Left); row.Children.Add(i); row.Children.Add(W(text, 12).Also(t => t.ToolTip = text)); v.Children.Add(row); }
        return GlanceCard("Your PC", "computer", tint, v, () => shell.Go("hardware"), say: "Open Hardware");
    }
    FrameworkElement Hungriest(Shell shell)
    {
        var tint = Series("heat"); var top = HomePage.Hungriest(4); var v = Ui.V(7); FrameworkElement Pic(string name, double size) => AppIcon(Vitals.Apps.FirstOrDefault(a => a.Name == name)?.ExePath, name, size);
        if (top.Count == 0) { v.Children.Add(Figure("Nothing yet", 20)); v.Children.Add(W($"Triage notes which app works your {Pc} hardest as the week goes on.", 12, ink: Dim, wrap: true)); }
        else
        {
            v.Children.Add(Ui.H(10, Pic(top[0].name, 34), Ui.V(0, Figure(top[0].name, 20), W($"busiest app {top[0].share}% of the time", 12, ink: Dim)).Also(x => x.VerticalAlignment = VerticalAlignment.Center)));
            foreach (var (name, share) in top.Skip(1)) v.Children.Add(Ui.Row(Ui.H(9, Pic(name, 17), W(name, 12)).Also(x => { foreach (FrameworkElement e in x.Children) e.VerticalAlignment = VerticalAlignment.Center; }), W($"{share}%", 11, ink: Dim, mono: true)));
        }
        if (!Demo.On) { var since = Time.Now - 7 * 86_400; var l = HealthLog.Shared.Samples.Where(x => x.T >= since && !string.IsNullOrEmpty(x.Top)).ToList(); var own = l.Count(x => WinFacts.IsSystem(x.Top!) || x.Top == "Windows"); if (own > 0) v.Children.Add(W($"Windows itself (indexing, updates, and Defender) led {own * 100 / l.Count}% of the time.", 12, ink: Dim, wrap: true)); }
        return GlanceCard("Hungriest this week", "sensors", tint, v, () => shell.Go("apps"), Little(new Sketch.Stroke("M8.300 1.200C8.700 3.700 12.700 5.300 12.700 9.600A4.700 4.900 0 0 1 3.300 9.600C3.300 7.600 4.300 6.500 5 5.300C5.700 6 6 6.600 6.200 7.200C7.600 5.700 8.300 3.700 8.300 1.200Z")).Also(k => k.Foreground = Say(tint, true)), top.Count > 0 ? $"{top[0].name}, busiest {top[0].share}% of the time" : "Nothing yet");
    }
    FrameworkElement Battery(Shell shell, BatteryInfo b)
    {
        var r = Readings.Battery(null)!; var now = $"{b.Percent:0}% now, {(b.Charging ? "charging" : b.OnAC ? "plugged in" : "not plugged in")}"; var tint = r.Past ? T.Warn : b.Health is < 75 ? Series("heat") : b.Health is < 85 ? Series("net") : Series("good"); var v = Ui.V(9);
        if (b.Health is double h) v.Children.Add(Said($"{h:0}%", "of its original capacity")); else v.Children.Add(Said($"{b.Percent:0}%", b.Charging ? "and charging" : b.OnAC ? "and plugged in" : "left"));
        if (b.Cycles is int c) { v.Children.Add(new BarTc(Math.Min(1, c / 1000.0), tint)); v.Children.Add(W($"{c} of about 1,000 charge cycles", 12, ink: Dim)); } else if (b.Health != null) v.Children.Add(new BarTc(b.Percent / 100, tint, r.Mark));
        if (b.Health != null) v.Children.Add(W(now, 12, r.Past ? FontWeights.SemiBold : FontWeights.Normal, r.Past ? Say(T.Warn) : Dim)); return GlanceCard("Battery", "battery", tint, v, () => VitalDetail.Show(shell, "battery"), say: now);
    }
    FrameworkElement Recent(HomePage h)
    {
        var tint = Series("mem"); var v = Ui.V(2);
        foreach (var f in HomePage.Recent.Take(4)) { var row = new DockPanel(); var when = W(f.When, 12, ink: Dim); when.VerticalAlignment = VerticalAlignment.Center; when.Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(when, Dock.Right); row.Children.Add(when); var i = Ui.FileIcon(f.Path, false, 17); i.Margin = new Thickness(0, 0, 9, 0); DockPanel.SetDock(i, Dock.Left); row.Children.Add(i); row.Children.Add(W(f.Name, 12).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); v.Children.Add(new Press(Part.Act, row, () => h.OpenRecent(f), $"{f.Name}, {f.When}") { Height = Up(26), Padding = new Thickness(6, 0, 6, 0), Margin = new Thickness(-6, 0, -6, 0), ToolTip = Platform.Tilde(f.Path) }); }
        if (HomePage.Recent.Count == 0) v.Children.Add(W("Files you open show up here.", 12, ink: Dim, wrap: true));
        if (HomePage.OldDownloads is var (count, bytes) && count > 0) v.Children.Add(Ui.Row(W($"{Fmt.Gb(bytes)} of downloads, unopened in 90 days", 12, ink: Dim, wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center), Button("Tidy Downloads", () => h.Shell.Go("tool:tidy"), false, null, true).Also(x => x.Margin = new Thickness(10, 0, 0, 0))).Also(r => r.Margin = new Thickness(0, 8, 0, 0)));
        return GlanceCard("Recent files", "document", tint, v);
    }

    // MARK: Jump to

    UIElement Jump(HomePage h)
    {
        var shell = h.Shell; Press To(string title, string icon, Action go) => new(Part.Tile, Ui.V(5, new KitIcon(Kit.Name(icon) ?? "folder", 19) { Foreground = Say(Accent, true) }, W(title, 12, FontWeights.Medium).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; })).Also(v => v.VerticalAlignment = VerticalAlignment.Center), go, title) { MinHeight = Up(62) * Look.Density, Padding = new Thickness(6, 8, 6, 8), ToolTip = title };
        var l = new List<UIElement>(); foreach (var n in Nav.Pinned) l.Add(To(n.Title, n.Icon, () => shell.Go(n.Route)).Also(p => p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open", () => shell.Go(n.Route)), Shell.Menu("Unpin", () => { Tools.Pin(n.Id, false); shell.Rebuild(); }) } }));
        foreach (var x in Nav.Places().Where(p => p.Section == "")) l.Add(To(x.Name, x.Icon, () => shell.Go(x.Route)).Also(p => FilesPage.Wire(p, x, shell))); return Ui.Grid(118 * Big, 12, l);
    }

    // MARK: Heart: a bedside monitor for the whole PC

    readonly List<string> raising = new(); DateTime ranked;
    UIElement Heart(HeartPage h)
    {
        var shell = h.Shell; var col = new StackPanel(); void In(UIElement e, double above) { ((FrameworkElement)e).Margin = new Thickness(0, above, 0, 0); col.Children.Add(e); }
        In(Title("Heart", $"One heartbeat for your whole {Pc}: processor, memory, heat, disk, and battery, read every 1.5 seconds. Your {Pc}'s hardware is at the bottom."), 0); In(Monitor_(), 18);
        In(Caps("What's raising it"), 22); In(new Live(() => Raising(h)), 9); In(new Live(() => Diagnosis(shell)), 14);
        In(new Live(() => { var v = new StackPanel(); if (h.Tips is { Count: > 0 } tips) v.Children.Add(Section("Try this", null, Rows(tips.Select(t => (UIElement)Item(Icon(t.Symbol, 15, AccentInk_), t.Title, t.Detail, t.ActionLabel != null ? Button(t.ActionLabel, () => t.Action?.Invoke(), false, null, true) : null, null, "plain"))))); return v; }, seconds: 6), 0);
        In(Caps($"Your {Pc}"), 24); In(W(Demo.On ? "12 cores, 3.8 GHz, Studio PC, Windows 11 Pro 25H2" : $"{Platform.Chip}, {Platform.Model}, {Platform.OSName}", 13, ink: Dim, wrap: true), 5); In(W("Click a card to see what's behind it.", 12, ink: Quiet), 3); In(Cards(shell, null), 12); In(h.Buttons(), 16); return Flow(col);
    }
    static readonly SolidColorBrush Lit = B(Color.FromRgb(0x9A, 0xA3, 0xAB));
    /// Black in light and dark: lead II at 25 mm a second, the last 90 seconds, and the number.
    FrameworkElement Monitor_()
    {
        TextBlock M(string t, double size, FontWeight? w = null, Brush? ink = null) => W(t, size, w, ink ?? Lit, mono: true); var pulse = Ui.Pulse(PulseSize.Heart); pulse.Height = 132; AutomationProperties.SetName(pulse, "Heart");
        var left = new StackPanel { Margin = new Thickness(18, 15, 18, 16), Children = { new Live(() => Ui.Row(M("ECG  II", 12, FontWeights.Medium, B(Glow(Vitals.Bpm))), M("×1  25 mm/s", 12))), pulse.Also(p => p.Margin = new Thickness(0, 6, 0, 6)), new Live(() => { var (low, high) = HeartPage.Lately90; return Ui.V(5, Ui.Row(M("HR, last 90 s", 11), M($"{low} to {high}", 11)), new SparkTc(Vitals.BpmHistory, 180, Glow(Vitals.Bpm)) { Height = 34 }); }) } };
        var right = new Live(() =>
        {
            var c = B(Glow(Vitals.Bpm)); var v = Ui.V(0, M("HR", 14, FontWeights.Bold, c), M($"{Vitals.Bpm:0}", 76, FontWeights.SemiBold, c).Also(t => { t.LineHeight = 80 * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; }), M("bpm", 13)); var end = Ui.V(2, M(Status.ToUpperInvariant(), 14, FontWeights.Bold, c), M($"HEALTH {HeartPage.Health}/100", 12)); end.VerticalAlignment = VerticalAlignment.Bottom;
            foreach (FrameworkElement e in v.Children.Cast<FrameworkElement>().Concat(end.Children.Cast<FrameworkElement>())) e.HorizontalAlignment = HorizontalAlignment.Right; AutomationProperties.SetName(v, $"{Vitals.Bpm:0} beats a minute, {Status.ToLowerInvariant()}. Health {HeartPage.Health} of 100."); return new Grid { Children = { v, end } };
        }) { Margin = new Thickness(18, 15, 30, 16) };
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(200 * Big) }); g.Children.Add(left); var rule = new Border { Background = B(Colors.White, 0.09) }; Grid.SetColumn(rule, 1); g.Children.Add(rule); Grid.SetColumn(right, 2); g.Children.Add(right);
        return new Border { Child = g, Background = Brushes.Black, BorderBrush = B(T.Dark ? T.Line : Colors.Black), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(16) };
    }
    /// The three apps working it hardest. They change places every 10 seconds at most, so a row doesn't move away as you reach for Quit.
    UIElement Raising(HeartPage h)
    {
        var v = Ui.V(10); var total = Math.Max(1.0, Vitals.Snap.MemTotal); var all = Vitals.RealApps; if (raising.Count == 0 || (DateTime.Now - ranked).TotalSeconds >= 10 || raising.Any(id => all.All(a => a.Id != id))) { raising.Clear(); raising.AddRange(all.OrderByDescending(a => a.Cpu / 100 + a.Memory / total).Take(3).Select(a => a.Id)); ranked = DateTime.Now; }
        foreach (var a in raising.Select(id => all.FirstOrDefault(a => a.Id == id)).OfType<AppUsage>())
        {
            var app = a; var vm = a.Id == Monitor.VmId; void Quit() { if (Demo.On) return; Monitor.Shared.Quit(app); h.Shell.Toast(vm ? "Shutting down WSL. Docker starts it again when it needs it." : $"Asked {app.Name} to quit"); }
            v.Children.Add(AppCard(Ui.AppIcon(a.ExePath, a.Name, 28), a.Name, $"{Fmt.Pct(a.Cpu)} processor, {Fmt.Ram(a.Memory)} memory, {a.Processes.Count} process{(a.Processes.Count == 1 ? "" : "es")}", Button(vm ? "Shut Down" : "Quit", Quit, false, null, false)).Also(c => c.ContextMenu = new ContextMenu { Items = { Shell.Menu("Quit", Quit), Shell.Menu("Show in Apps", () => h.Shell.Go("apps")) } }));
        }
        if (v.Children.Count == 0) v.Children.Add(new Box(Part.Card, W("Nothing you can quit is running.", 13, ink: Dim)));
        if (Vitals.Snap.SwapUsed > 2_000_000_000) v.Children.Add(AppCard(Icon("convert", 18, Say(Series("heat"), true)).Also(i => i.Width = 28), $"{Fmt.Mem(Vitals.Snap.SwapUsed)} of memory is on the disk", "It didn't fit. Only a restart clears it.", Button("Restart Settings", () => Platform.Open("ms-settings:windowsupdate-options"), false, null, false))); return v;
    }
    FrameworkElement AppCard(FrameworkElement icon, string name, string about, FrameworkElement end)
    {
        var d = new DockPanel(); icon.Margin = new Thickness(0, 0, 14, 0); icon.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(icon, Dock.Left); d.Children.Add(icon); end.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(end, Dock.Right); d.Children.Add(end); d.Children.Add(Ui.V(0, W(name, 14, FontWeights.SemiBold), W(about, 12, ink: Dim, wrap: true)).Also(x => x.VerticalAlignment = VerticalAlignment.Center)); return new Box(Part.Card, d) { Padding = new Thickness(14, 10, 12, 10) };
    }
    UIElement Diagnosis(Shell shell)
    {
        var driver = Vitals.Heart?.Driver?.Id; var c = Beat(Vitals.Bpm); var end = driver switch { "cpu" or "mem" => Button("See Apps", () => shell.Go("apps"), false, null, false), "disk" => Button("Free Up Space", () => shell.Go("clean"), false, null, false), _ => null };
        var d = new DockPanel { MinHeight = 30 }; var i = Icon(driver == null ? "ok" : "warning", 24, Say(driver == null ? c : c == Series("good") ? T.Busy : c, true)); i.Margin = new Thickness(2, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (end != null) { end.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(end, Dock.Right); d.Children.Add(end); } d.Children.Add(W(HeartPage.Sentence, 15, FontWeights.Medium, wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); return new Box(Part.Card, d) { Padding = new Thickness(14, 14, 14, 14) };
    }

    // MARK: The hardware, one card each

    /// A heading, a figure in its color, something drawn, and what's behind it. Press one to see more.
    FrameworkElement Stat(string title, Func<(Reading r, string value, FrameworkElement drawn, string note, string more)?> now, Action open)
    {
        Press p = null!; UIElement Now()
        {
            if (now() is not { } x) return new Border(); var c = Of(x.r); if (p != null) AutomationProperties.SetName(p, $"{title}, {x.value}. {x.note}"); if (p != null) p.ToolTip = x.r.Tip.Length > 0 ? x.r.Tip : null;
            return Ui.V(0, W(x.value, 26, FontWeights.Bold, Say(c, true)), new Border { Height = 40, Child = x.drawn, Margin = new Thickness(0, 6, 0, 8) }, W(x.note, 12, ink: Dim, wrap: true), x.more.Length > 0 ? W(x.more, 12, ink: Quiet, wrap: true) : null!);
        }
        var live = new Live(Now) { Margin = new Thickness(0, 5, 0, 0) }; p = new Press(Part.Tile, new StackPanel { Margin = new Thickness(16), Children = { Caps(title), live } }, open, title) { VerticalContentAlignment = VerticalAlignment.Top }; live.Refresh(); return p;
    }
    static FrameworkElement Middle(FrameworkElement e) { e.VerticalAlignment = VerticalAlignment.Center; return e; }
    UIElement Cards(Shell shell, HardwarePage? page)
    {
        void Detail(string id) => VitalDetail.Show(shell, id); var l = new List<UIElement>
        {
            Stat("Processor", () => { var r = Readings.Processor(null); return (r, r.Value, new SparkTc(Vitals.Cpu, 100, Of(r)) { Mark = r.Mark }, Demo.On ? "12 cores, 3.8 GHz" : Platform.Chip, r.Who); }, () => Detail("cpu")),
            Stat("Memory", () => { var r = Readings.Memory(null); var on = Vitals.Snap.SwapUsed; return (r, r.Value, new SparkTc(Vitals.Mem, 100, Of(r)) { Mark = r.Mark }, $"of {Fmt.Ram(Vitals.Snap.MemTotal)}{(on > 0 ? $", and {Fmt.Ram(on)} on disk" : "")}", r.Who); }, () => Detail("mem")),
            Stat("Network", () => { var n = Vitals.Snap; var r = new Reading("net", "Network", 0, null, false, false, Fmt.Rate(n.NetIn), "", "", "", null); return (r, $"\u2193 {Fmt.Rate(n.NetIn)}", new SparkTc(Vitals.NetIn, 0, Series("net")), $"\u2191 {Fmt.Rate(n.NetOut)} going out", Demo.On ? "Router 2 ms, internet 14 ms" : NetDetail.Summary); }, () => NetDetail.Show(shell)),
        };
        if (page?.Graphics != null) l.Add(Stat("Graphics", () => page.Graphics is { } r ? (r, r.Value, Middle(new BarTc(r.Fraction, Of(r))), r.Who.Length > 0 ? r.Who : "Nothing is using much", "") : null, () => shell.Go("tool:sensors")));
        if (Vitals.Snap.Battery != null) l.Add(Stat("Battery", () => { if (Readings.Battery(null) is not { } r || Vitals.Snap.Battery is not { } b) return null; return (r, r.Value, Middle(new BarTc(r.Fraction, Of(r), r.Mark)), r.Who, string.Join(", ", new[] { b.Health is double h ? $"Holds {h:0}% of what it did when new" : "", b.Cycles is int c ? $"{c} cycles" : "" }.Where(x => x.Length > 0))); }, () => Detail("battery")));
        l.Add(Stat("Heat", () => { var r = Readings.Heat(null); return (r, r.Value, r.Value == "Not shared" ? new Border() : Middle(new BarTc(r.Fraction, Of(r), r.Mark)), r.Who, $"{HeartPage.OnFor}. {HeartPage.Since}."); }, () => { if (page != null) shell.Go("tool:sensors"); else Detail("thermal"); }));
        l.Add(Stat("Disk", () => { var r = Readings.Storage("Disk", null); return (r, $"{r.Value} free", Middle(new BarTc(r.Fraction, Of(r), r.Mark)), $"of {Fmt.Gb(Vitals.Snap.DiskTotal)} on {(Demo.On ? "C:" : System.IO.Path.GetPathRoot(Places.Home)?.TrimEnd('\\'))}", r.Who); }, () => { if (page != null) shell.Go("tool:diskhealth"); else Detail("disk"); })); return new TilesTc(252, Gap, l);
    }
    UIElement Hardware(HardwarePage h)
    {
        var col = new StackPanel(); col.Children.Add(Title("Hardware", h.Sentence, Button("Drive Health", () => h.Shell.Go("tool:diskhealth"), false, null, false))); col.Children.Add(((FrameworkElement)Cards(h.Shell, h)).Also(c => c.Margin = new Thickness(0, 18, 0, 0)));
        col.Children.Add(new Adapt(narrow => { var a = Section("What's inside", null, h.Parts.Select(p => (UIElement?)Fact(p.name, p.value)).ToArray()); var b = Section("How it's held up", null, h.Wear.Select(p => (UIElement?)Fact(p.name, p.value)).ToArray()); if (narrow) return new StackPanel { Children = { a, b } }; var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Gap) }); g.ColumnDefinitions.Add(new ColumnDefinition()); Grid.SetColumn(b, 2); g.Children.Add(a); g.Children.Add(b); return g; }, 720 * Big)); return Flow(col);
    }

    // MARK: Free Up Space

    readonly HashSet<string> opened = new();
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; var col = new StackPanel(); col.Children.Add(Title("Free Up Space", "Copies apps keep are cleared now, and your apps make new ones. Your own files go to the Recycle Bin, with Undo, and that space comes back when it's emptied."));
        var bin = c.Groups.FirstOrDefault(t => t.Id == "trash" && c.Measured(t))?.Size ?? 0; var used = s.DiskUsedFraction; var hue = used > 0.9 ? T.Warn : used > 0.8 ? Series("heat") : Series("good");
        var ring = new Grid { Width = 120 * Math.Min(1.25, Big), Height = 120 * Math.Min(1.25, Big), Children = { new RingTc(used, hue, 12, bin / Math.Max(1.0, s.DiskTotal)), Ui.V(0, W(Fmt.Gb(s.DiskFree), 16, FontWeights.SemiBold).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center), W("free now", 12, ink: Dim).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)).Also(v => { v.VerticalAlignment = VerticalAlignment.Center; v.HorizontalAlignment = HorizontalAlignment.Center; }) }, ToolTip = bin > 0 ? $"{Fmt.Gb(s.DiskFree)} is free now. The faded part is what the Recycle Bin holds, {Fmt.Gb(bin)}." : null };
        var go = Button(c.ButtonText, c.ClearPicked, true, null, false); go.IsEnabled = c.CanClear; go.HorizontalAlignment = HorizontalAlignment.Left; go.Margin = new Thickness(0, 6, 0, 0); var sum = new DockPanel(); ring.Margin = new Thickness(4, 2, 26, 2); DockPanel.SetDock(ring, Dock.Left); sum.Children.Add(ring);
        sum.Children.Add(Ui.V(5, W(c.Headline, 20, FontWeights.SemiBold, wrap: true), W($"{CleanPage.Hint}{(c.PickedBytes > 0 ? $" {Fmt.Gb(c.PickedBytes)} is ticked." : "")}", 13, ink: Dim, wrap: true).Also(t => t.MaxWidth = 560), go).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); col.Children.Add(new Box(Part.Card, sum) { Padding = new Thickness(18), Margin = new Thickness(0, 18, 0, 18) });
        if (c.Done() is { } done) col.Children.Add(done); var groups = c.Groups; if (groups.Count > 0) col.Children.Add(Caps($"{groups.Count} suggestion{(groups.Count == 1 ? "" : "s")}").Also(t => t.Margin = new Thickness(0, 0, 0, 9)));
        foreach (var t in groups) col.Children.Add(Group(c, t)); if (groups.Count == 0 && c.AllMeasured) col.Children.Add(Empty("ok", "There's nothing to clear.", "Triage looks again when you come back.", Button("Look Again", c.Refresh, false, null, false))); if (Slot("clean.done", c) is { } extra) col.Children.Add(extra); return Flow(col);
    }
    FrameworkElement Group(CleanPage c, CleanTarget t)
    {
        var m = c.Measured(t); var open = opened.Contains(t.Id) && t.Parts.Count > 0; void Flip() { if (t.Parts.Count == 0) return; if (!opened.Add(t.Id)) opened.Remove(t.Id); c.RenderKeepingScroll(); }
        var g = new Grid { MinHeight = 44 * Look.Density, Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(32), new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(84 * Big), new GridLength(t.Parts.Count > 0 ? 40 * Big : 8) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int at) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, at); g.Children.Add(e); }
        Put(Tick(c.IsTicked(t), c.IsPartly(t), 18, () => c.Toggle(t), t.Title).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left), 0);
        var sub = c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail; Put(Ui.V(0, W(t.Title, 14, FontWeights.SemiBold, wrap: true), W(sub, 12, ink: c.IsPartly(t) ? AccentInk_ : Dim, wrap: true)).Also(v => { v.Margin = new Thickness(0, 0, 16, 0); v.Background = Brushes.Transparent; if (t.Parts.Count > 0) v.Hand(Flip); }), 1);
        Put(Tag(CleanPage.Standing(t), t.Id == "trash" ? "warn" : t.Safe ? "good" : "warm"), 2); Put(W(!m ? "Counting" : t.Size == 0 ? "Empty" : Fmt.Gb(t.Size), 14, FontWeights.SemiBold, m ? null : Dim).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right), 3); if (t.Parts.Count > 0) Put(IconButton(open ? "up" : "down", Flip, open ? "Hide what's in it" : "See what's in it", 11, false).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right), 4);
        g.ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } }; var card = new StackPanel { Children = { g } }; var box = new Box(Part.Card, card) { Padding = new Thickness(16, 9, 14, 9), Margin = new Thickness(0, 0, 0, 8) }; if (!open) return box;
        card.Children.Add(Hair().Also(x => x.Margin = new Thickness(0, 9, 0, 6))); card.Children.Add(Ui.Row(W($"{t.Parts.Count} thing{(t.Parts.Count == 1 ? "" : "s")}, biggest first", 12, FontWeights.SemiBold, Dim).Also(x => x.VerticalAlignment = VerticalAlignment.Center), t.Id == "trash" ? null : Ui.H(2, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))));
        foreach (var part in t.Parts.Take(300))
        {
            var p = part; var row = new DockPanel { MinHeight = Up(30), Background = Brushes.Transparent }; void End(FrameworkElement e, Dock at, Thickness gap) { e.VerticalAlignment = VerticalAlignment.Center; e.Margin = gap; DockPanel.SetDock(e, at); row.Children.Add(e); }
            End(Tick(c.PartPicked(t, p), false, 16, () => c.TogglePart(t, p), p.Name), Dock.Left, new Thickness(0, 0, 11, 0)); End(IconButton("send", () => Platform.Reveal(p.Path), "Show in File Explorer", 11, false), Dock.Right, default); End(W(Fmt.Gb(p.Size), 12, ink: Dim), Dock.Right, new Thickness(12, 0, 6, 0)); End(Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 17), Dock.Left, new Thickness(0, 0, 10, 0)); row.Children.Add(W(p.Name, 13).Also(x => { x.VerticalAlignment = VerticalAlignment.Center; x.ToolTip = p.Path; })); card.Children.Add(row);
        }
        if (t.Parts.Count > 300) card.Children.Add(W($"And {t.Parts.Count - 300:N0} smaller things, {Fmt.Gb(t.Parts.Skip(300).Sum(x => x.Size))}.", 12, ink: Dim)); return box;
    }

    // MARK: Apps: the whole PC on three cards, each split into who's using it

    UIElement WhoUses(Shell shell)
    {
        var s = Vitals.Snap; var apps = Vitals.Apps; double all = apps.Sum(a => a.Cpu), win = apps.Where(a => a.IsSystem).Sum(a => a.Cpu), held = Math.Min(apps.Where(a => !a.IsSystem).Sum(a => (double)a.Memory), s.MemUsed);
        Press One(string title, string value, string of, List<double> past, double max, string key, (string name, double size, string text) a, (string name, double size, string text) b, string tip, Action open)
        {
            var c = Series(key); var quiet = T.Dark ? Color.FromRgb(0x4A, 0x5B, 0x84) : Color.FromRgb(0xAE, 0xB7, 0xC3); var bar = new Grid { Height = 6, Margin = new Thickness(0, 9, 0, 8) }; var words = new WrapPanel(); foreach (var ((name, size, text), ink) in new[] { (a, c), (b, quiet) }) { bar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(size, 0.001), GridUnitType.Star), MinWidth = 4 }); var part = new Border { Background = B(ink), CornerRadius = new CornerRadius(3), Margin = new Thickness(0, 0, bar.Children.Count == 0 ? 2 : 0, 0) }; Grid.SetColumn(part, bar.ColumnDefinitions.Count - 1); bar.Children.Add(part); words.Children.Add(Ui.H(6, new Border { Width = 7, Height = 7, CornerRadius = new CornerRadius(4), Background = B(ink), VerticalAlignment = VerticalAlignment.Center }, W($"{name} {text}", 12, ink: Dim)).Also(h => h.Margin = new Thickness(0, 0, 14, 0))); }
            var n = Said(value, of); ((TextBlock)n).FontSize = 22 * Look.TextScale; ((System.Windows.Documents.Run)((TextBlock)n).Inlines.FirstInline).Foreground = Say(c, true); return new Press(Part.Tile, new StackPanel { Margin = new Thickness(14, 12, 14, 12), Children = { Ui.Row(Ui.V(0, Caps(title), n), new SparkTc(past, max, c) { Width = 84, Height = 28, VerticalAlignment = VerticalAlignment.Center }), bar, words } }, open, $"{title}, {value} {of}. {a.name} {a.text}, {b.name} {b.text}") { ToolTip = tip, VerticalContentAlignment = VerticalAlignment.Top };
        }
        return new TilesTc(224, 12, new UIElement[]
        {
            One("Processor", $"{all:0}%", "", Vitals.Cpu, 100, "cpu", ("Apps", all - win, $"{all - win:0}%"), ("Windows", win, $"{win:0}%"), "Windows is its services, drivers, and short jobs.", () => VitalDetail.Show(shell, "cpu")), One("Memory", Fmt.Ram(s.MemUsed), $"of {Fmt.Ram(s.MemTotal)}", Vitals.Mem, 100, "mem", ("Apps", held, Fmt.Ram(held)), ("Windows", s.MemUsed - held, Fmt.Ram(s.MemUsed - held)), "Windows is its services, drivers, and kernel, and shared memory that belongs to no one app.", () => VitalDetail.Show(shell, "mem")),
            One("Network", Fmt.Rate(s.NetIn + s.NetOut), "", Vitals.NetIn, 0, "net", ("Down", s.NetIn, Fmt.Rate(s.NetIn)), ("Up", s.NetOut, Fmt.Rate(s.NetOut)), $"Everything coming in and going out of this {Pc}.", () => NetDetail.Show(shell)),
        });
    }

    // MARK: Tools

    UIElement Hub(ToolsHub t)
    {
        var find = Ui.Field(t.Query, "Find a tool", 220); Aid.SetSign(find, "search"); var grid = new Live(() =>
        {
            var v = new StackPanel(); var groups = t.Groups; if (groups.Count == 0) return Empty("tools", "No tool by that name.", "Try what you want done: rename, space, internet.", null); var pinned = Tools.Favorites;
            foreach (var (name, tools) in groups) { v.Children.Add(Caps(name).Also(x => x.Margin = new Thickness(0, v.Children.Count == 0 ? 18 : 22, 0, 10))); v.Children.Add(Ui.Grid(224 * Big, Gap, tools.Select(x => (UIElement)ToolCard(x.Symbol, x.Title, x.Blurb, () => t.Open(x), pinned.Contains(x.Id) && x.Id != "clean").Also(c => c.ContextMenu = t.MenuFor(x))))); } return v;
        }, onTick: false);
        find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        return Flow(new StackPanel { Children = { Title("Tools", $"{Tools.All.Length} tools, grouped by what you're trying to do. Right-click one to pin it to the bar on the left.", find), grid } });
    }
}
