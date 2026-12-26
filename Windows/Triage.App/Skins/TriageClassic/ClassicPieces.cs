using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class TriageClassicSkin
{
    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => W(text, 15, FontWeights.SemiBold, wrap: true);
    /// A folder's path keeps its own letters; everything else is a small capital heading.
    public override FrameworkElement Label(string text) => text.Contains('\\') || text.Contains('/') ? W(text, 12, FontWeights.SemiBold, Dim) : Caps(text);
    public override FrameworkElement Tag(string text, string tone)
    {
        var c = tone switch { "good" => Series("good"), "warm" => Series("heat"), "warn" => T.Warn, _ => T.Dim }; return new Border { Background = B(c, 0.15), CornerRadius = new CornerRadius(HeightOf(Part.Tag) / 2), Padding = new Thickness(9, 0, 9, 1), Height = HeightOf(Part.Tag), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Child = W(text, 12, FontWeights.SemiBold, Say(c)).Also(t => t.VerticalAlignment = VerticalAlignment.Center) };
    }
    public override FrameworkElement Link(string text, Action act) => new Press(Part.Link, Ui.Lbl(text, 13, FontWeights.SemiBold), act, text) { Height = HeightOf(Part.Link) }.Also(p => p.Changed += s => ((TextBlock)p.Content).TextDecorations = s.Hover ? TextDecorations.Underline : null);
    /// "78 bpm" in the heart's own color, its word under it.
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.V(0, W($"{value} {unit}", small ? 24 : 30, FontWeights.SemiBold, Say(Beat(Vitals.Bpm), true), mono: true), W(word, 12, ink: Dim));

    // MARK: Pages: a bold title, one gray line under it, then cards

    public override double PageWidth => 1400;
    internal FrameworkElement Title(string title, string under, UIElement? right = null)
    {
        var h = W(title, 28, FontWeights.Bold, wrap: true); AutomationProperties.SetHeadingLevel(h, AutomationHeadingLevel.Level1); var v = Ui.V(3, h); if (under.Length > 0) v.Children.Add(W(under, 13, ink: Dim, wrap: true).Also(t => t.MaxWidth = 860)); if (right is not FrameworkElement r) return v;
        // beside the title when there's room for both, else under it
        return new Adapt(narrow =>
        {
            if (r.Parent is Panel was) was.Children.Remove(r); if (v.Parent is Panel old) old.Children.Remove(v); r.VerticalAlignment = VerticalAlignment.Center;
            if (narrow) { r.Margin = new Thickness(0, 12, 0, 0); r.HorizontalAlignment = HorizontalAlignment.Left; return new StackPanel { Children = { v, r } }; }
            r.Margin = new Thickness(20, 0, 0, 0); DockPanel.SetDock(r, Dock.Right); return new DockPanel { Children = { r, v } };
        }, 520 * Big);
    }
    public override FrameworkElement PageHead(PageSpec p) => Title(p.Name, string.Join(" ", new[] { p.Sentence, p.Note }.Where(x => !string.IsNullOrEmpty(x))), p.Actions);
    /// A page that scrolls.
    internal ScrollViewer Flow(FrameworkElement col, double foot = 28) { var k = Look.Density; col.Margin = new Thickness(28 * k, 24 * k, 28 * k, foot * k); col.MaxWidth = PageWidth; return Ui.Scroller(new LeftColumn { Child = col }); }
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings" && p.Body.Count > 0) return p.Body[0];      // it's a list and a page of its own
        // a first section brings its own room above it
        var head = PageHead(p); var k = Look.Density; head.Margin = new Thickness(0, 0, 0, p.Name != "Apps" && p.Body.Count > 0 && p.Body[0] is FrameworkElement { Margin.Top: > 12 } ? 0 : 18);
        if (p.Fill)
        {
            var d = new DockPanel { Margin = new Thickness(28 * k, 24 * k, 28 * k, 20) }; DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
            for (var i = 0; i < p.Body.Count; i++) { if (i < p.Body.Count - 1) DockPanel.SetDock(p.Body[i], Dock.Top); d.Children.Add(p.Body[i]); } return d;
        }
        var col = new StackPanel(); col.Children.Add(head); if (p.Name == "Apps" && TriageApplication.Current?.Main is { } shell) col.Children.Add(new Live(() => WhoUses(shell)) { Margin = new Thickness(0, 0, 0, 16) });
        foreach (var b in p.Body) col.Children.Add(b is UniformGridAuto { Children.Count: 2 } two ? Pair(two) : b); if (p.Foot is not FrameworkElement f) return Flow(col);
        var s = Flow(col, 12); f.Margin = new Thickness(28 * k, 0, 28 * k, 14); f.MaxWidth = PageWidth; return new FootPanel(s, new LeftColumn { Child = f });
    }
    /// Two charts side by side share the whole width.
    static TilesTc Pair(UniformGridAuto g) { var l = g.Children.Cast<UIElement>().ToList(); g.Children.Clear(); return new TilesTc(300, Gap, l); }
    /// What's picked and the main button, on a card of their own.
    public override FrameworkElement Foot(string title, string note, UIElement? button) => new Box(Part.Card, Ui.Row(Ui.V(1, W(title, 14, FontWeights.SemiBold), W(note, 12, ink: Dim, wrap: true)), button)) { Padding = new Thickness(16, 11, 14, 11) };

    /// A titled group. Facts and rows sit together on a card.
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 22 * Look.Density, 0, 0) }; if (title.Length > 0) v.Children.Add(Caps(title)); if (note != null) v.Children.Add(W(note, 12, ink: Dim, wrap: true).Also(t => { t.MaxWidth = 760; t.Margin = new Thickness(0, 3, 0, 0); })); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 9 });
        StackPanel? facts = null; foreach (var k in kids) { if (k == null) continue; if (k.Uid != "fact") { facts = null; v.Children.Add(k); continue; } if (facts == null) v.Children.Add(new Box(Part.Card, facts = new StackPanel()) { Padding = new Thickness(16, 11, 16, 11) }); facts.Children.Add(k); }
        return v;
    }
    Border Hair() => new() { Height = 1, Background = LineB, SnapsToDevicePixels = true };
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel(); foreach (var r in rows) { if (r == null) continue; if (v.Children.Count > 0) v.Children.Add(Hair()); v.Children.Add(r); } return v.Children.Count == 0 ? v : new Box(Part.Card, v) { Padding = new Thickness(16, 4, 16, 4) };
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(1, W(title, 13, FontWeights.Medium, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(W(hint, 12, ink: Dim, wrap: true).Also(t => t.MaxWidth = 560)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { Uid = "setting", MinHeight = 38 * Look.Density, Margin = new Thickness(0, 7 * Look.Density, 0, 7 * Look.Density) }; if (control is not FrameworkElement c) { d.Children.Add(words); return d; }
        c.Margin = new Thickness(20, 0, 0, 0); if (c.VerticalAlignment == VerticalAlignment.Stretch) c.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(c, Dock.Right); d.Children.Add(c); d.Children.Add(words);
        // a wide control goes under its name when the page is too narrow for both
        d.SizeChanged += (_, e) => { if (!e.WidthChanged) return; var under = c.DesiredSize.Width > 150 && e.NewSize.Width - c.DesiredSize.Width < 130 * Big; if (under == (DockPanel.GetDock(c) == Dock.Bottom)) return; DockPanel.SetDock(c, under ? Dock.Bottom : Dock.Right); c.HorizontalAlignment = under ? HorizontalAlignment.Left : HorizontalAlignment.Right; c.Margin = under ? new Thickness(0, 8, 0, 0) : new Thickness(20, 0, 0, 0); };
        return d;
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(1, W(title, 14, FontWeights.SemiBold)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(W(sub, 12, ink: tone switch { "warn" => Say(T.Warn), "warm" => Say(Series("heat")), _ => Dim }, wrap: true)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 36 * Look.Density, Margin = new Thickness(0, 8 * Look.Density, 0, 8 * Look.Density), Background = Brushes.Transparent };
        if (icon is FrameworkElement i) { i.VerticalAlignment = VerticalAlignment.Center; var hold = new Border { Child = i, MinWidth = 20, Margin = new Thickness(0, 0, 12, 0), VerticalAlignment = VerticalAlignment.Center }; DockPanel.SetDock(hold, Dock.Left); d.Children.Add(hold); }
        if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value)
    {
        var g = new Grid { Margin = new Thickness(0, 4, 0, 4), Uid = "fact" }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1.15, GridUnitType.Star), MaxWidth = 200 * Big }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star) });
        g.Children.Add(W(name, 12, ink: Dim, wrap: true).Also(t => t.Margin = new Thickness(0, 0, 12, 0))); var v = W(value, 12, FontWeights.Medium, wrap: true); v.ToolTip = value; Grid.SetColumn(v, 1); g.Children.Add(v); return g;
    }

    /// The reading's own color for its bar and its number: a warning wins.
    internal Color Of(Reading r) => r.Past ? r.Warn ? T.Warn : T.Busy : Series(r.Id switch { "cpu" => "cpu", "mem" => "mem", "hot" => "heat", "net" => "net", "gpu" => "gpu", _ => "good" });
    internal static string IconOf(string id) => id switch { "cpu" => "processor", "mem" => "memory", "hot" => "sensors", "net" => "network", "gpu" => "game", "battery" => "battery", _ => "storage" };
    public override FrameworkElement Line(Reading r)
    {
        var g = new Grid { MinHeight = HeightOf(Part.Line) * Look.Density }; var c = Of(r); foreach (var w in new[] { new GridLength(30), new GridLength(86 * Big), new GridLength(1, GridUnitType.Star), new GridLength(178 * Big), new GridLength(230), new GridLength(r.Open == null ? 0 : 14) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int at, double left = 0) { e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(left, 0, 0, 0); Grid.SetColumn(e, at); g.Children.Add(e); }
        Put(Icon(IconOf(r.Id), 14, Say(c, true)).Also(i => i.HorizontalAlignment = HorizontalAlignment.Left), 0); Put(W(r.Name, 13, FontWeights.SemiBold), 1); Put(new BarTc(r.Fraction, c, r.Mark), 2);
        var v = W("", 13); v.Inlines.Add(new Run(r.Value) { FontWeight = FontWeights.SemiBold, Foreground = Say(c) }); if (r.Of.Length > 0) v.Inlines.Add(new Run(" " + r.Of) { Foreground = Dim }); Put(v, 3, 16); var who = W(r.Who, 12, ink: Dim); Put(who, 4, 16); if (r.Open != null) Put(Icon("forward", 9, Quiet), 5);
        g.SizeChanged += (_, e) => { var tight = e.NewSize.Width < 780 * Big; g.ColumnDefinitions[4].Width = new GridLength(tight ? 0 : 230); who.Visibility = tight ? Visibility.Collapsed : Visibility.Visible; }; g.ToolTip = r.Tip.Length > 0 ? r.Tip : null;
        var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}"; return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say);
    }

    /// The tray panel asks for one reading after another; here the first draws all of them as small tiles in a row, so the rest draw nothing.
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        if (r.Id != "cpu") return new Border { Visibility = Visibility.Collapsed }; var n = Vitals.Snap; var heat = Readings.Heat(null); var all = new List<(string name, string value, Reading r)> { ("CPU", value, r), ("Memory", Fmt.Ram(n.MemUsed), Readings.Memory(null)), ("Heat", heat.Value == "Not shared" ? "Not shared" : heat.Value, heat), ("Disk free", Fmt.Gb(n.DiskFree), Readings.Storage("Storage", null)) }; if (Readings.Battery(null) is { } b) all.Add(("Battery", b.Value, b));
        var g = new UniformGrid { Rows = 1, Margin = new Thickness(-3, 0, -3, 0) };
        foreach (var x in all) g.Children.Add(new Border { Background = Wash, CornerRadius = new CornerRadius(8), Padding = new Thickness(8, 5, 4, 7), Margin = new Thickness(3, 0, 3, 0), ToolTip = $"{x.r.Name}: {x.r.Value} {x.r.Of}".TrimEnd() + (x.r.Tip.Length > 0 ? $". {x.r.Tip}" : ""), Child = Ui.V(1, W(x.name, 11, ink: Dim), new Viewbox { StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left, Child = W(x.value, 13, FontWeights.SemiBold, Say(Of(x.r))) }) }.Also(e => AutomationProperties.SetName(e, $"{x.r.Name}, {x.r.Value}")));
        return g;
    }

    /// A picture on a small tile of its own color.
    internal FrameworkElement Chip(string icon, Color c, double side = 22, FrameworkElement? own = null) => new Border { Width = Up(side), Height = Up(side), CornerRadius = new CornerRadius(side > 30 ? 9 : 6), Background = B(c, 0.17), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Child = own ?? new KitIcon(Kit.Name(icon) ?? "info", Up(Math.Round(side * 0.62))) { Foreground = Say(c, true) } };
    /// One of the things to do: its picture, name, and caption on a card.
    public override FrameworkElement Act(HomeAction a, bool narrow)
    {
        var d = new DockPanel { Margin = new Thickness(12, 11, 10, 11) }; var i = Chip(a.Icon, Accent, 34); i.Margin = new Thickness(0, 0, 11, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Ui.V(0, W(a.Title, 13, FontWeights.SemiBold), W(a.Caption, 12, ink: Dim)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); Press p = null!; p = new Press(Part.Tile, d, () => a.Act(p), $"{a.Title}. {a.Caption}"); return p;
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open) => ToolCard(icon, title, note, open, false);
    internal Press ToolCard(string icon, string title, string note, Action open, bool pinned)
    {
        var top = Ui.Row(Chip(icon, Accent, 34), pinned ? new Sketch(14, 16, 16, new Sketch.Stroke("M5 1.500H11L10.300 6.300L13 9.200V10.500H3V9.200L5.700 6.300Z"), new Sketch.Stroke("M8 10.500V15", 1.4)) { Foreground = Say(Accent), VerticalAlignment = VerticalAlignment.Top } : null);
        return new Press(Part.Tile, Ui.V(0, top, W(title, 14, FontWeights.SemiBold).Also(t => t.Margin = new Thickness(0, 10, 0, 0)), W(note, 12, ink: Dim, wrap: true).Also(t => t.Margin = new Thickness(0, 2, 0, 0))).Also(v => v.Margin = new Thickness(16)), open, $"{title}. {note}{(pinned ? ". Pinned" : "")}") { VerticalContentAlignment = VerticalAlignment.Top };
    }
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(4, Chip(icon, Accent, 40).Also(c => { c.HorizontalAlignment = HorizontalAlignment.Center; c.Margin = new Thickness(0, 0, 0, 8); }), W(title, 16, FontWeights.SemiBold, wrap: true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; }), W(text, 13, ink: Dim, wrap: true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; t.MaxWidth = 460; }));
        if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Center; v.Children.Add(b); b.Margin = new Thickness(0, 12, 0, 0); } return new Box(Part.Card, v) { Padding = new Thickness(20, 34, 20, 34), Margin = new Thickness(0, 12, 0, 12) };
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var words = Ui.V(1, W(what, 14, FontWeights.SemiBold, wrap: true)); if (then.Length > 0) words.Children.Add(W(then, 12, ink: Dim, wrap: true)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel(); var i = Chip("warning", T.Warn, 30); i.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        if (button is FrameworkElement b) { b.Margin = new Thickness(16, 0, 0, 0); b.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); } d.Children.Add(words); return new Box(Part.Card, d) { Padding = new Thickness(14, 11, 14, 11), Margin = new Thickness(0, 8, 0, 8) };
    }

    /// What needs you, on the same strip that says there's nothing to fix.
    public override FrameworkElement NeedRow(Need n)
    {
        FrameworkElement Buttons() { var h = Ui.H(6); if (n.Later != null) h.Children.Add(Link("Not Now", n.Later)); h.Children.Add(Button(n.Button, n.Act, true, null, true)); h.VerticalAlignment = VerticalAlignment.Center; return h; } FrameworkElement Sign() => Icon(n.Id.StartsWith("ask:") ? "ai" : n.Icon, 13, Say(n.Level >= 2 ? T.Warn : Accent, true));
        return StripBox(new Fit(2, v =>
        {
            // one line when it all fits, else the detail goes under the title
            var d = new DockPanel(); var b = Buttons(); b.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); var i = Sign(); i.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
            UIElement words = v == 0 ? Ui.H(10, W(n.Title, 13, FontWeights.SemiBold), W(n.Detail, 12, ink: Dim)) : Ui.V(0, W(n.Title, 13, FontWeights.SemiBold, wrap: true), W(n.Detail, 12, ink: Dim, wrap: true)); ((FrameworkElement)words).VerticalAlignment = VerticalAlignment.Center; d.Children.Add(words); return d;
        }));
    }
    internal FrameworkElement StripBox(UIElement inside) => new LeftColumn { Child = new Border { Child = inside, MinHeight = Up(40), Background = B(T.Surface), BorderBrush = LineB, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 6, 8, 6), MaxWidth = 900, SnapsToDevicePixels = true } };

    // MARK: Settings: the list on the rail's color, each section with a colored tile

    static readonly Dictionary<string, uint> tiles = new() { ["appearance"] = 0x8E5BD6, ["phone"] = 0x1FA95A, ["alerts"] = 0xE0503C, ["tray"] = 0x3478C6, ["files"] = 0x2E8FC4, ["ai"] = 0x5E5CE6, ["privacy"] = 0x6E7683, ["advanced"] = 0x4F5966, ["plan"] = 0xC97A10 };
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new ColumnDefinition()); bool? slim = null; var side = new Border { Background = B(T.Sidebar), BorderBrush = LineB, BorderThickness = new Thickness(0, 0, 1, 0) }; g.Children.Add(side);
        void Draw(bool tight)
        {
            if (slim == tight) return; slim = tight; var l = new StackPanel { Margin = new Thickness(tight ? 8 : 12, 20, tight ? 8 : 12, 12) };
            foreach (var i in items)
            {
                var on = i.Id == now; var tile = new Border { Width = Up(24), Height = Up(24), CornerRadius = new CornerRadius(6), Background = B(C(tiles.GetValueOrDefault(i.Id, 0x8E8E93u))), VerticalAlignment = VerticalAlignment.Center, Child = new KitIcon(Kit.Name(i.Icon) ?? "settings", Up(15)) { Foreground = Brushes.White } }; UIElement inside = tight ? tile : Ui.H(10, tile, Ui.Lbl(i.Title, 13, on ? FontWeights.SemiBold : FontWeights.Normal));
                l.Children.Add(new Press(Part.Nav, inside, () => pick(i.Id), i.Title) { On = on, Height = Up(36), Margin = new Thickness(0, 0, 0, 2), Padding = tight ? new Thickness(6, 0, 6, 0) : PadOf(Part.Nav), ToolTip = tight ? i.Title : null, Kind = System.Windows.Automation.Peers.AutomationControlType.TabItem });
            }
            side.Width = tight ? double.NaN : 200 * Math.Min(1.25, Big); side.Child = Ui.Scroller(l);
        }
        g.SizeChanged += (_, e) => Draw(e.NewSize.Width < 700 * Big); Draw(false);
        var col = Ui.V(0, W(items.FirstOrDefault(i => i.Id == now)?.Title ?? "Settings", 24, FontWeights.Bold).Also(t => { t.Margin = new Thickness(0, 0, 0, 16); AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); }), body); var s = Flow(col); col.MaxWidth = 900; Grid.SetColumn(s, 1); g.Children.Add(s); return g;
    }

    // MARK: Files and tables

    /// The name, then where it is, then the buttons: on a line of their own when there isn't room beside the name.
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        var t = W(title, two ? 20 : 26, FontWeights.Bold, two && !active ? Dim : null); AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); // the buttons take a second line before any of them is cut
        FrameworkElement tool = (FrameworkElement)tools; if (tools is Panel all) { var wrap = new WrapPanel(); foreach (var k in all.Children.Cast<FrameworkElement>().ToList()) { all.Children.Remove(k); k.Margin = new Thickness(0, 2, two ? k is TextBox ? 4 : 0 : 6, 2); if (two && k is TextBox) k.Width = 80 * Math.Min(1.15, Big); wrap.Children.Add(k); } tool = wrap; }
        var name = new DockPanel(); if (two) { ((FrameworkElement)nav).Margin = new Thickness(-6, 0, 4, 0); DockPanel.SetDock(nav, Dock.Left); name.Children.Add(nav); } name.Children.Add(t); t.VerticalAlignment = VerticalAlignment.Center; t.ToolTip = title; var words = Ui.V(1, name, path);
        return new Adapt(narrow => { if (tool.Parent is Panel a) a.Children.Remove(tool); if (words.Parent is Panel b) b.Children.Remove(words); tool.VerticalAlignment = VerticalAlignment.Center; if (narrow) { tool.Margin = new Thickness(0, 8, 0, 0); tool.HorizontalAlignment = HorizontalAlignment.Left; return new StackPanel { Children = { words, tool } }; } tool.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(tool, Dock.Right); return new DockPanel { Children = { tool, words } }; }, two ? 100_000 : 620 * Big) { Margin = new Thickness(0, 6, 0, 10) };
    }
    /// Places, the folder, and the preview. When it's tight the preview opens under the buttons, beside the names, and only for one picked thing;
    /// two folders side by side keep the room for their names.
    public override bool OwnsFiles => true;
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var g = new Grid(); foreach (var w in new[] { new GridLength(f.Places == null ? 0 : 212 * Big), new GridLength(1, GridUnitType.Star), GridLength.Auto }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); foreach (var h in new[] { GridLength.Auto, new GridLength(1, GridUnitType.Star), GridLength.Auto }) g.RowDefinitions.Add(new RowDefinition { Height = h });
        void Put(UIElement e, int col, int row, int rows = 1) { Grid.SetColumn(e, col); Grid.SetRow(e, row); Grid.SetRowSpan(e, rows); g.Children.Add(e); } if (f.Places != null) Put(new Box(Part.Side, f.Places) { Padding = new Thickness(0, 0, 1, 0) }, 0, 0, 3);
        var pad = T.Pad * Look.Density; var two = f.Panes.Count > 1; if (!two) { var (head, list) = f.Panes[0]; head.Margin = new Thickness(pad, 20, 18, 10); list.Margin = new Thickness(pad, 0, 18, 0); Put(head, 1, 0); Put(list, 1, 1); }
        else { var both = new Grid(); for (var i = 0; i < f.Panes.Count; i++) { both.ColumnDefinitions.Add(new ColumnDefinition()); var (head, list) = f.Panes[i]; head.Margin = new Thickness(0, 16, 0, 10); list.Margin = default; DockPanel.SetDock(head, Dock.Top); var one = new DockPanel { Margin = new Thickness(i == 0 ? 18 : 8, 0, i == 0 ? 8 : 12, 0), Children = { head, list } }; Grid.SetColumn(one, i); both.Children.Add(one); } Put(both, 1, 0, 2); }
        f.Foot.BorderBrush = LineB; f.Foot.BorderThickness = new Thickness(0, 1, 0, 0); Put(f.Foot, 1, 2); if (f.Preview is not { } p) { Grid.SetColumnSpan(f.Foot, 2); return g; }
        p.Width = 278; p.BorderBrush = LineB; Put(p, 2, 0, 3); void Fit()
        {
            var room = g.ActualWidth - g.ColumnDefinitions[0].ActualWidth; if (room <= 0) return; var tight = room <= 860; p.Visibility = !tight || !two && f.Picked() ? Visibility.Visible : Visibility.Collapsed; Grid.SetRow(p, tight ? 1 : 0); Grid.SetRowSpan(p, tight ? 1 : 3); p.BorderThickness = new Thickness(1, tight ? 1 : 0, 0, 0); if (!two) Grid.SetColumnSpan(f.Panes[0].head, tight ? 2 : 1); Grid.SetColumnSpan(f.Foot, tight ? 2 : 1);
        }
        f.Refit = Fit; g.SizeChanged += (_, _) => Fit(); g.Loaded += (_, _) => Fit(); return g;
    }
    public override FrameworkElement Views(string now, Action<string> pick)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal }; foreach (var (v, name) in new[] { ("list", "List"), ("icons", "Icons") }) p.Children.Add(new Press(Part.Choice, Icon(v == "list" ? "list" : "grid", 12, null), () => pick(v), name) { On = now == v, Height = HeightOf(Part.Choice), Width = Up(32), Padding = default, ToolTip = name }); return new Box(Part.ChoiceFrame, p) { Height = HeightOf(Part.ChoiceFrame), VerticalAlignment = VerticalAlignment.Center };
    }
    /// The name comes first: in a narrow list the date steps aside, then the size.
    static Grid Frame(Col[] cols)
    {
        var g = Table.Frame(cols); if (cols.All(c => c.SortKey != "date")) return g; int date = Array.FindIndex(cols, c => c.SortKey == "date"), size = Array.FindIndex(cols, c => c.SortKey == "size"); var full = g.ColumnDefinitions.Select(c => c.Width).ToArray();
        g.SizeChanged += (_, e) =>
        {
            if (!e.WidthChanged) return; double room = e.NewSize.Width - full.Where(w => w.IsAbsolute).Sum(w => w.Value), name = 170 * Big; var noDate = room < name; if (noDate) room += full[date].Value; var noSize = size >= 0 && noDate && room < 110 * Big;
            foreach (var (at, off) in new[] { (date, noDate), (size, noSize) }) { if (at < 0) continue; var want = off ? new GridLength(0) : full[at]; if (g.ColumnDefinitions[at].Width == want) continue; g.ColumnDefinitions[at].Width = want; foreach (UIElement k in g.Children) if (Grid.GetColumn(k) == at) k.Visibility = off ? Visibility.Collapsed : Visibility.Visible; }
        };
        return g;
    }
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Frame(cols); g.Height = HeightOf(Part.Head);
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey; var words = Ui.H(4, Ui.Lbl(c.Title, 12, FontWeights.SemiBold)); if (on) words.Children.Add(Icon(ascending ? "up" : "down", 9, null).Also(x => x.Width = x.Height = 11));
            FrameworkElement e = words; if (c.SortKey is { } k) e = new Press(Part.Head, words, () => sort(k), $"Sort by {c.Title}") { On = on }; else ((TextBlock)words.Children[0]).Foreground = Dim; e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(6, 0, 6, 0); Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new Border { Child = g, Padding = new Thickness(2, 0, 2, 0), BorderBrush = LineB, BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var g = Frame(cols); for (var i = 0; i < cols.Length && i < cells.Count; i++) { if (cells[i] is not FrameworkElement e) continue; e.Margin = new Thickness(6 + e.Margin.Left, 0, 6, 0); e.VerticalAlignment = VerticalAlignment.Center; if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right; Grid.SetColumn(e, i); g.Children.Add(e); }
        return new RowBox { Child = g, On = on, MinHeight = HeightOf(Part.Row) * Look.Density, Padding = new Thickness(2, 2, 2, 2) };
    }

    // MARK: Messages, and the tray

    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(12, Icon(text.Contains("Recycle Bin") ? "trash" : "check", 13, B(C(0x34C9B2))), W(text, 13, FontWeights.Medium, Brushes.White).Also(t => t.MaxWidth = 560)); if (action != null) row.Children.Add(Button(action, act, true, null, true)); var x = new KitIcon("close", 14) { Foreground = B(Colors.White, 0.75) }; row.Children.Add(new Press(Part.Link, x, close, "Close") { Width = Up(26), Height = Up(26), Padding = default, ToolTip = "Close", VerticalAlignment = VerticalAlignment.Center });
        var b = new Box(Part.Toast, row) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16, 16, 16, 22) }; b.Effect = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, BlurRadius = 18, ShadowDepth = 3, Direction = 270, Opacity = 0.35 }; return b;
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 42, Background = Brushes.Transparent }; Caption.Drag(bar, w); bar.Children.Add(W(title, 15, FontWeights.Bold).Also(t => { t.Margin = new Thickness(24, 4, 60, 0); t.VerticalAlignment = VerticalAlignment.Center; t.IsHitTestVisible = false; })); bar.Children.Add(Caption.Button(w, Caption.Do.Close, new Size(46, 32)).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.VerticalAlignment = VerticalAlignment.Top; })); DockPanel.SetDock(bar, Dock.Top);
        return new Border { Background = B(T.Bg), BorderBrush = B(T.WindowEdge), BorderThickness = new Thickness(1), Child = new DockPanel { Children = { bar, body } } };
    }
    /// Tabs on top, the heart on its own dark strip, the readings as small tiles, what's using the most, and the buttons at the foot.
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); if (p.Buttons.Parent is Panel was) was.Children.Remove(p.Buttons); void Go(string route) { p.Close(); TriageApplication.Current.Go(route); } var wide = 352 * Math.Min(1.3, Big);
        var said = new Live(() => Ui.V(0, W($"{Vitals.Bpm:0}", 26, FontWeights.SemiBold, Say(Beat(Vitals.Bpm), true)), W($"bpm, {Status}", 12, ink: Dim))) { VerticalAlignment = VerticalAlignment.Center, MinWidth = 92 * Big }; p.Pulse.Height = 44; p.Pulse.Margin = new Thickness(8, 0, 0, 0); var h = new DockPanel(); DockPanel.SetDock(said, Dock.Left); h.Children.Add(said); h.Children.Add(p.Pulse);
        var heart = new Press(Part.Act, new Border { Child = h, Background = T.Dark ? B(Colors.Black, 0.28) : B(T.Surface), BorderBrush = LineB, BorderThickness = new Thickness(T.Dark ? 0 : 1), CornerRadius = new CornerRadius(12), Padding = new Thickness(12, 8, 12, 8) }, () => Go("heart"), "Heart") { ToolTip = "Your PC's heartbeat. Click for the full monitor.", Margin = new Thickness(12, 8, 12, 8) };
        var say = new Live(() => W(Demo.On ? $"{Vitals.Computer} is on and doing well." : Needs.Sentence, 12, Needs.Count > 0 && !Demo.On ? FontWeights.SemiBold : FontWeights.Normal, Needs.Count > 0 && !Demo.On ? Ink : Dim, true).Also(t => { if (Needs.Count > 0 && !Demo.On) t.Hand(() => Go("home")); })) { Margin = new Thickness(14, 0, 14, 8) };
        p.Body.Margin = new Thickness(12, 0, 12, 0); var foot = Ui.Row(Ui.H(2, IconButton("search", () => { p.Close(); QuickSearch.Toggle(); }, "Search (Alt+Space)", 14, false), IconButton("settings", () => Go("settings"), "Settings", 14, false)), Ui.H(8, Button("Free Up Space", () => Go("clean"), false, null, false), Button("Open Triage", () => { p.Close(); TriageApplication.Current.ShowMain(); }, true, null, false))); foot.Margin = new Thickness(10, 10, 12, 12);
        var v = new StackPanel { Width = wide, Children = { p.Tabs().Also(t => t.Margin = new Thickness(12, 12, 12, 0)), heart, say, p.Body } }; if (Pro.TrialChip(() => Go("settings:license")) is FrameworkElement chip) { chip.HorizontalAlignment = HorizontalAlignment.Center; chip.Margin = new Thickness(0, 8, 0, 0); v.Children.Add(chip); } v.Children.Add(foot); return PanelFrame(v);
    }
}
