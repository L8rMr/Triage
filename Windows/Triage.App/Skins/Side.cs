using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public abstract partial class Skin
{
    /// The shell a skin gets when it doesn't bring its own: a sidebar, a toolbar with search, and the small heart line.
    public virtual ShellView MakeShell(Shell shell) => new SideShell(shell);
    /// The Home a skin gets when it doesn't bring its own.
    public virtual UIElement Home(HomePage home) => SideHome.Build(home);
}

/// A sidebar on the left; back, forward, search, alerts, and help on top, with Windows' own buttons at the end; and the heart line
/// under them on every page but Home and Heart, which have a big one.
public class SideShell : ShellView
{
    protected readonly StackPanel List = new(); protected readonly StackPanel Foot = new();
    readonly ColumnDefinition sideColumn = new(); FrameworkElement side = null!;
    readonly RowDefinition ruleRow = new();
    FrameworkElement back = null!, forward = null!, bell = null!, open = null!;
    readonly TextBlock bpm = new(); readonly Border count = new() { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 1, -1, 0), IsHitTestVisible = false };
    readonly PulseLine line = Ui.Pulse(PulseSize.Rule);
    string route = "home", drawn = ""; int alerts = -1; double said = -1;

    public SideShell(Shell shell) : base(shell)
    {
        ColumnDefinitions.Add(sideColumn); ColumnDefinitions.Add(new ColumnDefinition());
        side = Side(); Children.Add(side);
        var main = new Grid(); main.RowDefinitions.Add(new RowDefinition { Height = new GridLength(52) }); main.RowDefinitions.Add(ruleRow); main.RowDefinitions.Add(new RowDefinition());
        SetColumn(main, 1); Children.Add(main); Children.Insert(0, new Box { Part = Part.Page }.Also(b => SetColumnSpan(b, 2)));
        var bar = Toolbar(); main.Children.Add(bar);
        var rule = Rule(); SetRow(rule, 1); main.Children.Add(rule);
        SetRow(Host, 2); main.Children.Add(Host);
        ShowSide(!Store.Bool("shell.sideHidden"));
    }

    // MARK: The sidebar

    protected virtual FrameworkElement Side()
    {
        var d = new DockPanel();
        var top = new Grid { Height = 52, Background = Brushes.Transparent }; Caption.Drag(top, Shell);
        top.Children.Add(Ui.H(10, new KitIcon("appmark", 22), Ui.T("Triage", 15, FontWeights.SemiBold)).Also(h => { h.Margin = new Thickness(18, 0, 0, 0); h.VerticalAlignment = VerticalAlignment.Center; h.IsHitTestVisible = false; }));
        DockPanel.SetDock(top, Dock.Top); d.Children.Add(top);
        var who = Who(); DockPanel.SetDock(who, Dock.Top); d.Children.Add(who);
        Foot.Margin = new Thickness(10, 0, 10, 10); DockPanel.SetDock(Foot, Dock.Bottom); d.Children.Add(Foot);
        List.Margin = new Thickness(10, 0, 10, 0);
        d.Children.Add(new ScrollViewer { Content = List, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false });
        KeyboardNavigation.SetDirectionalNavigation(List, KeyboardNavigationMode.Contained);
        return new Border { BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0), Child = new Box { Part = Part.Side, Child = d } };
    }

    /// The computer's name, and the others you can go to.
    protected virtual FrameworkElement Who()
    {
        var row = new DockPanel(); var down = Ui.Icon("down", 9, Look.Secondary); DockPanel.SetDock(down, Dock.Right); row.Children.Add(down);
        row.Children.Add(Ui.H(8, new System.Windows.Shapes.Ellipse { Width = 8, Height = 8, Fill = Skin.B(Skin.T.Good) }, Ui.Lbl(Vitals.Computer, 13, FontWeights.SemiBold)));
        var b = new Press(Part.Nav, row, null, $"{Vitals.Computer}. This PC, and your phones") { Height = 36, Margin = new Thickness(10, 0, 10, 10), HorizontalContentAlignment = HorizontalAlignment.Stretch };
        b.Click += (_, _) => { var m = Nav.Computers(Shell); m.Items.Add(new Separator()); m.Items.Add(Shell.Menu("Hide the Sidebar", Sidebar, "Ctrl+B")); Nav.Open(b, m); };
        return b;
    }

    protected Border Hairline(double above = 7, double below = 7) => new() { Height = 1, Background = Look.Stroke, Margin = new Thickness(10, above, 10, below) };

    void Draw()
    {
        // rebuilt only when what it shows is different, so a hover or a scroll isn't lost
        var files = Nav.IsFiles(route) && Skin.FolderNav; var places = files ? Nav.Places() : new();
        var key = $"{route}|{string.Join(",", Nav.Main.Select(i => i.Id))}|{string.Join(",", Nav.Pinned.Select(i => i.Id))}|{string.Join(",", places.Select(p => p.Name + p.Note))}";
        if (key == drawn) return; drawn = key;
        List.Children.Clear(); Foot.Children.Clear();
        foreach (var i in Nav.Main)
        {
            List.Children.Add(Row(i, Nav.IsOn(i.Route, route) && !(i.Id == "files" && places.Any(p => p.Route == route))));
            if (i.Id == "files") foreach (var p in places) List.Children.Add(Kid(p));
        }
        if (Nav.Pinned.Count > 0) { List.Children.Add(Hairline()); foreach (var i in Nav.Pinned) List.Children.Add(Row(i, Nav.IsOn(i.Route, route))); }
        Foot.Children.Add(Hairline(4)); Foot.Children.Add(Row(Nav.Settings, Nav.IsOn("settings", route)));
    }

    protected virtual FrameworkElement Row(NavItem i, bool on)
    {
        var icon = Ui.Icon(i.Icon, 14, on ? Look.Accent : Look.Secondary, on);
        var b = new Press(Part.Nav, Ui.H(10, icon, Ui.Lbl(i.Title, 13, on ? FontWeights.SemiBold : FontWeights.Medium)), () => Shell.Go(i.Route), i.Title) { On = on, Height = Skin.HeightOf(Part.Nav), Margin = new Thickness(0, 0, 0, 2) };
        if (Tools.Find(i.Id) != null) b.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } };
        return b;
    }

    protected virtual FrameworkElement Kid(PlaceItem p)
    {
        var on = string.Equals(p.Route, route, StringComparison.OrdinalIgnoreCase); var row = new DockPanel();
        if (p.Note.Length > 0) { var n = Ui.T(p.Note, 11, color: Look.Secondary); n.VerticalAlignment = VerticalAlignment.Center; n.Margin = new Thickness(6, 0, 0, 0); DockPanel.SetDock(n, Dock.Right); row.Children.Add(n); }
        row.Children.Add(Ui.Lbl(p.Name, 13, on ? FontWeights.SemiBold : FontWeights.Normal));
        var b = new Press(Part.NavChild, row, () => Shell.Go(p.Route), p.Name) { On = on, Height = Skin.HeightOf(Part.NavChild) * Math.Max(1, Look.TextScale), HorizontalContentAlignment = HorizontalAlignment.Stretch };
        FilesPage.Wire(b, p, Shell);
        return b;
    }

    public override void Sidebar() { var show = side.Visibility != Visibility.Visible; Store.Set("shell.sideHidden", !show); ShowSide(show); }
    void ShowSide(bool on) { side.Visibility = on ? Visibility.Visible : Visibility.Collapsed; sideColumn.Width = on ? new GridLength((Skin.T.Side >= 150 ? Skin.T.Side : 212) * Math.Max(1, Look.TextScale)) : new GridLength(0); open.Visibility = on ? Visibility.Collapsed : Visibility.Visible; }

    // MARK: The toolbar

    protected virtual FrameworkElement Toolbar()
    {
        var d = new DockPanel { Background = Brushes.Transparent, LastChildFill = true }; Caption.Drag(d, Shell);
        void Put(FrameworkElement e, Dock at, double left = 0, double right = 0) { e.Margin = new Thickness(left, 0, right, 0); DockPanel.SetDock(e, at); d.Children.Add(e); }
        var ends = Ui.H(0); foreach (var what in new[] { Caption.Do.Minimize, Caption.Do.Maximize, Caption.Do.Close }) ends.Children.Add(Caption.Button(Shell, what, new Size(46, 32)));
        ends.VerticalAlignment = VerticalAlignment.Top; Put(ends, Dock.Right); ends.VerticalAlignment = VerticalAlignment.Top;
        Put(Ui.IconBtn("help", () => Help.Show(Shell), "Help (F1)"), Dock.Right, 4, 14);
        bell = new Grid { Height = 32, VerticalAlignment = VerticalAlignment.Center, Children = { Ui.IconBtn("alerts", () => Shell.Go("tool:alerts"), "Alerts"), count } }; Put(bell, Dock.Right, 12);
        open = Ui.IconBtn("list", Sidebar, "Show the sidebar (Ctrl+B)"); Put(open, Dock.Left, 14); 
        back = Ui.IconBtn("back", Shell.GoBack, "Back (Alt+Left)"); Put(back, Dock.Left, 24); forward = Ui.IconBtn("forward", Shell.GoForward, "Forward (Alt+Right)"); Put(forward, Dock.Left, 4);
        Search = new SearchBox(Shell) { MaxWidth = 440, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(12, 0, 0, 0) };
        // left-aligned, but as wide as it may be
        var hold = new Grid(); hold.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = 452, Width = new GridLength(1000, GridUnitType.Star) }); hold.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        Search.HorizontalAlignment = HorizontalAlignment.Stretch; hold.Children.Add(Search); d.Children.Add(hold);
        return d;
    }

    // MARK: The heart line

    protected virtual FrameworkElement Rule()
    {
        var g = new Grid { Height = 34, Background = Brushes.Transparent, Cursor = Cursors.Hand, ToolTip = "Open Heart" }; g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        line.Height = 34; g.Children.Add(line);
        bpm.FontFamily = Skin.Font; bpm.Foreground = Look.Text; bpm.FontSize = Skin.T.Small * Look.TextScale; bpm.VerticalAlignment = VerticalAlignment.Bottom; bpm.Margin = new Thickness(12, 0, Skin.T.Pad, 0); SetColumn(bpm, 1); g.Children.Add(bpm);
        g.MouseLeftButtonUp += (_, _) => Shell.Go("heart");
        return g;
    }

    public override void Moved(string r)
    {
        route = r; Draw();
        back.IsEnabled = Shell.CanGoBack; forward.IsEnabled = Shell.CanGoForward;
        var hang = r is not ("home" or "heart"); ruleRow.Height = hang ? GridLength.Auto : new GridLength(0); line.Visibility = hang ? Visibility.Visible : Visibility.Collapsed;
        Beat();
    }

    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm);
        if (b != said)
        {
            said = b; bpm.Inlines.Clear(); bpm.Inlines.Add(new Run($"{b:0}") { FontWeight = FontWeights.SemiBold, FontSize = bpm.FontSize * 1.15 }); bpm.Inlines.Add(new Run($" bpm, {Vitals.Word}"));
            AutomationProperties.SetName(bpm, $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}");
        }
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? Skin.Badge(alerts) : null; AutomationProperties.SetName(((Grid)bell).Children[0], alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }
}

/// Home, top to bottom: the greeting and the sentence with the bpm beside it, what needs you, the heart line, four things to do, the
/// readings, then the last 24 hours beside recent files.
public static class SideHome
{
    public static UIElement Build(HomePage h) => new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false, Content = new Adapt(narrow => Page(h, narrow)) };

    static StackPanel Page(HomePage h, bool narrow)
    {
        var s = Skin.Current; var pad = s.T.Pad * Look.Density; var waiting = h.Waiting; var busy = waiting.Count > 0; var col = new StackPanel { Margin = new Thickness(0, 0, 0, 14) };
        void In(UIElement e, double top) => col.Children.Add(new LeftColumn { Child = new Border { Child = e, Margin = new Thickness(pad, top, pad, 0), MaxWidth = s.PageWidth } });

        var lead = new DockPanel(); var number = new Live(() => s.Number($"{Vitals.Bpm:0}", "bpm", Vitals.Word, narrow)); number.VerticalAlignment = VerticalAlignment.Bottom; number.Margin = new Thickness(20, 0, 0, 0); DockPanel.SetDock(number, Dock.Right); lead.Children.Add(number);
        var say = Ui.T(h.Sentence, narrow ? 28 : 36, FontWeights.SemiBold, wrap: true); AutomationProperties.SetHeadingLevel(say, AutomationHeadingLevel.Level1);
        lead.Children.Add(Ui.V(0, Ui.T(HomePage.Greeting, 14, color: Look.Secondary), say).Also(v => v.VerticalAlignment = VerticalAlignment.Bottom)); In(lead, 14);
        foreach (var n in waiting) In(s.NeedRow(n), 12);
        if (Needs.Count > waiting.Count) In(Ui.Link("See All in Alerts", () => h.Shell.Go("tool:alerts")).Also(l => l.HorizontalAlignment = HorizontalAlignment.Left), 4);

        var pulse = Ui.Pulse(PulseSize.Big); pulse.Height = busy ? 104 : 138; AutomationProperties.SetName(pulse, "Heart");
        var hold = new Border { Child = pulse, Background = Brushes.Transparent, Cursor = Cursors.Hand, ToolTip = "Open Heart", Margin = new Thickness(0, 6, 0, 0) }; hold.MouseLeftButtonUp += (_, _) => h.Shell.Go("heart"); col.Children.Add(hold);

        var acts = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1 };
        foreach (var a in h.Actions) acts.Children.Add(s.Act(a, narrow));
        In(acts, 12);

        In(new Live(() => Ui.Rows(h.Lines.Select(r => (UIElement)Ui.Line(r).Also(l => { if (busy && l is Press { Content: Grid g }) g.Height = Math.Min(g.Height, 40 * Look.Density); })))), 14);
        if (MarksNote) In(Ui.T("The small mark on each line is where Triage speaks up. You can move it in Alerts.", 11, color: Look.Secondary, wrap: true), 7);
        if (s.Slot("home", h) is { } extra) In(extra, 14);
        if (h.Notices() is { Count: > 0 } notices) In(Ui.Rows(notices), 14);

        var day = HomePage.Shown("home.screentime") ? Day() : null; var recent = HomePage.Shown("home.recent") ? Recent(h) : null;
        if (narrow || day == null || recent == null) { if (day != null) In(day, 18); if (recent != null) In(recent, 20); }
        else
        {
            var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(28) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(336) });
            g.Children.Add(day); Grid.SetColumn(recent, 2); g.Children.Add(recent); In(g, 16);
        }
        return col;
    }

    /// For the first week.
    static bool MarksNote
    {
        get
        {
            if (Demo.On) return false;
            var since = Store.Dbl("home.marksSince", 0); if (since <= 0) { since = Time.Now; Store.Set("home.marksSince", since); }
            return Time.Now - since < 7 * 86_400;
        }
    }

    public static FrameworkElement Day()
    {
        var d = HomePage.Day(); var v = new StackPanel();
        v.Children.Add(Ui.Head("Last 24 hours")); v.Children.Add(Ui.T(d.Words, 11, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(0, 0, 0, 10)));
        v.Children.Add(new DayChart(d.Heart, d.Used, Vitals.Now));
        if (d.Apps.Count == 0) return v;
        var g = new Grid { Margin = new Thickness(0, 12, 0, 0) };
        foreach (var (a, i) in d.Apps.Select((a, i) => (a, i)))
        {
            if (i > 0) g.ColumnDefinitions.Add(new ColumnDefinition { MinWidth = 8 }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var t = Ui.T("", 13); t.Inlines.Clear(); t.Inlines.Add(new Run(a.Name + "  ") { Foreground = Look.Secondary }); t.Inlines.Add(new Run(Fmt.Span(a.Secs)) { FontWeight = FontWeights.SemiBold });
            Grid.SetColumn(t, g.ColumnDefinitions.Count - 1); g.Children.Add(t);
        }
        v.Children.Add(g);
        return v;
    }

    public static FrameworkElement Recent(HomePage h)
    {
        var v = new StackPanel(); v.Children.Add(Ui.Head("Recent files").Also(x => x.Margin = new Thickness(0, 0, 0, 2)));
        foreach (var f in HomePage.Recent.Take(4))
        {
            var row = new DockPanel(); var when = Ui.T(f.When, 11, color: Look.Secondary); when.VerticalAlignment = VerticalAlignment.Center; when.Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(when, Dock.Right); row.Children.Add(when);
            row.Children.Add(Ui.H(10, Ui.FileIcon(f.Path, false, 18), Ui.T(f.Name, 13)));
            v.Children.Add(new Press(Part.Tile, row, () => h.OpenRecent(f), $"{f.Name}, {f.When}") { Height = 28 * Math.Max(1, Look.TextScale), HorizontalContentAlignment = HorizontalAlignment.Stretch, ToolTip = Platform.Tilde(f.Path) });
        }
        if (HomePage.Recent.Count == 0) v.Children.Add(Ui.T("Files you open show up here.", 13, color: Look.Secondary));
        if (HomePage.OldDownloads is not var (count, bytes) || count == 0) return v;
        v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Margin = new Thickness(0, 8, 0, 12) });
        v.Children.Add(Ui.Row(Ui.V(0, Ui.T("Downloads", 13, FontWeights.SemiBold), Ui.T($"{Fmt.Gb(bytes)} unopened in 90 days", 11, color: Look.Secondary)), Ui.Btn("Tidy Downloads", () => h.Shell.Go("tool:tidy"))));
        return v;
    }
}
