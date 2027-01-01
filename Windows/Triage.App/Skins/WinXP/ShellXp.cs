using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace Triage.App;

public sealed partial class XpSkin
{
    public override ShellView MakeShell(Shell shell)
    {
        if (Px.Test == null && Math.Abs(VisualTreeHelper.GetDpi(shell).DpiScaleX - K) > 0.01) shell.Dispatcher.BeginInvoke(Look.Reload);      // another screen's scaling
        return new ShellXp(shell, this);
    }
}

/// Title bar, menus with what's pinned at the end, every place on the toolbar, the heartbeat in the corner, an address bar, and a blue
/// task pane that always says what can be done with what's in front of you.
sealed class ShellXp : ShellView
{
    readonly XpSkin s; readonly FrameXp frame; readonly Menu menu = new(); readonly StackPanel pins = new() { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right }, facts = new() { Orientation = Orientation.Horizontal };
    readonly DockPanel tools = new() { LastChildFill = false, Margin = new Thickness(3, 0, 3, 0) }; readonly StackPanel pane = new() { Margin = new Thickness(12, 12, 12, 12) }; readonly ScrollViewer paneView; readonly Border address = new(), filesBar = new(); readonly ColumnDefinition corner = new(), side = new();
    readonly TextBlock bpm, word; readonly FrameworkElement brand; string route = "home"; bool behind, active; int alerts = -1; double last = -1; string shown = "";
    static double G => XpSkin.Grow;

    public ShellXp(Shell shell, XpSkin skin) : base(shell)
    {
        s = skin; XpSkin.Root(this); active = shell.IsActive || !shell.IsLoaded; var d = new DockPanel(); void Top(FrameworkElement e) { DockPanel.SetDock(e, Dock.Top); d.Children.Add(e); }
        // menus and tools on the left, the heartbeat two rows tall on the right
        var top = new Grid(); top.ColumnDefinitions.Add(new ColumnDefinition()); top.ColumnDefinitions.Add(corner); top.RowDefinitions.Add(new RowDefinition { Height = new GridLength(22 + G) }); top.RowDefinitions.Add(new RowDefinition { Height = new GridLength(38 + G) });
        FillMenu(); menu.Margin = new Thickness(2, 0, 0, 0); var first = new DockPanel(); DockPanel.SetDock(pins, Dock.Right); first.Children.Add(pins); first.Children.Add(menu); top.Children.Add(new Border { Child = first, BorderBrush = Skin.B(Xp.C(0xD2CDB8)), BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true });
        var bar = new Border { Child = tools, Background = Xp.Toolbar, BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), ClipToBounds = true }; SetRow(bar, 1); top.Children.Add(bar);
        var line = Ui.Pulse(PulseSize.Tiny); bpm = s.T("", 22, true, Xp.BeamText); bpm.LineHeight = 24 * Look.TextScale; word = s.T("", 11, false, Xp.BeamText); bpm.HorizontalAlignment = word.HorizontalAlignment = HorizontalAlignment.Right; var well = new WellXp(line, Ui.V(0, bpm, word), 74);
        brand = new Border { Background = Brushes.White, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(1, 0, 0, 0), Padding = new Thickness(5, 3, 3, 3), Child = well, ToolTip = "Opens Heart, to show what is driving it", Cursor = Cursors.Hand }; brand.MouseLeftButtonUp += (_, _) => shell.Go("heart"); SetColumn(brand, 1); SetRowSpan(brand, 2); top.Children.Add(brand); Top(top);

        Border Band(UIElement e) => new() { Height = 26 + G, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(0, 1, 0, 0), SnapsToDevicePixels = true, Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), Child = e } };
        var g = new Grid { Margin = new Thickness(5, 0, 4, 0) }; foreach (var w in new[] { GridLength.Auto, new GridLength(1.12, GridUnitType.Star), GridLength.Auto, new GridLength(1, GridUnitType.Star), GridLength.Auto }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c, double l = 0) { e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(l, 0, 0, 0); SetColumn(e, c); g.Children.Add(e); }
        Put(Ui.H(5, Grip(), s.T("Address", 11, false, Xp.Label)), 0); Put(address, 1, 5); Put(Ui.H(5, Grip(), s.T("Search", 11, false, Xp.Label)), 2, 9); Search = new SearchBox(shell, null, false); Put(Search, 3, 5); Put(new Press(Part.Icon, Ui.H(5, new MarkXp("go") { Width = 16, Height = 16 }, Ui.Lbl("Go")), () => shell.Go("search"), "Go") { Height = 22 + G, Padding = new Thickness(3, 0, 5, 0), ToolTip = "Search for it", Cursor = Cursors.Arrow }, 4, 3); Top(Band(g)); filesBar = Band(new Border()); Top(filesBar);

        var status = new DockPanel { Margin = new Thickness(3, 0, 0, 0) }; var size = new MarkXp("size") { Width = 13, Height = 13, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom }; DockPanel.SetDock(size, Dock.Right); status.Children.Add(size);
        Press who = null!; who = new Press(Part.Icon, Ui.H(5, new IconXp("computer"), Ui.Lbl(Vitals.Computer), new MarkXp("down") { Width = 8, Height = 8 }), () => Nav.Open(who, Nav.Computers(shell)), $"{Vitals.Computer}. See another computer") { Height = 18 + G, Padding = new Thickness(6, 0, 6, 0), Cursor = Cursors.Arrow, ToolTip = "See another computer", VerticalAlignment = VerticalAlignment.Center }; DockPanel.SetDock(who, Dock.Right); status.Children.Add(who); var sep = Sep(16); DockPanel.SetDock(sep, Dock.Right); status.Children.Add(sep); status.Children.Add(facts); facts.VerticalAlignment = VerticalAlignment.Center;
        var foot = new Border { Height = 22 + G, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(0, 1, 0, 0), SnapsToDevicePixels = true, Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), Child = status } }; DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot);

        paneView = new ScrollViewer { Content = pane, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }; KeyboardNavigation.SetDirectionalNavigation(pane, KeyboardNavigationMode.Contained);
        var body = new Grid(); body.ColumnDefinitions.Add(side); body.ColumnDefinitions.Add(new ColumnDefinition()); body.Children.Add(new Box { Part = Part.Side, Child = paneView }); SetColumn(Host, 1); body.Children.Add(Host); if (Ground.Any) Host.Background = Ground.Under(Colors.White); d.Children.Add(body); ShowSide(!Store.Bool("shell.sideHidden"));

        Press Cap(string sign, Caption.Do what) => s.Cap(sign).Also(p => Caption.Wire(p, shell, what)); var full = shell.WindowState == WindowState.Maximized;
        frame = new FrameXp("Triage", true, d, shell.WindowState, Cap("min", Caption.Do.Minimize), Cap(full ? "restore" : "max", Caption.Do.Maximize), Cap("close", Caption.Do.Close)); Caption.Drag(frame.Bar, shell); Children.Add(frame);
        SizeChanged += (_, e) => { if (e.WidthChanged) { corner.Width = new GridLength((e.NewSize.Width < 960 ? 180 : 222) * Math.Max(1, Look.TextScale)); Toolbar(); Pins(); } }; corner.Width = new GridLength(222 * Math.Max(1, Look.TextScale));
        KeyEventHandler keys = (_, e) => { if (Shell.Asking) return; if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.D8) { Shell.Go("tool:alerts"); e.Handled = true; } else if (e.Key == Key.F3) { Search?.FocusBox(); e.Handled = true; } else if (e.Key == Key.F5) { Again(); e.Handled = true; } }; Loaded += (_, _) => { shell.PreviewKeyDown -= keys; shell.PreviewKeyDown += keys; }; Unloaded += (_, _) => shell.PreviewKeyDown -= keys; Lit();
    }
    void Again() { if (Shell.Page is FilesPage { OnPhone: false } f) f.Active.Load(); else if (Shell.Page is CleanPage c) c.Refresh(); else Shell.Page?.RenderKeepingScroll(); }
    static FrameworkElement Grip() => new Border { Width = 3, Height = 18, BorderBrush = Skin.B(Xp.C(0xB5B09B)), BorderThickness = new Thickness(0, 0, 1, 0), VerticalAlignment = VerticalAlignment.Center, SnapsToDevicePixels = true, Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(1, 0, 0, 0) } };
    static FrameworkElement Sep(double h) => new Border { Width = 2, Height = h, Margin = new Thickness(4, 0, 4, 0), Background = Brushes.White, VerticalAlignment = VerticalAlignment.Center, SnapsToDevicePixels = true, Child = new Border { Width = 1, Background = Xp.FaceLine, HorizontalAlignment = HorizontalAlignment.Left } };

    // MARK: Menus

    MenuItem Item(string text, Action act, string keys = "", bool on = true, bool ticked = false, string? icon = null)
    {
        var m = new MenuItem { Header = text, InputGestureText = keys, IsEnabled = on, IsChecked = ticked }; if (icon != null && !ticked) m.Icon = new IconXp(icon) { Off = !on }; m.Click += (_, _) => act(); return m;
    }
    MenuItem More(string text, IEnumerable<MenuItem> kids, string? icon = null) { var m = Item(text, () => { }, icon: icon); foreach (var k in kids) m.Items.Add(k); return m; }
    void FillMenu()
    {
        void Top(string text, Func<IEnumerable<object>> items) { var m = new MenuItem { Header = text }; m.SetResourceReference(StyleProperty, "barxp"); m.Items.Add(new MenuItem()); m.SubmenuOpened += (_, e) => { if (e.OriginalSource != m) return; m.Items.Clear(); foreach (var i in items()) m.Items.Add(i); }; menu.Items.Add(m); }
        FilesPage? F() => Shell.Page is FilesPage { OnPhone: false } f ? f : null; object Line() => new Separator();
        Top("_File", () => { var f = F(); var p = f?.PickedItems ?? new(); var one = p.Count == 1; return new object[] { Item("_New Folder", () => f!.NewFolder(f.Active), "Ctrl+Shift+N", f != null, icon: "newfolder"), Item("_Open", () => { foreach (var i in p.Take(10)) f!.Open(f.Active, i); }, "Enter", p.Count > 0), Item("_Quick Look", () => QuickLook.Show(Shell, p[0].Path), "Space", one, icon: "preview"), Line(), Item("Move to Recycle _Bin", () => f!.Trash(p.Select(i => i.Path).ToList()), "Delete", p.Count > 0, icon: "trash"), Item("P_roperties", () => Props.Show(p[0].Path), "", one), Line(), Item("_Close", Shell.Close, "Alt+F4") }; });
        Top("_Edit", () => { var text = Keyboard.FocusedElement is TextBox || ApplicationCommands.Copy.CanExecute(null, null); return new object[] { Item("_Undo", Shell.Undo, "Ctrl+Z", Shell.CanUndo, icon: "undo"), Line(), Item("Cu_t", () => ApplicationCommands.Cut.Execute(null, null), "Ctrl+X", text), Item("_Copy", () => ApplicationCommands.Copy.Execute(null, null), "Ctrl+C", text), Item("_Paste", () => ApplicationCommands.Paste.Execute(null, null), "Ctrl+V", text), Line(), Item("_Find", () => Search?.FocusBox(), "Ctrl+K", icon: "search") }; });
        Top("_View", () => { var f = F(); var o = Views(f); o.Add(Line()); o.Add(Item("T_ask Pane", Sidebar, "Ctrl+B", true, side.Width.Value > 0)); o.Add(Item("Two _Panes", () => { f!.ToggleSplit(); Bars(); }, "", f != null, f?.Panes.Count > 1)); o.Add(Item("Pre_view", () => { f!.TogglePreview(); Bars(); }, "", f != null, f?.PreviewOn == true)); o.Add(Item("_Hidden Files", () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); foreach (var p in f!.Panes) p.Load(); }, "", f != null, Store.Bool("files.hidden"))); o.Add(Line()); o.Add(Item("_Refresh", Again, "F5")); return o; });
        Top("_Go", () => { var o = new List<object> { Item("_Back", Shell.GoBack, "Alt+Left", Shell.CanGoBack, icon: "back"), Item("_Forward", Shell.GoForward, "Alt+Right", Shell.CanGoForward, icon: "forward"), Line() }; for (var i = 0; i < Nav.All.Length; i++) { var n = Nav.All[i]; o.Add(Item(n.Title, () => Shell.Go(n.Route), $"Ctrl+{i + 1}", icon: n.Icon)); } o.Add(Line()); o.Add(Item("A_lerts", () => Shell.Go("tool:alerts"), "Ctrl+8", icon: "alerts")); o.Add(Item("_Recycle Bin", () => Shell.Go("place:::trash"), icon: "trash")); return o; });
        Top("_Tools", () => { var o = new List<object>(); foreach (var c in Tools.Categories) o.Add(More(c, Tools.In(c).Select(t => Item(t.Title, () => Shell.Go(Tools.Route(t)), icon: t.Symbol)))); o.Add(Line()); foreach (var (id, n, i) in new[] { ("speed", "Speed _Up", "speedup"), ("volume", "_Volume", "volume"), ("sleep", "S_leep", "sleep") }) o.Add(Item(n, () => Act(id, menu), icon: i)); o.Add(Line()); o.Add(Item("_Settings", () => Shell.Go("settings"), "Ctrl+,", icon: "settings")); return o; });
        Top("_Help", () => new object[] { Item("Triage _Help", () => Help.Show(Shell), "F1", icon: "help"), Item("Take the _Tour", () => Tour.Start(Shell)), Line(), Item("_About Triage", () => Shell.Go("settings:plan"), icon: "appmark") });
    }
    List<object> Views(FilesPage? f)
    {
        var a = f?.Active; void Show(string v) { f!.Show(a!, v); Bars(); } var o = new List<object> { Item("_Icons", () => Show("icons"), "", f != null, a?.View == "icons"), Item("_Columns", () => Show("columns"), "", f != null, a?.View == "columns"), Item("_Details", () => Show("list"), "", f != null, a?.View == "list"), new Separator() };
        foreach (var (k, n) in new[] { ("name", "Sort by Name"), ("size", "Sort by Size"), ("kind", "Sort by Type"), ("date", "Sort by Date Modified") }) o.Add(Item(n, () => f!.SortBy(a!, k), "", f != null, a?.Sort == k)); return o;
    }
    void Act(string id, FrameworkElement by) => new HomePage(Shell).Actions.First(a => a.Id == id).Act(by);

    void Pins()
    {
        pins.Children.Clear(); pins.Children.Add(Grip()); pins.Children.Add(s.T("Pinned", 11, false, Xp.Label).Also(t => { t.Margin = new Thickness(4, 0, 4, 0); t.VerticalAlignment = VerticalAlignment.Center; })); var room = ActualWidth - corner.Width.Value - 300 * Look.TextScale - 80;
        foreach (var p in Nav.Pinned) { var b = s.Tool(p.Icon, p.Title, () => Shell.Go(p.Route), p.Title, 16, p.Route == route); b.Height = 20 + G; b.Padding = new Thickness(3, 0, 5, 0); b.Measure(new Size(1000, 100)); room -= b.DesiredSize.Width; if (room < 0 && ActualWidth > 0) break; pins.Children.Add(b); }
        Press more = null!; more = new Press(Part.Icon, new MarkXp("more") { Width = 12, Height = 12 }, () => { var m = new ContextMenu(); foreach (var p in Nav.Pinned) m.Items.Add(Item(p.Title, () => Shell.Go(p.Route), icon: p.Icon)); m.Items.Add(new Separator()); foreach (var c in Tools.Categories) m.Items.Add(More($"Pin From {c}", Tools.All.Where(t => t.Category == c && t.Id is not ("clean" or "alerts")).Select(t => { var on = Tools.Favorites.Contains(t.Id); return Item(t.Title, () => { Tools.Pin(t.Id, !on); Shell.Rebuild(); }, "", true, on, t.Symbol); }))); Nav.Open(more, m); }, "More, and choose what is pinned") { Width = 16, Height = 20 + G, ToolTip = "More, and choose what is pinned", Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 3, 0) }; pins.Children.Add(more);
    }

    // MARK: The toolbar: as much as fits, in words

    Press Past(IEnumerable<string> pages, Action step, string tip)
    {
        var l = pages.Take(9).ToList(); Press p = null!; p = new Press(Part.Icon, new MarkXp("down") { Width = 8, Height = 8 }, () => { var m = new ContextMenu(); foreach (var r in l) m.Items.Add(Item(Nav.TitleOf(r).Replace("_", "__"), () => { for (var i = 0; i < 60 && route != r; i++) step(); })); Nav.Open(p, m); }, tip) { Width = 12, Height = 32 + G, Padding = default, ToolTip = tip, IsEnabled = l.Count > 0, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; return p;
    }
    void Toolbar()
    {
        double room = ActualWidth > 0 ? ActualWidth - (ActualWidth < 960 ? 180 : 222) * Math.Max(1, Look.TextScale) - 16 : 960; var places = Nav.Main.Append(Nav.Settings).ToList();
        for (var tight = 0; tight < 12; tight++)
        {
            tools.Children.Clear(); double size = tight == 0 ? 24 : 16; void Left(FrameworkElement e) { DockPanel.SetDock(e, Dock.Left); e.Margin = new Thickness(0, 0, tight > 1 ? 0 : 1, 0); if (e is Press { Content: StackPanel } p && size < 24) { p.Height = 28 + G; p.Padding = new Thickness(tight > 2 ? 2 : 4, 0, tight > 2 ? 3 : 5, 0); } tools.Children.Add(e); } void Right(FrameworkElement e) { DockPanel.SetDock(e, Dock.Right); tools.Children.Add(e); }
            Left(s.Tool("back", tight > 1 ? "" : "Back", Shell.GoBack, "Back (Alt+Left)", 24).Also(b => b.IsEnabled = Shell.CanGoBack)); if (tight < 2) Left(Past(Shell.Behind, Shell.GoBack, "Pages behind this one")); Left(s.Tool("forward", "", Shell.GoForward, "Forward (Alt+Right)", 24).Also(b => b.IsEnabled = Shell.CanGoForward)); if (tight < 2) Left(Past(Shell.Ahead, Shell.GoForward, "Pages ahead of this one")); Left(Sep(26)); if (tools.Children[^1] is Border sep) sep.Margin = new Thickness(tight > 1 ? 2 : 4, 0, tight > 1 ? 2 : 4, 0);
            Right(s.Tool("help", tight > 0 ? "" : "Help", () => Help.Show(Shell), "Help (F1)", size)); Right(s.Tool("alerts", tight > 0 ? Needs.Count > 0 ? $"({Needs.Count})" : "" : Needs.Count > 0 ? $"Alerts ({Needs.Count})" : "Alerts", () => Shell.Go("tool:alerts"), "Alerts (Ctrl+8)", size, route == "tool:alerts"));
            var keep = places.Count - Math.Max(0, tight - 2); foreach (var p in places.Take(keep)) Left(s.Tool(p.Icon, p.Title, () => Shell.Go(p.Route), p.Title, size, Nav.IsOn(p.Id == "tools" ? "utilities" : p.Route, route)));
            if (keep < places.Count) { Press m = null!; m = new Press(Part.Icon, new MarkXp("more") { Width = 12, Height = 12 }, () => { var c = new ContextMenu(); foreach (var p in places.Skip(keep)) c.Items.Add(Item(p.Title, () => Shell.Go(p.Route), icon: p.Icon)); Nav.Open(m, c); }, "More places") { Width = 18, Height = 28 + G, ToolTip = "More places", Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; Left(m); }
            double need = 0; foreach (FrameworkElement e in tools.Children) { e.Measure(new Size(double.PositiveInfinity, 100)); need += e.DesiredSize.Width; } if (need <= room || keep <= 2) break;
        }
    }

    void Bars()
    {
        Toolbar(); Pins(); var f = Shell.Page is FilesPage { OnPhone: false } x && Nav.IsFiles(route) ? x : null; var dir = f?.Active.Dir;
        var icon = f != null ? FolderIcon(dir!) : route == "utilities" ? "tools" : route == "heart" ? "heart" : Nav.All.Append(Nav.Settings).FirstOrDefault(n => Nav.IsOn(n.Route, route) && n.Id != "tools")?.Icon ?? (route.StartsWith("tool:") ? Tools.Find(route[5..])?.Symbol : null) ?? "search"; var words = f != null ? dir == "::drives" ? "This PC" : dir! : route.StartsWith("settings") ? "Settings" : Nav.TitleOf(route);
        var row = new DockPanel(); var drop = new DropXp { Width = 16, Height = 17 + G }; DockPanel.SetDock(drop, Dock.Right); row.Children.Add(drop); row.Children.Add(Ui.H(5, new IconXp(icon), s.T(words)).Also(h => { foreach (FrameworkElement e in h.Children) e.VerticalAlignment = VerticalAlignment.Center; }));
        Press a = null!; a = new Press(Part.Field, row, () => Nav.Open(a, Places()), $"Address, {words}") { Height = 21 + G, Padding = new Thickness(5, 1, 2, 1), HorizontalContentAlignment = HorizontalAlignment.Stretch, Cursor = Cursors.Arrow, ToolTip = "Every page and tool" }; address.Child = a; frame.Title = (f != null ? dir == "::drives" ? "This PC" : Demo.On ? System.IO.Path.GetFileName(dir!) : Folders.Name(dir!) : words) + " - Triage";
        filesBar.Visibility = f != null ? Visibility.Visible : Visibility.Collapsed; if (f == null) return;
        var h = Ui.H(2, Grip()); h.Margin = new Thickness(5, 0, 4, 0); Press T(string i, string w, Action act, string tip, bool on = false, bool arrow = false, bool ok = true) { var p = s.Tool(i, w, act, tip, 16, on, arrow); p.IsEnabled = ok; h.Children.Add(p); return p; }
        T("up", "Up", f.Active.Up, "Up to the folder around this (Backspace)", ok: dir != "::drives"); T("newfolder", "New Folder", () => f.NewFolder(f.Active), "New folder (Ctrl+Shift+N)", ok: dir != "::drives"); Press v = null!; v = T("list", "Views", () => { var m = new ContextMenu(); foreach (var i in Views(f)) m.Items.Add(i); Nav.Open(v, m); }, "Views, and how to sort", arrow: true);
        T("panes", "Two Panes", () => { f.ToggleSplit(); Bars(); }, "Another folder beside this one", f.Panes.Count > 1); T("preview", "Preview", () => { f.TogglePreview(); Bars(); }, "Preview", f.PreviewOn); T("undo", "Undo", Shell.Undo, "Undo (Ctrl+Z)", ok: Shell.CanUndo); Press more = null!; more = T("more", "", () => Nav.Open(more, f.More(f.Active)), "More");
        var find = Ui.Field(f.Active.Filter, "Show names with"); find.Width = 150 * Look.TextScale; find.TextChanged += (_, _) => f.Filter(f.ActiveIndex, find.Text); h.Children.Add(find.Also(q => q.Margin = new Thickness(8, 0, 0, 0))); h.VerticalAlignment = VerticalAlignment.Center; ((Border)filesBar.Child).Child = h;
    }
    ContextMenu Places()
    {
        var m = new ContextMenu(); foreach (var n in Nav.Main.Append(Nav.Settings)) m.Items.Add(Item(n.Title, () => Shell.Go(n.Route), icon: n.Icon)); m.Items.Add(new Separator()); foreach (var c in Tools.Categories) m.Items.Add(More(c, Tools.In(c).Select(t => Item(t.Title, () => Shell.Go(Tools.Route(t)), icon: t.Symbol)))); m.Items.Add(new Separator()); foreach (var p in Nav.Places()) m.Items.Add(Item(p.Name.Replace("_", "__"), () => Shell.Go(p.Route), icon: PlaceIcon(p))); return m;
    }
    static string PlaceIcon(PlaceItem p) => p.Name == "Downloads" ? "download" : Kit.Name(p.Icon) ?? "folder"; static string FolderIcon(string d) => d.EndsWith("Downloads") ? "download" : d == "::drives" ? "computer" : "folder";

    // MARK: The task pane

    bool Shut(string name) => Store.Bool(Key0(name), name == "Details" && Nav.IsFiles(route)); string Key0(string name) => "xp.shut." + (name == "Details" && Nav.IsFiles(route) ? "files." : "") + name;
    void Group(string name, string? icon, params UIElement?[] kids)
    {
        var first = icon != null; var list = new StackPanel(); foreach (var k in kids) if (k != null) list.Children.Add(k); if (list.Children.Count == 0) return; var shut = Shut(name);
        var body = new Border { Background = first ? Xp.FirstBody : Xp.GroupBody, BorderBrush = Brushes.White, BorderThickness = new Thickness(1, 0, 1, 1), Padding = new Thickness(11, 7, 8, 8), Child = list, Visibility = shut ? Visibility.Collapsed : Visibility.Visible, SnapsToDevicePixels = true };
        var sign = new MarkXp(shut ? "open" : "shut", first ? Brushes.White : Xp.PaneInk) { Width = 17, Height = 17 }; var round = new Grid { Width = 17, Height = 17, Margin = new Thickness(0, 0, 5, 0), Children = { new System.Windows.Shapes.Ellipse { Fill = first ? Skin.B(Xp.C(0x2D62D0)) : Brushes.White, Stroke = Skin.B(Xp.C(first ? 0x9DB9F2u : 0xA9BEEB)), StrokeThickness = 1 }, sign } };
        var words = s.T(name, 11, true, first ? Brushes.White : Xp.PaneInk); words.VerticalAlignment = VerticalAlignment.Center; words.Margin = new Thickness(first ? 42 : 11, 0, 4, 0); var row = new DockPanel(); DockPanel.SetDock(round, Dock.Right); row.Children.Add(round); row.Children.Add(words);
        var head = new Border { Height = 25 + G, CornerRadius = new CornerRadius(4, 4, 0, 0), Background = first ? Xp.FirstHead : Xp.GroupHead, Child = row };
        var press = new Press(Part.Act, head, null, name) { HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = default }; press.Changed += st => words.TextDecorations = st.Focus ? TextDecorations.Underline : null;
        press.Click += (_, _) =>
        {
            var close = body.Visibility == Visibility.Visible; Store.Set(Key0(name), close); sign.Kind = close ? "open" : "shut"; sign.InvalidateVisual(); if (!Skin.Animates) { body.Visibility = close ? Visibility.Collapsed : Visibility.Visible; return; }
            // slides open or shut
            body.Visibility = Visibility.Visible; body.Measure(new Size(body.ActualWidth > 0 ? body.ActualWidth : 188, double.PositiveInfinity)); var tall = body.DesiredSize.Height; body.ClipToBounds = true; var a = new DoubleAnimation(close ? tall : 0, close ? 0 : tall, TimeSpan.FromMilliseconds(200)); a.Completed += (_, _) => { body.BeginAnimation(HeightProperty, null); if (close) body.Visibility = Visibility.Collapsed; }; body.BeginAnimation(HeightProperty, a);
        };
        var g = new Grid { Margin = new Thickness(0, pane.Children.Count == 0 ? 0 : 12, 0, 0) }; g.Children.Add(new StackPanel { Children = { press, body } }); if (first) g.Children.Add(new IconXp(icon!, 32) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(5, 25 + G - 32, 0, 0) }); pane.Children.Add(g);
    }
    Press Task(string icon, string words, Action<FrameworkElement> act, bool bold = false, bool on = true)
    {
        var t = s.T(words, 11, bold, bold && !on ? Xp.Detail : Xp.PaneInk, true); t.LineHeight = 14 * Look.TextScale; var i = new IconXp(icon) { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 0, 6, 0) }; var d = new DockPanel(); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); t.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(t);
        Press p = null!; p = new Press(Part.Link, d, () => act(p), words) { Padding = new Thickness(0, 2, 0, 2), HorizontalContentAlignment = HorizontalAlignment.Stretch, MinHeight = 20 }; p.Changed += st => t.TextDecorations = st.Hover ? TextDecorations.Underline : null; return p;
    }
    Press Goes(string icon, string words, string to) => Task(icon, words, _ => Shell.Go(to)); Press Tool(string id) { var t = Tools.Find(id)!; return Goes(t.Symbol, t.Title, Tools.Route(t)); }
    TextBlock Fact(string words, bool bold = false, double above = 3) => s.T(words, 11, bold, Xp.Detail, true).Also(t => t.Margin = new Thickness(0, above, 0, 0));

    /// What can be done here. Called again when something else is picked.
    public void Tasks()
    {
        var f = Shell.Page is FilesPage { OnPhone: false } x && Nav.IsFiles(route) ? x : null; var up = HeartPage.OnFor; var drive = Demo.On ? "C:" : System.IO.Path.GetPathRoot(global::Triage.Places.Home)?.TrimEnd('\\') ?? "C:"; var picked = f?.PickedItems ?? new();
        var key = $"{route}|{f?.Active.Dir}|{string.Join("|", picked.Select(p => p.Path))}|{Shell.CanUndo}|{ApplicationKey()}"; if (key == shown) return; shown = key; pane.Children.Clear(); paneView.ScrollToTop();
        UIElement Undo(string words) => Task("undo", words, _ => Shell.Undo()).Also(p => { p.IsEnabled = Shell.CanUndo; p.Opacity = Shell.CanUndo ? 1 : 0.55; p.ToolTip = Shell.CanUndo ? null : "There is nothing to undo."; });
        Press[] Else() => new[] { Goes("download", "Downloads", "place:" + (Demo.On ? Demo.Downloads : global::Triage.Places.Downloads)), Goes("trash", "Recycle Bin", "place:::trash"), Goes("phone", "Phone", "settings:phone") };
        if (f != null)
        {
            var one = picked.Count == 1 ? picked[0] : null; var what = one == null ? "these" : one.Dir ? "this folder" : one.Kind is "Image" ? "this picture" : "this file"; var a = f.Active;
            if (picked.Count == 0) Group("File Tasks", "folder", Task("newfolder", "Make a new folder", _ => f.NewFolder(a)), Undo("Undo the last change"), Tool("tidy"), Tool("duplicates"));
            else Group("File Tasks", "folder", one != null ? Task("help", "Can I delete this?", _ => Advisor.Show(Shell, one.Path), true) : null, Task("preview", $"Open {what}", _ => { foreach (var i in picked.Take(10)) f.Open(a, i); }), one != null ? Task("info", $"See its properties", _ => Props.Show(one.Path)) : null, Task("rename", picked.Count > 1 ? "Rename these" : $"Rename {what}", _ => { if (one != null) f.RenameThis(one.Path); else { RenamePage.Pending = a.Selected; Shell.Go("tool:rename"); } }), Task("dupes", $"Copy {what}", _ => f.CopyThese(a.Selected)), picked.All(p => !p.Dir) ? Task("convert", $"Convert {what}", _ => { ConverterPage.Pending = a.Selected; Shell.Go("tool:converter"); }) : null, Task("trash", "Move to the Recycle Bin", _ => f.Trash(a.Selected)));
            Group("Other Places", null, Nav.Places().Select(p => (UIElement?)Task(PlaceIcon(p), p.Name, _ => Shell.Go(p.Route), Same(p.Route), !Same(p.Route)).Also(b => { FilesPage.Wire(b, p, Shell); if (p.Note.Length > 0) b.ToolTip = p.Note; })).Append(Task("newfolder", "Add a folder", by => f.AddFolderMenu(by))).ToArray());
            Group("Details", null, one != null ? new UIElement?[] { Fact(one.Name, true, 0), Fact(Kinds.Say(one.Kind)), one.Dir ? null : Fact(Fmt.Bytes(one.Size)), one.Modified == default ? null : Fact($"Modified {one.Modified:MMMM d, yyyy}") } : new UIElement?[] { Fact(picked.Count > 0 ? $"{picked.Count} things picked" : a.Dir == "::drives" ? "This PC" : System.IO.Path.GetFileName(a.Dir), true, 0), Fact(FilesPage.Status(a)) });
        }
        else switch (route)
        {
            case "home": Group($"{Vitals.Computer} Tasks", "computer", Task("speedup", "Speed Up", b => Act("speed", b)), Task("volume", "Volume", b => Act("volume", b)), Task("sleep", "Sleep", b => Act("sleep", b))); Group("Other Places", null, Else().Prepend(Tool("history")).ToArray()); Group("Details", null, Fact(Vitals.Computer, true, 0), Fact(up), Fact($"Health: {HeartPage.Health} of 100"), Fact($"Main drive ({drive}): {Fmt.Gb(Vitals.Snap.DiskTotal)}")); break;
            case "heart": var day = HomePage.Day(); Group("Heart Tasks", "heart", Task("apps", "Quit a busy app", b => Act("speed", b)), Task("alerts", "Choose when to be told", _ => Shell.Go("tool:alerts")), Task("sleep", "Put this PC to sleep", b => Act("sleep", b))); Group("See Also", null, Tool("history"), Goes("hardware", "Hardware", "hardware"), Tool("sensors"), Tool("diskhealth")); Group("Details", null, Fact($"Health: {HeartPage.Health} of 100", true, 0), Fact(up), Fact("Last 24 hours:", above: 9), Fact($"Average {day.Average:0} bpm"), Fact($"Highest {day.High:0}{(day.HighAt is DateTime t ? $", at {t:h:mm tt}" : "")}")); break;
            case "clean" when Shell.Page is CleanPage c: Group("Space Tasks", "space", Task("check", "Tick all but Recycle Bin", _ => c.TickAll(true)), Task("close", "Untick everything", _ => c.TickAll(false)), Task("search", "Look again", _ => c.Refresh()), Undo("Undo the last change")); Group("See Also", null, Tool("diskmap"), Tool("duplicates"), Tool("forgotten"), Tool("uninstaller"), Tool("browsers"), Tool("tidy"), Tool("diskhealth")); Group("Details", null, Fact($"Main drive ({drive})", true, 0), Fact($"Holds {Fmt.Gb(Vitals.Snap.DiskTotal)}"), Fact($"{Fmt.Gb(Vitals.Snap.DiskFree)} free")); break;
            case "apps": var app = XpSkin.PickedApp(Shell.Page as AppsPage); Group("App Tasks", "apps", app is { IsSystem: false } && Shell.Page is AppsPage p0 ? Task("close", $"Quit {app.Name}", _ => p0.Quit(app)) : null, app?.ExePath != null ? Task("folder", "Show it in its folder", _ => Platform.Reveal(app.ExePath)) : null, Goes("uninstall", "Uninstall an app", "tool:uninstaller"), Tool("startup")); Group("See Also", null, Tool("network"), Tool("ports"), Tool("crashes"), Goes("heart", "Heart", "heart")); if (app != null) Group("Details", null, Fact(app.IsSystem ? "Windows" : app.Name, true, 0), Fact($"Processor: {app.Cpu:0}%"), Fact($"Memory: {Fmt.Ram(app.Memory)}"), Fact($"{app.Processes.Count} process{(app.Processes.Count == 1 ? "" : "es")}")); break;
            case "hardware": Group("Hardware Tasks", "hardware", Task("dupes", "Copy all of this", _ => { try { Clipboard.SetText(string.Join(Environment.NewLine, new HardwarePage(Shell).Parts.Select(p => $"{p.name}: {p.value}"))); Shell.Toast("Copied what's inside this PC."); } catch { } }), Tool("diskhealth"), Tool("sensors")); Group("See Also", null, Goes("heart", "Heart", "heart"), Tool("history"), Tool("overlay")); Group("Details", null, Fact(Vitals.Computer, true, 0), Fact(up), Fact(HeartPage.Since)); break;
            case "utilities": Group("Tool Tasks", "tools", Task("add", "Choose what is pinned", _ => (pins.Children[^1] as Press)?.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Primitives.ButtonBase.ClickEvent))), Undo("Undo the last change")); Group("Pinned", null, Nav.Pinned.Select(p => (UIElement?)Goes(p.Icon, p.Title, p.Route)).ToArray()); Group("Other Places", null, Else()); break;
            case var r when r.StartsWith("settings"): Group("Pick What to Change", "settings", SettingsPage.Sections.Select(n => { var on = r == n.Route || r == "settings" && n.Id == "appearance"; return (UIElement?)Task(n.Icon, n.Title, _ => Shell.Go(n.Route), on, !on); }).ToArray()); Group("See Also", null, Tool("alerts"), Task("help", "Triage Help", _ => Help.Show(Shell))); break;
            case var r when r.StartsWith("tool:") && Tools.Find(r[5..]) is { } tool:
                var pinned = Tools.Favorites.Contains(tool.Id); Group("Tool Tasks", Kit.Name(tool.Symbol) ?? "tools", tool.Id == "alerts" ? null : Task(pinned ? "close" : "add", pinned ? "Unpin this tool" : "Pin this tool", _ => { Tools.Pin(tool.Id, !pinned); Shell.Rebuild(); }), Undo("Undo the last change"), Goes("tools", "See every tool", "utilities")); Group(tool.Category, null, Tools.In(tool.Category).Select(n => { var on = n.Id == tool.Id; return (UIElement?)Task(n.Symbol, n.Title, _ => Shell.Go(Tools.Route(n)), on, !on); }).ToArray()); Group("Details", null, Fact(tool.Title, true, 0), Fact(tool.Blurb + (tool.Blurb.EndsWith('?') ? "" : "."))); break;
            default: Group("Other Places", null, Else()); break;
        }
    }
    string ApplicationKey() => route == "apps" ? XpSkin.PickedApp(Shell.Page as AppsPage)?.Id ?? "" : "";
    bool Same(string r) => string.Equals(r.TrimEnd('\\'), route.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
    public override void Sidebar() { var on = side.Width.Value == 0; Store.Set("shell.sideHidden", !on); ShowSide(on); }
    void ShowSide(bool on) => side.Width = new GridLength(on ? 212 + 60 * Math.Max(0, Look.TextScale - 1) / 0.3 * 0.7 : 0);

    // MARK: What changes

    public override void Moved(string r) { route = r; Bars(); Tasks(); last = -1; alerts = Needs.Count; Beat(); }
    /// Something else was picked on the page.
    public void Again(bool bars) { if (bars) Bars(); Tasks(); Facts(); }
    void Facts()
    {
        var v = Vitals.Snap; var l = new List<string>();
        if (Shell.Page is FilesPage { OnPhone: false } f && Nav.IsFiles(route)) { var p = f.PickedItems; l.Add(p.Count > 0 ? $"{p.Count} of {f.Active.Items.Count:N0} items selected" : $"{f.Active.Items.Count:N0} items"); l.Add(Fmt.Bytes((p.Count > 0 ? p : f.Active.Items).Sum(i => (double)i.Size))); l.Add($"{Fmt.Gb(v.DiskFree)} free"); }
        else switch (route)
        {
            case "heart": l.Add($"{Vitals.Bpm:0} bpm, {Vitals.Word}"); l.Add($"Health {HeartPage.Health} of 100"); l.Add("Read every 1.5 seconds"); break; case "clean" when Shell.Page is CleanPage c: l.Add($"{c.PickedTargets.Count} of {c.Groups.Count} ticked"); l.Add(Fmt.Gb(c.PickedBytes)); l.Add($"{Fmt.Gb(v.DiskFree)} free"); break;
            case "utilities": l.Add($"{Tools.Categories.Sum(c => Tools.In(c).Count())} tools"); l.Add($"{Fmt.Gb(v.DiskFree)} free"); break; case "apps": l.Add($"{Vitals.Apps.Count} apps"); l.Add($"Processor {v.Cpu:0}%"); l.Add($"Memory {v.MemFraction * 100:0}%"); break;
            default: l.Add(Needs.Count == 0 ? "All is well" : Needs.Sentence.TrimEnd('.')); l.Add($"Processor {v.Cpu:0}%"); l.Add($"Memory {v.MemFraction * 100:0}%"); if (Vitals.Degrees is double d) l.Add($"{d:0} °C"); l.Add($"{Fmt.Gb(v.DiskFree)} free"); break;
        }
        facts.Children.Clear(); for (var i = 0; i < l.Count; i++) { facts.Children.Add(s.T(l[i]).Also(t => { t.Margin = new Thickness(6, 0, 9, 0); t.VerticalAlignment = VerticalAlignment.Center; })); if (i < l.Count - 1) facts.Children.Add(Sep(16).Also(x => x.Margin = new Thickness(0))); }
    }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); if (b != last) { last = b; bpm.Text = $"{b:0}"; word.Text = $"bpm, {Vitals.Word}"; bpm.Foreground = word.Foreground = BpmWord.Level(b) == 0 ? Xp.BeamText : Skin.B(s.Beat(b)); AutomationProperties.SetName(brand, $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}"); } Facts(); if (Needs.Count != alerts) { alerts = Needs.Count; Toolbar(); } if (route == "apps") Tasks();
    }
    public override bool Message(string text, string? action, Action? act) { Bars(); Tasks(); return false; }      // Undo lights up in the pane and the bar; the balloon says the rest
    public override void Active(bool on) { active = on; Lit(); } public void Behind(bool on) { behind = on; Lit(); } void Lit() => frame.Lit = (active || Demo.On) && !behind;
}
