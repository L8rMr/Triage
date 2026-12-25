using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class AppleProSkin
{
    // MARK: Pressed things

    /// `tall`: 28 is a small button with square corners; 36 and 44 are capsules.
    internal Press Btn(string text, Action act, bool main = false, string? icon = null, double tall = 28)
    {
        var words = W(text, tall > 40 ? 15 : 13, main || tall > 30 ? 1 : 0); words.ClearValue(TextBlock.ForegroundProperty); UIElement inside = words; if (icon != null) inside = Ui.H(7, new KitIcon(Kit.Name(icon) ?? "info", 16), words); var side = tall > 40 ? 24.0 : tall > 30 ? 18 : 12; return new Press(main ? Part.Main : Part.Other, inside, act, text) { Height = Up(tall), Padding = new Thickness(side, 0, side, 0), Tag = text, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, icon, small ? 24 : 28);
    public override FrameworkElement Link(string text, Action act) => TextLink(text, act).Also(p => p.Margin = new Thickness(4, 0, 4, 0));
    internal Press TextLink(string text, Action act, string? icon = null)
    {
        var t = W(text, 13, 0, Go); UIElement inside = t; if (icon != null) inside = Ui.H(8, new KitIcon(Kit.Name(icon) ?? "info", 18) { Foreground = InkB }, t); var p = new Press(Part.Link, inside, act, text) { Padding = new Thickness(0), Height = Up(20), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left }; p.Changed += s => t.TextDecorations = s.Hover ? TextDecorations.Underline : null; return p;
    }
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) => new Press(Part.Icon, Icon(icon, size, null, on), act, tip ?? icon) { Width = Up(28), Height = Up(28), On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) { Press p = null!; p = new Press(Part.Switch, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = 40, Height = 22, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow, Uid = "switch" }; return p; }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => W(AquaSkin.Title(text), 15, 1);
    public override FrameworkElement Label(string text) => W(text, 11, 1, Dim);
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, W(n > 9 ? "9+" : $"{n}", 11, 1, Brushes.White).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)) { Height = HeightOf(Part.Badge), MinWidth = HeightOf(Part.Badge), IsHitTestVisible = false };
    /// "78 bpm Calm", the number large.
    internal FrameworkElement Rate(double size) { var t = W("", size, 1); t.LineHeight = double.NaN; t.Inlines.Clear(); t.Inlines.Add(new Run($"{Vitals.Bpm:0}")); t.Inlines.Add(new Run(" bpm") { FontSize = 15 * Look.TextScale, FontWeight = FontWeights.Normal, Foreground = Dim }); t.Inlines.Add(new Run($"   {Vitals.Word}") { FontSize = 15 * Look.TextScale }); System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); AutomationProperties.SetName(t, $"Heart, {Vitals.Bpm:0} beats per minute, {Vitals.Word.ToLowerInvariant()}"); return t; }
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Rate(small ? 32 : 40);

    // MARK: Pages: a large title, one gray line, and room

    public override double PageWidth => 1120; internal const double TopRoom = 60;
    internal FrameworkElement TitleAp(string title, string under, FrameworkElement? right = null)
    {
        var h = W(title, 26, 2, wrap: true); AutomationProperties.SetHeadingLevel(h, AutomationHeadingLevel.Level1); var v = Ui.V(0, h); if (under.Length > 0) v.Children.Add(W(under, 15, 0, Dim, true).Also(t => { t.MaxWidth = 720; t.Margin = new Thickness(0, 2, 0, 0); })); if (right == null) return v; var d = new DockPanel(); right.VerticalAlignment = VerticalAlignment.Center; right.Margin = new Thickness(20, 0, 0, 0); DockPanel.SetDock(right, Dock.Right); d.Children.Add(right); d.Children.Add(v); return d;
    }
    public override FrameworkElement PageHead(PageSpec p) => TitleAp(p.Name, string.Join(" ", new[] { p.Sentence, p.Note }.Where(x => !string.IsNullOrEmpty(x))), p.Actions as FrameworkElement);
    /// A page that scrolls under the toolbar.
    internal ScrollViewer Flow(FrameworkElement col, bool wide = false) { col.Margin = new Thickness(24, Up(TopRoom), 32, 32); if (!wide) col.MaxWidth = PageWidth; return new ScrollAp { Content = new LeftColumn { Child = col } }; }
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings") return p.Body.Count > 0 ? p.Body[0] : new Border(); var head = PageHead(p); head.Margin = new Thickness(0, 0, 0, 14);
        if (p.Fill) { var d = new DockPanel { Margin = new Thickness(24, Up(TopRoom), 24, 20) }; DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); } for (var i = 0; i < p.Body.Count; i++) { if (i < p.Body.Count - 1) DockPanel.SetDock(p.Body[i], Dock.Top); d.Children.Add(p.Body[i]); } return d; }
        var col = new StackPanel(); col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); var s = Flow(col); if (p.Foot is not FrameworkElement f) return s; f.Margin = new Thickness(24, 0, 32, 0); f.MaxWidth = PageWidth; ((FrameworkElement)((LeftColumn)s.Content).Child).Margin = new Thickness(24, Up(TopRoom), 32, 10); return new FootPanel(s, new LeftColumn { Child = f });
    }
    internal Border Hair(double above = 0, double below = 0) => new() { Height = 1, Background = LineB, Margin = new Thickness(0, above, 0, below), SnapsToDevicePixels = true };
    public override FrameworkElement Foot(string title, string note, UIElement? button) { if (button is Press { Part: Part.Main } b) { b.Height = Up(36); b.Padding = new Thickness(18, 0, 18, 0); } return Ui.V(0, Hair(), Ui.Row(Ui.V(0, W(title, 15, 1), W(note, 13, 0, Dim, true)), button).Also(r => r.Margin = new Thickness(0, 12, 0, 16))); }
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids) { var v = new StackPanel { Margin = new Thickness(0, 22 * Look.Density, 0, 0) }; if (title.Length > 0) v.Children.Add(Heading(title)); if (note != null) v.Children.Add(W(note, 13, 0, Dim, true).Also(t => { t.MaxWidth = 720; t.Margin = new Thickness(0, 1, 0, 0); })); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 8 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v; }
    /// Rows with a hairline between them; settings sit together on one soft gray group.
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var l = rows.OfType<UIElement>().ToList(); var form = l.Count > 0 && l.All(r => r.Uid == "setting"); var v = new StackPanel(); for (var i = 0; i < l.Count; i++) { if (i > 0 || !form) v.Children.Add(Hair()); v.Children.Add(l[i]); } if (l.Count > 0 && !form) v.Children.Add(Hair()); return form ? new Box(Part.Card, v) { Padding = new Thickness(14, 2, 14, 2) } : v;
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(0, W(title, 13, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(W(hint, 12, 0, Dim, true).Also(t => t.MaxWidth = 540)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { Uid = "setting", MinHeight = Up(40) * Look.Density, Margin = new Thickness(0, 4 * Look.Density, 0, 4 * Look.Density) }; if (control is FrameworkElement c) { c.Margin = new Thickness(20, 0, 0, 0); if (c.VerticalAlignment == VerticalAlignment.Stretch) c.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(c, Dock.Right); d.Children.Add(c); } d.Children.Add(words); return d;
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, W(title, 13, 1)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(W(sub, 13, 0, tone == "warn" ? B(T.Warn) : tone == "warm" ? B(T.Busy) : Dim, true)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { MinHeight = Up(40) * Look.Density, Margin = new Thickness(0, 5 * Look.Density, 0, 5 * Look.Density), Background = Brushes.Transparent }; if (icon is FrameworkElement i) { i.Margin = new Thickness(1, 0, 13, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement Fact(string name, string value) { var g = new Grid { Margin = new Thickness(0, 3, 0, 3) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(3, GridUnitType.Star), MaxWidth = 226 * Big }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(5, GridUnitType.Star) }); g.Children.Add(W(name, 13, 0, Dim, true).Also(t => { t.VerticalAlignment = VerticalAlignment.Top; t.Margin = new Thickness(0, 0, 14, 0); })); var v = W(value, 13, wrap: true); v.ToolTip = value; Grid.SetColumn(v, 1); g.Children.Add(v); return g; }

    internal static string IconOf(string reading) => AquaSkin.IconOf(reading); internal static string Short(Reading r) => AquaSkin.Short(r);
    public override FrameworkElement Line(Reading r)
    {
        var g = new Grid { MinHeight = Up(45) * Look.Density, Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(36), new GridLength(272 * Big), new GridLength(1, GridUnitType.Star), new GridLength(132 * Big), new GridLength(r.Open == null ? 0 : 22) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c, double right = 0) { e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(0, 0, right, 0); Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(new KitIcon(IconOf(r.Id), 20) { HorizontalAlignment = HorizontalAlignment.Left }, 0); Put(Ui.V(0, W(r.Name, 13, 1), r.Who.Length > 0 ? W(r.Who.TrimEnd('.'), 13, 0, Dim, true) : null!).Also(v => { foreach (FrameworkElement x in v.Children) x.Margin = new Thickness(0, x == v.Children[0] ? 5 : 0, 0, x == v.Children[^1] ? 5 : 0); }), 1, 10); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn }, 2); Put(W(Short(r), 13, 1, r.Past ? B(T.Busy) : null).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); if (r.Open != null) Put(new KitIcon("forward", 12) { Foreground = Dim, HorizontalAlignment = HorizontalAlignment.Right }, 4); g.SizeChanged += (_, e) => g.ColumnDefinitions[1].Width = new GridLength(e.NewSize.Width < 700 * Big ? 190 * Big : 272 * Big);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}"; return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = Up(28) }; foreach (var w in new[] { new GridLength(27), new GridLength(68 * Big), new GridLength(1, GridUnitType.Star), new GridLength(98 * Big) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); } Put(new KitIcon(IconOf(r.Id), 18) { HorizontalAlignment = HorizontalAlignment.Left }, 0); Put(W(r.Name), 1); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, Height = 6 }, 2); Put(W(value, 13, 0, Dim).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open) { var d = new DockPanel { Margin = new Thickness(8, 7, 8, 7) }; var i = new KitIcon(Kit.Name(icon) ?? "tools", 24) { Margin = new Thickness(0, 0, 12, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Ui.V(0, W(title, 13, 1), W(note, 13, 0, Dim, true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Press(Part.Tile, d, open, $"{title}. {note}") { Cursor = Cursors.Arrow, Margin = new Thickness(-8, 0, 0, 0) }; }
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button) { var v = Ui.V(3, new KitIcon(Kit.Name(icon) ?? "info", 40) { Foreground = K("mark"), Margin = new Thickness(0, 0, 0, 8) }, W(title.TrimEnd('.'), 17, 2).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center), W(text, 13, 0, Dim, true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; t.MaxWidth = 420; })); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Center; v.Children.Add(b); b.Margin = new Thickness(0, 14, 0, 0); } return v.Also(x => x.Margin = new Thickness(0, 48, 0, 48)); }
    public override FrameworkElement Trouble(string what, string then, UIElement? button) { var d = new DockPanel { Margin = new Thickness(0, 10, 0, 10) }; var i = new KitIcon("warning", 20) { Foreground = K("warnSymbol"), Margin = new Thickness(0, 0, 13, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (button is FrameworkElement b) { b.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); } var v = Ui.V(0, W(what, 13, 1, wrap: true)); if (then.Length > 0) v.Children.Add(W(then, 13, 0, Dim, true)); d.Children.Add(v); return d; }
    public override FrameworkElement NeedRow(Need n)
    {
        var d = new DockPanel { MinHeight = Up(32) }; var i = new KitIcon(n.Id.StartsWith("ask:") ? "ai" : Kit.Name(n.Icon) ?? "warning", 22) { Foreground = K("warnSymbol"), Margin = new Thickness(0, 0, 13, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var go = Ui.H(10); if (n.Later != null) go.Children.Add(TextLink("Not Now", n.Later)); go.Children.Add(Btn(n.Button, n.Act)); go.VerticalAlignment = VerticalAlignment.Center; go.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(go, Dock.Right); d.Children.Add(go); d.Children.Add(Ui.V(0, W(n.Title.TrimEnd('.'), 13, 1, wrap: true), W(n.Detail, 13, 0, Dim, true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Box(Part.Need, d);
    }
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var l = new StackPanel(); foreach (var i in items) { var on = i.Id == now; l.Children.Add(new Press(Part.Nav, Ui.H(9, new KitIcon(Kit.Name(i.Icon) ?? "settings", 18), W(i.Title, 13, on ? 1 : 0)), () => pick(i.Id), i.Title) { On = on, Height = Up(28), Kind = AutomationControlType.TabItem, HorizontalContentAlignment = HorizontalAlignment.Left, Cursor = Cursors.Arrow }); }
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(152 * Big + 40) }); g.ColumnDefinitions.Add(new ColumnDefinition()); l.Margin = new Thickness(16, Up(TopRoom + 42), 16, 16); g.Children.Add(Ui.Scroller(l)); var col = Ui.V(0, W("Settings", 26, 2).Also(t => { t.Text = items.First(i => i.Id == now).Title; t.Margin = new Thickness(0, 0, 0, 14); }), body); var s = Flow(col); col.MaxWidth = 760; Grid.SetColumn(s, 1); g.Children.Add(s); var name = W("Settings", 26, 2); name.VerticalAlignment = VerticalAlignment.Top; name.Margin = new Thickness(24, Up(TopRoom), 0, 0); g.Children.Add(name); g.Children.Add(new Border { Width = 1, Background = LineB, HorizontalAlignment = HorizontalAlignment.Right, SnapsToDevicePixels = true }); return g;
    }

    // MARK: Lists

    static Col[] Fitted(Col[] cols) { var o = cols.ToArray(); for (var i = 0; i < o.Length && o[i].Title.Length == 0; i++) o[i] = o[i] with { Width = Math.Min(o[i].Width, 34) / Big }; return o; }
    static bool IsFolder(Col[] cols) => cols.Any(c => c.SortKey == "date" && c.Width == 158);
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.Frame(Fitted(cols)); var folder = IsFolder(cols); if (folder) Table.NamesFirst(g, Fitted(cols), 190); g.Height = Up(28); for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey; var t = W(c.Title, 11, 1, on ? null : Dim); var h = Ui.H(5, t); if (on) h.Children.Add(new KitIcon(ascending ? "up" : "down", 11)); FrameworkElement e = h; if (c.SortKey is { } k) e = new Press(Part.Head, h, () => sort(k), $"Sort by {c.Title}") { On = on, Cursor = Cursors.Arrow, HorizontalContentAlignment = HorizontalAlignment.Left }; e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(7, 0, 7, 0); Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new Border { Child = g, BorderBrush = LineB, BorderThickness = new Thickness(0, 0, 0, 1), Padding = folder ? new Thickness(18, 0, 18, 0) : new Thickness(8, 0, 8, 0), Margin = new Thickness(0, 0, 0, folder ? 0 : 3), SnapsToDevicePixels = true };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var g = Table.Frame(Fitted(cols)); if (IsFolder(cols)) Table.NamesFirst(g, Fitted(cols), 190); for (var i = 0; i < cols.Length && i < cells.Count; i++) { if (cells[i] is not FrameworkElement e) continue; e.Margin = new Thickness((cols[i].Title.Length == 0 && i < cols.Length - 1 ? 2 : 7) + e.Margin.Left, 0, cols[i].Title.Length == 0 && i < cols.Length - 1 ? 0 : 7, 0); e.VerticalAlignment = VerticalAlignment.Center; if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right; if (IsFolder(cols) && cols[i].SortKey == "size" && e is TextBlock t) t.Foreground = Dim; Grid.SetColumn(e, i); g.Children.Add(e); }
        return new RowBox { Child = g, On = on, Alt = alt, Cursor = Cursors.Arrow, MinHeight = Up(28) * Look.Density, Padding = new Thickness(8, IsFolder(cols) ? 0 : 3, 8, IsFolder(cols) ? 0 : 3) };
    }
    static readonly ConditionalWeakTable<RowBox, List<(TextBlock t, Brush was)>> inks = new();
    /// A chosen row is green, and every word in it white, in light and dark.
    public override bool RowPicked(RowBox row, bool on)
    {
        if (inks.TryGetValue(row, out var l)) { foreach (var (t, was) in l) t.Foreground = was; inks.Remove(row); } if (!on) return true; var now = new List<(TextBlock, Brush)>(); void Walk(object? o) { if (o is TextBlock t) { now.Add((t, t.Foreground)); t.Foreground = B(ButtonText); } else if (o is Panel p) foreach (var c in p.Children) Walk(c); else if (o is Decorator d and not Box) Walk(d.Child); } Walk(row.Child); inks.Add(row, now); return true;
    }
    public override Thickness ListPad => new(10, 4, 10, 12); public override Thickness HeadPad => default;

    // MARK: Questions, messages, and windows of their own

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel(); v.Children.Add(new KitIcon(q.Icon == "ai" ? "ai" : "appmark", q.Icon == "ai" ? 32 : 48) { HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 0, 0, 12) }); v.Children.Add(W(q.Title, 15, 2, wrap: true)); var listed = q.Rows.Count > 0 && q.From != "Free Up Space"; if (q.Text.Length > 0) v.Children.Add(W(q.Text, 13, wrap: true).Also(t => t.Margin = new Thickness(0, 6, 0, 0)));
        if (listed) { var rows = q.Rows.Select(r => (UIElement?)Ui.Row(Ui.V(0, W(r.Name, 13, 1, wrap: true), r.Detail.Length > 0 ? W(r.Detail, 12, 0, Dim, true) : null!), r.Amount.Length > 0 ? W(r.Amount, 13, 1) : null).Also(x => x.Margin = new Thickness(0, 6, 0, 6))); v.Children.Add(Rows(rows).Also(x => x.Margin = new Thickness(0, 12, 0, 0))); } if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) });
        var d = new DockPanel(); var buttons = DialogButtons(q, done); buttons.Margin = new Thickness(0, 18, 0, 0); DockPanel.SetDock(buttons, Dock.Bottom); d.Children.Add(buttons); d.Children.Add(Ui.Scroller(v)); return new Border { Child = new Box(Part.Dialog, d), Width = (q.Body != null || listed ? Math.Max(420, Math.Min(520, q.Width)) : q.Buttons.Count > 2 ? 380 : 320) * Math.Min(1.3, Big), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20), Effect = Deep };
    }
    static readonly System.Windows.Media.Effects.DropShadowEffect Deep = Soft(48, 16, 0.30); static System.Windows.Media.Effects.DropShadowEffect Soft(double blur, double depth, double dark) { var e = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, Opacity = dark, BlurRadius = blur, ShadowDepth = depth, Direction = 270 }; e.Freeze(); return e; }
    /// Side by side and the same size, Cancel first.
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done) { var g = new UniformGrid { Rows = 1, Margin = new Thickness(-4, 0, -4, 0) }; foreach (var b in q.Buttons) { var p = Btn(b.label, () => done(b.id), b.main, tall: 36); p.Padding = new Thickness(8, 0, 8, 0); p.Margin = new Thickness(4, 0, 4, 0); if (b.main) p.Name = "MainButton"; g.Children.Add(p); } return g; }
    protected override void Float(FrameworkElement e) => e.Effect = Deep;
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(12, new KitIcon(text.Contains("Recycle Bin") ? "trash" : "check", 18), W(text)); var b = Btn(action ?? "OK", action != null ? act : close, tall: 30); b.Padding = new Thickness(14, 0, 14, 0); if (b.Content is TextBlock t) t.FontWeight = FontWeights.SemiBold; row.Children.Add(b); var left = (TriageApplication.Current?.Main?.View as ShellAp)?.ColumnDefinitions[0].Width.Value ?? 0; return new Box(Part.Toast, row) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(left + 16, 16, 16, 44) };
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 44, Background = Brushes.Transparent }; Caption.Drag(bar, w); bar.Children.Add(W(title, 15, 2).Also(t => { t.Margin = new Thickness(20, 0, 60, 0); t.IsHitTestVisible = false; })); bar.Children.Add(Caption.Button(w, Caption.Do.Close, new Size(44, 32)).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.VerticalAlignment = VerticalAlignment.Top; })); DockPanel.SetDock(bar, Dock.Top); return new Border { Background = B(T.Bg), Child = new DockPanel { Children = { bar, body } } };
    }
    public override FrameworkElement PanelFrame(UIElement body) => new Border { Child = new Box(Part.Panel, body) { Padding = new Thickness(0) }, Margin = new Thickness(18, 10, 18, 26), Effect = Soft(26, 8, 0.28) };
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); p.Pulse.Height = 56; p.Pulse.Margin = new Thickness(0, 8, 0, 14); p.Body.Margin = new Thickness(16, 0, 16, 0); var top = new Live(() => Ui.Row(Rate(26), W(Vitals.Computer, 13, 0, Dim).Also(t => { t.VerticalAlignment = VerticalAlignment.Bottom; t.Margin = new Thickness(0, 0, 0, 4); }))) { Margin = new Thickness(16, 14, 16, 0) }; var pulse = new Border { Child = p.Pulse, ClipToBounds = true };
        var g = new UniformGrid { Rows = 1, Margin = new Thickness(12, 0, 12, 0) }; foreach (var (t, act) in new (string, Action)[] { ("Open Triage", TriageApplication.Current.ShowMain), ("Free Up Space", () => TriageApplication.Current.Go("clean")) }) { var b = Btn(t, () => { p.Close(); act(); }, tall: 36); b.Margin = new Thickness(4, 0, 4, 0); b.Padding = new Thickness(6, 0, 6, 0); g.Children.Add(b); } var v = new StackPanel { Width = 320 * Math.Min(1.3, Big), Margin = new Thickness(0, 0, 0, 16), Children = { top, pulse, new Border { Child = p.Tabs(), Margin = new Thickness(16, 0, 16, 12) }, p.Body } }; if (Slot("tray", null) is { } extra) v.Children.Add(extra); v.Children.Add(Hair(12, 14).Also(h => h.Margin = new Thickness(16, 12, 16, 14))); v.Children.Add(g); return PanelFrame(v);
    }
}

/// A page's scroller: its bar starts under the toolbar.
sealed class ScrollAp : ScrollViewer
{
    public ScrollAp() { VerticalScrollBarVisibility = ScrollBarVisibility.Auto; HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled; Focusable = false; WholeRows.On(this); }
    public override void OnApplyTemplate() { base.OnApplyTemplate(); if (GetTemplateChild("PART_VerticalScrollBar") is FrameworkElement b) b.Margin = new Thickness(0, AppleProSkin.Up(54), 1, 6); }
}
