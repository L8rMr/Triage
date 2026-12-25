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

public sealed partial class LinuxSkin
{
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    /// 0: as wide as it needs. Less than 0: a share of the rest.
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }
    static T Gap<T>(T e, double l, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }
    static T Right<T>(T e) where T : FrameworkElement { e.HorizontalAlignment = HorizontalAlignment.Right; return e; }
    static T Loose<T>(T e) where T : FrameworkElement { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; return e; }
    static double Wide(FrameworkElement? e) { if (e == null) return 0; e.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity)); return e.DesiredSize.Width; }
    internal static LinuxShell? View => TriageApplication.Current?.Main?.View as LinuxShell;

    // MARK: Buttons

    internal enum Kind { Gray, Suggested, Red, Flat }
    /// A button: gray for most, orange for the one a page is for, and red words on a red tint for what's gone for good.
    internal sealed class Key : Press
    {
        sealed class Ground : Decorator
        {
            readonly LinuxSkin k; readonly Key of; public Ground(LinuxSkin k, Key of, UIElement child) { this.k = k; this.of = of; Child = child; }
            protected override void OnRender(DrawingContext dc)
            {
                var r = new Rect(RenderSize); var s = of.State; var c = of.pill ? r.Height / 2 : of.big ? 12 : 9; var red = k.More("warnBg", C(0xE01B24)); var fill = of.kind switch { LinuxSkin.Kind.Suggested => k.Suggested(s), LinuxSkin.Kind.Red => Color.FromArgb((byte)(255 * (s.Down ? 0.35 : s.Hover ? 0.20 : 0.14)), red.R, red.G, red.B), LinuxSkin.Kind.Flat => s.Down ? k.ButtonDown : s.Hover ? k.HoverC : Colors.Transparent, _ => s.Off ? k.Tint(0.04, 0.05) : s.Down ? k.ButtonDown : s.Hover ? k.ButtonHover : k.Chosen };
                Fill(dc, r, fill, radius: c); if (s.Focus) dc.DrawRoundedRectangle(null, P(Color.FromArgb(178, k.OrangeText.R, k.OrangeText.G, k.OrangeText.B), 2), new Rect(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4), c + 2, c + 2);
            }
        }
        readonly LinuxSkin k; readonly LinuxSkin.Kind kind; readonly TextBlock words; readonly Ground ground; bool pill, big;
        public Key(LinuxSkin k, string text, Action? act, LinuxSkin.Kind kind = LinuxSkin.Kind.Gray, string? icon = null, bool big = false) : base(Part.Act, null, act, text)
        {
            this.k = k; this.kind = kind; this.big = big; Tag = text; words = k.Say(text, 14.67, true); words.TextTrimming = TextTrimming.None; words.HorizontalAlignment = HorizontalAlignment.Center; FrameworkElement inside = words; if (icon != null) { var row = Ui.H(8, k.Icon(icon, 14, null), words); row.HorizontalAlignment = HorizontalAlignment.Center; inside = row; }
            inside.VerticalAlignment = VerticalAlignment.Center; inside.Margin = new Thickness(icon != null ? 11 : 17, 0, icon != null ? 14 : 17, 0); Content = ground = new Ground(k, this, inside); Padding = default; HorizontalContentAlignment = HorizontalAlignment.Stretch; VerticalContentAlignment = VerticalAlignment.Stretch; Height = (big ? 44 : 34) * Big; VerticalAlignment = VerticalAlignment.Center; Changed += _ => Ink(); Ink();
        }
        void Ink() { var b = B(kind == LinuxSkin.Kind.Suggested ? k.ButtonText : State.Off ? k.T.Faint : kind == LinuxSkin.Kind.Red ? k.T.Warn : k.T.Ink); words.Foreground = b; System.Windows.Documents.TextElement.SetForeground(ground, b); ground.InvalidateVisual(); }
        /// Tall and round, for the one thing a page is for.
        public Key Round() { pill = true; Height = 42 * Big; if (ground.Child is FrameworkElement e) e.Margin = new Thickness(32, 0, 32, 0); ground.InvalidateVisual(); return this; }
    }
    static Kind KindOf(string text, bool main) => text.StartsWith("Empty") || text.StartsWith("Delete") || text.StartsWith("Force") || text.StartsWith("Don't Save") ? Kind.Red : main ? Kind.Suggested : Kind.Gray;
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => new Key(this, text, act, KindOf(text, main), icon);
    public override FrameworkElement Link(string text, Action act) { var t = Say(text, 14.67, true, OrangeText); return new Press(Part.Link, t, act, text) { Height = HeightOf(Part.Link), VerticalAlignment = VerticalAlignment.Center }; }
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) => new Press(Part.Icon, Icon(icon, 14, null), act, tip ?? icon) { Width = size <= 11 ? 28 : 34, Height = size <= 11 ? 28 : 34, On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center };
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        // across all the room there is, a longer word gets more of it
        Panel p = wide ? new Grid() : new StackPanel { Orientation = Orientation.Horizontal }; foreach (var (v, label) in items) { var val = v; var b = new Press(Part.Choice, Ui.Lbl(label, 13, FontWeights.Bold), () => pick(val), label) { On = Equals(v, current), Height = HeightOf(Part.Choice), Padding = wide ? new Thickness(4, 0, 4, 0) : PadOf(Part.Choice) }; if (p is Grid g) { g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(label.Length + 4, GridUnitType.Star) }); Grid.SetColumn(b, g.ColumnDefinitions.Count - 1); } p.Children.Add(b); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return new Box(Part.ChoiceFrame, p) { HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Height = HeightOf(Part.ChoiceFrame) };
    }
    /// One button that flips between a list and a grid, and shows which it is.
    public override FrameworkElement Views(string now, Action<string> pick) => IconButton(now == "icons" ? "grid" : "list", () => pick(now == "icons" ? "list" : "icons"), now == "icons" ? "Show as a list" : "Show as a grid", 14, false);
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => s.Width = 46);

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Say(Caps(text), 14.67, true);
    public override FrameworkElement Label(string text) => Say(Caps(text), 12.5, true, T.Dim);
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, Say(n > 9 ? "9+" : n.ToString(), 12 / Look.TextScale, true, ButtonText).Also(t => { t.LineHeight = 15; t.HorizontalAlignment = HorizontalAlignment.Center; })) { Height = 18, MinWidth = 20, IsHitTestVisible = false };
    /// Words with a sign, in the color of what they mean: "Safe to clear", "Your call".
    internal FrameworkElement Verdict(string text, string tone) { var c = tone switch { "good" => T.Good, "warm" => T.Busy, "warn" => T.Warn, _ => T.Dim }; return Ui.H(6, Icon(tone switch { "good" => "check", "warn" => "warning", _ => "help" }, 9, B(c)).Also(i => i.Width = i.Height = 13), Say(text, 12.5, true, c)); }
    public override FrameworkElement Tag(string text, string tone) => tone is "good" or "warm" or "warn" ? Verdict(text, tone).Also(v => v.VerticalAlignment = VerticalAlignment.Center) : base.Tag(text, tone);
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(9, Say($"{value} {unit}", 26.5, true), Dim(word).Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(0, 0, 0, 4); }));
    internal FrameworkElement Go(string icon = "chevron") => Icon(icon, 10, B(T.Dim)).Also(i => i.Width = i.Height = 14);

    // MARK: A page. Its name is in the header bar; here's what it found, in the middle of the window

    public override double PageWidth => 860;
    /// Scrolls, with what's in it held to a width and in the middle.
    internal static ScrollViewer Middle(FrameworkElement e, double most, double top = 6, double bottom = 24) { e.MaxWidth = most * Math.Min(1.3, Big); e.Margin = new Thickness(24, top, 24, bottom); return Ui.Scroller(new Grid { Children = { e } }); }
    public override FrameworkElement PageHead(PageSpec p)
    {
        var words = new StackPanel(); if (p.Sentence != null) words.Children.Add(Say(p.Sentence, 20, true, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1))); if (p.Note != null) words.Children.Add(Dim(p.Note, wrap: true)); words.VerticalAlignment = VerticalAlignment.Center; var acts = p.Actions as FrameworkElement; if (acts == null) return new Border { Child = words, Margin = new Thickness(0, 0, 0, words.Children.Count > 0 ? 12 : 0) };
        // what doesn't fit beside the words goes under them
        return new Adapt(tight => { Loose(acts); acts.VerticalAlignment = VerticalAlignment.Center; acts.HorizontalAlignment = tight ? HorizontalAlignment.Left : HorizontalAlignment.Right; if (tight) { acts.Margin = new Thickness(0, words.Children.Count > 0 ? 10 : 0, 0, 0); Loose(words); return Ui.V(0, words, acts); } acts.Margin = new Thickness(16, 0, 0, 0); Loose(words); return Ui.Row(words, acts); }, at: Wide(acts) + (words.Children.Count > 0 ? 260 * Big : 0)) { Margin = new Thickness(0, 0, 0, 12) };
    }
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings" && p.Fill && p.Body.Count == 1) return p.Body[0]; var head = PageHead(p); if (p.Body.FirstOrDefault() is StackPanel { Margin.Top: > 0 } first) first.Margin = new Thickness(first.Margin.Left, 0, first.Margin.Right, first.Margin.Bottom);
        if (p.Fill)
        {
            var d = new DockPanel { Margin = new Thickness(24, 6, 24, 18) }; DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); } foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); d.Children.Add(b); } return d;
        }
        var col = new StackPanel(); col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); var s = Middle(col, 768); if (p.Foot is not FrameworkElement end) return s; return Under(s, end);
    }
    /// A page with its bar along the bottom.
    internal UIElement Under(UIElement page, FrameworkElement end) { end.MaxWidth = 768 * Math.Min(1.3, Big); end.Margin = new Thickness(24, 0, 24, 0); var bar = new Border { Child = new Grid { Children = { end } }, Background = B(HeaderBar), BorderBrush = B(Between), BorderThickness = new Thickness(0, 1, 0, 0) }; var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Bottom); d.Children.Add(bar); d.Children.Add(page); return d; }
    public override FrameworkElement Foot(string title, string note, UIElement? button) { void Pill(UIElement? e) { if (e is Key k) k.Round(); else if (e is Panel p && p.Children.Count > 0) Pill(p.Children[^1]); } Pill(button); return Ui.Row(Ui.V(0, Say(title, 14.67, true), Small(note, true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center), (button as FrameworkElement)?.Also(b => b.Margin = new Thickness(16, 0, 0, 0))).Also(r => { r.MinHeight = 62; r.Tag = "foot"; }); }
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 22 * Look.Density, 0, 0) }; if (title.Length > 0) v.Children.Add(Heading(title)); if (note != null) v.Children.Add(Small(note, true).Also(t => t.MaxWidth = 760)); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 10 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    /// Rows in one rounded box, with a hair between them.
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel(); foreach (var r in rows) if (r != null) { var press = r is Press; v.Children.Add(new Border { Child = r, Padding = new Thickness(press ? 0 : 12, 0, press ? 0 : 12, 0), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, v.Children.Count == 0 ? 0 : 1, 0, 0) }); } if (v.Children.Count == 0) return v; return Boxed(v);
    }
    internal FrameworkElement Boxed(UIElement inside, double pad = 0) => new Box { Part = Part.Card, Padding = default, Child = new RoundClip(12, new Border { Child = inside, Padding = new Thickness(pad) }), Margin = new Thickness(0, 1, 0, 3) };
    public override FrameworkElement Setting(string title, string? hint, UIElement? control) { var e = base.Setting(title, hint, control); e.MinHeight = 44 * Look.Density; return e; }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone) => Item2(icon, title, sub, right, click, tone, null);
    internal FrameworkElement Item2(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone, string? end)
    {
        var words = Ui.V(0, Say(title, wrap: true)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Say(sub, 12.5, c: tone switch { "warn" => T.Warn, "warm" => T.Busy, _ => T.Dim }, wrap: true)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { MinHeight = 38 * Look.Density, Margin = new Thickness(0, 7 * Look.Density, 0, 7 * Look.Density) };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 12, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (end != null) { var a = Go(end); a.Margin = new Thickness(12, 0, 3, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } if (right is FrameworkElement r) { r.Margin = new Thickness(14, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value) { var g = Cols(-1, -1.6); g.ColumnDefinitions[0].MaxWidth = 200 * Big; g.Margin = new Thickness(0, 3, 0, 3); At(g, Dim(name), 0).Also(t => { t.VerticalAlignment = VerticalAlignment.Top; t.Margin = new Thickness(0, 0, 8, 0); }); At(g, Say(value, wrap: true), 1).ToolTip = value; return g; }

    // MARK: Readings

    internal static string Said(Reading r) => r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]} {r.Of[5..]}" : r.Id == "disk" ? $"{r.Fraction * 100:0}% full" : r.Id == "net" ? r.Value : r.Past && r.Of.Length > 0 ? $"{r.Value}, {r.Of}" : r.Value;
    internal static string Behind(Reading r) => r.Id == "disk" ? $"{r.Value} {r.Of}" : r.Who.Replace(" is using the most", "") is var w && w != r.Who ? "Mostly " + w : r.Who;
    static string Told(Reading r) => $"{r.Name}, {$"{r.Value} {r.Of}".Trim()}. {r.Who}";
    /// A vital: its icon in its own color, what's behind it, how the last minutes went, and the number.
    internal FrameworkElement VitalRow(Reading r, IReadOnlyList<double>? trend)
    {
        var g = Cols(28, -1, 0, 0, 0); g.MinHeight = 52 * Big; At(g, Icon(PicOf(r.Id), 14, B(Vital(r.Id))), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.V(0, Say(r.Name), Small(Behind(r))).Also(v => v.VerticalAlignment = VerticalAlignment.Center), 1);
        FrameworkElement line = trend is { Count: > 2 } ? new Sparkline(trend, 100, new ChartPen(Vital(r.Id), 1.75, true)) { Height = 26, Width = 90, VerticalAlignment = VerticalAlignment.Center } : new Gauge(r.Fraction, Vital(r.Id), 6, r.Mark) { Width = 90 }; At(g, line, 2).Margin = new Thickness(12, 0, 12, 0); At(g, Right(Say(Said(r), 14.67, true, r.Past ? r.Warn ? T.Warn : T.Busy : null)), 3).MinWidth = 86 * Big; ((TextBlock)g.Children[^1]).TextAlignment = TextAlignment.Right; if (r.Open != null) At(g, Go(), 4).Margin = new Thickness(12, 0, 3, 0);
        g.SizeChanged += (_, e) => line.Visibility = e.NewSize.Width < 430 * Big ? Visibility.Collapsed : Visibility.Visible; var tip = r.Tip.Length > 0 ? r.Tip : null; if (r.Open == null) { AutomationProperties.SetName(g, Told(r)); g.ToolTip = tip; return g; } return new Press(Part.Line, g, r.Open, Told(r)) { ToolTip = tip };
    }
    public override FrameworkElement Line(Reading r) => VitalRow(r, null);
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var top = Cols(26, -1, 0); At(top, Icon(PicOf(r.Id), 14, B(Vital(r.Id))), 0).HorizontalAlignment = HorizontalAlignment.Left; At(top, Say(r.Name), 1); At(top, Dim(value), 2); var v = Ui.V(4, top, new Gauge(r.Fraction, Vital(r.Id), 6)); v.Margin = new Thickness(0, 0, 0, 14); v.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(v, $"{r.Name}, {value}"); return v;
    }
    public override FrameworkElement Act(HomeAction a, bool narrow) { Key p = null!; p = new Key(this, a.Title, () => a.Act(p), Kind.Gray, a.Icon) { ToolTip = a.Caption }; return p; }
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var d = Cols(26, -1, 0); At(d, Icon(icon, 14, null), 0).HorizontalAlignment = HorizontalAlignment.Left; At(d, Ui.V(0, Say(title).Also(t => t.LineHeight = 18 * Look.TextScale), Small(note).Also(t => t.LineHeight = 16 * Look.TextScale)).Also(v => v.VerticalAlignment = VerticalAlignment.Center), 1); At(d, Go(), 2).Margin = new Thickness(8, 0, 3, 0); return new Press(Part.Line, d, open, $"{title}. {note}") { Height = 44 * Big, ToolTip = note };
    }
    public override FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child) { Padding = new Thickness(pad * Look.Density), Margin = new Thickness(0, 1, 0, 3) };
    /// A big plain icon, a title, a line, and a button, in the middle.
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var i = Icon(icon, 72, B(T.Ink, 0.55)); i.Width = i.Height = 72; var v = Ui.V(6, i, Say(title.TrimEnd('.'), 26.5, true, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.Margin = new Thickness(0, 18, 0, 0); })); if (text.Length > 0) v.Children.Add(Say(text, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.MaxWidth = 460; })); if (button is FrameworkElement b) { (b as Key)?.Round(); b.Margin = new Thickness(0, 14, 0, 0); v.Children.Add(b); } foreach (FrameworkElement e in v.Children) e.HorizontalAlignment = HorizontalAlignment.Center; v.Margin = new Thickness(0, 40, 0, 40); v.HorizontalAlignment = HorizontalAlignment.Center; return v;
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => Boxed(Item2(Icon("warning", 14, B(T.Busy)), what, then, button, null, "plain", null), 0).Also(b => { b.Margin = new Thickness(0, 6, 0, 10); if (b is Box { Child: RoundClip { Child: Border x } }) x.Padding = new Thickness(12, 0, 12, 0); });
    public override FrameworkElement NeedRow(Need n) { var b = Ui.H(6); if (n.Later != null) b.Children.Add(new Key(this, "Not Now", n.Later)); b.Children.Add(new Key(this, n.Button, n.Act, Kind.Suggested)); return Item2(Icon(n.Icon, 14, n.Level >= 2 ? B(T.Busy) : null), n.Title, n.Detail, b, null, "plain", null); }

    /// Settings: its sections in a pane like the one with your folders, and the one that's open beside it.
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var list = new StackPanel { Margin = new Thickness(6, 6, 6, 6) }; foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(12, Icon(i.Icon, 14, null), Ui.Lbl(i.Title)), () => pick(i.Id), i.Title) { On = on, Height = HeightOf(Part.Nav), Margin = new Thickness(0, 0, 0, 2) }); } KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        var g = Cols(166 * Math.Min(1.25, Big), -1); At(g, new Border { Background = B(Places_), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 1, 0), Child = Ui.Scroller(list) }, 0); At(g, Middle(new Border { Child = body }, 660), 1); return g;
    }

    // MARK: Lists

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.NamesFirst(Table.Frame(cols), cols, 190); g.Height = HeightOf(Part.Head);
        for (var i = 0; i < cols.Length; i++) { var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey; var words = Ui.H(6, Ui.Lbl(c.Title, 11, FontWeights.Bold)); if (on) words.Children.Add(Icon(ascending ? "up" : "down", 9, null).Also(x => x.Width = x.Height = 11)); FrameworkElement e = words; if (c.SortKey is { } k) e = new Press(Part.Head, words, () => sort(k), $"Sort by {c.Title}") { On = on }; else foreach (var t in words.Children.OfType<TextBlock>()) t.Foreground = B(T.Dim); e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(6, 0, 6, 0); Grid.SetColumn(e, i); g.Children.Add(e); }
        return new Border { Child = g, Padding = new Thickness(12, 0, 12, 0), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1) };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) => base.TableRow(cols, cells, on, false).Also(r => { Table.NamesFirst((Grid)r.Child, cols, 190); r.Margin = new Thickness(6, 0, 6, 0); r.Padding = new Thickness(6, 0, 6, 0); });
    public override Col[] FileColumns { get; } = { new("", 34), new("Name", 0, "name"), new("Size", 86, "size", true), new("Changed", 104, "date") };
    /// A picked file is lit; its words stay as they were.
    public override bool RowPicked(RowBox row, bool on) => true;

    // MARK: Things that float

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel { Margin = new Thickness(24, 30, 24, 24) }; v.Children.Add(Say(q.Title, 20, true, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.HorizontalAlignment = HorizontalAlignment.Center; }));
        // what the sentence already names isn't listed again
        if (q.Rows.Any(r => !q.Text.Contains(r.Name, StringComparison.OrdinalIgnoreCase))) v.Children.Add(Rows(q.Rows.Select(r => (UIElement?)Item2(r.Icon.Length > 0 ? Icon(r.Icon, 14, null) : null, r.Name, r.Detail, r.Amount.Length > 0 ? Say(r.Amount, 14.67, true) : null, null, "plain", null))).Also(b => b.Margin = new Thickness(0, 14, 0, 0))); if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 14, 0, 0) }); if (q.Text.Length > 0) v.Children.Add(Say(q.Text, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(0, 10, 0, 0); }));
        var keys = q.Buttons.OrderBy(b => b.main).Select(b => new Key(this, b.label, () => done(b.id), b.main ? q.Danger ? Kind.Red : Kind.Suggested : Kind.Gray, null, true) { VerticalAlignment = VerticalAlignment.Top }.Also(x => { if (q.Danger ? b.id == "no" : b.main) x.Name = "MainButton"; })).ToList(); var wide = Math.Max(398, Math.Min(q.Width, 520)) * Math.Min(1.25, Big);
        // equal buttons side by side; one over another when the words don't fit
        var most = keys.Select(k => Wide(k)).DefaultIfEmpty(0).Max(); var stack = keys.Count > 1 && most * keys.Count + 12 * (keys.Count - 1) > wide - 48; if (stack) keys.Reverse(); Panel p = stack ? new StackPanel() : new UniformGrid { Rows = 1, Margin = new Thickness(-6, 0, -6, 0) }; foreach (var k in keys) { k.Margin = stack ? new Thickness(0, 0, 0, 8) : new Thickness(6, 0, 6, 0); p.Children.Add(k); } v.Children.Add(new Border { Child = p, Margin = new Thickness(0, 20, 0, 0) });
        var box = new Box(Part.Dialog, new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }) { Padding = default, Width = wide, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) }; Float(box); return box;
    }
    protected override void Float(FrameworkElement e) { if (e is Box) { var x = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, Opacity = 0.22, BlurRadius = 24, ShadowDepth = 4, Direction = 270 }; x.Freeze(); e.Effect = x; } }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(14, Say(text, c: Colors.White)); if (action != null) { var t = Say(action, 14.67, true, Colors.White); var ground = new Border { Child = t, CornerRadius = new CornerRadius(17 * Big), Background = B(Colors.White, 0.13), Padding = new Thickness(17, 0, 17, 0) }; var b = new Press(Part.Act, ground, act, action) { Height = 34 * Big, Padding = default, VerticalContentAlignment = VerticalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Center }; b.Changed += s => ground.Background = B(Colors.White, s.Down ? 0.32 : s.Hover || s.Focus ? 0.22 : 0.13); row.Children.Add(b); }
        var shut = new Press(Part.Act, Icon("close", 14, Brushes.White), close, "Close") { Width = 30, Height = 34, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(-8, 0, 0, 0) }; row.Children.Add(shut);
        // in the middle of the page, not of the window, and over a bar along the bottom
        said = new Box(Part.Toast, row) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom }; Settle(); return said;
    }
    Box? said;
    /// Another page may have a bar along the bottom: the message moves out of its way.
    internal void Settle() { if (said != null) said.Margin = new Thickness((View?.SideWide ?? 232) + 12, 0, 12, View?.HasFoot == true ? 76 : 24); }
    /// A window button: a gray circle, twenty-four across.
    internal Press Cap(Window w, Caption.Do what)
    {
        var path = what switch { Caption.Do.Close => "M4.5 4.5L11.5 11.5M11.5 4.5L4.5 11.5", Caption.Do.Minimize => "M4 11H12", _ => w.WindowState == WindowState.Maximized ? "M4 6.5H9.5V12H4ZM6.8 4H12V9.2" : "M4.8 4.8H11.2V11.2H4.8Z" }; var ground = new Border { Width = 24, Height = 24, CornerRadius = new CornerRadius(12), Background = B(Chosen), Child = new Sketch(16, 16, 16, new Sketch.Stroke(path, 2, T.Ink)) { HorizontalAlignment = HorizontalAlignment.Center } };
        var b = new Press(Part.Act, ground, null, what.ToString()) { Width = 35, Height = 47, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Center, Focusable = false, VerticalAlignment = VerticalAlignment.Center }; Caption.Wire(b, w, what); b.Changed += s => ground.Background = B(s.Down ? ButtonDown : s.Hover ? ButtonHover : Chosen); return b;
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 47 }; var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag); bar.Children.Add(Say(Caps(title), 14.67, true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(50, 0, 50, 0); t.IsHitTestVisible = false; })); bar.Children.Add(Cap(w, Caption.Do.Close).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.Margin = new Thickness(0, 0, 6, 0); }));
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(body); return new Border { Background = B(T.Dark ? DialogC : T.Bg), BorderBrush = B(T.WindowEdge), BorderThickness = new Thickness(1), Child = d };
    }
    public override FrameworkElement PanelFrame(UIElement body) { var shade = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, Opacity = 0.2, BlurRadius = 14, ShadowDepth = 2, Direction = 270 }; shade.Freeze(); return new Grid { Margin = new Thickness(14), Children = { new Border { Background = B(MenuC), CornerRadius = new CornerRadius(15), Effect = shade }, new Box(Part.Panel, body) { Padding = default } } }; }
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); void Leave(Action a) { p.Close(); a(); } var tabs = p.Tabs(); tabs.Margin = new Thickness(10, 10, 10, 0); p.Body.Margin = new Thickness(16, 12, 16, 0); p.Pulse.Margin = default; var says = new Live(() => Ui.H(9, Say($"{Vitals.Bpm:0} bpm", 14.67, true), Dim(Vitals.Word))) { Margin = new Thickness(16, 12, 16, 2) };
        var foot = Cols(-1, 8, 0); foot.Margin = new Thickness(10, 6, 10, 10); At(foot, new Key(this, "Open Triage", () => Leave(TriageApplication.Current.ShowMain)), 0); var set = new Press(Part.Other, Icon("settings", 14, null), () => Leave(() => TriageApplication.Current.Go("settings")), "Settings") { Width = 34, Height = 34 * Big, Padding = default, ToolTip = "Settings" }; At(foot, set, 2); var space = new Key(this, "Free Up Space", () => Leave(() => TriageApplication.Current.Go("clean"))) { Margin = new Thickness(10, 8, 10, 0) };
        return PanelFrame(new StackPanel { Width = 316 * Math.Min(1.3, Big), Margin = new Thickness(1), Children = { tabs, says, Trace(p.Pulse, 56), p.Body, space, foot } });
    }
}
