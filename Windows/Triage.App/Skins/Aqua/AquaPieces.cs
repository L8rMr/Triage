using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace Triage.App;

public sealed partial class AquaSkin
{
    // MARK: Pressed things

    internal Press Btn(string text, Action act, bool main = false, bool small = false)
    {
        var words = W(text, small ? 11 : 13); words.HorizontalAlignment = HorizontalAlignment.Center; words.ClearValue(TextBlock.ForegroundProperty); words.Margin = new Thickness(0, 0, 0, 2); var part = main ? Part.Main : Part.Other; var side = small ? 10.0 : 14; UIElement inside = words;
        if (main) inside = new Grid { Children = { new BeatAq(HeightOf(part, small) / 2) { Margin = new Thickness(-side, 0, -side, 0) }, words } };
        return new Press(part, inside, act, text) { Height = HeightOf(part, small), MinWidth = small ? 0 : 69 * Big, Padding = new Thickness(side, 0, side, 0), HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Tag = text, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, small);
    public override FrameworkElement Link(string text, Action act) => Btn(text, act, small: true).Also(b => b.Margin = new Thickness(0, 0, 4, 0));
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        FrameworkElement e = icon == "more" ? new StackPanel { Orientation = Orientation.Horizontal, Children = { new MarkAq { Kind = "gear", Width = 15, Height = 15 }, new MarkAq { Kind = "drop", Width = 10, Height = 10, Margin = new Thickness(5, 0, 0, 0) } } } : Icon(icon, size, null, on); if (e is KitIcon) { e.Width = e.Height = 14; }
        return new Press(Part.Icon, e, act, tip ?? icon) { Width = icon == "more" ? 42 : 27, Height = HeightOf(Part.Icon), On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    }
    internal sealed record Bit(object Content, bool On, Action Act, string Name, bool Can = true, double Width = 0);
    /// Buttons joined in one gray piece. `blue`: tabs, where the chosen one is gel blue.
    internal StackPanel Seg(bool blue, double height, params Bit[] bits)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left }; for (var i = 0; i < bits.Length; i++) p.Children.Add(Part_(bits[i], blue, height, i == 0, i == bits.Length - 1)); KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return p;
    }
    Press Part_(Bit b, bool blue, double height, bool first, bool last, double room = 12)
    {
        var face = new SegAq(blue, first, last); FrameworkElement inside = b.Content is string t ? W(t, blue ? 13 : 11).Also(x => x.ClearValue(TextBlock.ForegroundProperty)) : (FrameworkElement)b.Content; inside.HorizontalAlignment = HorizontalAlignment.Center; inside.VerticalAlignment = VerticalAlignment.Center; if (b.Content is string) inside.Margin = new Thickness(blue ? room : 9, 0, blue ? room : 9, 2);
        var p = new Press(Part.Act, new Grid { Children = { face, inside } }, b.Act, b.Name) { On = b.On, IsEnabled = b.Can, Height = Up(height), Padding = new Thickness(0), HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Cursor = Cursors.Arrow, Kind = AutomationControlType.RadioButton, ToolTip = b.Content is string ? null : b.Name }; if (b.Width > 0) p.Width = b.Width;
        void Look_(State s) { face.State = s; face.InvalidateVisual(); if (b.Content is not string) inside.Opacity = s.Off ? 0.45 : 1; } p.Changed += Look_; Look_(p.State); return p;
    }
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        var bits = items.Select(i => new Bit(i.label, Equals(i.value, current), () => pick(i.value), i.label)).ToArray(); if (!wide) return Seg(true, 23, bits);
        var g = new UniformGrid { Rows = 1 }; for (var i = 0; i < bits.Length; i++) g.Children.Add(Part_(bits[i], true, 23, i == 0, i == bits.Length - 1, 3)); return g;
    }
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) { Press p = null!; p = new Press(Part.Tick, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = 14, Height = 14, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow, Uid = "switch" }; return p; }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => W(Title(text), 13, true);
    public override FrameworkElement Label(string text) => W(text, 11, true, Aq.Dim);
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Rich($"**{value}** {unit}, {word}");
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, W(n > 9 ? "9+" : $"{n}", 10, true, Brushes.White).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)) { Height = HeightOf(Part.Badge), MinWidth = HeightOf(Part.Badge), VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
    /// Headings, menus, and buttons: every word but the small ones starts with a capital.
    internal static string Title(string s)
    {
        if (s.EndsWith('.') || s.EndsWith('?')) return s; var small = new HashSet<string> { "a", "an", "and", "as", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with" }; var w = s.Split(' '); for (var i = 0; i < w.Length; i++) if (w[i].Length > 0 && char.IsLower(w[i][0]) && !w[i].Any(char.IsUpper) && w[i] != "bpm" && (i == 0 || i == w.Length - 1 || !small.Contains(w[i]))) w[i] = char.ToUpperInvariant(w[i][0]) + w[i][1..]; return string.Join(' ', w);
    }
    /// Two thin lines, gray over white, as if cut into the window.
    internal static FrameworkElement Cut(double above = 0, double below = 0) => new Border { Height = 2, Background = Aq.White_(0.9), Margin = new Thickness(0, above, 0, below), SnapsToDevicePixels = true, Child = new Border { Height = 1, Background = Aq.Etch, VerticalAlignment = VerticalAlignment.Top } };
    internal static FrameworkElement CutDown() => new Border { Width = 2, Background = Aq.White_(0.9), SnapsToDevicePixels = true, Child = new Border { Width = 1, Background = Aq.Etch, HorizontalAlignment = HorizontalAlignment.Left } };

    // MARK: Pages: a picture, what was found, and what to do

    public override double PageWidth => double.PositiveInfinity;
    static string PictureOf(string page) => page switch { "Settings" => "settings", "Search" => "search", "Hardware" => "hardware", "Apps" => "apps", _ => Tools.All.FirstOrDefault(t => t.Title == page) is { } t ? Kit.Name(t.Symbol) ?? "tools" : "tools" };
    public override FrameworkElement PageHead(PageSpec p)
    {
        var words = new StackPanel { VerticalAlignment = VerticalAlignment.Center }; var h = W(p.Sentence ?? p.Name, 18, wrap: true); AutomationProperties.SetHeadingLevel(h, AutomationHeadingLevel.Level1); words.Children.Add(h); if (p.Note != null) words.Children.Add(W(p.Note, 11, false, Aq.Dim, true).Also(t => { t.MaxWidth = 700; t.Margin = new Thickness(0, 2, 0, 0); }));
        var d = new DockPanel { Margin = new Thickness(0, 0, 0, 16) }; var i = new KitIcon(PictureOf(p.Name), 48) { Margin = new Thickness(0, 0, 14, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (p.Actions is FrameworkElement a) { a.VerticalAlignment = VerticalAlignment.Center; a.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } d.Children.Add(words); return d;
    }
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings") return p.Body.Count > 0 ? p.Body[0] : new Border(); var head = PageHead(p); var d = new DockPanel(); if (p.Foot is FrameworkElement foot) { foot.Margin = new Thickness(20, 0, 20, 14); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
        if (p.Fill) { head.Margin = new Thickness(20, 16, 20, 12); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); var inside = new DockPanel { Margin = new Thickness(20, 0, 20, 16) }; for (var i = 0; i < p.Body.Count; i++) { if (i < p.Body.Count - 1) DockPanel.SetDock(p.Body[i], Dock.Top); inside.Children.Add(p.Body[i]); } d.Children.Add(inside); return d; }
        var col = new StackPanel { Margin = new Thickness(20, 16, 20, 20) }; col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); d.Children.Add(Ui.Scroller(col)); return d;
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => Ui.V(0, Cut(0, 10), Ui.Row(Rich($"**{title}{(title.EndsWith('.') ? "" : ".")}** ~{note}~", 11, true), button));
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 18, 0, 0) }; if (title.Length > 0) v.Children.Add(Heading(title)); if (note != null) v.Children.Add(W(note, 11, false, Aq.Dim, true).Also(t => { t.MaxWidth = 760; t.Margin = new Thickness(0, 2, 0, 0); })); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 7 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    /// Things in a white list with pale stripes. Settings stand on the window itself.
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var l = rows.OfType<UIElement>().ToList(); var v = new StackPanel(); if (l.Count == 0) return v; if (l.All(r => r.Uid == "setting")) { foreach (var r in l) v.Children.Add(r); return v; }
        for (var i = 0; i < l.Count; i++) v.Children.Add(new Border { Child = l[i], Background = i % 2 == 1 ? Aq.Row : Brushes.White, Padding = new Thickness(12, 0, 12, 0) }); return new WellAq(v);
    }
    /// "Text size:" at the right of one column, its control at the left of the next; a check box has its words after it.
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var g = new Grid { Uid = "setting", Margin = new Thickness(0, 4 * Look.Density, 0, 4 * Look.Density), Background = Brushes.Transparent }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(0.42, GridUnitType.Star), MaxWidth = 240 * Big }); g.ColumnDefinitions.Add(new ColumnDefinition()); FrameworkElement Say(string h) => W(h, 11, false, Aq.Dim, true).Also(t => { t.MaxWidth = 460 * Big; t.VerticalAlignment = VerticalAlignment.Top; });
        if (control is Press { Uid: "switch" } check)
        {
            var words = Ui.V(1, W(title, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(Say(hint)); words.Margin = new Thickness(8, 0, 0, 0); words.Background = Brushes.Transparent; words.MouseLeftButtonUp += (_, _) => { if (check.IsEnabled) check.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, check)); }; check.VerticalAlignment = VerticalAlignment.Top; check.Margin = new Thickness(0, 1 + (16 * Big - 16) / 2, 0, 0);
            var d = new DockPanel(); DockPanel.SetDock(check, Dock.Left); d.Children.Add(check); d.Children.Add(words); Grid.SetColumn(d, 1); g.Children.Add(d); return g;
        }
        var name = W(title + (title.EndsWith('?') || title.EndsWith('.') ? "" : ":"), wrap: true); name.TextAlignment = TextAlignment.Right; name.HorizontalAlignment = HorizontalAlignment.Right; name.VerticalAlignment = VerticalAlignment.Top; name.Margin = new Thickness(0, 2, 8, 0); g.Children.Add(name); var side = Ui.V(3); if (control is FrameworkElement c) { c.HorizontalAlignment = HorizontalAlignment.Left; side.Children.Add(c); }
        if (!string.IsNullOrEmpty(hint)) side.Children.Add(Say(hint).Also(t => t.Margin = new Thickness(0, side.Children.Count == 0 ? 3 : 3, 0, 0))); Grid.SetColumn(side, 1); g.Children.Add(side); return g;
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, W(title, 13, true)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(W(sub, 11, false, tone == "warn" ? B(T.Warn) : Aq.Dim, true)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { MinHeight = Up(38) * Look.Density, Margin = new Thickness(0, 3, 0, 3), Background = Brushes.Transparent };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 10, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title) { Cursor = Cursors.Arrow };
    }
    /// "Kind: Disk image", the name bold and at the right of its column.
    public override FrameworkElement Fact(string name, string value) => Fact(name, value, 11, 0);
    internal FrameworkElement Fact(string name, string value, double size, double left)
    {
        var g = new Grid { Margin = new Thickness(0, 1, 0, 2) }; g.ColumnDefinitions.Add(left > 0 ? new ColumnDefinition { Width = new GridLength(left * Big) } : new ColumnDefinition { Width = new GridLength(0.9, GridUnitType.Star), MaxWidth = 170 * Big }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star) }); var n = W(name + ":", size, true, wrap: true); n.HorizontalAlignment = HorizontalAlignment.Right; n.TextAlignment = TextAlignment.Right; n.VerticalAlignment = VerticalAlignment.Top; g.Children.Add(n); var v = W(value, size, wrap: true); v.VerticalAlignment = VerticalAlignment.Top; v.Margin = new Thickness(8, 0, 0, 0); Grid.SetColumn(v, 1); g.Children.Add(v); return g;
    }

    internal static string IconOf(string reading) => reading switch { "cpu" => "processor", "mem" => "memory", "hot" => "sensors", "disk" => "storage", "gpu" => "computer", "net" => "network", _ => Kit.Name(reading) ?? "info" };
    internal static string Short(Reading r) { var v = Vitals.Snap; return r.Id switch { "mem" => $"{Fmt.Ram(v.MemUsed).Replace(" GB", "")} of {Fmt.Ram(v.MemTotal)}", "disk" => $"{Fmt.Gb(v.DiskFree)} free", _ => r.Value }; }
    public override FrameworkElement Line(Reading r)
    {
        var g = new Grid { MinHeight = Up(40), Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(38), new GridLength(100 * Big), new GridLength(1, GridUnitType.Star), new GridLength(110 * Big), new GridLength(1.1, GridUnitType.Star), new GridLength(r.Open == null ? 0 : 16) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c, double l = 0) { e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(l, 0, 0, 0); Grid.SetColumn(e, c); g.Children.Add(e); } Put(new KitIcon(IconOf(r.Id), 24) { HorizontalAlignment = HorizontalAlignment.Left }, 0); Put(W(r.Name, 13, true), 1); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Live = r.Id is "disk" or "cpu" or "gpu" }, 2); Put(W(Short(r)), 3, 14); Put(W(r.Who, 11, false, Aq.Dim), 4); if (r.Open != null) Put(new MarkAq { Kind = "right", Width = 12, Height = 12, Ink = Aq.S(0x6A6A6A) }, 5);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}"; return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say) { Cursor = Cursors.Arrow };
    }
    /// In the tray's menu: a name and a number.
    public override FrameworkElement SmallLine(Reading r, string value) { var g = Ui.Row(W(r.Name), W(value, 13, r.Past, r.Past ? B(T.Warn) : null)); g.Height = Up(19); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g; }

    public override FrameworkElement Tile(string icon, string title, string note, Action open) { var d = new DockPanel { Margin = new Thickness(0, 6, 0, 6) }; var i = new KitIcon(Kit.Name(icon) ?? "tools", 32) { Margin = new Thickness(0, 0, 10, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Ui.V(0, W(title), W(note, 11, false, Aq.Dim, true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Press(Part.Tile, d, open, $"{title}. {note}") { Cursor = Cursors.Arrow }; }
    public override FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child) { Padding = new Thickness(Math.Min(pad, 14)) };
    public override FrameworkElement Tag(string text, string tone) => new Box(Part.Tag, W(text, 11, false, tone switch { "good" => B(T.Good), "warm" => B(T.Busy), "warn" => B(T.Warn), _ => Aq.Dim })) { Height = HeightOf(Part.Tag), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(4, new KitIcon(Kit.Name(icon) ?? "info", 48) { Margin = new Thickness(0, 0, 0, 6) }, W(title.TrimEnd('.'), 13, true).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center), W(text, 11, false, Aq.Dim, true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; t.MaxWidth = 460; })); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Center; v.Children.Add(b); b.Margin = new Thickness(0, 14, 0, 0); } return new WellAq(new Border { Padding = new Thickness(20, 26, 20, 26), Child = v });
    }
    internal FrameworkElement Notice(string icon, string title, string text, params UIElement[] buttons)
    {
        var d = new DockPanel(); var i = new KitIcon(Kit.Name(icon) ?? "info", 32) { Margin = new Thickness(0, 0, 12, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (buttons.Length > 0) { var h = Ui.H(12, buttons); h.VerticalAlignment = VerticalAlignment.Center; h.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(h, Dock.Right); d.Children.Add(h); } var v = Ui.V(1, W(title.TrimEnd('.'), 13, true, wrap: true)); if (text.Length > 0) v.Children.Add(W(text, 11, false, Aq.Dim, true)); v.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(v); return new Box(Part.Need, d);
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => Notice("warning", what, then, button == null ? Array.Empty<UIElement>() : new[] { button });
    public override FrameworkElement Waiting(string text) => W(text, 13, false, Aq.Dim, true).Also(t => t.Margin = new Thickness(0, 16, 0, 16));
    public override FrameworkElement NeedRow(Need n) => Notice(n.Id.StartsWith("ask:") ? "ai" : n.Icon, n.Title, n.Detail, n.Later == null ? new UIElement[] { Btn(n.Button, n.Act) } : new UIElement[] { Btn("Not Now", n.Later), Btn(n.Button, n.Act) });

    /// Settings: a second row of pictures under the toolbar, and the chosen pane in the middle of the window.
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var row = new UniformGrid { Rows = 1, MaxWidth = 700 * Big, HorizontalAlignment = HorizontalAlignment.Center }; foreach (var i in items) { var words = W(i.Title, 11); words.HorizontalAlignment = HorizontalAlignment.Center; words.FontSize = Math.Min(14, 11 * Look.TextScale); row.Children.Add(new Press(Part.Nav, new StackPanel { Margin = new Thickness(0, 3, 0, 0), Children = { new KitIcon(i.Id == "advanced" ? "autopilot" : Kit.Name(i.Icon) ?? "settings", 32) { Margin = new Thickness(0, 1, 0, 2) }, Etched(words) } }, () => pick(i.Id), i.Title) { On = i.Id == now, Height = BarHeight, Padding = new Thickness(8, 0, 8, 0), MinWidth = 62, HorizontalContentAlignment = HorizontalAlignment.Center, VerticalContentAlignment = VerticalAlignment.Top, Cursor = Cursors.Arrow, Kind = AutomationControlType.TabItem }); }
        var d = new DockPanel(); var strip = new Border { Background = Aq.Strip, BorderBrush = Aq.S(0x9A9A9A), BorderThickness = new Thickness(0, 0, 0, 1), Child = row, SnapsToDevicePixels = true }; DockPanel.SetDock(strip, Dock.Top); d.Children.Add(strip); d.Children.Add(Ui.Scroller(new Border { Child = body, MaxWidth = 760 * Big, Padding = new Thickness(20, 18, 20, 24) })); return d;
    }

    // MARK: Lists

    int at;      // counts a table's rows, for its stripes
    Col[] Fitted(Col[] cols) { var o = cols.ToArray(); for (var i = 0; i < o.Length && o[i].Title.Length == 0; i++) o[i] = o[i] with { Width = Math.Min(o[i].Width, 28) / Big }; return o; }
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        at = 0; var g = Table.Frame(Fitted(cols)); g.Height = Up(17); var from = 0; if (cols == FileColumns || cols.Length < FileColumns.Length && cols.All(c => FileColumns.Contains(c))) Table.NamesFirst(g, Fitted(cols), 190);
        for (var i = 0; i < cols.Length; i++)
        {
            if (cols[i].Title.Length == 0 && i < cols.Length - 1) continue; var c = cols[i]; var on = c.SortKey != null && c.SortKey == sortKey; var row = new DockPanel { Margin = new Thickness(7, 0, 6, 0) }; if (on) { var a = new MarkAq { Kind = ascending ? "up" : "drop", Width = 10, Height = 10, Ink = Aq.S(0x16365F), RenderTransform = new ScaleTransform(0.9, 0.9, 5, 5) }; DockPanel.SetDock(a, Dock.Right); row.Children.Add(a); } row.Children.Add(W(c.Title, 11).Also(t => { if (c.Right) { t.HorizontalAlignment = HorizontalAlignment.Right; t.Margin = new Thickness(0, 0, on ? 5 : 0, 0); } }));
            FrameworkElement e = new Border { Background = on ? Aq.HeadOn : Brushes.Transparent, BorderBrush = Aq.S(on ? 0x5A8AC2u : 0xBDBDBDu), BorderThickness = new Thickness(from == 0 ? 0 : 1, 0, on && i < cols.Length - 1 ? 1 : 0, 0), Child = row, SnapsToDevicePixels = true }; if (c.SortKey is { } key) e = new Press(Part.Head, e, () => sort(key), $"Sort by {c.Title}") { Cursor = Cursors.Arrow, VerticalContentAlignment = VerticalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, On = on };
            Grid.SetColumn(e, from); Grid.SetColumnSpan(e, i - from + 1); g.Children.Add(e); from = i + 1;
        }
        var flush = cols.Any(c => FileColumns.Contains(c) && c.SortKey == "date"); return new Border { Child = g, Background = Aq.Head, BorderBrush = flush ? Aq.S(0x9B9B9B) : Aq.S(0xA6A6A6), BorderThickness = flush ? new Thickness(0, 0, 0, 1) : new Thickness(1), SnapsToDevicePixels = true };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var g = Table.Frame(Fitted(cols)); var flush = cols.Any(c => FileColumns.Contains(c) && c.SortKey == "date"); if (flush) Table.NamesFirst(g, Fitted(cols), 190); for (var i = 0; i < cols.Length && i < cells.Count; i++) { if (cells[i] is not FrameworkElement e) continue; var lead = cols[i].Title.Length == 0 && i < cols.Length - 1; e.Margin = new Thickness((lead ? 8 : i > 0 && cols[i - 1].Title.Length == 0 ? 4 : 7) + e.Margin.Left, 0, lead ? 0 : 7, 0); e.VerticalAlignment = VerticalAlignment.Center; if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right; if (flush && e is TextBlock t) { t.FontSize = 12 * Look.TextScale; t.Foreground = Brushes.Black; } Grid.SetColumn(e, i); g.Children.Add(e); }
        return new RowBox { Child = g, On = on, Alt = flush ? alt : at++ % 2 == 1, Partial = flush, Cursor = Cursors.Arrow, MinHeight = flush ? Math.Round(Up(20) * Look.Density) : Up(24) * Look.Density, Padding = flush ? default : new Thickness(0, 2, 0, 2) };
    }
    public override Thickness ListPad => default; public override Thickness HeadPad => default;

    // MARK: Sheets: they slide from under the toolbar

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var top = (TriageApplication.Current?.Main?.View as ShellAq)?.Top ?? 0; var v = new StackPanel(); v.Children.Add(W(q.Title, 13, true, wrap: true));
        if (q.Rows.Count > 0) { var rows = new StackPanel(); foreach (var (r, i) in q.Rows.Select((r, i) => (r, i))) { var d0 = new DockPanel(); var pic = new KitIcon(r.Name.ToLowerInvariant() switch { "old downloads" => "download", "app caches" => "apps", "old iphone backups" => "phone", "recycle bin" => "trash", _ => Kit.Name(r.Icon) ?? "document" }, 24) { Margin = new Thickness(0, 0, 8, 0) }; DockPanel.SetDock(pic, Dock.Left); d0.Children.Add(pic); if (r.Amount.Length > 0) { var a = W(r.Amount, 11, true); DockPanel.SetDock(a, Dock.Right); a.Margin = new Thickness(12, 0, 0, 0); d0.Children.Add(a); } d0.Children.Add(Ui.V(0, W(r.Name, 11, true), r.Detail.Length > 0 ? W(r.Detail, 11, false, Aq.Dim, true) : null!).Also(x => x.VerticalAlignment = VerticalAlignment.Center)); rows.Children.Add(new Border { Child = d0, Background = i % 2 == 1 ? Aq.Row : Brushes.White, Padding = new Thickness(9, 6, 9, 6), MinHeight = r.Detail.Length > 0 ? Up(40) : Up(32) }); } v.Children.Add(new WellAq(rows) { Margin = new Thickness(0, 11, 0, 0) }); }
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) }); if (q.Text.Length > 0) v.Children.Add(W(q.Text, 11, wrap: true).Also(t => t.Margin = new Thickness(0, 12, 0, 0)));
        var g = new Grid { Margin = new Thickness(24, 20, 20, 20) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.RowDefinitions.Add(new RowDefinition()); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); var art = new Grid { Width = 64, Height = 64, Margin = new Thickness(0, 0, 16, 0), VerticalAlignment = VerticalAlignment.Top, Children = { new KitIcon(q.Danger ? "warning" : q.Icon == "ai" ? "ai" : "appmark", 64) } }; if (q.Danger) art.Children.Add(new KitIcon("appmark", 32) { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom }); g.Children.Add(art); var scroll = Ui.Scroller(v); Grid.SetColumn(scroll, 1); g.Children.Add(scroll); var buttons = DialogButtons(q, done); buttons.Margin = new Thickness(0, 18, 0, 0); Grid.SetRow(buttons, 1); Grid.SetColumnSpan(buttons, 2); g.Children.Add(buttons);
        var sheet = new Grid { Children = { new Border { Background = Aq.S(0xF1F1F1), BorderBrush = Aq.S(0x868686), BorderThickness = new Thickness(1, 0, 1, 1), SnapsToDevicePixels = true, Effect = Deep }, g, new Border { Height = 8, VerticalAlignment = VerticalAlignment.Top, Background = Under, IsHitTestVisible = false } }, Width = Math.Min(680, Math.Max(504, q.Width) * Math.Min(1.25, Big)), Margin = new Thickness(30, 0, 30, 34) }; var slide = new TranslateTransform(); sheet.RenderTransform = slide;
        var clip = new Border { Child = sheet, ClipToBounds = true, Margin = new Thickness(0, top, 0, 0), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top }; if (Animates && IsOn("slide")) clip.Loaded += (_, _) => slide.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(-sheet.ActualHeight, 0, TimeSpan.FromMilliseconds(200)) { EasingFunction = new QuadraticEase { EasingMode = EasingMode.EaseOut } }); return clip;
    }
    static readonly System.Windows.Media.Effects.DropShadowEffect Deep = Soft(20, 7, 0.45); static readonly Brush Under = Gone(); static Brush Gone() { var g = new LinearGradientBrush(Color.FromArgb(96, 0, 0, 0), Color.FromArgb(0, 0, 0, 0), 90); g.Freeze(); return g; }
    static System.Windows.Media.Effects.DropShadowEffect Soft(double blur, double depth, double dark) { var e = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, Opacity = dark, BlurRadius = blur, ShadowDepth = depth, Direction = 270 }; e.Freeze(); return e; }
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done) => Ui.H(12, q.Buttons.Select(b => (UIElement)Btn(b.label, () => done(b.id), b.main).Also(x => { if (b.main) x.Name = "MainButton"; })).ToArray()).Also(h => h.HorizontalAlignment = HorizontalAlignment.Right);
    protected override void Float(FrameworkElement e) => e.Effect = Deep;

    // MARK: Windows of their own, and the menu in the tray

    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = Up(22), Background = Brushes.Transparent }; Caption.Drag(bar, w); var t = W(title); t.HorizontalAlignment = HorizontalAlignment.Center; bar.Children.Add(Etched(t)); bar.Children.Add(Lights(w, () => true, Caption.Do.Close)); var head = new Border { CornerRadius = new CornerRadius(6, 6, 0, 0), Background = Aq.Strip, BorderBrush = Aq.S(0x7C7C7C), BorderThickness = new Thickness(0, 0, 0, 1), Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), CornerRadius = new CornerRadius(6, 6, 0, 0), Child = bar } }; DockPanel.SetDock(head, Dock.Top);
        return new Grid { UseLayoutRounding = true, Children = { new DockPanel { Children = { head, new Box { Part = Part.Page, Child = body } } }, new Border { BorderBrush = Aq.Black(0.42), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(6, 6, 0, 0), IsHitTestVisible = false } } };
    }
    public override FrameworkElement PanelFrame(UIElement body) => new Border { Child = new Box(Part.Panel, body) { Padding = new Thickness(0) }, Margin = new Thickness(16, 8, 16, 24), Effect = Soft(16, 6, 0.42) };
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); var words = new Live(() => Ui.V(0, W($"{Vitals.Bpm:0}", 24, true, Aq.InkNow).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), Rich($"bpm, **{Vitals.Word}**", 11).Also(t => { t.Foreground = Aq.InkNow; t.HorizontalAlignment = HorizontalAlignment.Right; }))) { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 0, 11, 0) }; p.Pulse.Height = 62; p.Pulse.Margin = new Thickness(1, 0, 0, 0);
        var glass = new Grid { Height = 64, Margin = new Thickness(10, 5, 10, 8) }; glass.ColumnDefinitions.Add(new ColumnDefinition()); glass.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(92 * Big) }); var back = new GlassAq { Step = 16, To = 92 * Big }; Grid.SetColumnSpan(back, 2); Grid.SetColumn(words, 1); glass.Children.Add(back); glass.Children.Add(p.Pulse); glass.Children.Add(words);
        Press Row(string t, string keys, Action act) { var a = W(t); var b = W(keys); a.ClearValue(TextBlock.ForegroundProperty); b.ClearValue(TextBlock.ForegroundProperty); var x = new Press(Part.MenuItem, Ui.Row(a, b), () => { p.Close(); act(); }, t) { Height = HeightOf(Part.MenuItem), Cursor = Cursors.Arrow, HorizontalContentAlignment = HorizontalAlignment.Stretch }; return x; } FrameworkElement Line() => new Border { Height = 1, Background = Aq.S(0xC8C8C8), Margin = new Thickness(1, 6, 1, 6), SnapsToDevicePixels = true }; void Go(string r) => TriageApplication.Current.Go(r);
        var v = new StackPanel { Width = 300 * Math.Min(1.25, Big), Margin = new Thickness(0, 4, 0, 5), Children = { glass, new Border { Child = p.Tabs(), Margin = new Thickness(10, 0, 10, 8) }, p.Body } }; p.Body.Margin = new Thickness(21, 0, 21, 0); if (Slot("tray", null) is { } extra) v.Children.Add(extra);
        foreach (var e in new[] { Line(), Row("Open Triage", "", TriageApplication.Current.ShowMain), Row("Free Up Space", "", () => Go("clean")), Row("Alerts", Needs.Count > 0 ? $"{Needs.Count}" : "", () => Go("tool:alerts")), Row("Settings…", "", () => Go("settings")) }) v.Children.Add(e); return PanelFrame(v);
    }
}

/// The light in the default button: it brightens and settles once every two heartbeats, never faster than once a second.
sealed class BeatAq : FrameworkElement
{
    readonly double radius;
    public BeatAq(double radius)
    {
        this.radius = radius; Opacity = 0; IsHitTestVisible = false;
        void Go() { if (!IsVisible || !IsEnabled || !Skin.Current.Animates || !Skin.Current.IsOn("beat")) { BeginAnimation(OpacityProperty, null); return; } var a = new DoubleAnimation(0, 0.55, TimeSpan.FromSeconds(Math.Max(1, 120 / Math.Clamp(Vitals.Bpm, 40, 200)) / 2)) { AutoReverse = true, RepeatBehavior = RepeatBehavior.Forever, EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut } }; Timeline.SetDesiredFrameRate(a, 24); BeginAnimation(OpacityProperty, a); }
        IsVisibleChanged += (_, _) => Go(); IsEnabledChanged += (_, _) => Go(); Loaded += (_, _) => Go(); Unloaded += (_, _) => BeginAnimation(OpacityProperty, null);
    }
    static readonly Brush light = Aq.G(true, (0, 0xFFFFFF), (0.44, 0xE4F2FF), (0.5, 0xBFE0FF), (1, 0xFFFFFF));
    protected override void OnRender(DrawingContext dc) { if (ActualWidth > 4 && ActualHeight > 4) dc.DrawRoundedRectangle(light, null, new Rect(1, 1, ActualWidth - 2, ActualHeight - 2), radius - 1, radius - 1); }
}

/// One part of a joined control. Only the ends of the whole are round.
sealed class SegAq : FrameworkElement
{
    readonly bool blue, first, last; public State State; public SegAq(bool blue, bool first, bool last) { this.blue = blue; this.first = first; this.last = last; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight; if (w < 4 || h < 6) return; var p = new Px(dc, Px.Scale); var o = p.One; var s = State; var all = new Rect(first ? 0 : -9, 0, w + (first ? 0 : 9) + (last ? 0 : 9), h); dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, w, h)); dc.PushClip(new RectangleGeometry(new Rect(0, 0, w, h + 1)));
        dc.DrawRoundedRectangle(Aq.White_(0.8), null, new Rect(all.X, 1, all.Width, h), 5, 5); var on = s.On || s.Down; Aq.Pill(dc, all, on ? blue ? Aq.Blue : Aq.SegmentOn : Aq.Segment, Aq.SegmentEdge, 5); if (on) { p.Fill(Aq.Black(blue ? 0.14 : 0.28), 0, o, w, o); p.Fill(Aq.Black(blue ? 0.06 : 0.12), 0, 2 * o, w, o); } if (!first) p.Fill(Aq.S(0x9B9B9B), 0, o, o, h - 2 * o); dc.Pop();
    }
}
