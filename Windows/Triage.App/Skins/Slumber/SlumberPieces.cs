using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class SlumberSkin
{
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    /// 0: as wide as it needs. Less than 0: a share of the rest.
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }
    static T Gap<T>(T e, double l, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }
    static T Loose<T>(T e) where T : FrameworkElement { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; return e; }
    static T Mid<T>(T e) where T : FrameworkElement { e.VerticalAlignment = VerticalAlignment.Center; return e; }
    static T End<T>(T e) where T : FrameworkElement { e.HorizontalAlignment = HorizontalAlignment.Right; return e; }

    // MARK: Pressed things

    internal Press Btn(string text, Action act, bool main = false, string? icon = null, bool small = false)
    {
        var part = main ? Part.Main : Part.Other; var t = Ui.Lbl(text, 13, FontWeights.ExtraBold); return new Press(part, icon == null ? t : Ui.H(8, Icon(icon, 12, null), t), act, text) { Height = HeightOf(part, small), Tag = text, VerticalAlignment = VerticalAlignment.Center, Padding = small ? new Thickness(14, 0, 14, 0) : PadOf(part) };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, icon, small);
    public override FrameworkElement Link(string text, Action act) { var t = Ui.Lbl(text, 13, FontWeights.ExtraBold); return new Press(Part.Link, t, act, text) { Height = HeightOf(Part.Link), VerticalAlignment = VerticalAlignment.Center }.Also(p => p.Changed += s => t.TextDecorations = s.Hover ? TextDecorations.Underline : null); }
    internal FrameworkElement Chevron() => new KitIcon("chevron", 16) { Foreground = B(T.Accent) };
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) => base.IconButton(icon, act, tip, size, on).Also(b => { if (size <= 10 || tip == "Quick fixes and more") b.Width = b.Height = 28; });
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false) => base.Choice(items, current, pick, wide).Also(f => { if (f is Box { Child: Panel p }) foreach (var x in p.Children.OfType<Press>()) if (x.Content is TextBlock t) t.FontWeight = FontWeights.ExtraBold; });
    public override FrameworkElement Views(string now, Action<string> pick) => Choice(new List<(string, string)> { ("list", "List"), ("icons", "Grid") }, now, pick);
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => s.Width = 52);

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Say(text, 17, 9, Deep, wrap: true).Also(t => { t.VerticalAlignment = VerticalAlignment.Top; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level2); });
    public override FrameworkElement Label(string text) => Say(text, 13, 8, Deep);
    public override FrameworkElement Tag(string text, string tone) => new Box(Part.Tag, Say(text, 13, 7, tone switch { "good" => T.Good, "warm" => T.Busy, "warn" => T.Warn, _ => T.Dim })) { Height = HeightOf(Part.Tag), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, new TextBlock { Text = n > 9 ? "9+" : n.ToString(), FontFamily = Font, FontSize = 12, FontWeight = FontWeights.ExtraBold, Foreground = InkOf(Part.Badge, default), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }) { Height = 18, MinWidth = 18, IsHitTestVisible = false };
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(10, Say(value, small ? 44 : 60, 9, Beat(Vitals.Bpm), line: small ? 40 : 54), Ui.V(0, Small(unit), Say(word, 14, 8)));

    // MARK: A page

    /// The sentence, one line under it, and the actions at the right.
    internal FrameworkElement Titled(string title, UIElement? under, FrameworkElement? right, double below = 12)
    {
        var words = new StackPanel { VerticalAlignment = VerticalAlignment.Center }; words.Children.Add(Say(title, 32, 9, T.Accent, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); })); if (under != null) words.Children.Add(under); return new HeadRow(words, right) { Margin = new Thickness(0, 0, 0, below) };
    }
    TextBlock Line1(string text) => Say(text, 14, c: T.Dim, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; t.MaxWidth = 780; });
    public override FrameworkElement PageHead(PageSpec p) => Titled(p.Sentence ?? p.Name, (p.Note ?? (p.Sentence != null ? p.Name : null)) is { } n ? Line1(n) : null, p.Actions as FrameworkElement);
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings" && p.Fill && p.Body.Count == 1) p.Note = (p.Body[0] as FrameworkElement)?.Tag as string;
        var head = PageHead(p);
        if (p.Fill)
        {
            var d = new DockPanel { Margin = new Thickness(26, 11, 22, 11) }; DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
            foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); d.Children.Add(b); } return d;
        }
        var col = new StackPanel { MaxWidth = PageWidth, Margin = new Thickness(26, 11, 22, p.Foot == null ? 20 : 8) }; col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); var s = Ui.Scroller(new LeftColumn { Child = col });
        if (p.Foot is not FrameworkElement f) return s; f.Margin = new Thickness(26, 0, 22, 0); f.MaxWidth = PageWidth; return new FootPanel(s, new LeftColumn { Child = f });
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => Ui.V(0, new Dotted(2, 0), Ui.Row(Ui.V(0, Say(title, 14, 8), Small(note, true)).Also(v => Mid(v)), button).Also(r => r.Margin = new Thickness(0, 10, 0, 12)));
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 16 * Look.Density, 0, 0) }; if (title.Length > 0) v.Children.Add(Heading(title)); if (note != null) v.Children.Add(Small(note, true).Also(t => t.MaxWidth = 780)); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 7 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    /// Rows on a white card, a hairline between them.
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel(); foreach (var r in rows) if (r != null) { if (v.Children.Count > 0) v.Children.Add(new Border { Height = 1, Background = B(T.Dark ? A(T.Line, 0.6) : C(0xF9DCEA)), Margin = new Thickness(10, 0, 10, 0) }); v.Children.Add(r is Press { Part: Part.Line } ? r : new Border { Child = r, Padding = new Thickness(12, 0, 12, 0) }); }
        return v.Children.Count == 0 ? v : new Box(Part.Card, v) { Padding = new Thickness(6, 4, 6, 4), Margin = new Thickness(1, 1, 1, 1) };
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(0, Say(title, 14, 8, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(Small(hint, true).Also(t => t.MaxWidth = 560)); return Ui.Row(Mid(words), (control as FrameworkElement)?.Also(c => c.Margin = new Thickness(18, 0, 0, 0))).Also(r => { r.MinHeight = 44 * Look.Density; r.Margin = new Thickness(0, 7 * Look.Density, 0, 7 * Look.Density); r.Uid = "setting"; });
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Mid(Ui.V(0, Say(title, 14, 8, wrap: true))); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Small(sub, true, tone switch { "warn" => T.Warn, "warm" => T.Busy, _ => null })); var side = click == null ? 0 : 12; var d = new DockPanel { MinHeight = 34 * Look.Density, Margin = new Thickness(side, 8 * Look.Density, side, 8 * Look.Density) };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 13, 0); Mid(i); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(14, 0, 0, 0); Mid(r); DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title) { Padding = default };
    }
    public override FrameworkElement Fact(string name, string value) { var g = Cols(-0.9, -2); g.ColumnDefinitions[0].MaxWidth = 200 * Grow; g.Margin = new Thickness(0, 3, 0, 3); At(g, Say(name, 14, c: T.Dim, wrap: true), 0).Also(t => { t.Margin = new Thickness(0, 0, 10, 0); t.VerticalAlignment = VerticalAlignment.Top; }); At(g, Say(value, 14, 7, wrap: true), 1).Also(t => { t.ToolTip = value; t.VerticalAlignment = VerticalAlignment.Top; }); return g; }

    /// "23 of 36 GB", "268 GB free": the number and what it's of, in one breath.
    internal static string Said(Reading r) => r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]} {r.Of[5..]}" : r.Id == "disk" ? $"{r.Value} free" : r.Past && r.Of.Length > 0 ? $"{r.Value}, {r.Of}" : r.Value;
    public override FrameworkElement Line(Reading r)
    {
        var g = Cols(86 * Grow, 300, 132 * Grow, -1, 16); g.MinHeight = HeightOf(Part.Line) * Look.Density; g.Margin = new Thickness(12, 0, 12, 0); At(g, Say(r.Name, 14, 8), 0); At(g, new Tube(r), 1).Margin = new Thickness(0, 0, 16, 0); At(g, Say(Said(r), 14, 8, r.Past ? T.Busy : null), 2); var who = Say(r.Who, 14, c: T.Dim, wrap: true); who.Margin = new Thickness(12, 4, 10, 4); At(g, who, 3); if (r.Open != null) At(g, Chevron(), 4);
        g.SizeChanged += (_, e) => { if (!e.WidthChanged) return; var slim = e.NewSize.Width < 700 * Grow; g.ColumnDefinitions[1].Width = slim ? new GridLength(1, GridUnitType.Star) : new GridLength(300); g.ColumnDefinitions[3].Width = slim ? new GridLength(0) : new GridLength(1, GridUnitType.Star); who.Visibility = slim ? Visibility.Collapsed : Visibility.Visible; };
        var say = $"{r.Name}, {$"{r.Value} {r.Of}".Trim()}. {r.Who}"; var tip = r.Tip.Length > 0 ? r.Tip : null; if (r.Open == null) { AutomationProperties.SetName(g, say); g.ToolTip = tip; return g; } return new Press(Part.Line, g, r.Open, say) { ToolTip = tip, Padding = default };
    }
    public override FrameworkElement SmallLine(Reading r, string value) { var g = Cols(76 * Grow, -1, 92 * Grow); g.Height = 32 * Grow; At(g, Say(r.Name, 14, 8), 0); At(g, new Tube(r, 20), 1).Margin = new Thickness(6, 0, 8, 0); At(g, End(Say(value, 14, r.Past ? 8 : 6, r.Past ? T.Busy : null)), 2); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g; }
    public override FrameworkElement Tile(string icon, string title, string note, Action open) => Pocket(icon, "tools", title, note, open);
    /// A tool on its card: a pan, and its name.
    Press Pocket(string icon, string pan, string title, string note, Action open)
    {
        var d = new DockPanel { Margin = new Thickness(14, 8, 10, 8) }; var i = PanFor(icon, pan, 36); i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Say(title, 14, 8, wrap: true).Also(t => t.TextTrimming = TextTrimming.None)); return new Press(Part.Tile, d, open, $"{title}. {note}") { ToolTip = note, MinHeight = 54, Padding = default };
    }
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Mid(Ui.V(0, Say(title, 21, 9, Deep, wrap: true))); if (text.Length > 0) v.Children.Add(Say(text, 14, c: T.Dim, wrap: true).Also(t => t.MaxWidth = 560)); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 12, 0, 0); v.Children.Add(b); } var d = new DockPanel { Margin = new Thickness(6, 22, 0, 22) }; var i = PanFor(icon, "pinned", 54); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 4, 20, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(v); return d;
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var d = new DockPanel(); var i = PanFor("warning", "tools", 34); i.Margin = new Thickness(2, 2, 15, 2); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (button is FrameworkElement b) { Mid(b).Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); } var v = Mid(Ui.V(0, Say(what, 14, 8, wrap: true))); if (then.Length > 0) v.Children.Add(Say(then, 14, wrap: true)); d.Children.Add(v); return new Box(Part.Need, d) { Margin = new Thickness(2, 8, 2, 8) };
    }
    public override FrameworkElement NeedRow(Need n)
    {
        var d = new DockPanel(); var i = PanFor(n.Icon, "ai", 36); i.Margin = new Thickness(3, 3, 15, 3); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var b = Ui.H(10); if (n.Later != null) b.Children.Add(Btn("Not Now", n.Later)); b.Children.Add(Btn(n.Button, n.Act, true)); Mid(b).Margin = new Thickness(14, 0, 1, 2); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b);
        d.Children.Add(Mid(Ui.V(0, Say(n.Title, 14, 8, wrap: true, line: 19), Say(n.Detail, 14, c: T.Dim, wrap: true, line: 19)))); return new Box(Part.Need, d) { Margin = new Thickness(1, 0, 1, 0) };
    }
    public override FrameworkElement Act(HomeAction a, bool narrow)
    {
        var d = new DockPanel { Margin = new Thickness(12, 7, 10, 7) }; var i = PanFor(a.Icon, a.Id switch { "speed" => "files", "volume" => "hardware", "sleep" => "tools", _ => "space" }, 34); i.Margin = new Thickness(0, 0, 13, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Mid(Ui.V(0, Say(a.Title, 14, 8), Small(a.Caption)))); Press p = null!; p = new Press(Part.Tile, d, () => a.Act(p), $"{a.Title}. {a.Caption}") { Padding = default, ToolTip = a.Caption }; return p;
    }

    // MARK: Tables

    public override Col[] FileColumns { get; } = { new("", 34), new("Name", 0, "name"), new("Changed", 88, "date", true), new("Kind", 100, "kind"), new("Size", 76, "size", true) };
    public override double KindRoom => 530 * Grow;
    public override Thickness ListPad => new(0, 0, 0, 4); public override Thickness HeadPad => new(0, 0, 12, 0);
    static Col[] Fitted(Col[] cols) => cols.Select(c => c.SortKey == "kind" ? c with { Width = Math.Min(c.Width, 100) } : c).ToArray();
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var h = base.TableHead(cols, sortKey, ascending, sort); if (h is not Border { Child: Grid g } b) return h; b.BorderThickness = default; Table.NamesFirst(g, cols, 150); foreach (var x in g.Children.OfType<UIElement>()) foreach (var t in (x is Press p ? p.Content as Panel : x as Panel)?.Children.OfType<TextBlock>() ?? Enumerable.Empty<TextBlock>()) { t.FontSize = 13 * Look.TextScale; t.FontWeight = FontWeights.ExtraBold; if (x is not Press) t.Foreground = B(Deep); }
        return Ui.V(0, b, new Dotted());
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) => base.TableRow(Fitted(cols), cells, on, false).Also(r => { if (r.Child is Grid g) Table.NamesFirst(g, cols, 150); });

    // MARK: Questions, messages, and other windows

    protected override void Float(FrameworkElement e) { }      // each paints its own soft shade
    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var words = new StackPanel(); words.Children.Add(Say(q.Title, 21, 9, Deep, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); }));
        if (q.Rows.Count > 0) words.Children.Add(new Border { Height = 4 }); foreach (var (r, i) in q.Rows.Select((r, i) => (r, i)))
        {
            if (i > 0) words.Children.Add(new Dotted(2, 2)); var d = new DockPanel { Margin = new Thickness(0, 5, 0, 5) }; if (r.Amount.Length > 0) { var a = Say(r.Amount, 14, 8); a.VerticalAlignment = VerticalAlignment.Top; a.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } d.Children.Add(Ui.V(0, Say(r.Name, 14, 8, wrap: true), r.Detail.Length > 0 ? Small(r.Detail, true) : null!)); words.Children.Add(d);
        }
        if (q.Body != null) words.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) }); if (q.Text.Length > 0) words.Children.Add(Say(q.Text, 14, wrap: true).Also(t => { t.TextTrimming = TextTrimming.None; t.Margin = new Thickness(0, q.Rows.Count > 0 || q.Body != null ? 10 : 6, 0, 0); }));
        var top = new DockPanel(); var pan = PanFor(q.Icon, q.Danger ? "tools" : "makeRoom", 54); pan.VerticalAlignment = VerticalAlignment.Top; pan.Margin = new Thickness(4, 4, 22, 4); DockPanel.SetDock(pan, Dock.Left); top.Children.Add(pan); top.Children.Add(words);
        var foot = new WrapPanel { HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 16, 0, 2) }; foreach (var b in q.Buttons) foot.Children.Add(Btn(b.label, () => done(b.id), b.main).Also(x => { x.Margin = new Thickness(12, 4, 0, 4); if (q.Danger ? b.id == "no" : b.main) x.Name = "MainButton"; }));
        var v = new StackPanel { Margin = new Thickness(20, 18, 20, 14), Children = { top, foot } }; return new Box(Part.Dialog, new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }) { Width = Math.Max(480, q.Width) * Math.Min(1.3, Grow), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) };
    }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var d = new DockPanel(); var i = PanFor(text.Contains("Recycle Bin") ? "trash" : "check", "makeRoom", 28); i.Margin = new Thickness(3, 0, 13, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var b = action != null ? Btn(action, act, true, small: true) : IconButton("close", close, "Close", 10, false); b.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); d.Children.Add(Say(text, 14, 7).Also(t => t.ToolTip = text));
        var s = View?.Room ?? new Thickness(232, 0, 22, 22); return new Box(Part.Toast, d) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(s.Left + 16, 0, s.Right + 16, s.Bottom + 16) };
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        w.Background = B(Case[2]); var bar = new Grid { Height = 54 }; var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag); bar.Children.Add(new Outlined(this, title, 19 * Math.Min(1.15, Grow)) { Margin = new Thickness(26, 4, 74, 0) }); bar.Children.Add(End(Gold(w, Caption.Do.Close)).Also(b => b.Margin = new Thickness(0, 4, 22, 0)));
        var page = new Grid { Margin = new Thickness(14, 0, 14, 14), Children = { new Sunk(this, B(T.Bg), 30, 2, 7), new RoundClip(29, body) { Margin = new Thickness(1) } } }; var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(page);
        return new Grid { Children = { new Plastic(this, 44) { Quiet = s => new[] { new Rect(20, 0, Math.Max(0, s.Width - 40), Math.Max(0, s.Height - 14)) } }, d } };
    }
    public override FrameworkElement PanelFrame(UIElement body) => new Grid { Margin = new Thickness(14), Children = { new Plastic(this, 28), new Grid { Margin = new Thickness(10), Children = { new Sunk(this, B(T.Bg), 20, 2, 6), new RoundClip(19, body) { Margin = new Thickness(1) } } } } };
    /// The tray's panel: the case again, small, with the small mirror.
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); void Go(Action a) { p.Close(); a(); } var big = Math.Min(1.25, Grow); p.Body.Margin = new Thickness(18, 0, 18, 0); p.Pulse.ClearValue(FrameworkElement.HeightProperty);
        var head = new Live(() => { var n = Ui.H(7, Say($"{Vitals.Bpm:0}", 34, 9, Beat(Vitals.Bpm), line: 34), Two("bpm, ", Vitals.Word)); var d = new StackPanel(); d.Children.Add(Say(Demo.On || Needs.Count == 0 ? $"{Vitals.Computer} is on and doing well." : Needs.Sentence, 17, 9, Deep, wrap: true)); d.Children.Add(n.Also(x => x.Margin = new Thickness(0, 3, 0, 0))); return d; }) { Margin = new Thickness(18, 14, 18, 0) };
        var mirror = SmallMirror(p.Pulse, 60); mirror.Margin = new Thickness(18, 8, 18, 10); mirror.Background = Brushes.Transparent; mirror.Cursor = Cursors.Hand; mirror.ToolTip = "Open Heart"; mirror.MouseLeftButtonUp += (_, _) => Go(() => TriageApplication.Current.Go("heart"));
        var tabs = p.Tabs(); tabs.Margin = new Thickness(18, 0, 18, 8); foreach (var x in (tabs as Box)?.Child is Panel t ? t.Children.OfType<Press>() : Enumerable.Empty<Press>()) x.Padding = new Thickness(2, 0, 2, 0);
        var foot = new UniformGrid { Rows = 1, Margin = new Thickness(13, 0, 13, 14) }; foreach (var b in new[] { Btn("Free Up Space", () => Go(() => TriageApplication.Current.Go("clean")), small: true), Btn("Open Triage", () => Go(TriageApplication.Current.ShowMain), true, small: true) }) { b.HorizontalAlignment = HorizontalAlignment.Stretch; b.Margin = new Thickness(5, 0, 5, 0); foot.Children.Add(b); }
        return PanelFrame(new StackPanel { Width = 344 * big, Children = { head, mirror, tabs, p.Body, new Dotted(10, 10) { }.Also(d => d.Margin = new Thickness(18, 10, 18, 10)), foot } });
    }

    // MARK: Charts

    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels) => new Box(Part.Card, base.AreaChart(pts, key, min, max, height, labels)) { Padding = new Thickness(14, 12, 14, 10), Margin = new Thickness(1) };
}
