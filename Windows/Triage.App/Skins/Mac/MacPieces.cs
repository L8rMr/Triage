using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class MacSkin
{
    static Pat Line1(double above = 0, double below = 0) => new("black") { Height = 1, Margin = new Thickness(0, above, 0, below) };
    static Pat DotLine(double above = 0, double below = 0) => new("dots") { Height = 1, Margin = new Thickness(0, above, 0, below) };
    static StackPanel Stack(params UIElement?[] kids) { var s = new StackPanel(); foreach (var k in kids) if (k != null) s.Children.Add(k); return s; }
    static StackPanel Side(double gap, params UIElement?[] kids) => Ui.H(gap, kids.OfType<UIElement>().ToArray()).Also(h => h.HorizontalAlignment = HorizontalAlignment.Left);
    /// Words at the left, words at the right.
    static DockPanel Ends(FrameworkElement left, FrameworkElement? right) { var d = new DockPanel(); if (right != null) { right.VerticalAlignment = VerticalAlignment.Center; right.Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(right, Dock.Right); d.Children.Add(right); } left.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(left); return d; }
    static T At<T>(T e, double l, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }

    // MARK: Pressed things

    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small)
    {
        var words = Ui.Lbl(text, 13, FontWeights.Bold); UIElement inside = icon != null ? Ui.H(6, Icon(icon, 12, null), words) : words;
        var b = new Press(main ? Part.Main : Part.Other, inside, act) { Height = 20, MinWidth = 59, Tag = text, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
        b.Changed += s => words.FontWeight = s.Off ? FontWeights.Normal : FontWeights.Bold;
        return b;
    }
    /// There were no links: it's a button.
    public override FrameworkElement Link(string text, Action act) => Button(text, act, false, null, true);
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) =>
        new Press(Part.Icon, Icon(icon, 14, null), act, tip ?? icon) { Width = 26, Height = 20, On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    static StackPanel Joined(params FrameworkElement[] parts) { var p = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; foreach (var e in parts) { e.Margin = new Thickness(p.Children.Count == 0 ? 0 : -1, 0, 0, 0); p.Children.Add(e); } return p; }

    /// Up to three are round buttons, more are a pop-up menu, and across a panel they're joined.
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        if (wide)
        {
            var g = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1 };
            foreach (var (v, label) in items) { var val = v; g.Children.Add(new Press(Part.Choice, Ui.Lbl(label, 13, FontWeights.Bold), () => pick(val), label) { On = Equals(v, current), Height = 20, Padding = new Thickness(2, 0, 2, 0), Margin = new Thickness(g.Children.Count == 0 ? 0 : -1, 0, 0, 0), Cursor = Cursors.Arrow }); }
            return g;
        }
        if (items.Count > 3) return Ui.Combo(items, current, pick).Also(c => c.VerticalAlignment = VerticalAlignment.Center);
        var p = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var (v, label) in items)
        {
            var val = v; var dot = new Box { Part = Part.Radio, On = Equals(v, current), Width = 12, Height = 12, VerticalAlignment = VerticalAlignment.Center }; var words = Ui.Lbl(label, 13, FontWeights.Bold);
            var b = new Press(Part.Link, Ui.H(7, dot, words), () => pick(val), label) { Height = 20, Margin = new Thickness(p.Children.Count == 0 ? 0 : 16, 0, 0, 0), Kind = System.Windows.Automation.Peers.AutomationControlType.RadioButton, Cursor = Cursors.Arrow };
            b.Changed += s => { dot.Down = s.Down; dot.Off = s.Off; words.FontWeight = s.Off ? FontWeights.Normal : FontWeights.Bold; }; p.Children.Add(b);
        }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); p.Loaded += (_, _) => p.Opacity = 1;      // never see-through: a dotted ring says it's not available
        return p;
    }
    public override FrameworkElement Tick(bool on, bool partial, double size, Action? act, string? name) => act == null
        ? new Box { Part = Part.Tick, On = on, Partial = partial, Width = 12, Height = 12, VerticalAlignment = VerticalAlignment.Center }
        : new Press(Part.Tick, null, act, name) { On = on, Partial = partial, Width = 12, Height = 20, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
    /// On or off is a check box.
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name)
    {
        Press p = null!; p = new Press(Part.Switch, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = 12, Height = 20, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow };
        return p;
    }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Bold(text);
    public override FrameworkElement Label(string text) => Small(text, true);
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, new TextBlock { Text = n > 9 ? "9+" : n.ToString(), FontFamily = ward9, FontSize = 12, FontWeight = FontWeights.Bold, Foreground = Brushes.White, LineHeight = 12, LineStackingStrategy = LineStackingStrategy.BlockLineHeight }) { Height = 12, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, IsHitTestVisible = false };
    static TextBlock Huge(string text) => new() { Text = text, FontFamily = ward48, FontSize = 64, FontWeight = FontWeights.Bold, LineHeight = 56, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, Foreground = Brushes.Black, HorizontalAlignment = HorizontalAlignment.Left };
    static TextBlock Large(string text, bool wrap = false) => Ui.T(text, 28, FontWeights.Bold, wrap: wrap);
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => new StackPanel { Orientation = Orientation.Horizontal, Children = { Huge(value), At(Bold(unit), 8, 36, 12), At(Large(word), 0, 20) } };

    // MARK: A page is a window. Its head: what it's for, in a sentence; its foot: a count and one action

    public override double PageWidth => 960;
    static string IconFor(string name) => (Nav.All.Append(Nav.Heart).Append(Nav.Settings).FirstOrDefault(i => i.Title == name)?.Icon ?? Tools.All.FirstOrDefault(t => t.Title == name)?.Symbol) is { } s ? s : name == "Search" ? "search" : "document";
    public override FrameworkElement PageHead(PageSpec p)
    {
        var d = new DockPanel { Margin = new Thickness(18, 13, 16, 12), MinHeight = 32 };
        var i = Icon(IconFor(p.Name), 28, null); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        var words = Stack(Ui.T(p.Sentence ?? p.Name, 13, FontWeights.Bold, wrap: true), p.Note != null ? Ui.T(p.Note, 13, wrap: true) : null); words.VerticalAlignment = VerticalAlignment.Center;
        AutomationProperties.SetHeadingLevel(words, AutomationHeadingLevel.Level2);
        if (p.Actions is FrameworkElement a) { a.VerticalAlignment = VerticalAlignment.Center; a.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); }
        d.Children.Add(words);
        return d;
    }
    public override UIElement Page(PageSpec p)
    {
        var top = p.Name == "Settings" ? null : Stack(PageHead(p), Line1());
        UIElement inside; var foot = p.Foot != null ? Stack(Line1(), p.Foot) : null;
        if (p.Fill)
        {
            var d = new DockPanel(); if (top != null) { DockPanel.SetDock(top, Dock.Top); d.Children.Add(top); }
            foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); if (p.Name != "Settings" && b is FrameworkElement f) f.Margin = new Thickness(12, 12, 12, 12); d.Children.Add(b); }
            inside = d;
        }
        else
        {
            var col = new StackPanel { Margin = new Thickness(18, 12, 16, 18) }; foreach (var b in p.Body) col.Children.Add(b);
            if (col.Children.Count > 0 && col.Children[0] is FrameworkElement first && first.Margin.Top > 8) first.Margin = new Thickness(first.Margin.Left, 2, first.Margin.Right, first.Margin.Bottom);
            inside = Stack(top, col);
        }
        return new Posts(p.Name, new MacWin(p.Name, inside, scroll: !p.Fill) { Foot = foot });
    }
    /// A page that isn't made of the usual parts (a phone's files, a PDF) still gets a window.
    public override UIElement Around(PageBase page, UIElement layout) => layout is Posts or Live { Content: Posts } ? layout : new Posts(Nav.TitleOf(page.Shell.Route), new MacWin(Nav.TitleOf(page.Shell.Route), layout));

    public override FrameworkElement Foot(string title, string note, UIElement? button) => At(Ends(Stack(Bold(title), note.Length > 0 ? At(Ui.T(note, 13, wrap: true), 0, 3) : null), button as FrameworkElement), 18, 9, 16, 9);

    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = Stack(title.Length > 0 ? Heading(title) : null, note != null ? At(Ui.T(note, 11, wrap: true), 0, title.Length > 0 ? 3 : 0) : null, title.Length > 0 || note != null ? new Border { Height = 7 } : null);
        foreach (var k in kids) if (k != null) v.Children.Add(k);
        v.Margin = new Thickness(0, 18 * Look.Density, 0, 0); return v;
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel(); var setting = false;
        foreach (var r in rows) if (r != null) { if (v.Children.Count > 0) v.Children.Add(DotLine()); else if (!(setting = r.Uid == "setting")) v.Children.Add(Line1()); v.Children.Add(r); }
        if (v.Children.Count > 0) v.Children.Add(setting ? DotLine() : Line1());
        return v;
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Stack(Ui.T(title, 13, wrap: true), !string.IsNullOrEmpty(hint) ? At(Ui.T(hint, 11, wrap: true), 0, 2) : null);
        var d = Ends(words, control as FrameworkElement); d.MinHeight = 32 * Look.Density; d.Margin = new Thickness(0, 4 * Look.Density, 2, 4 * Look.Density); d.Uid = "setting"; return d;
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Stack(Bold(title), !string.IsNullOrEmpty(sub) ? At(Ui.T(sub, 11, wrap: true), 0, 2) : null); words.VerticalAlignment = VerticalAlignment.Center;
        if (words.Children.Count > 0) ((TextBlock)words.Children[0]).ClearValue(TextBlock.ForegroundProperty); if (words.Children.Count > 1) ((TextBlock)words.Children[1]).ClearValue(TextBlock.ForegroundProperty);
        var d = new DockPanel { MinHeight = 28 * Look.Density, Margin = new Thickness(0, 6 * Look.Density, 0, 6 * Look.Density) };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 12, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); }
        if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words);
        return click == null ? d : new Press(Part.Line, d, click, title) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement Fact(string name, string value)
    {
        var g = new Grid { Margin = new Thickness(0, 2, 0, 2) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MaxWidth = 170 }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1.9, GridUnitType.Star) });
        g.Children.Add(At(Ui.T(name + ":", 13, FontWeights.Bold, wrap: true), 0, 1, 8)); var v = Ui.T(value, 13, wrap: true); Grid.SetColumn(v, 1); g.Children.Add(v); return g;
    }

    // MARK: Readings

    static string IconOf(string id) => id switch { "cpu" or "gpu" => "processor", "mem" => "memory", "hot" or "temp" => "sensors", "disk" => "storage", "battery" => "battery", "net" => "network", "wear" => "drives", _ => "hardware" };
    static string Short(Reading r) => r.Id switch { "disk" => r.Value + " free", "net" => r.Value, "mem" => $"{r.Value.Replace(" GB", "")} of {Fmt.Ram(Vitals.Snap.MemTotal)}", _ => r.Of.Length > 0 && r.Id is not ("cpu" or "battery" or "hot") ? $"{r.Value} {r.Of}" : r.Value };
    /// A reading, two lines tall: its icon, who's behind it, the bar, and the number.
    static Grid ReadingRow(Reading r)
    {
        var g = new Grid { Height = 46 * Look.Density, Margin = new Thickness(18, 0, 16, 0) };
        foreach (var w in new[] { new GridLength(46), new GridLength(214), new GridLength(1, GridUnitType.Star), new GridLength(118) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(new KitIcon(IconOf(r.Id), 32) { HorizontalAlignment = HorizontalAlignment.Left }, 0); var a = Bold(r.Name); var b = Ui.T(r.Who.Length > 0 ? r.Who.TrimEnd('.') + "." : "", 13); var v = Bold(Short(r)); foreach (var t in new[] { a, b, v }) t.ClearValue(TextBlock.ForegroundProperty);
        Put(Stack(a, At(b, 0, 2)), 1); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn }, 2); v.HorizontalAlignment = HorizontalAlignment.Right; Put(v, 3);
        g.SizeChanged += (_, e) => { var room = e.NewSize.Width - 46 - 118; g.ColumnDefinitions[1].Width = new GridLength(Math.Clamp(Math.Floor(room * 0.44), 90, 290)); };
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; return g;
    }
    public override FrameworkElement Line(Reading r)
    {
        var g = ReadingRow(r); g.Margin = new Thickness(0, 0, 2, 0); var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}";
        return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = 23 }; foreach (var w in new[] { new GridLength(73), new GridLength(1, GridUnitType.Star), new GridLength(100) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Ui.T(r.Name, 13), 0); Put(new Meter { Height = 12, Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn }, 1); Put(Ui.T(value, 13).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }

    // MARK: Pictures with a name under them

    /// A 32-dot icon with its name under it, in the small size: the desktop, and Settings. An alias has its name in italics.
    public static Press Picture(string icon, string title, Action act, bool alias = false)
    {
        var words = new TextBlock { Text = title, FontFamily = ward9, FontSize = 12, FontStyle = alias ? FontStyles.Italic : FontStyles.Normal, LineHeight = 12, LineStackingStrategy = LineStackingStrategy.BlockLineHeight };
        var tag = new Border { Child = words, Background = Brushes.White, Padding = new Thickness(3, 0, alias ? 5 : 3, 0), Height = 12, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 1, 0, 0) };
        var p = new Press(Part.Tile, Stack(new KitIcon(Kit.Name(icon) ?? icon, 32) { HorizontalAlignment = HorizontalAlignment.Center }, tag), act, title) { Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Top, HorizontalContentAlignment = HorizontalAlignment.Center };
        p.Changed += s => tag.Background = s.On || s.Down ? Brushes.Black : Brushes.White; return p;
    }
    /// A tool: its icon, name, and what it's for.
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var words = Ui.Lbl(title, 13); words.HorizontalAlignment = HorizontalAlignment.Center; words.TextAlignment = TextAlignment.Center; var tag = new Border { Child = words, Background = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, Padding = new Thickness(3, 0, 3, 0), Margin = new Thickness(0, 4, 0, 0) };
        var p = new Press(Part.Tile, Stack(Icon(icon, 28, null), tag, At(Ui.T(note, 11, wrap: true), 4, 3, 4).Also(t => { t.TextAlignment = TextAlignment.Center; t.HorizontalAlignment = HorizontalAlignment.Center; t.LineHeight = 13; })), open, $"{title}. {note}") { Cursor = Cursors.Arrow, VerticalContentAlignment = VerticalAlignment.Top };
        p.Changed += s => tag.Background = s.On || s.Down ? Brushes.Black : Brushes.White; return p;
    }
    public override FrameworkElement Act(HomeAction a, bool narrow) { Press p = null!; p = (Press)Button(a.Title, () => a.Act(p), false, null, false); p.ToolTip = a.Caption; return p; }

    // MARK: Saying things

    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Stack(Icon(icon, 28, null), At(Bold(title), 0, 10), At(Ui.T(text, 13, wrap: true), 0, 5), button); foreach (FrameworkElement e in v.Children) { e.HorizontalAlignment = HorizontalAlignment.Center; if (e is TextBlock t) t.TextAlignment = TextAlignment.Center; e.MaxWidth = 460; }
        if (button is FrameworkElement b) b.Margin = new Thickness(0, 14, 0, 0); v.Margin = new Thickness(18, 40, 18, 30); return v;
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var d = Ends(Side(12, new KitIcon("warning", 32), Stack(Ui.T(what, 13, FontWeights.Bold, wrap: true), then.Length > 0 ? At(Ui.T(then, 13, wrap: true), 0, 3) : null)), button as FrameworkElement); d.Margin = new Thickness(18, 12, 16, 12); return d;
    }
    public override FrameworkElement NeedRow(Need n)
    {
        var d = new DockPanel { MinHeight = 58, Margin = new Thickness(18, 0, 16, 0) }; var i = Icon(n.Level >= 2 ? "warning" : n.Icon, 28, null); i.Margin = new Thickness(0, 0, 14, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        var b = Side(13, n.Later != null ? Button("Not Now", n.Later, false, null, false) : null, Button(n.Button is "Review" ? "Review…" : n.Button, n.Act, false, null, false)); b.VerticalAlignment = VerticalAlignment.Center; b.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b);
        d.Children.Add(Stack(Bold(n.Title.TrimEnd('.') + "."), At(Ui.T(n.Detail, 13), 0, 3)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return d;
    }

    // MARK: Settings: icons down the left, the chosen one's controls at the right

    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(108) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1) }); g.ColumnDefinitions.Add(new ColumnDefinition());
        var list = new StackPanel { Margin = new Thickness(0, 12, 0, 8) }; foreach (var i in items) list.Children.Add(Picture(i.Icon, i.Title, () => pick(i.Id)).Also(p => { p.On = i.Id == now; p.Height = 56; }));
        g.Children.Add(new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Focusable = false }); var line = new Pat("black"); Grid.SetColumn(line, 1); g.Children.Add(line);
        var s = new MacScroll { Content = new Border { Child = body, Padding = new Thickness(18, 13, 16, 20) }, SizeBox = true }; Grid.SetColumn(s, 2); g.Children.Add(s); return g;
    }

    // MARK: Tables

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.Frame(cols); g.Height = 19;
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey; var words = Small(c.Title); words.ClearValue(TextBlock.ForegroundProperty);
            FrameworkElement e = new Border { Child = words, BorderBrush = Brushes.Black, BorderThickness = new Thickness(0, 0, 0, on ? 1 : 0), VerticalAlignment = VerticalAlignment.Center };
            if (c.SortKey is { } k) e = new Press(Part.Head, e, () => sort(k), $"Sort by {c.Title}{(on ? ascending ? ", smallest first" : ", biggest first" : "")}") { Height = 19, Cursor = Cursors.Arrow, HorizontalContentAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left, Padding = new Thickness(6, 0, 6, 0) }.Also(p => p.Changed += s => ((Border)p.Content).BorderBrush = s.Down ? Brushes.White : Brushes.Black); else e.Margin = new Thickness(6, 0, 6, 0);
            e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; if (After(cols, i) is > 0 and var x) e.Margin = new Thickness(e.Margin.Left + x, 0, e.Margin.Right, 0); Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return Stack(new Border { Child = g, Padding = new Thickness(4, 0, 4, 0) }, Line1());
    }
    static readonly Col[] files = { new("", 34), new("Name", 0, "name"), new("Size", 84, "size", true), new("Kind", 112, "kind"), new("Last changed", 182, "date") };
    /// With two folders side by side, names get the room.
    static bool twoFolders;
    public override Col[] FileColumns => (twoFolders ? files[..3] : files).Select(c => c with { Width = c.Width / Math.Max(1, Look.TextScale) }).ToArray();      // the letters in a list stay one size, so its columns do too
    /// Words after a column of numbers stand a little away from them.
    static double After(Col[] cols, int i) => i > 0 && cols[i - 1].Right && !cols[i].Right ? 10 : 0;
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var r = base.TableRow(cols, cells, on, alt); for (var i = 0; i < cols.Length && i < cells.Count; i++) if (cells[i] is FrameworkElement e && After(cols, i) is > 0 and var x) e.Margin = new Thickness(e.Margin.Left + x, 0, 6, 0); return r;
    }
    public override string FileDate(DateTime d) => d.Date == Vitals.Now.Date ? $"Today, {d:t}" : d.Date == Vitals.Now.Date.AddDays(-1) ? $"Yesterday, {d:t}" : d.ToString(d.Year == Vitals.Now.Year ? "ddd, MMM d, h:mm tt" : "MMM d, yyyy");
    public override Thickness ListPad => new(0, 4, 0, 8);
    public override Thickness HeadPad => new(0, 0, 15, 0);

    // MARK: Files, when a phone or a PDF needs the usual head

    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        ((FrameworkElement)tools).VerticalAlignment = VerticalAlignment.Center; var d = Ends(Stack(Bold(title), path), (FrameworkElement)tools); d.Margin = new Thickness(0, 0, 0, 8); return Stack(d, Line1(0, 6));
    }
    public override FrameworkElement Views(string now, Action<string> pick) => Joined(ViewButton("list", "as List", now == "list", () => pick("list")), ViewButton("grid", "as Icons", now == "icons", () => pick("icons")));
    static FrameworkElement ViewButton(string icon, string name, bool on, Action act) => new Press(Part.Choice, new KitIcon(icon, 16), act, name) { On = on, Width = 26, Height = 20, Padding = new Thickness(0), ToolTip = name, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center };

    // MARK: Questions

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var words = Stack(Ui.T(q.Title, 13, FontWeights.Bold, wrap: true)); var plain = q.Body == null;
        if (q.Rows.Count > 0) words.Children.Add(new Border { Height = 8 });
        foreach (var r in q.Rows) { words.Children.Add(Ends(Ui.T(r.Name, 13, wrap: true), r.Amount.Length > 0 ? Ui.T(r.Amount, 13) : null).Also(e => e.Margin = new Thickness(0, 1, 0, 1))); if (r.Detail.Length > 0 && !plain) words.Children.Add(At(Ui.T(r.Detail, 11, wrap: true), 0, 0, 0, 4)); }
        if (q.Body != null) words.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) });
        if (q.Text.Length > 0) words.Children.Add(At(Ui.T(q.Text, 13, wrap: true), 0, 10));
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(51) }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.RowDefinitions.Add(new RowDefinition()); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        g.Children.Add(new KitIcon(q.Danger ? "warning" : q.Icon is "ai" or "trash" or "space" or "lock" or "phone" ? q.Icon : q.Icon == "warning" ? "warning" : "info", 32) { VerticalAlignment = VerticalAlignment.Top, HorizontalAlignment = HorizontalAlignment.Left });
        var s = new ScrollViewer { Content = words, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }; Grid.SetColumn(s, 1); g.Children.Add(s);
        var b = DialogButtons(q, done); b.Margin = new Thickness(0, 23, -4, -4); Grid.SetRow(b, 1); Grid.SetColumnSpan(b, 2); g.Children.Add(b);
        var box = new Box(Part.Dialog, g) { Width = Math.Max(424, q.Width - 4), HorizontalAlignment = HorizontalAlignment.Center }; RenderOptions.SetBitmapScalingMode(box, BitmapScalingMode.NearestNeighbor); RenderOptions.SetEdgeMode(box, EdgeMode.Aliased);
        // a fifth of the desktop above it, and the windows behind it go quiet
        var at = new Grid { Margin = new Thickness(12, 24, 12, 12) }; foreach (var h in new[] { new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(2.4, GridUnitType.Star) }) at.RowDefinitions.Add(new RowDefinition { Height = h }); Grid.SetRow(box, 1); at.Children.Add(box);
        Posts? dim = null; void Dim(bool on) { if (on) dim = TriageApplication.Current?.Main?.View is MacShell v ? Ui.Find<Posts>(v.Host) : null; dim?.Dim(on); }
        box.Loaded += (_, _) => { box.MaxHeight = Math.Max(200, at.ActualHeight); Dim(true); }; box.Unloaded += (_, _) => Dim(false);
        return at;
    }
    /// The action at the lower right with Cancel at its left. Return presses the ringed one; nothing's ringed when there's no way back.
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done)
    {
        var h = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        foreach (var b in q.Buttons)
        {
            var id = b.id; var press = Button(b.label, () => done(id), false, null, false); if (b.main) press.Name = "MainButton";
            FrameworkElement e = b.main && !q.Danger && q.Icon != "ai" ? new Ringed { Child = press } : new Border { Child = press, Padding = new Thickness(0, 4, 0, 4) };
            e.Margin = new Thickness(h.Children.Count == 0 ? 0 : 9, 0, e is Ringed ? 0 : 4, 0); h.Children.Add(e);
        }
        return h;
    }
    sealed class Ringed : Border { public Ringed() { Padding = new Thickness(4); SnapsToDevicePixels = true; } protected override void OnRender(DrawingContext dc) => Ink.Ring(dc, new Rect(RenderSize)); }

    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var b = new Box(Part.Toast, Side(18, Ui.T(text, 13), action != null ? Button(action, act, false, null, false) : Button("OK", close, false, null, false))) { Height = 45, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16) }; return b;
    }

    // MARK: Windows of their own

    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var m = new MacWin(title, body) { Close = w.Close, Margin = new Thickness(0, 0, 1, 1) }; var drag = new Border { Background = Brushes.Transparent, Height = 19, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(26, 0, 0, 0) }; Caption.Drag(drag, w);
        var g = new Grid { Children = { m, drag } }; RenderOptions.SetBitmapScalingMode(g, BitmapScalingMode.NearestNeighbor); RenderOptions.SetEdgeMode(g, EdgeMode.Aliased); return g;
    }
    public override FrameworkElement PanelFrame(UIElement body)
    {
        var b = new Border { Child = new Box(Part.Menu, body) { Padding = new Thickness(1, 1, 2, 2) }, Margin = new Thickness(6) }; RenderOptions.SetBitmapScalingMode(b, BitmapScalingMode.NearestNeighbor); RenderOptions.SetEdgeMode(b, EdgeMode.Aliased); return b;
    }

    /// The Vitals window, from the tray.
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); p.Pulse.Height = 80; p.Pulse.Margin = new Thickness(0); p.Body.Margin = new Thickness(0);
        var word = new Live(() => Ends(Bold(Vitals.Word), Bold($"{Vitals.Bpm:0} bpm")));
        var foot = Side(13, Button("Open Triage", () => { p.Close(); TriageApplication.Current.ShowMain(); }, false, null, false), Button("Free Up Space…", () => { p.Close(); TriageApplication.Current.Go("clean"); }, false, null, false));
        var extra = Slot("tray", null) as FrameworkElement;
        var body = Stack(At(Paper(p.Pulse, 80), 9, 9, 9), At(word, 14, 11, 14, 6), At(p.Body as FrameworkElement ?? new Border(), 14, 0, 14), extra != null ? At(extra, 14, 8, 14) : null, DotLine(10, 10), At(p.Tabs(), 14, 0, 14), Line1(12), At(foot, 14, 12, 14, 13));
        var m = new MacWin("Vitals", body, palette: true) { Width = 312, Close = p.Close }; var g = new Border { Child = m, Margin = new Thickness(6) }; RenderOptions.SetBitmapScalingMode(g, BitmapScalingMode.NearestNeighbor); RenderOptions.SetEdgeMode(g, EdgeMode.Aliased); return g;
    }
    /// The pulse in its one-dot frame. The frame lies over the paper's first row, so the first ruled line is a whole square in.
    static Grid Paper(PulseLine line, double height) { line.Height = height; return new Grid { Height = height, Children = { line, new Border { BorderBrush = Brushes.Black, BorderThickness = new Thickness(1), SnapsToDevicePixels = true, IsHitTestVisible = false } } }; }
}
