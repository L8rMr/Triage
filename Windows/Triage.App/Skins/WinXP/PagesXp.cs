using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class XpSkin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), FilesPage { OnPhone: false } f => Files(f), AppsPage a => Apps(a), HardwarePage h => Hardware(h), ToolsHub t => ToolsPage(t), _ => base.Takeover(page) };
    static readonly HashSet<string> put = new();

    /// Things of equal width, as many across as fit; one may be two wide and two tall.
    sealed class Tiles : Panel
    {
        const double Gap = 20, Down = 14; readonly double min; public Tiles(double min = 200) => this.min = min * Look.TextScale;
        public static readonly DependencyProperty Big = DependencyProperty.RegisterAttached("Big", typeof(bool), typeof(Tiles)); (int cols, double w, List<(int c, int r)> at, List<double> rows) Lay(double width)
        {
            var cols = Math.Clamp((int)((width + Gap) / (min + Gap)), 1, 6); if (cols == 5 && Children.Count == 8) cols = 4; var w = (width - Gap * (cols - 1)) / cols; var used = new HashSet<(int, int)>(); var at = new List<(int, int)>(); var tall = new List<double>();
            foreach (UIElement e in Children)
            {
                var big = (bool)e.GetValue(Big) && cols > 1; int c = 0, r = 0; bool Free(int x, int y) => x + (big ? 2 : 1) <= cols && !used.Contains((x, y)) && (!big || !used.Contains((x + 1, y))); while (!Free(c, r)) { c++; if (c >= cols) { c = 0; r++; } } at.Add((c, r));
                var rows = big && cols > 2 ? 2 : 1; for (var y = r; y < r + rows; y++) { used.Add((c, y)); if (big) used.Add((c + 1, y)); } while (tall.Count < r + rows) tall.Add(0); e.Measure(new Size(big ? 2 * w + Gap : w, double.PositiveInfinity)); if (rows == 1) tall[r] = Math.Max(tall[r], e.DesiredSize.Height);
            }
            return (cols, w, at, tall);
        }
        protected override Size MeasureOverride(Size a) { var l = Lay(double.IsInfinity(a.Width) ? 900 : a.Width); return new Size(0, l.rows.Sum() + Down * Math.Max(0, l.rows.Count - 1)); }
        protected override Size ArrangeOverride(Size f)
        {
            var (cols, w, at, rows) = Lay(f.Width); for (var i = 0; i < Children.Count; i++) { var (c, r) = at[i]; var big = (bool)Children[i].GetValue(Big) && cols > 1; var y = rows.Take(r).Sum() + r * Down; var h = big && cols > 2 && r + 1 < rows.Count ? rows[r] + rows[r + 1] + Down : rows[r]; Children[i].Arrange(new Rect(c * (w + Gap), y, big ? 2 * w + Gap : w, h)); } return f;
        }
    }

    FrameworkElement Readout(double size, bool link, Action? open)
    {
        var v = Ui.V(0, T($"{Vitals.Bpm:0}", size, true, Xp.BeamText).Also(t => t.LineHeight = size * 1.05 * Big), T("beats per minute", 12, false, Xp.BeamText).Also(t => t.LineHeight = 18 * Big), T(Vitals.Word, 12, true, Xp.BeamText).Also(t => t.LineHeight = 18 * Big)); if (link) v.Children.Add(T("Open Heart", 12, false, Xp.BeamText).Also(t => { t.TextDecorations = TextDecorations.Underline; t.LineHeight = 18 * Big; })); foreach (FrameworkElement e in v.Children) e.HorizontalAlignment = HorizontalAlignment.Right; return v;
    }
    /// A picture, a blue name, and what there is to say.
    FrameworkElement Tile0(string icon, string name, Action open, params UIElement[] say)
    {
        var d = new DockPanel(); var i = new IconXp(icon, 32) { Margin = new Thickness(0, 0, 9, 0), VerticalAlignment = VerticalAlignment.Top }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var v = Ui.V(0, Go(name, open, bold: true, size: 12)); foreach (var x in say) v.Children.Add(x); d.Children.Add(v); return d;
    }
    FrameworkElement Gauge(Reading r, string bold, string rest, string under) => Tile0(IconOf(r.Id), r.Name, r.Open!, Rich($"**{bold}** {rest}"), new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Margin = new Thickness(0, 4, 0, 3) }, T(under, 11, false, Xp.Ink2)).Also(e => { e.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(e, $"{r.Name}, {r.Value} {r.Of}. {under}"); });

    // MARK: Home

    public override UIElement Home(HomePage h)
    {
        var col = new StackPanel { Margin = new Thickness(20, 14, 20, 20) }; var needs = Needs.Count == 0 ? "" : $" {Needs.Sentence}"; col.Children.Add(TitleXp("", $"{HomePage.Greeting}. What would you like to do?", $"{Vitals.Now:dddd, MMMM d}. {Vitals.Computer} is on{(Needs.Count == 0 ? " and doing well." : ".")}{needs}"));
        foreach (var n in h.Waiting.Where(n => !put.Contains(n.Id))) { var x = n; col.Children.Add(NoteBar(n.Id.StartsWith("ask:") ? "ai" : n.Icon, n.Title.TrimEnd('.') + ".", n.Detail, Btn(n.Button, n.Act, true), Btn("Not Now", () => { if (x.Later != null) x.Later(); else put.Add(x.Id); h.Render(); })).Also(e => e.Margin = new Thickness(0, 12, 0, 0))); }
        if (h.Notices() is { Count: > 0 } news) { col.Children.Add(GroupHead("Worth knowing", 14)); col.Children.Add(Rows(news)); }
        col.Children.Add(GroupHead($"How {Vitals.Computer} is doing", 14)); var g = new Tiles(); var line = Ui.Pulse(PulseSize.Big); var well = new WellXp(line, new Live(() => Readout(44, true, null)), 138) { MinHeight = 146, Cursor = Cursors.Hand, ToolTip = "Open Heart" }; AutomationProperties.SetName(well, "Heart"); well.MouseLeftButtonUp += (_, _) => h.Shell.Go("heart"); well.SetValue(Tiles.Big, true); g.Children.Add(well);
        Action apps(string by) => () => { Store.Set("apps.sort", by); h.Shell.Go("apps"); }; Live L(Func<UIElement> f) => new(f) { VerticalContentAlignment = VerticalAlignment.Top };
        if (HomePage.Shown("home.storage")) g.Children.Add(L(() => { var r = Readings.Storage("Storage", () => h.Shell.Go("clean")); return Gauge(r, r.Value + " free", r.Of.Replace("free ", ""), $"{r.Fraction * 100:0}% is used"); })); if (HomePage.Shown("home.memory")) g.Children.Add(L(() => { var r = Readings.Memory(apps("memory")); var m = Vitals.Snap; return Gauge(r, $"{Fmt.Ram(m.MemUsed).Replace(" GB", "")} of {Fmt.Ram(m.MemTotal)}", "used", $"{r.Fraction * 100:0}% is used"); }));
        g.Children.Add(L(() => { var r = Readings.Processor(apps("cpu")); return Gauge(r, r.Value, "busy", Vitals.Degrees is double d ? $"{d:0} °C, {(d >= 85 ? "hot" : d >= 70 ? "warm" : "cool")}" : r.Who); })); if (HomePage.Shown("home.battery") && Readings.Battery(null) != null) g.Children.Add(L(() => { var r = Readings.Battery(() => VitalDetail.Show(h.Shell, "battery")); return r == null ? new Border() : Gauge(r, r.Value, "", r.Who); })); col.Children.Add(g);
        if (Slot("home", h) is { } extra) col.Children.Add(extra);

        col.Children.Add(GroupHead("Pick a task", 16)); var tasks = new Tiles(); void Pick(string icon, string name, string say, string to) => tasks.Children.Add(Tile(icon, name, say, () => h.Shell.Go(to)));
        Pick("space", "Free Up Space", Leftovers.Total is double t and > 5e8 ? $"Up to {Fmt.Gb(t)} can go." : "See what can go.", "clean"); Pick("apps", "Apps", "See what is busy, and quit it.", "apps"); Pick("dupes", "Duplicate Finder", "The same file, kept twice.", "tool:duplicates"); Pick("diskmap", "Disk Map", "See what is biggest.", "tool:diskmap"); Pick("uninstall", "App Uninstaller", "Remove whole apps.", "tool:uninstaller"); Pick("startup", "Startup Items", "What opens when you sign in.", "tool:startup"); Pick("browsers", "Browser Cleanup", "Saved pages and cookies.", "tool:browsers"); Pick("tools", "All tools", "Everything Triage can do.", "utilities"); col.Children.Add(tasks);

        col.Children.Add(GroupHead("At a glance", 16)); var look = new Tiles(); var day = HomePage.Day(); TextBlock Say(string s) => T(s, 11, false, Xp.Ink2, true);
        if (HomePage.Shown("home.screentime"))
        {
            look.Children.Add(Tile0("forgotten", "Screen time", () => h.Shell.Go("tool:history"), new UIElement[] { Rich(day.Screen >= 60 ? $"**{Fmt.Span(day.Screen)}** in the last 24 hours" : "It starts counting now.") }.Concat(day.Apps.Take(4).Select(a => (UIElement)Say($"{a.Name}, {Fmt.Span(a.Secs)}"))).ToArray()));
            look.Children.Add(Tile0("heart", "Heart, last 24 hours", () => h.Shell.Go("tool:history"), new TrendXp(day.Heart.Select(p => (p.at, Math.Clamp((p.bpm - 40) / 80, 0, 1))).ToList()) { Height = 34, Margin = new Thickness(0, 3, 0, 2) }, Say($"Average {day.Average:0}, highest {day.High:0}{(day.HighAt is DateTime at ? $" at {at:h:mm tt}" : "")}")));
        }
        look.Children.Add(Tile0("download", "Downloads", () => h.Shell.Go("place:" + (Demo.On ? Demo.Downloads : Places.Downloads)), HomePage.OldDownloads is { count: > 0 } old ? Rich($"**{Fmt.Gb(old.bytes)}** in {old.count:N0} files you have not opened in 90 days", wrap: true) : Say("Nothing old is waiting there."), Go("Tidy Downloads", () => h.Shell.Go("tool:tidy"))));
        if (HomePage.Shown("home.recent")) look.Children.Add(Tile0("document", "Recent files", () => h.Shell.Go("files"), HomePage.Recent.Count == 0 ? new UIElement[] { Say("Files you open show up here.") } : HomePage.Recent.Take(4).Select(f => { var d = new DockPanel(); var w = Say(", " + (f.When == "Yesterday" ? "yesterday" : f.When)); w.TextWrapping = TextWrapping.NoWrap; DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(Go(f.Name, () => h.OpenRecent(f)).Also(p => p.ToolTip = f.Path)); d.HorizontalAlignment = HorizontalAlignment.Left; return (UIElement)d; }).ToArray()));
        col.Children.Add(look); return White(Ui.Scroller(col));
    }

    // MARK: Heart

    UIElement Heart(HeartPage h)
    {
        var col = new StackPanel { Margin = new Thickness(20, 14, 20, 20) }; string Calm() => BpmWord.Level(Vitals.Bpm) switch { 0 => $"{Vitals.Computer} is calm. {(Needs.Now.Any(n => n.Level >= 2) ? Needs.Sentence : "Nothing here needs you.")}", 1 => $"{Vitals.Computer} is busy. ", _ => $"{Vitals.Computer} is working hard. " } + (BpmWord.Level(Vitals.Bpm) > 0 && Vitals.RealApps.MaxBy(a => a.Cpu) is { } top ? $"{top.Name} is the reason." : ""); col.Children.Add(new Live(() => TitleXp("Heart", Calm(), $"One heartbeat for the whole computer. It beats faster when {Vitals.Computer} works harder.")));
        var line = Ui.Pulse(PulseSize.Heart); col.Children.Add(new WellXp(line, new Live(() => Readout(56, false, null)), 176) { Height = 186, Margin = new Thickness(0, 12, 0, 0) });
        col.Children.Add(new Live(() => { var (lo, hi) = HeartPage.Lately90; var l = Vitals.BpmHistory; var g = new Grid { Height = 44 * Big, Background = Xp.Screen }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(38 * Big) }); g.ColumnDefinitions.Add(new ColumnDefinition()); foreach (var (n, y) in new[] { ("100", VerticalAlignment.Top), ("60", VerticalAlignment.Bottom) }) g.Children.Add(T(n, 11, false, Xp.BeamText).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Right; t.VerticalAlignment = y; t.Margin = new Thickness(0, 4, 7, 4); })); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(176 * Big) }); g.Children.Add(new TrendXp(l.Select((b, i) => (i / Math.Max(1.0, l.Count - 1), Math.Clamp((b - 50) / 60, 0, 1))).ToList()) { Bare = true }.Also(t => Grid.SetColumn(t, 1))); var b = new Border { Background = Xp.Screen, Padding = new Thickness(0, 0, 14, 0), Child = Ui.V(0, T("Last 90 seconds", 11, false, Xp.BeamText), T($"{lo} to {hi} bpm", 11, false, Xp.BeamText)).Also(v => { v.VerticalAlignment = VerticalAlignment.Center; foreach (FrameworkElement e in v.Children) e.HorizontalAlignment = HorizontalAlignment.Right; }) }; Grid.SetColumn(b, 2); g.Children.Add(b); return new Border { Child = g, BorderBrush = B(Xp.C(0x5B7391)), BorderThickness = new Thickness(1, 0, 1, 1), SnapsToDevicePixels = true }; }));
        col.Children.Add(GroupHead("What is driving it", 14, 0)); col.Children.Add(new Live(() => Rows(h.Lines.Select(r => (UIElement?)Line(r))))); col.Children.Add(new Live(() => { var t = h.Tips; var v = new StackPanel(); if (t.Count == 0) return v; v.Children.Add(GroupHead("Try this", 14)); v.Children.Add(Rows(t.Select(x => (UIElement?)Item(new IconXp(Kit.Name(x.Symbol) ?? "info", 32), x.Title, x.Detail, x.ActionLabel != null ? Btn(x.ActionLabel, () => x.Action?.Invoke()) : null, null, "plain")))); return v; }, 6)); if (Slot("heart.foot", h) is { } extra) col.Children.Add(extra); return White(Ui.Scroller(col));
    }

    // MARK: Files

    public override Col[] FileColumns => new Col[] { new("", 24), new("Name", 0, "name"), new("Size", 78, "size", true), new("Type", 116, "kind"), new("Date Modified", 142, "date") };
    public override string FileDate(DateTime d) => d == default ? "" : d.ToString("MM/dd/yyyy h:mm tt");
    static string Age(DateTime d) { var days = (Vitals.Now.Date - d.Date).Days; return days <= 0 ? "Today" : days == 1 ? "Yesterday" : days < 14 ? "Lately" : days < 90 ? "Earlier" : "Long ago"; }
    static string Bulk(Item i) => i.Dir ? "Folders" : i.Size switch { >= 1_000_000_000 => "Over 1 GB", >= 100_000_000 => "Over 100 MB", >= 1_000_000 => "Over 1 MB", _ => "Small" };
    public override UIElement? FileGroup(Item? before, Item it, string sort) { string Of(Item i) => sort switch { "date" => Age(i.Modified), "size" => Bulk(i), _ => Kinds.Say(i.Kind) }; if (sort == "name" || it.Path.Length <= 3 || before != null && Of(before) == Of(it)) return null; return GroupHead(Of(it), before == null ? 4 : 10, 4).Also(e => e.Margin = new Thickness(12, e.Margin.Top, 20, 4)); }

    UIElement Files(FilesPage f)
    {
        var g = new Grid(); var lists = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.Children.Add(lists); var two = f.Panes.Count > 1;
        for (var i = 0; i < f.Panes.Count; i++)
        {
            var n = i; var p = f.Panes[i]; if (i > 0) lists.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(4) }); lists.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel(); var on = n == f.ActiveIndex;
            if (two) { var h = Ui.H(2, Tool("back", "", p.GoBack, "Back", 16).Also(b => b.IsEnabled = p.Back.Count > 0), Tool("up", "", p.Up, "Up", 16), T(p.Dir == "::drives" ? "This PC" : p.Dir, 11, on).Also(t => { t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(4, 0, 4, 0); })); var bar = new Border { Child = h, Background = Xp.Face, BorderBrush = on ? Xp.Sel : Xp.FaceLine, BorderThickness = new Thickness(0, 2, 0, 0) }; DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); }
            d.Children.Add(f.PaneBody(i)); d.PreviewMouseDown += (_, _) => f.Activate(n); Grid.SetColumn(d, lists.ColumnDefinitions.Count - 1); lists.Children.Add(d); if (i > 0) { var gap = new Border { Background = Xp.Face }; Grid.SetColumn(gap, lists.ColumnDefinitions.Count - 2); lists.Children.Add(gap); }
        }
        var side = new Border(); if (f.PreviewOn) { Grid.SetColumn(side, 1); g.Children.Add(side); side.Child = PreviewXp(f); g.SizeChanged += (_, e) => Narrow(); void Narrow() => side.Visibility = g.ActualWidth < (two ? 1150 : 700) * Math.Max(1, Look.TextScale) && (two || f.PickedItems.Count != 1) ? Visibility.Collapsed : Visibility.Visible; }
        void Say(bool bars) { if (f.PreviewOn) side.Child = PreviewXp(f); if (f.Shell.Page == f) (f.Shell.View as ShellXp)?.Again(bars); } f.Picked = () => Say(false); f.Dispatcher.BeginInvoke(() => { if (f.Shell.Page == f) (f.Shell.View as ShellXp)?.Again(true); }); return White(g);
    }
    FrameworkElement PreviewXp(FilesPage f)
    {
        var x = new Press(Part.Icon, new MarkXp("x", Xp.Label) { Width = 14, Height = 14 }, () => { f.TogglePreview(); (f.Shell.View as ShellXp)?.Again(true); }, "Close Preview") { Width = 18, Height = 16, Margin = new Thickness(0, 0, 4, 0), Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; var top = Ui.Row(T("Preview", 12).Also(t => { t.Margin = new Thickness(9, 0, 0, 0); t.VerticalAlignment = VerticalAlignment.Center; }), x); var head = new Border { Height = 21 + Grow, Child = top, Background = Xp.Head, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true };
        var v = new StackPanel { Margin = new Thickness(13, 12, 13, 12) }; var l = f.PickedItems; var d = new DockPanel(); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); d.Children.Add(Ui.Scroller(v)); var box = new Border { Width = 268 * Math.Min(1.2, Big), BorderBrush = Xp.FaceLow, BorderThickness = new Thickness(1, 0, 0, 0), Background = Brushes.White, Child = d, SnapsToDevicePixels = true };
        if (l.Count != 1) { v.Children.Add(T(l.Count == 0 ? "Pick a file to see it here." : $"{l.Count:N0} things, {Fmt.Bytes(l.Sum(i => (double)i.Size))}.", 12, wrap: true)); return box; }
        var it = l[0]; var pic = new Border { Height = 160, BorderBrush = Xp.Field, BorderThickness = new Thickness(1), SnapsToDevicePixels = true, Child = FileIcon(it.Path, it.Kind, it.Dir, 96).Also(e => { e.HorizontalAlignment = HorizontalAlignment.Center; e.VerticalAlignment = VerticalAlignment.Center; }) }; v.Children.Add(pic); if (!Demo.On && !it.Dir) Task.Run(() => Thumbs.Get(it.Path, 400)).ContinueWith(t => { if (t.Result != null) pic.Child = new Image { Source = t.Result, Stretch = Stretch.Uniform }; }, TaskScheduler.FromCurrentSynchronizationContext());
        v.Children.Add(T(it.Name, 12, true, wrap: true).Also(t => t.Margin = new Thickness(0, 9, 0, 0))); v.Children.Add(T($"{Kinds.Say(it.Kind)}{(it.Size > 0 ? ", " + Fmt.Bytes(it.Size) : "")}", 11, false, Xp.Ink2)); if (it.Modified != default) v.Children.Add(T($"Modified {it.Modified:MMMM d} at {it.Modified:h:mm tt}", 11, false, Xp.Ink2)); v.Children.Add(Ui.H(6, Btn("Open", () => f.Open(f.Active, it)), Btn("Properties", () => Props.Show(it.Path))).Also(h => h.Margin = new Thickness(0, 10, 0, 0)));
        if (f.Active.Dir == "::drives") return box; var (level, why) = FilesPage.Verdict(it.Path); v.Children.Add(GroupHead("Can I delete this?", 14)); var say = new DockPanel(); var i = new IconXp(level is "Safe to delete" or "Probably safe" ? "ok" : level == "Check first" ? "info" : "warning", 32) { Margin = new Thickness(0, 0, 9, 0), VerticalAlignment = VerticalAlignment.Top }; DockPanel.SetDock(i, Dock.Left); say.Children.Add(i); var w = Ui.V(0, T(level switch { "Safe to delete" => "Yes, you can.", "Probably safe" => "Probably.", "Check first" => "Look first.", "Keep" => "Better not.", _ => "No. Windows needs it." }, 12, true), T(why, 12, wrap: true)); say.Children.Add(w); v.Children.Add(say);
        if (level != "Don't touch") { w.Children.Add(Btn("Move to Recycle Bin", () => f.Trash(new() { it.Path }), level is "Safe to delete" or "Probably safe").Also(b => { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 11, 0, 7); })); w.Children.Add(T("You can undo this.", 11, false, Xp.Ink2)); } return box;
    }

    // MARK: Free Up Space

    static string group = "downloads"; static readonly HashSet<string> open = new();
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; double all = s.DiskTotal, free = s.DiskFree, tick = c.PickedBytes, could = Math.Max(0, c.Total - tick); var root = Demo.On ? "C:" : System.IO.Path.GetPathRoot(Places.Home)?.TrimEnd('\\') ?? "C:"; var whole = new DockPanel(); var title = new StackPanel { Margin = new Thickness(20, 14, 20, 12), Children = { TitleXp("Free Up Space", c.Working ?? (c.AllMeasured && c.Total == 0 ? "There is nothing to clear." : "Which of these can go?"), "Tick what you don’t need, and then click Free Up. Your own files go to the Recycle Bin first, and you can undo it.") } }; if (c.Done() is FrameworkElement done) { done.Margin = new Thickness(0, 10, 0, 0); title.Children.Add(done); } DockPanel.SetDock(title, Dock.Top); whole.Children.Add(title);
        var picked = c.PickedTargets; var foot = Foot($"{picked.Count} of {c.Groups.Count} ticked", tick > 0 ? Going(c, picked) : "Tick something to see how much comes back.", Btn(c.PickedBytes > 0 && c.Working == null ? $"Free Up {Fmt.Gb(tick)}" : c.ButtonText, c.ClearPicked, true, min: 91).Also(b => b.IsEnabled = c.CanClear)); DockPanel.SetDock(foot, Dock.Bottom); whole.Children.Add(foot);
        var cols = new[] { 30.0, 44, 0, 142 * Big, 78 * Big, 64 * Big, 84 * Big }; Grid Row() { var g = new Grid(); foreach (var w in cols) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w == 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(w) }); return g; } void Put(Grid g, FrameworkElement e, int col, double l, double r = 0, bool right = false) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.Margin = new Thickness(l, 0, r, 0); Grid.SetColumn(e, col); g.Children.Add(e); }
        var top = Row(); top.Height = 20 + Grow; var some = picked.Count > 0; var every = c.Groups.Where(t => t.Id != "trash").All(c.IsTicked); Put(top, Tick(every, some && !every, 13, () => c.TickAll(!every), "Tick all but Recycle Bin"), 0, 9); foreach (var (w, col, right) in new[] { ("Name", 2, false), ("Good to know", 3, false), ("Size", 4, true), ("Items", 5, true) }) { var e = Ui.H(6, T(w)); if (w == "Size") e.Children.Add(new MarkXp("down", B(Xp.C(0x8C8976))) { Width = 9, Height = 9 }); Put(top, e, col, col == 2 ? 0 : 8, 8, right); } foreach (var col in new[] { 0, 2, 3, 4, 5 }) { var bar = new Border { Width = 1, Background = B(Xp.C(0xC7C5B2)), HorizontalAlignment = HorizontalAlignment.Right, SnapsToDevicePixels = true }; Grid.SetColumn(bar, col); top.Children.Add(bar); }
        var list = new StackPanel(); list.Children.Add(new Border { Child = top, Background = Xp.Head, BorderBrush = B(Xp.C(0xC7C3AC)), BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true });
        foreach (var t in c.Groups)
        {
            var x = t; var g = Row(); g.MinHeight = 52 * Look.Density + Grow; g.Background = t.Id == group ? Xp.Picked : Brushes.Transparent; Put(g, Tick(c.IsTicked(t), c.IsPartly(t), 13, () => { group = x.Id; c.Toggle(x); }, t.Title), 0, 10); Put(g, new IconXp(t.Id switch { "backups" => "phone", "downloads" => "download", "trash" => "trash", _ when t.Safe => "processor", _ => "folder" }, 32), 1, 0); Put(g, Ui.V(0, T(t.Title, 12, true), T(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail, 11, false, Xp.Ink2, true)).Also(v => v.Margin = new Thickness(0, 6, 0, 6)), 2, 0, 8); Put(g, T(t.Id == "trash" ? "Emptying is permanent" : t.Safe ? "Comes back on its own" : "Your call", 11), 3, 8); Put(g, T(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", 12, true), 4, 0, 8, true); Put(g, T($"{t.Count:N0}"), 5, 0, 8, true);
            if (t.Parts.Count > 0) Put(g, Go(open.Contains(t.Id) ? "Hide files" : "Show files", () => { group = x.Id; if (!open.Remove(x.Id)) open.Add(x.Id); c.RenderKeepingScroll(); }), 6, 14); g.MouseLeftButtonUp += (_, e) => { if (e.Handled) return; group = x.Id; c.Toggle(x); }; var m = new ContextMenu(); m.Items.Add(Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(x))); m.Items.Add(Shell.Menu("Look Again", c.Refresh)); g.ContextMenu = m; list.Children.Add(new Border { Child = g, BorderBrush = Xp.RowLine, BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true });
            if (!open.Contains(t.Id)) continue; var parts = new StackPanel { Margin = new Thickness(74, 4, 14, 10) }; parts.Children.Add(Ui.H(10, Go("Tick all", () => c.SetParts(x, x.Parts.Select(p => p.Path).ToHashSet())), Go("Untick all", () => c.SetParts(x, new())))); foreach (var p in t.Parts.Take(300)) { var q = p; var d = new DockPanel { MinHeight = 19 + Grow, Background = Brushes.Transparent, ToolTip = p.Path }; var k = Tick(c.PartPicked(t, p), false, 13, () => c.TogglePart(x, q), p.Name); k.Margin = new Thickness(0, 0, 8, 0); DockPanel.SetDock(k, Dock.Left); d.Children.Add(k); var size = T(Fmt.Gb(p.Size)); size.VerticalAlignment = VerticalAlignment.Center; size.Margin = new Thickness(10, 0, 10, 0); var show = Go("Show", () => Platform.Reveal(q.Path)); show.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(show, Dock.Right); d.Children.Add(show); DockPanel.SetDock(size, Dock.Right); d.Children.Add(size); var i = FileIcon(p.Path, Pane.KindOf(p.Path), !Demo.On && System.IO.Directory.Exists(p.Path), 16); i.Margin = new Thickness(0, 0, 5, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(T(p.Name).Also(n => n.VerticalAlignment = VerticalAlignment.Center)); parts.Children.Add(d); } if (t.Parts.Count > 300) parts.Children.Add(T($"And {t.Parts.Count - 300:N0} smaller things, {Fmt.Gb(t.Parts.Skip(300).Sum(p => p.Size))}.", 11, false, Xp.Ink2)); list.Children.Add(parts);
        }
        if (Slot("clean.done", c) is { } extra) list.Children.Add(extra); FrameworkElement Key(uint color, string name, double size) { var r = Ui.Row(Ui.H(7, new Border { Width = 12, Height = 12, Background = B(Xp.C(color)), BorderBrush = Xp.Outline, BorderThickness = new Thickness(1), VerticalAlignment = VerticalAlignment.Center, SnapsToDevicePixels = true }, T(name)), T(Fmt.Gb(size), 11, true)); r.Height = 20 + Grow; return r; }
        var staying = Math.Max(0, all - free - c.Total); var chart = Ui.V(0, T($"Main drive ({root})", 12, true), new PieXp((staying, 0x5C8FEA, 0x2B56AE), (tick, 0xF6A21E, 0xB26B08), (could, 0xFBE09A, 0xB99A45), (free, 0xF4F7FC, 0xA8B4CA)) { Margin = new Thickness(0, 8, 0, 6), HorizontalAlignment = HorizontalAlignment.Left }, Key(0x5C8FEA, "Staying", staying), Key(0xF6A21E, "Ticked to go", tick), Key(0xFBE09A, "Could also go", could), Key(0xF4F7FC, "Free now", free), new Border { Height = 1, Background = Xp.FaceLine, Margin = new Thickness(0, 7, 0, 7), SnapsToDevicePixels = true }, Rich($"You will have about **{Fmt.Gb(free + tick)} free** when these are emptied from the Recycle Bin.", 12, wrap: true)); chart.Margin = new Thickness(15, 14, 15, 14); chart.Width = 236;
        whole.Children.Add(new Border { BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(0, 1, 0, 0), SnapsToDevicePixels = true, Child = new Adapt(slim => { Free(list); Free(chart); if (slim) { chart.HorizontalAlignment = HorizontalAlignment.Left; return Ui.Scroller(new StackPanel { Children = { list, chart } }); } var d = new DockPanel(); var side = new Border { Background = Xp.Side, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(1, 0, 0, 0), Child = Ui.Scroller(chart), SnapsToDevicePixels = true }; DockPanel.SetDock(side, Dock.Right); d.Children.Add(side); d.Children.Add(Ui.Scroller(list)); return d; }, 800) });
        c.Dispatcher.BeginInvoke(() => { if (c.Shell.Page == c) (c.Shell.View as ShellXp)?.Again(false); }); return White(whole); static void Free(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is ContentControl k) k.Content = null; else if (e.Parent is Decorator b) b.Child = null; }
    }
    static string Going(CleanPage c, List<CleanTarget> l) { double bin = l.Where(t => !t.Safe && t.Id != "trash").Sum(c.Bytes), caches = l.Where(t => t.Safe).Sum(c.Bytes), gone = l.Where(t => t.Id == "trash").Sum(c.Bytes); var o = new List<string>(); if (bin > 0) o.Add($"{Fmt.Gb(bin)} will move to the Recycle Bin."); if (caches > 0) o.Add($"{Fmt.Gb(caches)} of caches is deleted, and apps make new ones."); if (gone > 0) o.Add("Emptying the Recycle Bin is permanent."); return string.Join(" ", o); }

    // MARK: Apps, Hardware, and Tools

    static string? app; internal static AppUsage? PickedApp(AppsPage? a) => a?.Shown.FirstOrDefault(x => x.Id == app);
    UIElement Apps(AppsPage a)
    {
        var cols = new[] { new Col("", 24), new Col("Name", 0, "name"), new Col("Processor", 84, "cpu", true), new Col("Memory", 84, "memory", true), new Col("Trend", 100), new Col("", 70) }; Live rows = null!; app ??= a.Shown.FirstOrDefault()?.Id;
        rows = new Live(() =>
        {
            var v = new StackPanel(); var shown = a.Shown; var byLoad = a.SortedBy is "cpu" or "memory"; string? was = null;
            foreach (var x in shown)
            {
                var u = x; var part = x.IsSystem ? "Windows itself" : x.Cpu >= 2 ? "Busy" : "Quiet"; if (a.SortedBy == "cpu" && part != was || x.IsSystem) { was = part; v.Children.Add(GroupHead(part, v.Children.Count == 0 ? 4 : 10, 4).Also(e => e.Margin = new Thickness(12, e.Margin.Top, 20, 4))); }
                v.Children.Add(TableRow(cols, new UIElement?[] { AppIcon(x.ExePath, x.IsSystem ? "Windows" : x.Name, 16), T(x.IsSystem ? "Windows" : x.Name), T($"{x.Cpu:0}%"), T(Fmt.Ram(x.Memory)), Spark(x.History, 0, "app", 14), x.IsSystem ? null : Go("Quit", () => a.Quit(u)) }, x.Id == app, false).Does(() => { app = u.Id; rows.Refresh(); (a.Shell.View as ShellXp)?.Tasks(); }).Also(r => { r.ContextMenu = a.MenuFor(u); r.MinHeight = 21 + Grow; }));
                if (a.IsOpen(x)) foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var q = p; v.Children.Add(TableRow(cols, new UIElement?[] { null, T($"      {p.Name}, {p.Pid}", 11, false, Xp.Ink2), T(Fmt.Pct(p.Cpu), 11, false, Xp.Ink2), T(Fmt.Ram(p.Memory), 11, false, Xp.Ink2), null, x.IsSystem ? null : Go("End", () => a.End(u, q)) }, false, false).Also(r => r.ToolTip = p.Path)); }
            }
            if (v.Children.Count == 0) v.Children.Add(T("Nothing by that name is running.", 12).Also(t => t.Margin = new Thickness(20, 12, 0, 0))); return v;
        });
        a.Redraw = () => rows.Refresh(); var words = Ui.Field(a.Words, "Show names with"); words.Width = 160; words.TextChanged += (_, _) => a.Words = words.Text; Press more = null!; more = Btn("Show", () => Nav.Open(more, a.More()), min: 60); var d = new DockPanel(); var title = new Live(() => TitleXp("Apps", "Which apps are busy?", a.Sentence)); var bar = Ui.Row(title, Ui.H(6, words, more).Also(h => h.VerticalAlignment = VerticalAlignment.Bottom)); bar.Margin = new Thickness(20, 14, 20, 12); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); var head = TableHead(cols, a.SortedBy, a.Ascending, a.Sort); DockPanel.SetDock(head, Dock.Top); d.Children.Add(new Border { Child = head, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(0, 1, 0, 0), SnapsToDevicePixels = true }.Also(b => DockPanel.SetDock(b, Dock.Top))); var foot = Foot("Quitting is polite", "It asks the app to close the normal way, so you can save first.", null); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); d.Children.Add(Ui.Scroller(rows)); return White(d);
    }

    UIElement Hardware(HardwarePage h)
    {
        var col = new StackPanel { Margin = new Thickness(20, 14, 20, 20) }; col.Children.Add(TitleXp("Hardware", "What is inside " + Vitals.Computer + "?", h.Sentence)); col.Children.Add(GroupHead("How hard each part is working", 14, 0)); col.Children.Add(new Live(() => Rows(h.Lines.Append(new Reading("net", "Network", Math.Min(1, (Vitals.Snap.NetIn + Vitals.Snap.NetOut) / 12_500_000), null, false, false, Fmt.Rate(Vitals.Snap.NetIn), "coming in", $"{Fmt.Rate(Vitals.Snap.NetOut)} going out", "The bar is full at 100 Mbps.", () => NetDetail.Show(h.Shell))).Select(r => (UIElement?)Line(r)))));
        col.Children.Add(new Live(() => { FrameworkElement Facts(string t, IEnumerable<(string, string)> l) { var v = new StackPanel(); v.Children.Add(GroupHead(t, 16)); foreach (var (a, b) in l) v.Children.Add(Fact(a, b)); return v; } var g = new Tiles(330); g.Children.Add(Facts("The parts", h.Parts)); g.Children.Add(Facts("How it has held up", h.Wear)); return g; }, 8)); return White(Ui.Scroller(col));
    }

    UIElement ToolsPage(ToolsHub t)
    {
        var col = new StackPanel { Margin = new Thickness(20, 14, 20, 20) }; col.Children.Add(TitleXp("", "Pick a tool", "Every tool tells you what it will do before it does it."));
        foreach (var (name, tools) in t.Groups) { col.Children.Add(GroupHead(name, 14)); var g = new Tiles(); foreach (var x in tools) { var d = x; g.Children.Add(Tile(x.Symbol, x.Title, x.Id == "clean" && Leftovers.Total is double left ? $"Up to {Fmt.Gb(left)} can go" : x.Id == "sensors" && Vitals.Degrees is double deg ? $"{deg:0} °C right now" : x.Blurb, () => t.Open(d)).Also(e => e.ContextMenu = t.MenuFor(d))); } col.Children.Add(g); }
        return White(Ui.Scroller(col));
    }
}
