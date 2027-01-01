using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class Win11Skin
{
    public override bool FolderNav => true;
    public override ShellView MakeShell(Shell shell)
    {
        if (Px.Test == null && Math.Abs(VisualTreeHelper.GetDpi(shell).DpiScaleX - Px.Scale) > 0.01) shell.Dispatcher.BeginInvoke(Look.Reload); return new Shell11(shell, this);
    }
}

/// The heartbeat in the title bar, the pane at the left, and one sheet for the page. A narrow window keeps only the pane's icons,
/// and the Navigation button opens the pane over the page.
sealed class Shell11 : ShellView
{
    readonly Win11Skin s; readonly StackPanel left, right; readonly Press back, heart; readonly TextBlock name, bpm, word; readonly Border slot = new() { VerticalAlignment = VerticalAlignment.Center }, side = new() { HorizontalAlignment = HorizontalAlignment.Left }, page; readonly Grid body = new(), over = new() { Visibility = Visibility.Collapsed }; readonly PulseLine line;
    readonly List<(NavItem item, Press row)> rows = new(); readonly List<(PlaceItem place, Press row)> kids = new(); string route = "home"; bool folded = true, graph, active; int alerts = -1; double last = -1;
    bool Narrow => ActualWidth is > 0 and < 1008; bool Slim => Narrow || Store.Bool("shell.sideHidden");
    static double Wide => 240 + 100 * (Win11Skin.Big - 1);

    public Shell11(Shell shell, Win11Skin skin) : base(shell)
    {
        s = skin; UseLayoutRounding = true; active = shell.IsActive || !shell.IsLoaded; RowDefinitions.Add(new RowDefinition { Height = new GridLength(48) }); RowDefinitions.Add(new RowDefinition());
        var bar = new Grid(); var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, shell); bar.Children.Add(drag);
        back = s.Square("back", shell.GoBack, "Back (Alt+Left)", w: 40, h: 36); name = s.W("Triage", 12); name.Margin = new Thickness(16, 0, 0, 0); name.VerticalAlignment = VerticalAlignment.Center; name.IsHitTestVisible = false;
        left = Ui.H(0, back, s.Square("menu", Pane, "Navigation (Ctrl+B)", w: 40, h: 36), Win11Skin.Sym("appmark").Also(i => i.Margin = new Thickness(12, 0, 0, 0)), name); left.Margin = new Thickness(4, 0, 0, 0); left.HorizontalAlignment = HorizontalAlignment.Left; bar.Children.Add(left);
        line = Ui.Pulse(PulseSize.Tiny); line.Width = 96; line.Height = 28; bpm = s.W("", 14, true); word = s.W("", 14, false, s.Dim); word.Margin = new Thickness(8, 0, 0, 0); bpm.Margin = new Thickness(10, 0, 0, 0); var h = Ui.H(0, slot, bpm, word); foreach (FrameworkElement e in h.Children) e.VerticalAlignment = VerticalAlignment.Center;
        heart = new Press(Part.Icon, h, () => shell.Go("heart"), "Heart") { Height = 36, Padding = new Thickness(10, 0, 10, 0), Margin = new Thickness(0, 0, 4, 0), VerticalAlignment = VerticalAlignment.Center, ToolTip = "Open Heart, to see what's driving it", Cursor = Cursors.Arrow };
        right = Ui.H(0, heart, s.Square("help", () => Help.Show(shell), "Help (F1)", w: 40, h: 36).Also(b => b.Margin = new Thickness(0, 0, 12, 0)), Caption.Button(shell, Caption.Do.Minimize, new Size(46, 48)), Caption.Button(shell, Caption.Do.Maximize, new Size(46, 48)), Caption.Button(shell, Caption.Do.Close, new Size(46, 48))); right.HorizontalAlignment = HorizontalAlignment.Right; bar.Children.Add(right);
        Search = new SearchBox(shell) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center }; bar.Children.Add(Search); Search.Loaded += (_, _) => { if (Ui.Find<Box>(Search) is { Part: Part.Field } b) b.Alt = true; }; Children.Add(bar);      // a softer edge up here
        page = new Border { Background = Ground.Any ? Ground.Under(s.T.Bg) : s.K("layer"), BorderBrush = s.K("cardLine"), BorderThickness = new Thickness(Win11Skin.One, Win11Skin.One, 0, 0), CornerRadius = new CornerRadius(8, 0, 0, 0), Child = Host, SnapsToDevicePixels = true }; body.Children.Add(page); body.Children.Add(side); body.Children.Add(over); SetRow(body, 1); Children.Add(body);
        SizeChanged += (_, e) => { if (!e.WidthChanged) return; if ((e.PreviousSize.Width < 1008) != (e.NewSize.Width < 1008) || side.Child == null) Draw(); Fit(); }; right.SizeChanged += (_, _) => Fit(); Lit();
        KeyEventHandler keys = (_, e) => { if (Shell.Asking) return; if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.D8) { Shell.Go("tool:alerts"); e.Handled = true; } else if (e.Key == Key.Escape && over.Visibility == Visibility.Visible) { Shut(); e.Handled = true; } else if (e.Key == Key.F5) { Again(); e.Handled = true; } else if (Keyboard.Modifiers == ModifierKeys.Alt && e.SystemKey == Key.P && Shell.Page is FilesPage { OnPhone: false } f) { f.TogglePreview(); e.Handled = true; } }; Loaded += (_, _) => { shell.PreviewKeyDown -= keys; shell.PreviewKeyDown += keys; }; Unloaded += (_, _) => shell.PreviewKeyDown -= keys;
    }
    void Again() { if (Shell.Page is FilesPage { OnPhone: false } f) f.Active.Load(); else if (Shell.Page is CleanPage c) c.Refresh(); else Shell.Page?.RenderKeepingScroll(); }

    /// Search sits in the middle, or next to the name when it's tight. The word goes before the heartbeat does.
    void Fit()
    {
        if (ActualWidth <= 0 || Search == null) return; left.Measure(new Size(double.PositiveInfinity, 48)); double Room() { right.Measure(new Size(double.PositiveInfinity, 48)); return ActualWidth - left.DesiredSize.Width - right.DesiredSize.Width - 24; }
        word.Visibility = graph ? Visibility.Collapsed : Visibility.Visible; name.Visibility = Visibility.Visible; var room = Room(); if (room < 230) { word.Visibility = Visibility.Collapsed; room = Room(); } if (room < 200) { name.Visibility = Visibility.Collapsed; left.Measure(new Size(double.PositiveInfinity, 48)); room = Room(); }
        var start = left.DesiredSize.Width + 12; var w = Math.Max(60, Math.Min(Narrow ? 300 : 368, room)); Search.Width = w; Search.Margin = new Thickness(Narrow ? start : Math.Round(Math.Clamp((ActualWidth - w) / 2, start, Math.Max(start, start + room - w))), 0, 0, 0);
    }

    // MARK: The pane

    /// The things of the pane, one under another; the folders scroll in what's left, so what's pinned never leaves.
    sealed class Stack11 : Panel
    {
        public double Room = double.PositiveInfinity; public UIElement? Fold;
        protected override Size MeasureOverride(Size a) { double sum = 0; foreach (UIElement e in Children) if (e != Fold) { e.Measure(new Size(a.Width, double.PositiveInfinity)); sum += e.DesiredSize.Height; } if (Fold != null) { Fold.Measure(new Size(a.Width, Math.Max(90, Room - sum))); sum += Fold.DesiredSize.Height; } return new Size(0, sum); }
        protected override Size ArrangeOverride(Size f) { double y = 0; foreach (UIElement e in Children) { e.Arrange(new Rect(0, y, f.Width, e.DesiredSize.Height)); y += e.DesiredSize.Height; } return f; }
    }
    FrameworkElement Build(bool slim)
    {
        var stack = new Stack11(); Press Row(NavItem n, UIElement? end = null)
        {
            var i = Win11Skin.Sym(n.Icon); FrameworkElement inside; if (slim) inside = end == null ? i : new Grid { Children = { i, end } };
            else { var d = new DockPanel(); i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (end is FrameworkElement x) { DockPanel.SetDock(x, Dock.Right); d.Children.Add(x); } d.Children.Add(s.W(n.Title).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); inside = d; }
            var p = new Press(Part.Nav, inside, () => { Shut(); Shell.Go(n.Route); }, n.Title) { Height = s.HeightOf(Part.Nav), Margin = new Thickness(4, stack.Children.Count == 0 ? 4 : 4, 4, 2), Cursor = Cursors.Arrow, ToolTip = slim ? n.Title : null }; if (slim) { p.Padding = default; p.HorizontalContentAlignment = HorizontalAlignment.Center; } rows.Add((n, p)); return p;
        }
        foreach (var n in Nav.Main)
        {
            if (n.Id != "files" || slim) { stack.Children.Add(Row(n)); continue; }
            var arrow = new Press(Part.Icon, new Glyph11(folded ? "down" : "up", 12), () => { folded = !folded; Draw(over.Visibility == Visibility.Visible); }, folded ? "Show folders" : "Hide folders") { Width = 28, Height = 24, Padding = default, Margin = new Thickness(0, 0, -8, 0), Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; stack.Children.Add(Row(n, arrow)); if (folded) continue;
            var list = new StackPanel(); foreach (var p in Nav.Places()) { var x = p; var d = Ui.H(12, Win11Skin.Sym(p.Name == "Downloads" ? "download" : Kit.Name(p.Icon) ?? "folder"), s.W(p.Name).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); var k = new Press(Part.NavChild, d, () => { Shut(); Shell.Go(x.Route); }, p.Name) { Height = s.HeightOf(Part.NavChild), Margin = new Thickness(4, 0, 4, 1), Cursor = Cursors.Arrow, ToolTip = p.Note.Length > 0 ? p.Note : null }; FilesPage.Wire(k, p, Shell); kids.Add((p, k)); list.Children.Add(k); }
            Press add = null!; add = new Press(Part.NavChild, Ui.H(12, Win11Skin.Sym("add"), s.W("Add a folder").Also(t => t.VerticalAlignment = VerticalAlignment.Center)), () => (Shell.Page as FilesPage ?? new FilesPage(Shell)).AddFolderMenu(add), "Add a folder") { Height = s.HeightOf(Part.NavChild), Margin = new Thickness(4, 0, 4, 1), Cursor = Cursors.Arrow }; list.Children.Add(add);
            stack.Children.Add(stack.Fold = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false, Margin = new Thickness(0, 2, 0, 0) });
        }
        if (Nav.Pinned.Count > 0) { stack.Children.Add(slim ? s.Rule(new Thickness(12, 8, 12, 4)) : s.W("Pinned tools", 14, true).Also(t => t.Margin = new Thickness(17, 12, 0, 6))); foreach (var n in Nav.Pinned) { var id = n.Id; stack.Children.Add(Row(n).Also(p => { var m = new ContextMenu(); m.Items.Add(Shell.Menu("Unpin", () => { Tools.Pin(id, false); Shell.Rebuild(); })); p.ContextMenu = m; })); } }
        var foot = new StackPanel(); var badge = Needs.Count > 0 ? s.Badge(Needs.Count) : null; if (slim && badge != null) { badge.HorizontalAlignment = HorizontalAlignment.Right; badge.VerticalAlignment = VerticalAlignment.Top; badge.Margin = new Thickness(18, -7, -10, 0); }
        Press At(NavItem n, UIElement? end = null) => Row(n, end).Also(p => p.Margin = new Thickness(4, 2, 4, 2)); foot.Children.Add(At(Nav.Alerts, badge)); foot.Children.Add(At(Nav.Settings)); var end = new Border { BorderBrush = s.B0, BorderThickness = new Thickness(0, Win11Skin.One, 0, 0), Padding = new Thickness(0, 2, 0, 2), Child = foot, SnapsToDevicePixels = true };
        var all = new DockPanel { Width = slim ? 48 : Wide }; DockPanel.SetDock(end, Dock.Bottom); all.Children.Add(end); var scroll = Ui.Scroller(stack); scroll.SizeChanged += (_, e) => { stack.Room = e.NewSize.Height; stack.InvalidateMeasure(); }; all.Children.Add(scroll); KeyboardNavigation.SetDirectionalNavigation(all, KeyboardNavigationMode.Contained); return all;
    }
    void Draw(bool open = false)
    {
        rows.Clear(); kids.Clear(); alerts = Needs.Count; var slim = Slim; side.Child = Build(slim); page.Margin = new Thickness(slim ? 48 : Wide, 0, 0, 0); over.Children.Clear(); over.Visibility = open && slim ? Visibility.Visible : Visibility.Collapsed;
        if (open && slim) { var shade = new Border { Background = Brushes.Transparent }; shade.MouseDown += (_, _) => Shut(); over.Children.Add(shade); over.Children.Add(new Border { HorizontalAlignment = HorizontalAlignment.Left, Background = s.K("flyout"), BorderBrush = Skin.B(s.T.WindowEdge, 0.6), BorderThickness = new Thickness(0, Win11Skin.One, Win11Skin.One, 0), CornerRadius = new CornerRadius(0, 8, 0, 0), Child = Build(false) }); } Light();
    }
    void Shut() { if (over.Visibility == Visibility.Visible) Draw(); }
    /// The Navigation button: over the page when it's tight, else the pane itself opens and closes.
    void Pane() { if (Narrow) { if (over.Visibility == Visibility.Visible) Shut(); else Draw(true); } else Sidebar(); }
    public override void Sidebar() { if (Narrow) { Pane(); return; } Store.Set("shell.sideHidden", !Store.Bool("shell.sideHidden")); Draw(); }
    bool Same(string r) => string.Equals(r.TrimEnd('\\'), route.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
    void Light() { var at = kids.Any(k => Same(k.place.Route)); foreach (var (n, p) in rows) p.On = Nav.IsOn(n.Id == "tools" ? "utilities" : n.Route, route) && !(n.Id == "files" && at && !Slim); foreach (var (x, p) in kids) p.On = Same(x.Route); foreach (var (_, p) in kids) if (p.On) { p.BringIntoView(); break; } }

    // MARK: What changes

    public override void Moved(string r)
    {
        var was = Nav.IsFiles(route); route = r; graph = r is "home" or "heart"; slot.Child = graph ? Win11Skin.Sym("heart") : line; back.IsEnabled = Shell.CanGoBack; var files = Nav.IsFiles(r); if (files != was || side.Child == null) { folded = !files; Draw(); } else Light(); last = -1; Beat(); Fit();
    }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); if (b != last) { last = b; bpm.Text = $"{b:0} bpm"; word.Text = Vitals.Word; word.Foreground = BpmWord.Level(b) == 0 ? s.Dim : Skin.B(s.Beat(b)); AutomationProperties.SetName(heart, $"Heart, {b:0} beats a minute, {Vitals.Word.ToLowerInvariant()}. Open Heart."); } if (Needs.Count != alerts) Draw(over.Visibility == Visibility.Visible);
    }
    public override bool Message(string text, string? action, Action? act) { back.IsEnabled = Shell.CanGoBack; return false; }
    public override void Active(bool on) { active = on; Lit(); } void Lit() { Background = s.Mica(active || Demo.On); name.Foreground = active || Demo.On ? Skin.B(s.T.Ink) : Skin.B(s.T.Faint); }
}
