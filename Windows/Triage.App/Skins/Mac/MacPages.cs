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

public sealed partial class MacSkin
{
    public override UIElement? Takeover(PageBase page) => page switch
    {
        HeartPage h => Heart(h), AppsPage a => Apps(a), CleanPage c => Space(c), ToolsHub t => ToolsWindow(t), FilesPage { OnPhone: false } f => Files(f), _ => base.Takeover(page),
    };

    /// A white block with the usual margins.
    static Border Pad(UIElement e, double l = 18, double t = 11, double r = 16, double b = 11) => new() { Child = e, Padding = new Thickness(l, t, r, b) };
    static Grid Columns(params (UIElement e, GridLength w)[] parts) { var g = new Grid(); foreach (var (e, w) in parts) { g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); Grid.SetColumn(e, g.ColumnDefinitions.Count - 1); g.Children.Add(e); } return g; }
    static readonly GridLength Rest = new(1, GridUnitType.Star);
    static StackPanel Key(string kind, string word) => Side(6, new Border { Width = 12, Height = 12, BorderBrush = Brushes.Black, BorderThickness = new Thickness(1), Child = new Pat(kind) }, Small(word));

    // MARK: Home

    public override UIElement Home(HomePage h)
    {
        var shell = h.Shell; Posts posts = null!; bool Day = HomePage.Shown("home.screentime"), Recent = HomePage.Shown("home.recent");
        var finder = MacShell.Finder(shell);
        if (shell.View is MacShell v) { v.Search = finder; finder.Unloaded += (_, _) => { if (v.Search == finder && shell.Route != "home") v.Search = null; }; }
        var hello = Large(HomePage.Greeting + "."); AutomationProperties.SetHeadingLevel(hello, AutomationHeadingLevel.Level1); var calm = BpmWord.Level(Vitals.Bpm) == 0;
        var look = Stack(At(Small(Vitals.Now.ToString("dddd, MMMM d")), 0, -3).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), Columns((At(Bold("Find:"), 0, 3, 8), GridLength.Auto), (finder, Rest)).Also(g => g.Margin = new Thickness(0, 6, 0, 0)), At(Small("Find a file, or say what you want done"), 42, 5));
        var top = Columns((Stack(hello, At(Ui.T(h.Sentence + (Needs.Count > 0 && calm ? " Otherwise your PC is running easy." : ""), 13), 0, 6)), Rest), (look, new GridLength(290))).Also(g => { g.Margin = new Thickness(18, 14, 16, 0); g.Height = Big ? 67 : 61; g.SizeChanged += (_, e) => g.ColumnDefinitions[1].Width = new GridLength(e.NewSize.Width < 620 ? 230 : 290); });

        var col = new StackPanel(); col.Children.Add(top); col.Children.Add(Line1());
        foreach (var n in h.Waiting) { col.Children.Add(NeedRow(n)); col.Children.Add(Line1()); }
        if (Needs.Count > h.Waiting.Count) { col.Children.Add(Pad(Button("See All in Alerts", () => shell.Go("tool:alerts"), false, null, false).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left))); col.Children.Add(Line1()); }
        foreach (var n in h.Notices()) { col.Children.Add(Pad(n, t: 2, b: 2)); col.Children.Add(Line1()); }

        // the pulse
        var paper = Paper(Ui.Pulse(PulseSize.Big), 150); paper.Cursor = Cursors.Arrow; paper.Background = Brushes.Transparent; paper.ToolTip = "Open Heart"; paper.MouseLeftButtonUp += (_, _) => shell.Go("heart");
        var number = new Live(() => Stack(new StackPanel { Orientation = Orientation.Horizontal, Children = { Huge($"{Vitals.Bpm:0}"), At(Bold("bpm"), 8, 38) } }, At(Large(Vitals.Word), 0, 6), At(Small($"Health {HeartPage.Health} of 100"), 0, 4)));
        var beside = new Grid { Width = 150, Children = { number, Button("Open Heart", () => shell.Go("heart"), false, null, false).Also(b => { b.VerticalAlignment = VerticalAlignment.Bottom; b.HorizontalAlignment = HorizontalAlignment.Left; }) } };
        col.Children.Add(Pad(Stack(new Live(() => Ends(Bold("Heart"), Ui.T(HeartPage.Sentence, 13))), Columns((paper, Rest), (At(beside, 20), GridLength.Auto)).Also(g => g.Margin = new Thickness(0, 9, 0, 0))), b: 14)); col.Children.Add(Line1());

        // four parts, split by dotted lines
        var day = HomePage.Day(); var parts = new List<FrameworkElement>();
        if (Day)
        {
            var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); var used = Stack(Bold("Screen time, last 24 hours"), At(Large(Fmt.Span(day.Screen)), 0, 6), new Border { Height = 5 });
            foreach (var a in day.Apps.Take(4)) used.Children.Add(Columns((Ui.T(a.Name, 13).Also(t => t.VerticalAlignment = VerticalAlignment.Center), new GridLength(88)), (new MacBar(12, ("dark", a.Secs / most)).Also(b => b.VerticalAlignment = VerticalAlignment.Center), Rest), (Ui.T(Fmt.Span(a.Secs), 13).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Right; t.VerticalAlignment = VerticalAlignment.Center; }), new GridLength(60))).Also(g => g.Height = 25));
            parts.Add(Pad(used));
            parts.Add(Pad(DayParts(day, 126)));
        }
        if (HomePage.OldDownloads is var (count, bytes) && count > 0)
            parts.Add(Pad(Tall(Stack(Bold("Downloads"), At(Large(Fmt.Gb(bytes)), 0, 6), At(Ui.T($"{count} file{(count == 1 ? "" : "s")} you haven't opened in 90 days.", 13, wrap: true), 0, 6)), Side(13, Button("Tidy Downloads…", () => shell.Go("tool:tidy"), false, null, false), Button("Show Files", () => shell.Go("place:" + (Demo.On ? Demo.Downloads : Places.Downloads)), false, null, false)))));
        else if (Recent) parts.Add(Pad(Tall(Stack(Bold("Downloads"), At(Ui.T("Nothing old is sitting in Downloads.", 13, wrap: true), 0, 8)), Side(13, Button("Show Files", () => shell.Go("place:" + Places.Downloads), false, null, false)))));
        if (Recent)
        {
            var files = Stack(Bold("Recent files"), new Border { Height = 7 });
            foreach (var f in HomePage.Recent.Take(4)) { var file = f; files.Children.Add(new Press(Part.Nav, Ends(Side(7, Ui.FileIcon(f.Path, false, 16), Ui.Lbl(f.Name)), Ui.Lbl(f.When)), () => h.OpenRecent(file), $"{f.Name}, {f.When}") { Height = 24, Padding = new Thickness(18, 0, 16, 0), Margin = new Thickness(-18, 0, -16, 0), HorizontalContentAlignment = HorizontalAlignment.Stretch, Cursor = Cursors.Arrow, ToolTip = Platform.Tilde(f.Path) }); }
            if (HomePage.Recent.Count == 0) files.Children.Add(Ui.T("Files you open show up here.", 13)); parts.Add(Pad(files));
        }
        var quarters = new Adapt(narrow => Quarters(parts, narrow), 600); col.Children.Add(quarters);
        // in a small window what's usually beside it comes last, one under another
        var small = new Border { Visibility = Visibility.Collapsed }; col.Children.Add(small);

        var about = new MacWin($"{Vitals.Computer} Info", null, key: "about"); var info = new Live(() => About(h)); about.Body = new ScrollViewer { Content = info, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Focusable = false };
        var busiest = BusiestApps(shell, "Busiest Apps", "memory");
        posts = new Posts("Home", new MacWin("Home", col, scroll: true), null, about, busiest) { Main = 780, Side = 340, Least = 560, First = 446 };
        // the last row reaches down to the window's edge
        col.SizeChanged += (_, _) => Reach(); col.Loaded += (_, _) => Reach(); void Reach() { if (Ui.Find<ScrollContentPresenter>(posts.MainWindow) is not { ActualHeight: > 0 } view) return; var rest = view.ActualHeight - (col.ActualHeight - quarters.ActualHeight); if (small.Child != null) rest = 0; if (Math.Abs(quarters.MinHeight - Math.Max(0, rest)) > 0.5) quarters.MinHeight = Math.Max(0, Math.Floor(rest)); }
        posts.SizeChanged += (_, _) => Dispatcher_(Reach); void Dispatcher_(Action a) => posts.Dispatcher.BeginInvoke(a, System.Windows.Threading.DispatcherPriority.Loaded);
        void Fit() { var alone = !posts.Together; if (alone == (small.Child != null)) return; small.Child = alone ? Stack(Line1(), new Live(() => About(h))) : null; small.Visibility = alone ? Visibility.Visible : Visibility.Collapsed; }
        posts.Fitted += Fit; posts.Loaded += (_, _) => Fit(); return posts;
    }
    /// Words at the top, buttons at the bottom of whatever height there is.
    static Grid Tall(FrameworkElement top, FrameworkElement buttons) { top.VerticalAlignment = VerticalAlignment.Top; buttons.VerticalAlignment = VerticalAlignment.Bottom; var g = new Grid(); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition { MinHeight = 34 }); Grid.SetRow(buttons, 1); g.Children.Add(top); g.Children.Add(buttons); return g; }
    static UIElement Quarters(List<FrameworkElement> parts, bool narrow)
    {
        foreach (var p in parts) if (p.Parent is Panel was) was.Children.Remove(p);
        var g = new Grid(); if (narrow || parts.Count == 1) { var v = new StackPanel(); foreach (var p in parts) { if (v.Children.Count > 0) v.Children.Add(DotLine()); v.Children.Add(p); } return v; }
        g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1) }); g.ColumnDefinitions.Add(new ColumnDefinition());
        for (var i = 0; i < parts.Count; i++)
        {
            if (i % 2 == 0) { if (i > 0) { g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1) }); var line = new Pat("dots"); Grid.SetRow(line, g.RowDefinitions.Count - 1); Grid.SetColumnSpan(line, 3); g.Children.Add(line); } g.RowDefinitions.Add(new RowDefinition { Height = i >= parts.Count - 2 && i > 0 ? Rest : GridLength.Auto }); }
            Grid.SetRow(parts[i], g.RowDefinitions.Count - 1); Grid.SetColumn(parts[i], i % 2 * 2); g.Children.Add(parts[i]);
        }
        var down = new Pat("dots"); Grid.SetColumn(down, 1); Grid.SetRowSpan(down, Math.Max(1, g.RowDefinitions.Count)); g.Children.Add(down); return g;
    }

    /// The last 24 hours of the heart: 24 bars, from the first whole hour to now.
    static FrameworkElement DayParts(HomePage.DayFacts d, double height, bool title = true)
    {
        var end = Vitals.Now; var from = end.AddHours(-24); var first = from.Date.AddHours(Math.Ceiling(from.TimeOfDay.TotalHours)); var hours = new double[24];
        foreach (var (at, bpm) in d.Heart) { var i = (int)Math.Floor((from.AddHours(at * 24) - first).TotalHours); if (i is >= 0 and < 24) hours[i] = Math.Max(hours[i], bpm); }
        var say = d.Heart.Count > 2 ? $"bpm on average. Highest was {d.High:0}{(d.HighAt is DateTime t ? $", at {t:h:mm tt}" : "")}." : "Counting starts now.";
        var labels = Enumerable.Range(0, 24).Select(i => i == 23 ? "Now" : i % 6 == 0 && i < 20 ? first.AddHours(i).ToString("h tt") : "").ToArray();
        return Stack(title ? At(Bold("Heart, last 24 hours"), 0, 0, 0, 6) : null, new StackPanel { Orientation = Orientation.Horizontal, Children = { Large($"{d.Average:0}"), At(Ui.T(say, 13), 8, 12) } },
            new MacBars(hours.Select((b, i) => ((double)i, b)).ToList(), 126, true, new[] { 60.0, 120 }, labels, 24, words: true) { Height = height, Margin = new Thickness(0, title ? 2 : 14, 0, 0) });
    }

    /// This computer, as Get Info shows it.
    FrameworkElement About(HomePage h)
    {
        var s = Vitals.Snap; var shell = h.Shell; Press pop = null!;
        pop = new Press(Part.Popup, Ui.H(10, Ui.Lbl(Vitals.Computer, 13, FontWeights.Bold), new KitIcon("down", 16)), () => Nav.Open(pop, Nav.Computers(shell)), $"{Vitals.Computer}. This PC, and your phones") { Height = 20, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
        var state = $"{(Vitals.Degrees is double d ? $"{d:0} °C" : "")}{(s.Battery is { } b ? $"{(Vitals.Degrees != null ? ", " : "")}{(b.Charging ? "charging" : b.OnAC ? "plugged in" : "not plugged in")}" : "")}"; if (state.Length == 0) state = Vitals.Word + ".";
        var v = Stack(Ends(Side(12, new KitIcon("computer", 32), Stack(Bold(HeartPage.OnFor), At(Ui.T(char.ToUpper(state[0]) + state[1..], 13), 0, 2))), pop));
        void Part_(string name, string value, MacBar bar, params UIElement?[] more) { v.Children.Add(DotLine(13, 11)); v.Children.Add(Ends(Bold(name), Ui.T(value, 13))); v.Children.Add(At(bar, 0, 8)); foreach (var m in more) if (m != null) v.Children.Add(m); }
        MacBar Bar(Reading r) => new MacBar(20, (r.Past ? "black" : "medium", r.Fraction)) { Mark = r.Mark, ToolTip = r.Tip.Length > 0 ? r.Tip : null };
        foreach (var r in h.Lines.Concat(h.Lines.Any(l => l.Id == "cpu") ? Array.Empty<Reading>() : new[] { Readings.Processor(() => shell.Go("apps")) }))
        {
            var open = r.Open;
            if (r.Id == "disk")
            {
                var could = Math.Min(Leftovers.Total ?? 0, s.DiskTotal - (double)s.DiskFree); var total = Math.Max(1.0, s.DiskTotal);
                var bar = could > 0 ? new MacBar(20, ("medium", r.Fraction - could / total), ("black", could / total)) { Mark = r.Mark, ToolTip = r.Tip } : Bar(r);
                Part_("Storage", $"{Fmt.Gb(s.DiskFree)} free of {Fmt.Gb(s.DiskTotal)}", bar, At(Side(14, Key("medium", "In use"), could > 0 ? Key("black", $"Could be freed, {Fmt.Gb(could)}") : null, Key("white", "Free")), 0, 7), At(Button("Free Up Space…", () => shell.Go("clean"), false, null, false), 0, 11).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left));
            }
            else if (r.Id == "mem") Part_("Memory", $"{Fmt.Ram(s.MemUsed).Replace(" GB", "")} of {Fmt.Ram(s.MemTotal)} used", Bar(r), At(Button("All Apps", () => open?.Invoke(), false, null, false), 0, 11).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left));
            else Part_(r.Name, r.Id == "battery" ? $"{r.Value}, {char.ToLowerInvariant(r.Who[0])}{r.Who[1..]}" : r.Value, Bar(r));
        }
        return Pad(v, 18, 12, 18, 14);
    }

    // MARK: Apps in a small window: pick one, then quit it

    static string? pickedApp;
    /// The busiest apps, sorted by one thing. The first is picked for you.
    MacWin BusiestApps(Shell shell, string title, string by, FrameworkElement? head = null)
    {
        var list = new Live(() =>
        {
            var apps = (by == "cpu" ? Vitals.RealApps.OrderByDescending(a => a.Cpu).ThenByDescending(a => a.Memory) : Vitals.RealApps.OrderByDescending(a => a.Memory)).Take(12).ToList(); var now = apps.FirstOrDefault(a => a.Id == pickedApp) ?? apps.FirstOrDefault();
            var rows = new AsFit(); rows.Children.Add(new Border { Height = 12 });
            foreach (var a in apps)
            {
                var app = a; var on = a == now;
                var cells = Cells(Side(8, Ui.AppIcon(a.ExePath, a.Name, 16), Ui.T(a.Name, 13)), Ui.T(Fmt.Ram(a.Memory), 13), Ui.T($"{a.Cpu:0}%", 13));
                Border face = on ? new Framed() : new Border(); face.Height = 26; face.Padding = new Thickness(18, 0, 18, 0); face.Background = Brushes.Transparent; face.Child = cells;
                rows.Children.Add(new Press(Part.Line, face, () => { pickedApp = app.Id; Ui.Find<Live>(shell, l => l.Uid == "apps:" + title)?.Refresh(); }, $"{a.Name}, {Fmt.Ram(a.Memory)}, {a.Cpu:0}%") { Cursor = Cursors.Arrow });
            }
            var d = new DockPanel(); void Top(UIElement e) { DockPanel.SetDock(e, Dock.Top); d.Children.Add(e); }
            if (head != null) { if (head.Parent is Decorator was) was.Child = null; Top(new Border { Child = head }); Top(Line1()); }
            FrameworkElement Under(string t, bool on) => new Border { Child = Small(t), BorderBrush = Brushes.Black, BorderThickness = new Thickness(0, 0, 0, on ? 1 : 0), HorizontalAlignment = HorizontalAlignment.Right };
            Top(new Border { Height = 20, Padding = new Thickness(18, 0, 18, 0), Child = Cells(Small("Name"), Under("Memory", by != "cpu"), Under("Processor", by == "cpu")) }); Top(Line1());
            var foot = Stack(Line1(), At(Ui.T("Quit asks an app to save first.", 13), 18, 9), At(Side(13, now != null ? Button($"Quit {(now.Name.Length > 16 ? now.Name[..15] + "…" : now.Name)}", () => { if (Demo.On) return; Monitor.Shared.Quit(now); shell.Toast($"Asked {now.Name} to quit."); }, false, null, false) : null, Button("All Apps", () => shell.Go("apps"), false, null, false)), 18, 8, 0, 13)); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot);
            d.Children.Add(rows); return d;
        }) { Uid = "apps:" + title, VerticalContentAlignment = VerticalAlignment.Stretch };
        return new MacWin(title, list, key: title);
    }
    static Grid Cells(FrameworkElement a, FrameworkElement b, FrameworkElement c)
    {
        foreach (var e in new[] { a, b, c }) e.VerticalAlignment = VerticalAlignment.Center; b.HorizontalAlignment = c.HorizontalAlignment = HorizontalAlignment.Right;
        return Columns((a, Rest), (b, new GridLength(80)), (c, new GridLength(80)));
    }
    /// A pick in a window that isn't in front: a line around it. In front it's black.
    sealed class Framed : Border
    {
        public Framed() { SnapsToDevicePixels = true; }
        protected override void OnRender(DrawingContext dc) { base.OnRender(dc); Ink.Frame(dc, new Rect(RenderSize), null); }
    }

    // MARK: Apps: pick one, and what it is stands beside it

    UIElement Apps(AppsPage p)
    {
        var shell = p.Shell; Posts posts = null!; var info = new MacWin("Info", null, key: "app"); var find = Ui.Field(p.Words); AutomationProperties.SetName(find, "Name contains"); Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, p.More()), "More", 14, false);
        AppUsage? Now() { var l = p.Shown; return l.FirstOrDefault(a => a.Id == pickedApp) ?? l.FirstOrDefault(a => !a.IsSystem) ?? l.FirstOrDefault(); }
        static string Name(AppUsage a) => a.IsSystem ? "Windows" : a.Name; Live list = null!, foot = null!; string? about = null;
        Col[] Cols() => new Col[] { new("", 34), new("Name", 0, "name"), new("Last 90 seconds", posts is { ActualWidth: < 700 } ? 1 : 120), new("Processor", 90, "cpu", true), new("Memory", 90, "memory", true) };
        void Pick(AppUsage a) { pickedApp = a.Id; list.Refresh(); foot.Refresh(); Info(); }
        list = new Live(() =>
        {
            var v = new StackPanel { Margin = new Thickness(0, 4, 0, 8) }; var now = Now(); if (about != null && now?.Id != about) { about = null; p.Dispatcher.BeginInvoke(Info); } var cols = Cols(); foreach (var a in p.Shown)
            {
                var app = a; var row = Table.Row(cols, new UIElement?[] { a.IsSystem ? new KitIcon("computer", 16) : Ui.AppIcon(a.ExePath, a.Name, 16), Ui.T(Name(a), 13), cols[2].Width > 1 ? new Border { Background = Brushes.White, Child = new MacTrace(a.History, 20) { Height = 14, Width = 100, Margin = new Thickness(2, 1, 2, 1) }, HorizontalAlignment = HorizontalAlignment.Left } : null, Ui.T($"{a.Cpu:0}%", 13), Ui.T(Fmt.Ram(a.Memory), 13) }, a == now, () => Pick(app), () => { Pick(app); posts.Show(info); });
                row.MinHeight = 26 * Look.Density; row.ContextMenu = p.MenuFor(a); AutomationProperties.SetName(row, $"{Name(a)}, processor {a.Cpu:0}%, memory {Fmt.Ram(a.Memory)}"); v.Children.Add(row);
            }
            if (v.Children.Count == 0) v.Children.Add(Empty("apps", "Nothing matches.", "Try fewer letters.", null)); return v;
        });
        foot = new Live(() =>
        {
            var a = Now(); var on = a is { IsSystem: false }; FrameworkElement B(string t, Action act, bool can) => Button(t, act, false, null, false).Also(b => { b.IsEnabled = can; b.Margin = new Thickness(0, 0, 13, 0); });
            return Stack(Line1(), At(new StackPanel { Orientation = Orientation.Horizontal, Children = { B("Quit", () => p.Quit(a!), on), B("Force Quit…", () => { if (Ui.Confirm($"Force {a!.Name} to quit?", "It closes at once, and anything not saved in it is lost.", "Force Quit", "Apps", danger: true)) p.Quit(a, true); }, on), B("Show in Explorer", () => Platform.Reveal(a!.ExePath!), a?.ExePath != null), posts is { Together: false } ? B("Get Info", () => posts.Show(info), a != null) : new Border() } }, 18, 12, 0, 13));
        });
        void Info()
        {
            if (Now() is not { } a) { info.Title = "Info"; info.Body = null; return; }
            about = a.Id; info.Title = $"{Name(a)} Info"; info.Body = new MacScroll { Content = new Live(() =>
            {
                a = p.Shown.FirstOrDefault(x => x.Id == a.Id) ?? a; var v = Stack(Side(12, a.IsSystem ? new KitIcon("computer", 32) : new KitIcon("apps", 32), Stack(Ui.T(Name(a), 13, FontWeights.Bold, wrap: true).Also(t => t.MaxWidth = 210), At(Ui.T(a.IsSystem ? "Windows itself" : "An app", 13), 0, 2))), DotLine(13, 11),
                    Fact("Processor", $"{a.Cpu:0}%"), Fact("Memory", Fmt.Ram(a.Memory)), Fact("Processes", $"{a.Processes.Count}"), DotLine(11, 11), At(Ui.T(a.IsSystem ? "This is what keeps your PC going. There's nothing here to quit." : a.Cpu > 50 ? "It's working hard. If you didn't ask it to, quit it and open it again." : "Nothing here needs fixing. Quit asks it to save first.", 13, wrap: true), 0, 0, 0, 12), Bold("What it's made of"), new Border { Height = 5 });
                foreach (var q in a.Processes.OrderByDescending(q => q.Cpu).ThenByDescending(q => q.Memory).Take(40)) { var proc = q; v.Children.Add(Ends(Ui.T(q.Name, 13), a.IsSystem ? Ui.T(Fmt.Ram(q.Memory), 13) : Side(8, Ui.T(Fmt.Ram(q.Memory), 13), Button("End", () => p.End(a, proc), false, null, true))).Also(e => { e.Height = 24; e.ToolTip = $"{q.Name}, {q.Pid}"; })); }
                return Pad(v, 16, 14, 12, 14);
            }) };
        }
        var head = new Border(); void Head() => head.Child = TableHead(Cols(), p.SortedBy, p.Ascending, p.Sort).Also(h => h.Margin = new Thickness(0, 0, 15, 0)); find.TextChanged += (_, _) => p.Words = find.Text;
        var top = Ends(Ui.T(p.Sentence, 13, FontWeights.Bold, wrap: true), Side(8, Bold("Find:"), find.Also(f => f.Width = 130), more)); top.Height = 42; top.Margin = new Thickness(18, 0, 16, 0);
        var body = new DockPanel(); foreach (var e in new UIElement[] { top, Line1(), head }) { DockPanel.SetDock(e, Dock.Top); body.Children.Add(e); } body.Children.Add(new MacScroll { Content = list });
        posts = new Posts("Apps", new MacWin("Apps", body) { Foot = foot }, null, info) { Main = 740, Side = 290, Least = 560 }; p.Redraw = () => { list.Refresh(); foot.Refresh(); Info(); };
        posts.Fitted += () => { Head(); list.Refresh(); foot.Refresh(); }; Head(); Info(); return posts;
    }

    // MARK: Heart

    static string pickedLine = "cpu";
    UIElement Heart(HeartPage h)
    {
        var shell = h.Shell; Posts posts = null!; var side = new Border(); var info = new MacWin("Processor Info", side, key: "behind"); var rows = new Border();
        var top = new Live(() => Ends(new StackPanel { Orientation = Orientation.Horizontal, Children = { Huge($"{Vitals.Bpm:0}"), At(Bold("bpm"), 12, 37), At(Large(Vitals.Word), 24, 20) } }, Stack(Ui.T($"Health {HeartPage.Health} of 100", 13).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), At(Ui.T("One heartbeat for your whole PC", 13), 0, 2)).Also(v => v.VerticalAlignment = VerticalAlignment.Bottom)).Also(d => d.Margin = new Thickness(18, 12, 16, 12)));
        var line = Ui.Pulse(PulseSize.Heart); line.Height = 200; AutomationProperties.SetName(line, "Heart"); line.ToolTip = HeartPage.About;
        var ninety = new Live(() => { var (low, high) = HeartPage.Lately90; return Pad(Stack(Ends(Bold("The last 90 seconds"), Ui.T($"Lowest {low}, highest {high}", 13)), Columns((new Grid { Width = Look.TextScale > 1.05 ? 30 : 22, Children = { Small($"{high}"), Small($"{low}").Also(t => t.VerticalAlignment = VerticalAlignment.Bottom) } }, GridLength.Auto), (Ui.Spark(Vitals.BpmHistory.Select(b => b - low + 1).ToList(), Math.Max(6, high - low + 2), "heart", 34), Rest)).Also(g => { g.Margin = new Thickness(0, 5, 0, 0); g.Height = 34; }))); });
        void Rows() => rows.Child = new Live(() =>
        {
            var v = Stack(Line1()); foreach (var r in h.Lines)
            {
                if (v.Children.Count > 1) v.Children.Add(DotLine()); var id = r.Id; var on = id == pickedLine && posts.Together; var g = ReadingRow(r); g.Height = 44;
                v.Children.Add(new Press(Part.Nav, g, () => { pickedLine = id; if (posts.Together) { Rows(); Info(); } else r.Open?.Invoke(); }, $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}") { On = on, Padding = new Thickness(0), HorizontalContentAlignment = HorizontalAlignment.Stretch, Cursor = Cursors.Arrow });
            }
            v.Children.Add(Line1()); return v;
        });
        void Info()
        {
            var r = h.Lines.FirstOrDefault(l => l.Id == pickedLine) ?? h.Lines[0]; info.Title = $"{r.Name} Info";
            FrameworkElement Head(Reading x, string say) => Pad(Side(12, new KitIcon(IconOf(x.Id), 32), Stack(Bold($"{x.Name}, {MacSkin.Short(x)}"), At(Ui.T(say, 13, wrap: true).Also(t => t.MaxWidth = 300), 0, 2))), 18, 14, 14, 12);
            if (r.Id is "cpu" or "mem") { var w = BusiestApps(shell, "behind " + r.Id, r.Id == "cpu" ? "cpu" : "memory", Head(r, r.Past ? "This is where it's working hard." : "Nothing here needs fixing. You can still quit an app.")); side.Child = Take(w); return; }
            var facts = new List<UIElement?>(); UIElement? buttons = null; var s = Vitals.Snap;
            switch (r.Id)
            {
                case "hot": foreach (var a in Vitals.RealApps.OrderByDescending(a => a.Cpu).Take(4)) facts.Add(Ends(Side(8, Ui.AppIcon(a.ExePath, a.Name, 16), Ui.T(a.Name, 13)), Ui.T($"{a.Cpu:0}%", 13)).Also(e => e.Height = 26)); buttons = Button("Temperatures and Fans", () => shell.Go("tool:sensors"), false, null, false); break;
                case "disk": facts.Add(Fact("In use", Fmt.Gb(s.DiskTotal - (double)s.DiskFree))); facts.Add(Fact("Free", Fmt.Gb(s.DiskFree))); if (Leftovers.Total is double t) facts.Add(Fact("Could go", Fmt.Gb(t))); if (Leftovers.Biggest is { } big) facts.Add(Fact("The biggest", $"{big.name}, {Fmt.Gb(big.size)}")); buttons = Side(13, Button("Free Up Space…", () => shell.Go("clean"), false, null, false), Button("Disk Map", () => shell.Go("tool:diskmap"), false, null, false)); break;
                default: if (s.Battery is { } b) { facts.Add(Fact("Now", $"{b.Percent:0}%")); if (b.Health is double w) facts.Add(Fact("Holds", $"{w:0}% of what it did when new")); if (b.Cycles is int c) facts.Add(Fact("Charged", $"{c} times")); } buttons = Button("Battery Settings", () => Platform.Open("ms-settings:batterysaver"), false, null, false); break;
            }
            var d = new DockPanel(); var head = Stack(Head(r, r.Past ? r.Who : r.Who.TrimEnd('.') + ". Nothing here needs fixing."), Line1()); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); var foot = Stack(Line1(), At((FrameworkElement)buttons!, 18, 13, 0, 13)); ((FrameworkElement)buttons!).HorizontalAlignment = HorizontalAlignment.Left; DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot);
            d.Children.Add(Pad(Stack(facts.ToArray()), 18, 13)); side.Child = d;
        }
        var tips = new Live(() => { var v = new StackPanel(); var t = h.Tips; if (t.Count == 0) return v; v.Children.Add(Pad(Section("Try this", null, base_Rows(t.Select(x => (UIElement?)Ui.Item(Ui.Icon(x.Symbol, 28), x.Title, x.Detail, x.ActionLabel != null ? Ui.Btn(x.ActionLabel, () => x.Action?.Invoke()) : null)))), t: 0)); return v; }, seconds: 6);
        FrameworkElement base_Rows(IEnumerable<UIElement?> r) => this.Rows(r);
        var buttons2 = new WrapPanel { Margin = new Thickness(18, 10, 0, 4) };
        foreach (var (t, r) in new[] { ("Health History", "tool:history"), ("Hardware", "hardware"), ("Temperatures and Fans", "tool:sensors"), ("Alerts…", "tool:alerts") }) buttons2.Children.Add(Button(t, () => shell.Go(r), false, null, false).Also(b => b.Margin = new Thickness(0, 0, 13, 8)));
        var awake = Store.Bool("remote.keepAwake"); buttons2.Children.Add(Ui.Check("Keep Awake", awake, on => Triage.Remote.RemoteServer.Shared.SetKeepAwake(on, "This PC")).Also(c => { c.Margin = new Thickness(4, 0, 0, 8); c.ToolTip = "This PC doesn't sleep while your phone can reach it."; }));
        var body = Stack(top, Line1(), line, Line1(), ninety, Line1(), At(Ends(Bold("What's driving it"), Ui.T("Select one to see what's behind it.", 13)), 18, 11, 16, 9), rows, tips, buttons2);
        var day = HomePage.Day(); var busy = day.Heart.Count(p => BpmWord.Level(p.bpm) > 0) * 24.0 / Math.Max(1, day.Heart.Count); var history = new MacWin("Heart, Last 24 Hours", null, key: "day");
        var hd = new DockPanel(); var hf = Stack(Line1(), At(Ui.T(busy < 0.05 ? "Calm all day." : busy < 2.5 ? "Calm nearly all day." : $"Busy or more for {Math.Round(busy)} hours.", 13), 18, 9), At(Button("Health History", () => shell.Go("tool:history"), false, null, false), 18, 8, 0, 13).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left)); DockPanel.SetDock(hf, Dock.Bottom); hd.Children.Add(hf); var chart = (StackPanel)DayParts(day, 200, false); hd.Children.Add(Pad(chart, 18, 12, 18, 8)); history.Body = hd;
        hd.SizeChanged += (_, e) => ((FrameworkElement)chart.Children[^1]).Height = Math.Clamp(Math.Floor(e.NewSize.Height - 66 - 12 - 32 - 14 - 12), 90, 240);
        posts = new Posts("Heart", new MacWin("Heart", body, scroll: true), null, info, history) { Main = 720, Side = 350, Least = 560 }; posts.Fitted += () => { Rows(); Info(); }; posts.Loaded += (_, _) => { Rows(); Info(); };
        posts.SizeChanged += (_, e) => line.Height = Math.Clamp(Math.Floor((e.NewSize.Height - 522) / 8) * 8, 136, 240);
        Rows(); Info(); return posts;
    }
    /// What's inside a window, for another one.
    static UIElement? Take(MacWin w) { var b = w.Body; w.Body = null; return b; }

    // MARK: Free Up Space

    static string pickedGroup = "";
    UIElement Space(CleanPage c)
    {
        var shell = c.Shell; var s = Vitals.Snap; var groups = c.Groups; var total = Math.Max(1.0, s.DiskTotal); Posts posts = null!; if (groups.All(g => g.Id != pickedGroup)) pickedGroup = groups.FirstOrDefault(c.IsTicked)?.Id ?? groups.FirstOrDefault()?.Id ?? "";
        var ready = c.PickedBytes; var used = 1 - s.DiskFree / total; var fraction = Math.Min(used, ready / total);
        var head = Pad(Stack(Large(c.Working != null ? c.Working + "." : ready > 0 ? $"{Fmt.Gb(ready)} is ready to free." : c.AllMeasured ? c.Total > 0 ? "Nothing is marked." : "There's nothing to clear." : "Looking for things that could go."), At(Ui.T("The boxes with an X go. Click a box to add it or leave it out.", 13, wrap: true), 0, 6),
            At(new MacBar(20, ("medium", used - fraction), ("black", fraction)), 0, 11), At(Side(14, Key("medium", "In use"), Key("black", $"Ready to free, {Fmt.Gb(ready)}"), Key("white", $"Free now, {Fmt.Gb(s.DiskFree)} of {Fmt.Gb(s.DiskTotal)}")), 0, 13)), t: 14, b: 13);
        var body = Stack(head, Line1(), new Border { Height = 20, Padding = new Thickness(18, 0, 16, 0), Child = Columns((At(Small("Name"), 72, 4), Rest), (At(Small("What happens"), 0, 4), new GridLength(170)), (At(Small("Size"), 0, 4).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), new GridLength(70))) }, Line1());
        MacWin? inside = null; void Fill() { if (inside != null) Group(inside, c, c.Groups.FirstOrDefault(g => g.Id == pickedGroup)); }
        foreach (var g in groups)
        {
            var t = g; var tick = Tick(c.IsTicked(t), c.IsPartly(t), 12, () => { pickedGroup = t.Id; c.Toggle(t); }, t.Title); var trash = t.Id == "trash";
            var what = trash ? ("Gone for good.", "No Undo.") : t.Safe ? ("Safe.", "Deleted now.") : ("Your call.", "Goes to the Recycle Bin.");
            var words = Stack(Bold(t.Title), At(Ui.T(t.Detail, 13, wrap: true), 0, 3, 12)); words.VerticalAlignment = VerticalAlignment.Center;
            var row = Columns((tick.Also(x => x.HorizontalAlignment = HorizontalAlignment.Left), new GridLength(26)), (new KitIcon(t.Id switch { "trash" => "trash", "backups" => "phone", "downloads" => "folder", _ when t.Safe => "apps", _ => Kit.Name(t.Symbol) ?? "folder" }, 32) { HorizontalAlignment = HorizontalAlignment.Left }, new GridLength(46)), (words, Rest),
                (Stack(Ui.T(what.Item1, 13), At(Ui.T(what.Item2, 13), 0, 2)).Also(v => v.VerticalAlignment = VerticalAlignment.Center), new GridLength(170)), (Bold(!c.Measured(t) ? "Counting" : Fmt.Gb(t.Size)).Also(v => { v.HorizontalAlignment = HorizontalAlignment.Right; v.VerticalAlignment = VerticalAlignment.Center; }), new GridLength(70)));
            row.MinHeight = 56 * Look.Density; row.Margin = new Thickness(18, 3, 16, 3); row.Background = Brushes.Transparent;
            var menu = new ContextMenu(); menu.Items.Add(Shell.Menu(trash ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t))); menu.Items.Add(Shell.Menu("Look Again", c.Refresh)); row.ContextMenu = menu;
            if (t.Parts.Count > 0) { row.ToolTip = $"See what's in {t.Title}"; row.MouseLeftButtonUp += (_, _) => { pickedGroup = t.Id; Fill(); if (inside != null) posts.Show(inside); }; }
            body.Children.Add(row); body.Children.Add(g == groups[^1] ? Line1() : DotLine());
        }
        var go = Button(c.Working ?? (ready > 0 ? $"Free Up {Fmt.Gb(ready)}…" : "Nothing Marked"), c.ClearPicked, false, null, false); go.IsEnabled = c.CanClear; go.Name = "MainButton";
        body.Children.Add(Foot($"{groups.Count(c.IsTicked)} of {groups.Count} marked", $"You'll have {Fmt.Gb(s.DiskFree + (double)ready)} free once the Recycle Bin is emptied.", go)); body.Children.Add(Line1());
        body.Children.Add(At(Bold("More ways to make room"), 18, 12)); var more = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1, Margin = new Thickness(10, 10, 10, 12) };
        foreach (var id in new[] { "diskmap", "duplicates", "forgotten", "uninstaller", "browsers" }) { var t = Tools.Find(id)!; more.Children.Add(Tile(t.Symbol, t.Title, t.Blurb, () => shell.Go(Tools.Route(t)))); } body.Children.Add(more);
        if (Slot("clean.done", c) is { } own) body.Children.Add(Pad(own));
        var main = new MacWin("Free Up Space", body, scroll: true);
        main.Foot = Stack(Line1(), c.Done() is FrameworkElement done ? Pad(done, t: 2, b: 2) : Ends(Ui.T("After you free up space, Undo waits right here.", 13), Button("Undo", shell.Undo, false, null, false).Also(b => b.IsEnabled = false)).Also(e => { e.Height = 43; e.Margin = new Thickness(18, 0, 16, 0); }));
        if (groups.Any(g => g.Parts.Count > 0)) { inside = new MacWin("What's Inside", null, key: "inside"); Fill(); }
        posts = new Posts("Free Up Space", main, null, inside != null ? new[] { inside } : Array.Empty<MacWin>()) { Main = 836, Side = 300, Least = 600 }; return posts;
    }
    void Group(MacWin w, CleanPage c, CleanTarget? t)
    {
        if (t == null) return; w.Title = $"In {(t.Title.StartsWith("Old ") ? "O" + t.Title[1..] : t.Title)}"; var list = new StackPanel { Margin = new Thickness(0, 6, 0, 8) };
        foreach (var p in t.Parts.Take(300))
        {
            var part = p; var row = new DockPanel { Height = 22, Margin = new Thickness(10, 0, 10, 0), Background = Brushes.Transparent, ToolTip = p.Path };
            void Put(FrameworkElement e, Dock at, double l, double r) { e.Margin = new Thickness(l, 0, r, 0); e.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(e, at); row.Children.Add(e); }
            Put(Tick(c.PartPicked(t, p), false, 12, () => c.TogglePart(t, part), p.Name), Dock.Left, 0, 9); Put(Ui.FileIcon(p.Path, !Demo.On && Directory.Exists(p.Path), 16), Dock.Left, 0, 7); Put(Ui.T(Fmt.Gb(p.Size), 13), Dock.Right, 8, 0); Put(Ui.T(p.Name, 13), Dock.Left, 0, 0);
            row.ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(part.Path)) } }; list.Children.Add(row);
        }
        if (t.Parts.Count == 0) list.Children.Add(Empty("trash", "Nothing to pick apart.", "This one goes all at once.", null)); if (t.Parts.Count > 300) list.Children.Add(At(Small($"and {t.Parts.Count - 300:N0} more"), 33, 4));
        var d = new DockPanel(); var top = InfoStrip(Small($"{t.Count:N0} thing{(t.Count == 1 ? "" : "s")}"), null, Small(Fmt.Gb(t.Size))); DockPanel.SetDock(top, Dock.Top); d.Children.Add(top); d.Children.Add(new MacScroll { Content = list, SizeBox = false }); w.Body = d;
        w.Foot = Stack(Line1(), At(Side(13, Button("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet()), false, null, false), Button("None", () => c.SetParts(t, new()), false, null, false)), 10, 14, 0, 14));
    }
    /// The thin line of facts under a title bar, with a double rule.
    static StackPanel InfoStrip(FrameworkElement left, FrameworkElement? middle, FrameworkElement right)
    {
        var g = new Grid { Height = 19, Margin = new Thickness(10, 0, 10, 0) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        foreach (var (e, i) in new[] { left, middle, right }.Select((e, i) => (e, i))) if (e != null) { e.VerticalAlignment = VerticalAlignment.Center; if (i == 1) { e.HorizontalAlignment = HorizontalAlignment.Center; e.Margin = new Thickness(12, 0, 12, 0); } Grid.SetColumn(e, i); g.Children.Add(e); }
        return Stack(g, Line1(), Line1(2));
    }

    // MARK: Tools

    UIElement ToolsWindow(ToolsHub t)
    {
        var hold = new Border(); var find = Ui.Field(t.Query); AutomationProperties.SetName(find, "Find a tool"); find.Width = 200;
        void Fill()
        {
            var v = new StackPanel(); foreach (var (group, tools) in t.Groups)
            {
                if (v.Children.Count > 0) v.Children.Add(DotLine(4)); v.Children.Add(At(Bold(group), 18, 11, 0, 8));
                v.Children.Add(At(Ui.Grid(Look.TextScale >= 1.15 ? 168 : 138, 0, tools.Select(x => (UIElement)Tile(x.Symbol, x.Title, x.Blurb, () => t.Open(x)).Also(e => { e.ContextMenu = t.MenuFor(x); e.Margin = new Thickness(2, 0, 2, 10); }))), 8, 0, 8));
            }
            if (t.Groups.Count == 0) v.Children.Add(Empty("tools", "No tool by that name.", "Try what you want done: rename, space, internet.", null)); hold.Child = v;
        }
        find.TextChanged += (_, _) => { t.Query = find.Text; Fill(); }; find.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); }; Fill();
        var top = Ends(Ui.T("One click opens a tool. Right-click one to keep it on the desktop.", 13), Side(8, Bold("Find:"), find)); top.Height = 42; top.Margin = new Thickness(18, 0, 16, 0);
        return new Posts("Tools", new MacWin("Tools", Stack(top, Line1(), hold), scroll: true));
    }

    // MARK: Files: folders, the list, and Get Info

    UIElement Files(FilesPage f)
    {
        var shell = f.Shell; Posts posts = null!; var p = f.Active; twoFolders = f.Panes.Count > 1; string Name(string dir) => dir.Length <= 3 || dir == "::drives" || !Demo.On ? Folders.Name(dir) : Path.GetFileName(dir);
        // folders
        var list = new StackPanel { Margin = new Thickness(0, 9, 0, 9) }; string? section = null; foreach (var i in Nav.Places())
        {
            var place = i; var s = i.Pinned ? "Folders you added" : i.Section switch { "" => "Favorites", "This PC" => "Disks", "Network" => "Elsewhere", _ => i.Section };
            if (s != section) { if (section != null) list.Children.Add(DotLine(9, 10)); list.Children.Add(At(Small(s, true), 10, section == null ? 2 : 0, 0, 5)); section = s; }
            var b = new Press(Part.Nav, Side(7, new KitIcon(Kit.Name(i.Icon) ?? "folder", 16), Ui.Lbl(i.Name)), () => shell.Go(place.Route), i.Name) { On = i.Route.StartsWith("place:") && string.Equals(p.Dir, i.Route[6..], StringComparison.OrdinalIgnoreCase), Height = 23, HorizontalContentAlignment = HorizontalAlignment.Left, Cursor = Cursors.Arrow }; FilesPage.Wire(b, i, shell); list.Children.Add(b);
            if (i.Note.Length > 0) list.Children.Add(At(Small(i.Note), 33, 0, 0, 5));
        }
        Press add = null!; add = (Press)Button("Add Folder…", () => f.AddFolderMenu(add), false, null, false); add.HorizontalAlignment = HorizontalAlignment.Left;
        var folders = new MacWin("Folders", new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Focusable = false }, palette: true, key: "folders") { Foot = Stack(Line1(), At(add, 10, 12, 0, 13)) };

        // the list, or two of them side by side
        FrameworkElement View(int n)
        {
            var q = f.Panes[n]; var two = f.Panes.Count > 1; var status = FilesPage.Status(q); var cut = status.IndexOf(". "); var facts = Small(cut > 0 ? status[..cut] : status.TrimEnd('.'));
            var path = new StackPanel { Orientation = Orientation.Horizontal }; var crumbs = FilesPage.Crumbs(q.Dir); foreach (var (name, dir) in crumbs.Skip(Math.Max(0, crumbs.Count - (two ? 2 : 4)))) { var to = dir; if (path.Children.Count > 0) path.Children.Add(Ui.T("▸", 11).Also(x => x.Margin = new Thickness(3, 0, 3, 0))); var c = Small(name, two && n == f.ActiveIndex); c.MouseLeftButtonUp += (_, _) => q.Go(to); c.TextTrimming = TextTrimming.None; path.Children.Add(c); }
            var words = Ui.Field(q.Filter); AutomationProperties.SetName(words, "Name contains"); words.TextChanged += (_, _) => f.Filter(n, words.Text);
            Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, f.More(q)), "More", 14, false);
            var go = Joined(ViewButton("back", "Back", false, q.GoBack).Also(b => b.IsEnabled = q.Back.Count > 0), ViewButton("forward", "Forward", false, q.GoForward).Also(b => b.IsEnabled = q.Forward.Count > 0), ViewButton("up", "Up to the folder around this (Backspace)", false, q.Up));
            var views = Joined(ViewButton("list", "as List", q.View == "list", () => f.Show(q, "list")), ViewButton("grid", "as Icons", q.View == "icons", () => f.Show(q, "icons")), ViewButton("panes", two ? "One Folder" : "Two Folders", two, f.ToggleSplit), ViewButton("info", "Get Info", f.PreviewOn, () => { if (!f.PreviewOn || posts.Together) f.TogglePreview(); else posts.Show(posts.Children.OfType<MacWin>().First(w => w.Uid == "info")); }));
            var label = At(Bold(two ? "Find:" : "Name contains:"), 14, 0, 8); var row = Columns((go, GridLength.Auto), (label, GridLength.Auto), (words, Rest), (At(Side(6, views, two ? null : ViewButton("newfolder", "New Folder (Ctrl+Shift+N)", false, () => f.NewFolder(q)), more), 12), GridLength.Auto)); row.SizeChanged += (_, e) => label.Visibility = e.NewSize.Width < 440 && !two || e.NewSize.Width < 330 ? Visibility.Collapsed : Visibility.Visible; words.MinWidth = 40; row.Height = 42; row.Margin = new Thickness(10, 0, 10, 0); foreach (FrameworkElement e in row.Children) e.VerticalAlignment = VerticalAlignment.Center;
            var d = new DockPanel(); foreach (var e in new UIElement[] { InfoStrip(facts, two ? null : path, two ? path : Small($"{Fmt.Gb(Vitals.Snap.DiskFree)} free")), row, Line1() }) { DockPanel.SetDock(e, Dock.Top); d.Children.Add(e); }
            d.Children.Add(f.PaneBody(n)); return d;
        }
        var body = f.Panes.Count == 1 ? View(0) : Columns((View(0), Rest), (new Pat("black"), new GridLength(1)), (new Border { Background = Brushes.White }, new GridLength(3)), (new Pat("black"), new GridLength(1)), (View(1), Rest));
        var main = new MacWin(Name(p.Dir), body, key: "list");
        var info = f.PreviewOn ? new MacWin("Info", null, key: "file") { Uid = "info" } : null; posts = new Posts("Files", main, folders, info != null ? new[] { info } : Array.Empty<MacWin>()) { Main = 668, Side = 278, Least = twoFolders ? 700 : 470 };
        void Info() { if (info != null) FileInfo(info, f); } Info(); f.Picked = Info; return posts;
    }

    /// Get Info: what it is, where it's from, and whether you can delete it.
    void FileInfo(MacWin w, FilesPage f)
    {
        var picked = f.PickedItems; if (picked.Count != 1)
        {
            w.Title = "Info"; w.Body = Empty("info", picked.Count == 0 ? "Nothing is picked." : $"{picked.Count:N0} things are picked.", picked.Count == 0 ? "Pick a file to see what it is, and if you can delete it." : $"{Fmt.Bytes(picked.Sum(i => i.Size))} in all.", picked.Count == 0 ? null : Button("Move to Recycle Bin", () => f.Trash(picked.Select(i => i.Path).ToList()), false, null, false)); return;
        }
        var it = picked[0]; var path = it.Path; w.Title = $"{it.Name} Info"; var drive = f.Active.Dir == "::drives";
        var v = Stack(Side(12, Ui.FileIcon(path, it.Dir, 32), Stack(Ui.T(it.Name, 13, FontWeights.Bold, wrap: true).Also(t => t.MaxWidth = 210), At(Ui.T($"{Kinds.Say(it.Kind)}{(it.Dir && it.Size == 0 ? "" : ", " + Fmt.Bytes(it.Size))}", 13), 0, 2))));
        var look = new Border { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 12, 0, 0), Visibility = Visibility.Collapsed, BorderBrush = Brushes.Black, BorderThickness = new Thickness(1) }; v.Children.Add(look);
        if (!Demo.On && !it.Dir && it.Kind is "Image" or "Video" or "PDF document") Task.Run(() => { var b = Thumbs.Get(path, 400); return b == null ? null : Ink.OneBit(b, 240, 170); }).ContinueWith(t => { if (t.Status == TaskStatus.RanToCompletion && t.Result is { } b) { look.Child = new Image { Source = b, Width = b.PixelWidth, Height = b.PixelHeight, Stretch = Stretch.Fill }; look.Visibility = Visibility.Visible; } }, TaskScheduler.FromCurrentSynchronizationContext());
        v.Children.Add(DotLine(13, 12)); v.Children.Add(Fact("Where", Folders.Name(Demo.On ? f.Active.Dir : Path.GetDirectoryName(path.TrimEnd('\\')) ?? path)));
        if (!drive) { v.Children.Add(Fact("Changed", it.Modified.ToString(it.Modified.Year == Vitals.Now.Year ? "MMMM d" : "MMMM d, yyyy"))); try { if (!it.Dir && !Demo.On) v.Children.Add(Fact("Made", File.GetCreationTime(path).ToString("MMMM d, yyyy"))); } catch { } }
        if (it.Dir && !drive && it.Size == 0) { var size = new Border { Child = Fact("Size", "Counting") }; v.Children.Add(size); if (!Demo.On) Task.Run(() => FS.Size(path, 100_000)).ContinueWith(t => { if (t.Status == TaskStatus.RanToCompletion) size.Child = Fact("Size", Fmt.Bytes(t.Result)); }, TaskScheduler.FromCurrentSynchronizationContext()); }
        if (!it.Dir && !Demo.On && Triage.Remote.RemoteApi.TypeOf(path) is "text" or "code" && it.Size < 200_000) { string text; try { text = string.Join("\n", File.ReadLines(path).Take(30)); } catch { text = ""; } if (text.Length > 0) v.Children.Add(new Box(Part.Code, Ui.T(text, 11, mono: true, wrap: true).Also(t => t.MaxHeight = 160)) { Margin = new Thickness(0, 10, 0, 0) }); }
        if (!drive)
        {
            var (level, why) = FilesPage.Verdict(path); v.Children.Add(DotLine(13, 12)); v.Children.Add(Bold("Can I delete this?")); v.Children.Add(At(Large(Advisor.Say(level)), 0, 9)); v.Children.Add(At(Ui.T(why, 13, wrap: true), 0, 9));
            v.Children.Add(At(new WrapPanel { Children = { Button(level == "Don't touch" ? "Show in Explorer" : "Move to Recycle Bin", () => { if (level == "Don't touch") Platform.Reveal(path); else f.Trash(new() { path }); }, false, null, false).Also(b => b.Margin = new Thickness(0, 0, 13, 8)), Button("Open", () => f.Open(f.Active, it), false, null, false).Also(b => b.Margin = new Thickness(0, 0, 0, 8)) } }, 0, 12));
            if (level != "Don't touch") v.Children.Add(At(Ui.T("It waits in the Recycle Bin until you empty it. Until then, you can put it back.", 11, wrap: true), 0, 4));
        }
        w.Body = new ScrollViewer { Content = Pad(v, 16, 14, 14, 16), VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false };
    }
}
