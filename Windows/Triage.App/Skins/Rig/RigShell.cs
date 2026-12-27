using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

public sealed partial class RigSkin
{
    public override ShellView MakeShell(Shell shell) => new RigShell(shell, this);
}

/// The window: one line with the computer, search, the heart, and the bell; the tabs; the page; and the line at the foot that says what
/// each button does here, for whatever is in the player's hands.
sealed class RigShell : ShellView
{
    readonly RigSkin k; readonly Fit tabs; readonly Border middle = new(), count = new() { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, IsHitTestVisible = false }, left = new();
    readonly StackPanel hints = new() { Orientation = Orientation.Horizontal }; readonly Press bell; readonly Border ring;
    TextBlock? bpm, word; string route = "home", drawn = ""; int alerts = -1;
    (string text, string? action, Action? act) said; DispatcherTimer? quiet;

    /// What was used last: "pad" or "keys". The mouse changes nothing, so the line never jumps.
    public static string Hands { get; private set; } = Demo.On ? "pad" : "keys";
    public static void Used(string hands)
    {
        var want = Store.Str("rig.hints") is ("pad" or "keys") and var fixedTo ? fixedTo : hands; if (want == Hands) return;
        Hands = want; if (TriageApplication.Current?.Main?.View is RigShell s) { s.tabs.Again(); s.Foot(); }
    }

    public RigShell(Shell shell, RigSkin skin) : base(shell)
    {
        k = skin; if (Store.Str("rig.hints") is ("pad" or "keys") and var own) Hands = own; var g = RigSkin.Grow;
        foreach (var h in new[] { 44 * g, 46 * g, 0, 38 * g }) RowDefinitions.Add(new RowDefinition { Height = h == 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(h) });
        Children.Add(new Box { Part = Part.Page }.Also(b => SetRowSpan(b, 4)));

        var top = new DockPanel { Background = Brushes.Transparent }; Caption.Drag(top, shell);
        void Put(FrameworkElement e, Dock at, double l = 0, double r = 0) { e.Margin = new Thickness(l, 0, r, 0); if (e.VerticalAlignment == VerticalAlignment.Stretch) e.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(e, at); top.Children.Add(e); }
        Put(Ui.H(0, Cap(shell, Caption.Do.Minimize), Cap(shell, Caption.Do.Maximize), Cap(shell, Caption.Do.Close)), Dock.Right);
        Put(k.Bare("help", () => Help.Show(shell), "Help (F1)", 16), Dock.Right, 4, 8);
        bell = k.Bare("alerts", () => shell.Go("tool:alerts"), "Alerts", 16); Put(new Grid { Children = { bell, count }, VerticalAlignment = VerticalAlignment.Center }, Dock.Right, 8);
        Put(middle, Dock.Right, 14);
        Put(Mark(24, k.T.Accent), Dock.Left, 14);
        var who = new Press(Part.Link, Ui.H(8, Ui.Lbl(Vitals.Computer, 13, FontWeights.Bold), k.Icon("down", 9, null).Also(i => i.Width = i.Height = 14)), null, $"{Vitals.Computer}. This PC, and your phones") { Height = 32 * g }; who.Click += (_, _) => Nav.Open(who, Nav.Computers(shell)); Put(who, Dock.Left, 10);
        // search: a plate with no edge until you're in it
        Search = new SearchBox(shell) { VerticalAlignment = VerticalAlignment.Center }; ring = new Border { Background = Skin.B(k.T.Surface), CornerRadius = new CornerRadius(4), BorderThickness = new Thickness(3), BorderBrush = Brushes.Transparent, Height = 32 * g }; Search.Children.Insert(0, ring);
        if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box) { box.BorderThickness = new Thickness(0); box.MinHeight = 0; box.Height = 32 * g; box.Padding = new Thickness(10, 0, 10, 0); box.IsKeyboardFocusedChanged += (_, _) => ring.BorderBrush = box.IsKeyboardFocused ? Skin.B(k.T.Accent) : Brushes.Transparent; }
        if (Search.Children.OfType<TextBlock>().FirstOrDefault() is { } was) { was.Opacity = 0; var key = Key("Ctrl K"); key.HorizontalAlignment = HorizontalAlignment.Right; key.Margin = new Thickness(0, 0, 10, 0); key.IsHitTestVisible = false; key.SetBinding(VisibilityProperty, new Binding("Visibility") { Source = was }); Search.Children.Add(key); }
        var hold = new Grid { Margin = new Thickness(10, 0, 0, 0) }; hold.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = 400 * g, Width = new GridLength(1000, GridUnitType.Star) }); hold.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) }); hold.Children.Add(Search); top.Children.Add(hold);
        Children.Add(top);

        tabs = new Fit(6, Tabs) { Margin = new Thickness(0, 0, 0, 2) }; KeyboardNavigation.SetDirectionalNavigation(tabs, KeyboardNavigationMode.Contained); SetRow(tabs, 1); Children.Add(tabs);
        SetRow(Host, 2); Children.Add(Host);
        var foot = new DockPanel { Margin = new Thickness(16, 0, 16, 0) }; hints.VerticalAlignment = left.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(hints, Dock.Right); foot.Children.Add(hints); foot.Children.Add(left); SetRow(foot, 3); Children.Add(foot);

        PreviewKeyDown += (_, _) => Used("keys");
        KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape && !e.Handled && Shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; Shell.GoBack(); } };
        SizeChanged += (_, e) => { if (e.WidthChanged) Middle(); };
    }

    // MARK: Small drawings

    internal static FrameworkElement Mark(double size, Color light) => new Sketch(size, 64, 64,
        new("M10 6h44a7 7 0 0 1 7 7v31a7 7 0 0 1-7 7H10a7 7 0 0 1-7-7V13a7 7 0 0 1 7-7z M18 54h28v3a2 2 0 0 1-2 2H20a2 2 0 0 1-2-2z", 0, Look.C(0xF6F3EC)),
        new("M13.5 12.5Q32 10.5 50.5 12.5Q54.3 13 54.7 16.5Q55.6 28.5 54.7 40.5Q54.3 44 50.5 44.5Q32 46.5 13.5 44.5Q9.7 44 9.3 40.5Q8.4 28.5 9.3 16.5Q9.7 13 13.5 12.5z", 0, Look.C(0x1A1D1F)),
        new("M11.2 32.5H21L23.5 29.5 26 32.5 28 35 32 17 36 40.5 38.3 32.5H41.5Q44.5 25.5 47.5 32.5H52.8", 4, light));
    static string Dot(double x, double y, double r) => FormattableString.Invariant($"M{x - r} {y}a{r} {r} 0 1 0 {2 * r} 0a{r} {r} 0 1 0 {-2 * r} 0z");
    /// Which of the four buttons, by where it sits, so it's true on any controller.
    internal static FrameworkElement Pad(char which, double size = 22) => new Sketch(size, 24, 24, new (char at, double x, double y)[] { ('n', 12, 5), ('e', 19, 12), ('s', 12, 19), ('w', 5, 12) }.Select(p => p.at == which ? new Sketch.Stroke(Dot(p.x, p.y, 4.3)) : new Sketch.Stroke(Dot(p.x, p.y, 2.6), 1.4, null, 0.75)).ToArray());
    static FrameworkElement MenuPad() => new Sketch(22, 24, 24, new(Dot(12, 12, 10), 1.6), new("M7.5 8.5h9M7.5 12h9M7.5 15.5h9", 1.8));
    FrameworkElement Bump(string side) => new Grid { Width = 30, Height = 21, VerticalAlignment = VerticalAlignment.Center, Children = {
        new Sketch(30, 30, 21, new Sketch.Stroke(side == "L" ? "M7 1.5H26.5A2.5 2.5 0 0 1 29 4V16.5A2.5 2.5 0 0 1 26.5 19H3.5A2.5 2.5 0 0 1 1 16.5V7.5A6 6 0 0 1 7 1.5z" : "M23 1.5H3.5A2.5 2.5 0 0 0 1 4V16.5A2.5 2.5 0 0 0 3.5 19H26.5A2.5 2.5 0 0 0 29 16.5V7.5A6 6 0 0 0 23 1.5z", 1.6, k.T.Dim)),
        new TextBlock { Text = side, FontFamily = k.Font, FontSize = 14, FontWeight = FontWeights.Bold, Foreground = Skin.B(k.T.Dim), LineHeight = 14, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 0, 1) } } };
    /// A key on a keyboard.
    internal static Border Key(string text)
    {
        var t = Skin.Current.T; return new Border { BorderBrush = Skin.B(t.Edge), BorderThickness = new Thickness(1.5, 1.5, 1.5, 3), CornerRadius = new CornerRadius(4), Padding = new Thickness(6, 0, 6, 0), Height = 24 * RigSkin.Grow, VerticalAlignment = VerticalAlignment.Center,
            Child = new TextBlock { Text = text, FontSize = 14 * Look.TextScale, FontWeight = FontWeights.Bold, Foreground = Skin.B(t.Ink), VerticalAlignment = VerticalAlignment.Center } };
    }
    internal static Press Cap(Window w, Caption.Do what)
    {
        var path = what switch { Caption.Do.Close => "M1.5 1.5l9 9M10.5 1.5l-9 9", Caption.Do.Minimize => "M1 6.5h10", _ => w.WindowState == WindowState.Maximized ? "M1.5 3.5h7v7h-7zM3.5 3.5v-2h7v7h-2" : "M1.5 1.5h9v9h-9z" };
        var b = new Press(what == Caption.Do.Close ? Part.CaptionClose : Part.Caption, new Sketch(12, 12, 12, new Sketch.Stroke(path, 1.5))) { Width = 46, Height = 44, Focusable = false, Cursor = Cursors.Arrow }; Caption.Wire(b, w, what); return b;
    }

    // MARK: The tabs

    /// 0: everything, with room around it. 1: closer. 2: pinned tools as pictures. 3: tighter. 4 and 5: smaller words, for a small window with large text.
    FrameworkElement Tabs(int step)
    {
        var tight = Math.Max(0, step - 1); var side = step == 0 ? 14 : 8;
        var d = new DockPanel { Margin = new Thickness(side, 0, side, 0), LastChildFill = false }; double pad = step switch { 0 => 12, 1 or 2 => 9, 3 => 7, _ => 5 }, size = (tight == 0 ? 18 : 17) * Look.TextScale * (step switch { 4 => 0.88, 5 => 0.76, _ => 1 });
        void Put(FrameworkElement e, Dock at) { DockPanel.SetDock(e, at); d.Children.Add(e); }
        Border Cut() => new() { Width = 2, Height = 22, Background = Skin.B(k.T.Track), Margin = new Thickness(tight == 0 ? 10 : 5, 0, tight == 0 ? 10 : 5, 0), VerticalAlignment = VerticalAlignment.Center };
        FrameworkElement Tab(NavItem i, bool pin)
        {
            var on = Nav.IsOn(i.Route, route); var bare = pin && tight > 0; var t = Ui.Lbl(i.Title, 13, on ? FontWeights.Bold : FontWeights.Medium); t.FontSize = size; t.LineHeight = double.NaN;
            var b = new Press(on ? Part.Main : Part.Link, bare ? k.Icon(i.Icon, 12, null) : pin ? Ui.H(8, k.Icon(i.Icon, 12, null), t) : t, () => Shell.Go(i.Route), i.Title) { Height = 38 * RigSkin.Grow, Padding = new Thickness(pad, 0, pad, 0), Margin = new Thickness(0, 0, tight == 0 ? 2 : 0, 0), VerticalAlignment = VerticalAlignment.Center, ToolTip = bare ? i.Title : null };
            if (Tools.Find(i.Id) != null) b.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } };
            return b;
        }
        if (step < 3) { var l = Bump("L"); l.Margin = new Thickness(tight == 0 ? 6 : 4, 0, tight == 0 ? 8 : 4, 0); l.Visibility = Hands == "pad" && !Nav.IsFiles(route) ? Visibility.Visible : Visibility.Hidden; Put(l, Dock.Left); var r = Bump("R"); r.Margin = new Thickness(tight == 0 ? 8 : 4, 0, tight == 0 ? 6 : 4, 0); r.Visibility = l.Visibility; Put(r, Dock.Right); }
        foreach (var i in Nav.Main) Put(Tab(i, false), Dock.Left);
        var pins = Nav.Pinned; if (pins.Count > 0) { Put(Cut(), Dock.Left); foreach (var i in pins) Put(Tab(i, true), Dock.Left); }
        Put(Tab(Nav.Settings, false), Dock.Right); Put(Cut(), Dock.Right);
        return d;
    }

    // MARK: The heart in the title bar

    void Middle()
    {
        var wide = ActualWidth is 0 or > 1000; var home = route is "home" or "heart"; var key = $"{home}{wide}"; if (key == drawn) return; drawn = key; bpm = word = null;
        if (home) { middle.Child = wide ? Ui.T($"On for {Vitals.Span(Vitals.Uptime)}", 11, color: Skin.B(k.T.Dim)) : null; return; }
        bpm = Ui.Lbl("", 16, FontWeights.Bold); word = Ui.Lbl("", 11); word.Foreground = Skin.B(k.T.Dim); var row = Ui.H(10);
        if (wide) row.Children.Add(Ui.Pulse(PulseSize.Rule).Also(p => { p.Width = 150; p.Height = 32; })); row.Children.Add(bpm); row.Children.Add(word);
        middle.Child = new Press(Part.Link, row, () => Shell.Go("heart"), "Open Heart") { Height = 36, ToolTip = "Open Heart", Padding = new Thickness(6, 0, 6, 0) };
    }

    // MARK: The line at the foot

    static string Tip(string route) => route switch
    {
        "home" or "heart" or "hardware" => "The thin line on a row of blocks is where Triage speaks up.",
        "clean" => "Your own files go to the Recycle Bin first, so you can undo it. Emptying the bin is for good.",
        "apps" => "Quit asks an app to close the normal way, so you can save first.",
        "utilities" => "Pinned tools sit at the top of every page.",
        "settings" or "settings:appearance" => "Triage lightens a dark color a little, so words stay easy to read.", _ => "",
    };
    /// The page's own sentence, when it has one.
    internal void Say()
    {
        if (said.text != null) return;
        var t = Nav.IsFiles(route) ? (Shell.Page as FilesPage)?.Summary ?? "" : Tip(route); if (t.Length == 0) k.Notes.TryGetValue(Nav.TitleOf(route), out t!);
        if (route == "home" && ActualWidth is > 0 and <= 1000) t = "Scroll for screen time, downloads, and recent files.";
        if (left.Child is TextBlock was && was.Text == t) return;
        left.Child = Ui.T(t ?? "", 11, color: Skin.B(k.T.Dim)).Also(x => { x.ToolTip = t is { Length: > 0 } ? t : null; x.Margin = new Thickness(2, 0, 20, 0); });
    }

    void Foot()
    {
        hints.Children.Clear(); var pad = Hands == "pad"; var files = Nav.IsFiles(route); if (Demo.On && files) pad = false;
        void Hint(FrameworkElement sign, string say, Action? act = null)
        {
            var row = Ui.H(8, sign, Ui.Lbl(say, 11, FontWeights.Medium));
            hints.Children.Add(act == null ? new Border { Child = row, Margin = new Thickness(hints.Children.Count > 0 ? 22 : 0, 0, 0, 0) } : new Press(Part.Link, row, act, say) { Height = 30 * RigSkin.Grow, Padding = new Thickness(6, 0, 6, 0), Margin = new Thickness(hints.Children.Count > 0 ? 16 : -6, 0, -6, 0), Focusable = false });
        }
        Action back = Shell.GoBack; void Find() => Search?.FocusBox();
        if (files && !pad) { Hint(Key("Enter"), "Open"); Hint(Key("Space"), "Preview"); Hint(Key("Del"), "Recycle Bin"); if (Shell.CanGoBack || Demo.On) Hint(Key("Esc"), "Back", back); return; }
        if (route == "clean") { Hint(pad ? Pad('s') : Key("Space"), "Tick or untick"); if (pad && Shell.Page is CleanPage { CanClear: true } c) Hint(Pad('w'), c.ButtonText, c.ClearPicked); }
        else Hint(pad ? Pad('s') : Key("Enter"), "Open");
        if (Shell.CanGoBack && route != "home") Hint(pad ? Pad('e') : Key("Esc"), "Back", back);
        if (Shell.CanGoForward) Hint(Key("Alt →"), "Forward", Shell.GoForward);
        Hint(pad ? Pad('n') : Key("Ctrl K"), "Search", Find); if (route != "clean") Hint(pad ? MenuPad() : Key("Shift F10"), "More");
    }

    public override bool Message(string text, string? action, Action? act)
    {
        said = (text, action, act); quiet?.Stop();
        var row = Ui.H(10, k.Icon(text.Contains("Recycle Bin") ? "trash" : "check", 12, null), Ui.T(text, 11).Also(t => { t.VerticalAlignment = VerticalAlignment.Center; t.MaxWidth = Math.Max(200, ActualWidth - 620); t.ToolTip = text; AutomationProperties.SetLiveSetting(t, AutomationLiveSetting.Polite); }));
        if (action != null)
        {
            row.Children.Add(new Press(Part.Other, Ui.H(7, k.Icon("undo", 11, null), Ui.Lbl(action, 11, FontWeights.Bold)), () => { Done(); act?.Invoke(); }, action) { Height = 28 * RigSkin.Grow, Padding = new Thickness(12, 0, 12, 0), Margin = new Thickness(12, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center });
            row.Children.Add(Key("Ctrl Z").Also(x => x.Margin = new Thickness(12, 0, 0, 0)));
        }
        left.Child = row; quiet = new DispatcherTimer { Interval = TimeSpan.FromSeconds(action != null ? 10 : 6) }; quiet.Tick += (_, _) => { if (row.IsMouseOver || row.IsKeyboardFocusWithin) return; Done(); }; quiet.Start();
        return true;
    }
    void Done() { quiet?.Stop(); said = default; left.Child = null; Say(); }

    public override void Moved(string r) { route = r; Middle(); tabs.Again(); Foot(); Say(); Beat(); }
    public override void Beat()
    {
        k.Follow(); if (bpm != null) { bpm.Text = $"{Vitals.Bpm:0} bpm"; word!.Text = Vitals.Word; word.FontWeight = BpmWord.Level(Vitals.Bpm) > 0 ? FontWeights.Bold : FontWeights.Medium; }
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? new Border { Child = k.Badge(alerts), CornerRadius = new CornerRadius(11), Background = Skin.B(k.T.Bg), Padding = new Thickness(2), Margin = new Thickness(0, -1, -2, 0) } : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
        Say();
    }
}
