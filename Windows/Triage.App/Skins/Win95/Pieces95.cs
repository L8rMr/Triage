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

/// Alt and an underlined letter presses the button that has it, wherever the keyboard is (never the letter alone: a letter in a list of
/// files must not move one to the Recycle Bin).
static class Keys95
{
    static readonly List<(char key, WeakReference<FrameworkElement> e, Action act)> all = new();
    public static void Add(char key, FrameworkElement e, Action act)
    {
        var item = (char.ToUpperInvariant(key), new WeakReference<FrameworkElement>(e), act);
        e.Loaded += (_, _) => { all.RemoveAll(x => ReferenceEquals(x.act, act)); all.Add(item); }; e.Unloaded += (_, _) => all.RemoveAll(x => ReferenceEquals(x.act, act));
    }
    public static bool Press(char key, Window w)
    {
        // the newest first: a question's buttons before the page's
        for (var i = all.Count - 1; i >= 0; i--)
            if (all[i].key == key && all[i].e.TryGetTarget(out var e) && e.IsVisible && e.IsEnabled && Window.GetWindow(e) == w) { all[i].act(); return true; }
        return false;
    }
}

public sealed partial class Win95Skin
{
    // MARK: Words with an access key

    /// "Speed _Up": the letter after the _ is underlined.
    internal TextBlock Keyed(string marked, bool bold = false)
    {
        var t = T0("", bold); t.ClearValue(TextBlock.ForegroundProperty); t.VerticalAlignment = VerticalAlignment.Center; t.Inlines.Clear(); t.TextTrimming = TextTrimming.None; var at = marked.IndexOf('_');
        if (at < 0 || at == marked.Length - 1) { t.Text = marked; return t; }
        t.Inlines.Add(new System.Windows.Documents.Run(marked[..at])); t.Inlines.Add(new System.Windows.Documents.Run(marked.Substring(at + 1, 1)) { TextDecorations = TextDecorations.Underline }); t.Inlines.Add(new System.Windows.Documents.Run(marked[(at + 2)..]));
        return t;
    }
    internal static string Plain(string marked) => marked.Replace("_", "");
    internal static void Click(Press p) { if (p.IsEnabled) p.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, p)); }
    static void WireKey(Press p, string marked) { var at = marked.IndexOf('_'); if (at >= 0 && at < marked.Length - 1) Keys95.Add(marked[at + 1], p, () => { p.Focus(); Click(p); }); }

    /// Words that turn into gray ones with a white edge when they're off.
    FrameworkElement Fades(TextBlock words, TextBlock copy, out Action<State> follow)
    {
        copy.Foreground = W95.Hi; copy.Visibility = Visibility.Hidden; copy.RenderTransform = new TranslateTransform(One, One);
        follow = s => copy.Visibility = s.Off ? Visibility.Visible : Visibility.Hidden;
        return new Grid { Children = { copy, words } };
    }

    internal FrameworkElement Drained(string marked) { var g = Fades(Keyed(marked), Keyed(marked), out var follow); follow(new State(Off: true)); return g; }
    internal Press Btn(string marked, Action act, bool main = false, string? icon = null, double min = 75)
    {
        var g = Fades(Keyed(marked), Keyed(marked), out var follow); var part = main ? Part.Main : Part.Other;
        var p = new Press(part, icon == null ? g : Ui.H(4, new Glyph95(icon), g), act, Plain(marked)) { Height = HeightOf(part), MinWidth = min, Tag = Plain(marked), Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center };
        p.Changed += follow; follow(p.State); WireKey(p, marked);
        return p;
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text.Replace("_", " "), act, main, icon, small ? 60 : 75);
    public override FrameworkElement Link(string text, Action act) => new Press(Part.Link, Ui.Lbl(text).Also(t => t.TextDecorations = TextDecorations.Underline), act, text) { Height = HeightOf(Part.Link) };

    /// A toolbar's button: a picture, with words when there's room.
    internal Press Tool(string icon, string? marked, Action act, string tip, bool on = false)
    {
        var g = new Glyph95(icon); FrameworkElement inside = g; Action<State>? words = null;
        if (marked != null) { var w = Fades(Keyed(marked), Keyed(marked), out var follow); words = follow; inside = Ui.H(4, g, w); }
        var p = new Press(Part.Icon, inside, act, marked != null ? Plain(marked) : tip) { Height = HeightOf(Part.Icon), Padding = marked != null ? new Thickness(5, 0, 7, 0) : new Thickness(0), On = on, ToolTip = tip, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center };
        if (marked == null) p.Width = 23 + Grow; else WireKey(p, marked);
        void Follow(State s) { g.Off = s.Off; words?.Invoke(s); } p.Changed += Follow; Follow(p.State);
        return p;
    }
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        var e = Icon(icon, size, null, on); if (e is KitIcon) e = new Glyph95(icon);
        var p = new Press(Part.Icon, e, act, tip ?? icon) { Width = 23 + Grow, Height = HeightOf(Part.Icon), On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
        if (e is Glyph95 g) { p.Changed += s => g.Off = s.Off; }
        return p;
    }

    /// Up to three: round buttons. More: a drop-down. Across a whole panel: tabs.
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        if (wide) return Tabs95(items.Select(i => (i.label, Equals(i.value, current), (Action)(() => pick(i.value)))).ToList());
        if (items.Count > 3) return Ui.Combo(items, current, pick, 130 + 4 * Grow);
        var p = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var (v, label) in items)
        {
            var val = v; var words = T0(label); words.VerticalAlignment = VerticalAlignment.Center;
            var h = Ui.H(5, Radio(Equals(v, current), () => pick(val), label), words); h.Background = Brushes.Transparent; h.Margin = new Thickness(p.Children.Count > 0 ? 12 : 0, 0, 0, 0); h.MouseLeftButtonUp += (_, _) => pick(val); p.Children.Add(h);
        }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle);
        return p;
    }
    /// The chosen tab is taller, wider, and covers the edge of the page under it.
    internal FrameworkElement Tabs95(List<(string label, bool on, Action pick)> items)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(2, 0, 0, 0), Height = 22 + Grow };
        foreach (var (label, on, pick) in items)
        {
            var t = new Press(Part.Choice, Ui.Lbl(label), pick, label) { On = on, Kind = System.Windows.Automation.Peers.AutomationControlType.TabItem, Cursor = Cursors.Arrow, Height = (on ? 24 : 20) + Grow, Margin = on ? new Thickness(-2, 0, -2, -2) : new Thickness(0, 2, 0, 0), Padding = on ? new Thickness(9, 0, 9, 1) : new Thickness(7, 0, 7, 0), VerticalAlignment = VerticalAlignment.Top };
            Panel.SetZIndex(t, on ? 1 : 0); p.Children.Add(t);
        }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle);
        return p;
    }
    /// Tabs on the page they belong to.
    internal FrameworkElement Sheet(FrameworkElement tabs, UIElement page, Thickness pad)
    {
        var d = new DockPanel(); Panel.SetZIndex(tabs, 1); DockPanel.SetDock(tabs, Dock.Top); d.Children.Add(tabs); d.Children.Add(new Frame95(Bevel.Button, page) { Padding = pad, Fill = Ground.Plain(Color.FromRgb(0xC0, 0xC0, 0xC0)) });
        return d;
    }

    public override FrameworkElement Tick(bool on, bool partial, double size, Action? act, string? name) =>
        act == null ? new Box { Part = Part.Tick, On = on, Partial = partial, Width = 13, Height = 13, VerticalAlignment = VerticalAlignment.Center } : new Press(Part.Tick, null, act, name) { On = on, Partial = partial, Width = 13, Height = 13, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    /// There were none: a check box that says what is on.
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name)
    {
        Press p = null!; p = new Press(Part.Tick, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = 13, Height = 13, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow, Kind = System.Windows.Automation.Peers.AutomationControlType.CheckBox, Uid = "switch" };
        return p;
    }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => T0(text, true);
    public override FrameworkElement Label(string text) => T0(text);
    public override FrameworkElement Tag(string text, string tone) => T0(text).Also(t => t.VerticalAlignment = VerticalAlignment.Center);
    public override FrameworkElement Badge(int n) => T0($"({n})");
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Rich($"**{value} {unit}** {word}");

    /// A thin sunken panel with a fact in it.
    internal FrameworkElement Cell(UIElement words, double width = double.NaN) => new Frame95(Bevel.Status, words) { Padding = new Thickness(6, 3, 6, 4), Width = width };
    /// A box with its name in the top edge.
    internal FrameworkElement Group(string name, UIElement inside, Thickness? pad = null)
    {
        var g = new Grid(); g.Children.Add(new Frame95(null, null) { Margin = new Thickness(0, name.Length > 0 ? 6 + Math.Floor(Grow / 2) : 0, 0, 0) });
        g.Children.Add(new Border { Child = inside, Padding = pad ?? new Thickness(9, 12, 9, 9), Margin = new Thickness(1, name.Length > 0 ? 7 + Grow : 1, 2, 2) });
        if (name.Length > 0) g.Children.Add(new Border { Child = T0(name), Background = Ground.Plain(Color.FromRgb(0xC0, 0xC0, 0xC0)), Padding = new Thickness(3, 0, 3, 0), Margin = new Thickness(8, 0, 8, 0), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top });
        return g;
    }
    internal FrameworkElement Rule95(double above, double below) => new Rule95 { Margin = new Thickness(0, above, 0, below) };

    // MARK: Lists

    /// The first columns with no name are the picture's: as narrow as a picture, under the first name.
    Col[] Fit(Col[] cols) { var o = cols.ToArray(); for (var i = 0; i < o.Length && o[i].Title.Length == 0; i++) o[i] = o[i] with { Width = Math.Min(o[i].Width, 20) / Math.Max(1, Look.TextScale) }; return o; }

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var fit = Fit(cols); var g = Table.Frame(fit); g.Height = HeightOf(Part.Head); var from = 0;
        for (var i = 0; i < cols.Length; i++)
        {
            if (cols[i].Title.Length == 0 && i < cols.Length - 1) continue;      // the next one covers it
            var c = cols[i]; var words = Ui.H(6, Ui.Lbl(c.Title)); var on = c.SortKey != null && c.SortKey == sortKey;
            if (on) words.Children.Insert(c.Right ? 0 : 1, new Mark95(ascending ? W95.Up : W95.Down) { Width = 9, Height = 9, Margin = new Thickness(c.Right ? 0 : 6, 0, c.Right ? 6 : 0, 0) }.Also(m => System.Windows.Documents.TextElement.SetForeground(m, W95.Shadow)));
            words.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; words.Margin = new Thickness(6, 0, 6, 1); words.VerticalAlignment = VerticalAlignment.Center;
            FrameworkElement e = c.SortKey is { } key ? new HeadPress(words, () => sort(key), $"Sort by {c.Title}") : new Frame95(Bevel.Button, words);
            Grid.SetColumn(e, from); Grid.SetColumnSpan(e, i - from + 1); g.Children.Add(e); from = i + 1;
        }
        return new Head95 { Child = g };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var fit = Fit(cols); var g = Table.Frame(fit); var named = false;
        for (var i = 0; i < cols.Length && i < cells.Count; i++)
        {
            if (cells[i] is not FrameworkElement e) continue;
            var lead = cols[i].Title.Length == 0 && !named; e.VerticalAlignment = VerticalAlignment.Center;
            if (!named && Ui.WordsIn(e).Length > 0) { named = true; e = Name(e); e.Margin = new Thickness(lead || i > 0 ? 0 : 2, 0, 4, 0); }
            else e.Margin = lead ? new Thickness(2, 0, 0, 0) : new Thickness(6 + e.Margin.Left, 0, 6, 0);
            if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right; else if (lead) e.HorizontalAlignment = HorizontalAlignment.Left;
            Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new RowBox { Child = g, On = on, MinHeight = HeightOf(Part.Row), Cursor = Cursors.Arrow };
    }
    FrameworkElement Name(FrameworkElement e)
    {
        // "icon, name": only the words are lit
        if (e is StackPanel { Orientation: Orientation.Horizontal } s && s.Children.Count > 1 && s.Children[1] is FrameworkElement w && Ui.WordsIn(s.Children[0]).Length == 0) { s.Children.RemoveAt(1); w.Margin = new Thickness(2, 0, 0, 0); var n = new Name95 { Child = w }; s.Children.Insert(1, n); return s; }
        return new Name95 { Child = e, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
    }
    public override bool RowPicked(RowBox row, bool on)
    {
        var n = Find(row.Child); if (n == null) { row.Part = on ? Part.MenuItem : Part.Row; return false; }      // a menu's or a search's row: all of it, on navy
        n.On = on; return true;
        static Name95? Find(object? o) => o switch { Name95 n => n, Panel p => p.Children.Cast<object>().Select(Find).FirstOrDefault(x => x != null), Decorator d => Find(d.Child), _ => null };
    }

    /// A white sunken list: heads, then rows, with a scroll bar when there are more than fit.
    internal FrameworkElement List(FrameworkElement? head, UIElement rows, double height = double.NaN)
    {
        var d = new DockPanel(); if (head != null) { DockPanel.SetDock(head, Dock.Top); head.Margin = default; d.Children.Add(head); }
        d.Children.Add(double.IsNaN(height) ? rows : Ui.Scroller(rows));
        return new Frame95(Bevel.Field, d) { Fill = W95.Hi, Height = height, Padding = new Thickness(0) };
    }
    /// The heads and rows a page puts one under another, in one sunken list.
    internal void Gather(Panel p)
    {
        for (var i = 0; i < p.Children.Count; i++)
        {
            if (p.Children[i] is not Head95 h) continue;
            var rows = new StackPanel(); p.Children.RemoveAt(i);
            while (i < p.Children.Count && p.Children[i] is var e && (e is RowBox or Live || e is Border { Child: RowBox } || rows.Children.Count == 0 && e is Panel)) { p.Children.RemoveAt(i); rows.Children.Add(e); }
            p.Children.Insert(i, List(h, rows));
        }
    }

    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var all = rows.Where(r => r != null).ToList(); var v = new StackPanel();
        Grid.SetIsSharedSizeScope(v, true); foreach (var r in all) v.Children.Add(r is StackPanel p && p.Margin == default ? new Border { Child = r, Padding = new Thickness(7, 5, 7, 5) } : r!);
        if (all.Count == 0 || all.All(r => r!.Uid == "setting")) return v;
        v.Margin = new Thickness(0, 1, 0, 1); return List(null, v);
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(1, T0(title, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(Text(hint, 11, FontWeights.Normal, B(Color.FromRgb(0x40, 0x40, 0x40)), false, true).Also(t => t.MaxWidth = 620));
        words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { Uid = "setting", Background = Brushes.Transparent, Margin = new Thickness(0, 3 * Look.Density, 0, 3 * Look.Density) };
        if (control is Press { Uid: "switch" } check)
        {
            check.VerticalAlignment = VerticalAlignment.Top; check.Margin = new Thickness(0, Math.Floor(Grow / 2), 7, 0); DockPanel.SetDock(check, Dock.Left); d.Children.Add(check); d.Children.Add(words);
            words.Background = Brushes.Transparent; words.MouseLeftButtonUp += (_, _) => Click(check); return d;
        }
        if (control is FrameworkElement c) { c.Margin = new Thickness(16, 0, 0, 0); if (c.VerticalAlignment == VerticalAlignment.Stretch) c.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(c, Dock.Right); d.Children.Add(c); }
        d.MinHeight = 23 + Grow; d.Children.Add(words); return d;
    }
    /// A line of a list: the name, what there is to say about it beside it, and what you can do at the end.
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var g = new Grid { MinHeight = 19 + Grow, Background = Brushes.Transparent };
        foreach (var w in new[] { new GridLength(icon == null ? 4 : 22), new GridLength(2, GridUnitType.Star), new GridLength(string.IsNullOrEmpty(sub) ? 0 : 3, GridUnitType.Star), GridLength.Auto }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        g.ColumnDefinitions[3].SharedSizeGroup = "end";      // the same for every row, so what is said lines up
        void Put(FrameworkElement e, int c, Thickness m) { e.Margin = m; e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        if (icon is FrameworkElement i) { i.HorizontalAlignment = HorizontalAlignment.Left; Put(i, 0, new Thickness(3, 1, 0, 1)); }
        Put(T0(title).Also(t => t.ToolTip = title), 1, new Thickness(2, 1, 8, 1)); if (!string.IsNullOrEmpty(sub)) Put(T0(sub, wrap: true), 2, new Thickness(2, 2, 8, 2));
        if (right is FrameworkElement r) { r.HorizontalAlignment = HorizontalAlignment.Right; Put(r, 3, new Thickness(4, 1, 5, 1)); }
        return click == null ? g : new Press(Part.Line, g, click, title) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement Fact(string name, string value)
    {
        var g = new Grid { MinHeight = 17 + Grow }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star), MaxWidth = 150 + 5 * Grow }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(3, GridUnitType.Star) });
        g.Children.Add(T0(name + ":")); var v = T0(value, wrap: true); v.ToolTip = value; Grid.SetColumn(v, 1); v.Margin = new Thickness(6, 0, 0, 3); g.Children.Add(v); return g;
    }

    public override FrameworkElement Line(Reading r)
    {
        var g = new Grid { MinHeight = 19 + Grow, Background = Brushes.Transparent }; var big = Look.TextScale;
        foreach (var w in new[] { new GridLength(20), new GridLength(80 * big), new GridLength(146), new GridLength(3, GridUnitType.Star), new GridLength(4, GridUnitType.Star) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c, double left) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = HorizontalAlignment.Left; e.Margin = new Thickness(left, 0, 4, 0); Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(new Glyph95(IconOf(r.Id)), 0, 2); Put(T0(r.Name), 1, 3); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Width = 134, Height = 13, Raised = true }, 2, 0); Put(T0($"{r.Value} {r.Of}".Trim(), r.Past), 3, 6); Put(T0(r.Who), 4, 6);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}";
        return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say) { Cursor = Cursors.Arrow };
    }
    internal static string IconOf(string reading) => reading switch { "cpu" => "processor", "mem" => "memory", "hot" => "sensors", "disk" => "storage", "gpu" => "computer", "net" => "network", _ => Kit.Name(reading) ?? "info" };
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = 21 + Grow }; foreach (var w in new[] { new GridLength(60 + 6 * Grow), new GridLength(84), new GridLength(1, GridUnitType.Star) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(T0(r.Name), 0); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Height = 14 }, 1); Put(T0(value).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }

    // MARK: Pages

    /// The page itself: gray, in a sunken frame.
    internal FrameworkElement Desk(UIElement inside) => new Frame95(Bevel.Field, inside) { Fill = Ground.Any ? Ground.Under(Color.FromRgb(0xC0, 0xC0, 0xC0)) : null };
    internal FrameworkElement Title95(string icon, string title, string under, FrameworkElement? right = null, FrameworkElement? extra = null)
    {
        var d = new DockPanel(); var i = new Glyph95(icon, 32) { Margin = new Thickness(0, 0, 12, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        if (right != null) { DockPanel.SetDock(right, Dock.Right); right.Margin = new Thickness(12, 0, 0, 0); d.Children.Add(right); }
        var t = Text(title, 20, FontWeights.Bold, null, false, true); AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1);
        var v = Ui.V(2, t); if (under.Length > 0) v.Children.Add(T0(under, wrap: true)); v.VerticalAlignment = VerticalAlignment.Center; if (extra != null) v.Children.Add(extra); d.Children.Add(v); return d;
    }
    public override FrameworkElement PageHead(PageSpec p)
    {
        var icon = Nav.All.Append(Nav.Heart).Append(Nav.Settings).FirstOrDefault(i => i.Title == p.Name)?.Icon ?? Tools.All.FirstOrDefault(t => t.Title == p.Name)?.Symbol ?? "appmark"; if (p.Actions is FrameworkElement a) a.VerticalAlignment = VerticalAlignment.Center;
        return Title95(icon, p.Name, $"{p.Sentence} {p.Note}".Trim(), p.Actions as FrameworkElement);
    }
    public override UIElement Page(PageSpec p)
    {
        var head = PageHead(p); head.Margin = new Thickness(0, 0, 0, 8);
        if (p.Fill)
        {
            var d = new DockPanel { Margin = new Thickness(12, 12, 12, 10) }; if (p.Name != "Settings") { DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); }
            if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
            foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); d.Children.Add(b); }
            return Desk(d);
        }
        var col = new StackPanel { Margin = new Thickness(12, 12, 12, 12) }; col.Children.Add(head);
        foreach (var b in p.Body) { if (b is FrameworkElement e && col.Children.Count > 1 && e.Margin == default && e is not (Head95 or RowBox) && col.Children[^1] is not Head95) e.Margin = new Thickness(0, 6, 0, 0); col.Children.Add(b); }
        Gather(col); var s = Ui.Scroller(col); if (p.Foot is not FrameworkElement f) return Desk(s);
        var whole = new DockPanel(); f.Margin = new Thickness(12, 0, 12, 10); DockPanel.SetDock(f, Dock.Bottom); whole.Children.Add(f); whole.Children.Add(s); return Desk(whole);
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => Ui.V(8, new Rule95(), Ui.Row(Rich($"**{title}**   {note}", true).Also(t => t.VerticalAlignment = VerticalAlignment.Center), button));
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel(); if (note != null) v.Children.Add(T0(note, wrap: true).Also(t => t.Margin = new Thickness(0, 0, 0, 7)));
        foreach (var k in kids) if (k != null) v.Children.Add(k);
        Gather(v); return Group(title, v).Also(g => g.Margin = new Thickness(0, 7, 0, 0));
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var name = new Name95 { Child = Ui.Lbl(title).Also(t => { t.TextWrapping = TextWrapping.Wrap; t.TextAlignment = TextAlignment.Center; }), HorizontalAlignment = HorizontalAlignment.Center };
        var p = new Press(Part.Tile, Ui.V(4, new Glyph95(Kit.Name(icon) ?? icon, 32) { HorizontalAlignment = HorizontalAlignment.Center }, name), open, $"{title}. {note}") { ToolTip = note, Padding = new Thickness(4, 6, 4, 4), Cursor = Cursors.Arrow, VerticalContentAlignment = VerticalAlignment.Top };
        p.Changed += s => name.On = s.Focus || s.Down; return p;
    }
    public override FrameworkElement Card(UIElement child, double pad) => Group("", child, new Thickness(Math.Min(pad, 12)));
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var words = T0($"{title} {text}".Trim(), wrap: true); words.TextAlignment = TextAlignment.Center; words.HorizontalAlignment = HorizontalAlignment.Center; words.VerticalAlignment = VerticalAlignment.Center;
        var well = new Frame95(Bevel.Field, words) { Fill = W95.Hi, MinHeight = 60, Padding = new Thickness(16) }; if (button is not FrameworkElement b) return well;
        b.HorizontalAlignment = HorizontalAlignment.Right; return Ui.V(8, well, b);
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var d = new DockPanel { Margin = new Thickness(0, 6, 0, 6) }; var i = new Glyph95("warning", 32) { Margin = new Thickness(0, 0, 12, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        if (button is FrameworkElement b) { b.Margin = new Thickness(12, 0, 0, 0); b.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); }
        d.Children.Add(T0($"{what} {then}".Trim(), wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); return d;
    }
    public override FrameworkElement NeedRow(Need n)
    {
        var buttons = Ui.H(6); buttons.Children.Add(Button(n.Button, n.Act, true, null, false)); if (n.Later != null) buttons.Children.Add(Button("Not Now", n.Later, false, null, false));
        return Group("", Ui.Row(Ui.H(9, new Glyph95(n.Level >= 2 ? "warning" : n.Icon, 32), Ui.V(1, T0(n.Title, true), T0(n.Detail, wrap: true))), buttons), new Thickness(9));
    }
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var icon = items.First(i => i.Id == now).Icon; var say = now switch
        {
            "phone" => "What your phone can see and do on this computer.", "alerts" => "Choose what Triage should tell you about. It stays quiet about the rest.", "tray" => "How Triage opens, closes, and shows itself by the clock.", "files" => "How the Files page works, and what happens to things you clear.",
            "ai" => "The helpers that ask you before they do something.", "privacy" => "What Triage keeps, and what has been done from your phone.", "advanced" => "Readings, shortcuts, and updates.", "plan" => "What you have, and your key.", _ => "How Triage looks. Changes show at once.",
        };
        var head = Ui.H(12, new Glyph95(icon, 32), T0(say, wrap: true)); head.Margin = new Thickness(0, 0, 0, 5);
        return Sheet(Tabs95(items.Select(i => (i.Title, i.Id == now, (Action)(() => pick(i.Id)))).ToList()), Ui.Scroller(new StackPanel { Margin = new Thickness(0, 0, 9, 9), Children = { head, body } }), new Thickness(11, 11, 2, 2));
    }

    // MARK: Floating things

    public override Brush Shade => Brushes.Transparent;      // the page behind isn't dimmed; its title bar turns gray
    protected override void Float(FrameworkElement e) { }

    /// A title bar with its buttons. `keep`: which.
    internal FrameworkElement Bar(Window w, string title, bool icon, params (string[] art, Press press)[] buttons)
    {
        var d = new DockPanel { Background = W95.Navy, Height = 18 + Grow, LastChildFill = true }; var close = true;
        foreach (var (_, b) in buttons) { b.Width = 16 + Grow; b.Height = 14 + Grow; b.Margin = new Thickness(0, 0, close ? 2 : 0, 0); if (b == buttons[0].press && buttons.Length > 1) b.Margin = new Thickness(2, 0, 2, 0); close = false; b.VerticalAlignment = VerticalAlignment.Center; b.Focusable = false; b.Cursor = Cursors.Arrow; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); }
        if (icon) { var i = new Glyph95("appmark") { Margin = new Thickness(2, 0, 1, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); }
        d.Children.Add(T0(title, true).Also(t => { t.Foreground = W95.Hi; t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(3, 0, 4, 0); t.IsHitTestVisible = false; }));
        return d;
    }
    internal static void Dim(FrameworkElement bar, bool on)
    {
        if (bar is not DockPanel d) return; d.Background = on ? W95.Navy : W95.Shadow; foreach (var t in d.Children.OfType<TextBlock>()) t.Foreground = on ? W95.Hi : W95.Dark;
    }
    internal Press Cap(string[] art, Action? act = null, string? name = null) => new(Part.Caption, new Mark95(art) { Width = 14, Height = 12 }, act, name);

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var box = new DockPanel(); var shell = TriageApplication.Current?.Main; var x = Cap(W95.X, () => done(null), "Close"); var bar = Bar(shell!, q.From, false, (W95.X, x)); DockPanel.SetDock(bar, Dock.Top); box.Children.Add(bar);
        var v = new StackPanel(); v.Children.Add(T0(q.Title, true, true));
        foreach (var r in q.Rows) v.Children.Add(new DockPanel { Margin = new Thickness(0, r == q.Rows[0] ? 10 : 4, 0, 0), Children = { new Glyph95(r.Name switch { "Old downloads" => "download", "App caches" => "cache", "Old iPhone backups" => "backup", _ => r.Icon.Length > 0 ? r.Icon : "document" }) { Margin = new Thickness(0, 0, 7, 0), VerticalAlignment = VerticalAlignment.Top }, T0($"{r.Name}{(r.Amount.Length > 0 ? ": " + r.Amount : "")}{(r.Detail.Length > 0 ? ". " + r.Detail : "")}", wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center) } });
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) });
        if (q.Text.Length > 0) v.Children.Add(T0(q.Text, wrap: true).Also(t => t.Margin = new Thickness(0, 11, 0, 0)));
        var top = new DockPanel(); var icon = new Glyph95(q.Danger ? "warning" : q.Icon == "ai" ? "ai" : "info", 32) { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 0, 13, 0) }; DockPanel.SetDock(icon, Dock.Left); top.Children.Add(icon); top.Children.Add(v);
        var buttons = DialogButtons(q, done); buttons.Margin = new Thickness(0, 16, 0, 0);
        var all = new DockPanel { Margin = new Thickness(11, 13, 11, 11) }; DockPanel.SetDock(buttons, Dock.Bottom); all.Children.Add(buttons); all.Children.Add(Ui.Scroller(top)); box.Children.Add(all);
        var f = new Frame95(Bevel.Window, box) { Padding = new Thickness(1), Width = Math.Min(620, q.Width + 8 * Grow - 20), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(8) };
        // it can be moved aside, to see what it's about
        var move = new TranslateTransform(); f.RenderTransform = move; Point? from = null;
        bar.MouseLeftButtonDown += (_, e) => { from = e.GetPosition(shell) - new Vector(move.X, move.Y); bar.CaptureMouse(); }; bar.MouseMove += (_, e) => { if (from is not { } a || !bar.IsMouseCaptured) return; var to = e.GetPosition(shell) - a; move.X = Math.Round(to.X); move.Y = Math.Round(to.Y); }; bar.MouseLeftButtonUp += (_, _) => { from = null; bar.ReleaseMouseCapture(); };
        f.Loaded += (_, _) => (shell?.View as Shell95)?.Behind(true); f.Unloaded += (_, _) => (shell?.View as Shell95)?.Behind(false);
        return f;
    }
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done)
    {
        // the answer first, Cancel last; Deny stands before Approve, and Not Now is always at the end
        var order = q.Buttons.OrderBy(b => b.id is "no" or "later" ? 2 : b.id == "deny" ? 0 : 1).ToList();
        var h = Ui.H(6, order.Select(b => (UIElement)Btn(b.label, () => done(b.id), q.Danger ? b.id is "no" : b.main).Also(x => { if (q.Danger ? b.id is "no" : b.main) x.Name = "MainButton"; })).ToArray()); h.HorizontalAlignment = HorizontalAlignment.Center; return h;
    }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(12, T0(text)); row.Children.Add(action != null ? Btn(action, act, min: 50) : IconButton("close", close, "Close", 10, false));
        return new Box(Part.Toast, row) { Height = 31 + Grow, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16) };
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var x = Cap(W95.X); Caption.Wire(x, w, Caption.Do.Close); var bar = Bar(w, title, false, (W95.X, x)); Caption.Drag(bar, w); w.Activated += (_, _) => Dim(bar, true); w.Deactivated += (_, _) => Dim(bar, false);
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(body); return Root(new Frame95(Bevel.Window, d) { Padding = new Thickness(1) });
    }
    /// What every window here starts from: whole pixels, sharp pictures, and an arrow for a pointer.
    internal static T Root<T>(T e) where T : FrameworkElement
    {
        e.UseLayoutRounding = true; TextOptions.SetTextRenderingMode(e, TextRenderingMode.Aliased); TextOptions.SetTextFormattingMode(e, TextFormattingMode.Display); RenderOptions.SetBitmapScalingMode(e, BitmapScalingMode.NearestNeighbor);
        e.AddHandler(Mouse.QueryCursorEvent, new QueryCursorEventHandler((_, a) => { if (a.Cursor == Cursors.Hand) { a.Cursor = Cursors.Arrow; a.Handled = true; } }), true); return e;
    }
    public override FrameworkElement PanelFrame(UIElement body) => Root(new Frame95(Bevel.Window, body) { Padding = new Thickness(4) });
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); var x = Cap(W95.X, p.Close, "Close"); var bar = Bar(null!, $"Triage - {Vitals.Computer}", false, (W95.X, x)); p.Pulse.Height = 68; p.Pulse.Margin = default;
        var facts = new Live(() => { var a = Cell(Rich($"**{Vitals.Bpm:0} bpm**"), 76 + 6 * Grow); var b = Cell(Rich($"**{Vitals.Word}**{(Needs.Count > 0 && !Demo.On ? "  " + Needs.Sentence : "")}")); b.Margin = new Thickness(3, 0, 0, 0); var d = new DockPanel(); DockPanel.SetDock(a, Dock.Left); d.Children.Add(a); d.Children.Add(b); return d; }) { Margin = new Thickness(0, 3, 0, 6) };
        p.Body.Margin = default; var inside = new StackPanel(); inside.Children.Add(new Scope95(p.Pulse, 12)); inside.Children.Add(facts); inside.Children.Add(p.Body);
        var open = Btn("_Open Triage", () => { p.Close(); TriageApplication.Current.ShowMain(); }, true); var space = Btn("Free Up _Space", () => { p.Close(); TriageApplication.Current.Go("clean"); });
        var foot = Ui.H(6, open, space); foot.HorizontalAlignment = HorizontalAlignment.Right; foot.Margin = new Thickness(0, 7, 0, 0);
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(new StackPanel { Margin = new Thickness(7), Children = { Sheet(p.Tabs(), inside, new Thickness(9)), foot } });
        return Root(new Frame95(Bevel.Window, d) { Padding = new Thickness(1), Width = 300 + 16 * Grow });
    }

    // MARK: Windows' own controls, whole

    public override string MoreStyles
    {
        get
        {
            var h = HeightOf(Part.MenuItem); string N(double v) => v.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture); var size = N(Of(Small).Size);
            string Item(string place) => $@"<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='Foreground' Value='#000000'/>
<Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'>
 <Grid {(place == "Right" ? $"MinHeight='{N(h)}'" : $"Height='{N(h)}'")}>
  <t:Box x:Name='face' Part='MenuItem'/>
  {(place == "Right" ? $@"<Grid Margin='0,0,{N(6)},0'><Grid.ColumnDefinitions><ColumnDefinition Width='21'/><ColumnDefinition/><ColumnDefinition Width='Auto'/><ColumnDefinition Width='14'/></Grid.ColumnDefinitions>
   <t:Part95 x:Name='tick' Kind='tick' Width='13' Height='13' Visibility='Collapsed'/><ContentPresenter x:Name='words' Grid.Column='1' ContentSource='Header' RecognizesAccessKey='True' VerticalAlignment='Center'/>
   <TextBlock Grid.Column='2' Text='{{TemplateBinding InputGestureText}}' Margin='24,0,0,0' VerticalAlignment='Center'/><t:Part95 x:Name='more' Grid.Column='3' Kind='right' Width='8' Height='13' Visibility='Collapsed'/></Grid>"
   : "<ContentPresenter ContentSource='Header' RecognizesAccessKey='True' Margin='7,0,7,0' VerticalAlignment='Center'/>")}
  <Popup x:Name='PART_Popup' AllowsTransparency='False' Placement='{place}' {(place == "Right" ? "HorizontalOffset='-3' VerticalOffset='-3'" : "")} IsOpen='{{Binding IsSubmenuOpen, RelativeSource={{RelativeSource TemplatedParent}}}}' Focusable='False' PopupAnimation='None'>
   <t:Box Part='Menu' SnapsToDevicePixels='True' UseLayoutRounding='True'><ScrollViewer CanContentScroll='False' VerticalScrollBarVisibility='Auto' MaxHeight='640' Margin='3'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle' TextElement.FontSize='{size}'/></ScrollViewer></t:Box></Popup>
 </Grid>
 <ControlTemplate.Triggers>
  <Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='#FFFFFF'/></Trigger>
  <Trigger Property='IsEnabled' Value='False'><Setter Property='Foreground' Value='#808080'/></Trigger>
  {(place == "Right" ? @"<Trigger Property='IsChecked' Value='True'><Setter TargetName='tick' Property='Visibility' Value='Visible'/></Trigger><Trigger Property='HasItems' Value='True'><Setter TargetName='more' Property='Visibility' Value='Visible'/></Trigger><Trigger Property='Header' Value='Open'><Setter Property='FontWeight' Value='Bold'/></Trigger>" : "")}
 </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>";
            string Arrow(string cmd, string kind) => $"<RepeatButton Command='ScrollBar.{cmd}Command' Focusable='False' ClickMode='Press'><RepeatButton.Template><ControlTemplate TargetType='RepeatButton'><Grid><t:Box x:Name='b' Part='Thumb'/><t:Part95 Kind='{kind}'/></Grid></ControlTemplate></RepeatButton.Template></RepeatButton>";
            string Track(string a, string b, bool rev) => $"<Track x:Name='PART_Track' IsDirectionReversed='{rev}'><Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.{a}Command' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.{b}Command' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box Part='Thumb'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>";
            return $@"
<Style x:Key='bar95' TargetType='MenuItem'>{Item("Bottom")}</Style>
<Style TargetType='MenuItem'>{Item("Right")}</Style>
<Style TargetType='Menu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='ItemsPanel'><Setter.Value><ItemsPanelTemplate><StackPanel Orientation='Horizontal'/></ItemsPanelTemplate></Setter.Value></Setter><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Menu'><ItemsPresenter/></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='{{x:Static MenuItem.SeparatorStyleKey}}' TargetType='Separator'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Separator'><t:Rule95 Margin='1,4,1,4'/></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ScrollBar'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Width' Value='16'/><Setter Property='MinWidth' Value='16'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Grid><Grid.RowDefinitions><RowDefinition Height='16'/><RowDefinition/><RowDefinition Height='16'/></Grid.RowDefinitions><t:Part95 Kind='dither' Grid.RowSpan='3' HorizontalAlignment='Stretch' VerticalAlignment='Stretch'/>{Arrow("LineUp", "up")}<Grid Grid.Row='1'>{Track("PageUp", "PageDown", true)}</Grid><Grid Grid.Row='2'>{Arrow("LineDown", "down")}</Grid></Grid></ControlTemplate></Setter.Value></Setter>
 <Style.Triggers><Trigger Property='Orientation' Value='Horizontal'><Setter Property='Width' Value='Auto'/><Setter Property='MinWidth' Value='0'/><Setter Property='Height' Value='16'/><Setter Property='MinHeight' Value='16'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Grid><Grid.ColumnDefinitions><ColumnDefinition Width='16'/><ColumnDefinition/><ColumnDefinition Width='16'/></Grid.ColumnDefinitions><t:Part95 Kind='dither' Grid.ColumnSpan='3' HorizontalAlignment='Stretch' VerticalAlignment='Stretch'/>{Arrow("LineLeft", "left")}<Grid Grid.Column='1'>{Track("PageLeft", "PageRight", false)}</Grid><Grid Grid.Column='2'>{Arrow("LineRight", "right")}</Grid></Grid></ControlTemplate></Setter.Value></Setter></Trigger></Style.Triggers></Style>
<Style TargetType='ComboBox'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='Foreground' Value='#000000'/><Setter Property='MinHeight' Value='{N(HeightOf(Part.Field))}'/><Setter Property='VerticalAlignment' Value='Center'/><Setter Property='MaxDropDownHeight' Value='320'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBox'><Grid><t:Box x:Name='face' Part='Field'/>
  <DockPanel Margin='2'><Grid DockPanel.Dock='Right' Width='16'><t:Box x:Name='arrow' Part='Other'/><t:Part95 x:Name='mark' Kind='down'/></Grid><t:Box x:Name='lit' Part='Nav' Margin='1'/></DockPanel>
  <ToggleButton Focusable='False' ClickMode='Press' IsChecked='{{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={{RelativeSource TemplatedParent}}}}'><ToggleButton.Template><ControlTemplate TargetType='ToggleButton'><Border Background='Transparent'/></ControlTemplate></ToggleButton.Template></ToggleButton>
  <ContentPresenter x:Name='words' IsHitTestVisible='False' Content='{{TemplateBinding SelectionBoxItem}}' ContentTemplate='{{TemplateBinding SelectionBoxItemTemplate}}' Margin='6,0,20,0' VerticalAlignment='Center'/>
  <TextBox x:Name='PART_EditableTextBox' BorderThickness='0' Visibility='Collapsed' Margin='2,0,20,0' Background='Transparent'/>
  <Popup x:Name='PART_Popup' AllowsTransparency='False' Placement='Bottom' IsOpen='{{TemplateBinding IsDropDownOpen}}' Focusable='False' PopupAnimation='None'><Border Background='#FFFFFF' BorderBrush='#000000' BorderThickness='1' SnapsToDevicePixels='True' UseLayoutRounding='True' MinWidth='{{Binding ActualWidth, RelativeSource={{RelativeSource TemplatedParent}}}}'><ScrollViewer MaxHeight='{{TemplateBinding MaxDropDownHeight}}' CanContentScroll='False' VerticalScrollBarVisibility='Auto'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Contained'/></ScrollViewer></Border></Popup>
 </Grid><ControlTemplate.Triggers><Trigger Property='IsEditable' Value='True'><Setter TargetName='PART_EditableTextBox' Property='Visibility' Value='Visible'/><Setter TargetName='words' Property='Visibility' Value='Collapsed'/></Trigger>
  <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='lit' Property='On' Value='True'/><Setter TargetName='words' Property='TextElement.Foreground' Value='#FFFFFF'/></Trigger><Trigger Property='IsDropDownOpen' Value='True'><Setter TargetName='arrow' Property='Down' Value='True'/></Trigger>
  <Trigger Property='IsEnabled' Value='False'><Setter TargetName='face' Property='Off' Value='True'/><Setter Property='Foreground' Value='#808080'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ComboBoxItem'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='Foreground' Value='#000000'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBoxItem'><Grid MinHeight='{N(15 + Grow)}'><t:Box x:Name='face' Part='MenuItem'/><ContentPresenter Margin='4,0,4,0' VerticalAlignment='Center'/></Grid><ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='#FFFFFF'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='Slider'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='IsMoveToPointEnabled' Value='True'/><Setter Property='VerticalAlignment' Value='Center'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Slider'><Grid Height='30' Background='Transparent'><t:Part95 Kind='groove' HorizontalAlignment='Stretch' VerticalAlignment='Stretch'/><Track x:Name='PART_Track' Height='21' Margin='0,1,0,0' VerticalAlignment='Top'><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box Part='Knob' Width='11' Height='21'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track><t:Box x:Name='ring' Part='Row' Visibility='Collapsed' IsHitTestVisible='False'/></Grid><ControlTemplate.Triggers><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='ring' Property='Visibility' Value='Visible'/><Setter TargetName='ring' Property='Lit' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>";
        }
    }
}
