using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class SlumberSkin
{
    public override ShellView MakeShell(Shell shell) => new SlumberShell(shell, this);
    internal static SlumberShell? View => TriageApplication.Current?.Main?.View as SlumberShell;
}

/// The case, open: along the top our mark, search, the computer's name in beads, and the round buttons; down the side a tray of pans; and
/// the page, sunk into the plastic.
sealed class SlumberShell : ShellView
{
    readonly SlumberSkin k; readonly bool clips; readonly Bar bar; readonly SlumberSkin.Plastic plastic; readonly SlumberSkin.Sunk page, well; readonly Grid tray = new(); readonly StackPanel list = new(), foot = new(); readonly ScrollViewer scroll; readonly Canvas glints = new() { IsHitTestVisible = false }; readonly Press back, forward, bell; readonly FrameworkElement word;
    readonly Border count = new() { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, -5, -6, 0), IsHitTestVisible = false }; readonly List<(NavItem nav, Press row, TextBlock name)> rows = new(); FrameworkElement? pulse; Press? beat; TextBlock? bpm; string route = "home"; int mode = -1, alerts = -1; double said = -1;

    static double G => SlumberSkin.Grow;
    /// Where the page starts, and how wide the tray is.
    static double Top => 72 + Math.Round(36 * (G - 1)); static double Side => Math.Round(196 * Math.Min(1.25, G));
    static double Left => Side + 36;
    double Tall => ActualHeight > 0 ? ActualHeight : Shell.ActualHeight > 0 ? Shell.ActualHeight : Shell.Height;
    /// Where the page is, for what floats over it.
    public Thickness Room => new(Left, Top, 22, 22);

    public SlumberShell(Shell shell, SlumberSkin skin) : base(shell)
    {
        k = skin; var full = shell.WindowState == WindowState.Maximized; Background = Brushes.Transparent; shell.Background = Skin.B(k.Case[3]); clips = k.IsOn("clips");
        Children.Add(plastic = new SlumberSkin.Plastic(k, full ? 0 : 44) { Quiet = Quiet }); var drag = new Border { Background = Brushes.Transparent, Height = Top, VerticalAlignment = VerticalAlignment.Top }; Caption.Drag(drag, shell); Children.Add(drag);

        // the bar
        word = new SlumberSkin.Outlined(k, "Triage", 25 * Math.Min(1.15, G)) { Margin = new Thickness(7, 0, 6, 0) }; back = k.Round("back", 32, 18, shell.GoBack, "Back"); back.ToolTip = "Back (Alt+Left)"; forward = k.Round("forward", 32, 18, shell.GoForward, "Forward"); forward.ToolTip = "Forward (Alt+Right)"; forward.Margin = new Thickness(5, 0, 0, 0); back.Margin = new Thickness(8, 0, 0, 0);
        var brand = Ui.H(0, new KitIcon("appmark", 34), word); brand.IsHitTestVisible = false; var left = Ui.H(0, brand, back, forward);
        Search = new SearchBox(shell) { VerticalAlignment = VerticalAlignment.Center };
        if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box)
        {
            var h = Math.Round(36 * G); box.Height = h; box.MinHeight = 0; box.BorderThickness = new Thickness(0); box.Background = Brushes.Transparent; var pill = new Border { Height = h + 4, Margin = new Thickness(-2), Background = Skin.B(k.T.Field), BorderBrush = Skin.B(k.Case[3]), BorderThickness = new Thickness(2), CornerRadius = new CornerRadius(h / 2 + 2) }; var ring = new Border { Height = h + 9, Margin = new Thickness(-4.5), BorderBrush = Brushes.White, BorderThickness = new Thickness(2.5), CornerRadius = new CornerRadius(h / 2 + 4.5), Visibility = Visibility.Collapsed, IsHitTestVisible = false };
            Search.Children.Insert(0, pill); Search.Children.Insert(0, ring); box.IsKeyboardFocusedChanged += (_, _) => ring.Visibility = box.IsKeyboardFocused ? Visibility.Visible : Visibility.Collapsed; Search.SizeChanged += (_, e) => Aid.SetHint(box, e.NewSize.Width < 340 * G ? "Find a file" : "Find a file, or say what you want done");
        }
        var beads = new SlumberSkin.Beads(k, Vitals.Computer, k.IsOn("beads")); Press who = null!; who = k.Own((dc, r, s) => { if (s.Hover || s.Down) dc.DrawRoundedRectangle(Skin.B(SlumberSkin.A(Colors.White, s.Down ? 0.32 : 0.2)), null, r, r.Height / 2, r.Height / 2); if (s.Focus) SlumberSkin.Ring(dc, r, 99, Colors.White, 2.5); }, beads, null, Vitals.Computer, h: 34); who.Click += (_, _) => Nav.Open(who, Nav.Computers(shell)); who.ToolTip = $"{Vitals.Computer}. This PC, and your phones";
        bell = k.Round("alerts", 36, 19, () => shell.Go("tool:alerts"), "Alerts"); bell.ToolTip = "Alerts"; var help = k.Round("help", 36, 19, () => Help.Show(shell), "Help"); help.ToolTip = "Help (F1)";
        var right = Ui.H(0, new Grid { Children = { bell, count } }, help.Also(b => b.Margin = new Thickness(9, 0, 8, 0)), k.Gold(shell, Caption.Do.Minimize), k.Gold(shell, Caption.Do.Maximize), k.Gold(shell, Caption.Do.Close));
        bar = new Bar(left, word, Search, who, beads, right) { Height = 44 + Math.Round(36 * (G - 1)), VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(26, 16, clips ? 66 : 22, 0) }; Children.Add(bar);

        // the tray
        well = new SlumberSkin.Sunk(k, Skin.B(SlumberSkin.A(k.More("tray", k.T.Sidebar), 0.85)), 26, 3, 8); tray.Children.Add(well); scroll = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false };
        list.Margin = new Thickness(3); foot.Margin = new Thickness(3); var inner = new DockPanel { Margin = new Thickness(7, 9, 7, clips ? 17 : 9) }; DockPanel.SetDock(foot, Dock.Bottom); inner.Children.Add(foot); inner.Children.Add(scroll); tray.Children.Add(inner); tray.HorizontalAlignment = HorizontalAlignment.Left; tray.Width = Side; tray.Margin = new Thickness(20, Top, 0, 22); KeyboardNavigation.SetDirectionalNavigation(tray, KeyboardNavigationMode.Contained); Children.Add(tray);

        // the page
        page = new SlumberSkin.Sunk(k, Ground.Under(k.T.Bg), 26, 2, 7) { Margin = Room }; Children.Add(page); Host.Margin = new Thickness(Left, Top + 4, 27, 25); Host.ClipToBounds = true; Children.Add(Host);
        if (k.Glitters) Children.Add(glints);
        if (clips)
        {
            Children.Add(SlumberSkin.Clip(58, 18, SlumberSkin.C(0x7FE0E6), SlumberSkin.C(0xD9FBFC)).Also(c => { c.HorizontalAlignment = HorizontalAlignment.Right; c.VerticalAlignment = VerticalAlignment.Top; c.Margin = new Thickness(0, 12, 9, 0); }));
            Children.Add(SlumberSkin.Clip(44, -28, SlumberSkin.C(0xC6E85A), SlumberSkin.C(0xF1FBC9)).Also(c => { c.HorizontalAlignment = HorizontalAlignment.Left; c.VerticalAlignment = VerticalAlignment.Bottom; c.Margin = new Thickness(9, 0, 0, 11); }));
        }
        if (!full) foreach (var (l, t) in new[] { (true, true), (false, true), (true, false), (false, false) }) Children.Add(Caption.Grip(shell, l, t, 24));      // the corners are too round for Windows' own
        SizeChanged += (_, _) => { Tray(); Glints(); }; Tray();
        KeyDown += (_, e) => { if (e.Key == Key.Escape && !e.Handled && Shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; Shell.GoBack(); } };
    }

    /// No glitter under the page, the tray, or the bar's words.
    IEnumerable<Rect> Quiet(Size s)
    {
        yield return new Rect(Left, Top, Math.Max(0, s.Width - Left - 22), Math.Max(0, s.Height - Top - 22)); yield return new Rect(20, Top, Side, Math.Max(0, s.Height - Top - 22)); yield return new Rect(24, 14, 134, 50); if (bar.Name_ is { Width: > 0 } n) yield return new Rect(26 + n.X, 14, n.Width, 50);
    }
    void Glints()
    {
        glints.Children.Clear(); double w = ActualWidth, h = ActualHeight; if (w < 300) return; void At(double x, double y, double s, double a) { var g = SlumberSkin.Glint(s, SlumberSkin.A(Colors.White, a)); Canvas.SetLeft(g, x - s); Canvas.SetTop(g, y - s); glints.Children.Add(g); } At(Left + 4, Top + 20, 13, 1); At(w - 22, h * 0.4, 9, 0.9); At(w * 0.52, h - 11, 8, 1);
    }

    /// Mark and buttons at the left, the round ones at the right; search takes 400 when there's room and never less than 240, and the
    /// name gets what's left.
    sealed class Bar : Panel
    {
        readonly FrameworkElement left, word, search, name, right; readonly SlumberSkin.Beads beads; double find, wide; public Rect Name_;
        public Bar(FrameworkElement left, FrameworkElement word, FrameworkElement search, FrameworkElement name, SlumberSkin.Beads beads, FrameworkElement right) { this.left = left; this.word = word; this.search = search; this.name = name; this.beads = beads; this.right = right; foreach (var e in new[] { left, search, name, right }) Children.Add(e); }
        protected override Size MeasureOverride(Size a)
        {
            var w = double.IsInfinity(a.Width) ? 1100 : a.Width; var any = new Size(double.PositiveInfinity, a.Height); right.Measure(any); var spell = w < 1000 * Math.Min(1.15, G) ? Visibility.Collapsed : Visibility.Visible; if (word.Visibility != spell) word.Visibility = spell; left.Measure(any);
            var room = w - left.DesiredSize.Width - right.DesiredSize.Width - 14 - 20; var want = beads.Want(22) <= room - 240 ? beads.Want(22) : beads.Want(16); find = Math.Clamp(room - want, 240, 400 * Math.Min(1.2, G)); wide = beads.Take(Math.Max(60, room - find)); search.Measure(new Size(find, a.Height)); name.Measure(new Size(wide, a.Height)); return new Size(w, double.IsInfinity(a.Height) ? 44 : a.Height);
        }
        protected override Size ArrangeOverride(Size f)
        {
            double x = left.DesiredSize.Width, r = right.DesiredSize.Width; left.Arrange(new Rect(0, 0, x, f.Height)); search.Arrange(new Rect(x + 14, 0, find, f.Height)); right.Arrange(new Rect(Math.Max(0, f.Width - r), 0, r, f.Height)); name.Arrange(Name_ = new Rect(Math.Max(x + 14 + find + 8, f.Width - r - 12 - wide), 0, wide, f.Height)); return f;
        }
    }

    // MARK: The tray

    /// 0: as designed. 1: smaller pans. 2: and the pulse is one line of words. After that the list scrolls.
    int Fits()
    {
        double room = Tall - Top - 22 - (clips ? 32 : 24), main = Nav.Main.Count, pins = Nav.Pinned.Count; double Need(int m) => (m == 0 ? main * 48 + pins * 38 + 48 : main * (m == 2 ? 40 : 41) + pins * (m == 2 ? 31 : 32) + 40) + (pins > 0 ? m == 0 ? 18 : 12 : 0) + (m == 2 ? 26 * G : 46 + 24 * G); return Need(0) <= room ? 0 : Need(1) <= room ? 1 : 2;
    }
    string drawn = "";
    void Tray()
    {
        var m = Fits(); var key = m + string.Join(",", Nav.Main.Concat(Nav.Pinned).Select(i => i.Id)); if (key == drawn) return; drawn = key; mode = m; list.Children.Clear(); foot.Children.Clear(); rows.Clear(); foreach (var i in Nav.Main) list.Children.Add(Row(i, false));
        if (Nav.Pinned.Count > 0) { list.Children.Add(new SlumberSkin.Dotted(m == 0 ? 6 : 4, m == 0 ? 10 : 6) { }.Also(d => d.Margin = new Thickness(8, d.Margin.Top, 8, d.Margin.Bottom))); foreach (var i in Nav.Pinned) list.Children.Add(Row(i, true)); }
        var say = k.Two("", ""); bpm = say; say.HorizontalAlignment = HorizontalAlignment.Center; if (m == 2) pulse = say; else { var v = new StackPanel(); v.Children.Add(k.SmallMirror(Ui.Pulse(PulseSize.Tiny), 44)); say.Margin = new Thickness(0, 3, 0, 0); v.Children.Add(say); pulse = v; }
        beat = new Press(Part.Act, pulse, () => Shell.Go("heart"), "Heart") { Padding = new Thickness(5, m == 2 ? 0 : 2, 5, m == 2 ? 2 : 6), ToolTip = "Open Heart" }; foot.Children.Add(beat); foot.Children.Add(Row(Nav.Settings, false)); said = -1; Light();
    }
    Press Row(NavItem i, bool pin)
    {
        var low = mode > 0; double size = pin ? low ? 24 : 26 : low ? 30 : 36, tall = pin ? low ? 29 : 34 : low ? 38 : 44; var name = k.Say(i.Title, pin ? 13.5 : 15, 8, wrap: true, line: pin ? 17 : 19); name.TextTrimming = TextTrimming.None; var pan = k.PanFor(i.Icon, pin ? "pinned" : i.Id, size); pan.Margin = new Thickness(pin ? 13 : 8 + (low ? 2 : 0), pin ? 3 : 3, pin ? 10 : 12, 3);
        var d = new DockPanel(); DockPanel.SetDock(pan, Dock.Left); d.Children.Add(pan); d.Children.Add(name); var p = k.Own((dc, r, s) =>
        {
            var c = Math.Min(22, r.Height / 2); if (s.On) { SlumberSkin.Under(dc, r, c, 3, 5, SlumberSkin.A(k.Shady, 0.27)); SlumberSkin.Box(dc, r, c, Skin.B(k.T.Dark ? k.T.Selection : Colors.White)); SlumberSkin.Ring(dc, SlumberSkin.In(r, -2.5), c + 2.5, k.T.Accent, 2.5); } else if (s.Hover || s.Down) SlumberSkin.Box(dc, r, c, Skin.B(SlumberSkin.A(k.T.Dark ? k.T.Selection : Colors.White, s.Down ? 0.75 : 0.5))); if (s.Focus) SlumberSkin.Ring(dc, SlumberSkin.In(r, s.On ? 1.5 : -2), c, k.T.Ink, 2.5);
        }, d, () => Shell.Go(i.Route), i.Title); p.MinHeight = tall; p.Margin = new Thickness(0, 0, 0, mode == 2 ? 2 : low ? 3 : 4); if (i.Id == "settings") { p.ToolTip = "Settings (Ctrl+comma)"; p.Margin = default; }
        if (Tools.Find(i.Id) != null) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open", () => Shell.Go(i.Route)), Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } }; rows.Add((i, p, name)); return p;
    }
    void Light()
    {
        foreach (var (n, row, name) in rows) { var on = Nav.IsOn(n.Id == "settings" ? "settings" : n.Route, route); if (row.On != on) row.On = on; name.Foreground = Skin.B(on ? k.T.Accent : k.T.Ink); } if (beat != null) beat.Visibility = route is "home" or "heart" ? Visibility.Hidden : Visibility.Visible;      // those two have the big mirror
    }

    public override void Moved(string r) { route = r; Tray(); Light(); back.IsEnabled = Shell.CanGoBack; forward.IsEnabled = Shell.CanGoForward; if (rows.FirstOrDefault(x => x.row.On && x.nav.Id != "settings").row is { } on) Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, () => on.BringIntoView()); said = -1; Beat(); }
    public override void Beat()
    {
        back.IsEnabled = Shell.CanGoBack; forward.IsEnabled = Shell.CanGoForward; var b = Math.Round(Vitals.Bpm); if (b != said && bpm != null) { said = b; bpm.Inlines.Clear(); bpm.Inlines.Add(new System.Windows.Documents.Run($"{b:0}") { FontFamily = k.TitleFont, FontWeight = FontWeights.ExtraBold, Foreground = Skin.B(k.Beat(b)) }); bpm.Inlines.Add(new System.Windows.Documents.Run(" bpm, ")); bpm.Inlines.Add(new System.Windows.Documents.Run(Vitals.Word) { FontWeight = FontWeights.ExtraBold }); if (beat != null) AutomationProperties.SetName(beat, $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}"); }
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? k.Badge(alerts) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }
}
