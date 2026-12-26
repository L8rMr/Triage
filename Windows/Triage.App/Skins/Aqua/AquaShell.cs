using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

public sealed partial class AquaSkin
{
    public override ShellView MakeShell(Shell shell) => new ShellAq(shell, this);

    static string N(double v) => v.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture);
    const string drop = "<Border.Effect><DropShadowEffect Color='#000000' Opacity='0.42' BlurRadius='16' ShadowDepth='5' Direction='270'/></Border.Effect>";
    /// Menus: 19 to a row, blue under the pointer, square, with a deep soft shadow.
    public override string MoreStyles
    {
        get
        {
            var size = N(13 * Look.TextScale); var row = N(HeightOf(Part.MenuItem));
            const string hot = "<Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='#FFFFFF'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter Property='Foreground' Value='#6B6B6B'/></Trigger>";
            string Drop(string where) => $@"<Popup x:Name='PART_Popup' AllowsTransparency='True' {where} IsOpen='{{Binding IsSubmenuOpen, RelativeSource={{RelativeSource TemplatedParent}}}}' Focusable='False' PopupAnimation='None'><Border Padding='12,0,12,18' UseLayoutRounding='True'><Border>{drop}<t:Box Part='Menu'><ScrollViewer CanContentScroll='False' VerticalScrollBarVisibility='Auto' MaxHeight='760' Margin='1,4,1,4'><ItemsPresenter Grid.IsSharedSizeScope='True' KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box></Border></Border></Popup>";
            const string setters = "<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{x:Null}'/><Setter Property='Foreground' Value='#000000'/>";
            return $@"
<Style x:Key='aq.menu' TargetType='Menu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='ItemsPanel'><Setter.Value><ItemsPanelTemplate><StackPanel Orientation='Horizontal'/></ItemsPanelTemplate></Setter.Value></Setter><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Menu'><ItemsPresenter/></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='aq.top' TargetType='MenuItem'>{setters}<Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'><Grid><t:Box x:Name='face' Part='MenuItem'/><ContentPresenter ContentSource='Header' Margin='9,0,9,1' VerticalAlignment='Center' RecognizesAccessKey='False'/>{Drop("Placement='Bottom' HorizontalOffset='-12'")}</Grid><ControlTemplate.Triggers><Trigger Property='IsSubmenuOpen' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='#FFFFFF'/></Trigger>{hot}</ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='MenuItem'>{setters}<Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'><Grid MinHeight='{row}' MinWidth='150'><t:Box x:Name='face' Part='MenuItem'/><Grid><Grid.ColumnDefinitions><ColumnDefinition Width='21'/><ColumnDefinition/><ColumnDefinition Width='Auto' SharedSizeGroup='keys'/><ColumnDefinition Width='21'/></Grid.ColumnDefinitions><t:MarkAq x:Name='tick' Kind='tick' Width='14' Height='14' Visibility='Collapsed'/><ContentPresenter Grid.Column='1' ContentSource='Header' RecognizesAccessKey='True' VerticalAlignment='Center'/><TextBlock Grid.Column='2' Text='{{TemplateBinding InputGestureText}}' Margin='28,0,0,0' HorizontalAlignment='Right' VerticalAlignment='Center'/><t:MarkAq x:Name='more' Grid.Column='3' Kind='right' Width='12' Height='12' Visibility='Collapsed'/></Grid>{Drop("Placement='Right' HorizontalOffset='-13' VerticalOffset='-4'")}</Grid><ControlTemplate.Triggers>{hot}<Trigger Property='IsChecked' Value='True'><Setter TargetName='tick' Property='Visibility' Value='Visible'/></Trigger><Trigger Property='HasItems' Value='True'><Setter TargetName='more' Property='Visibility' Value='Visible'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ContextMenu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='HasDropShadow' Value='True'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='Foreground' Value='#000000'/><Setter Property='Grid.IsSharedSizeScope' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ContextMenu'><Border Padding='12,2,12,18' UseLayoutRounding='True'><Border>{drop}<t:Box Part='Menu'><ScrollViewer VerticalScrollBarVisibility='Auto' CanContentScroll='False' Margin='1,4,1,4'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box></Border></Border></ControlTemplate></Setter.Value></Setter></Style>";
        }
    }
    /// Blue ribbed scrollers, with both arrows at the bottom.
    public override string? ScrollBars
    {
        get
        {
            string Arrow(string cmd, string kind, string at) => $"<RepeatButton Grid.{at} Command='ScrollBar.{cmd}Command' Focusable='False' Interval='40'><RepeatButton.Template><ControlTemplate TargetType='RepeatButton'><Border x:Name='b' Background='Transparent'><t:MarkAq Kind='{kind}' Width='12' Height='12'/></Border><ControlTemplate.Triggers><Trigger Property='IsPressed' Value='True'><Setter TargetName='b' Property='Background' Value='#806FB0EE'/></Trigger></ControlTemplate.Triggers></ControlTemplate></RepeatButton.Template></RepeatButton>";
            string Track(string a, string b, string rev, string least) => $"<Track x:Name='PART_Track' IsDirectionReversed='{rev}'><Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.{a}Command' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.{b}Command' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton><Track.Thumb><Thumb {least}='28'><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box x:Name='b' Part='Thumb'/><ControlTemplate.Triggers><Trigger Property='IsDragging' Value='True'><Setter TargetName='b' Property='Down' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>";
            string Fill(string end, string a, string b, string c, double at) => $"<LinearGradientBrush StartPoint='0,0' EndPoint='{end}'><GradientStop Color='{a}' Offset='0'/><GradientStop Color='{b}' Offset='{N(at)}'/><GradientStop Color='{c}' Offset='1'/></LinearGradientBrush>";
            return $@"<Style TargetType='ScrollBar'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Width' Value='15'/><Setter Property='MinWidth' Value='15'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Border BorderBrush='#A5A5A5' BorderThickness='1,0,0,0' SnapsToDevicePixels='True'><Border.Background>{Fill("1,0", "#C6C6C6", "#F3F3F3", "#FFFFFF", 0.4)}</Border.Background><Grid><Grid.RowDefinitions><RowDefinition/><RowDefinition Height='32'/></Grid.RowDefinitions>{Track("PageUp", "PageDown", "True", "MinHeight")}<Border Grid.Row='1' BorderBrush='#9B9B9B' BorderThickness='0,1,0,0'><Border.Background>{Fill("1,0", "#D8D8D8", "#FFFFFF", "#E3E3E3", 0.5)}</Border.Background><Grid><Grid.RowDefinitions><RowDefinition/><RowDefinition Height='1'/><RowDefinition/></Grid.RowDefinitions>{Arrow("LineUp", "up", "Row='0'")}<Border Grid.Row='1' Background='#B4B4B4'/>{Arrow("LineDown", "down", "Row='2'")}</Grid></Border></Grid></Border></ControlTemplate></Setter.Value></Setter>
<Style.Triggers><Trigger Property='Orientation' Value='Horizontal'><Setter Property='Width' Value='Auto'/><Setter Property='MinWidth' Value='0'/><Setter Property='Height' Value='15'/><Setter Property='MinHeight' Value='15'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Border BorderBrush='#A5A5A5' BorderThickness='0,1,0,0' SnapsToDevicePixels='True'><Border.Background>{Fill("0,1", "#C6C6C6", "#F3F3F3", "#FFFFFF", 0.4)}</Border.Background><Grid><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width='32'/></Grid.ColumnDefinitions>{Track("PageLeft", "PageRight", "False", "MinWidth")}<Border Grid.Column='1' BorderBrush='#9B9B9B' BorderThickness='1,0,0,0'><Border.Background>{Fill("0,1", "#D8D8D8", "#FFFFFF", "#E3E3E3", 0.5)}</Border.Background><Grid><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width='1'/><ColumnDefinition/></Grid.ColumnDefinitions>{Arrow("LineLeft", "left", "Column='0'")}<Border Grid.Column='1' Background='#B4B4B4'/>{Arrow("LineRight", "right", "Column='2'")}</Grid></Border></Grid></Border></ControlTemplate></Setter.Value></Setter></Trigger></Style.Triggers></Style>";
        }
    }

    /// The three lights at the top left. `live`: which of them do something.
    internal static StackPanel Lights(Window w, Func<bool> lit, params Caption.Do[] live)
    {
        var h = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(4, 0, 0, 0), Background = Brushes.Transparent }; var all = new List<LightAq>(); var near = false;      // Windows keeps the pointer to itself over the green one, so it says so another way
        foreach (var what in new[] { Caption.Do.Close, Caption.Do.Minimize, Caption.Do.Maximize })
        {
            var l = new LightAq(what, () => live.Contains(what) && (lit() || h.IsMouseOver || near)); all.Add(l); if (!live.Contains(what)) { h.Children.Add(new Border { Width = 21, Child = l }); continue; }
            var p = new Press(Part.Caption, l) { Width = 21, Height = Up(22), Padding = new Thickness(0), Focusable = false, Cursor = Cursors.Arrow }; Caption.Wire(p, w, what); p.Changed += s => { l.Down = s.Down; if (what == Caption.Do.Maximize) near = p.Hot; foreach (var x in all) { x.Signs = h.IsMouseOver || near; x.InvalidateVisual(); } }; h.Children.Add(p);
        }
        h.MouseEnter += (_, _) => { foreach (var x in all) { x.Signs = true; x.InvalidateVisual(); } }; h.MouseLeave += (_, _) => { foreach (var x in all) { x.Signs = false; x.InvalidateVisual(); } }; return h;
    }
}

/// One of the window's lights: red closes, yellow puts away, green zooms. The signs show while the pointer is near.
sealed class LightAq : FrameworkElement
{
    static Brush R(uint a, uint b, uint c) { var g = new RadialGradientBrush { Center = new Point(0.5, 0.95), GradientOrigin = new Point(0.5, 0.95), RadiusX = 0.95, RadiusY = 0.95 }; foreach (var (v, at) in new[] { (a, 0.0), (b, 0.5), (c, 1) }) g.GradientStops.Add(new GradientStop(Aq.C(v), at)); g.Freeze(); return g; }
    static readonly Brush red = R(0xFFB3A6, 0xE8432F, 0x8E1408), yellow = R(0xFFF3AE, 0xF2AE22, 0x96610A), green = R(0xDDFFB8, 0x5DB82A, 0x1F6A0C), gray = R(0xFFFFFF, 0xE6E6E6, 0xB4B4B4), gleam = Gleam(); static Brush Gleam() { var g = new LinearGradientBrush(Color.FromArgb(242, 255, 255, 255), Color.FromArgb(50, 255, 255, 255), 90); g.Freeze(); return g; }
    readonly Caption.Do what; readonly Func<bool> lit; public bool Down, Signs;
    public LightAq(Caption.Do what, Func<bool> lit) { this.what = what; this.lit = lit; Width = Height = 13; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; }
    protected override void OnRender(DrawingContext dc)
    {
        var on = lit(); var c = new Point(6.5, 6.5); var (fill, line, ink) = !on ? (gray, 0x8C8C8Cu, 0u) : what switch { Caption.Do.Close => (red, 0x7A1A10u, 0x4A0600u), Caption.Do.Minimize => (yellow, 0x8A5A08, 0x5A3800), _ => (green, 0x2A6414, 0x0E3A02) };
        dc.DrawEllipse(Aq.White_(0.6), null, new Point(6.5, 7.5), 6.5, 6.5); var pen = new Pen(Aq.S(line), 1); pen.Freeze(); dc.DrawEllipse(fill, pen, c, 6, 6); dc.DrawEllipse(gleam, null, new Point(6.5, 3.6), 3.7, 2.4); if (Down) dc.DrawEllipse(Aq.Black(0.25), null, c, 6.5, 6.5); if (!Signs || !on) return;
        var p = new Pen(Aq.S(ink), 1.5); p.Freeze(); if (what == Caption.Do.Close) { dc.DrawLine(p, new Point(4.3, 4.3), new Point(8.7, 8.7)); dc.DrawLine(p, new Point(8.7, 4.3), new Point(4.3, 8.7)); return; } dc.DrawLine(p, new Point(3.6, 6.5), new Point(9.4, 6.5)); if (what == Caption.Do.Maximize) dc.DrawLine(p, new Point(6.5, 3.6), new Point(6.5, 9.4));
    }
}

/// One gray piece: a title, the menus, and the toolbar of drawn pictures with the heart's display and the search. Under the page, a bar with
/// this computer's name, what's going on, Alerts, and Help.
sealed class ShellAq : ShellView
{
    readonly AquaSkin s; readonly Border chrome = new(), title = new(), info = new(), right = new(), count = new() { VerticalAlignment = VerticalAlignment.Center }; readonly StackPanel lights; readonly RowDefinition toolRow = new(); readonly Fit tools; readonly SearchBox search; readonly TextBlock bpm, word; readonly List<(string id, Press press)> items = new(); readonly List<MenuItem> tops = new(); readonly Press bell;
    string route = "home", hint = ""; double said = -1; int alerts = -1; bool active; (string text, string? action, Action? act)? news; DispatcherTimer? quiet;
    static double Up(double v) => AquaSkin.Up(v);
    /// How far down the page starts: sheets slide from under this.
    public double Top => Up(22) * 2 + toolRow.Height.Value;

    public ShellAq(Shell shell, AquaSkin skin) : base(shell)
    {
        s = skin; UseLayoutRounding = true; active = shell.IsActive || !shell.IsLoaded; var full = shell.WindowState == WindowState.Maximized; var round = full ? 0.0 : 6;
        foreach (var h in new[] { GridLength.Auto, new GridLength(1, GridUnitType.Star), new GridLength(Up(23)) }) RowDefinitions.Add(new RowDefinition { Height = h });
        var body = new Box { Part = Part.Page }; SetRow(body, 1); Children.Add(body); SetRow(Host, 1); Host.ClipToBounds = true; Children.Add(Host);

        var g = new Grid(); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(Up(22)) }); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(Up(22)) }); g.RowDefinitions.Add(toolRow); toolRow.Height = new GridLength(Store.Bool("aqua.toolbarHidden") ? 0 : AquaSkin.BarHeight);
        var bar = new Grid { Background = Brushes.Transparent }; Caption.Drag(bar, shell); lights = AquaSkin.Lights(shell, () => active, Caption.Do.Close, Caption.Do.Minimize, Caption.Do.Maximize); bar.Children.Add(title); bar.Children.Add(lights);
        var pill = new Press(Part.Caption, new PillAq(), Sidebar, "Hide or show the toolbar") { Width = 35, Height = Up(22), HorizontalAlignment = HorizontalAlignment.Right, Cursor = Cursors.Arrow, Focusable = false, ToolTip = "Hide or show the toolbar (Ctrl+B)" }; bar.Children.Add(pill); g.Children.Add(bar);
        var menu = new Menu { IsMainMenu = true, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(5, 0, 0, 0) }; menu.SetResourceReference(StyleProperty, "aq.menu"); Fill(menu); var second = new Grid { Background = Brushes.Transparent, Children = { menu } }; Caption.Drag(second, shell); SetRow(second, 1); g.Children.Add(second);
        search = new SearchBox(shell, "Search", false) { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 7, 0, 0) }; if (search.Children[0] is TextBox t) search.SizeChanged += (_, e) => Aid.SetHint(t, e.NewSize.Width < 250 * Look.TextScale ? "Search" : "Find a file, or say what you want done"); if (toolRow.Height.Value > 0) Search = search;
        bpm = s.W("", 13, true); word = s.W("", 11); bpm.HorizontalAlignment = word.HorizontalAlignment = HorizontalAlignment.Right; tools = new Fit(9, Toolbar); SetRow(tools, 2); tools.ClipToBounds = true; g.Children.Add(tools);
        chrome.Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), CornerRadius = new CornerRadius(round, round, 0, 0), Child = g }; chrome.CornerRadius = new CornerRadius(round, round, 0, 0); chrome.BorderBrush = Aq.S(0x7C7C7C); chrome.BorderThickness = new Thickness(0, 0, 0, 1); Children.Add(chrome);

        var foot = new DockPanel { Margin = new Thickness(8, 0, 1, 0), Background = Brushes.Transparent }; void Put(FrameworkElement e, Dock at, double l = 0, double r = 0) { e.Margin = new Thickness(l, 0, r, 0); if (e.VerticalAlignment == VerticalAlignment.Stretch) e.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(e, at); foot.Children.Add(e); }
        Press who = null!; who = new Press(Part.Popup, s.W(Vitals.Computer, 11).Also(w => w.Margin = new Thickness(0, 0, 0, 2)), () => Nav.Open(who, Nav.Computers(shell)), $"{Vitals.Computer}. This PC, and your phones") { Height = Up(17), Padding = new Thickness(8, 0, Up(17) + 6, 0), Cursor = Cursors.Arrow, ToolTip = "See another computer", VerticalAlignment = VerticalAlignment.Center }; Put(who, Dock.Left, 0, 12);
        Put(new MarkAq { Kind = "grip", Width = 13, Height = 13, VerticalAlignment = VerticalAlignment.Bottom }, Dock.Right); var help = new Press(Part.Other, s.W("?", 11, true).Also(w => w.Margin = new Thickness(0, 0, 0, 2)), () => Help.Show(shell), "Help") { Width = Up(17), Height = Up(17), Padding = new Thickness(0), ToolTip = "Help (F1)", Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; Put(help, Dock.Right, 6, 7);
        bell = new Press(Part.Act, Ui.H(5, new KitIcon("alerts", 16), s.Etched(s.W("Alerts", 11)).Also(w => w.Margin = new Thickness(0, 0, 0, 2)), count), () => shell.Go("tool:alerts"), "Alerts") { Height = Up(20), Padding = new Thickness(4, 0, 4, 0), Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; Put(bell, Dock.Right, 6); Put(right, Dock.Right, 10, 2); info.ClipToBounds = true; foot.Children.Add(info);
        var low = new Border { Background = Aq.Bottom, BorderBrush = Aq.S(0x9A9A9A), BorderThickness = new Thickness(0, 1, 0, 0), SnapsToDevicePixels = true, Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), Child = foot } }; SetRow(low, 2); Children.Add(low);
        if (!full) { var ring = new Border { BorderBrush = Aq.Black(0.42), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(6, 6, 0, 0), IsHitTestVisible = false }; SetRowSpan(ring, 3); SetZIndex(ring, 9); Children.Add(ring); }
        KeyEventHandler keys = (_, e) => { if (Shell.Asking) return; if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.D8) { Shell.Go("tool:alerts"); e.Handled = true; } }; Loaded += (_, _) => { shell.PreviewKeyDown -= keys; shell.PreviewKeyDown += keys; }; Unloaded += (_, _) => { shell.PreviewKeyDown -= keys; quiet?.Stop(); }; Lit();
    }

    sealed class PillAq : FrameworkElement { public PillAq() { Width = 19; Height = 10; VerticalAlignment = VerticalAlignment.Center; } protected override void OnRender(DrawingContext dc) { dc.DrawRoundedRectangle(Aq.White_(0.8), null, new Rect(0, 1, 19, 9), 4.5, 4.5); Aq.Pill(dc, new Rect(0, 0, 19, 9), Aq.G(true, (0, 0xC9C9C9), (1, 0xFFFFFF)), Aq.S(0x777777), 99); } }
    void Lit() { chrome.Background = active ? Aq.Chrome : Aq.ChromeOff; foreach (var l in Find(lights)) l.InvalidateVisual(); static IEnumerable<LightAq> Find(StackPanel p) => p.Children.Cast<object>().Select(o => o switch { Press { Content: LightAq l } => l, Border { Child: LightAq m } => m, _ => null }).OfType<LightAq>(); }
    public override void Active(bool on) { active = on; Lit(); }
    /// Ctrl+B, or the pill at the top right.
    public override void Sidebar() { var hide = toolRow.Height.Value > 0; Store.Set("aqua.toolbarHidden", hide); toolRow.Height = new GridLength(hide ? 0 : AquaSkin.BarHeight); Search = hide ? null : search; }

    // MARK: Menus

    void Fill(Menu m)
    {
        var e = new EraMenu(Shell, t => s.W(t, 11, true, Aq.Dim).Also(x => x.Margin = new Thickness(-9, 0, 0, 0))); void Top(string name, bool bold, Action<ItemCollection> fill) { var i = EraMenu.Top(m, "aq.top", name, name, fill); if (bold) i.FontWeight = FontWeights.Bold; tops.Add(i); }
        Top("Triage", true, o => { e.Triage(o); o.Add(new Separator()); o.Add(e.Page("Settings…", "settings", "Ctrl+,")); o.Add(new Separator()); e.Phone(o); o.Add(new Separator()); o.Add(EraMenu.Do("Quit Triage", TriageApplication.Current.Quit)); });
        Top("File", false, e.File); Top("Edit", false, e.Edit); Top("View", false, o => { e.View(o); o.Add(new Separator()); o.Add(EraMenu.Do(toolRow.Height.Value > 0 ? "Hide Toolbar" : "Show Toolbar", Sidebar, "Ctrl+B")); });
        Top("Go", false, o => { e.Ways(o); o.Add(new Separator()); e.Pages(o); o.Add(new Separator()); o.Add(e.Folders("Folders")); }); Top("Tools", false, o => { e.Tools(o); o.Add(new Separator()); e.Acts(o); });
        Top("Window", false, o => { o.Add(e.Page("Alerts", "tool:alerts", "Ctrl+8")); o.Add(EraMenu.Do("Vitals", TrayPanel.Toggle)); o.Add(new Separator()); e.Computers(o); o.Add(new Separator()); e.Window(o); }); Top("Help", false, o => { o.Add(EraMenu.Do("Triage Help", () => Help.Show(Shell), "F1")); o.Add(EraMenu.Do("Take the Tour", () => Tour.Start(Shell))); });
    }

    // MARK: The toolbar: when it's narrow, what's pinned goes under the arrows first

    FrameworkElement Item(NavItem i)
    {
        var words = s.W(i.Title, 11); words.FontSize = Math.Min(14, 11 * Look.TextScale); words.HorizontalAlignment = HorizontalAlignment.Center; var v = new StackPanel { Margin = new Thickness(0, 3, 0, 0), Children = { new KitIcon(Kit.Name(i.Icon) ?? "tools", 32) { Margin = new Thickness(0, 1, 0, 2) }, s.Etched(words) } };
        var p = new Press(Part.Nav, v, () => Shell.Go(i.Route), i.Title) { MinWidth = 48, HorizontalContentAlignment = HorizontalAlignment.Center, VerticalContentAlignment = VerticalAlignment.Top, Cursor = Cursors.Arrow, On = On(i) }; items.Add((i.Id, p)); if (Tools.Find(i.Id) != null) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Take It Off the Toolbar", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } }; return p;
    }
    bool On(NavItem i) => Nav.IsOn(i.Id == "tools" ? "utilities" : i.Route, route);
    FrameworkElement Toolbar(int tight)
    {
        items.Clear(); Free(search); Free(bpm); Free(word); var pins = Nav.Pinned; var keep = Math.Max(0, pins.Count - tight); var g = new Grid { Background = Brushes.Transparent, Margin = new Thickness(8, 0, 8, 0) }; Caption.Drag(g, Shell); var row = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var i in Nav.Main) row.Children.Add(Item(i)); if (keep > 0) row.Children.Add(new System.Windows.Shapes.Line { X1 = 0.5, X2 = 0.5, Y1 = 6, Y2 = AquaSkin.BarHeight - 10, Stroke = Aq.S(0x7A7A7A), StrokeThickness = 1, StrokeDashArray = new DoubleCollection { 1, 2 }, Width = 1, Margin = new Thickness(5, 0, 5, 0) }); foreach (var i in pins.Take(keep)) row.Children.Add(Item(i)); row.Children.Add(Item(Nav.Settings));
        if (keep < pins.Count) { Press more = null!; more = new Press(Part.Act, new MarkAq { Kind = "more", Width = 14, Height = 14 }, () => { var m = new ContextMenu(); foreach (var p in pins.Skip(keep)) m.Items.Add(Shell.Menu(p.Title, () => Shell.Go(p.Route))); Nav.Open(more, m); }, "More") { Width = 20, ToolTip = "More", Cursor = Cursors.Arrow }; row.Children.Add(more); }
        // very narrow: the pictures stand closer, then the words under them make room
        var close = tight - pins.Count; if (close > 0) foreach (var (_, p) in items) { p.Padding = new Thickness(Math.Max(1, 6 - close * 2), 0, Math.Max(1, 6 - close * 2), 0); p.MinWidth = Math.Max(38, 48 - close * 4); if (close > 3 && p.Content is StackPanel { Children: { Count: > 1 } kids }) { kids[1].Visibility = Visibility.Collapsed; p.ToolTip = AutomationProperties.GetName(p); } }
        var small = close > 1; var line = Ui.Pulse(PulseSize.Tiny); line.Width = small ? 60 : 100; line.HorizontalAlignment = HorizontalAlignment.Left; var words = Ui.V(-1, bpm, word); words.HorizontalAlignment = HorizontalAlignment.Right; words.VerticalAlignment = VerticalAlignment.Center; words.Margin = new Thickness(0, 0, 8, 0); var glass = new Grid { Height = Math.Min(38, Up(34)), Width = (small ? 66 : 104) + 74 * AquaSkin.Big, Children = { new GlassAq(), new Border { Child = line, ClipToBounds = true, Margin = new Thickness(2, 1, 0, 1) }, words } };
        FrameworkElement Named(FrameworkElement e, string n) { var w = s.W(n, 11); w.HorizontalAlignment = HorizontalAlignment.Center; w.FontSize = Math.Min(14, 11 * Look.TextScale); return new StackPanel { Children = { new Border { Height = 38, Child = e }, s.Etched(w) } }; }
        var heart = new Press(Part.Act, Named(glass.Also(x => { x.VerticalAlignment = VerticalAlignment.Top; x.Margin = new Thickness(0, 2, 0, 0); }), "Heart Rate"), () => Shell.Go("heart"), "Open Heart") { Margin = new Thickness(6, 0, 10, 0), Padding = new Thickness(0), ToolTip = "Open Heart", VerticalContentAlignment = VerticalAlignment.Stretch }; var find = new Slim { Child = Named(search, "Search") };
        foreach (var w in new[] { new ColumnDefinition { Width = GridLength.Auto }, new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) }, new ColumnDefinition { Width = GridLength.Auto }, new ColumnDefinition { Width = new GridLength(400, GridUnitType.Star), MinWidth = 104, MaxWidth = 272 } }) g.ColumnDefinitions.Add(w); foreach (var (e, c) in new (FrameworkElement, int)[] { (row, 0), (heart, 2), (find, 3) }) { SetColumn(e, c); g.Children.Add(e); }
        said = -1; Beat(); return g;
    }
    /// Takes the width it's given, and asks for little when it's asked how much it needs.
    sealed class Slim : Decorator { protected override Size MeasureOverride(Size a) { var w = double.IsInfinity(a.Width) ? 104 : a.Width; Child.Measure(new Size(w, a.Height)); return new Size(Math.Min(w, Child.DesiredSize.Width), Child.DesiredSize.Height); } }
    static void Free(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; }

    // MARK: What's going on, at the bottom

    /// Said about what's pointed at ("Disk Map: see what's biggest"). "" when nothing is.
    public void Hint(string words) { if (hint == words) return; hint = words; Info(); }
    public void Again() => Info();
    void Info()
    {
        right.Child = null; FrameworkElement Small(string t) => s.Etched(s.W(t, 11)).Also(e => e.Margin = new Thickness(0, 0, 0, 2));
        if (news is { } n) { var h = Ui.H(12, Small(n.text), (FrameworkElement)s.Button(n.action ?? "OK", () => { var a = n.act; Quiet(); a?.Invoke(); }, false, null, true)); info.Child = h; h.VerticalAlignment = VerticalAlignment.Center; return; }
        if (Shell.Page is FilesPage { OnPhone: false } f && Nav.IsFiles(route))
        {
            var way = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; var l = FilesPage.Crumbs(f.Active.Dir); if (l.Count > 4) l = l.Skip(l.Count - 4).ToList();
            foreach (var ((name, to), i) in l.Select((x, i) => (x, i))) { if (i > 0) way.Children.Add(new MarkAq { Kind = "right", Width = 12, Height = 10, Ink = Aq.S(0x6A6A6A), RenderTransform = new ScaleTransform(0.7, 0.7, 6, 5) }.Also(m => m.Margin = new Thickness(3, 0, 5, 0))); way.Children.Add(new Press(Part.Act, Ui.H(5, new KitIcon(to == "::drives" ? "computer" : name == "Downloads" ? "download" : to.Length <= 3 ? "storage" : i == l.Count - 2 && Demo.On ? "home" : "folder", 16), Small(name)), () => f.Active.Go(to), name) { Padding = new Thickness(0), Cursor = Cursors.Arrow, Height = Up(20) }); }
            info.Child = way; right.Child = Small(f.PickedItems is { Count: > 0 } p && Demo.On ? $"{p.Count} of 42 selected, {Fmt.Gb(Vitals.Snap.DiskFree)} free" : FilesPage.Status(f.Active).Replace("picked", "selected")); return;
        }
        var plug = Vitals.Snap.Battery is { } b ? b.OnAC ? " Plugged in." : " Not plugged in." : "";
        info.Child = Small(hint.Length > 0 ? hint : route switch { "home" => $"{HeartPage.OnFor}.{plug}", "heart" => "Checked every second and a half", "clean" when Shell.Page is CleanPage c => c.Working ?? $"{c.PickedTargets.Count} of {c.Groups.Count} selected, {Fmt.Gb(c.PickedBytes)} of {Fmt.Gb(c.Total)}", "apps" when Shell.Page is AppsPage a => a.Sentence, "utilities" => "Click a tool to open it. Right-click to put it on the toolbar.", _ => $"{HeartPage.OnFor}.{plug}" });
        if (route == "home") right.Child = Small($"Last checked at {Vitals.Now:t}");
    }
    public override void Undone() { if (news?.action != null) Quiet(); }
    void Quiet() { quiet?.Stop(); news = null; Info(); }
    /// What just happened, with its Undo, until the next thing or a minute later.
    public override bool Message(string text, string? action, Action? act)
    {
        news = (text, action, act); quiet?.Stop(); quiet = new DispatcherTimer { Interval = TimeSpan.FromSeconds(action != null ? 60 : 8) }; quiet.Tick += (_, _) => { if (!info.IsMouseOver) Quiet(); }; quiet.Start(); Info(); AutomationProperties.SetLiveSetting(info, AutomationLiveSetting.Polite); return true;
    }

    public override void Moved(string r)
    {
        if (r != route && news?.action == null) news = null; route = r; hint = ""; foreach (var (id, p) in items) p.On = Nav.IsOn(id switch { "tools" => "utilities", "home" or "heart" or "files" or "apps" or "hardware" or "settings" => id, "space" => "clean", _ => "tool:" + id }, r);
        var name = r == "home" ? "Triage" : Nav.IsFiles(r) && Shell.Page is FilesPage { OnPhone: false } f ? f.Active.Dir == "::drives" ? "This PC" : Demo.On ? System.IO.Path.GetFileName(f.Active.Dir) : Folders.Name(f.Active.Dir) : Nav.TitleOf(r); var t = s.W(name, 13); t.HorizontalAlignment = HorizontalAlignment.Center; title.Child = s.Etched(t); title.IsHitTestVisible = false; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); Info(); Beat();
    }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); if (b != said) { said = b; bpm.Inlines.Clear(); bpm.Inlines.Add(new System.Windows.Documents.Run($"{b:0}")); bpm.Inlines.Add(new System.Windows.Documents.Run(" bpm") { FontWeight = FontWeights.Normal, FontSize = 11 * Look.TextScale }); word.Text = Vitals.Word; bpm.Foreground = word.Foreground = Aq.InkNow; AutomationProperties.SetName(bpm, $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}"); }
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? s.Badge(alerts) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); } if (news == null && hint == "" && route is "home" or "clean" or "apps") Info();
    }
}
