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
using static Triage.App.Glass;

namespace Triage.App;

/// What a page lets the keyboard do: its rows, its numbers, its letters, and the words on the "You can" line. A page fills it as it's drawn.
public sealed class Deck
{
    public Rows? List; public int Cursor; public bool Wide;
    /// Which page of a list or of Home is showing, from 0, and what's opened inside it.
    public int Turn; public string Inside = "";
    public readonly Dictionary<int, Action> Digits = new(); public readonly Dictionary<string, Action> Letters = new(); public readonly List<(string key, string what, Action? act)> Help = new();
    public Action? Next, Prior, Escape;
    /// Fields that outlive a redraw.
    public readonly Dictionary<string, TextBox> Fields = new();
    public void Clear() { List = null; Wide = false; Digits.Clear(); Letters.Clear(); Help.Clear(); Next = Prior = Escape = null; }
    public Rows Rows() => List = new Rows(() => Cursor, i => Cursor = i);
}

/// The whole screen: the title line, the heart line, the page, a message line, search, what you can do, and the page keys.
public sealed class Terminal : ShellView
{
    static readonly string[] pageNames = { "Home", "Files", "Free Up Space", "Apps", "Hardware", "Tools", "Settings" };
    readonly Canvas desk = new() { ClipToBounds = true }; readonly Border letters = new();
    readonly PulseLine line = Ui.Pulse(PulseSize.Big); readonly Etch ticks; readonly Grid heart = new() { Background = Brushes.Transparent, Cursor = Cursors.Hand };
    Sheet? top, number, low, can; Border scan = new(); string route = "home", drawnTop = "", drawnNumber = "", drawnCan = "";
    int cols, rows, pulseRows, first, last; double x0, y0, squeeze; bool small, tiny, asking;
    (string text, string? action, Action? act) said; readonly DispatcherTimer quiet = new();
    static PhosphorSkin Me => Worn<PhosphorSkin>.Now;

    public Terminal(Shell shell) : base(shell)
    {
        Background = Ground.Under(Ink(Lit.Glass).Color); UseLayoutRounding = true;
        SetValue(TextBlock.LineHeightProperty, CH); SetValue(TextBlock.LineStackingStrategyProperty, LineStackingStrategy.BlockLineHeight);
        // the glass above the title line drags the window too: at full size that's the very top of the screen
        var edge = new Border { Height = CH, VerticalAlignment = VerticalAlignment.Top, Background = Brushes.Transparent }; Caption.Drag(edge, shell); Children.Add(edge);
        Children.Add(desk); Children.Add(new Border { BorderBrush = Ink(Lit.Quarter), BorderThickness = new Thickness(2), IsHitTestVisible = false });
        ticks = new Etch((dc, m) => { var rr = 60 / Math.Clamp(Vitals.Bpm, 35, 200); var n = Math.Max(1, Math.Round(m.ActualWidth / (140 * rr))); var per = m.ActualWidth / (n * rr); for (var x = 0.0; x < m.ActualWidth; x += per) dc.DrawRectangle(Ink(Lit.Quarter), null, new Rect(Math.Round(x), m.ActualHeight - 6, 2, 6)); });
        heart.Children.Add(ticks); heart.Children.Add(line); heart.MouseLeftButtonUp += (_, _) => Shell.Go("heart"); AutomationProperties.SetName(line, "Heart");
        Search = new SearchBox(shell, keys: false) { Height = CH }; if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box) { Aid.SetSign(box, ""); box.Padding = new Thickness(CW, 0, 0, 0); }
        if (Me.Glow && (Demo.On || RenderCapability.Tier >> 16 > 0)) letters.Effect = new System.Windows.Media.Effects.DropShadowEffect { Color = Me.Of(Lit.Normal), BlurRadius = 5, ShadowDepth = 0, Opacity = 0.3 };
        letters.Child = Host;
        desk.Children.Add(heart); desk.Children.Add(letters); desk.Children.Add(Search);
        scan = (Border)Me.Scanner(VisualTreeHelper.GetDpi(shell).DpiScaleX); Children.Add(scan);
        desk.SizeChanged += (_, _) => Lay();
        // what a thing is for shows on the message line the moment it's pointed at, not in a bubble
        AddHandler(ToolTipOpeningEvent, new ToolTipEventHandler((_, e) => { if (e.Source is FrameworkElement { ToolTip: string tip }) { e.Handled = true; Say(tip, null, null, 5); } }));
        quiet.Tick += (_, _) => { quiet.Stop(); said = default; Low(); };
        Unloaded += (_, _) => quiet.Stop();
    }

    double X(double c) => x0 + c * CW; double Y(double r) => y0 + r * CH;
    void Put(FrameworkElement e, double x, double y, double w, double h) { Canvas.SetLeft(e, x); Canvas.SetTop(e, y); e.Width = Math.Max(0, w); e.Height = Math.Max(0, h); if (e.Parent == null) desk.Children.Add(e); }
    /// Where the page's headline ends, for a question over it.
    public double Under(int r) => Y(first + r) + 0;
    /// The small layout: fewer than 104 columns or 31 rows.
    public bool Small => small;

    void Lay()
    {
        double w = desk.ActualWidth, h = desk.ActualHeight; if (w < 100 || h < 100) return;
        cols = (int)((w - 40) / CW); rows = (int)((h - 10) / CH); squeeze = Math.Clamp(rows * CH + 28 - h, 0, 12);
        small = cols < 104 || rows < 31; tiny = rows < 25;
        x0 = Math.Floor((w - cols * CW) / 2); y0 = Math.Floor((h - rows * CH + squeeze) / 2); pulseRows = tiny ? 3 : small ? 4 : 5; first = pulseRows + (tiny ? 1 : 2); last = rows - (tiny ? 5 : 7);
        heart.Children.Clear(); heart.Children.Add(ticks); heart.Children.Add(line);
        Put(heart, X(0), Y(1) + 2, (cols - 15) * CW - 10, pulseRows * CH - 8);
        Put(letters, X(0), Y(first), cols * CW, (last - first + 1) * CH);
        var at = Panel.GetZIndex(letters); drawnTop = drawnNumber = drawnCan = "";
        Top(); Number(); Low();
    }

    // MARK: The title line

    static Press Dark(string words, Action? act, string name) => new Press(Part.Caption, Line(1, new Word(words, Lit.Glass)), act, name) { Height = CH, Padding = new Thickness(0) };
    void Top()
    {
        var now = Vitals.Now; var n = Needs.Count; var title = Nav.TitleOf(route); var date = small ? $"{now:h:mm tt}" : $"{now:ddd MMM d}  {now:h:mm tt}"; var key = $"{title}|{date}|{n}|{Vitals.Computer}|{cols}|{Shell.WindowState}"; if (key == drawnTop) return; drawnTop = key;
        if (top != null) desk.Children.Remove(top); top = new Sheet(cols, 1) { Background = Ink(Lit.Normal) }; Caption.Drag(top, Shell);
        top.T(1, 0, new Word("TRIAGE", Lit.Glass));
        var who = Fit(Vitals.Computer, 20); var pc = Dark($"F12 {who}  ", null, $"{Vitals.Computer}. This PC, and your phones"); pc.Click += (_, _) => Computers(); computer = pc; var c = Math.Round((cols - who.Length - 6) * 0.45);         double end = cols - 1; foreach (var (what, sign) in new[] { (Caption.Do.Close, "[X]"), (Caption.Do.Maximize, "[+]"), (Caption.Do.Minimize, "[_]") }) { var b = Dark(sign, null, ""); b.Width = 3 * CW; b.Focusable = false; Caption.Wire(b, Shell, what); end -= 3; top.At(b, end, 0); }
        end -= 2; top.TR(end, 0, new Word(date, Lit.Glass)); end -= date.Length + 2;
        if (n > 0) { var words = $"! {n} alert{(n == 1 ? "" : "s")}"; top.At(Dark(words, () => Shell.Go("tool:alerts"), $"Alerts, {n} waiting"), end - words.Length, 0); }
        else top.At(Dark("! Alerts", () => Shell.Go("tool:alerts"), "Alerts"), end - 8, 0);
        c = Math.Min(c, end - 12 - who.Length - 8); top.T(9, 0, new Word(Fit(title, Math.Min(cols / 3 - 9, (int)c - 11)), Lit.Glass)); top.At(pc, c, 0); top.Mark((c + who.Length + 5) * CW, 0, CW, CH, (dc, _) => Glass.Sign(dc, "down", 0, 0, Me.Of(Lit.Glass)));
        Put(top, X(0), Y(0), cols * CW, CH);
    }
    FrameworkElement? computer;
    void Computers() { if (computer != null) Nav.Open(computer, Nav.Computers(Shell)); }

    void Number()
    {
        var b = Math.Round(Vitals.Bpm); var key = $"{b}|{Vitals.Word}|{cols}|{rows}"; if (key == drawnNumber) return; drawnNumber = key; ticks.InvalidateVisual();
        if (number != null) desk.Children.Remove(number); number = new Sheet(cols, pulseRows + 1) { IsHitTestVisible = false }; var n = $"{b:0}"; var times = !small && n.Length < 3 ? 3 : tiny ? 1 : 2; var c = cols - 13;
        number.Mark((cols - 15) * CW + 4, 0, 2, pulseRows * CH, (dc, m) => dc.DrawRectangle(Ink(Lit.Half), null, new Rect(0, 0, 2, m.Height)));
        number.Big(times == 1 ? cols - 9 : c, small ? tiny ? 1 : 1 : 1, n, times); var r = small ? 0 : 1; number.T(cols - 6, r, Half("Heart")); number.T(cols - Math.Max(6, Math.Min(12, Vitals.Word.Length)), r + 1, Bold(Vitals.Word)); number.T(cols - 6, r + 2, Half("bpm"));
        if (Vitals.Word.Length > 6) { number.Children.Clear(); number.Mark((cols - 15) * CW + 4, 0, 2, pulseRows * CH, (dc, m) => dc.DrawRectangle(Ink(Lit.Half), null, new Rect(0, 0, 2, m.Height))); number.Big(c, 0, n, 2); number.T(c + n.Length * 2 + 1, 1, Half("bpm")); number.T(c, 2, Bold(Vitals.Word)); }
        if (!tiny) number.HLine(0, pulseRows, cols, Lit.Half);
        AutomationProperties.SetName(number, $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}"); Put(number, X(0), Y(1), cols * CW, (pulseRows + 1) * CH);
    }

    // MARK: Messages, search, and the keys

    /// Rows from the bottom: the message, search, "You can", then the page keys.
    void Low()
    {
        if (cols == 0) return; if (low != null) desk.Children.Remove(low);
        var msg = tiny ? rows - 4 : rows - 6; low = new Sheet(cols, rows - msg) { ClipToBounds = false }; var r = 0;
        var pins = Nav.Pinned.Take(3).ToList();
        if (!tiny)
        {
            if (said.text != null) { var room = cols - (said.action != null ? said.action.Length + 6 : 0); var words = Fit(said.text, room); low.T(0, 0, Bold(words)); if (said.action != null) { var act = said.act; low.At(new Press(Part.Link, Line(1, Bold("U"), Plain(" " + said.action)), () => { Quiet(); act?.Invoke(); }, said.action) { Height = CH, Padding = new Thickness(0) }.Lamp(), words.Length + 2, 0); } }
            else if (small && !asking) Pins(low, 0, 0, pins);
            r = 1;
        }
        if (asking) { low.T(0, r, Half("Answer the question first. Search and the page keys come back after.")); Search!.Visibility = Visibility.Collapsed; }
        else if (tiny && said.text != null) { low.T(0, r, Bold(Fit(said.text, cols - 8))); if (said.action != null) { var act = said.act; low.At(new Press(Part.Link, Line(1, Bold("U"), Plain(" " + said.action)), () => { Quiet(); act?.Invoke(); }, said.action) { Height = CH, Padding = new Thickness(0) }.Lamp(), cols - said.action.Length - 2, r); } Search!.Visibility = Visibility.Collapsed; }
        else
        {
            low.T(0, r, Half("Search or command "), Bold("/")); Search!.Visibility = Visibility.Visible; var wide = small ? 0 : pins.Sum(p => p.Title.Length + 5) + 2;
            Put(Search, X(20), Y(msg + r) - Math.Min(6, squeeze), Math.Max(24, cols - 20 - wide - (small ? 0 : 2)) * CW, CH);
            if (!small) Pins(low, cols - wide + 2, r, pins);
        }
        r += 2; var lift = Math.Min(6, squeeze); double y = r * CH + (tiny ? 4 : 14) - squeeze + lift;
        // the page keys: equal, or as wide as their names when there's less room
        var shown = Nav.All.Select((i, k) => (item: i, k)).Append((item: Nav.Settings, k: Nav.All.Length)).Where(i => i.k == 0 || i.k == Nav.All.Length || HomePage.Shown("rail." + i.item.Id)).ToList();
        var equal = Math.Floor((cols * CW - (shown.Count - 1) * 6 - 6) / shown.Count); var even = equal >= 13 * CW + 8; var spare = (cols * CW - (shown.Count - 1) * 6 - shown.Sum(i => pageNames[i.k].Length) * CW) / shown.Count; double x = 0;
        foreach (var (i, k) in shown)
        {
            var name = pageNames[k]; var on = Nav.IsOn(i.Route, route); var w = even ? equal + (equal < 15 * CW ? i.Id == "space" ? shown.Count - 1 : -1 : 0) : i.Id == "settings" ? cols * CW - x : Math.Floor(name.Length * CW + spare); if (even && k == 4) x += 6;
            var s = new Sheet(20, 2); if (tiny) s.Put(Line(1, Plain(name)), even ? 5 : Math.Floor((w - 4 - name.Length * CW) / 2), 5); else { s.Put(Line(1, Half($"F{k + 1}")), even ? 5 : Math.Min(9, Math.Floor((w - 4 - name.Length * CW) / 2)), 1); s.Put(Line(1, asking ? Half(name) : Plain(name)), even ? 5 : Math.Min(9, Math.Floor((w - 4 - name.Length * CW) / 2)), 1 + CH); }
            var frame = new Border { BorderThickness = new Thickness(2), Child = s, ClipToBounds = true }; var route1 = i.Route;
            var key = new Press(Part.Tile, frame, () => Shell.Go(route1), name) { On = on, IsEnabled = !asking, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch };
            void Show(State st) { var l = !asking && (st.On || st.Hover || st.Down || st.Focus); frame.BorderBrush = Ink(asking ? Lit.Quarter : l ? st.Down ? Lit.Bold : Lit.Normal : Lit.Half); frame.Background = l ? Ink(st.Down ? Lit.Bold : Lit.Normal) : null; Light(s, l); }
            key.Changed += Show; Show(key.State); low.Put(key, x, y, w, tiny ? CH + 10 : 2 * CH + 8); x += w + 6;
        }
        Put(low, X(0), Y(msg) - lift, cols * CW, (rows - msg) * CH); drawnCan = ""; Can();
    }
    void Pins(Sheet s, double c, int r, List<NavItem> pins)
    {
        foreach (var (p, i) in pins.Select((p, i) => (p, i)))
        {
            var go = p.Route; var b = new Press(Part.Link, Line(1, Bold($"F{i + 9}"), Plain(" " + p.Title)), () => Shell.Go(go), p.Title) { Height = CH, Padding = new Thickness(0), ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(p.Id, false); Shell.Rebuild(); }) } } }.Lamp();
            s.At(b, c, r); c += p.Title.Length + 3 + (i > 0 ? 1 : 0) + 2;
        }
    }

    /// "You can  SPACE Tick  U Undo": only what works now, and all of it can be clicked.
    void Can()
    {
        var deck = Me.deck; var l = new List<(string key, string what, Action? act)>();
        if (asking) l.AddRange(answers); else
        {
            l.AddRange(deck.Help.Count > 0 ? deck.Help : new() { ("TAB", "Next", null), ("RETURN", "Choose", null), ("PgDn", "More", () => Turn(1)) });
            if (Shell.CanUndo) l.Add(("U", "Undo", Shell.Undo)); if (deck.Escape != null || Shell.CanGoBack) l.Add(("ESC", "Go back", () => { if (deck.Escape is { } e) e(); else Shell.GoBack(); })); l.Add(("/", "Search", () => Search?.FocusBox())); l.Add(("?", "Help", () => Help.Show(Shell)));
        }
        var key = string.Join("|", l.Select(h => h.key + h.what)) + cols + asking; if (key == drawnCan) return; drawnCan = key;
        // too many: the ones in the middle go, never Help
        int Width(int gap) => 9 + l.Sum(h => (h.key is "ud" or "lr" ? 2 : h.key.Length) + 1 + h.what.Length) + (l.Count - 1) * gap;
        while (l.Count > 2 && Width(2) > cols) { var out_ = l.FindIndex(h => h.key == "/"); if (out_ < 0) out_ = l.FindIndex(h => h.key == "ESC" && l.Count > 4); l.RemoveAt(out_ >= 0 ? out_ : l.Count - 2); }
        var gap = Width(3) <= cols ? 3 : 2; if (can != null) desk.Children.Remove(can); can = new Sheet(cols, 1); can.T(0, 0, Half("You can")); double c = 9;
        foreach (var (k, what, act) in l)
        {
            var arrows = k is "ud" or "lr"; var n = (arrows ? 2 : k.Length) + 1 + what.Length;
            if (arrows) { can.Sign(c, 0, k == "ud" ? "arrowup" : "arrowleft", Lit.Bold); can.Sign(c + 1, 0, k == "ud" ? "arrowdown" : "arrowright", Lit.Bold); can.T(c + 3, 0, what); }
            else if (act == null) can.T(c, 0, Bold(k), Plain(" " + what)); else can.At(new Press(Part.Link, Line(1, Bold(k), Plain(" " + what)), act, what) { Height = CH, Padding = new Thickness(0), Focusable = false }.Lamp(), c, 0);
            c += n + gap;
        }
        Put(can, X(0), Y(rows - 4 + (tiny ? 1 : 0)) - Math.Min(6, squeeze), cols * CW, CH);
    }
    /// The page was drawn again: the keys may be different.
    public void Again() => Dispatcher.BeginInvoke(DispatcherPriority.Loaded, Can);

    // MARK: A question is up

    List<(string, string, Action?)> answers = new();
    public void Ask(List<(string key, string what, Action? act)>? l) { asking = l != null; answers = l ?? new(); Low(); }

    public override bool Message(string text, string? action, Action? act) { Say(text, action, act, action != null ? 10 : 6); return true; }
    void Say(string text, string? action, Action? act, double seconds) { said = (text, action, act); quiet.Stop(); quiet.Interval = TimeSpan.FromSeconds(seconds); if (!Demo.On) quiet.Start(); Low(); if (low != null) AutomationProperties.SetLiveSetting(low, AutomationLiveSetting.Polite); }      // not drawn yet: it says it then
    public override void Undone() { if (said.action != null) Quiet(); }
    void Quiet() { quiet.Stop(); said = default; Low(); }

    // MARK: The window's news

    public override void Moved(string r)
    {
        if (r != route) { said = Demo.On ? default : said; if (r != "search") Leave(); if (Nav.IsFiles(r)) Dispatcher.BeginInvoke(DispatcherPriority.Input, () => { if (Nav.IsFiles(route) && !Host.IsKeyboardFocusWithin && Keyboard.FocusedElement is not TextBoxBase) Ui.Find<Border>(Host, b => b.Focusable && AutomationProperties.GetName(b).StartsWith("Files in "))?.Focus(); }); }      // the arrows work in the list at once
        if (Shell.Page is { } page) Me.Shown(page);
        route = r; var paper = r == "tool:pdf"; scan.Visibility = paper ? Visibility.Collapsed : Visibility.Visible;
        Top(); Low(); Again();
    }
    /// Out of the search box and off the keys around the page, so the page's own letters and arrows work again.
    void Leave() { if (IsKeyboardFocusWithin && !Host.IsKeyboardFocusWithin) Shell.Rest(); }
    public override void Beat() { if (cols == 0) return; Top(); Number(); Can(); }

    // MARK: The keyboard

    string typed = ""; readonly DispatcherTimer wait = new() { Interval = TimeSpan.FromMilliseconds(600) }; bool waits;
    void Digit(int d)
    {
        var digits = Me.deck.Digits; typed += d; var n = int.Parse(typed);
        void Run() { wait.Stop(); var k = typed; typed = ""; if (int.TryParse(k, out var v) && digits.TryGetValue(v, out var a)) a(); }
        if (!waits) { waits = true; wait.Tick += (_, _) => { wait.Stop(); var k = typed; typed = ""; if (int.TryParse(k, out var v) && Me.deck.Digits.TryGetValue(v, out var a)) a(); }; }
        if (typed.Length >= 2 || !digits.Keys.Any(k => k >= 10 && k / 10 == n)) Run(); else { wait.Stop(); wait.Start(); }
    }

    bool Turn(int by)
    {
        if ((by > 0 ? Me.deck.Next : Me.deck.Prior) is { } go) { go(); return true; }
        if (Ui.Find<ScrollViewer>(Host, s => s.IsVisible && s.ScrollableHeight > 0 && s.ActualWidth > 30 * CW) is not { } v) return false;
        var step = Math.Max(1, Math.Floor(v.ViewportHeight / CH) - 1) * CH; v.ScrollToVerticalOffset(v.VerticalOffset + by * step); return true;
    }

    /// Passes a key on to the page as if it had been another one (R is F2 in Files).
    void As(Key k)
    {
        var to = Keyboard.FocusedElement as UIElement; if (to == null || PresentationSource.FromVisual(to) is not { } src) return;
        to.RaiseEvent(new KeyEventArgs(Keyboard.PrimaryDevice, src, 0, k) { RoutedEvent = Keyboard.KeyDownEvent });
    }

    public override bool Typed(KeyEventArgs e)
    {
        var ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0; var alt = (Keyboard.Modifiers & ModifierKeys.Alt) != 0; var shift = (Keyboard.Modifiers & ModifierKeys.Shift) != 0; var k = e.Key == System.Windows.Input.Key.System ? e.SystemKey : e.Key; var on = Keyboard.FocusedElement; var deck = Me.deck;
        if (alt) return false;
        if (!ctrl && k is >= System.Windows.Input.Key.F1 and <= System.Windows.Input.Key.F8) { var n = k - System.Windows.Input.Key.F1; if (n > Nav.All.Length) return false; Leave(); Shell.Go(n == Nav.All.Length ? "settings" : Nav.All[n].Route); return true; }
        if (!ctrl && k is >= System.Windows.Input.Key.F9 and <= System.Windows.Input.Key.F11) { var p = Nav.Pinned; var n = k - System.Windows.Input.Key.F9; if (n < p.Count) Shell.Go(p[n].Route); return true; }
        if (!ctrl && k == System.Windows.Input.Key.F12) { Computers(); return true; }
        if (ctrl && k == System.Windows.Input.Key.D1 + Nav.All.Length) { Shell.Go("settings"); return true; }
        if (ctrl || on is TextBoxBase or PasswordBox or ComboBox or ComboBoxItem or MenuItem or System.Windows.Controls.InkCanvas) return false;
        if (k == System.Windows.Input.Key.OemQuestion) { if (shift) Help.Show(Shell); else Search?.FocusBox(); return true; }
        if (shift && k == System.Windows.Input.Key.D1) { Shell.Go("tool:alerts"); return true; }
        if (!shift && k is >= System.Windows.Input.Key.D0 and <= System.Windows.Input.Key.D9 && deck.Digits.Count > 0) { Digit(k - System.Windows.Input.Key.D0); return true; }
        if (!shift && k is >= System.Windows.Input.Key.NumPad0 and <= System.Windows.Input.Key.NumPad9 && deck.Digits.Count > 0) { Digit(k - System.Windows.Input.Key.NumPad0); return true; }
        if (k == System.Windows.Input.Key.Escape) { if (deck.Escape is { } back) { back(); return true; } if (Shell.CanGoBack) { Shell.GoBack(); return true; } return false; }
        if (k is System.Windows.Input.Key.PageDown or System.Windows.Input.Key.PageUp && on is not Slider) return Turn(k == System.Windows.Input.Key.PageDown ? 1 : -1);
        if (PhosphorSkin.LetterOf(e) is { } letter)
        {
            if (letter == "U" && Shell.CanUndo) { Shell.Undo(); return true; }
            if (deck.Letters.TryGetValue(letter, out var act)) { act(); return true; }
            return PhosphorSkin.Type(Host, letter);
        }
        if (deck.List is not { Count: > 0 } list || on is Slider || on is Press and not LitRow) return false;
        switch (k)
        {
            case System.Windows.Input.Key.Down or System.Windows.Input.Key.Right: if (!list.Move(1)) deck.Next?.Invoke(); return true;
            case System.Windows.Input.Key.Up or System.Windows.Input.Key.Left: if (!list.Move(-1)) deck.Prior?.Invoke(); return true;
            case System.Windows.Input.Key.Enter: list.Now?.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, list.Now)); return true;
            case System.Windows.Input.Key.Space: if (list.Now is { } row) { if (row.Space != null) row.Space(); else row.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, row)); } return true;
        }
        return false;
    }
    internal void PassOn(Key k) => As(k);
}
