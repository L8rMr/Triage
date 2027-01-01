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

public sealed partial class AppleProSkin
{
    public override bool FolderNav => true;
    public override ShellView MakeShell(Shell shell) => new ShellAp(shell, this);
    /// A right-click menu floats with a shadow of its own.
    public override string MoreStyles => $@"<Style TargetType='ContextMenu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='HasDropShadow' Value='True'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{(13 * Look.TextScale).ToString("0.##", System.Globalization.CultureInfo.InvariantCulture)}'/><Setter Property='Foreground' Value='#{T.Ink.R:X2}{T.Ink.G:X2}{T.Ink.B:X2}'/><Setter Property='Grid.IsSharedSizeScope' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ContextMenu'><Border Padding='14,4,14,22'><Border><Border.Effect><DropShadowEffect Color='#000000' Opacity='0.24' BlurRadius='22' ShadowDepth='6' Direction='270'/></Border.Effect><t:Box Part='Menu'><ScrollViewer VerticalScrollBarVisibility='Auto' CanContentScroll='False' Margin='5'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box></Border></Border></ControlTemplate></Setter.Value></Setter></Style>";
}

/// The sidebar is the map, and floats over the page's left edge. Over the page's top float the arrows, what this page has, the small
/// pulse, Alerts, and search. Windows' own buttons stay at the end.
sealed class ShellAp : ShellView
{
    public const double Side = 232; readonly AppleProSkin s; readonly StackPanel list = new() { Margin = new Thickness(10, 2, 10, 6) }; readonly Grid side = new(); readonly ColumnDefinition sideColumn = new(); readonly Fit bar; readonly SearchBox search; readonly Border foot = new() { Padding = new Thickness(10, 6, 10, 10) }; readonly PulseLine line = Ui.Pulse(PulseSize.Tiny); readonly TextBlock bpm;
    string route = "home", drawn = ""; double said = -1; int alerts = -1; bool files = true, tools, shut; readonly Border veil; static double Up(double v) => AppleProSkin.Up(v);
    double Wide => 216 * Math.Min(1.3, AppleProSkin.Big) + 16; bool Shown => side.Visibility == Visibility.Visible;

    public ShellAp(Shell shell, AppleProSkin skin) : base(shell)
    {
        s = skin; Background = Ground.Under(s.T.Bg); ColumnDefinitions.Add(sideColumn); ColumnDefinitions.Add(new ColumnDefinition()); SetColumn(Host, 1); Host.ClipToBounds = true; Children.Add(Host);
        bpm = s.W("", 13, 1); search = new SearchBox(shell, "Find a file, or say what you want done", false) { VerticalAlignment = VerticalAlignment.Center }; if (search.Children[0] is TextBox t) { t.BorderThickness = new Thickness(0); t.Height = Up(34); search.SizeChanged += (_, e) => Aid.SetHint(t, e.NewSize.Width < 296 * Look.TextScale ? "Search" : "Find a file, or say what you want done"); }
        // what scrolls under the toolbar fades out first
        veil = new Border { Height = Up(60), VerticalAlignment = VerticalAlignment.Top, IsHitTestVisible = false, Margin = new Thickness(0, 0, 13, 0) }; var c = s.T.Bg; var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) }; g.GradientStops.Add(new GradientStop(c, 0)); g.GradientStops.Add(new GradientStop(Color.FromArgb(242, c.R, c.G, c.B), 0.55)); g.GradientStops.Add(new GradientStop(Color.FromArgb(0, c.R, c.G, c.B), 1)); g.Freeze(); veil.Background = g; SetColumn(veil, 1); Children.Add(veil);
        var drag = new Border { Height = Up(52), VerticalAlignment = VerticalAlignment.Top, Background = Brushes.Transparent }; Caption.Drag(drag, shell); SetColumn(drag, 1); Children.Add(drag); var ends = Ui.H(0); foreach (var what in new[] { Caption.Do.Minimize, Caption.Do.Maximize, Caption.Do.Close }) ends.Children.Add(Caption.Button(shell, what, new Size(44, 32))); ends.HorizontalAlignment = HorizontalAlignment.Right; ends.VerticalAlignment = VerticalAlignment.Top; SetColumn(ends, 1); Children.Add(ends);
        bar = new Fit(8, Toolbar) { VerticalAlignment = VerticalAlignment.Top, Height = Up(52), Margin = new Thickness(8, 0, 140, 0) }; SetColumn(bar, 1); Children.Add(bar);

        var top = new Grid { Height = 42, Background = Brushes.Transparent }; Caption.Drag(top, shell); var hide = new Press(Part.Icon, Fold(false), Sidebar, "Hide the sidebar") { Width = 28, Height = 28, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 4, 9, 0), ToolTip = "Hide the sidebar (Ctrl+B)" }; top.Children.Add(hide); var d = new DockPanel(); DockPanel.SetDock(top, Dock.Top); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(top); d.Children.Add(foot);
        var scroll = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }; d.Children.Add(scroll); void Fade(object? _, EventArgs e) { var more = scroll.VerticalOffset < scroll.ScrollableHeight - 1; if (more == (scroll.OpacityMask != null)) return; if (!more) { scroll.OpacityMask = null; return; } var m = new LinearGradientBrush(Colors.Black, Colors.Black, 90); m.GradientStops.Add(new GradientStop(Colors.Black, 0.94)); m.GradientStops[1].Offset = 0.94; m.GradientStops.Add(new GradientStop(Colors.Transparent, 1)); m.Freeze(); scroll.OpacityMask = m; } scroll.ScrollChanged += Fade; KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        side.Children.Add(new GlassAp(d, 18, true) { Margin = new Thickness(8) }); Children.Add(side); Show(!Store.Bool("shell.sideHidden")); files = Store.Bool("applepro.files", false); tools = Store.Bool("applepro.tools", false);
        KeyEventHandler keys = (_, e) => { if (Shell.Asking) return; if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.D8) { Shell.Go("tool:alerts"); e.Handled = true; } }; Loaded += (_, _) => { shell.PreviewKeyDown -= keys; shell.PreviewKeyDown += keys; }; Unloaded += (_, _) => shell.PreviewKeyDown -= keys;
    }
    /// A small window with its left part marked: the sidebar's own sign. `right`: its right part, for what's beside a list.
    internal static FrameworkElement Fold(bool right, Brush? ink = null) { var i = new KitIcon("preview", 18) { RenderTransformOrigin = new Point(0.5, 0.5) }; if (!right) i.RenderTransform = new ScaleTransform(-1, 1); if (ink != null) i.Foreground = ink; return i; }
    void Show(bool on) { side.Visibility = on ? Visibility.Visible : Visibility.Collapsed; sideColumn.Width = new GridLength(on ? Wide : 0); bar.Again(); }
    public override void Sidebar() { var on = !Shown; Store.Set("shell.sideHidden", !on); Show(on); }

    // MARK: The sidebar

    Press Row(string icon, string title, bool on, Action act, double left = 8, bool dim = false)
    {
        var i = new KitIcon(Kit.Name(icon) ?? "folder", 18) { Margin = new Thickness(0, 0, 8, 0) }; if (dim) i.Foreground = s.Dim; var d = new DockPanel(); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(s.W(title, 13, on ? 1 : 0)); return new Press(Part.Nav, d, act, title) { On = on, Height = Up(28), Padding = new Thickness(left, 0, 8, 0), HorizontalContentAlignment = HorizontalAlignment.Stretch, Cursor = Cursors.Arrow };
    }
    static FrameworkElement Behind(Press row, params (string sign, string say, Action<FrameworkElement> act)[] signs)
    {
        var h = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center }; foreach (var (sign, say, act) in signs) { Press p = null!; p = new Press(Part.Icon, new KitIcon(sign, 12) { Foreground = AppleProSkin.Me.Dim }, () => act(p), say) { Width = 28, Height = Up(28), ToolTip = say, Cursor = Cursors.Arrow }; h.Children.Add(p); } return new Grid { Children = { row, h } };
    }
    void Draw()
    {
        var inFiles = Nav.IsFiles(route); if (!inFiles) shut = false; var places = files || inFiles && !shut ? Nav.Places() : new(); var key = $"{route}|{files}|{shut}|{tools}|{string.Join(",", Nav.Main.Select(i => i.Id))}|{string.Join(",", Nav.Pinned.Select(i => i.Id))}|{string.Join(",", places.Select(p => p.Name + p.Note))}"; if (key == drawn) return; drawn = key; list.Children.Clear();
        var who = new DockPanel(); var both = new KitIcon("down", 11) { Foreground = s.Dim }; DockPanel.SetDock(both, Dock.Right); who.Children.Add(both); var dot = new System.Windows.Shapes.Ellipse { Width = 9, Height = 9, Fill = Skin.B(s.T.Good), Margin = new Thickness(4.5, 0, 12.5, 0), VerticalAlignment = VerticalAlignment.Center }; DockPanel.SetDock(dot, Dock.Left); who.Children.Add(dot); who.Children.Add(s.W(Vitals.Computer, 13, 1)); Press w = null!; w = new Press(Part.Nav, who, () => Nav.Open(w, Nav.Computers(Shell)), $"{Vitals.Computer}. This PC, and your phones") { Height = Up(28), HorizontalContentAlignment = HorizontalAlignment.Stretch, Cursor = Cursors.Arrow }; list.Children.Add(w);
        foreach (var i in Nav.Main)
        {
            var on = Nav.IsOn(i.Id == "tools" ? "utilities" : i.Route, route) && !(i.Id == "files" && places.Any(p => p.Route == route)) && !(i.Id == "tools" && tools && route.StartsWith("tool:")); var row = Row(i.Icon, i.Title, on, () => Shell.Go(i.Route)); if (i.Id == "files")
            {
                var open = places.Count > 0; (string, string, Action<FrameworkElement>) fold = (open ? "down" : "forward", open ? "Hide the folders" : "Show the folders", _ => { files = !open; shut = open; Store.Set("applepro.files", files); drawn = ""; Draw(); }); list.Children.Add(open && inFiles && Shell.Page is FilesPage f ? Behind(row, ("add", "Add a folder", by => f.AddFolderMenu(by)), fold) : Behind(row, fold));
                foreach (var p in places) { var x = p; var k = Row(p.Name == "Downloads" ? "download" : p.Icon, p.Name, string.Equals(p.Route, route, StringComparison.OrdinalIgnoreCase), () => Shell.Go(x.Route), 26); k.ToolTip = p.Note.Length > 0 ? $"{p.Name}, {p.Note}" : null; FilesPage.Wire(k, p, Shell); list.Children.Add(k); }
            }
            else if (i.Id == "tools")
            {
                list.Children.Add(Behind(row, (tools ? "down" : "forward", tools ? "Hide the tools" : "Show the tools", _ => { tools = !tools; Store.Set("applepro.tools", tools); drawn = ""; Draw(); }))); if (tools) foreach (var t in Tools.All.Where(t => t.Id is not ("clean" or "alerts"))) { var x = t; list.Children.Add(Row(t.Symbol, t.Title, Tools.Route(t) == route, () => Shell.Go(Tools.Route(x)), 26)); }
            }
            else list.Children.Add(row);
        }
        if (Nav.Pinned.Count > 0) { list.Children.Add(s.W("Pinned", 11, 1, s.Dim).Also(t => t.Margin = new Thickness(8, 10, 8, 4))); foreach (var i in Nav.Pinned) list.Children.Add(Row(i.Icon, i.Title, i.Route == route, () => Shell.Go(i.Route)).Also(p => p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } })); }
        var help = new Press(Part.Icon, new KitIcon("help", 18) { Foreground = s.Dim }, () => Help.Show(Shell), "Help") { Width = Up(28), Height = Up(28), ToolTip = "Help (F1)", Cursor = Cursors.Arrow }; var last = new DockPanel(); DockPanel.SetDock(help, Dock.Right); last.Children.Add(help); last.Children.Add(Row("settings", "Settings", Nav.IsOn("settings", route), () => Shell.Go("settings"), 8, true)); foot.Child = last;
    }

    // MARK: The toolbar

    /// One round button, or a few in one piece of glass.
    FrameworkElement Group(params (FrameworkElement sign, string say, Action<FrameworkElement> act, bool on, bool can)[] parts)
    {
        var h = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(3, 0, 3, 0) }; foreach (var (sign, say, act, on, can) in parts) { Press p = null!; p = new Press(Part.Icon, sign, () => act(p), say) { Width = Up(parts.Length > 1 ? 34 : 30), Height = Up(30), On = on, IsEnabled = can, ToolTip = say, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; h.Children.Add(p); } return new GlassAp(h) { Height = Up(36), VerticalAlignment = VerticalAlignment.Center };
    }
    static KitIcon Sign(string name, double size = 18) => new(name, size); static void Free(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; }
    FrameworkElement Toolbar(int tight)
    {
        Free(search); Free(line); Free(bpm); alerts = -1; var g = new DockPanel { LastChildFill = false }; void Put(FrameworkElement e, Dock at, double gap = 9) { e.Margin = at == Dock.Left ? new Thickness(0, 0, gap, 0) : new Thickness(gap, 0, 0, 0); DockPanel.SetDock(e, at); g.Children.Add(e); }
        var f = Shell.Page is FilesPage { OnPhone: false } x && Nav.IsFiles(route) ? x : null; if (!Shown) Put(Group((Fold(false), "Show the sidebar (Ctrl+B)", _ => Sidebar(), false, true)), Dock.Left); Put(Group((Sign("back", 16), "Back (Alt+Left)", _ => Shell.GoBack(), false, Shell.CanGoBack), (Sign("forward", 16), "Forward (Alt+Right)", _ => Shell.GoForward(), false, Shell.CanGoForward)), Dock.Left);
        // from the end: search, Alerts, and the small pulse
        if (f != null) { Search = null; Put(Group((Sign("preview"), f.PreviewOn ? "Hide what's beside the list" : "Show what's beside the list", _ => f.TogglePreview(), false, true)).Also(e => { if (f.PreviewOn && Ui.Find<KitIcon>(e) is { } i) i.Foreground = s.Go; }), Dock.Right, 9); Put(Group((Sign("search"), "Find (Ctrl+K)", _ => Shell.Go("search"), false, true)), Dock.Right); }
        else { Search = search; search.Width = double.NaN; var glass = new GlassAp(search) { Height = Up(36), Width = Math.Max(150, (tight > 2 ? 150 : tight > 0 ? 200 : 304) * Look.TextScale), VerticalAlignment = VerticalAlignment.Center }; Put(glass, Dock.Right); }
        var n = Needs.Count; alerts = n; var bell = Group((Sign("alerts"), n > 0 ? $"Alerts, {n} waiting" : "Alerts", _ => Shell.Go("tool:alerts"), route == "tool:alerts", true)); Put(n > 0 ? new Grid { Children = { bell, s.Badge(n).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.VerticalAlignment = VerticalAlignment.Top; b.Margin = new Thickness(0, Math.Max(0, Up(52) / 2 - Up(18) - 3), -3, 0); }) } } : bell, Dock.Right);
        if (route is not ("home" or "heart")) { line.Width = 64; line.Height = 22; var h = Ui.H(tight > 4 ? 0 : 9, new Border { Child = line, ClipToBounds = true }, bpm); bpm.Visibility = tight > 4 ? Visibility.Collapsed : Visibility.Visible; h.Margin = new Thickness(12, 0, 13, 0); var p = new Press(Part.Act, h, () => Shell.Go("heart"), "Open Heart") { Height = Up(36), Padding = new Thickness(0), ToolTip = "Open Heart", Cursor = Cursors.Arrow }; Put(new GlassAp(p) { Height = Up(36), VerticalAlignment = VerticalAlignment.Center }, Dock.Right); if (tight > 5 && f != null) g.Children.RemoveAt(g.Children.Count - 1); }
        if (route == "home" && Shell.Page is HomePage home) { var acts = home.Actions.Where(a => a.Id != "space").ToList(); Put(Group(acts.Select(a => ((FrameworkElement)Sign(a.Icon), $"{a.Title}. {a.Caption}", a.Act, false, true)).ToArray()), Dock.Right); }
        if (f != null)
        {
            var p = f.Active; var two = f.Panes.Count > 1; Put(Group((Sign("more"), "Sort, new folder, and more", by => { var m = f.More(p); m.Items.Insert(0, new Separator()); m.Items.Insert(0, Shell.Menu("New Folder", () => f.NewFolder(p), "Ctrl+Shift+N")); Nav.Open(by, m); }, false, true)), Dock.Right);
            if (tight < 2) { var box = Ui.Field(p.Filter, "Filter"); Aid.SetSign(box, "filter"); box.BorderThickness = new Thickness(0); box.Width = 96 * Look.TextScale; box.VerticalAlignment = VerticalAlignment.Center; box.TextChanged += (_, _) => f.Filter(f.ActiveIndex, box.Text); Put(new GlassAp(box) { Height = Up(36), VerticalAlignment = VerticalAlignment.Center }, Dock.Right); }
            if (tight < 4) Put(Group((Sign("list"), "As a list", _ => { if (two) f.ToggleSplit(); f.Show(p, "list"); }, p.View == "list" && !two, true), (Sign("grid"), "As icons", _ => f.Show(p, "icons"), p.View == "icons" && !two, true), (Sign("panes"), "Two folders side by side", _ => f.ToggleSplit(), two, true)), Dock.Right);
            var name = p.Dir == "::drives" ? "This PC" : Demo.On ? System.IO.Path.GetFileName(p.Dir) : Folders.Name(p.Dir); var count = Demo.On ? "42 items" : $"{p.Items.Count:N0} item{(p.Items.Count == 1 ? "" : "s")}"; var title = Ui.V(-1, s.W(name, 15, 2), s.W(count, 11, 0, s.Dim)); title.MinWidth = 40; title.MaxWidth = tight > 2 ? 110 : 200; title.VerticalAlignment = VerticalAlignment.Center; title.IsHitTestVisible = false; g.Children.Insert(Shown ? 1 : 2, title); DockPanel.SetDock(title, Dock.Left); title.Margin = new Thickness(0, 0, 8, 0);
        }
        said = -1; Beat(); return g;
    }

    /// Something on the page changed what the toolbar says.
    public void Again() { bar.Again(); }
    public override void Moved(string r) { route = r; veil.Visibility = Nav.IsFiles(r) ? Visibility.Collapsed : Visibility.Visible; Draw(); bar.Again(); Beat(); }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); if (b != said) { said = b; bpm.Text = $"{b:0} bpm"; AutomationProperties.SetName(bpm, $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}"); }
        if (alerts >= 0 && Needs.Count != alerts) bar.Again();
    }
}
