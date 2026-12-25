using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

public sealed partial class MacSkin
{
    public override ShellView MakeShell(Shell shell) => new MacShell(shell);

    /// Scroll bars with arrows, a box that never changes size, and a track that's gray only when there's more to see.
    public override string? ScrollBars
    {
        get
        {
            string Arrow(string where, string line, string command, string turn) => $@"<RepeatButton DockPanel.Dock='{where}' Height='16' Command='ScrollBar.{command}' Focusable='False' Interval='40'><RepeatButton.Template><ControlTemplate TargetType='RepeatButton'><Border BorderBrush='Black' BorderThickness='{line}'><t:Dot x:Name='a' Kind='up' Turn='{turn}'/></Border>
  <ControlTemplate.Triggers><Trigger Property='IsPressed' Value='True'><Setter TargetName='a' Property='Down' Value='True'/></Trigger><Trigger Property='t:MacWin.Front' Value='False'><Setter TargetName='a' Property='Visibility' Value='Hidden'/></Trigger></ControlTemplate.Triggers></ControlTemplate></RepeatButton.Template></RepeatButton>";
            string Page(string side, string command) => $"<Track.{side}RepeatButton><RepeatButton Command='ScrollBar.{command}' Opacity='0' Focusable='False'/></Track.{side}RepeatButton>";
            string Thumb(string size, string line) => $"<Track.Thumb><Thumb {size}><Thumb.Template><ControlTemplate TargetType='Thumb'><Border Background='White' BorderBrush='Black' BorderThickness='{line}'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>";
            const string quiet = "<ControlTemplate.Triggers><Trigger Property='IsEnabled' Value='False'><Setter TargetName='PART_Track' Property='Visibility' Value='Hidden'/><Setter TargetName='bg' Property='Visibility' Value='Hidden'/></Trigger><Trigger Property='t:MacWin.Front' Value='False'><Setter TargetName='PART_Track' Property='Visibility' Value='Hidden'/><Setter TargetName='bg' Property='Visibility' Value='Hidden'/></Trigger></ControlTemplate.Triggers>";
            return $@"<Style TargetType='ScrollBar'>
  <Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Width' Value='15'/><Setter Property='MinWidth' Value='15'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Border Background='White' BorderBrush='Black' BorderThickness='1,0,0,0'><DockPanel>
    {Arrow("Top", "0,0,0,1", "LineUpCommand", "False")}{Arrow("Bottom", "0,1,0,0", "LineDownCommand", "True")}
    <Grid><t:Pat x:Name='bg' Kind='light'/><Track x:Name='PART_Track' IsDirectionReversed='True' ViewportSize='NaN'>{Page("Decrease", "PageUpCommand")}{Page("Increase", "PageDownCommand")}{Thumb("Height='16'", "0,1,0,1")}</Track></Grid>
  </DockPanel></Border>{quiet}</ControlTemplate></Setter.Value></Setter>
  <Style.Triggers><Trigger Property='Orientation' Value='Horizontal'><Setter Property='Width' Value='Auto'/><Setter Property='MinWidth' Value='0'/><Setter Property='Height' Value='15'/><Setter Property='MinHeight' Value='15'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Border Background='White' BorderBrush='Black' BorderThickness='0,1,0,0'><Grid><t:Pat x:Name='bg' Kind='light'/><Track x:Name='PART_Track' ViewportSize='NaN'>{Page("Decrease", "PageLeftCommand")}{Page("Increase", "PageRightCommand")}{Thumb("Width='16'", "1,0,1,0")}</Track></Grid></Border>{quiet}</ControlTemplate></Setter.Value></Setter>
  </Trigger></Style.Triggers>
</Style>";
        }
    }
    public override string HintLook => "FontFamily='{DynamicResource skin.small}' FontSize='" + (Big ? 16 : 12) + "' FontStyle='Italic'";

    /// The menu bar. A title is black while it's open, and sliding along the bar opens the next one.
    public override string MoreStyles => @"
<Style x:Key='mac.menu' TargetType='Menu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{x:Null}'/><Setter Property='FontFamily' Value='{DynamicResource skin.font}'/><Setter Property='FontSize' Value='16'/><Setter Property='Foreground' Value='Black'/>
  <Setter Property='ItemsPanel'><Setter.Value><ItemsPanelTemplate><StackPanel Orientation='Horizontal'/></ItemsPanelTemplate></Setter.Value></Setter>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Menu'><ItemsPresenter/></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='mac.top' TargetType='MenuItem'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{x:Null}'/><Setter Property='FontWeight' Value='Bold'/><Setter Property='Foreground' Value='Black'/>
  <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'>
    <Grid Height='19'><Border x:Name='face' Background='White'/><ContentPresenter x:Name='words' ContentSource='Header' Margin='8,1,8,0' VerticalAlignment='Center' RecognizesAccessKey='False'/>
      <Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='Bottom' VerticalOffset='0' IsOpen='{Binding IsSubmenuOpen, RelativeSource={RelativeSource TemplatedParent}}' Focusable='False' PopupAnimation='None'>
        <t:Box Part='Menu' x:Name='shell'><ScrollViewer CanContentScroll='False' VerticalScrollBarVisibility='Auto' MaxHeight='900' Margin='1,2,2,2'><ItemsPresenter Grid.IsSharedSizeScope='True' KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box></Popup></Grid>
    <ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Background' Value='Black'/><Setter Property='Foreground' Value='White'/></Trigger><Trigger Property='IsSubmenuOpen' Value='True'><Setter TargetName='face' Property='Background' Value='Black'/><Setter Property='Foreground' Value='White'/></Trigger></ControlTemplate.Triggers>
  </ControlTemplate></Setter.Value></Setter></Style>";
}

/// One screen in a window: the menu bar with every command in it, the desktop with an icon for every place, and the page's own windows.
public sealed class MacShell : ShellView
{
    readonly StackPanel right = new() { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right }; readonly Grid screen = new();
    readonly IconColumn icons = new(); readonly List<(string id, Press icon)> places = new();
    readonly TextBlock bpm = Ui.T("", 13, FontWeights.Bold), clock = Ui.T("", 13, FontWeights.Bold); readonly Border pulse, count = new() { VerticalAlignment = VerticalAlignment.Center };
    readonly Border find; readonly SearchBox finder; readonly Press bell; readonly List<MenuItem> titles = new();
    string route = "home"; double said = -1; int alerts = -1; DispatcherTimer? quiet;

    public MacShell(Shell shell) : base(shell)
    {
        SnapsToDevicePixels = true; UseLayoutRounding = true; Background = Ink.Medium;
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor); RenderOptions.SetEdgeMode(this, EdgeMode.Aliased);
        Children.Add(icons); Children.Add(Host); Host.Margin = new Thickness(8, 27, 102, 11);

        var bar = new Grid { Height = 20, VerticalAlignment = VerticalAlignment.Top, Background = Brushes.White }; Caption.Drag(bar, shell);
        var menu = new Menu { IsMainMenu = true, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(2, 0, 0, 0) }; menu.SetResourceReference(StyleProperty, "mac.menu"); Fill(menu);
        right.VerticalAlignment = VerticalAlignment.Top; right.Margin = new Thickness(0, 0, 8, 0);
        pulse = new Border { Width = 64, Height = 18, Child = Ui.Pulse(PulseSize.Tiny).Also(p => { p.Width = 64; p.Height = 18; }), VerticalAlignment = VerticalAlignment.Center };
        bpm.VerticalAlignment = clock.VerticalAlignment = VerticalAlignment.Center;
        void Put(object e, Action act, string name, double l, double r) => right.Children.Add(new Press(Part.Nav, e, act, name) { Height = 19, Padding = new Thickness(l, 0, r, 0), HorizontalContentAlignment = HorizontalAlignment.Center, Cursor = Cursors.Arrow, ToolTip = name });
        var beat = new StackPanel { Orientation = Orientation.Horizontal, Children = { pulse, bpm } }; bpm.Margin = new Thickness(8, 1, 0, 0); bpm.ClearValue(TextBlock.ForegroundProperty);
        Put(beat, () => shell.Go("heart"), "Open Heart", 8, 8);
        clock.Margin = new Thickness(8, 1, 8, 0); right.Children.Add(clock);
        Put(new StackPanel { Orientation = Orientation.Horizontal, Children = { new KitIcon("alerts", 16), count } }, () => shell.Go("tool:alerts"), "Alerts", 6, 4); bell = (Press)right.Children[^1];
        Put(new KitIcon("search", 16), () => { if (Search == finder) finder.FocusBox(); else Search?.FocusBox(); }, "Find (Ctrl+K)", 8, 8);
        Put(new KitIcon("help", 16), () => Help.Show(shell), "Help (F1)", 8, 8);
        Press window = null!; window = new Press(Part.Nav, new WindowSign(), () => Nav.Open(window, WindowMenu()), "This window: hide, fill the screen, or close") { Height = 19, Padding = new Thickness(6, 0, 6, 0), Cursor = Cursors.Arrow, ToolTip = "This window: hide, fill the screen, or close" };
        right.Children.Add(window);
        bar.Children.Add(menu); bar.Children.Add(right); bar.Children.Add(new Pat("black") { Height = 1, VerticalAlignment = VerticalAlignment.Bottom });
        bar.SizeChanged += (_, e) => { clock.Visibility = e.NewSize.Width < 760 ? Visibility.Collapsed : Visibility.Visible; };

        // Find, from any page: a small window under the magnifier. It's always there, just not seen, so Ctrl+K can reach it.
        finder = Finder(shell); var w = new MacWin("Find", new Border { Padding = new Thickness(10, 10, 10, 12), Child = Ui.V(5, finder, Ui.T("Find a file, or say what you want done", 11)) }, palette: true);
        find = new Border { Width = 344, Height = 80, Child = w, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 24, 40, 0), Opacity = 0, IsHitTestVisible = false }; Panel.SetZIndex(find, 40);
        w.Close = () => Keyboard.ClearFocus();
        find.IsKeyboardFocusWithinChanged += (_, e) => { var on = (bool)e.NewValue; find.Opacity = on ? 1 : 0; find.IsHitTestVisible = on; };
        Search = finder;
        Children.Add(find); Children.Add(bar); Panel.SetZIndex(bar, 30); Children.Add(new Corners { Margin = new Thickness(0) }.Also(c => Panel.SetZIndex(c, 60)));

        foreach (var i in Nav.Main) Add(i, false); foreach (var i in Nav.Pinned) Add(i, true); Add(Nav.Settings, false);
        var bin = MacSkin.Picture("trash", "Recycle Bin", () => shell.Go("place:::trash")); FilesPage.Wire(bin, new PlaceItem("Recycle Bin", "place:::trash", "trash", "", "Network", false), shell); icons.Children.Add(bin);
        SizeChanged += (_, _) => Host.Margin = new Thickness(8, 27, icons.Across(ActualHeight) * 88 + (icons.Across(ActualHeight) == 1 ? 14 : 12), 11);
        Loaded += (_, _) => { shell.PreviewTextInput += Typed; }; Unloaded += (_, _) => { shell.PreviewTextInput -= Typed; quiet?.Stop(); };
    }

    public static SearchBox Finder(Shell shell)
    {
        var s = new SearchBox(shell, "", keys: false); if (s.Children[0] is TextBox t) { Aid.SetSign(t, ""); Aid.SetHint(t, ""); AutomationProperties.SetName(t, "Find a file, or say what you want done"); }
        return s;
    }
    /// Start typing on the desktop and it's a search.
    void Typed(object s, TextCompositionEventArgs e)
    {
        if (Shell.Asking || e.Text.Length != 1 || char.IsControl(e.Text[0]) || e.Text == " " || Keyboard.FocusedElement is TextBox or PasswordBox or ComboBox or ComboBoxItem or MenuItem || Nav.IsFiles(route) || route.StartsWith("tool:") || Search is not { } box || box.Children[0] is not TextBox t) return;
        box.FocusBox(); t.Text = e.Text; t.CaretIndex = 1; e.Handled = true;
    }

    void Add(NavItem i, bool alias)
    {
        var p = MacSkin.Picture(i.Icon, i.Title, () => { Host.Visibility = Visibility.Visible; Shell.Go(i.Route); Mark(); }, alias);
        if (alias && Tools.Find(i.Id) != null) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Put This Alias Away", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } };
        places.Add((i.Id is "home" or "heart" or "files" or "apps" or "hardware" or "settings" ? i.Id : i.Route, p)); icons.Children.Add(p);
    }
    void Mark() { foreach (var (id, p) in places) p.On = Host.Visibility == Visibility.Visible && Nav.IsOn(id, route); }
    /// The close box: only the desktop is left, and its icons bring everything back.
    public void PutAway() { Host.Visibility = Visibility.Hidden; Mark(); }

    public override void Moved(string r)
    {
        route = r; Host.Visibility = Visibility.Visible; if (r != "home") Search = finder;
        Mark(); Beat();
    }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); clock.Text = Vitals.Now.ToString("t");
        if (b != said)
        {
            said = b; bpm.Text = $"{b:0} bpm"; pulse.Background = BpmWord.Level(b) == 2 ? Brushes.Black : null;
            AutomationProperties.SetName((UIElement)right.Children[0], $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}");
        }
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? Skin.Badge(alerts).Also(x => x.Margin = new Thickness(2, 1, 0, 0)) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }

    /// What just happened, at the foot of the window in front, with its Undo.
    public override bool Message(string text, string? action, Action? act)
    {
        if (Ui.Find<Posts>(Host) is not { } p || Host.Visibility != Visibility.Visible) return false;
        var w = p.MainWindow; quiet?.Stop();
        void Done() { quiet?.Stop(); w.Strip = null; }
        var row = new DockPanel { Height = 43, Margin = new Thickness(18, 0, 16, 0) };
        var b = action != null ? Ui.Btn(action, () => { Done(); act?.Invoke(); }) : Ui.Btn("OK", Done); DockPanel.SetDock(b, Dock.Right); row.Children.Add(b); row.Children.Add(Ui.T(text, 13).Also(t => t.VerticalAlignment = VerticalAlignment.Center));
        w.Strip = new StackPanel { Children = { new Pat("black") { Height = 1 }, row } }; AutomationProperties.SetLiveSetting(row, AutomationLiveSetting.Polite);
        quiet = new DispatcherTimer { Interval = TimeSpan.FromSeconds(action != null ? 60 : 8) }; quiet.Tick += (_, _) => { if (!row.IsMouseOver) Done(); }; quiet.Start();
        return true;
    }

    // MARK: The menus. Every command there is.

    void Fill(Menu m)
    {
        MenuItem Top(object head, string name, Action<ItemCollection> fill)
        {
            var i = new MenuItem { Header = head }; i.SetResourceReference(StyleProperty, "mac.top"); AutomationProperties.SetName(i, name);
            // filled when it's opened, so what's checked and what can be undone is always right
            i.Items.Add(new Separator()); i.SubmenuOpened += (_, e) => { if (e.OriginalSource != i) return; i.Items.Clear(); fill(i.Items); }; m.Items.Add(i); titles.Add(i); return i;
        }
        MenuItem Do(string t, Action a, string keys = "", bool on = true) => Shell.Menu(t, a, keys).Also(i => i.IsEnabled = on);
        MenuItem Check(string t, bool on, Action a, string keys = "") => Do(t, a, keys).Also(i => { i.IsCheckable = true; i.IsChecked = on; });
        MenuItem Group(string t) => new() { Header = Ui.T(t, 11, FontWeights.Bold).Also(x => x.Margin = new Thickness(-12, 0, 0, 0)), IsEnabled = false };
        MenuItem Page(string t, string r, string keys = "") => Do(t, () => Shell.Go(r), keys);
        FilesPage? files() => Shell.Page is FilesPage { OnPhone: false } f && Nav.IsFiles(route) ? f : null;

        Top(new KitIcon("appmark", 16), "Triage", o => { o.Add(Page("About Triage…", "settings:advanced")); o.Add(Page("Plan…", "settings:plan")); o.Add(Page("Check for a New Version…", "settings:updates")); o.Add(new Separator()); o.Add(Do("Help", () => Help.Show(Shell), "F1")); });
        Top("File", "File", o =>
        {
            var f = files(); var picked = f?.PickedItems ?? new();
            if (f != null)
            {
                o.Add(Do("New Folder", () => f.NewFolder(f.Active), "Ctrl+Shift+N", f.Active.Dir != "::drives")); o.Add(Do("Open", () => f.Open(f.Active, picked[0]), "Enter", picked.Count == 1)); o.Add(Do("Get Info", () => { if (!f.PreviewOn) f.TogglePreview(); }, "", !f.PreviewOn));
                o.Add(Do("Can I Delete This?", () => Advisor.Show(Shell, picked[0].Path), "", picked.Count == 1)); o.Add(Do("Move to Recycle Bin", () => f.Trash(picked.Select(i => i.Path).ToList()), "Delete", picked.Count > 0)); o.Add(new Separator());
            }
            var go = Do("Open Folder", () => { }); foreach (var p in Nav.Places()) go.Items.Add(Page(p.Name, p.Route)); o.Add(go);
            o.Add(Do("Find…", () => Search?.FocusBox(), "Ctrl+K")); o.Add(new Separator());
            o.Add(Do("Close", PutAway)); o.Add(Do("Quit Triage", TriageApplication.Current.Quit));
        });
        Top("Edit", "Edit", o =>
        {
            o.Add(Do(Shell.CanUndo ? "Undo" : "Can't Undo", Shell.Undo, "Ctrl+Z", Shell.CanUndo)); o.Add(new Separator());
            foreach (var c in new[] { ApplicationCommands.Cut, ApplicationCommands.Copy, ApplicationCommands.Paste, ApplicationCommands.SelectAll }) o.Add(new MenuItem { Command = c, Header = c == ApplicationCommands.SelectAll ? "Select All" : c.Name, InputGestureText = "Ctrl+" + (c == ApplicationCommands.Cut ? "X" : c == ApplicationCommands.Copy ? "C" : c == ApplicationCommands.Paste ? "V" : "A") });
            o.Add(new Separator()); o.Add(Page("Show Clipboard", "tool:clipboard")); o.Add(Page("Settings…", "settings", "Ctrl+,"));
        });
        Top("View", "View", o =>
        {
            if (files() is { } f)
            {
                var p = f.Active; o.Add(Check("as List", p.View == "list", () => f.Show(p, "list"))); o.Add(Check("as Icons", p.View == "icons", () => f.Show(p, "icons"))); o.Add(Check("as Columns", p.View == "columns", () => f.Show(p, "columns"))); o.Add(Check("Two Folders", f.Panes.Count > 1, f.ToggleSplit)); o.Add(new Separator());
                foreach (var (k, t) in new[] { ("name", "by Name"), ("size", "by Size"), ("kind", "by Kind"), ("date", "by Date") }) o.Add(Check(t, p.Sort == k, () => f.SortBy(p, k)));
                o.Add(new Separator()); o.Add(Check("Show Hidden Files", Store.Bool("files.hidden"), () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); foreach (var x in f.Panes) x.Load(); })); o.Add(new Separator());
            }
            void Text(double by) { Store.Set("theme.textScale", Math.Round(Math.Clamp(Look.TextScale + by, 0.85, 1.3), 2)); Look.Reload(); }
            o.Add(Do("Larger Text", () => Text(0.15), "", Look.TextScale < 1.3)); o.Add(Do("Smaller Text", () => Text(-0.15), "", Look.TextScale > 0.85));
        });
        Top("Special", "Special", o =>
        {
            o.Add(Do("Speed Up", () => { Store.Set("apps.sort", "cpu"); Shell.Go("apps"); })); o.Add(Page("Free Up Space…", "clean")); o.Add(Page("Volume…", "tool:sound")); o.Add(Do("Sleep", Platform.SleepPC)); o.Add(new Separator());
            o.Add(Check("Keep Awake for Your Phone", Store.Bool("remote.keepAwake"), () => Triage.Remote.RemoteServer.Shared.SetKeepAwake(!Store.Bool("remote.keepAwake"), "This PC"))); o.Add(Page("Phone Access…", "settings:phone")); o.Add(new Separator());
            o.Add(Do("Grab Text from the Screen", TextGrab.Start, "Ctrl+Shift+2")); o.Add(Page("Open the Recycle Bin", "place:::trash"));
        });
        Top("Tools", "Tools", o =>
        {
            foreach (var c in Tools.Categories)
            {
                o.Add(Group(c));
                foreach (var t in Tools.In(c)) o.Add(Page(t.Title + (t.Id is "clean" or "uninstaller" or "browsers" or "tidy" or "converter" or "rename" ? "…" : ""), Tools.Route(t), t.Id switch { "clean" => "Ctrl+4", "apps" => "Ctrl+5", "hardware" => "Ctrl+6", _ => "" }));
                o.Add(new Separator());
            }
            o.Add(Page("All Tools", "utilities", "Ctrl+7"));
        });
        Top("Windows", "Windows", o =>
        {
            foreach (var (i, n) in Nav.All.Select((i, n) => (i, n))) o.Add(Check(i.Title, Nav.IsOn(i.Route, route), () => Shell.Go(i.Route), $"Ctrl+{n + 1}"));
            o.Add(Page("Alerts", "tool:alerts")); o.Add(Do("Vitals", TrayPanel.Toggle)); o.Add(new Separator());
            o.Add(Do("Back", Shell.GoBack, "Alt+Left", Shell.CanGoBack)); o.Add(Do("Forward", Shell.GoForward, "Alt+Right", Shell.CanGoForward)); o.Add(Do("Clean Up Windows", () => MacWin.CleanUp(Host), "", MacWin.AnyMoved)); o.Add(new Separator());
            var c = Nav.Computers(Shell); foreach (var x in c.Items.Cast<object>().ToList()) { c.Items.Remove(x); o.Add(x); }
        });
    }
    /// For the build's pictures: a menu's items, as they'd be when it's open.
    public ItemsControl? Open(string title) { var i = titles.FirstOrDefault(t => Equals(t.Header, title)); if (i != null) i.IsSubmenuOpen = true; return i; }

    ContextMenu WindowMenu()
    {
        var m = new ContextMenu();
        m.Items.Add(Shell.Menu("Hide Triage", () => Caption.Run(Shell, Caption.Do.Minimize))); m.Items.Add(Shell.Menu(Shell.WindowState == WindowState.Maximized ? "Put It Back to Size" : "Fill the Screen", () => Caption.Run(Shell, Caption.Do.Maximize))); m.Items.Add(new Separator()); m.Items.Add(Shell.Menu("Close Triage", () => Caption.Run(Shell, Caption.Do.Close), "Alt+F4"));
        return m;
    }

    /// The menu bar's last sign: a small window.
    sealed class WindowSign : FrameworkElement
    {
        public WindowSign() { Width = 16; Height = 16; SnapsToDevicePixels = true; }
        protected override void OnRender(DrawingContext dc)
        {
            var ink = TextElement.GetForeground(this) is SolidColorBrush { Color.R: > 200 } ? Brushes.White : Brushes.Black;
            Ink.Box(dc, 1, 3, 14, 1, ink); Ink.Box(dc, 1, 14, 14, 1, ink); Ink.Box(dc, 1, 3, 1, 12, ink); Ink.Box(dc, 14, 3, 1, 12, ink); Ink.Box(dc, 1, 6, 14, 1, ink); Ink.Box(dc, 3, 4, 1, 2, ink);
        }
        protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e) { base.OnPropertyChanged(e); if (e.Property == TextElement.ForegroundProperty) InvalidateVisual(); }
    }
    /// The screen's rounded corners, as on the glass of the first ones.
    sealed class Corners : FrameworkElement
    {
        public Corners() { IsHitTestVisible = false; SnapsToDevicePixels = true; }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight; Ink.Art(dc, "corner", 0, 0); Ink.Art(dc, "corner", w - 6, 0, flip: true); Ink.Art(dc, "corner", 0, h - 6, turn: true); Ink.Art(dc, "corner", w - 6, h - 6, turn: true, flip: true);
        }
    }

    /// The desktop's icons down the right side, in one column or, when the window is short, in two.
    sealed class IconColumn : Panel
    {
        const double top = 27; static double Tall => Look.TextScale >= 1.15 ? 54 : 50;
        public int Across(double h) => (h - top - 2) / Math.Max(1, Children.Count) >= Tall ? 1 : 2;
        protected override Size MeasureOverride(Size a) { foreach (UIElement c in Children) c.Measure(new Size(88, 64)); return new Size(0, 0); }
        protected override Size ArrangeOverride(Size f)
        {
            int n = Children.Count, across = Across(f.Height), rows = across == 1 ? n : (n + 1) / 2; var step = Math.Clamp(Math.Floor((f.Height - top - 2) / Math.Max(1, rows)), 44, across == 1 ? 64 : 80);
            for (var i = 0; i < n; i++) { int col = i / rows, row = i % rows; Children[i].Arrange(new Rect(f.Width - 4 - 88 * (across - col), top + row * step, 88, Math.Min(step, 64))); }
            return f;
        }
    }
}
