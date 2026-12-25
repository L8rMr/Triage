using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// The biggest downloads nobody has opened in 90 days, for the looks that list them on Home. Read in the background.
static class OldDownloads
{
    static List<(string name, string path, double size)> found = new(); static DateTime at; static bool looking;
    public static event Action? Changed;
    public static List<(string name, string path, double size)> Now
    {
        get
        {
            if (Demo.On) return Demo.Targets().First(t => t.Id == "downloads").Parts.Select(p => (p.Name, p.Path, (double)p.Size)).Take(4).ToList();
            if (!looking && (DateTime.Now - at).TotalMinutes > 5) { looking = true; Task.Run(Look); }
            return found;
        }
    }
    static void Look()
    {
        var l = new List<(string, string, double)>();
        try { var cut = DateTime.Now.AddDays(-90); l = new DirectoryInfo(Places.Downloads).EnumerateFiles().Where(f => f.LastAccessTime < cut && f.LastWriteTime < cut).OrderByDescending(f => f.Length).Take(4).Select(f => (f.Name, f.FullName, (double)f.Length)).ToList(); } catch { }
        Application.Current?.Dispatcher.BeginInvoke(() => { var news = !l.SequenceEqual(found); found = l; at = DateTime.Now; looking = false; if (news) Changed?.Invoke(); });
    }
}

public sealed partial class Win95Skin
{
    protected override void Attach() => OldDownloads.Changed += Again;
    protected override void Detach() => OldDownloads.Changed -= Again;
    static void Again() { if (TriageApplication.Current?.Main?.Page is HomePage h) h.RenderKeepingScroll(); }

    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), FilesPage { OnPhone: false } f => Files(f), AppsPage a => Apps(a), HardwarePage h => Hardware(h), ToolsHub t => ToolsPage(t), _ => base.Takeover(page) };

    static readonly Col[] none = Array.Empty<Col>();
    FrameworkElement Foot95(UIElement words, params UIElement[] buttons) => Ui.Row(words is FrameworkElement w ? w.Also(x => x.VerticalAlignment = VerticalAlignment.Center) : words, Ui.H(6, buttons));
    /// Rows of a list: a picture, a name, and more; the picked one's name is navy.
    RowBox Row95(Col[] cols, string icon, string name, bool on, Action? click, Action? twice, params UIElement[] rest) => TableRow(cols, new UIElement?[] { new Glyph95(icon), T0(name) }.Concat(rest).ToList(), on, false).Does(click, twice);
    FrameworkElement AppPicture(string name) => AppIcon(Vitals.Apps.FirstOrDefault(a => a.Name == name)?.ExePath, name, 16);
    /// A chart in a well, with a scale at the left and words below.
    FrameworkElement Chart(IReadOnlyList<(double x, double y)> pts, string[] scale, string[] below, Brush fill, Brush edge, double height, int rows = 4)
    {
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto, MinWidth = 24 }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.RowDefinitions.Add(new RowDefinition { Height = double.IsNaN(height) ? new GridLength(1, GridUnitType.Star) : new GridLength(height) }); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var marks = new Grid { Margin = new Thickness(0, -3, 4, -3) }; for (var i = 0; i < scale.Length; i++) marks.Children.Add(T0(scale[i]).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Right; t.VerticalAlignment = i == 0 ? VerticalAlignment.Top : i == scale.Length - 1 ? VerticalAlignment.Bottom : VerticalAlignment.Center; })); g.Children.Add(marks);
        var well = new Frame95(Bevel.Field, new Chart95(pts, fill, edge, rows)) { Fill = W95.Hi }; Grid.SetColumn(well, 1); g.Children.Add(well);
        var w = new Grid { Margin = new Thickness(0, 2, 0, 0) }; for (var i = 0; i < below.Length; i++) w.Children.Add(T0(below[i]).Also(t => t.HorizontalAlignment = i == 0 ? HorizontalAlignment.Left : i == below.Length - 1 ? HorizontalAlignment.Right : HorizontalAlignment.Center)); Grid.SetColumn(w, 1); Grid.SetRow(w, 1); g.Children.Add(w); return g;
    }
    static string Clock(DateTime t) => t.ToString("h tt");
    static List<(double x, double y)> Beats(IEnumerable<(double at, double bpm)> l, double lo, double hi) => l.Select(p => (p.at, Math.Clamp((p.bpm - lo) / (hi - lo), 0, 1))).ToList();

    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels)
    {
        if (pts.Count < 2) return new Border { Height = height }; double lo = min ?? pts.Min(p => p.v), hi = Math.Max(lo + 1e-6, max ?? pts.Max(p => p.v)), a = pts[0].t, b = Math.Max(a + 1e-6, pts[^1].t); var heart = key == "heart"; string S(double v) => Math.Abs(hi) >= 1e5 ? Fmt.Bytes(v) : $"{v:0}";
        return Chart(pts.Select(p => ((p.t - a) / (b - a), (p.v - lo) / (hi - lo))).ToList(), new[] { S(hi), S((lo + hi) / 2), S(lo) }, labels ?? new[] { "", "" }, heart ? W95.Green : W95.Blue, heart ? W95.DeepGreen : W95.Navy, height - (labels != null ? 15 + Grow : 0));
    }
    /// A small trend: gray, with a navy line, as high as its own highest.
    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height)
    {
        var top = max > 0 ? max : Math.Max(1e-6, values.DefaultIfEmpty(0).Max() * 1.15); var pts = values.Select((v, i) => (i / Math.Max(1.0, values.Count - 1), Math.Clamp(v / top, 0, 1))).ToList();
        if (height >= 30) return new Frame95(Bevel.Field, new Chart95(pts, key == "heart" ? W95.Green : W95.Blue, key == "heart" ? W95.DeepGreen : W95.Navy)) { Fill = W95.Hi, Height = height + 4 };
        return new Chart95(pts, W95.Face, W95.Navy, 0) { Height = 13, Width = 76, HorizontalAlignment = HorizontalAlignment.Left };
    }

    // MARK: Home

    static string? need; static readonly HashSet<string> put = new();

    public override UIElement Home(HomePage h) => Desk(new Tall(new Adapt(slim => new Adapt(tight => HomeGrid(h, slim, tight), 720), 850)));

    FrameworkElement HomeGrid(HomePage h, bool slim, bool tight)
    {
        var g = new Grid { Margin = new Thickness(12, 10, 10, 8) }; void Add(UIElement e, bool grows = false, double top = 5) { g.RowDefinitions.Add(new RowDefinition { Height = grows ? new GridLength(1, GridUnitType.Star) : GridLength.Auto }); ((FrameworkElement)e).Margin = new Thickness(0, g.RowDefinitions.Count == 1 ? 0 : top, 0, 0); Grid.SetRow(e, g.RowDefinitions.Count - 1); g.Children.Add(e); }
        var waiting = h.Waiting.Where(n => !put.Contains(n.Id)).ToList(); var sentence = h.Sentence + (Needs.Count > 0 ? $" Everything else on {Vitals.Computer} is doing well." : "");
        Add(Title95("appmark", HomePage.Greeting + ".", sentence, new Live(() => T0(Vitals.Now.ToString("dddd, MMMM d, h:mm tt"))) { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 6, 0, 0) }));
        if (waiting.Count > 0) Add(Group("What needs you now", Waiting95(h, waiting)));
        if (h.Notices() is { Count: > 0 } news) Add(Group("Worth knowing", Rows(news)));
        if (Slot("home", h) is { } extra) Add(extra);

        bool storage = HomePage.Shown("home.storage"), memory = HomePage.Shown("home.memory"); var row = new Grid();
        void Side(Grid to, FrameworkElement e, double width, bool first) { if (!first) to.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(11) }); to.ColumnDefinitions.Add(new ColumnDefinition { Width = width > 0 ? new GridLength(width + 14 * Grow) : new GridLength(1, GridUnitType.Star) }); Grid.SetColumn(e, to.ColumnDefinitions.Count - 1); to.Children.Add(e); }
        Side(row, Heart95(h), 0, true); if (!tight) { if (storage) Side(row, Storage95(h), 250, false); if (memory) Side(row, Memory95(h), 280, false); Add(row, true); }
        else { row.MinHeight = 250; Add(row, true); if (storage || memory) { var low = new Grid { Height = 312 + 9 * Grow }; if (storage) Side(low, Storage95(h), 0, true); if (memory) Side(low, Memory95(h), 0, !storage); Add(low); } }

        var cells = new List<(FrameworkElement e, double w)>(); if (HomePage.Shown("home.screentime")) { cells.Add((ScreenTime(), 243)); cells.Add((Day95(), 244)); } cells.Add((Downloads95(h), 0)); if (HomePage.Shown("home.recent")) cells.Add((Recent95(h), 0));
        for (var i = 0; i < cells.Count; i += slim ? 2 : 4) { var r = new Grid { Height = 166 + 8 * Grow }; var some = cells.Skip(i).Take(slim ? 2 : 4).ToList(); foreach (var (e, w) in some) Side(r, e, slim || some.Count < 3 ? 0 : w, r.Children.Count == 0); Add(r); }
        return g;
    }

    FrameworkElement Waiting95(HomePage h, List<Need> waiting)
    {
        if (waiting.All(n => n.Id != need)) need = waiting[0].Id; var now = waiting.First(n => n.Id == need); var cols = new[] { new Col("", 20), new Col("What", 280), new Col("Why", 0) }; var rows = new StackPanel();
        foreach (var n in waiting) { var x = n; rows.Children.Add(Row95(cols, n.Id.StartsWith("ask:") ? "helper" : Kit.Name(n.Icon) ?? "warning", n.Title, n.Id == need, () => { need = x.Id; h.RenderKeepingScroll(); }, x.Act, T0(n.Detail))); }
        var d = new DockPanel(); var buttons = Ui.V(6, Btn(now.Id.StartsWith("ask:") ? "_Review..." : now.Button, now.Act, true, min: 112).Also(b => b.HorizontalAlignment = HorizontalAlignment.Stretch), Btn("Not No_w", () => { if (now.Later != null) now.Later(); else put.Add(now.Id); h.Render(); }, min: 112)); buttons.Margin = new Thickness(9, 0, 0, 0); DockPanel.SetDock(buttons, Dock.Right); d.Children.Add(buttons);
        d.Children.Add(List(TableHead(cols, "", true, _ => { }), rows, Math.Max(52 + 2 * Grow, 22 + Grow + waiting.Count * (17 + Grow)))); return d;
    }

    FrameworkElement Heart95(HomePage h)
    {
        var line = Ui.Pulse(PulseSize.Big); AutomationProperties.SetName(line, "Heart"); var scope = new Scope95(line, 12) { MinHeight = 130, ToolTip = "Open Heart" }; scope.MouseLeftButtonUp += (_, _) => h.Shell.Go("heart");
        var facts = new Live(() =>
        {
            Grid Cells(params (string t, double w)[] c) { var g = new Grid(); foreach (var (t, w) in c) { if (g.Children.Count > 0) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(3) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = w > 3 ? new GridLength(w) : new GridLength(w, GridUnitType.Star) }); var e = Cell(Rich(t)); Grid.SetColumn(e, g.ColumnDefinitions.Count - 1); g.Children.Add(e); } return g; }
            var cpu = Readings.Processor(null); var hot = Readings.Heat(null); var bat = HomePage.Shown("home.battery") ? Readings.Battery(null) : null; var words = Vitals.Heart?.Diagnosis ?? "Finding a pulse.";
            var low = new List<(string, double)> { ($"Processor {cpu.Value}", 1), ($"Heat {hot.Value}", 1) }; if (bat != null) low.Add(($"Battery {bat.Value}, {bat.Who.ToLowerInvariant()}", 2)); return Ui.V(3, Cells(($"**{Vitals.Bpm:0} bpm**", 66 + 6 * Grow), ($"**{Vitals.Word}.** {words}", 1)), Cells(low.ToArray()));
        }) { Margin = new Thickness(0, 4, 0, 9) };
        var d = new DockPanel(); var foot = Foot95(new Live(() => T0(HeartPage.OnFor)), Btn("_Open Heart", () => h.Shell.Go("heart"))); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); DockPanel.SetDock(facts, Dock.Bottom); d.Children.Add(facts); d.Children.Add(scope); return Group("Heart", d).Also(x => x.MinHeight = 288 + 9 * Grow);
    }

    FrameworkElement Storage95(HomePage h)
    {
        FrameworkElement Line95(Brush? key, string name, string value) { var l = Ui.H(6); if (key != null) l.Children.Add(new Border { Width = 13, Height = 13, Background = key, BorderBrush = W95.Dark, BorderThickness = new Thickness(One) }); l.Children.Add(T0(name)); return Ui.Row(l, key != null ? Rich($"**{value}**") : T0(value)); }
        var d = new DockPanel(); var b = Btn("Free Up _Space", () => h.Shell.Go("clean")); b.HorizontalAlignment = HorizontalAlignment.Right; DockPanel.SetDock(b, Dock.Bottom); d.Children.Add(b);
        d.Children.Add(new Live(() => { var s = Vitals.Snap; var v = Ui.V(6, new Pie95(s.DiskFree / Math.Max(1.0, s.DiskTotal)) { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 4, 0, 4) }, Line95(W95.Blue, "Used", Fmt.Gb(s.DiskTotal - s.DiskFree)), Line95(W95.Pink, "Free", Fmt.Gb(s.DiskFree)), new Rule95(), Line95(null, "In all", Fmt.Gb(s.DiskTotal))); if (Leftovers.Total is double t) v.Children.Add(Line95(null, "Could be freed", Fmt.Gb(t))); return v; }));
        return Group("Storage", d);
    }

    FrameworkElement Memory95(HomePage h)
    {
        var cols = new[] { new Col("", 20), new Col("App", 0), new Col("Memory", 66, null, true) }; void See() { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); }
        var d = new DockPanel(); var foot = Foot95(new Live(() => { var s = Vitals.Snap; return Rich($"**{Fmt.Ram(s.MemUsed).Replace(" GB", "")} of {Fmt.Ram(s.MemTotal)}** in use"); }), Btn("See _Apps", See)); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot);
        var list = new Live(() => { var v = new StackPanel(); foreach (var a in Vitals.RealApps.OrderByDescending(a => a.Memory).Take(4)) v.Children.Add(TableRow(cols, new UIElement?[] { AppPicture(a.Name), T0(a.Name), T0(Fmt.Ram(a.Memory)) }, false, false).Does(null, See)); return List(TableHead(cols, "", true, _ => { }), v); }) { Margin = new Thickness(0, 8, 0, 9), Height = 90 + 5 * Grow };
        DockPanel.SetDock(list, Dock.Bottom); d.Children.Add(list);
        d.Children.Add(new Live(() =>
        {
            // the last hour when it has been written down, else the last 90 seconds
            var end = Demo.On ? new DateTimeOffset(Demo.Now).ToUnixTimeSeconds() : Time.Now; var hour = (Demo.On ? Demo.History() : HealthLog.Shared.Samples).Where(x => x.T >= end - 3600).ToList(); var gb = Math.Max(1, Math.Round(Vitals.Snap.MemTotal / 1073741824.0));
            var pts = hour.Count >= 6 ? hour.Select(x => ((x.T - end + 3600) / 3600, x.Mem / 100)).ToList() : Vitals.Mem.Select((m, i) => (i / Math.Max(1.0, Vitals.Mem.Count - 1), m / 100)).ToList();
            return Chart(pts, new[] { $"{gb:0}", $"{gb / 2:0}", "0" }, new[] { hour.Count >= 6 ? "1 hour ago" : "90 seconds ago", "Now" }, W95.Blue, W95.Navy, double.NaN);
        }, 6)); return Group("Memory", d);
    }

    FrameworkElement ScreenTime()
    {
        var day = HomePage.Day(); var v = new StackPanel(); v.Children.Add(Rich(day.Screen >= 60 ? $"**{Fmt.Span(day.Screen)}** in all" : "It starts counting now.").Also(t => t.Margin = new Thickness(0, 0, 0, 5))); var most = day.Apps.Count > 0 ? day.Apps.Max(a => a.Secs) : 1;
        foreach (var a in day.Apps.Take(4)) { var g = new Grid { Height = 27 + Grow }; foreach (var w in new[] { new GridLength(1, GridUnitType.Star), new GridLength(80), new GridLength(1, GridUnitType.Star) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); } Put(T0(a.Name), 0); Put(new Bar95(a.Secs / most), 1); Put(T0(Fmt.Span(a.Secs)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); v.Children.Add(g); }
        return Group("Screen time, last 24 hours", v);
    }
    FrameworkElement Day95()
    {
        var day = HomePage.Day(); var now = Vitals.Now; var d = new DockPanel(); var foot = Ui.V(5, new Rule95(), Ui.Row(Rich($"Average **{day.Average:0}**"), Rich($"Highest **{day.High:0}**{(day.HighAt is DateTime t ? $" at {t:h:mm tt}" : "")}"))); foot.Margin = new Thickness(0, 6, 0, 0); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot);
        d.Children.Add(Chart(Beats(day.Heart, 40, 120), new[] { "120", "80", "40" }, new[] { Clock(now), Clock(now.AddHours(12)), "Now" }, W95.Green, W95.DeepGreen, double.NaN)); return Group("Heart, last 24 hours", d);
    }
    FrameworkElement Files95(IEnumerable<(UIElement icon, string name, string end, Action open)> l, double width)
    {
        var cols = new[] { new Col("", 20), new Col("Name", 0), new Col("", width, null, true) }; var v = new StackPanel(); foreach (var (i, n, e, o) in l) v.Children.Add(TableRow(cols, new UIElement?[] { i, T0(n), T0(e) }, false, false).Does(null, o).Also(r => { r.ToolTip = n; AutomationProperties.SetName(r, $"{n}, {e}"); })); return List(null, v, 72 + 4 * Grow);
    }
    FrameworkElement Downloads95(HomePage h)
    {
        var d = new DockPanel(); var b = Btn("Ti_dy Downloads", () => h.Shell.Go("tool:tidy")); b.HorizontalAlignment = HorizontalAlignment.Right; DockPanel.SetDock(b, Dock.Bottom); d.Children.Add(b); var old = HomePage.OldDownloads;
        d.Children.Add(Ui.V(7, old is { count: > 0 } o ? Rich($"**{Fmt.Gb(o.bytes)}** you have not opened in 90 days") : T0("Nothing old is waiting there."), Files95(OldDownloads.Now.Select(f => ((UIElement)Ui.FileIcon(f.path, false, 16), f.name, Fmt.Gb(f.size), (Action)(() => h.Shell.Go("tool:tidy")))), 62)).Also(v => v.VerticalAlignment = VerticalAlignment.Top)); return Group("Downloads", d);
    }
    FrameworkElement Recent95(HomePage h)
    {
        var d = new DockPanel(); var b = Btn("Open Fi_les", () => h.Shell.Go("files")); b.HorizontalAlignment = HorizontalAlignment.Right; DockPanel.SetDock(b, Dock.Bottom); d.Children.Add(b); var l = HomePage.Recent;
        d.Children.Add(Ui.V(7, T0(l.Count > 0 ? "Newest first" : "Files you open show up here."), Files95(l.Take(4).Select(f => ((UIElement)Ui.FileIcon(f.Path, false, 16), f.Name, f.When, (Action)(() => h.OpenRecent(f)))), 68)).Also(v => v.VerticalAlignment = VerticalAlignment.Top)); return Group("Recent files", d);
    }

    // MARK: Heart

    static string part = "cpu"; static string? app;
    UIElement Heart(HeartPage h)
    {
        var g = new Grid { Margin = new Thickness(12) }; void Add(UIElement e, double top, bool grows = false) { g.RowDefinitions.Add(new RowDefinition { Height = grows ? new GridLength(1, GridUnitType.Star) : GridLength.Auto }); ((FrameworkElement)e).Margin = new Thickness(0, top, 0, 0); Grid.SetRow(e, g.RowDefinitions.Count - 1); g.Children.Add(e); }
        Add(Title95("heart", "Heart", "One heartbeat for the whole computer: processor, memory, heat, disk, and battery together. Lower is calmer."), 0);
        var line = Ui.Pulse(PulseSize.Heart); var scope = new Scope95(line, 16) { MinHeight = 150 }; var facts = new Live(() => { var d = new DockPanel(); void C(string t, double w, bool end) { var e = Cell(Rich(t), w); e.Margin = new Thickness(end ? 3 : 0, 0, end ? 0 : 3, 0); DockPanel.SetDock(e, end ? Dock.Right : Dock.Left); d.Children.Add(e); } C($"**{Vitals.Bpm:0} bpm**", 90, false); C(HeartPage.OnFor, 160 + 14 * Grow, true); C($"Health {HeartPage.Health} of 100", 130 + 10 * Grow, true); d.Children.Add(Cell(Rich($"**{Vitals.Word}.** {HeartPage.Sentence}"))); return d; }) { Margin = new Thickness(0, 4, 0, 0) };
        var now = new DockPanel(); DockPanel.SetDock(facts, Dock.Bottom); now.Children.Add(facts); now.Children.Add(scope); Add(Group("Right now", now), 11, true); Add(Keyed("What is _driving it:"), 11);
        var cols = new[] { new Col("", 20), new Col("Part", 100), new Col("Level", 150), new Col("Now", 190), new Col("What is behind it", 0) }; Live rows = null!, behind = null!;
        rows = new Live(() => { var v = new StackPanel(); foreach (var r in h.Lines) { var x = r; v.Children.Add(TableRow(cols, new UIElement?[] { new Glyph95(IconOf(r.Id)), T0(r.Name), new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Width = 134, Height = 13, HorizontalAlignment = HorizontalAlignment.Left }, T0($"{r.Value} {r.Of}".Trim()), T0(r.Who) }, r.Id == part, false).Also(b => { b.MinHeight = 19 + Grow; b.ToolTip = (r.Tip + " Double-click for more.").Trim(); }).Does(() => { part = x.Id; rows.Refresh(); behind.Refresh(); }, x.Open)); } return v; });
        Add(List(TableHead(cols, "", true, _ => { }), rows, double.NaN), 4);
        behind = new Live(() =>
        {
            var c = new[] { new Col("", 20), new Col("App", 0), new Col("Processor", 70, null, true), new Col("Memory", 70, null, true) }; var top = (part is "mem" ? Vitals.RealApps.OrderByDescending(a => a.Memory) : Vitals.RealApps.OrderByDescending(a => a.Cpu).ThenByDescending(a => a.Memory)).Take(5).ToList(); if (top.All(a => a.Id != app)) app = top.FirstOrDefault()?.Id; var v = new StackPanel();
            foreach (var a in top) { var x = a; v.Children.Add(TableRow(c, new UIElement?[] { AppIcon(a.ExePath, a.Name, 16), T0(a.Name), T0($"{a.Cpu:0}%"), T0(Fmt.Ram(a.Memory)) }, a.Id == app, false).Does(() => { app = x.Id; behind.Refresh(); })); }
            void Quit() { if (Demo.On || top.FirstOrDefault(a => a.Id == app) is not { } a) return; Monitor.Shared.Quit(a); h.Shell.Toast($"Asked {a.Name} to quit."); }
            var foot = Foot95(T0("Quitting asks the app to save first."), Btn("_Quit App", Quit), Btn("See _All Apps", () => h.Shell.Go("apps"))); foot.Margin = new Thickness(0, 8, 0, 0); return Group($"Behind {h.Lines.FirstOrDefault(l => l.Id == part)?.Name ?? "it"}", Ui.V(0, List(TableHead(c, "", true, _ => { }), v, 107 + 6 * Grow), foot));
        });
        var (low, high) = HeartPage.Lately90; var day = HomePage.Day(); var last = new Grid(); foreach (var w in new[] { new GridLength(17, GridUnitType.Star), new GridLength(11), new GridLength(10, GridUnitType.Star), new GridLength(11), new GridLength(10, GridUnitType.Star) }) last.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { Grid.SetColumn(e, c); last.Children.Add(e); }
        FrameworkElement Graph(string name, FrameworkElement chart, FrameworkElement foot) { var d = new DockPanel(); foot.Margin = new Thickness(0, 4, 0, 0); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); d.Children.Add(chart); return Group(name, d); }
        Put(behind, 0); Put(new Live(() => { var (lo, hi) = HeartPage.Lately90; var l = Vitals.BpmHistory; return Graph("Last 90 seconds", Chart(Beats(l.Select((b, i) => (i / Math.Max(1.0, l.Count - 1), b)), 40, 120), new[] { "120", "80", "40" }, new[] { "90 seconds ago", "Now" }, W95.Green, W95.DeepGreen, double.NaN), Ui.Row(Rich($"Lowest **{lo}**"), Rich($"Highest **{hi}**"))); }), 2);
        Put(Graph("Last 24 hours", Chart(Beats(day.Heart, 40, 120), new[] { "120", "80", "40" }, new[] { Clock(Vitals.Now), "Now" }, W95.Green, W95.DeepGreen, double.NaN), Foot95(Rich($"Average **{day.Average:0}**"), Btn("Health Histor_y", () => h.Shell.Go("tool:history")))), 4); last.Height = 178 + 9 * Grow; Add(last, 9);
        Add(new Live(() => { var t = h.Tips; return t.Count == 0 ? new Border() : Group("Try this", Rows(t.Select(x => (UIElement?)Item(new Glyph95(Kit.Name(x.Symbol) ?? "info"), x.Title, x.Detail, x.ActionLabel != null ? Btn(x.ActionLabel, () => x.Action?.Invoke()) : null, null, "plain")))); }, 6), 5); if (Slot("heart.foot", h) is { } extra) Add(extra, 6);
        return Desk(new Tall(g));
    }

    // MARK: Files

    public override Col[] FileColumns => new Col[] { new("", 20), new("Name", 0, "name"), new("Size", 78, "size", true), new("Type", 112, "kind"), new("Modified", 130, "date") };
    public override string FileDate(DateTime d) => d == default ? "" : d.ToString("M/d/yy h:mm tt");

    UIElement Files(FilesPage f)
    {
        var g = new Grid(); var two = f.Panes.Count > 1; var preview = f.PreviewOn; g.ColumnDefinitions.Add(new ColumnDefinition()); if (preview) { g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(7) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(252 + 14 * Grow) }); }
        var lists = new Grid(); for (var i = 0; i < f.Panes.Count; i++)
        {
            var n = i; var p = f.Panes[i]; if (i > 0) lists.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(4) }); lists.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel();
            if (two)
            {
                // each its own path, and a way up
                var name = T0(p.Dir == "::drives" ? "This PC" : p.Dir, n == f.ActiveIndex); name.VerticalAlignment = VerticalAlignment.Center; var head = Ui.Row(Ui.H(2, Tool("up", null, p.Up, "Up One Level"), Tool("back", null, p.GoBack, "Back").Also(b => b.IsEnabled = p.Back.Count > 0), Tool("forward", null, p.GoForward, "Forward").Also(b => b.IsEnabled = p.Forward.Count > 0), name.Also(t => t.Margin = new Thickness(4, 0, 0, 0)))); head.Margin = new Thickness(0, 0, 0, 2); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head);
            }
            d.Children.Add(new Frame95(Bevel.Field, f.PaneBody(i)) { Fill = W95.Hi }); d.PreviewMouseDown += (_, _) => { if (n != f.ActiveIndex) f.Activate(n); }; Grid.SetColumn(d, lists.ColumnDefinitions.Count - 1); lists.Children.Add(d);
        }
        // what narrows the list, under it
        var a = f.Active; var words = Ui.Field(a.Filter); words.Width = 170; words.TextChanged += (_, _) => f.Filter(f.ActiveIndex, words.Text); AutomationProperties.SetName(words, "Name contains"); var label = Keyed("Name cont_ains:"); Keys95.Add('A', words, () => words.Focus());
        var by = Ui.Combo(new List<(string, string)> { ("name", "Name"), ("size", "Size"), ("kind", "Type"), ("date", "Modified") }, a.Sort, k => { if (k != a.Sort) f.SortBy(a, k); }, 96, "Sort by"); var hidden = Ui.Check("Hidden files", Store.Bool("files.hidden"), on => { Store.Set("files.hidden", on); foreach (var p in f.Panes) p.Load(); });
        var bar = Ui.H(6, label, words, T0("Sort by:").Also(t => t.Margin = new Thickness(8, 0, 0, 0)), by, hidden.Also(x => x.Margin = new Thickness(8, 0, 0, 0))); foreach (FrameworkElement e in bar.Children) e.VerticalAlignment = VerticalAlignment.Center; bar.Margin = new Thickness(1, 6, 1, 2);
        var left = new DockPanel(); DockPanel.SetDock(bar, Dock.Bottom); left.Children.Add(bar); var rule = new Rule95 { Margin = new Thickness(0, 6, 0, 0) }; DockPanel.SetDock(rule, Dock.Bottom); left.Children.Add(rule); left.Children.Add(lists); g.Children.Add(left);
        var side = new Border(); if (preview) { Grid.SetColumn(side, 2); g.Children.Add(side); }
        void Show() { if (preview) side.Child = Preview95(f); if (f.Shell.View is Shell95 s) { s.Status(); s.Refresh(); } }
        f.Picked = Show; if (preview) side.Child = Preview95(f); f.Dispatcher.BeginInvoke(() => (f.Shell.View as Shell95)?.Status()); return g;
    }

    FrameworkElement Preview95(FilesPage f)
    {
        var l = f.PickedItems; var d = new DockPanel(); var well = new Frame95(Bevel.Field, null) { Fill = W95.Hi, Height = 112 }; DockPanel.SetDock(well, Dock.Top);
        if (l.Count != 1) { d.Children.Add(well); d.Children.Add(T0(l.Count == 0 ? "Pick a file to see it here." : $"{l.Count:N0} items picked, {Fmt.Bytes(l.Sum(i => (double)i.Size))}", l.Count > 1, true).Also(t => t.Margin = new Thickness(4, 9, 4, 0))); return d; }
        var it = l[0]; var pic = new Border { Child = FileIcon(it.Path, it.Kind, it.Dir, 64), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }; well.Child = pic; d.Children.Add(well);
        if (!Demo.On && !it.Dir) Task.Run(() => Thumbs.Get(it.Path, 256)).ContinueWith(t => { if (t.Result != null) pic.Child = new Image { Source = t.Result, MaxHeight = 104, MaxWidth = 240, Stretch = Stretch.Uniform }.Also(i => RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.HighQuality)); }, TaskScheduler.FromCurrentSynchronizationContext());
        var buttons = Ui.H(6, Btn("_Open", () => f.Open(f.Active, it)), Btn("_Properties", () => Props.Show(it.Path))); buttons.HorizontalAlignment = HorizontalAlignment.Right; buttons.Margin = new Thickness(0, 6, 0, 2); DockPanel.SetDock(buttons, Dock.Bottom); d.Children.Add(buttons);
        FrameworkElement Say(string a, string b) { var g = new Grid { MinHeight = 17 + Grow, Margin = new Thickness(4, 0, 4, 0) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(62 + 6 * Grow) }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.Children.Add(T0(a)); var v = T0(b, wrap: true); Grid.SetColumn(v, 1); g.Children.Add(v); return g; }
        var v = new StackPanel(); v.Children.Add(T0(it.Name, true, true).Also(t => t.Margin = new Thickness(4, 9, 4, 7))); v.Children.Add(Say("Type:", Kinds.Say(it.Kind))); var size = new Border { Child = Say("Size:", it.Dir && it.Size == 0 ? "Counting" : Fmt.Bytes(it.Size)) }; v.Children.Add(size); if (it.Modified != default) v.Children.Add(Say("Modified:", it.Modified.ToString("MMMM d, yyyy"))); v.Children.Add(Say("Folder:", Path.GetDirectoryName(it.Path) ?? it.Path));
        if (it.Dir && it.Size == 0) { if (Demo.On) size.Child = Say("Size:", ""); else Task.Run(() => FS.Size(it.Path, 100_000)).ContinueWith(t => size.Child = Say("Size:", Fmt.Bytes(t.Result)), TaskScheduler.FromCurrentSynchronizationContext()); }
        if (f.Active.Dir != "::drives")
        {
            var (level, why) = FilesPage.Verdict(it.Path); var head = level switch { "Safe to delete" => "Yes, it is safe to delete.", "Probably safe" => "Probably.", "Check first" => "Look first.", "Keep" => "Better not.", _ => "No. Windows needs it." };
            var words = new DockPanel(); var icon = new Glyph95(level is "Don't touch" or "Keep" ? "warning" : "info", 32) { Margin = new Thickness(0, 0, 8, 0), VerticalAlignment = VerticalAlignment.Top }; DockPanel.SetDock(icon, Dock.Left); words.Children.Add(icon); words.Children.Add(Ui.V(12, T0(head, true, true), T0(why, wrap: true)));
            var can = Ui.V(11, words); if (level != "Don't touch") can.Children.Add(Btn("Move to Recycle _Bin", () => f.Trash(new() { it.Path }), level is "Safe to delete" or "Probably safe").Also(b => b.HorizontalAlignment = HorizontalAlignment.Right));
            v.Children.Add(Group("Can I delete this?", can).Also(x => x.Margin = new Thickness(0, 8, 0, 0))); if (level != "Don't touch") v.Children.Add(T0("If you change your mind, click Undo.", wrap: true).Also(t => t.Margin = new Thickness(4, 10, 4, 0)));
        }
        d.Children.Add(Ui.Scroller(v)); return d;
    }

    // MARK: Free Up Space

    static string group = "downloads"; static bool parts; static DateTime? checkedAt;
    UIElement Space(CleanPage c)
    {
        var s = Vitals.Snap; double all = s.DiskTotal / 1e9, free = s.DiskFree / 1e9, tick = c.PickedBytes / 1e9, used = Math.Max(0, all - free); if (c.AllMeasured) checkedAt ??= Vitals.Now; else checkedAt = null; var groups = c.Groups; if (groups.All(x => x.Id != group)) group = groups.FirstOrDefault()?.Id ?? ""; var now = groups.FirstOrDefault(x => x.Id == group);
        var g = new Grid { Margin = new Thickness(12) }; void Add(UIElement? e, double top, bool grows = false) { if (e == null) return; g.RowDefinitions.Add(new RowDefinition { Height = grows ? new GridLength(1, GridUnitType.Star) : GridLength.Auto }); var f = (FrameworkElement)e; f.Margin = new Thickness(0, top, 0, 0); Grid.SetRow(f, g.RowDefinitions.Count - 1); g.Children.Add(f); }
        Add(Title95("space", "Free Up Space", c.Working != null ? "Clearing. This can take a minute." : "Tick what you no longer need. Your own files go to the Recycle Bin, and the space comes back when the bin is emptied."), 0); Add(c.Done(), 8);
        var map = new DriveMap95(used, tick, free); AutomationProperties.SetName(map, $"Drive C. {used - tick:0.#} GB in use, {tick:0.#} GB ticked, {free:0} GB free."); map.ToolTip = "Each square is an amount, not a place on the drive.";
        FrameworkElement Key(char k, string t) => Ui.H(5, new MapKey95(k), T0(t)); var keys = Ui.Row(Ui.H(24, Key('u', $"In use, {Fmt.Gb((used - tick) * 1e9)}"), Key('t', $"Ticked, {Fmt.Gb(tick * 1e9)}"), Key('f', $"Free, {Fmt.Gb(free * 1e9)}")), T0($"Each square is {map.Each} GB."));
        var root = Demo.On ? "C:" : Path.GetPathRoot(Places.Home)?.TrimEnd('\\') ?? "C:"; Add(Group($"Drive ({root}), {Fmt.Gb(s.DiskTotal)}", Ui.V(9, new Frame95(Bevel.Field, map) { Fill = W95.Hi, Padding = new Thickness(4, 4, 0, 4) }, keys)), 9);

        var cols = new[] { new Col("", 20), new Col("Item", 0), new Col("Is it safe?", 180), new Col("Size", 80, "size", true), new Col("Items", 56, null, true) }; var rows = new StackPanel();
        foreach (var t in groups)
        {
            var x = t; var name = Ui.H(4, new Glyph95(t.Id switch { "backups" => "backup", "downloads" => "download", "trash" => "trash", _ when t.Safe => "cache", _ => "folder" }), new Name95 { Child = T0(t.Title), On = t.Id == group });
            var r = new RowBox { MinHeight = 19 + Grow, Cursor = Cursors.Arrow }; var h = Table.Frame(Fit(cols)); void Put(FrameworkElement e, int col, bool right = false) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.Margin = new Thickness(col == 0 ? 4 : col == 1 ? 2 : 6, 0, 6, 0); Grid.SetColumn(e, col); h.Children.Add(e); }
            Put(Tick(c.IsTicked(t), c.IsPartly(t), 13, () => { group = x.Id; c.Toggle(x); }, t.Title), 0); Put(name, 1); Put(T0(t.Id == "trash" ? "No. Gone for good" : t.Id == "downloads" ? "Yes. Not opened in 90 days" : t.Safe ? "Yes. Apps make new ones" : "Your call"), 2); Put(T0(!c.Measured(t) ? "Counting" : Fmt.Gb(t.Size)), 3, true); Put(T0(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Count}" : $"{t.Count:N0}"), 4, true); r.Child = h; r.Does(() => { group = x.Id; c.RenderKeepingScroll(); }, () => c.Toggle(x));
            var m = new ContextMenu(); m.Items.Add(Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin..." : "Clear Only This...", () => c.Clear(x))); m.Items.Add(Shell.Menu("Look Again", c.Refresh)); r.ContextMenu = m; rows.Children.Add(r);
        }
        FrameworkElement Sum(string a, string b) => Ui.Row(Rich(a), Rich(b)).Also(r => r.Height = 18 + Grow); var caches = c.PickedTargets.Where(t => t.Safe).Sum(c.Bytes) / 1e9; var get = Ui.V(0, Sum("Free now", Fmt.Gb(free * 1e9)), Sum($"Ticked, of {Fmt.Gb(c.Total)} in all", Fmt.Gb(tick * 1e9)), new Rule95 { Margin = new Thickness(0, 4, 0, 4) }, Sum("**Free after you empty the Recycle Bin**", $"**{Fmt.Gb((free + tick) * 1e9)}**"), T0(caches > 0 && caches < tick ? "Until then, you can bring your files back." : tick > 0 && caches == 0 ? "Until then, you can undo it." : "", wrap: true).Also(t => t.Margin = new Thickness(0, 2, 0, 0)));
        Add(new Adapt(slim =>
        {
            var list = Ui.V(4, Keyed("_Choose what to remove:"), List(TableHead(cols, "size", false, _ => { }), rows.Parent is Decorator was ? Free(was, rows) : rows).Also(l => l.MinHeight = 102 + 5 * Grow)); var sum = Group("What you get back", get.Parent is Decorator old ? Free(old, get) : get, new Thickness(9, 9, 9, 6)); if (slim) { sum.Margin = new Thickness(0, 8, 0, 0); return Ui.V(0, list, sum); }
            var two = new Grid(); two.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(61, GridUnitType.Star) }); two.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) }); two.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(38, GridUnitType.Star) }); two.Children.Add(list); sum.Margin = new Thickness(0, 11 + Grow, 0, 0); Grid.SetColumn(sum, 2); two.Children.Add(sum); return two;
        }, 760), 10);
        if (now != null) Add(About(c, now), 9); if (Slot("clean.done", c) is { } extra) Add(extra, 6);
        Add(new Border { MinHeight = 4 }, 0, true); Add(Foot95(T0(checkedAt is DateTime at ? $"Last checked today at {at:h:mm tt}" : "Looking for things that could go."), Btn("Check _Again", c.Refresh), Btn(c.PickedBytes > 0 && c.Working == null ? $"Free _Up {Fmt.Gb(c.PickedBytes)}" : c.ButtonText, c.ClearPicked, true, min: 112).Also(b => b.IsEnabled = c.CanClear)), 6);
        c.Dispatcher.BeginInvoke(() => (c.Shell.View as Shell95)?.Status()); return Desk(new Tall(g));
        static UIElement Free(Decorator from, UIElement e) { from.Child = null; return e; }
    }

    FrameworkElement About(CleanPage c, CleanTarget t)
    {
        var few = t.Parts.Count > 0; var d = new DockPanel(); var i = new Glyph95(t.Id switch { "downloads" => "download", "backups" => "phone", "trash" => "trash", _ => "archive" }, 32) { Margin = new Thickness(0, 0, 12, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        if (few) { var b = Btn(parts ? "Hide Fi_les" : "See Fi_les", () => { parts = !parts; c.RenderKeepingScroll(); }); b.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); }
        d.Children.Add(T0($"{t.Detail}{(t.Count > 0 && t.Id != "downloads" ? $" There {(t.Count == 1 ? "is 1 thing" : $"are {t.Count:N0} things")} in it." : "")}", wrap: true).Also(x => x.VerticalAlignment = VerticalAlignment.Center)); if (!few || !parts) return Group($"About {t.Title}", d);
        // each file, to keep or let go
        var cols = new[] { new Col("", 20), new Col("Name", 0), new Col("Size", 80, null, true) }; var rows = new StackPanel(); foreach (var p in t.Parts.Take(300)) { var x = p; rows.Children.Add(TableRow(cols, new UIElement?[] { Tick(c.PartPicked(t, p), false, 13, () => c.TogglePart(t, x), p.Name), Ui.H(4, FileIcon(p.Path, Pane.KindOf(p.Path), !Demo.On && Directory.Exists(p.Path), 16), T0(p.Name)), T0(Fmt.Gb(p.Size)) }, false, false).Does(null, () => Platform.Reveal(x.Path)).Also(r => { r.MinHeight = 19 + Grow; r.ToolTip = $"{x.Path}\nDouble-click to show it in File Explorer."; })); }
        if (t.Parts.Count > 300) rows.Children.Add(T0($"And {t.Parts.Count - 300:N0} smaller things, {Fmt.Gb(t.Parts.Skip(300).Sum(x => x.Size))}.").Also(x => x.Margin = new Thickness(6, 3, 6, 3)));
        var all = Ui.H(6, Btn("Tick All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Btn("Tick None", () => c.SetParts(t, new()))); all.HorizontalAlignment = HorizontalAlignment.Right; return Group($"About {t.Title}", Ui.V(8, d, List(TableHead(cols, "", true, _ => { }), rows, Math.Min(190, 26 + Grow + Math.Min(300, t.Parts.Count) * (19 + Grow))), all));
    }

    // MARK: Apps

    static string? running;
    UIElement Apps(AppsPage a)
    {
        var cols = new[] { new Col("", 20), new Col("App", 0, "name"), new Col("Processor", 76, "cpu", true), new Col("Memory", 76, "memory", true), new Col("Last 90 seconds", 110) }; Live rows = null!, foot = null!; AppUsage? Now() => a.Shown.FirstOrDefault(x => x.Id == running) ?? a.Shown.FirstOrDefault();
        rows = new Live(() =>
        {
            var v = new StackPanel(); var on = Now()?.Id;
            foreach (var x in a.Shown)
            {
                var u = x; v.Children.Add(TableRow(cols, new UIElement?[] { AppIcon(x.ExePath, x.IsSystem ? "Windows" : x.Name, 16), T0(x.IsSystem ? "Windows" : x.Name), T0($"{x.Cpu:0}%"), T0(Fmt.Ram(x.Memory)), Spark(x.History, 0, "app", 13) }, x.Id == on, false).Does(() => { running = u.Id; rows.Refresh(); foot.Refresh(); }, () => a.MenuFor(u).Items.OfType<MenuItem>().First(m => (m.Header as string)?.Contains("Processes") == true).RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent))).Also(r => { r.ContextMenu = a.MenuFor(u); r.ToolTip = "Double-click to see its processes."; }));
                if (a.IsOpen(x)) foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var q = p; v.Children.Add(TableRow(cols, new UIElement?[] { null, T0($"      {p.Name}, {p.Pid}"), T0(Fmt.Pct(p.Cpu)), T0(Fmt.Ram(p.Memory)), null }, false, false).Also(r => { r.ToolTip = p.Path; if (!u.IsSystem) r.ContextMenu = new ContextMenu { Items = { Shell.Menu("End...", () => a.End(u, q)) } }; })); }
            }
            if (v.Children.Count == 0) v.Children.Add(T0("Nothing by that name is running.").Also(t => t.Margin = new Thickness(6))); return v;
        });
        foot = new Live(() => { var x = Now(); var quits = x is { IsSystem: false }; return Foot95(T0(x == null ? "" : x.IsSystem ? "Windows itself. There is nothing to quit." : $"{x.Name} has {x.Processes.Count} process{(x.Processes.Count == 1 ? "" : "es")}. Quitting asks it to save first."), Btn(quits ? $"_Quit {x!.Name}" : "Quit", () => a.Quit(x!)).Also(b => b.IsEnabled = quits), Btn("See Fi_les", () => { if (x?.ExePath is { } p) Platform.Reveal(p); }).Also(b => b.IsEnabled = x?.ExePath != null || Demo.On)); });
        a.Redraw = () => { rows.Refresh(); foot.Refresh(); }; var words = Ui.Field(a.Words); words.Width = 170; words.TextChanged += (_, _) => a.Words = words.Text; AutomationProperties.SetName(words, "Name contains"); Keys95.Add('A', words, () => words.Focus()); Press more = null!; more = Btn("Sho_w...", () => Nav.Open(more, a.More())); var find = Ui.H(6, Keyed("Name cont_ains:"), words, more); foreach (FrameworkElement e in find.Children) e.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { Margin = new Thickness(12) }; void Dock_(FrameworkElement e, Dock at, Thickness m) { e.Margin = m; DockPanel.SetDock(e, at); d.Children.Add(e); }
        Dock_(new Live(() => Title95("apps", "Apps", a.Sentence)), Dock.Top, new Thickness(0, 0, 0, 10)); Dock_(find, Dock.Top, new Thickness(0, 0, 0, 7)); Dock_(foot, Dock.Bottom, new Thickness(0, 9, 0, 0)); d.Children.Add(List(TableHead(cols, a.SortedBy, a.Ascending, a.Sort), rows, 0).Also(l => l.Height = double.NaN)); return Desk(d);
    }

    // MARK: Hardware: a property page

    UIElement Hardware(HardwarePage h)
    {
        FrameworkElement Facts(IEnumerable<(string, string)> l) { var v = Ui.V(0); foreach (var (a, b) in l) v.Children.Add(Fact(a, b)); return v; }
        var col = new StackPanel { Margin = new Thickness(12) }; col.Children.Add(Title95("hardware", "Hardware", h.Sentence));
        var cols = new[] { new Col("", 20), new Col("Part", 100), new Col("Level", 150), new Col("Now", 190), new Col("What is behind it", 0) }; var rows = new Live(() => { var v = new StackPanel(); foreach (var r in h.Lines.Append(new Reading("net", "Network", Math.Min(1, (Vitals.Snap.NetIn + Vitals.Snap.NetOut) / 12_500_000), null, false, false, Fmt.Rate(Vitals.Snap.NetIn), "coming in", $"{Fmt.Rate(Vitals.Snap.NetOut)} going out", "The bar is full at 100 Mbps.", () => NetDetail.Show(h.Shell)))) { var x = r; v.Children.Add(TableRow(cols, new UIElement?[] { new Glyph95(IconOf(r.Id)), T0(r.Name), new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Width = 134, Height = 13, HorizontalAlignment = HorizontalAlignment.Left }, T0($"{r.Value} {r.Of}".Trim()), T0(r.Who) }, false, false).Also(b => { b.MinHeight = 19 + Grow; b.ToolTip = (r.Tip + " Double-click for more.").Trim(); }).Does(null, x.Open)); } return v; });
        col.Children.Add(T0("How hard each part is working. Double-click one to see more.").Also(t => t.Margin = new Thickness(0, 11, 0, 4))); col.Children.Add(List(TableHead(cols, "", true, _ => { }), rows));
        var picture = new Frame95(Bevel.Field, new Glyph95("computer", 96) { HorizontalAlignment = HorizontalAlignment.Center }) { Fill = W95.Hi, Width = 150, Height = 130, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 7, 11, 0) }; var low = new DockPanel { Margin = new Thickness(0, 8, 0, 0) }; DockPanel.SetDock(picture, Dock.Left); low.Children.Add(picture);
        low.Children.Add(new Live(() => Ui.V(5, Group("What is inside", Facts(h.Parts)), Group("How it has held up", Facts(h.Wear))), 8)); col.Children.Add(low);
        var b = Ui.H(6, Btn("Drive Hea_lth", () => h.Shell.Go("tool:diskhealth")), Btn("Te_mperatures and Fans", () => h.Shell.Go("tool:sensors"))); b.HorizontalAlignment = HorizontalAlignment.Right; b.Margin = new Thickness(0, 9, 0, 0); col.Children.Add(b); return Desk(Ui.Scroller(col));
    }

    // MARK: Tools

    UIElement ToolsPage(ToolsHub t)
    {
        var v = new StackPanel { Margin = new Thickness(10, 6, 10, 10) };
        foreach (var (name, tools) in t.Groups)
        {
            var head = Ui.Row(T0(name, true)); head.Margin = new Thickness(2, v.Children.Count == 0 ? 2 : 10, 2, 3); v.Children.Add(head); v.Children.Add(new Border { Height = One, Background = W95.Shadow, Margin = new Thickness(2, 0, 2, 4) }); var w = new WrapPanel();
            foreach (var x in tools) { var d = x; w.Children.Add(Tile(x.Symbol, x.Title, x.Blurb, () => t.Open(d)).Also(e => { e.Width = 92 + 6 * Grow; e.MinHeight = 74 + 2 * Grow; e.ContextMenu = t.MenuFor(d); })); } v.Children.Add(w);
        }
        var page = new DockPanel { Margin = new Thickness(12) }; var title = Title95("tools", "Tools", "Click one to open it. Right-click one to pin it to the tree."); title.Margin = new Thickness(0, 0, 0, 10); DockPanel.SetDock(title, Dock.Top); page.Children.Add(title); page.Children.Add(new Frame95(Bevel.Field, Ui.Scroller(v)) { Fill = W95.Hi }); return Desk(page);
    }
}
