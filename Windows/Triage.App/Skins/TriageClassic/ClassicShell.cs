using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Triage.App;

public sealed partial class TriageClassicSkin
{
    public override bool FolderNav => false;      // Files has its own list of places beside the rail
    public override ShellView MakeShell(Shell shell) => new ShellTc(shell, this);
}

/// A bar across the top with back and forward, one wide search field, the heart pill, Alerts, and help; and a narrow rail of icons with a
/// small word under each. Settings is the gear at its foot.
sealed class ShellTc : ShellView
{
    readonly TriageClassicSkin s; readonly DockPanel bar = new() { Background = Brushes.Transparent, LastChildFill = true }; readonly Border side; readonly StackPanel list = new() { HorizontalAlignment = HorizontalAlignment.Center }; readonly ScrollViewer scroll;
    readonly List<Item> items = new(); readonly ColumnDefinition sideColumn = new() { Width = GridLength.Auto }; readonly FrameworkElement back, forward, open, bell; readonly Border count = new() { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 0, -2, 0), IsHitTestVisible = false };
    readonly Border pill; readonly Press heart; readonly TextBlock bpm, word; readonly PulseLine line; string route = "home"; double said = -1; int alerts = -1; double low = -1;
    static double Up(double v) => TriageClassicSkin.Up(v);
    sealed record Item(NavItem Nav, Press Tile, FrameworkElement Icon, TextBlock? Name, Ellipse? Dot);

    public ShellTc(Shell shell, TriageClassicSkin skin) : base(shell)
    {
        s = skin; Background = Ground.Under(s.T.Bg); RowDefinitions.Add(new RowDefinition { Height = new GridLength(Math.Max(52, Up(46))) }); RowDefinitions.Add(new RowDefinition()); ColumnDefinitions.Add(sideColumn); ColumnDefinitions.Add(new ColumnDefinition());

        // the bar
        Caption.Drag(bar, shell); void Put(FrameworkElement e, Dock at, double left = 0, double right = 0) { e.Margin = new Thickness(left, 0, right, 0); DockPanel.SetDock(e, at); bar.Children.Add(e); }
        var ends = Ui.H(0); foreach (var what in new[] { Caption.Do.Minimize, Caption.Do.Maximize, Caption.Do.Close }) ends.Children.Add(Caption.Button(shell, what, new Size(46, 32))); ends.VerticalAlignment = VerticalAlignment.Top; Put(ends, Dock.Right); ends.VerticalAlignment = VerticalAlignment.Top;
        Put(new Press(Part.Icon, new Border { Width = Up(26), Height = Up(26), CornerRadius = new CornerRadius(Up(26) / 2), Background = s.Wash, BorderBrush = Skin.B(s.T.Edge), BorderThickness = new Thickness(1), Child = s.W("?", 13, FontWeights.SemiBold).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.VerticalAlignment = VerticalAlignment.Center; }) }, () => Help.Show(shell), "Help") { ToolTip = "Help (F1)", Width = Up(30), Height = Up(30), VerticalAlignment = VerticalAlignment.Center }, Dock.Right, 6, 10);
        bell = new Grid { VerticalAlignment = VerticalAlignment.Center, Children = { Ui.IconBtn("alerts", () => shell.Go("tool:alerts"), "Alerts", 15), count } }; Put(bell, Dock.Right, 8);
        line = Ui.Pulse(PulseSize.Tiny); line.Width = 56; line.Height = 20; bpm = s.W("", 13, FontWeights.SemiBold, mono: true); word = s.W("", 12); foreach (var t in new[] { bpm, word }) t.VerticalAlignment = VerticalAlignment.Center;
        pill = new Border { BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(Up(34) / 2), Padding = new Thickness(12, 0, 14, 1), Height = Up(34), Child = Ui.H(8, line, bpm, word) };
        heart = new Press(Part.Link, pill, () => shell.Go("heart"), "Heart") { Padding = default, Height = Up(34), VerticalAlignment = VerticalAlignment.Center, ToolTip = "Your PC's heart rate. Click for the full monitor." }; Put(heart, Dock.Right, 10);
        open = Ui.IconBtn("list", Sidebar, "Show the sidebar (Ctrl+B)"); Put(open, Dock.Left, 12);
        back = Ui.IconBtn("back", shell.GoBack, "Back (Alt+Left)", 13); forward = Ui.IconBtn("forward", shell.GoForward, "Forward (Alt+Right)", 13); Put(new Border { Background = s.Wash, CornerRadius = new CornerRadius(Up(28) / 2 + 2), Padding = new Thickness(2), VerticalAlignment = VerticalAlignment.Center, Child = Ui.H(2, back, forward) }, Dock.Left, 14);
        const string hint = "Search files, or type what you want: “free up space”, “100 usd to eur”";
        Search = new SearchBox(shell, hint) { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Stretch }; if (Search.Children[0] is TextBox box) { box.Height = Up(36); Search.SizeChanged += (_, e) => Aid.SetHint(box, e.NewSize.Width < 470 * Look.TextScale ? e.NewSize.Width < 270 * Look.TextScale ? "Search" : "Search, or type what you want" : hint); }
        var hold = new Grid { Margin = new Thickness(12, 0, 0, 0) }; hold.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = 620 * Math.Min(1.2, TriageClassicSkin.Big), Width = new GridLength(1000, GridUnitType.Star) }); hold.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) }); hold.Children.Add(Search); bar.Children.Add(hold);
        var top = new Border { Child = bar, BorderBrush = s.LineB, BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true }; SetColumnSpan(top, 2); Children.Add(top);

        // the rail
        foreach (var n in Nav.Main) Add(list, n, true);
        if (Nav.Pinned.Count > 0) { list.Children.Add(new Border { Width = Up(36), Height = 1, Background = Skin.B(s.T.Edge), Margin = new Thickness(0, 6, 0, 10) }); foreach (var n in Nav.Pinned) Add(list, n, true); }
        scroll = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }; scroll.SizeChanged += (_, _) => Tall(); scroll.ScrollChanged += (_, _) => Fade(); KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        var foot = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 6, 0, 0) }; Add(foot, Nav.Settings, false); var d = new DockPanel { Width = Up(s.T.Side), Margin = new Thickness(0, 12, 0, 10) }; DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); d.Children.Add(scroll);
        side = new Border { Child = d, Background = Skin.B(s.T.Sidebar), BorderBrush = s.LineB, BorderThickness = new Thickness(0, 0, 1, 0), SnapsToDevicePixels = true }; SetRow(side, 1); Children.Add(side);
        SetRow(Host, 1); SetColumn(Host, 1); Host.ClipToBounds = true; Children.Add(Host); SizeChanged += (_, e) => { if (e.WidthChanged) word.Visibility = e.NewSize.Width < 830 * Look.TextScale ? Visibility.Collapsed : Visibility.Visible; };
        ShowSide(!Store.Bool("shell.sideHidden"));
    }

    // MARK: The rail

    void Add(Panel to, NavItem n, bool named)
    {
        var icon = s.Icon(n.Icon, named ? 20 : 19, s.Dim); var g = new Grid(); TextBlock? name = null; Ellipse? dot = null;
        if (named)
        {
            // one small word; a tool with a long name takes two lines
            name = s.W(n.Title, 11, FontWeights.Medium, s.Dim, true); name.TextAlignment = TextAlignment.Center; name.HorizontalAlignment = HorizontalAlignment.Center; name.LineHeight = Math.Round(13 * Look.TextScale); name.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; name.MaxHeight = name.LineHeight * 2; name.Margin = new Thickness(-2, 0, -2, 0);
            g.Children.Add(Ui.V(4, icon, name).Also(v => { v.VerticalAlignment = VerticalAlignment.Center; icon.HorizontalAlignment = HorizontalAlignment.Center; }));
        }
        else g.Children.Add(icon);
        if (n.Id is "home" or "space") g.Children.Add(dot = new Ellipse { Width = 9, Height = 9, Fill = Skin.B(n.Id == "home" ? s.T.Warn : s.Series("heat")), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 6, 14, 0), Visibility = Visibility.Collapsed, IsHitTestVisible = false });
        var p = new Press(Part.Nav, g, () => Shell.Go(n.Route), n.Title) { Width = Up(s.T.Side - 12), Height = Up(named ? 56 : 42), Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Margin = new Thickness(0, 0, 0, named ? 4 : 0), ToolTip = n.Id == "settings" ? "Settings (Ctrl+comma)" : Tools.Find(n.Id) != null ? $"{n.Title}. Right-click to unpin." : n.Title };
        if (Tools.Find(n.Id) != null) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open", () => Shell.Go(n.Route)), Shell.Menu("Unpin", () => { Tools.Pin(n.Id, false); Shell.Rebuild(); }) } };
        else if (n.Id == "files") p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open", () => Shell.Go(n.Route)), Shell.Menu("Phones and Pairing", () => Shell.Go("settings:iphone")) } };
        var i = new Item(n, p, icon, name, dot); p.Changed += _ => Light(i); items.Add(i); to.Children.Add(p);
    }
    void Light(Item i)
    {
        var b = i.Tile.On ? Skin.B(s.T.SelectionInk) : i.Tile.IsMouseOver ? s.Ink : s.Dim; if (i.Name != null) i.Name.Foreground = b; if (i.Icon is KitIcon k) k.Foreground = b; else if (i.Icon is TextBlock t) t.Foreground = b;
    }
    /// A shorter window makes the tiles a little shorter before anything has to scroll.
    void Tall()
    {
        var tiles = items.Where(i => i.Name != null).ToList(); if (tiles.Count == 0 || scroll.ActualHeight <= 0) return; var rule = list.Children.OfType<Border>().Sum(b => b.Height + b.Margin.Top + b.Margin.Bottom); double full = Up(56) * Look.Density, least = Up(43);
        var one = (scroll.ActualHeight - rule) / tiles.Count; var gap = one >= full + 4 ? 4.0 : one >= least + 3 ? 2 : 1; var h = Math.Floor(Math.Clamp(one - gap, least, full)); foreach (var t in tiles) { if (Math.Abs(t.Tile.Height - h) > 0.5) t.Tile.Height = h; if (t.Tile.Margin.Bottom != gap) t.Tile.Margin = new Thickness(0, 0, 0, gap); if (((Grid)t.Tile.Content).Children[0] is StackPanel v && v.Children[1] is FrameworkElement n) n.Margin = new Thickness(-2, h < 50 * TriageClassicSkin.Big ? 2 : 4, -2, 0); }
        Fade();
    }
    /// More above or below: the edge fades.
    void Fade()
    {
        double up = scroll.VerticalOffset > 1 ? 0 : 1, down = scroll.VerticalOffset < scroll.ScrollableHeight - 1 ? 0 : 1; if (up == 1 && down == 1) { if (scroll.OpacityMask != null) scroll.OpacityMask = null; return; }
        var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) }; foreach (var (at, a) in new[] { (0.0, up), (0.08, 1.0), (0.92, 1.0), (1.0, down) }) b.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(255 * a), 0, 0, 0), at)); b.Freeze(); scroll.OpacityMask = b;
    }
    public override void Sidebar() { var show = side.Visibility != Visibility.Visible; Store.Set("shell.sideHidden", !show); ShowSide(show); }
    void ShowSide(bool on) { side.Visibility = on ? Visibility.Visible : Visibility.Collapsed; open.Visibility = on ? Visibility.Collapsed : Visibility.Visible; }

    // MARK: What changes

    public override void Moved(string r)
    {
        route = r; foreach (var i in items) { i.Tile.On = Nav.IsOn(i.Nav.Route, r); Light(i); } if (bell is Grid g && g.Children[0] is Press b) b.On = r == "tool:alerts";
        if (items.FirstOrDefault(i => i.Tile.On && i.Name != null) is { } on) Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, () => on.Tile.BringIntoView()); said = -1; Beat();
    }
    public override void Beat()
    {
        back.IsEnabled = Shell.CanGoBack; forward.IsEnabled = Shell.CanGoForward; var b = Math.Round(Vitals.Bpm);
        if (b != said)
        {
            said = b; var c = s.Beat(b); var ink = s.Say(c); pill.Background = Skin.B(c, s.T.Dark ? 0.12 : 0.10); pill.BorderBrush = Skin.B(c, 0.32); bpm.Text = $"{b:0} bpm"; bpm.Foreground = ink; word.Text = TriageClassicSkin.Status; word.Foreground = ink; AutomationProperties.SetName(heart, $"Heart, {b:0} beats a minute, {TriageClassicSkin.Status.ToLowerInvariant()}");
            if (items.FirstOrDefault(i => i.Nav.Id == "home")?.Dot is { } dot) dot.Visibility = BpmWord.Level(b) == 2 ? Visibility.Visible : Visibility.Collapsed;
        }
        var free = Vitals.Snap.DiskTotal > 0 ? (double)Vitals.Snap.DiskFree / Vitals.Snap.DiskTotal : 1; if (free != low) { low = free; if (items.FirstOrDefault(i => i.Nav.Id == "space")?.Dot is { } dot) dot.Visibility = free < 0.12 ? Visibility.Visible : Visibility.Collapsed; }
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? s.Badge(alerts) : null; AutomationProperties.SetName(((Grid)bell).Children[0], alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }
}
