using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace Triage.App;

public sealed partial class UlmSkin
{
    public override ShellView MakeShell(Shell shell) => new UlmShell(shell, this);

    // MARK: The glass: the scale with its needle, and the paper

    /// 40 to 180 beats a minute with one orange needle, and the three zones under it. `tiny`: no zones, a mark every five.
    internal sealed class Scale : FrameworkElement
    {
        readonly UlmSkin k; readonly bool tiny; readonly Rectangle2 needle; int level = -1; double at = double.NaN;
        sealed class Rectangle2 : FrameworkElement { readonly Color c; public double Top, Low; public readonly TranslateTransform Go = new(); public Rectangle2(Color c) { this.c = c; IsHitTestVisible = false; RenderTransform = Go; } protected override void OnRender(DrawingContext dc) => dc.DrawRectangle(B(c), null, new Rect(-1, Top, 2, Math.Max(0, Low - Top))); }
        public Scale(UlmSkin k, bool tiny)
        {
            this.k = k; this.tiny = tiny; IsHitTestVisible = false; needle = new Rectangle2(k.Needle); AddVisualChild(needle); Loaded += (_, _) => { Monitor.Shared.Ticked -= Read; Monitor.Shared.Ticked += Read; Tick(); }; Unloaded += (_, _) => Monitor.Shared.Ticked -= Read; SizeChanged += (_, _) => { at = double.NaN; Tick(); };
        }
        protected override int VisualChildrenCount => 1; protected override Visual GetVisualChild(int i) => needle;
        protected override Size MeasureOverride(Size a) { needle.Measure(a); return new Size(double.IsInfinity(a.Width) ? 560 : a.Width, double.IsInfinity(a.Height) ? 92 : a.Height); }
        protected override Size ArrangeOverride(Size f) { needle.Arrange(new Rect(f)); return f; }
        double Fs => (tiny ? 12 : 13) * Math.Min(1.3, Big); double Y0 => Fs + 9; double X(double v) => (Math.Clamp(v, 40, 180) - 40) / 140 * ActualWidth;
        /// A reading comes in on a thread of its own; the needle moves on the window's.
        void Read() => Dispatcher.BeginInvoke(Tick, System.Windows.Threading.DispatcherPriority.Background);
        void Tick()
        {
            if (ActualWidth <= 0) return; var l = BpmWord.Level(Vitals.Bpm); if (l != level) { level = l; InvalidateVisual(); } var x = Math.Round(X(Vitals.Bpm)); needle.Top = Fs + 3; needle.Low = tiny ? Math.Min(ActualHeight, Y0 + 18) : Y0 + 36; if (x == at) return; var first = double.IsNaN(at); at = x; needle.InvalidateVisual();
            if (first || !k.Animates) { needle.Go.BeginAnimation(TranslateTransform.XProperty, null); needle.Go.X = x; } else needle.Go.BeginAnimation(TranslateTransform.XProperty, new DoubleAnimation(x, TimeSpan.FromMilliseconds(600)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
        }
        protected override void OnRender(DrawingContext dc)
        {
            FormattedText F(string s, bool bold, Color c, double size) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(k.Font, FontStyles.Normal, bold ? FontWeights.Bold : FontWeights.Normal, FontStretches.Normal), size, B(c), 1.25); if (ActualWidth < 60) return;
            for (var v = 40; v <= 180; v += tiny || ActualWidth < 420 ? 5 : 2) { bool big = v % 20 == 0, mid = v % 10 == 0; dc.DrawRectangle(B(big ? k.Lit : k.LitDim), null, new Rect(Math.Round(X(v)) - 0.5, Y0, 1, big ? 14 : mid ? 10 : 6)); }
            for (var v = 40; v <= 180; v += 20) { var t = F(v.ToString(), false, k.Lit, Fs); dc.DrawText(t, new Point(X(v) - t.Width / 2, 0)); } if (tiny) return; var y = Y0 + 30;
            foreach (var (a, b, n, i) in new[] { (40.0, 100.0, "calm", 0), (100, 140, "busy", 1), (140, 180, "working hard", 2) }) { var on = i == level; dc.DrawRectangle(B(on ? k.Lit : C(0x7A7467)), null, new Rect(X(a) + 3, y - (on ? 1 : 0.5), X(b) - X(a) - 6, on ? 2 : 1)); var t = F(n, on, on ? k.Lit : k.LitDim, 12 * Math.Min(1.3, Big)); if (t.Width < X(b) - X(a)) dc.DrawText(t, new Point((X(a) + X(b)) / 2 - t.Width / 2, y + 5)); }
        }
    }
    /// Recorder paper: `mm` units to a millimeter, five of them to a wide square, and the baseline on a line.
    sealed class Squares : FrameworkElement
    {
        readonly UlmSkin k; readonly double mm; readonly bool fine; public Squares(UlmSkin k, double mm, bool fine) { this.k = k; this.mm = mm; this.fine = fine; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, b = Math.Round(h * 0.68), q = mm * 5; dc.DrawRoundedRectangle(B(k.Paper), null, new Rect(0, 0, w, h), 2, 2); void Lines(double step, Color c, double t) { for (var x = step * 0.6; x < w; x += step) dc.DrawRectangle(B(c), null, new Rect(x, 0, t, h)); for (var y = b % step; y < h; y += step) dc.DrawRectangle(B(c), null, new Rect(0, y, w, t)); }
            if (fine) Lines(mm, k.Grid1, 0.75); Lines(q, k.Grid5, fine ? 1 : 0.75);
        }
    }
    sealed class Rim : FrameworkElement { public Rim() { IsHitTestVisible = false; } protected override void OnRender(DrawingContext dc) => dc.DrawRoundedRectangle(null, P(Color.FromArgb(110, 0x23, 0x21, 0x1E)), new Rect(0.5, 0.5, Math.Max(0, ActualWidth - 1), Math.Max(0, ActualHeight - 1)), 2, 2); }
    internal FrameworkElement Strip5(FrameworkElement line, double mm, bool fine) => new Grid { ClipToBounds = true, Children = { new Squares(this, mm, fine), line, new Rim() } };
}

/// The panel's face. The rail with the computer's name, search, Alerts, and Help; the glass; the page; one line for what just happened;
/// and the deck: square keys for pages, and up to three round ones for what this page does.
sealed class UlmShell : ShellView
{
    readonly UlmSkin k; readonly RowDefinition railRow = new(), glassRow = new(), deckRow = new(); readonly Grid face = new(), glass = new(), foot = new(); readonly Border deck = new(), count = new() { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, IsHitTestVisible = false, Margin = new Thickness(17, -2, 0, 0) }; readonly DockPanel rail; readonly Press bell;
    readonly UlmSkin.Scale big, tiny; readonly PulseLine line, thin; readonly TextBlock bpm, unit, word; Border? homeBadge; Fit? keys; bool low, asked, undoable; string route = "home", drawn = ""; int alerts = -1; double said = -1; (string text, string? action, Action? act) message; TextBlock? status;
    public double Side => low ? 24 : 32;
    /// Where the glass ends, for a question that leaves it live.
    public double GlassEnds => (low ? 44 : 48) + (low ? 64 : 120);

    public UlmShell(Shell shell, UlmSkin skin) : base(shell)
    {
        k = skin; Background = Ground.Under(k.T.Bg); low = shell.Width < 1120 || shell.Height < 680; foreach (var r in new[] { railRow, glassRow, new RowDefinition(), new RowDefinition { Height = GridLength.Auto }, deckRow }) RowDefinitions.Add(r);
        rail = new DockPanel { Background = Brushes.Transparent }; Caption.Drag(rail, shell); void Put(FrameworkElement e, Dock at, double l = 0, double r = 0) { e.Margin = new Thickness(l, e.Margin.Top, r, e.Margin.Bottom); e.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(e, at); rail.Children.Add(e); }
        Put(Ui.H(0, k.Cap(shell, Caption.Do.Minimize), k.Cap(shell, Caption.Do.Maximize), k.Cap(shell, Caption.Do.Close)), Dock.Right, 18, -4); Put(new UlmSkin.RoundKey(k, "help", "Help", UlmSkin.Tone.Black, () => Help.Show(shell)) { ToolTip = "Help (F1)" }, Dock.Right, 15);
        bell = new UlmSkin.RoundKey(k, "alerts", "Alerts", UlmSkin.Tone.Black, () => shell.Go("tool:alerts")); Put(new Grid { Children = { bell, count } }, Dock.Right, 13);
        Put(Ui.H(8, k.Mark(20), k.Say("triage", 14, true)).Also(h => h.IsHitTestVisible = false), Dock.Left); Put(new Border { Width = 1, Height = 20, Background = Skin.B(k.T.Line) }, Dock.Left, 16, 12);
        var name = k.Say(Vitals.Computer, 14, c: k.T.Dim); name.MaxWidth = 220; var who = new Press(Part.Link, Ui.H(5, name, k.Icon("down", 9, Skin.B(k.T.Dim))), null, $"{Vitals.Computer}. This PC, and your phones") { Height = 32 }; who.Click += (_, _) => Nav.Open(who, Nav.Computers(shell)); who.Changed += s => name.Foreground = Skin.B(s.Hover ? k.T.Ink : k.T.Dim); Put(who, Dock.Left);
        Search = new SearchBox(shell) { MaxWidth = 344 * UlmSkin.Big, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20, 0, 0, 0) }; if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box) { box.Height = 32; box.MinHeight = 0; Search.SizeChanged += (_, e) => Aid.SetHint(box, e.NewSize.Width < 300 * UlmSkin.Big ? "Find a file" : "Find a file, or say what you want done"); }
        var hold = new Grid(); hold.ColumnDefinitions.Add(new ColumnDefinition()); hold.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = Search.MaxWidth + 20, Width = new GridLength(1000, GridUnitType.Star) }); SetColumn(Search, 1); hold.Children.Add(Search); rail.Children.Add(hold); Children.Add(rail);

        big = new UlmSkin.Scale(k, false); tiny = new UlmSkin.Scale(k, true); line = Ui.Pulse(PulseSize.Big); thin = Ui.Pulse(PulseSize.Rule); bpm = k.Say("", 56, c: k.Lit); unit = k.Say("bpm", 13, c: k.LitDim); word = k.Say("", 13, true, k.Lit);
        var press = new Press(Part.Act, glass, () => Shell.Go(Shell.Route == "heart" ? "tool:history" : "heart"), "Heart") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }; press.Changed += s => { asked = s.Focus; Edge(); }; SetRow(press, 1); Children.Add(press);
        SetRow(Host, 2); Children.Add(Host); SetRow(foot, 3); Children.Add(foot); SetRow(deck, 4); Children.Add(deck);
        Lay(); SizeChanged += (_, e) => { var now = ActualWidth < 1120 || ActualHeight < 680; if (now != low) { low = now; Lay(); GlassParts(); Deck(); Host.Dispatcher.BeginInvoke(() => Shell.Page?.RenderKeepingScroll()); } else if (e.WidthChanged) Widths(); };
        KeyDown += (_, e) => { if (e.Key == Key.Escape && !e.Handled && Shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; Shell.GoBack(); } };
    }

    Border rim = new();
    void Edge() { rim.BorderBrush = Skin.B(asked ? k.T.Ink : k.GlassEdge); rim.BorderThickness = new Thickness(asked ? 2 : 1); rim.Margin = new Thickness(asked ? -4 : 0); }
    void Lay()
    {
        railRow.Height = new GridLength(low ? 44 : 48); glassRow.Height = new GridLength(low ? 64 : 120); deckRow.Height = GridLength.Auto; deck.MinHeight = low ? 84 : 96;
        // the face stops growing, and stands in the middle
        foreach (var e in new FrameworkElement[] { rail, deck, foot }) { e.Margin = new Thickness(Side, 0, Side, 0); e.MaxWidth = 1328; } ((FrameworkElement)Children[1]).Margin = new Thickness(Side, 0, Side, 0); ((FrameworkElement)Children[1]).MaxWidth = 1328; Host.MaxWidth = 1328 + 2 * Side;
    }

    // MARK: The glass

    void GlassParts()
    {
        void Free(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; } foreach (var e in new FrameworkElement[] { big, tiny, line, thin, bpm, unit, word }) Free(e);
        glass.Children.Clear(); glass.ColumnDefinitions.Clear(); foreach (var _ in new int[3]) glass.ColumnDefinitions.Add(new ColumnDefinition()); void At(UIElement e, int c, int span = 1) { SetColumn(e, c); SetColumnSpan(e, span); glass.Children.Add(e); }
        At(new Border { Background = Skin.B(k.Glass), CornerRadius = new CornerRadius(4) }, 0, 3); At(new Border { Background = UlmSkin.Fall(Color.FromArgb(200, 0, 0, 0), Color.FromArgb(0, 0, 0, 0)), Height = 6, CornerRadius = new CornerRadius(4, 4, 0, 0), VerticalAlignment = VerticalAlignment.Top }, 0, 3); rim = new Border { CornerRadius = new CornerRadius(4) }; At(rim, 0, 3); Edge(); if (!k.T.Dark) At(new Border { Height = 1, Background = Skin.B(k.More("lightLine", Colors.White)), VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(3, 0, 3, -1) }, 0, 3);
        var s = Math.Min(1.3, UlmSkin.Big); bpm.FontSize = (low ? 40 : 56) * s; bpm.LineHeight = (low ? 32 : 44) * s; bpm.VerticalAlignment = VerticalAlignment.Bottom; unit.LineHeight = word.LineHeight = (low ? 14 : 16) * Look.TextScale; var words = Ui.V(0, unit, word); words.VerticalAlignment = VerticalAlignment.Bottom; words.Margin = new Thickness(8, 0, 0, low ? 1 : 2); var read = Ui.H(0, bpm, words); read.Margin = new Thickness(low ? 14 : 21, 0, 12, 0); read.VerticalAlignment = VerticalAlignment.Center; At(read, 0);
        var scale = low ? tiny : big; scale.Height = low ? 44 * s : 92; scale.Margin = default; scale.VerticalAlignment = VerticalAlignment.Center; scale.HorizontalAlignment = HorizontalAlignment.Left; At(scale, 1);
        // the big paper on Heart shows the pulse, so here it's the day
        FrameworkElement paper = route == "heart" ? new UlmSkin.DayPaper(k, HomePage.Day(), !low) : k.Strip5(low ? thin : line, low ? 3 : 4, false); paper.Margin = new Thickness(8); At(paper, 2); Widths(); said = -1; Beat();
    }
    double readAt;
    /// Room for the number and its word: "146" and "working hard" need more than "72" and "calm". In steps, so the scale beside it holds still.
    double ReadWide()
    {
        var s = Math.Min(1.3, UlmSkin.Big); var least = (low ? 148 : 176) * (s > 1 ? 1 + (s - 1) * 0.8 : 1); double W(TextBlock t) { var f = new FormattedText(t.Text, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(t.FontFamily, t.FontStyle, t.FontWeight, t.FontStretch), t.FontSize, Brushes.Black, 1.25); return f.Width; }
        return Math.Max(least, Math.Ceiling(((low ? 14 : 21) + W(bpm) + 8 + Math.Max(W(unit), W(word)) + 14) / 24) * 24);
    }
    void Widths()
    {
        if (glass.ColumnDefinitions.Count < 3) return; var w = Math.Min(1328, ActualWidth - 2 * Side); if (w <= 0) return; var s = Math.Min(1.3, UlmSkin.Big); var read = readAt = ReadWide(); double span = low ? 392 : 560, air = low ? 40 : 48;
        var paper = Math.Clamp(w - read - span - air, low ? 190 : 300, 640); var scale = Math.Max(120, Math.Min(span, w - read - paper - air)); glass.ColumnDefinitions[0].Width = new GridLength(read); glass.ColumnDefinitions[1].Width = new GridLength(1, GridUnitType.Star); glass.ColumnDefinitions[2].Width = new GridLength(paper + 8); (low ? tiny : big).Width = scale;
    }

    // MARK: The deck

    /// The round keys follow what's picked on the page.
    public void Keys() => keys?.Again();
    void Deck() { keys = new Fit(5, Built); var d = new StackPanel(); d.Children.Add(k.Rule(k.T.Line)); keys.Margin = new Thickness(0, low ? 11 : 13, 0, low ? 8 : 10); d.Children.Add(keys); deck.Child = d; }
    /// 0: every name whole. 1: narrow keys. 2: pinned tools by their signs. 3: without them; they're in Tools. 4: without the page's own round labels growing.
    FrameworkElement Built(int v)
    {
        var tight = low || v > 0; var d = new DockPanel { LastChildFill = false }; homeBadge = null; double tall = low ? 38 : 42;
        FrameworkElement Bank(List<NavItem> items, double left, bool pins)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(left, 0, 0, 0) }; var bare = pins && v == 2;
            for (var i = 0; i < items.Count; i++)
            {
                var it = items[i]; var on = Nav.IsOn(it.Route, route); var text = pins && tight ? it.Id switch { "tidy" => "Tidy", "pdf" => "PDF", _ => it.Title } : it.Title; var words = k.Say(text, 12, on); words.TextTrimming = TextTrimming.None; words.HorizontalAlignment = HorizontalAlignment.Center; words.Margin = new Thickness(UlmSkin.Big > 1.05 ? 5 : 2, 6, UlmSkin.Big > 1.05 ? 5 : 2, 0);
                var pic = k.Icon(it.Icon, 24, null); var cap = new UlmSkin.Face(k, i == 0 ? 3 : 0, i == items.Count - 1 ? 3 : 0, 2, pic) { Height = tall, Margin = new Thickness(i == 0 ? 0 : -1, 0, 0, 0) }; var top = new Grid { Children = { cap } }; if (it.Id == "home") { homeBadge = new Border { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, -7, low ? 2 : 5, 0), IsHitTestVisible = false, Child = alerts > 0 ? k.Badge(alerts) : null }; top.Children.Add(homeBadge); }
                var col = new StackPanel { Children = { top } }; if (!bare) col.Children.Add(words); var p = new Press(Part.Act, col, () => Shell.Go(it.Route), it.Title) { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, MinWidth = tight ? it.Id is "space" ? 84 : it.Id is "hardware" or "clipboard" ? 58 : it.Id == "settings" ? 54 : 46 : it.Id is "space" || pins && it.Id != "clipboard" ? 88 : it.Id == "hardware" ? 58 : it.Id == "clipboard" ? 72 : 66, ToolTip = text != it.Title || bare ? it.Title : null };
                void Show(State s) { cap.State = s with { On = on }; System.Windows.Documents.TextElement.SetForeground(cap, Skin.B(on ? k.OnDown : k.T.Ink)); } p.Changed += Show; Show(p.State); if (pins) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(it.Id, false); Shell.Rebuild(); }) } }; row.Children.Add(p);
            }
            KeyboardNavigation.SetDirectionalNavigation(row, KeyboardNavigationMode.Contained); return row;
        }
        void Left(FrameworkElement e) { DockPanel.SetDock(e, Dock.Left); d.Children.Add(e); } var between = tight ? 12 : 16; Left(Bank(Nav.Main, 0, false)); var pins = Nav.Pinned.Take(tight ? 3 : 4).ToList(); if (pins.Count > 0 && v < 3) Left(Bank(pins, between, true)); Left(Bank(new() { Nav.Settings }, between, false));
        var acts = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(16, 0, 0, 0) }; foreach (var j in k.JobsFor(Shell, Shell.Page, route)) { RoundLabel(acts, j, tight, v); } DockPanel.SetDock(acts, Dock.Right); d.Children.Add(acts); return d;
    }
    void RoundLabel(StackPanel to, UlmSkin.Job j, bool tight, int v)
    {
        var key = new UlmSkin.RoundKey(k, j.Icon, tight ? j.Short ?? j.Title : j.Title, j.Tone, null, 44, j.Title) { MinWidth = tight ? 72 : 88, IsEnabled = j.Can, ToolTip = j.Tip }; key.Click += (_, _) => j.Act(key); if (v >= 4 && key.Content is StackPanel { Children: [_, TextBlock t] }) { t.FontSize = 12; t.LineHeight = 16; } to.Children.Add(key);
    }

    // MARK: One line for what just happened

    void Foot()
    {
        foot.Children.Clear(); status = null; var page = Shell.Page as FilesPage; if (message.text == null && (page == null || page.OnPhone)) return; var d = new DockPanel { Height = Math.Max(32, 28 * UlmSkin.Big) };
        if (message.text != null) { var text = message.text; var row = Ui.H(12, k.Say(text, 12).Also(t => t.ToolTip = text)); if (message.action is { } a) row.Children.Add(new UlmSkin.RoundKey(k, a == "Undo" ? "undo" : "forward", a, UlmSkin.Tone.Black, () => { var act = message.act; message = default; Foot(); act?.Invoke(); })); else row.Children.Add(k.IconButton("close", () => { message = default; Foot(); }, "Close", 10, false)); DockPanel.SetDock(row, Dock.Right); d.Children.Add(row); }
        if (page is { OnPhone: false }) { status = k.Say(page.Summary, 12, c: k.T.Dim); d.Children.Add(status); } foot.Children.Add(d);
    }
    /// Something else is picked in Files.
    public void Picked() { if (Shell.Page is FilesPage p && status != null) status.Text = p.Summary; else if (Shell.Page is FilesPage) Foot(); Keys(); }
    public override bool Message(string text, string? action, Action? act) { message = (text, action, act); undoable = action == "Undo"; Foot(); AutomationProperties.SetLiveSetting(foot, AutomationLiveSetting.Polite); Keys(); return true; }

    public override void Moved(string r)
    {
        var day = r == "heart" != (route == "heart"); if (r != route) message = default; route = r; if (glass.Children.Count == 0 || day) GlassParts(); var key = $"{r}|{string.Join(",", Nav.Main.Select(i => i.Id))}|{string.Join(",", Nav.Pinned.Select(i => i.Id))}|{low}"; if (key != drawn || keys == null) { drawn = key; Deck(); } else Keys(); Foot(); Beat();
    }
    public override void Beat()
    {
        var b = Math.Round(Vitals.Bpm); if (b != said) { said = b; bpm.Text = $"{b:0}"; word.Text = UlmSkin.Low(Vitals.Word); if (ReadWide() != readAt) Widths(); AutomationProperties.SetName(Children[1], $"Heart, {b:0} beats per minute, {Vitals.Word.ToLowerInvariant()}. Opens Heart."); }
        if (undoable && message.text != null && !Shell.CanUndo && !Demo.On) { undoable = false; message = default; Foot(); }
        if (Needs.Count == alerts) return; alerts = Needs.Count; count.Child = alerts > 0 ? k.Badge(alerts) : null; if (homeBadge != null) homeBadge.Child = alerts > 0 ? k.Badge(alerts) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); if (route == "home") Keys();
    }
}
