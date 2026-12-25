using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;

namespace Triage.App;

public sealed partial class Win11Skin
{
    // MARK: Pressed things

    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, icon, small);
    internal Press Btn(string text, Action act, bool main = false, string? icon = null, bool small = false, bool subtle = false)
    {
        var part = main ? Part.Main : subtle ? Part.Icon : Part.Other; var words = Ui.Lbl(text); UIElement c = icon == null ? words : Ui.H(8, Sym(icon), words); if (icon != null) ((StackPanel)c).Children[0].SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Left);
        return new Press(part, c, act, text) { Height = HeightOf(part == Part.Icon ? Part.Other : part, small), Padding = new Thickness(small ? 9 : 11, 0, small ? 9 : 11, 1), Tag = text, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    }
    public override FrameworkElement Link(string text, Action act) => new Press(Part.Link, Ui.Lbl(text), act, text) { Height = HeightOf(Part.Link), Padding = new Thickness(8, 0, 8, 0), VerticalAlignment = VerticalAlignment.Center };
    internal Press Square(string icon, Action act, string tip, bool on = false, double w = 32, double h = 32, double size = 16) => new(Part.Icon, icon is "menu" or "sort" or "arrow" ? new Glyph11(icon, size) : Sym(icon, size), act, tip) { Width = w, Height = h, On = on, Padding = default, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) => new Press(Part.Icon, Icon(icon, size, null, on), act, tip ?? icon) { Width = 32, Height = 32, Padding = default, On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        if (items.Count > 4 && !wide) return Ui.Combo(items, current, pick, 150 * Big); Panel p = wide ? new UniformGrid { Rows = 1 } : new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (v, label) in items) { var val = v; p.Children.Add(new Press(Part.Choice, Ui.Lbl(label), () => pick(val), label) { On = Equals(v, current), Height = HeightOf(Part.Choice), Padding = wide ? new Thickness(4, 0, 4, 1) : new Thickness(11, 0, 11, 1), Cursor = Cursors.Arrow }); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return new Box(Part.ChoiceFrame, p) { HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Height = HeightOf(Part.ChoiceFrame) };
    }
    /// On or Off is said in a word too, left of the switch.
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name)
    {
        var word = W(on ? "On" : "Off"); word.VerticalAlignment = VerticalAlignment.Center; word.MinWidth = 24 * Big; word.TextAlignment = TextAlignment.Right; Press p = null!; p = new Press(Part.Switch, null, () => { p.On = !p.On; word.Text = p.On ? "On" : "Off"; changed(p.On); }, name) { On = on, Width = 40, Height = 20, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
        var h = Ui.H(12, word, p); h.VerticalAlignment = VerticalAlignment.Center; h.Loaded += (_, _) => { if (h.Parent is StackPanel { Orientation: Orientation.Horizontal } by && by.Children.OfType<TextBlock>().Any()) word.Visibility = Visibility.Collapsed; };      // it already has a name beside it
        h.IsEnabledChanged += (_, _) => word.Foreground = B(h.IsEnabled ? T.Ink : T.Faint); return h;
    }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => W(text, 14, true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level2));
    public override FrameworkElement Tag(string text, string tone)
    {
        var (back, ink) = tone switch { "good" => (C("goodBg"), T.Dark ? T.Good : Color.FromRgb(0x0B, 0x5E, 0x0B)), "warm" => (C("busyBg"), T.Dark ? T.Busy : Color.FromRgb(0x7A, 0x48, 0)), "warn" => (C("warnBg"), T.Warn), _ => (T.Selection, T.Dim) };
        return new Border { Background = B(back), CornerRadius = new CornerRadius(4), Height = HeightOf(Part.Tag), Padding = new Thickness(8, 0, 8, 0), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Child = W(text, 12, false, B(ink)).Also(t => t.VerticalAlignment = VerticalAlignment.Center) };
    }
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, new TextBlock { Text = n > 9 ? "9+" : $"{n}", FontFamily = Font, FontSize = 12, Foreground = InkOf(Part.Badge, default), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, -1, 0, 0) }) { Height = 16, MinWidth = 16, IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center };
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.V(0, W($"{value} {unit}", small ? 20 : 28, true), W(word, 12, false, Dim).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right));
    /// A line across, for cards and lists.
    internal Border Rule(Thickness m = default) => new() { Height = One, Background = B(T.Line), Margin = m, SnapsToDevicePixels = true };

    // MARK: Pages

    internal FrameworkElement Title(string name, string under, FrameworkElement? right = null)
    {
        var v = new StackPanel(); v.Children.Add(W(name, 28, true, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1))); if (under.Length > 0) v.Children.Add(W(under, 14, false, Dim, true).Also(t => { t.Margin = new Thickness(0, 2, 0, 0); t.MaxWidth = 760; })); if (right == null) return v;
        var d = new DockPanel(); right.VerticalAlignment = VerticalAlignment.Bottom; right.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(right, Dock.Right); d.Children.Add(right); d.Children.Add(v); return d;
    }
    public override FrameworkElement PageHead(PageSpec p) => Title(p.Name, string.Join(" ", new[] { p.Sentence is { Length: > 0 } s ? s.EndsWith('.') || s.EndsWith('?') ? s : s + "." : "", p.Note ?? "" }.Where(x => x.Length > 0)), p.Actions as FrameworkElement);
    internal static UIElement Flow(StackPanel col, double max = 1120) { col.MaxWidth = max; col.Margin = new Thickness(0, 22, 0, 24); return Ui.Scroller(new Gutter { Child = col }); }
    public override UIElement Page(PageSpec p)
    {
        var d = new DockPanel(); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); } var head = PageHead(p);
        if (p.Fill)
        {
            if (p.Name == "Settings") { foreach (var b in p.Body) d.Children.Add(b); return d; }
            var inside = new DockPanel { Margin = new Thickness(0, 22, 0, 16) }; head.Margin = new Thickness(0, 0, 0, 16); DockPanel.SetDock(head, Dock.Top); inside.Children.Add(head); foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); inside.Children.Add(b); } d.Children.Add(new Gutter { Child = inside }); return d;
        }
        var col = new StackPanel(); head.Margin = new Thickness(0, 0, 0, 16); col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); d.Children.Add(Flow(col)); return d;
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => new Border { BorderBrush = B(T.Line), BorderThickness = new Thickness(0, One, 0, 0), Background = K("layer"), Child = new Gutter { Child = Ui.Row(Ui.V(0, W(title, 14, true), W(note, 12, false, Dim, true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center), button).Also(r => { r.Margin = new Thickness(0, 12, 0, 12); r.MaxWidth = 1120; }) }, SnapsToDevicePixels = true };
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 18, 0, 0) }; if (title.Length > 0) v.Children.Add(Heading(title)); if (note != null) v.Children.Add(W(note, 12, false, Dim, true).Also(t => t.MaxWidth = 760)); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 8 });
        // short facts share one card; everything else brings its own
        var facts = kids.Where(k => k is Grid { Uid: "fact" }).ToList(); if (facts.Count > 1) { var inside = new StackPanel(); foreach (var f in facts) inside.Children.Add(f); v.Children.Add(new Box(Part.Card, inside) { Padding = new Thickness(16, 12, 16, 12) }); } foreach (var k in kids) if (k != null && !(facts.Count > 1 && facts.Contains(k))) v.Children.Add(k); return v;
    }
    /// A card for every row, a hair apart, as in Windows' own Settings.
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel(); foreach (var r in rows) if (r != null) { var e = r is Press { Part: Part.Line } p ? p : new Box(Part.Card, r) { Padding = new Thickness(16, 0, 16, 0) } as FrameworkElement; e.Margin = new Thickness(0, 0, 0, 4); v.Children.Add(e); } return v;
    }
    FrameworkElement Lay(UIElement? icon, string title, string? sub, UIElement? right, Brush? subInk = null)
    {
        var two = !string.IsNullOrEmpty(sub); var words = Ui.V(0, W(title, 14, wrap: true)); if (two) words.Children.Add(W(sub!, 12, false, subInk ?? Dim, true).Also(t => t.MaxWidth = 640)); words.VerticalAlignment = VerticalAlignment.Center; words.Margin = new Thickness(0, 6, 0, 7);
        var d = new DockPanel { MinHeight = Math.Round((two ? 66 : 46) * Look.Density) }; if (icon is FrameworkElement i) { i.VerticalAlignment = VerticalAlignment.Center; i.Margin = new Thickness(0, 0, 16, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); if (r.VerticalAlignment == VerticalAlignment.Stretch) r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return d;
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control) => Lay(null, title, hint, control).Also(e => e.Uid = "setting");
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var e = Lay(icon, title, sub, right ?? (click != null ? new Glyph11("right", 12) : null), tone switch { "warn" => B(T.Warn), "warm" => B(T.Busy), _ => null }); return click == null ? e : new Press(Part.Line, e, click, title) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement Fact(string name, string value) { var g = new Grid { Uid = "fact", Margin = new Thickness(0, 3, 0, 3) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(0.9, GridUnitType.Star), MaxWidth = 170 * Big }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star) }); g.Children.Add(W(name, 12, false, Dim)); var v = W(value, 12, wrap: true); v.ToolTip = value; Grid.SetColumn(v, 1); g.Children.Add(v); return g; }

    internal static string IconOf(string id) => id switch { "cpu" => "processor", "mem" => "memory", "hot" => "sensors", "disk" => "storage", "gpu" => "computer", "net" => "network", _ => Kit.Name(id) ?? "info" };
    /// The last minute and a half where there is one; a level line for what hardly moves.
    internal static List<double> Past(Reading r) { var l = r.Id switch { "cpu" => Vitals.Cpu.Select(v => v / 100).ToList(), "mem" => Vitals.Mem.Select(v => v / 100).ToList(), _ => new List<double>() }; if (r.Id == "hot") { var h = Math.Clamp((r.Fraction * 100 - 30) / 70, 0, 1); return new() { h, h }; } return l.Count > 1 ? l : new() { r.Fraction, r.Fraction }; }
    internal string TopSays(Reading r) => (r.Tip.Length > 0 ? r.Tip + " " : "") + (r.Id is "cpu" or "mem" ? "The graph shows the last 90 seconds. The top is 100%." : "");
    internal Color Hue(Reading r) => r.Past ? r.Warn ? T.Warn : T.Busy : Series(r.Id);
    internal FrameworkElement Card68(Reading r, string who, string value, UIElement end)
    {
        var g = new Grid { MinHeight = 66, Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(36), new GridLength(1, GridUnitType.Star), new GridLength(156), new GridLength(108 * Big), new GridLength(40) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c, HorizontalAlignment h = HorizontalAlignment.Left) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = h; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Sym(IconOf(r.Id), 20), 0); Put(Ui.V(0, W(r.Name), W(who, 12, false, Dim)), 1); Put(new Trend11(Past(r), Hue(r)) { Width = 140, Height = 36 }, 2, HorizontalAlignment.Right); Put(W(value, 14, r.Past, r.Past ? B(Hue(r)) : null), 3, HorizontalAlignment.Right); Put((FrameworkElement)end, 4, HorizontalAlignment.Right); g.ToolTip = TopSays(r) is { Length: > 0 } tip ? tip : null; return g;
    }
    internal static string Short(Reading r) => r.Id switch { "mem" => $"{r.Value.Replace(" GB", "")} {r.Of.Replace("used of", "of")}", "disk" => r.Value + " free", _ => r.Value };
    public override FrameworkElement Line(Reading r) { var g = Card68(r, r.Who, Short(r), r.Open != null ? new Glyph11("right", 12) : new Border()); var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}"; if (r.Open == null) { AutomationProperties.SetName(g, say); return g; } return new Press(Part.Line, g, r.Open, say) { Cursor = Cursors.Arrow }; }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = Up(29) }; foreach (var w in new[] { new GridLength(28), new GridLength(1, GridUnitType.Star), new GridLength(84), new GridLength(100 * Big) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c, bool right = false) { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = right ? HorizontalAlignment.Right : c == 2 ? HorizontalAlignment.Stretch : HorizontalAlignment.Left; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Sym(IconOf(r.Id)), 0); Put(W(r.Name), 1); Put(Bar(r.Fraction, Hue(r)), 2); Put(W(value), 3, true); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    internal FrameworkElement Bar(double part, Color c) { var g = new Grid { Height = 3 }; var a = Math.Clamp(part, 0, 1); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(a, GridUnitType.Star) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1 - a, GridUnitType.Star) }); var back = new Border { Background = B(T.Track), CornerRadius = new CornerRadius(1.5) }; Grid.SetColumnSpan(back, 2); g.Children.Add(back); g.Children.Add(new Border { Background = B(c), CornerRadius = new CornerRadius(1.5) }); return g; }

    public override FrameworkElement Act(HomeAction a, bool narrow) => Btn(a.Title, () => a.Act((FrameworkElement)Keyboard.FocusedElement), icon: a.Icon);
    public override FrameworkElement Tile(string icon, string title, string note, Action open) => new Press(Part.Tile, Lay(Sym(icon, 20), title, note, null), open, $"{title}. {note}") { Cursor = Cursors.Arrow };
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(0, Sym(icon, 32, Dim).Also(i => i.Margin = new Thickness(0, 0, 0, 12)), W(title.TrimEnd('.'), 14, true, wrap: true), W(text, 12, false, Dim, true)); foreach (FrameworkElement e in v.Children) { e.HorizontalAlignment = HorizontalAlignment.Center; if (e is TextBlock t) { t.TextAlignment = TextAlignment.Center; t.MaxWidth = 460; } }
        if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Center; b.Margin = new Thickness(0, 14, 0, 0); v.Children.Add(b); } return new Box(Part.Card, v) { Padding = new Thickness(20, 28, 20, 28), VerticalAlignment = VerticalAlignment.Top };
    }
    /// News in the page: a picture, a bold line, the rest, and what to do about it. `tone`: info, good, busy, or warn.
    internal FrameworkElement InfoBar(string icon, string tone, string title, string text, params UIElement[] buttons)
    {
        var d = new DockPanel { MinHeight = 32 }; var i = Sym(icon, 16, B(tone switch { "good" => T.Good, "busy" => T.Busy, "warn" => T.Warn, _ => Accent })); i.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (buttons.Length > 0) { var h = Ui.H(8, buttons); h.VerticalAlignment = VerticalAlignment.Center; h.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(h, Dock.Right); d.Children.Add(h); }
        var t = W("", wrap: true); t.Inlines.Add(new Run(title) { FontWeight = FontWeights.SemiBold }); if (text.Length > 0) t.Inlines.Add(new Run("  " + text)); t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(0, 0, 0, 1); d.Children.Add(t);
        return tone == "info" ? new Box(Part.Need, d) : new Border { Background = K(tone + "Bg"), BorderBrush = K("cardLine"), BorderThickness = new Thickness(One), CornerRadius = new CornerRadius(4), Padding = new Thickness(14, 7, 7, 7), Child = d };
    }
    static string Dot(string s) => s.Length == 0 || s.EndsWith('.') || s.EndsWith('?') ? s : s + ".";
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => InfoBar("warning", "warn", Dot(what), then, button == null ? Array.Empty<UIElement>() : new[] { button });
    public override FrameworkElement NeedRow(Need n) => InfoBar(n.Id.StartsWith("ask:") ? "ai" : n.Icon, n.Level >= 2 ? "busy" : "info", Dot(n.Title), n.Detail, n.Later == null ? new UIElement[] { Btn(n.Button, n.Act, true) } : new UIElement[] { Btn(n.Button, n.Act, true), Btn("Not now", n.Later, subtle: true) });

    /// Settings: nine cards; each opens its own page, with the way back in its title.
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var shell = TriageApplication.Current?.Main; var col = new StackPanel();
        if (shell?.Route == "settings") { col.Children.Add(Title("Settings", "Changes are saved as you make them.").Also(t => t.Margin = new Thickness(0, 0, 0, 16))); col.Children.Add(Rows(items.Select(i => (UIElement?)Item(Sym(i.Icon, 20), i.Title, About(i.Id), null, () => shell.Go(i.Route), "plain")))); return (FrameworkElement)Flow(col); }
        var here = items.First(i => i.Id == now); var back = new Press(Part.Act, W("Settings", 28, true, Dim), () => shell?.Go("settings"), "Settings") { Padding = new Thickness(0), HorizontalAlignment = HorizontalAlignment.Left }; back.Changed += s => ((TextBlock)back.Content).Foreground = s.Hover ? B(T.Ink) : Dim;
        var head = Ui.H(12, back, new Glyph11("right", 16).Also(g => g.SetValue(TextElement.ForegroundProperty, Dim)), W(here.Title, 28, true)); foreach (FrameworkElement e in head.Children) e.VerticalAlignment = VerticalAlignment.Center; col.Children.Add(head); col.Children.Add(W(About(now), 14, false, Dim).Also(t => t.Margin = new Thickness(0, 2, 0, 0))); body.SetValue(FrameworkElement.MarginProperty, new Thickness(0, 16, 0, 0)); col.Children.Add(body); return (FrameworkElement)Flow(col);
    }
    static string About(string id) => id switch { "appearance" => "Theme, colors, text size, and what shows on Home", "iphone" or "phone" => "Pair your phone, and choose what it may do", "alerts" => "When Triage speaks up", "tray" => "How Triage opens, closes, and starts", "files" => "How Files works", "ai" => "How AI helpers ask you", "privacy" => "What Triage keeps, and what it never sends", "advanced" => "How closely Triage looks", _ => "Your plan and your key" };

    // MARK: Lists

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.Frame(cols); g.Height = HeightOf(Part.Head);
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey; var h = Ui.H(6, W(c.Title, 12, false, B(on ? T.Ink : T.Dim))); if (on) h.Children.Add(new Glyph11(ascending ? "up" : "down", 12).Also(x => x.SetValue(TextElement.ForegroundProperty, Dim))); foreach (FrameworkElement k in h.Children) k.VerticalAlignment = VerticalAlignment.Center;
            FrameworkElement e = h; if (c.SortKey is { } key) e = new Press(Part.Head, h, () => sort(key), $"Sort by {c.Title}") { On = false, Cursor = Cursors.Arrow, Height = HeightOf(Part.Head) - 4, Padding = new Thickness(8, 0, 8, 0), HorizontalContentAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left, Margin = new Thickness(-2, 0, 0, 0) }; else { h.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; h.Margin = new Thickness(6, 0, 6, 0); }
            e.VerticalAlignment = VerticalAlignment.Center; var cell = new Grid { Children = { e } }; if (i > 0 && cols.Take(i).Any(x => x.Title.Length > 0)) cell.Children.Add(new Border { Width = One, Height = 16, Background = B(T.Line), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(-3, 0, 0, 0), SnapsToDevicePixels = true }); Grid.SetColumn(cell, i); g.Children.Add(cell);
        }
        var p = PadOf(Part.Row); return new Border { Child = g, Padding = new Thickness(p.Left - 6, 0, p.Right - 6, 0), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, One), SnapsToDevicePixels = true };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        // a folder's other columns step back from the names
        if (cols.Any(c => c.SortKey == "date") && cols.Any(c => c.SortKey == "size")) for (var i = 2; i < cells.Count; i++) if (cells[i] is TextBlock t) { t.FontSize = 12 * Look.TextScale; t.Foreground = Dim; }
        return base.TableRow(cols, cells, on, false).Also(r => r.Cursor = Cursors.Arrow);
    }

    // MARK: Floating things

    /// The shadow is under a copy of the shape, so the words on top stay sharp.
    internal static FrameworkElement Lift(FrameworkElement e, Part part, bool high = false)
    {
        var dark = Skin.Current.T.Dark; var back = new Box { Part = part, Effect = Deep(dark, high) }; var g = new Grid { Children = { back, e }, HorizontalAlignment = e.HorizontalAlignment, VerticalAlignment = e.VerticalAlignment, Margin = e.Margin }; e.Margin = default; e.HorizontalAlignment = HorizontalAlignment.Stretch; e.VerticalAlignment = VerticalAlignment.Stretch; return g;
    }
    static DropShadowEffect Deep(bool dark, bool high) { var d = new DropShadowEffect { Color = Colors.Black, Opacity = high ? dark ? 0.5 : 0.28 : dark ? 0.4 : 0.2, BlurRadius = high ? 56 : 18, ShadowDepth = high ? 20 : 6, Direction = 270 }; d.Freeze(); return d; }
    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel { Margin = new Thickness(24, 24, 24, 24) }; v.Children.Add(W(q.Title, 20, true, wrap: true)); if (q.Text.Length > 0 && q.Rows.Count > 0) v.Children.Add(W(q.Text, wrap: true).Also(t => t.Margin = new Thickness(0, 12, 0, 6)));
        foreach (var (r, i) in q.Rows.Select((r, i) => (r, i))) { if (i > 0) v.Children.Add(Rule()); var icon = Sym(r.Name switch { "Old downloads" => "download", "App caches" => "apps", "Old iPhone backups" => "phone", "Recycle Bin" => "trash", _ => r.Icon.Length > 0 ? r.Icon : "document" }, 20); v.Children.Add(Lay(icon, r.Name, r.Detail, r.Amount.Length > 0 ? W(r.Amount) : null).Also(d => { d.MinHeight = r.Detail.Length > 0 ? 56 : 40; icon.Margin = new Thickness(0, 0, 14, 0); })); }
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 12, 0, 0) }); if (q.Text.Length > 0 && q.Rows.Count == 0) v.Children.Add(W(q.Text, wrap: true).Also(t => t.Margin = new Thickness(0, 12, 0, 0)));
        var foot = new Border { Background = K("solidBase"), BorderBrush = K("cardLine"), BorderThickness = new Thickness(0, One, 0, 0), CornerRadius = new CornerRadius(0, 0, 7, 7), Padding = new Thickness(24), Margin = new Thickness(One, 0, One, One), Child = DialogButtons(q, done) }; var all = new DockPanel(); DockPanel.SetDock(foot, Dock.Bottom); all.Children.Add(foot); all.Children.Add(Ui.Scroller(v));
        return Lift(new Box(Part.Dialog, all) { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) }, Part.Dialog, true).Also(g => g.Width = Math.Min(640, Math.Clamp(q.Width, 320, 548) * Math.Min(1.3, Big)));
    }
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done)
    {
        // no color on an AI's question, and Cancel is the ready one where there's no way back
        bool Lit((string id, string label, bool main) b) => b.main && !q.Danger && b.id != "approve"; var l = q.Buttons.OrderBy(b => b.id is "no" or "later" ? 2 : b.id == "deny" ? 0 : 1).ToList(); var g = new UniformGrid { Rows = 1, Margin = new Thickness(-4, 0, -4, 0) }; if (l.Count == 1) g.Columns = 2; if (l.Count == 1) g.FirstColumn = 1;
        foreach (var b in l) g.Children.Add(Btn(b.label, () => done(b.id), Lit(b)).Also(x => { x.HorizontalAlignment = HorizontalAlignment.Stretch; x.Margin = new Thickness(4, 0, 4, 0); if (Lit(b) || q.Danger && b.id == "no") x.Name = "MainButton"; })); return g;
    }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var h = Ui.H(12, Sym("info", 16, B(Accent)), W(text, wrap: true).Also(t => { t.MaxWidth = 520; t.VerticalAlignment = VerticalAlignment.Center; })); var end = Ui.H(4); if (action != null) end.Children.Add(Btn(action, act)); end.Children.Add(IconButton("close", close, "Close", 12, false)); end.Margin = new Thickness(12, 0, 0, 0); h.Children.Add(end); return Lift(new Box(Part.Toast, h) { MinHeight = 48, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(24) }, Part.Toast);
    }
    internal Brush Mica(bool lit) => !lit ? K("bg") : T.Dark ? micaDark : micaLight; static readonly Brush micaLight = Soft(0xE6EFF6, 0xEDF1F7, 0xF1EFF7, 0.45), micaDark = Soft(0x1A2226, 0x1F2024, 0x23202A, 0.5);
    static Brush Soft(uint a, uint b, uint c, double at) { Color R(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v); var g = new LinearGradientBrush { StartPoint = new Point(0, 0.2), EndPoint = new Point(1, 0.8) }; g.GradientStops.Add(new(R(a), 0)); g.GradientStops.Add(new(R(b), at)); g.GradientStops.Add(new(R(c), 1)); g.Freeze(); return g; }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 40 }; var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag); bar.Children.Add(Ui.H(12, Sym("appmark"), W(title, 12)).Also(h => { h.Margin = new Thickness(16, 0, 60, 0); h.VerticalAlignment = VerticalAlignment.Center; h.IsHitTestVisible = false; foreach (FrameworkElement e in h.Children) e.VerticalAlignment = VerticalAlignment.Center; })); bar.Children.Add(Caption.Button(w, Caption.Do.Close, new Size(46, 32)).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.VerticalAlignment = VerticalAlignment.Top; }));
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(body); var b = new Border { Background = Mica(true), Child = d, UseLayoutRounding = true }; w.Activated += (_, _) => b.Background = Mica(true); w.Deactivated += (_, _) => b.Background = Mica(Demo.On); return b;
    }
    public override FrameworkElement PanelFrame(UIElement body) => Lift(new Box(Part.Panel, body) { Padding = new Thickness(0), Margin = new Thickness(12, 8, 12, 16), UseLayoutRounding = true }, Part.Panel);
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); var head = new Live(() => Ui.Row(Ui.V(0, W(Vitals.Computer, 14, true), W(Needs.Count > 0 ? $"{Vitals.Word}. {Needs.Sentence}" : $"{Vitals.Word}, and doing well", 12, false, Dim)), W($"{Vitals.Bpm:0} bpm", 20, true).Also(t => t.VerticalAlignment = VerticalAlignment.Center))) { Margin = new Thickness(16, 14, 16, 0) }; p.Pulse.Height = 46; p.Pulse.Margin = new Thickness(1, 4, 1, 4); p.Body.Margin = new Thickness(16, 8, 16, 12);
        var tabs = p.Tabs(); tabs.Margin = new Thickness(16, 4, 16, 0); void Go(Action a) { p.Close(); a(); } var foot = Ui.Row(Btn("Open Triage", () => Go(TriageApplication.Current.ShowMain), subtle: true), Ui.H(4, Btn("Free Up Space", () => Go(() => TriageApplication.Current.Go("clean")), subtle: true), Square("sleep", () => Go(Platform.SleepPC), "Sleep. Your PC rests until you're back"), Square("settings", () => Go(() => TriageApplication.Current.Go("settings")), "Settings"))); foot.Margin = new Thickness(7, 6, 11, 6);
        var end = new Border { Background = K("solidBase"), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, One, 0, 0), CornerRadius = new CornerRadius(0, 0, 7, 7), Margin = new Thickness(One, 0, One, One), Child = foot }; var f = PanelFrame(new StackPanel { Children = { head, p.Pulse, tabs, p.Body, end } }); f.Width = 344 * Math.Min(1.25, Big); return f;
    }

    public override string MenuShadow => "False";
    static string N(double v) => v.ToString("0.##", CultureInfo.InvariantCulture);
    static string N(Thickness t) => $"{N(t.Left)},{N(t.Top)},{N(t.Right)},{N(t.Bottom)}";
    static string H(Color c) => $"#{c.A:X2}{c.R:X2}{c.G:X2}{c.B:X2}";
    public override string MoreStyles
    {
        get
        {
            var size = N(14 * Look.TextScale); var drop = $"<t:Box Part='Menu'><t:Box.Effect><DropShadowEffect Color='#000000' Opacity='{(T.Dark ? "0.4" : "0.2")}' BlurRadius='16' ShadowDepth='5' Direction='270'/></t:Box.Effect></t:Box>";
            return $@"
<Style TargetType='ContextMenu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='HasDropShadow' Value='False'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='Foreground' Value='{H(T.Ink)}'/><Setter Property='Grid.IsSharedSizeScope' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ContextMenu'><Grid Margin='12,4,12,16' UseLayoutRounding='True'>{drop}<ScrollViewer VerticalScrollBarVisibility='Auto' CanContentScroll='False' Margin='4'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></Grid></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='{{x:Static MenuItem.SeparatorStyleKey}}' TargetType='Separator'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Separator'><Border Height='1' Background='{H(T.Line)}' Margin='-4,4,-4,4' SnapsToDevicePixels='True'/></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ComboBox'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='Foreground' Value='{H(T.Ink)}'/><Setter Property='MinHeight' Value='{N(HeightOf(Part.Field))}'/><Setter Property='VerticalAlignment' Value='Center'/>
<Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBox'><Grid><t:Box x:Name='face' Part='Other'/><ToggleButton x:Name='press' Focusable='False' ClickMode='Press' IsChecked='{{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={{RelativeSource TemplatedParent}}}}'><ToggleButton.Template><ControlTemplate TargetType='ToggleButton'><Border Background='Transparent'/></ControlTemplate></ToggleButton.Template></ToggleButton>
<ContentPresenter x:Name='words' IsHitTestVisible='False' Content='{{TemplateBinding SelectionBoxItem}}' ContentTemplate='{{TemplateBinding SelectionBoxItemTemplate}}' Margin='11,0,32,1' VerticalAlignment='Center'/><TextBox x:Name='PART_EditableTextBox' BorderThickness='0' Visibility='Collapsed' Margin='0,0,26,0' Background='Transparent'/><t:Sign Symbol='down' Size='12' HorizontalAlignment='Right' Margin='0,0,10,0' IsHitTestVisible='False'/>
<Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='Bottom' HorizontalOffset='-12' IsOpen='{{TemplateBinding IsDropDownOpen}}' Focusable='False'><Grid Margin='12,4,12,16' UseLayoutRounding='True' MinWidth='{{Binding ActualWidth, RelativeSource={{RelativeSource TemplatedParent}}}}'>{drop}<ScrollViewer MaxHeight='{{TemplateBinding MaxDropDownHeight}}' Margin='4' CanContentScroll='False' VerticalScrollBarVisibility='Auto'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Contained'/></ScrollViewer></Grid></Popup></Grid>
<ControlTemplate.Triggers><Trigger Property='IsEditable' Value='True'><Setter TargetName='PART_EditableTextBox' Property='Visibility' Value='Visible'/><Setter TargetName='words' Property='Visibility' Value='Collapsed'/></Trigger><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/></Trigger><Trigger Property='IsKeyboardFocusWithin' Value='True'><Setter TargetName='face' Property='Lit' Value='True'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter TargetName='face' Property='Off' Value='True'/><Setter Property='Foreground' Value='{H(T.Faint)}'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>";
        }
    }
}
