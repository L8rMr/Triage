using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

public sealed partial class Win95Skin
{
    public override ShellView MakeShell(Shell shell)
    {
        // another screen, another scaling: the type is drawn for each, so everything is made again
        if (Px.Test == null && Math.Abs(VisualTreeHelper.GetDpi(shell).DpiScaleX - K) > 0.01) shell.Dispatcher.BeginInvoke(Look.Reload);
        return new Shell95(shell, this);
    }
}

/// A title bar, menus, a toolbar that shows only what the page can use, a tree with every page and tool in it, and a status bar with the pulse.
sealed class Shell95 : ShellView
{
    readonly Win95Skin s; readonly Menu menu = new(); readonly FrameworkElement bar; readonly TextBlock title;
    readonly DockPanel tools = new() { LastChildFill = false, Margin = new Thickness(2, 0, 2, 0) }; readonly StackPanel left = new() { Orientation = Orientation.Horizontal }; readonly TextBlock find; readonly Press go, help;
    readonly StackPanel tree = new() { Margin = new Thickness(3) }; readonly ScrollViewer treeView; readonly ColumnDefinition side = new();
    readonly TextBlock head, path, said, drive, bpm; readonly StackPanel beat; readonly Border page = new();
    string route = "home", drawn = ""; string? message; DispatcherTimer? quiet; bool behind, active = true; int alerts = -1; double words = -1;
    /// What a person opened or closed by hand; the rest folds when the tree wouldn't fit.
    static readonly Dictionary<string, bool> hand = new();
    double G => s.Grow;

    public Shell95(Shell shell, Win95Skin skin) : base(shell)
    {
        s = skin; Win95Skin.Root(this); active = shell.IsActive || !shell.IsLoaded; var full = shell.WindowState == WindowState.Maximized;
        var d = new DockPanel { LastChildFill = true };
        void Top(FrameworkElement e) { DockPanel.SetDock(e, Dock.Top); d.Children.Add(e); }

        Press Cap(string[] art, Caption.Do what) { var p = s.Cap(art); Caption.Wire(p, shell, what); return p; }
        bar = s.Bar(shell, "", true, (W95.X, Cap(W95.X, Caption.Do.Close)), (W95.Max, Cap(full ? W95.Restore : W95.Max, Caption.Do.Maximize)), (W95.Min, Cap(W95.Min, Caption.Do.Minimize)));
        // the glyph of Minimize sits low, as it did
        if (((DockPanel)bar).Children[2] is Press { Content: FrameworkElement low }) low.Margin = new Thickness(-2, 7, 0, 0);
        title = ((DockPanel)bar).Children.OfType<TextBlock>().First(); Caption.Drag(bar, shell); Top(bar);

        menu.Height = 19 + G; menu.Margin = new Thickness(0, 1, 0, -1); FillMenu(); Top(menu); Top(new Rule95());

        var row = new Grid { Height = 27 + G }; row.ColumnDefinitions.Add(new ColumnDefinition()); row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        left.Margin = new Thickness(2, 0, 0, 0); left.VerticalAlignment = VerticalAlignment.Center; row.Children.Add(new Border { Child = left, ClipToBounds = true });
        find = s.Keyed("Fi_nd:"); Search = new SearchBox(shell, "", false) { Width = 236, VerticalAlignment = VerticalAlignment.Center }; if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box) { Aid.SetSign(box, ""); AutomationProperties.SetName(box, "Find a file, or say what you want done"); }
        Keys95.Add('N', Search, () => Search.FocusBox());
        go = s.Tool("search", null, () => shell.Go("search"), "Find (Ctrl+K)"); help = s.Tool("help", null, () => Help.Show(shell), "Help (F1)");
        var right = Ui.H(0, find.Also(f => f.Margin = new Thickness(6, 0, 6, 0)), Search, go.Also(g => g.Margin = new Thickness(4, 0, 4, 0)), help); right.Margin = new Thickness(0, 0, 2, 0); right.VerticalAlignment = VerticalAlignment.Center; SetColumn(right, 1); row.Children.Add(right); Top(row); Top(new Rule95 { Margin = new Thickness(0, 0, 0, 2) });
        SizeChanged += (_, _) => Fit();

        said = s.T0(""); drive = s.T0(""); bpm = s.T0(""); foreach (var t in new[] { said, drive, bpm }) t.VerticalAlignment = VerticalAlignment.Center;
        var pulse = Ui.Pulse(PulseSize.Tiny); pulse.Height = 18 + G; pulse.Width = 150; pulse.ClipToBounds = true;
        beat = Ui.H(6, new Border { Background = Brushes.Black, Child = pulse, ClipToBounds = true }, bpm); beat.Background = Brushes.Transparent; beat.ToolTip = "Open Heart"; beat.MouseLeftButtonUp += (_, _) => shell.Go("heart");
        FrameworkElement Panel(UIElement e, double w, double l = 5) => new Frame95(Bevel.Status, e) { Padding = new Thickness(l, 0, 5, 0), Width = w, Margin = new Thickness(double.IsNaN(w) ? 0 : 2, 0, 0, 0), Height = 20 + G };
        var status = new DockPanel { Margin = new Thickness(0, 2, 0, 0) }; foreach (var p in new[] { Panel(beat, double.NaN, 0).Also(x => x.Margin = new Thickness(2, 0, 0, 0)), Panel(drive, 170 + 12 * G) }) { DockPanel.SetDock(p, Dock.Right); status.Children.Add(p); } status.Children.Add(Panel(said, double.NaN));
        DockPanel.SetDock(status, Dock.Bottom); d.Children.Add(status);

        side.Width = new GridLength(Math.Clamp(Store.Dbl("win95.tree", 224), 160, 360) + 10 * G); side.MinWidth = 160; side.MaxWidth = 360 + 10 * G;
        var main = new Grid(); main.ColumnDefinitions.Add(side); main.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(4) }); main.ColumnDefinitions.Add(new ColumnDefinition { MinWidth = 300 });
        FrameworkElement Strip(UIElement e) => new Frame95(Bevel.Status, e) { Height = 19 + G, Padding = new Thickness(5, 0, 5, 0), Margin = new Thickness(0, 0, 0, 2) };
        treeView = new ScrollViewer { Content = tree, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }; treeView.SizeChanged += (_, e) => { if (e.HeightChanged) Draw(); };      // it only makes the tree again when a group has to fold or open
        var a = new DockPanel(); var all = Strip(s.T0("All of Triage").Also(t => t.VerticalAlignment = VerticalAlignment.Center)); DockPanel.SetDock(all, Dock.Top); a.Children.Add(all); a.Children.Add(new Frame95(Bevel.Field, treeView) { Fill = W95.Hi }); main.Children.Add(a);
        var split = new GridSplitter { Width = 4, HorizontalAlignment = HorizontalAlignment.Stretch, Background = Brushes.Transparent, Focusable = false, ResizeBehavior = GridResizeBehavior.PreviousAndNext }; split.Template = new ControlTemplate(typeof(GridSplitter)) { VisualTree = new FrameworkElementFactory(typeof(Border)).Also(f => f.SetValue(Border.BackgroundProperty, Brushes.Transparent)) };
        split.DragCompleted += (_, _) => Store.Set("win95.tree", side.ActualWidth - 10 * G); SetColumn(split, 1); main.Children.Add(split);
        head = s.T0(""); path = s.T0(""); head.VerticalAlignment = path.VerticalAlignment = VerticalAlignment.Center; path.TextTrimming = TextTrimming.CharacterEllipsis;
        var b = new DockPanel(); var strip = Strip(Ui.Row(head, path)); DockPanel.SetDock(strip, Dock.Top); b.Children.Add(strip); b.Children.Add(Host); if (Ground.Any) Host.Background = Ground.Under(Color.FromRgb(0xC0, 0xC0, 0xC0)); SetColumn(b, 2); main.Children.Add(b);
        d.Children.Add(main);
        Children.Add(full ? new Border { Child = d, Background = W95.Face } : new Frame95(Bevel.Window, d) { Padding = new Thickness(2) });
        KeyboardNavigation.SetDirectionalNavigation(tree, KeyboardNavigationMode.Contained);

        shell.PreviewKeyDown += Alt; Unloaded += (_, _) => { shell.PreviewKeyDown -= Alt; quiet?.Stop(); }; Loaded += (_, _) => { shell.PreviewKeyDown -= Alt; shell.PreviewKeyDown += Alt; };
        Lit();
    }

    void Alt(object? sender, KeyEventArgs e)
    {
        if (Shell.Page == null) return; var key = e.Key == Key.System ? e.SystemKey : e.Key; var mods = Keyboard.Modifiers;
        if (mods == ModifierKeys.Control && key == Key.D8 && !Shell.Asking) { Shell.Go("tool:alerts"); e.Handled = true; return; }
        if (key == Key.F4 && mods == ModifierKeys.None && !Shell.Asking) { Computers(); e.Handled = true; return; }
        if (key == Key.F3 && !Shell.Asking) { Search?.FocusBox(); e.Handled = true; return; }
        if (mods != ModifierKeys.Alt || key is < Key.A or > Key.Z) return; var c = (char)('A' + (key - Key.A));
        if (!Shell.Asking && menu.Items.OfType<MenuItem>().FirstOrDefault(m => (char)m.Tag == c) is { } top) { top.Focus(); top.IsSubmenuOpen = true; e.Handled = true; }
        else if (Keys95.Press(c, Shell)) e.Handled = true;
    }

    // MARK: Menus: every command is in one

    MenuItem Item(string marked, Action act, string keys = "", bool on = true, bool ticked = false, string hint = "")
    {
        var m = new MenuItem { Header = on ? s.Keyed(marked) : s.Drained(marked), InputGestureText = keys, IsEnabled = on, IsChecked = ticked, Tag = marked.IndexOf('_') is var i && i >= 0 ? char.ToUpperInvariant(marked[i + 1]) : ' ' }; AutomationProperties.SetName(m, Win95Skin.Plain(marked)); m.Click += (_, _) => act();
        if (hint.Length > 0) Hint(m, hint); return m;
    }
    MenuItem More(string marked, IEnumerable<MenuItem> kids) { var m = Item(marked, () => { }); foreach (var k in kids) m.Items.Add(k); return m; }
    void Hint(FrameworkElement e, string words) { e.MouseEnter += (_, _) => said.Text = words; e.MouseLeave += (_, _) => Status(); }

    void FillMenu()
    {
        void Top(string marked, Func<IEnumerable<object>> items)
        {
            var m = new MenuItem { Header = s.Keyed(marked), Tag = char.ToUpperInvariant(marked[marked.IndexOf('_') + 1]) }; m.SetResourceReference(StyleProperty, "bar95"); AutomationProperties.SetName(m, Win95Skin.Plain(marked)); m.Items.Add(new MenuItem());
            // made when it's opened, so it always says how things are now
            m.SubmenuOpened += (_, e) => { if (e.OriginalSource != m) return; m.Items.Clear(); foreach (var i in items()) m.Items.Add(i); };
            m.PreviewKeyDown += (_, e) =>
            {
                if (!m.IsSubmenuOpen || e.Key is < Key.A or > Key.Z) return; var c = (char)('A' + (e.Key - Key.A)); ItemsControl from = m;
                while (from.Items.OfType<MenuItem>().FirstOrDefault(x => x.IsSubmenuOpen) is { } deeper) from = deeper;
                if (from.Items.OfType<MenuItem>().FirstOrDefault(x => x.Tag is char t && t == c && x.IsEnabled) is not { } hit) return;
                e.Handled = true; if (hit.HasItems) { hit.IsSubmenuOpen = true; return; } m.IsSubmenuOpen = false; Keyboard.ClearFocus(); hit.RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent, hit));
            };
            menu.Items.Add(m);
        }
        FilesPage? F() => Shell.Page is FilesPage { OnPhone: false } f ? f : null; List<Item> Picked() => F()?.PickedItems ?? new(); object Line() => new Separator();
        Top("_File", () =>
        {
            var f = F(); var p = Picked(); var one = p.Count == 1;
            return new object[] { Item("_New Folder", () => f!.NewFolder(f.Active), "Ctrl+Shift+N", f != null), Item("_Open", () => { foreach (var i in p.Take(10)) f!.Open(f.Active, i); }, "Enter", p.Count > 0), Item("_Quick Look", () => QuickLook.Show(Shell, p[0].Path), "Space", one), Line(),
                Item("Move to Recycle _Bin", () => f!.Trash(p.Select(i => i.Path).ToList()), "Del", p.Count > 0), Item("_Can I Delete This?", () => Advisor.Show(Shell, p[0].Path), "", one), Item("P_roperties", () => Props.Show(p[0].Path), "Alt+Enter", one), Line(), Item("C_lose", Shell.Close, "Alt+F4") };
        });
        Top("_Edit", () => new object[] { Item("_Undo", Shell.Undo, "Ctrl+Z", Shell.CanUndo), Line(), Item("Cu_t", () => ApplicationCommands.Cut.Execute(null, null), "Ctrl+X", Text), Item("_Copy", () => ApplicationCommands.Copy.Execute(null, null), "Ctrl+C", Text), Item("_Paste", () => ApplicationCommands.Paste.Execute(null, null), "Ctrl+V", Text), Line(), Item("_Find...", () => Search?.FocusBox(), "Ctrl+K") });
        Top("_View", () =>
        {
            var f = F(); var v = f?.Active.View; void Show(string how) { f!.Show(f.Active, how); Refresh(); }
            var o = new List<object> { Item("Large _Icons", () => Show("icons"), "", f != null, v == "icons"), Item("_Columns", () => Show("columns"), "", f != null, v == "columns"), Item("_Details", () => Show("list"), "", f != null, v == "list"), Line(), Item("_Two Panes", () => { f!.ToggleSplit(); Refresh(); }, "", f != null, f?.Panes.Count > 1), Item("_Preview", () => { f!.TogglePreview(); Refresh(); }, "", f != null, f?.PreviewOn == true), Line() };
            o.Add(More("_Sort By", new[] { ("_Name", "name"), ("_Size", "size"), ("_Type", "kind"), ("_Modified", "date") }.Select(x => Item(x.Item1, () => f!.SortBy(f.Active, x.Item2), "", f != null, f?.Active.Sort == x.Item2)))); o.Add(Item("_Hidden Files", () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); foreach (var p in f!.Panes) p.Load(); }, "", f != null, Store.Bool("files.hidden"))); o.Add(Line());
            o.Add(More("Te_xt Size", new[] { ("_Small", 1.0), ("_Large", 1.2) }.Select(x => Item(x.Item1, () => { Store.Set("theme.textScale", x.Item2); Look.Reload(); }, "", true, (Look.TextScale >= 1.13) == (x.Item2 > 1.1))))); o.Add(Line()); o.Add(Item("_Refresh", () => { if (f != null) f.Active.Load(); else Shell.Page?.RenderKeepingScroll(); }));
            return o;
        });
        Top("_Go", () =>
        {
            string[] marks = { "_Home", "F_iles", "Free Up _Space", "_Apps", "Ha_rdware", "_Tools" }; var o = new List<object> { Item("_Back", Shell.GoBack, "Alt+Left", Shell.CanGoBack), Item("_Forward", Shell.GoForward, "Alt+Right", Shell.CanGoForward), Line() };
            for (var i = 0; i < Nav.All.Length; i++) { var n = Nav.All[i]; o.Add(Item(marks[i], () => Shell.Go(n.Route), $"Ctrl+{i + 1}", true, Nav.IsOn(n.Route, route))); } o.Add(Line());
            if (Nav.Pinned.Count > 0) o.Add(More("_Pinned", Nav.Pinned.Select(n => Item(n.Title, () => Shell.Go(n.Route), "", true, n.Route == route)))); o.Add(Item("A_lerts", () => Shell.Go("tool:alerts"), "Ctrl+8", true, route == "tool:alerts")); return o;
        });
        Top("_Tools", () =>
        {
            var o = new List<object>(); foreach (var (c, mark) in Tools.Categories.Zip(new[] { "_Make room", "_Speed up", "_Files and PDFs", "This _computer" })) o.Add(More(mark, Tools.In(c).Select(t => Item(t.Title, () => Shell.Go(Tools.Route(t)), "", true, Tools.Route(t) == route, t.Blurb + "."))));
            o.Add(Line()); foreach (var (a, mark) in new[] { ("speed", "Speed _Up"), ("volume", "_Volume"), ("sleep", "S_leep") }) o.Add(Item(mark, () => Act(a, menu))); o.Add(Line()); o.Add(Item("_Phone", () => Shell.Go("settings:phone"))); o.Add(Item("S_ettings", () => Shell.Go("settings"), "Ctrl+,")); return o;
        });
        Top("_Help", () => new object[] { Item("_Help Topics", () => Help.Show(Shell), "F1"), Item("Take the _Tour", () => Tour.Start(Shell)), Line(), Item("_About Triage", () => Shell.Go("settings:plan")) });
    }
    static bool Text => Keyboard.FocusedElement is TextBox || ApplicationCommands.Copy.CanExecute(null, null);
    void Act(string id, FrameworkElement by) { var home = new HomePage(Shell); home.Actions.First(a => a.Id == id).Act(by); }

    // MARK: The toolbar

    void Computers() { if (left.Children.Count > 0 && left.Children[0] is FrameworkElement by) Nav.Open(by, Nav.Computers(Shell)); }

    public void Refresh()
    {
        left.Children.Clear(); var wide = ActualWidth == 0 || ActualWidth >= 1000 + 60 * G;
        var pc = new DockPanel(); var arrow = new Frame95(Bevel.Button, new Mark95(W95.Down) { Width = 12, Height = 13 }); DockPanel.SetDock(arrow, Dock.Right); pc.Children.Add(arrow); pc.Children.Add(Ui.H(4, new Glyph95("computer"), s.T0(Vitals.Computer).Also(t => t.VerticalAlignment = VerticalAlignment.Center)).Also(h => h.Margin = new Thickness(4, 0, 0, 0)));
        var combo = new Press(Part.Field, pc, Computers, $"{Vitals.Computer}. This PC, and your phones (F4)") { Width = wide ? 219 : 130, Height = 21 + G, Padding = new Thickness(2), HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; left.Children.Add(combo);
        void Gap() => left.Children.Add(new Border { Width = 8 }); Press Add(Press p, string hint, bool on = true) { p.IsEnabled = on; Hint(p, hint); left.Children.Add(p); return p; }
        Gap(); Add(s.Tool("back", null, Shell.GoBack, "Back (Alt+Left)"), "Goes back to the page before.", Shell.CanGoBack); Add(s.Tool("forward", null, Shell.GoForward, "Forward (Alt+Right)"), "Goes forward again.", Shell.CanGoForward);
        var f = Shell.Page is FilesPage { OnPhone: false } x && Nav.IsFiles(route) ? x : null; if (f != null) Add(s.Tool("up", null, f.Active.Up, "Up One Level (Backspace)"), "Opens the folder around this one.", f.Active.Dir != "::drives");
        Gap(); Add(s.Tool("undo", "Undo", Shell.Undo, "Undo (Ctrl+Z)"), Shell.CanUndo ? "Puts back the last thing you changed." : "There is nothing to undo.", Shell.CanUndo); Gap();
        void Word(string icon, string marked, Action<FrameworkElement> act, string hint) { Press p = null!; p = s.Tool(icon, marked, () => act(p), hint); Add(p, hint); }
        void Jump(string icon, string marked, string to, string hint) => Word(icon, marked, _ => Shell.Go(to), hint);
        if (f != null)
        {
            var p = f.Active; var real = p.Dir != "::drives"; var some = p.Selection.Count > 0;
            Add(s.Tool("newfolder", null, () => f.NewFolder(p), "New Folder (Ctrl+Shift+N)"), "Makes a folder here.", real); Add(s.Tool("delete", null, () => f.Trash(p.Selected), "Move to Recycle Bin (Del)"), some ? "Moves what you picked to the Recycle Bin. You can undo it." : "Pick something first.", some && real); Add(s.Tool("props", null, () => { if (p.Selected.FirstOrDefault() is { } at) Props.Show(at); }, "Properties"), some ? "Shows everything Windows knows about it." : "Pick something first.", some); Gap();
            void View(string icon, string how, string name) => Add(s.Tool(icon, null, () => { f.Show(p, how); Refresh(); }, name, p.View == how), $"Shows the folder as {name.ToLowerInvariant()}."); View("grid", "icons", "Large Icons"); View("vlist", "columns", "Columns"); View("list", "list", "Details"); Gap();
            Add(s.Tool("panes", null, () => { f.ToggleSplit(); Refresh(); }, "Two Panes", f.Panes.Count > 1), "Opens another folder beside this one."); Add(s.Tool("preview", null, () => { f.TogglePreview(); Refresh(); }, "Preview", f.PreviewOn), "Shows the file you pick, and whether you can delete it."); Gap();
            { Press m = null!; m = s.Tool("more", null, () => Nav.Open(m, f.More(p)), "More"); Add(m, "More things to do with this folder."); }
        }
        else if (route == "home") { Word("speedup", "Speed _Up", b => Act("speed", b), "Shows what is slowing the computer."); Word("volume", "Volu_me", b => Act("volume", b), "Louder, softer, or off."); Word("sleep", "Slee_p", b => Act("sleep", b), "Puts the computer to sleep."); }
        else if (route is "heart" or "slow") { Word("speedup", "Speed _Up", b => Act("speed", b), "Shows what is slowing the computer."); Jump("sensors", "Te_mperatures and Fans", "tool:sensors", "How hot it is, and how fast the fans turn."); Jump("hardware", "Hard_ware", "hardware", "What is inside this computer."); }
        else if (route == "clean") Jump("diskmap", "Dis_k Map", "tool:diskmap", "Shows what is biggest on the drive.");
        else if (route == "apps") { Jump("startup", "Startup _Items", "tool:startup", "What opens by itself."); Jump("uninstall", "App _Uninstaller", "tool:uninstaller", "Removes an app and what it leaves behind."); }
        else if (route == "hardware") { Jump("drives", "Drive Hea_lth", "tool:diskhealth", "Whether the drive is all right."); Jump("sensors", "Te_mperatures and Fans", "tool:sensors", "How hot it is, and how fast the fans turn."); }
        else if (route.StartsWith("tool:") && Tools.Find(route[5..]) is { } t && t.Id != "alerts") { var pinned = Tools.Favorites.Contains(t.Id); Word("tools", "All Tools", _ => Shell.Go("utilities"), "Every tool, in four groups."); Word("pin", pinned ? "Unp_in" : "P_in", _ => { Tools.Pin(t.Id, !pinned); Shell.Rebuild(); }, pinned ? "Takes this tool out of Pinned in the tree." : "Keeps this tool under Pinned in the tree."); }
        Fit();
    }

    void Fit()
    {
        var w = ActualWidth; if (w == 0) return; var full = s.Keyed(w >= 1180 + 120 * G ? "Fi_nd a file, or say what you want done:" : "Fi_nd:"); find.Inlines.Clear(); foreach (var i in full.Inlines.ToList()) { full.Inlines.Remove(i); find.Inlines.Add(i); }
        if (Search != null) Search.Width = w < 960 ? 140 : 236; if (left.Children.Count > 0 && left.Children[0] is FrameworkElement c) c.Width = w >= 1000 + 60 * G ? 219 : 130;
    }

    // MARK: The tree

    const int Step = 19;
    void Draw()
    {
        var files = Nav.IsFiles(route); var places = files ? Nav.Places().Where(p => p.Section != "Phones" || true).ToList() : new(); var pinned = Nav.Pinned; double row = 16 + G, room = treeView.ActualHeight > 0 ? treeView.ActualHeight - 6 : 628;
        bool Open(string id, bool usual) => hand.TryGetValue(id, out var h) ? h : usual; var filesOpen = Open("files", files); if (filesOpen && places.Count == 0) places = Nav.Places();
        var groups = Tools.Categories.Select(c => (name: c, tools: Tools.In(c).Where(t => t.Id is not ("clean" or "apps" or "hardware" or "alerts")).ToList())).ToList(); var toolsOpen = Open("tools", true); var pinnedOpen = Open("pinned", true);
        // fold just enough of the tool groups, from the bottom, that Pinned, Alerts, and Settings stay in view; all four when Files is open
        var on = route.StartsWith("tool:") ? route : ""; var has = on != "" && !pinned.Any(p => p.Route == on) ? groups.FirstOrDefault(g => g.tools.Any(t => Tools.Route(t) == on)).name : null; var show = Nav.Main; double need = 1 + show.Count + (filesOpen ? places.Count : 0) + (toolsOpen ? 4 : 0) + (pinned.Count > 0 ? 1 + (pinnedOpen ? pinned.Count : 0) : 0) + 2; var folded = new HashSet<string>(); var fits = need + (toolsOpen ? groups.Sum(g => g.tools.Count) : 0);
        if (filesOpen && fits * row > room) folded.UnionWith(groups.Select(g => g.name).Where(n => !hand.ContainsKey(n)));
        // the smallest that is enough by itself, else from the bottom
        else while (fits * row > room) { var left = groups.Where(g => !folded.Contains(g.name) && g.name != has && !hand.ContainsKey(g.name)).ToList(); if (left.Count == 0) break; var over = Math.Ceiling(fits - room / row); var g = left.Where(x => x.tools.Count >= over).OrderBy(x => x.tools.Count).FirstOrDefault(); if (g.name == null) g = left[^1]; folded.Add(g.name); fits -= g.tools.Count; }
        if (has != null) folded.Remove(has);
        var key = $"{route}|{filesOpen}{toolsOpen}{pinnedOpen}|{string.Join(",", folded)}|{string.Join(",", show.Select(i => i.Id))}|{string.Join(",", pinned.Select(i => i.Id))}|{string.Join(",", places.Select(p => p.Name))}|{Needs.Count}|{string.Join(",", hand.Select(h => h.Key + h.Value))}"; if (key == drawn) return; drawn = key;

        var had = tree.IsKeyboardFocusWithin; tree.Children.Clear();
        Press Node(string icon, string name, Action act, bool[] lines, bool last, bool? open, string? id, bool lit, string? sayAs = null)
        {
            var words = new Name95(false) { Child = Ui.Lbl(name), On = lit, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(2, 0, 0, 0) }; void Flip() { hand[id!] = !(open == true); drawn = ""; Draw(); }
            var d = new DockPanel(); if (lines.Length > 0 || id != null || icon != "computer") { var t = new Twig95(lines, last, open, row, Flip); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t); }
            var g = new Glyph95(icon); DockPanel.SetDock(g, Dock.Left); d.Children.Add(g); d.Children.Add(words);
            var p = new Press(Part.NavChild, d, act, sayAs ?? name) { Height = row, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Cursor = Cursors.Arrow, On = lit, Kind = System.Windows.Automation.Peers.AutomationControlType.TreeItem };
            p.Changed += st => words.On = p.On || st.Focus; if (id != null) { p.MouseDoubleClick += (_, _) => Flip(); p.KeyDown += (_, e) => { if (e.Key == Key.Right && open == false || e.Key == Key.Left && open == true) { Flip(); e.Handled = true; } }; }
            tree.Children.Add(p); return p;
        }
        bool[] top = Array.Empty<bool>(), one = { true };
        Node("computer", Vitals.Computer, Computers, top, false, null, null, false, $"{Vitals.Computer}. This PC, and your phones");
        foreach (var i in show)
        {
            var lit = i.Id switch { "tools" => route == "utilities", "files" => files && places.All(p => !Same(p.Route)), _ => Nav.IsOn(i.Route, route) && !(on != "") };
            if (i.Id == "files") { Node("folder", i.Title, () => Shell.Go(i.Route), top, false, filesOpen, "files", lit); if (filesOpen) for (var k = 0; k < places.Count; k++) { var p = places[k]; var n = Node(Picture(p), p.Name, () => Shell.Go(p.Route), one, k == places.Count - 1, null, null, Same(p.Route)); if (p.Note.Length > 0) n.ToolTip = p.Note; FilesPage.Wire(n, p, Shell); } }
            else if (i.Id == "tools")
            {
                Node("tools", i.Title, () => Shell.Go(i.Route), top, false, toolsOpen, "tools", lit); if (!toolsOpen) continue;
                for (var k = 0; k < groups.Count; k++)
                {
                    var g = groups[k]; var end = k == groups.Count - 1; var open = hand.TryGetValue(g.name, out var h) ? h || !folded.Contains(g.name) && on != "" && g.tools.Any(t => Tools.Route(t) == on) : !folded.Contains(g.name);
                    Node("folder", g.name, () => { hand[g.name] = !open; drawn = ""; Draw(); }, one, end, open, g.name, false); if (!open) continue;
                    for (var j = 0; j < g.tools.Count; j++) { var t = g.tools[j]; var r = Tools.Route(t); var n = Node(Kit.Name(t.Symbol) ?? t.Symbol, t.Title, () => Shell.Go(r), new[] { true, !end }, j == g.tools.Count - 1, null, null, r == on && !pinned.Any(p => p.Route == on)); n.ToolTip = t.Blurb; n.ContextMenu = PinMenu(t.Id); Hint(n, t.Blurb + "."); }
                }
            }
            else Node(i.Icon, i.Title, () => Shell.Go(i.Route), top, false, null, null, lit);
        }
        if (pinned.Count > 0) { Node("pin", "Pinned", () => { hand["pinned"] = !pinnedOpen; drawn = ""; Draw(); }, top, false, pinnedOpen, "pinned", false); if (pinnedOpen) for (var k = 0; k < pinned.Count; k++) { var p = pinned[k]; Node(Kit.Name(p.Icon) ?? p.Icon, p.Title, () => Shell.Go(p.Route), one, k == pinned.Count - 1, null, null, p.Route == route).ContextMenu = PinMenu(p.Id); } }
        Node("alerts", Needs.Count > 0 ? $"Alerts ({Needs.Count})" : "Alerts", () => Shell.Go("tool:alerts"), top, false, null, null, route == "tool:alerts", Needs.Count > 0 ? $"Alerts, {Needs.Count} waiting" : null);
        Node("settings", "Settings", () => Shell.Go("settings"), top, true, null, null, route.StartsWith("settings"));
        var picked = tree.Children.OfType<Press>().FirstOrDefault(p => p.On); if (picked != null) Dispatcher.BeginInvoke(DispatcherPriority.Loaded, () => picked.BringIntoView()); if (had) picked?.Focus();
    }
    bool Same(string r) => string.Equals(r.TrimEnd('\\'), route.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
    static string Picture(PlaceItem p) => p.Name switch { "Desktop" => "computer", "Downloads" => "download", _ => Kit.Name(p.Icon) is "computer" or "storage" or "network" or "trash" or "phone" ? Kit.Name(p.Icon)! : "folder" };
    ContextMenu PinMenu(string id) { var on = Tools.Favorites.Contains(id); return new ContextMenu { Items = { Shell.Menu("Open", () => Shell.Go("tool:" + id)), Shell.Menu(on ? "Unpin" : "Pin", () => { Tools.Pin(id, !on); Shell.Rebuild(); }) } }; }

    // MARK: What changes

    public override void Moved(string r)
    {
        route = r; if (!Nav.IsFiles(r)) hand.Remove("files"); Draw(); Refresh(); Titles(); words = -1; Status(); Beat();
    }
    void Titles()
    {
        var name = Nav.TitleOf(route); title.Text = route == "home" ? $"{Vitals.Computer} - Triage" : $"{name} - Triage"; path.Text = "";
        if (Shell.Page is FilesPage { OnPhone: false } f && Nav.IsFiles(route)) { var dir = f.Active.Dir; name = dir == "::drives" ? "This PC" : Demo.On ? System.IO.Path.GetFileName(dir) : Folders.Name(dir); title.Text = $"{name} - Triage"; head.Text = $"Contents of {name}"; path.Text = dir == "::drives" ? "" : dir; } else head.Text = name;
    }
    /// The status bar: a message for a few seconds, else what there is to say about this page.
    public void Status()
    {
        said.Text = message ?? route switch
        {
            "home" => Needs.Count == 0 ? "Everything is all right." : $"{Needs.Sentence} Click {Needs.Now[0].Button} to see it and answer.", "heart" => "Read every 1.5 seconds",
            "clean" when Shell.Page is CleanPage c => c.AllMeasured ? $"{c.PickedTargets.Count} of {c.Groups.Count} groups ticked, {Fmt.Gb(c.PickedBytes)} of {Fmt.Gb(c.Total)}" : "Looking for things that could go.", "apps" => "Quitting asks an app to save first.", "utilities" => "Click a tool to open it. Right-click it to pin it.",
            _ when Shell.Page is FilesPage f && !f.OnPhone => FilesPage.Status(f.Active), _ when route.StartsWith("settings") => "Changes are kept as you make them.", _ => Tools.Find(route.StartsWith("tool:") ? route[5..] : "")?.Blurb.TrimEnd('.', '?') is { } b ? b + (Tools.Find(route[5..])!.Blurb.EndsWith('?') ? "?" : ".") : "Ready",
        };
    }
    public override bool Message(string text, string? action, Action? act)
    {
        message = text + (action != null ? " Click Undo to put it back." : ""); Refresh(); Status(); AutomationProperties.SetName(said, message); AutomationProperties.SetLiveSetting(said, AutomationLiveSetting.Polite);
        quiet?.Stop(); quiet = new DispatcherTimer { Interval = TimeSpan.FromSeconds(action != null ? 12 : 7) }; quiet.Tick += (_, _) => { quiet!.Stop(); message = null; Status(); }; quiet.Start(); return true;
    }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); if (b != words) { words = b; var t = s.Rich($"**{b:0} bpm**  {Vitals.Word}"); bpm.Inlines.Clear(); foreach (var i in t.Inlines.ToList()) { t.Inlines.Remove(i); bpm.Inlines.Add(i); } AutomationProperties.SetName(beat, $"Pulse, {b:0} beats a minute, {Vitals.Word.ToLowerInvariant()}"); }
        var root = Demo.On ? "C:" : System.IO.Path.GetPathRoot(Places.Home)?.TrimEnd('\\') ?? "C:"; drive.Text = $"Drive ({root}): {Fmt.Gb(Vitals.Snap.DiskFree)} free"; if (Needs.Count != alerts) { alerts = Needs.Count; Draw(); Status(); }
    }
    public override void Active(bool on) { active = on; Lit(); }
    /// A question is in front: this window's title goes gray.
    public void Behind(bool on) { behind = on; Lit(); }
    void Lit() => Win95Skin.Dim(bar, (active || Demo.On) && !behind);
}

/// The dotted lines and the little box in front of a name in the tree.
sealed class Twig95 : FrameworkElement
{
    readonly bool[] lines; readonly bool last; readonly bool? open; readonly double row;
    public Twig95(bool[] lines, bool last, bool? open, double row, Action flip)
    {
        this.lines = lines; this.last = last; this.open = open; this.row = row; Width = lines.Length * 19 + 19; Height = row; SnapsToDevicePixels = true;
        if (open != null) MouseLeftButtonDown += (_, e) => { if (e.GetPosition(this).X < Width - 19) return; e.Handled = true; flip(); };
    }
    protected override void OnRender(DrawingContext dc)
    {
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(RenderSize)); if (Skin.Current is not Win95Skin s) return;
        var p = new Px(dc, s.At); var o = s.One; var dots = Px.Check(W95.Mid, Colors.Transparent, s.At); double Even(double v) => Math.Round(v / (2 * o)) * 2 * o; var mid = Even(row / 2);
        for (var i = 0; i < lines.Length; i++) if (lines[i]) p.Fill(dots, Even(i * 19 + 8), 0, o, row);
        var x = Even(lines.Length * 19 + 8); p.Fill(dots, x, 0, o, last ? mid + o : row); p.Fill(dots, x, mid, Even(11), o); if (open is not { } on) return;
        var n = Math.Round(9 / o); if (n % 2 == 0) n++; var side = n * o; var half = (n - 1) / 2 * o; double l = x - half, t = mid - half;
        p.Fill(W95.Shadow, l, t, side, side); p.Fill(W95.Hi, l + o, t + o, side - 2 * o, side - 2 * o); p.Fill(W95.Dark, l + 2 * o, mid, side - 4 * o, o); if (!on) p.Fill(W95.Dark, x, t + 2 * o, o, side - 4 * o);
    }
}
