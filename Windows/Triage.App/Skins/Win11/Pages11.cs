using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class Win11Skin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), FilesPage { OnPhone: false } f => Files(f), AppsPage a => Apps(a), ToolsHub t => ToolsPage(t), _ => base.Takeover(page) };
    static readonly HashSet<string> later = new(); static string seen = "heart";
    static void Free(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; }

    // MARK: Home

    public override UIElement Home(HomePage h)
    {
        var col = new StackPanel(); Press more = null!; more = Square("more", () => { var m = new ContextMenu(); foreach (var a in h.Actions) { var x = a; m.Items.Add(Shell.Menu(a.Title, () => x.Act(more))); } Nav.Open(more, m); }, "Speed Up, Free Up Space, Volume, and Sleep");
        var date = Ui.H(8, W($"{Vitals.Now:dddd, MMMM d}", 14, false, Dim).Also(t => t.VerticalAlignment = VerticalAlignment.Center), more); col.Children.Add(Title(HomePage.Greeting, Needs.Count == 0 ? h.Sentence : $"{Vitals.Computer} is on. {Needs.Sentence}", date.Also(d => d.Margin = default)));
        foreach (var n in h.Waiting.Where(n => !later.Contains(n.Id))) { var x = n; col.Children.Add(NeedRow(n with { Later = n.Later ?? (() => { later.Add(x.Id); h.Render(); }) }).Also(e => e.Margin = new Thickness(0, 12, 0, 0))); }
        if (h.Notices() is { Count: > 0 } news) col.Children.Add(Rows(news).Also(e => e.Margin = new Thickness(0, 12, 0, 0)));
        col.Children.Add(Vital(h).Also(e => e.Margin = new Thickness(0, 12, 0, 0))); if (Slot("home", h) is FrameworkElement extra) { extra.Margin = new Thickness(0, 12, 0, 0); col.Children.Add(extra); }
        col.Children.Add(Heading("At a glance").Also(t => t.Margin = new Thickness(0, 18, 0, 8))); var cards = Glances(h); col.Children.Add(new Adapt(slim =>
        {
            foreach (var c in cards) Free(c); var g = new Grid { Margin = new Thickness(-6, -6, -6, -6) }; var across = slim ? 2 : cards.Count; for (var i = 0; i < across; i++) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(slim ? 1 : i == 2 ? 0.9 : i == 3 ? 1.16 : 1, GridUnitType.Star) });
            for (var i = 0; i < cards.Count; i++) { if (i % across == 0) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); cards[i].Margin = new Thickness(6); Grid.SetColumn(cards[i], i % across); Grid.SetRow(cards[i], i / across); g.Children.Add(cards[i]); } return g;
        }, 860 * Big)); return Flow(col);
    }

    /// Pick a reading at the left, see its graph at the right.
    FrameworkElement Vital(HomePage h)
    {
        var line = Ui.Pulse(PulseSize.Big); var list = new StackPanel { Margin = new Thickness(0, 3, 0, 3) }; var show = new Border { Padding = new Thickness(20, 14, 20, 12) }; Live? top = null, foot = null, thumbs = null;
        List<Reading> All() { var l = new List<Reading?>(); if (HomePage.Shown("home.storage")) l.Add(Readings.Storage("Storage", () => h.Shell.Go("clean"))); if (HomePage.Shown("home.memory")) l.Add(Readings.Memory(() => { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); })); l.Add(Readings.Processor(() => { Store.Set("apps.sort", "cpu"); h.Shell.Go("apps"); })); if (HomePage.Shown("home.battery")) l.Add(Readings.Battery(() => VitalDetail.Show(h.Shell, "battery"))); return l.OfType<Reading>().ToList(); }
        Reading? Now() => All().FirstOrDefault(r => r.Id == seen); string Under(Reading r) => r.Id switch { "disk" => $"{r.Value} {r.Of}", "mem" => Short(r) + " used", "cpu" => $"{r.Value} busy{(Vitals.Degrees is double d ? $", {d:0} °C" : "")}", _ => $"{r.Value}, {char.ToLowerInvariant(r.Who[0])}{r.Who[1..]}" };
        Press Row(string id, string title, string under, UIElement picture, Color c)
        {
            var box = new Border { Width = 60, Height = 36, BorderBrush = B(c), BorderThickness = new Thickness(One), CornerRadius = new CornerRadius(2), Background = T.Dark ? B(Color.FromArgb(46, 0, 0, 0)) : Brushes.White, Child = picture, Margin = new Thickness(0, 0, 12, 0), SnapsToDevicePixels = true }; var d = new DockPanel(); DockPanel.SetDock(box, Dock.Left); d.Children.Add(box); d.Children.Add(Ui.V(0, W(title), W(under, 12, false, Dim)).Also(v => v.VerticalAlignment = VerticalAlignment.Center));
            return new Press(Part.Row, d, () => { seen = id; Fill(); }, $"{title}, {under}") { On = seen == id, MinHeight = 56, Margin = new Thickness(4, 1, 4, 1), Padding = new Thickness(12, 0, 8, 0), Cursor = Cursors.Arrow, Kind = System.Windows.Automation.Peers.AutomationControlType.ListItem };
        }
        void Fill()
        {
            thumbs?.Refresh(); Free(line); var r = Now(); if (r == null) seen = "heart"; var d = new DockPanel(); top = new Live(() => { var x = Now(); return Ui.Row(Ui.V(0, W(x?.Name ?? "Heart", 14, true), W(x != null ? Dot(x.Who) : $"One heartbeat for your whole PC. {(BpmWord.Level(Vitals.Bpm) == 0 ? "Nothing is raising it." : HeartPage.Sentence)}", 12, false, Dim, true)), W(x != null ? Short(x) : $"{Vitals.Bpm:0} bpm", 28, true).Also(t => t.VerticalAlignment = VerticalAlignment.Bottom)); }) { Margin = new Thickness(0, 0, 0, 10) };
            foot = new Live(() =>
            {
                var x = Now(); var v = Vitals.Snap; var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); var u = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1 }; void Put(string n, string say) => u.Children.Add(Ui.V(0, W(n, 12, false, Dim), W(say, 18)));
                Put("Processor", $"{v.Cpu:0}%"); Put("Memory", $"{v.MemFraction * 100:0}%"); if (Vitals.Degrees is double t) Put("Heat", $"{t:0} °C"); Put("Disk", $"{v.DiskUsedFraction * 100:0}% full"); if (v.Battery is { } b) Put("Battery", $"{b.Percent:0}%"); g.Children.Add(u);
                var go = Btn(x == null ? "Open Heart" : x.Id == "disk" ? "Free Up Space" : x.Id == "battery" ? "See battery" : "Open Apps", x?.Open ?? (() => h.Shell.Go("heart"))); go.Margin = new Thickness(12, 0, 0, 4); go.VerticalAlignment = VerticalAlignment.Bottom; Grid.SetColumn(go, 1); g.Children.Add(go); g.SizeChanged += (_, e) => go.Visibility = e.NewSize.Width < 470 * Big ? Visibility.Collapsed : Visibility.Visible; return g;      // the graph opens the same page
            }) { Margin = new Thickness(0, 14, 0, 0) };
            DockPanel.SetDock(top, Dock.Top); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(top); d.Children.Add(foot); FrameworkElement graph; if (r == null) { graph = new Live(() => new Border()); graph = new Plot11(this, line, Beat(Vitals.Bpm)) { Cursor = Cursors.Hand, ToolTip = "Open Heart" }; graph.MouseLeftButtonUp += (_, _) => h.Shell.Go("heart"); } else graph = new Live(() => Now() is { } x ? new Plot11(this, new Trend11(Past(x), Hue(x), 6), Hue(x)) { ToolTip = TopSays(x) } : new Border()) { VerticalContentAlignment = VerticalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch }; graph.MinHeight = 148; d.Children.Add(graph); show.Child = d;
        }
        thumbs = new Live(() => { var v = new StackPanel(); v.Children.Add(Row("heart", "Heart", Vitals.Word, Sym("heart", 20, B(Beat(Vitals.Bpm))), Beat(Vitals.Bpm))); foreach (var r in All()) v.Children.Add(Row(r.Id, r.Name, Under(r), new Trend11(Past(r), Hue(r)), Hue(r)).Also(p => p.ToolTip = TopSays(r))); return v; }); list.Children.Add(thumbs); Fill();
        var g = new Grid { MinHeight = 294 }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(248 * (1 + (Big - 1) * 0.6)) }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.Children.Add(new Border { BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, One, 0), Child = list, SnapsToDevicePixels = true }); Grid.SetColumn(show, 1); g.Children.Add(show); return new Box(Part.Card, g) { Padding = new Thickness(One) };
    }

    List<FrameworkElement> Glances(HomePage h)
    {
        var o = new List<FrameworkElement>(); var day = HomePage.Day(); void Add(string icon, string title, Action open, FrameworkElement inside, double under = 8)
        {
            var head = new Press(Part.Link, Ui.H(8, Sym(icon, 16, B(T.Ink)), W(title)), open, title) { Padding = new Thickness(0), HorizontalAlignment = HorizontalAlignment.Left, HorizontalContentAlignment = HorizontalAlignment.Left, Cursor = Cursors.Hand }; foreach (FrameworkElement e in ((StackPanel)head.Content).Children) e.VerticalAlignment = VerticalAlignment.Center; inside.Margin = new Thickness(0, under, 0, 0); var d = new DockPanel(); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); d.Children.Add(inside); o.Add(new Box(Part.Card, d) { Padding = new Thickness(16, 15, 16, 14), MinHeight = 176 });
        }
        if (HomePage.Shown("home.screentime"))
        {
            var v = Ui.V(0, W(day.Screen >= 60 ? Fmt.Span(day.Screen) : "Starting now", 20, true)); var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); foreach (var a in day.Apps.Take(4)) { var g = new Grid { Margin = new Thickness(0, 6, 0, 0) }; foreach (var w in new[] { new GridLength(1.6, GridUnitType.Star), new GridLength(1, GridUnitType.Star), new GridLength(46 * Big) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); g.Children.Add(W(a.Name, 12).Also(t => t.Margin = new Thickness(0, 0, 8, 0))); var bar = Bar(a.Secs / most, Accent); bar.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(bar, 1); g.Children.Add(bar); var n = W(Fmt.Span(a.Secs), 12, false, Dim); n.HorizontalAlignment = HorizontalAlignment.Right; Grid.SetColumn(n, 2); g.Children.Add(n); v.Children.Add(g); } Add("forgotten", "Screen time, last 24 hours", () => h.Shell.Go("tool:history"), v);
            var big = W("", 20, true); big.Inlines.Add(new Run($"{day.Average:0} bpm ")); big.Inlines.Add(new Run("on average") { FontSize = 12 * Look.TextScale, FontWeight = FontWeights.Normal, FontFamily = Font, Foreground = Dim }); Add("heart", "Heart, last 24 hours", () => h.Shell.Go("tool:history"), Ui.V(0, big, new Trend11(day.Heart.Select(p => Math.Clamp(p.bpm / 120, 0, 1)).ToList(), Beat(60)) { Height = 54, Margin = new Thickness(0, 4, 0, 2) }, Ui.Row(W($"{Vitals.Now:h:mm tt}", 12, false, Dim), W("Now", 12, false, Dim)), W($"Highest: {day.High:0}{(day.HighAt is DateTime at ? $" at {at:h:mm tt}" : "")}", 12, false, Dim)));
        }
        { var old = HomePage.OldDownloads is { count: > 0 } x ? x : ((int count, double bytes)?)null; var d = new DockPanel(); var b = Btn("Tidy Downloads", () => h.Shell.Go("tool:tidy")); b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 8, 0, 0); DockPanel.SetDock(b, Dock.Bottom); d.Children.Add(b); d.Children.Add(Ui.V(2, W(old is { } y ? Fmt.Gb(y.bytes) : "All tidy", 20, true), W(old is { } z ? $"{z.count:N0} files you haven't opened in 90 days." : "Nothing old is waiting there.", 14, false, Dim, true))); Add("download", "Downloads", () => h.Shell.Go("place:" + (Demo.On ? Demo.Downloads : Places.Downloads)), d); }
        if (HomePage.Shown("home.recent")) { var v = new StackPanel(); foreach (var f in HomePage.Recent.Take(4)) { var x = f; var d = new DockPanel { Height = Up(32) }; var i = FileIcon(f.Path, Pane.KindOf(f.Name), false, 20); i.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var w = W(f.When, 12, false, Dim); w.VerticalAlignment = VerticalAlignment.Center; w.Margin = new Thickness(8, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(W(f.Name).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); v.Children.Add(new Press(Part.Icon, d, () => h.OpenRecent(x), f.Name) { HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(6, 0, 6, 0), Margin = new Thickness(-6, 0, -6, 0), ToolTip = f.Path, Cursor = Cursors.Arrow }); } if (v.Children.Count == 0) v.Children.Add(W("Files you open show up here.", 14, false, Dim, true)); Add("history", "Recent files", () => h.Shell.Go("files"), v, 4); }
        return o;
    }

    // MARK: Heart

    static readonly HashSet<string> open = new();
    UIElement Heart(HeartPage h)
    {
        var col = new StackPanel(); col.Children.Add(Title("Heart", "One heartbeat for your whole PC: processor, memory, heat, disk, and battery.", Btn("Health History", () => h.Shell.Go("tool:history"), icon: "history")));
        var line = Ui.Pulse(PulseSize.Heart); var words = new Live(() => { var d = new DockPanel(); var low = Ui.V(0, W($"Health {HeartPage.Health} of 100", 12, false, Dim), W(HeartPage.OnFor, 12, false, Dim)); DockPanel.SetDock(low, Dock.Bottom); d.Children.Add(low); d.Children.Add(Ui.V(0, W(Vitals.Word, 14, false, BpmWord.Level(Vitals.Bpm) == 0 ? null : B(Beat(Vitals.Bpm))), W($"{Vitals.Bpm:0}", 68, true).Also(t => t.Margin = new Thickness(-3, 0, 0, 0)), W("beats a minute", 14, false, Dim))); return d; }) { VerticalContentAlignment = VerticalAlignment.Stretch, Width = 150 * Big };
        var row = new DockPanel(); DockPanel.SetDock(words, Dock.Left); row.Children.Add(words); row.Children.Add(new Plot11(this, line, Beat(Vitals.Bpm)) { MinHeight = 158, Margin = new Thickness(20, 0, 0, 0) }); col.Children.Add(new Box(Part.Card, row) { Padding = new Thickness(17, 14, 16, 14), Margin = new Thickness(0, 12, 0, 0) }); col.Children.Add(Heading("What's driving it").Also(t => t.Margin = new Thickness(0, 16, 0, 8)));
        Live list = null!; list = new Live(() => { var v = new StackPanel(); foreach (var r in h.Lines) { var x = r; var on = open.Contains(r.Id); v.Children.Add(Expander(Card68(r, Dot(r.Who), Short(r), new Glyph11(on ? "up" : "down")), $"{r.Name}, {r.Value} {r.Of}. {r.Who}", () => { if (!open.Remove(x.Id)) open.Add(x.Id); list.Refresh(); }, on ? Inside(h, r) : null)); } return v; }); col.Children.Add(list);
        col.Children.Add(new Live(() => { var t = h.Tips; return t.Count == 0 ? new Border() : Section("Try this", null, Rows(t.Select(x => (UIElement?)Item(Sym(Kit.Name(x.Symbol) ?? "info", 20), x.Title, x.Detail, x.ActionLabel != null ? Btn(x.ActionLabel, () => x.Action?.Invoke()) : null, null, "plain")))); }, 6)); if (Slot("heart.foot", h) is FrameworkElement extra) { extra.Margin = new Thickness(0, 16, 0, 0); col.Children.Add(extra); } return Flow(col);
    }
    /// A card that opens in place.
    FrameworkElement Expander(UIElement head, string say, Action flip, IEnumerable<UIElement>? inside)
    {
        var p = new Press(inside == null ? Part.Line : Part.Act, head, flip, say) { Padding = inside == null ? new Thickness(16, 0, 16, 0) : new Thickness(16 - One, 0, 16 - One, 0), HorizontalContentAlignment = HorizontalAlignment.Stretch, Cursor = Cursors.Arrow }; if (inside == null) { p.Margin = new Thickness(0, 0, 0, 4); return p; } var v = new StackPanel { Children = { p } }; foreach (var e in inside) v.Children.Add(new Border { Child = e, Background = K("card2"), BorderBrush = K("cardLine"), BorderThickness = new Thickness(0, One, 0, 0), Padding = new Thickness(51, 0, 15, 0), MinHeight = 44, SnapsToDevicePixels = true }); return new Box(Part.Card, v) { Padding = new Thickness(One), Margin = new Thickness(0, 0, 0, 4) };
    }
    IEnumerable<UIElement> Inside(HeartPage h, Reading r)
    {
        FrameworkElement Say(string words, UIElement? right) => Ui.Row(W(words, 14, wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center), right).Also(d => d.MinHeight = 52);
        if (r.Id is "cpu" or "mem" or "hot") foreach (var a in Vitals.RealApps.OrderByDescending(a => r.Id == "mem" ? a.Memory : a.Cpu).Take(3)) { var x = a; var row = Ui.H(12, AppIcon(a.ExePath, a.Name, 16), W(a.Name)); foreach (FrameworkElement e in row.Children) e.VerticalAlignment = VerticalAlignment.Center; yield return Ui.Row(row, Ui.H(16, W(r.Id == "mem" ? Fmt.Ram(a.Memory) : $"{a.Cpu:0}%").Also(t => t.VerticalAlignment = VerticalAlignment.Center), Btn("Quit", () => { Monitor.Shared.Quit(x); h.Shell.Toast($"Asked {x.Name} to quit"); }))).Also(d => { d.MinHeight = 52; row.VerticalAlignment = VerticalAlignment.Center; }); }
        if (r.Id == "disk") yield return Say(Leftovers.Total is double t and > 5e8 ? $"{Fmt.Gb(t)} could go." : "See what could go.", Btn("Free Up Space", () => h.Shell.Go("clean"))); if (r.Id == "hot") yield return Say("Every sensor and fan this PC shares.", Btn("Temperatures and Fans", () => h.Shell.Go("tool:sensors"))); yield return Say(r.Tip.Length > 0 ? r.Tip : "The last minute and a half, and what it means.", Btn("See more", r.Open!));
    }

    // MARK: Free Up Space

    static readonly HashSet<string> shown = new();
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; double all = Math.Max(1, s.DiskTotal), free = s.DiskFree, tick = c.PickedBytes, could = Math.Max(0, c.Total - tick), stay = Math.Max(0, all - free - c.Total); var picked = c.PickedTargets; var col = new StackPanel(); col.Children.Add(Title("Free Up Space", "Tick what you want gone. Your own files go to the Recycle Bin first, so you can undo it."));
        if (c.Done() is FrameworkElement done) { done.Margin = new Thickness(0, 12, 0, 0); col.Children.Add(done); }
        var seg = new Grid { Height = 8, Margin = new Thickness(0, 12, 0, 10) }; var keys = new WrapPanel(); var parts = new (string n, double v, Color k)[] { ("Staying", stay, C("processor")), ("Ticked to go", tick, C("heat")), ("Could also go", could, C("storage")), ("Free", free, T.Track) }.Where(p => p.v > 0).ToList();
        for (var i = 0; i < parts.Count; i++) { var (n, v, k) = parts[i]; seg.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(v, GridUnitType.Star), MinWidth = 4 }); double a = i == 0 ? 4 : 0, b = i == parts.Count - 1 ? 4 : 0; var piece = new Border { Background = B(k), CornerRadius = new CornerRadius(a, b, b, a), Margin = new Thickness(i == 0 ? 0 : 1, 0, 0, 0), ToolTip = $"{n}, {Fmt.Gb(v)}" }; Grid.SetColumn(piece, i); seg.Children.Add(piece); keys.Children.Add(Ui.H(6, new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(2), Background = B(k), VerticalAlignment = VerticalAlignment.Center }, W($"{n} {Fmt.Gb(v)}", 12, false, Dim)).Also(x => x.Margin = new Thickness(0, 0, 20, 0))); }
        col.Children.Add(new Box(Part.Card, Ui.V(0, Ui.Row(W($"{Fmt.Gb(free)} free of {Fmt.Gb(all)}", 14, true), Link("See what's using it", () => c.Shell.Go("tool:diskmap")).Also(l => { l.Height = 24 * Big; l.Margin = new Thickness(0, -2, -8, -2); })), seg, keys)) { Padding = new Thickness(17, 17, 17, 15), Margin = new Thickness(0, 16, 0, 0) });
        var usual = c.Groups.Where(t => t.Id != "trash").ToList(); var full = usual.Count > 0 && usual.All(c.IsTicked); var bar = new DockPanel { MinHeight = 48, Margin = new Thickness(17, 8, 0, 8) }; var tickAll = Tick(full && !usual.Any(c.IsPartly), picked.Count > 0 && !(full && !usual.Any(c.IsPartly)), 20, () => c.TickAll(!full), "Tick all but the Recycle Bin"); tickAll.ToolTip = "Tick all but the Recycle Bin"; tickAll.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(tickAll, Dock.Left); bar.Children.Add(tickAll);
        var go = Ui.H(8, Btn("Look again", c.Refresh), Btn(tick > 0 && c.Working == null ? $"Free up {Fmt.Gb(tick)}" : c.ButtonText, c.ClearPicked, true).Also(b => b.IsEnabled = c.CanClear)); go.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(go, Dock.Right); bar.Children.Add(go); bar.Children.Add(W(c.Working ?? (c.AllMeasured && c.Total == 0 ? "There's nothing to clear." : $"{picked.Count} of {c.Groups.Count} ticked, {Fmt.Gb(tick)} of {Fmt.Gb(c.Total)}")).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); col.Children.Add(bar);
        foreach (var t in c.Groups)
        {
            var x = t; var on = shown.Contains(t.Id); var can = t.Parts.Count > 0; var g = new Grid { MinHeight = 66, Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(36), new GridLength(40), new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(92 * Big), new GridLength(40) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int i, bool r = false) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = r ? HorizontalAlignment.Right : HorizontalAlignment.Left; Grid.SetColumn(e, i); g.Children.Add(e); }
            Put(Tick(c.IsTicked(t), c.IsPartly(t), 20, () => c.Toggle(x), t.Title), 0); Put(Sym(t.Id switch { "backups" => "phone", "downloads" => "download", "trash" => "trash", _ when t.Safe => "apps", _ => "folder" }, 20), 1); Put(Ui.V(0, W(t.Title), W(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Id == "trash" ? "Emptying it erases these files for good." : t.Detail, 12, false, Dim, true)).Also(v => v.Margin = new Thickness(0, 6, 12, 7)), 2);
            Put(t.Id == "trash" ? Tag("Can't be undone", "warm") : t.Safe ? Tag("Safe to remove", "good") : Tag("Your call", "warm"), 3); Put(W(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting"), 4, true); if (can) Put(new Glyph11(on ? "up" : "down"), 5, true);
            var card = Expander(g, $"{t.Title}, {Fmt.Gb(t.Size)}", () => { if (!can) { c.Toggle(x); return; } if (!shown.Remove(x.Id)) shown.Add(x.Id); c.RenderKeepingScroll(); }, on && can ? Files0(c, t) : null); var m = new ContextMenu(); m.Items.Add(Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(x))); card.ContextMenu = m; col.Children.Add(card);
        }
        if (Slot("clean.done", c) is { } extra) col.Children.Add(extra); return Flow(col);
    }
    IEnumerable<UIElement> Files0(CleanPage c, CleanTarget t)
    {
        yield return Ui.H(4, Link("Tick all", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("Untick all", () => c.SetParts(t, new()))).Also(h => { h.Margin = new Thickness(-8, 0, 0, 0); h.VerticalAlignment = VerticalAlignment.Center; });
        foreach (var p in t.Parts.Take(200)) { var q = p; var d = new DockPanel { MinHeight = 43, ToolTip = p.Path, Background = Brushes.Transparent }; var k = Tick(c.PartPicked(t, p), false, 20, () => c.TogglePart(t, q), p.Name); k.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(k, Dock.Left); d.Children.Add(k); var i = FileIcon(p.Path, Pane.KindOf(p.Path), !Demo.On && System.IO.Directory.Exists(p.Path), 16); i.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var end = Ui.H(8, Link("Show", () => Platform.Reveal(q.Path)), W(Fmt.Gb(p.Size)).Also(w => { w.MinWidth = 72 * Big; w.TextAlignment = TextAlignment.Right; w.VerticalAlignment = VerticalAlignment.Center; })); end.Margin = new Thickness(12, 0, 28, 0); DockPanel.SetDock(end, Dock.Right); d.Children.Add(end); d.Children.Add(W(p.Name).Also(w => w.VerticalAlignment = VerticalAlignment.Center)); yield return d; }
        if (t.Parts.Count > 200) yield return W($"And {t.Parts.Count - 200:N0} smaller things, {Fmt.Gb(t.Parts.Skip(200).Sum(p => p.Size))}.", 12, false, Dim).Also(w => w.VerticalAlignment = VerticalAlignment.Center);
    }

    // MARK: Files

    public override Col[] FileColumns { get; } = { new("", 34), new("Name", 0, "name"), new("Date modified", 124, "date"), new("Type", 108, "kind"), new("Size", 84, "size", true) };
    static string Group(Item i, string sort) { if (sort == "kind") return Kinds.Say(i.Kind); if (sort == "size") return i.Dir ? "Folders" : i.Size switch { >= 1_000_000_000 => "Over 1 GB", >= 100_000_000 => "Over 100 MB", >= 1_000_000 => "Over 1 MB", _ => "Small" }; var d = (Vitals.Now.Date - i.Modified.Date).Days; return d <= 0 ? "Today" : d == 1 ? "Yesterday" : i.Modified.Month == Vitals.Now.Month && d < 31 ? "Earlier this month" : d < 90 ? "Lately" : "A long time ago"; }
    public override UIElement? FileGroup(Item? before, Item it, string sort)
    {
        if (sort == "name" || it.Path.Length <= 3) return null; var g = Group(it, sort); if (before != null && Group(before, sort) == g) return null; var n = (TriageApplication.Current?.Main?.Page as FilesPage)?.Active.Shown.Count(i => Group(i, sort) == g); var h = Ui.H(8, W(g, 14, true), n is int k ? W($"{k:N0}", 14, false, Dim) : null!); h.Height = Up(32); h.Margin = new Thickness(12, 0, 0, 0); foreach (FrameworkElement e in h.Children) e.VerticalAlignment = VerticalAlignment.Center; return h;
    }
    UIElement Files(FilesPage f)
    {
        var whole = new DockPanel(); var two = f.Panes.Count > 1; var p = f.Active; var drives = p.Dir == "::drives"; void Top(FrameworkElement e) { DockPanel.SetDock(e, Dock.Top); whole.Children.Add(e); }
        FrameworkElement Way(Pane q, bool bold)
        {
            var w = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; var l = FilesPage.Crumbs(q.Dir); if (l.Count > 4) l = l.Skip(l.Count - 4).ToList(); foreach (var ((n, to), i) in l.Select((x, i) => (x, i))) { var end = i == l.Count - 1; if (i > 0) w.Children.Add(new Glyph11("right", 12).Also(g => g.SetValue(TextElement.ForegroundProperty, Dim))); w.Children.Add(new Press(Part.Icon, W(n, 14, end && bold, end ? null : Dim), () => q.Go(to), n) { Height = 28, Padding = new Thickness(6, 0, 6, 0), VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow }); } return w;
        }
        var find = Ui.Field(p.Filter, "Filter this folder"); Aid.SetSign(find, "search"); find.Width = 232; find.VerticalAlignment = VerticalAlignment.Center; find.TextChanged += (_, _) => f.Filter(f.ActiveIndex, find.Text); var up = Square("arrow", p.Up, "Up one folder (Backspace)"); up.IsEnabled = !drives; up.Margin = new Thickness(0, 0, 4, 0); var address = new DockPanel { Height = 52, Margin = new Thickness(16, 0, 12, 0) }; DockPanel.SetDock(up, Dock.Left); DockPanel.SetDock(find, Dock.Right); address.Children.Add(up); address.Children.Add(find); address.Children.Add(Way(p, true)); Top(address);

        var bar = new DockPanel { Height = 47, LastChildFill = false }; void Add(FrameworkElement e, bool right = false) { DockPanel.SetDock(e, right ? Dock.Right : Dock.Left); e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(0, 0, 2, 0); bar.Children.Add(e); }
        Press Do(string icon, string words, Action<FrameworkElement> act, string tip, bool arrow = false, bool on = false) { var h = Ui.H(8, icon == "sort" ? new Glyph11("sort") : Sym(icon), W(words)); if (arrow) h.Children.Add(new Glyph11("down", 12)); foreach (FrameworkElement e in h.Children) e.VerticalAlignment = VerticalAlignment.Center; Press b = null!; b = new Press(Part.Icon, h, () => act(b), words) { Height = 32, Padding = new Thickness(10, 0, 10, 0), On = on, ToolTip = tip, Cursor = Cursors.Arrow }; return b; } FrameworkElement Split() => new Border { Width = One, Height = 20, Background = B(T.Line), SnapsToDevicePixels = true }.Also(e => { });
        ContextMenu Pick(IEnumerable<(string name, bool on, Action act)> l) { var m = new ContextMenu(); foreach (var (n, on, act) in l) { var i = Shell.Menu(n, act); i.IsCheckable = true; i.IsChecked = on; m.Items.Add(i); } return m; }
        var many = Ui.H(2); Add(Do("add", "New", _ => f.NewFolder(p), "New folder (Ctrl+Shift+N)").Also(b => b.IsEnabled = !drives)); Add(Split()); Add(many); Add(Split()); Add(Do("sort", "Sort", b => Nav.Open(b, Pick(new[] { ("name", "Name"), ("date", "Date modified"), ("kind", "Type"), ("size", "Size") }.Select(x => (x.Item2, p.Sort == x.Item1, (Action)(() => f.SortBy(p, x.Item1)))))), "Sort", true)); Add(Do("list", "View", b => Nav.Open(b, Pick(new[] { ("list", "List"), ("icons", "Grid"), ("columns", "Columns") }.Select(x => (x.Item2, p.View == x.Item1, (Action)(() => f.Show(p, x.Item1)))))), "View", true)); Press more = null!; more = Square("more", () => Nav.Open(more, f.More(p)), "More"); Add(more); Add(Do("preview", "Preview", _ => f.TogglePreview(), "Preview (Alt+P)", on: f.PreviewOn), true); Add(Do("panes", "Two panes", _ => f.ToggleSplit(), "Another folder beside this one", on: two), true);
        Top(new Border { Child = bar, Padding = new Thickness(12, 0, 10, 0), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, One), SnapsToDevicePixels = true });

        var foot = new Border { Height = 32, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, One, 0, 0), Padding = new Thickness(16, 0, 8, 0), SnapsToDevicePixels = true }; DockPanel.SetDock(foot, Dock.Bottom); whole.Children.Add(foot); var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); whole.Children.Add(g); var lists = new Grid(); g.Children.Add(lists);
        for (var i = 0; i < f.Panes.Count; i++)
        {
            var n = i; var q = f.Panes[i]; if (i > 0) lists.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(One) }); lists.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel { Margin = new Thickness(12, 0, 4, 0) }; if (two) { var h = Way(q, n == f.ActiveIndex); h.Height = 36; DockPanel.SetDock(h, Dock.Top); d.Children.Add(h); } d.Children.Add(f.PaneBody(i)); d.PreviewMouseDown += (_, _) => f.Activate(n); Grid.SetColumn(d, lists.ColumnDefinitions.Count - 1); lists.Children.Add(d);
            if (i > 0) { var rule = new Border { Background = B(T.Line) }; Grid.SetColumn(rule, lists.ColumnDefinitions.Count - 2); lists.Children.Add(rule); }
        }
        var side = new Border { BorderBrush = B(T.Line), BorderThickness = new Thickness(One, 0, 0, 0), Width = 276 * Math.Min(1.2, Big), SnapsToDevicePixels = true }; Grid.SetColumn(side, 1); g.Children.Add(side); side.Visibility = f.PreviewOn ? Visibility.Visible : Visibility.Collapsed; g.SizeChanged += (_, _) => side.Visibility = f.PreviewOn && g.ActualWidth > (two ? 1080 : 700) * Big ? Visibility.Visible : Visibility.Collapsed;
        void Say()
        {
            var l = f.PickedItems; if (f.PreviewOn) side.Child = Look11(f); many.Children.Clear(); void One0(string icon, string tip, Action act, bool ok) => many.Children.Add(Square(icon, act, tip, w: 36).Also(b => b.IsEnabled = ok)); One0("dupes", "Copy (Ctrl+C)", () => f.CopyThese(p.Selected), l.Count > 0); One0("rename", "Rename (F2)", () => { if (l.Count == 1) f.RenameThis(l[0].Path); else { RenamePage.Pending = p.Selected; f.Shell.Go("tool:rename"); } }, l.Count > 0); One0("trash", "Move to Recycle Bin (Del)", () => f.Trash(p.Selected), l.Count > 0); if (side.Visibility != Visibility.Visible) One0("help", "Can I delete this?", () => Advisor.Show(f.Shell, l[0].Path), l.Count == 1);
            var h = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; foreach (var s in new[] { $"{p.Items.Count:N0} items", l.Count > 0 ? $"{l.Count} selected, {Fmt.Bytes(l.Sum(i => (double)i.Size))}" : "", $"{Fmt.Gb(Vitals.Snap.DiskFree)} free" }.Where(s => s.Length > 0)) { if (h.Children.Count > 0) h.Children.Add(new Border { Width = One, Height = 14, Background = B(T.Line), Margin = new Thickness(12, 0, 12, 0), SnapsToDevicePixels = true }); h.Children.Add(W(s, 12, false, Dim).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); } foot.Child = Ui.Row(h, Ui.H(0, Square("list", () => f.Show(p, "list"), "List (Ctrl+Shift+6)", p.View == "list", 32, 24, 14), Square("grid", () => f.Show(p, "icons"), "Grid (Ctrl+Shift+2)", p.View == "icons", 32, 24, 14)));
        }
        f.Picked = Say; Say(); g.Loaded += (_, _) => Say(); return whole;
    }
    FrameworkElement Look11(FilesPage f)
    {
        var v = new StackPanel { Margin = new Thickness(16, 20, 16, 16) }; var l = f.PickedItems; if (l.Count != 1) { v.Children.Add(W(l.Count == 0 ? "Pick a file to see it here." : $"{l.Count:N0} things, {Fmt.Bytes(l.Sum(i => (double)i.Size))}.", 14, false, Dim, true)); return v; } var it = l[0];
        var pic = new Border { Height = 128, Child = FileIcon(it.Path, it.Kind, it.Dir, 80).Also(e => e.HorizontalAlignment = HorizontalAlignment.Center), Background = K("card"), BorderBrush = K("cardLine"), BorderThickness = new Thickness(One), CornerRadius = new CornerRadius(4), SnapsToDevicePixels = true }; v.Children.Add(pic); if (!Demo.On && !it.Dir) Task.Run(() => Thumbs.Get(it.Path, 400)).ContinueWith(t => { if (t.Result != null) pic.Child = new Image { Source = t.Result, Stretch = Stretch.Uniform, Margin = new Thickness(4) }; }, TaskScheduler.FromCurrentSynchronizationContext());
        v.Children.Add(W(it.Name, 14, true, wrap: true).Also(t => t.Margin = new Thickness(0, 14, 0, 0))); v.Children.Add(W($"{Kinds.Say(it.Kind)}{(it.Size > 0 ? ", " + Fmt.Bytes(it.Size) : "")}", 12, false, Dim));
        if (f.Active.Dir != "::drives")
        {
            var (level, why) = FilesPage.Verdict(it.Path); var good = level is "Safe to delete" or "Probably safe"; var top = Ui.H(8, Sym(good ? "check" : level == "Check first" ? "info" : "warning", 16, B(good ? T.Good : level == "Check first" ? Accent : T.Busy)), W(level switch { "Safe to delete" => "Yes, you can delete this", "Probably safe" => "You can probably delete this", "Check first" => "Look first", "Keep" => "Better to keep this", _ => "No. Windows needs this" }, 14, true)); var say = Ui.V(4, top, W(why, 12, false, Dim, true)); if (level != "Don't touch") say.Children.Add(Btn("Move to Recycle Bin", () => f.Trash(new() { it.Path }), icon: "trash").Also(b => { b.HorizontalAlignment = HorizontalAlignment.Stretch; b.Margin = new Thickness(0, 8, 0, 0); })); v.Children.Add(new Box(Part.Card, say) { Padding = new Thickness(13, 13, 13, 14), Margin = new Thickness(0, 14, 0, 0) });
        }
        v.Children.Add(W("Details", 14, true).Also(t => t.Margin = new Thickness(0, 18, 0, 5))); if (it.Modified != default) v.Children.Add(Fact("Modified", $"{it.Modified:MMMM d, yyyy}")); v.Children.Add(Fact("Kept in", System.IO.Path.GetFileName(System.IO.Path.GetDirectoryName(it.Path.TrimEnd('\\'))) is { Length: > 0 } dir ? dir : "This PC")); v.Children.Add(Ui.H(8, Btn("Open", () => f.Open(f.Active, it)), Btn("Properties", () => Props.Show(it.Path))).Also(h => h.Margin = new Thickness(0, 12, 0, 0))); return Ui.Scroller(v);
    }

    // MARK: Apps and Tools

    UIElement Apps(AppsPage a)
    {
        var cols = new[] { new Col("", 34), new Col("Name", 0, "name"), new Col("Processor", 96, "cpu", true), new Col("Memory", 104, "memory", true), new Col("Last 90 seconds", 124), new Col("", 84) }; Live rows = null!;
        rows = new Live(() =>
        {
            var v = new StackPanel { Margin = new Thickness(0, 4, 0, 16) }; foreach (var x in a.Shown)
            {
                var u = x; v.Children.Add(TableRow(cols, new UIElement?[] { x.IsSystem ? Sym("computer", 20, Dim) : AppIcon(x.ExePath, x.Name, 20), W(x.IsSystem ? "Windows" : x.Name), W($"{x.Cpu:0}%"), W(Fmt.Ram(x.Memory)), new Trend11(x.History.Count() > 1 ? Up1(x.History.ToList()) : new List<double> { 0, 0 }, C("processor")) { Width = 96, Height = 24, HorizontalAlignment = HorizontalAlignment.Left }, x.IsSystem ? null : Btn("Quit", () => a.Quit(u), small: true).Also(b => b.HorizontalAlignment = HorizontalAlignment.Right) }, false, false).Also(r => { r.ContextMenu = a.MenuFor(u); r.MinHeight = Up(44) * Look.Density; }));
                if (a.IsOpen(x)) foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var q = p; v.Children.Add(TableRow(cols, new UIElement?[] { null, W($"{p.Name}, {p.Pid}", 12, false, Dim).Also(t => t.Margin = new Thickness(16, 0, 0, 0)), W(Fmt.Pct(p.Cpu), 12, false, Dim), W(Fmt.Ram(p.Memory), 12, false, Dim), null, x.IsSystem ? null : Link("End", () => a.End(u, q)) }, false, false).Also(r => r.ToolTip = p.Path)); }
            }
            if (v.Children.Count == 0) v.Children.Add(Empty("apps", "Nothing by that name is running", "Try fewer letters.", null)); return v; static List<double> Up1(IReadOnlyList<double> l) { var top = Math.Max(10, l.Max() * 1.2); return l.Select(x => x / top).ToList(); }
        });
        a.Redraw = () => rows.Refresh(); var words = Ui.Field(a.Words, "Find an app"); Aid.SetSign(words, "search"); words.Width = 200; words.TextChanged += (_, _) => a.Words = words.Text; Press more = null!; more = Square("more", () => Nav.Open(more, a.More()), "What to show"); var d = new DockPanel { Margin = new Thickness(0, 22, 0, 0) }; var top = Ui.Row(new Live(() => Title("Apps", a.Sentence)), Ui.H(8, words, more).Also(h => h.VerticalAlignment = VerticalAlignment.Bottom)); top.Margin = new Thickness(0, 0, 0, 16); DockPanel.SetDock(top, Dock.Top); d.Children.Add(top); var head = TableHead(cols, a.SortedBy, a.Ascending, a.Sort); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); d.Children.Add(Ui.Scroller(rows)); return new Gutter { Child = d };
    }
    static string sought = "";
    UIElement ToolsPage(ToolsHub t)
    {
        Live grid = null!; var find = Ui.Field(sought, "Find a tool"); Aid.SetSign(find, "search"); find.Width = 240; bool Fits(ToolDef d) => sought.Length == 0 || (d.Title + " " + d.Blurb).Contains(sought, StringComparison.OrdinalIgnoreCase); find.TextChanged += (_, _) => { sought = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == Key.Enter && sought.Length > 0 && t.Groups.SelectMany(g => g.tools).FirstOrDefault(Fits) is { } d) t.Open(d); };
        grid = new Live(() => { var v = new StackPanel(); foreach (var (name, tools) in t.Groups) { var l = tools.Where(Fits).ToList(); if (l.Count == 0) continue; v.Children.Add(Heading(name).Also(x => x.Margin = new Thickness(0, 18, 0, 8))); var g = new Cards11(280 * (1 + (Big - 1) * 0.5)); foreach (var d in l) { var x = d; g.Children.Add(Tile(d.Symbol, d.Title, d.Id == "clean" && Leftovers.Total is double left ? $"Up to {Fmt.Gb(left)} can go" : d.Id == "sensors" && Vitals.Degrees is double deg ? $"{deg:0} °C right now" : d.Blurb, () => t.Open(x)).Also(e => e.ContextMenu = t.MenuFor(x))); } v.Children.Add(g); } if (v.Children.Count == 0) v.Children.Add(Empty("tools", "No tool by that name", "Try what you want done: rename, space, internet.", null).Also(e => e.Margin = new Thickness(0, 18, 0, 0))); return v; }, onTick: false);
        return Flow(new StackPanel { Children = { Title("Tools", "Every tool tells you what it will do before it does it.", find), grid } });
    }
    /// Cards of one width, as many across as fit: 12 between them, and 4 down.
    sealed class Cards11 : Panel
    {
        readonly double min; public Cards11(double min) => this.min = min; int across = 1; double high;
        protected override Size MeasureOverride(Size a) { var w = double.IsInfinity(a.Width) ? 900 : a.Width; across = Math.Max(1, (int)((w + 12) / (min + 12))); high = 0; foreach (UIElement e in Children) { e.Measure(new Size((w - 12 * (across - 1)) / across, double.PositiveInfinity)); high = Math.Max(high, e.DesiredSize.Height); } var n = (Children.Count + across - 1) / across; return new Size(0, n * high + Math.Max(0, n - 1) * 4); }
        protected override Size ArrangeOverride(Size f) { var w = (f.Width - 12 * (across - 1)) / across; for (var i = 0; i < Children.Count; i++) Children[i].Arrange(new Rect(i % across * (w + 12), i / across * (high + 4), w, high)); return f; }
    }
}
