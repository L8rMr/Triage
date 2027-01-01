using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class XpSkin
{
    // MARK: Pressed things

    internal Press Btn(string text, Action act, bool main = false, string? icon = null, double min = 75)
    {
        UIElement words = Ui.Lbl(text); if (icon != null) words = Ui.H(5, Icon(icon, 16, null), words); var part = main ? Part.Main : Part.Other;
        return new Press(part, words, act, text) { Height = HeightOf(part), MinWidth = min, Tag = text, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, icon, small ? 56 : 75);
    /// A blue link that's underlined when it's pointed at.
    internal Press Go(string text, Action act, Brush? ink = null, bool bold = false, double size = 11)
    {
        var t = T(text, size, bold, ink ?? Xp.Link); var p = new Press(Part.Link, t, act, text) { HorizontalContentAlignment = HorizontalAlignment.Left, HorizontalAlignment = HorizontalAlignment.Left, Padding = default };
        p.Changed += s => t.TextDecorations = s.Hover || s.Focus ? TextDecorations.Underline : null; return p;
    }
    public override FrameworkElement Link(string text, Action act) => Go(text, act).Also(p => { p.Padding = new Thickness(2, 0, 2, 0); p.Height = HeightOf(Part.Link); p.VerticalAlignment = VerticalAlignment.Center; });
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        var e = Icon(icon, size, null, on); if (e is KitIcon) e = new IconXp(icon); var p = new Press(Part.Icon, e, act, tip ?? icon) { Width = 24 + Grow, Height = HeightOf(Part.Icon), On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow }; if (e is IconXp x) p.Changed += s => x.Off = s.Off; return p;
    }
    /// A toolbar's button: picture, words, and an arrow when it opens a menu.
    internal Press Tool(string icon, string words, Action act, string tip, double size = 24, bool on = false, bool arrow = false)
    {
        var i = new IconXp(icon, size); var h = Ui.H(5, i); if (words.Length > 0) h.Children.Add(Ui.Lbl(words)); if (arrow) h.Children.Add(new MarkXp("down") { Width = 8, Height = 8 });
        var p = new Press(Part.Icon, h, act, words.Length > 0 ? words : tip) { Height = (size > 16 ? 32 : 22) + Grow, Padding = new Thickness(size > 16 ? 5 : 4, 0, words.Length > 0 || arrow ? 7 : 4, 0), ToolTip = tip, On = on, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center }; p.Changed += s => i.Off = s.Off; return p;
    }

    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        if (wide) return TabsXp(items.Select(i => (i.label, Equals(i.value, current), (Action)(() => pick(i.value)))).ToList()); if (items.Count > 3) return Ui.Combo(items, current, pick, 130);
        var p = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var (v, label) in items) { var val = v; var h = Ui.H(6, Radio(Equals(v, current), () => pick(val), label), T(label).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); h.Background = Brushes.Transparent; h.Margin = new Thickness(p.Children.Count > 0 ? 14 : 0, 0, 0, 0); h.MouseLeftButtonUp += (_, _) => pick(val); p.Children.Add(h); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return p;
    }
    internal FrameworkElement TabsXp(List<(string label, bool on, Action pick)> items)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(1, 0, 0, -1), Height = 23 + Grow };
        foreach (var (label, on, pick) in items) { var t = new Press(Part.Choice, Ui.Lbl(label), pick, label) { On = on, Kind = AutomationControlType.TabItem, Cursor = Cursors.Arrow, Height = (on ? 23 : 20) + Grow, Margin = on ? new Thickness(-2, 0, -1, 0) : new Thickness(-1, 2, 0, 1), VerticalAlignment = VerticalAlignment.Top, Padding = new Thickness(on ? 10 : 9, on ? 1 : 0, on ? 10 : 9, 0) }; Panel.SetZIndex(t, on ? 1 : 0); p.Children.Add(t); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return p;
    }
    internal FrameworkElement Sheet(FrameworkElement tabs, UIElement page, Thickness pad) { var d = new DockPanel(); Panel.SetZIndex(tabs, 1); DockPanel.SetDock(tabs, Dock.Top); d.Children.Add(tabs); d.Children.Add(new Border { BorderBrush = Xp.TabEdge, BorderThickness = new Thickness(1), Background = B(Xp.C(0xFCFCFE)), Child = page, Padding = pad, SnapsToDevicePixels = true }); return d; }
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) { Press p = null!; p = new Press(Part.Tick, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = 13, Height = 13, VerticalAlignment = VerticalAlignment.Center, Cursor = Cursors.Arrow, Kind = AutomationControlType.CheckBox, Uid = "switch" }; return p; }

    // MARK: Words with a job

    /// A group's name with a blue line that fades away under it.
    internal FrameworkElement GroupHead(string text, double above = 12, double below = 8) { var g = new Grid { Margin = new Thickness(0, above, 0, below) }; g.Children.Add(T(text, 12, true).Also(t => t.Margin = new Thickness(0, 0, 0, 5))); g.Children.Add(new Border { Height = One, Background = Xp.UnderHead, VerticalAlignment = VerticalAlignment.Bottom }); AutomationProperties.SetHeadingLevel(g, AutomationHeadingLevel.Level2); return g; }
    public override FrameworkElement Heading(string text) => T(text, 12, true);
    public override FrameworkElement Label(string text) => T(text, 11, false, Xp.Ink2);
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Rich($"**{value}** {unit}, {word}", 12);

    // MARK: Pages

    public override double PageWidth => double.PositiveInfinity;
    internal FrameworkElement TitleXp(string name, string title, string under, FrameworkElement? right = null)
    {
        var v = new StackPanel(); if (name.Length > 0) v.Children.Add(T(name, 12, true, Xp.Process)); var h = Text(title, 28, FontWeights.Normal, Xp.Title, false, true); AutomationProperties.SetHeadingLevel(h, AutomationHeadingLevel.Level1); v.Children.Add(h);
        if (under.Length > 0) v.Children.Add(T(under, 12, wrap: true).Also(t => { t.MaxWidth = 760; t.LineHeight = 18 * Big; })); if (right == null) return v; var d = new DockPanel(); DockPanel.SetDock(right, Dock.Right); right.Margin = new Thickness(16, 0, 0, 4); right.VerticalAlignment = VerticalAlignment.Bottom; d.Children.Add(right); d.Children.Add(v); return d;
    }
    public override FrameworkElement PageHead(PageSpec p) => TitleXp(p.Sentence != null ? p.Name : "", p.Sentence ?? p.Name, p.Note ?? "", p.Actions as FrameworkElement);
    internal static Border White(UIElement e) => new() { Background = Ground.Any ? null : Brushes.White, Child = e };      // the shell has yours behind it
    public override UIElement Page(PageSpec p)
    {
        var head = PageHead(p); var d = new DockPanel(); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
        if (p.Fill) { head.Margin = new Thickness(20, 14, 20, 10); if (p.Name != "Settings") { DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); } var inside = new DockPanel { Margin = p.Name == "Settings" ? default : new Thickness(20, 0, 20, 14) }; foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); inside.Children.Add(b); } d.Children.Add(inside); return White(d); }
        var col = new StackPanel { Margin = new Thickness(20, 14, 20, 20) }; head.Margin = new Thickness(0, 0, 0, 10); col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); d.Children.Add(Ui.Scroller(col)); return White(d);
    }
    /// The strip at the foot of a page: what's ticked at the left, the button that does it at the right.
    public override FrameworkElement Foot(string title, string note, UIElement? button)
    {
        var row = Ui.Row(Rich($"**{title}{(title.EndsWith('.') ? "" : ".")}** {note}", 12, wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center), button); row.Margin = new Thickness(14, 0, 14, 0);
        return new Border { MinHeight = 46 + Grow, Background = Xp.Face, BorderBrush = Xp.FaceLine, BorderThickness = new Thickness(0, 1, 0, 0), Child = new Border { BorderBrush = Brushes.White, BorderThickness = new Thickness(0, 1, 0, 0), Child = row }, SnapsToDevicePixels = true };
    }
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids) { var v = new StackPanel(); if (title.Length > 0) v.Children.Add(GroupHead(title)); if (note != null) v.Children.Add(T(note, 11, false, Xp.Ink2, true).Also(t => { t.Margin = new Thickness(0, 0, 0, 6); t.MaxWidth = 760; t.HorizontalAlignment = HorizontalAlignment.Left; })); foreach (var k in kids) if (k != null) v.Children.Add(k); return v; }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows) { var v = new StackPanel(); Grid.SetIsSharedSizeScope(v, true); foreach (var r in rows) if (r != null) v.Children.Add(r.Uid == "setting" ? r : new Border { Child = r, BorderBrush = Xp.RowLine, BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true }); return v; }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(0, T(title, 11, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(T(hint, 11, false, Xp.Ink2, true).Also(t => t.MaxWidth = 640)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { Uid = "setting", Background = Brushes.Transparent, Margin = new Thickness(0, 4 * Look.Density, 0, 4 * Look.Density) };
        if (control is Press { Uid: "switch" } check) { check.VerticalAlignment = VerticalAlignment.Top; check.Margin = new Thickness(0, 1 + Math.Floor(Grow / 2), 7, 0); DockPanel.SetDock(check, Dock.Left); d.Children.Add(check); d.Children.Add(words); words.Background = Brushes.Transparent; words.MouseLeftButtonUp += (_, _) => { if (check.IsEnabled) check.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, check)); }; return d; }
        if (control is FrameworkElement c) { c.Margin = new Thickness(18, 0, 0, 0); if (c.VerticalAlignment == VerticalAlignment.Stretch) c.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(c, Dock.Right); d.Children.Add(c); } d.MinHeight = 23 + Grow; d.Children.Add(words); return d;
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, T(title, 12, true)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(T(sub, 11, false, tone == "warn" ? B(base.T.Warn) : Xp.Ink2, true)); words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { MinHeight = 38 * Look.Density + Grow, Margin = new Thickness(4, 3, 4, 3), Background = Brushes.Transparent };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(2, 0, 10, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title) { Cursor = Cursors.Arrow };
    }
    public override FrameworkElement Fact(string name, string value) { var g = new Grid { Margin = new Thickness(0, 1, 0, 3) }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MaxWidth = 170 * Big }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star) }); g.Children.Add(T(name + ":", 11, false, Xp.Ink2)); var v = T(value, 11, wrap: true); v.ToolTip = value; Grid.SetColumn(v, 1); g.Children.Add(v); return g; }

    internal static string IconOf(string reading) => reading switch { "cpu" => "processor", "mem" => "memory", "hot" => "sensors", "disk" => "storage", "gpu" => "computer", "net" => "network", _ => Kit.Name(reading) ?? "info" };
    public override FrameworkElement Line(Reading r)
    {
        var g = new Grid { MinHeight = 40 + Grow, Background = Brushes.Transparent }; foreach (var w in new[] { new GridLength(50), new GridLength(100 * Big), new GridLength(1, GridUnitType.Star), new GridLength(r.Open == null ? 0 : 108 * Big) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c, double left = 0) { e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(left, 0, 0, 0); Grid.SetColumn(e, c); g.Children.Add(e); } Put(new IconXp(IconOf(r.Id), 32), 0); Put(T(r.Name, 12, true), 1); var meter = new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Width = 146, HorizontalAlignment = HorizontalAlignment.Left }; var rest = new DockPanel(); DockPanel.SetDock(meter, Dock.Left); rest.Children.Add(meter); rest.Children.Add(Rich($"**{r.Value}{(r.Of.Length > 0 ? " " + r.Of : "")}.** {r.Who}{(r.Who.Length > 0 && !r.Who.EndsWith('.') ? "." : "")}", 12).Also(t => t.Margin = new Thickness(16, 0, 0, 0))); Put(rest, 2); var see = T(r.Id switch { "cpu" or "mem" => "See apps", "hot" => "See temperatures", "disk" => "Free Up Space", "battery" => "See battery", "net" => "See network", "gpu" => "See graphics", _ => "See more" }, 11, false, Xp.Process); if (r.Open != null) Put(see, 3, 8);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}"; return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say) { Cursor = Cursors.Hand }.Also(p => p.Changed += st => see.TextDecorations = st.Hover ? TextDecorations.Underline : null);
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = 25 + Grow }; foreach (var w in new[] { new GridLength(26), new GridLength(70 * Big), new GridLength(66), new GridLength(1, GridUnitType.Star) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(new IconXp(IconOf(r.Id)) { HorizontalAlignment = HorizontalAlignment.Left }, 0); Put(T(r.Name, 11, true), 1); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past }, 2); Put(T(value).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var name = T(title, 12, true, Xp.Link); var d = new DockPanel(); var i = new IconXp(icon, 32) { Margin = new Thickness(0, 0, 9, 0), VerticalAlignment = VerticalAlignment.Top }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Ui.V(0, name, T(note, 11, false, Xp.Ink2, true))); var p = new Press(Part.Tile, d, open, $"{title}. {note}") { VerticalAlignment = VerticalAlignment.Top }; p.Changed += s => name.TextDecorations = s.Hover ? TextDecorations.Underline : null; return p;
    }
    public override FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child) { Padding = new Thickness(Math.Min(pad, 14)) };
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(8, new IconXp(icon, 32) { HorizontalAlignment = HorizontalAlignment.Center }, T(title, 12, true).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center), T(text, 12, wrap: true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; t.MaxWidth = 480; })); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Center; v.Children.Add(b); } return new Border { BorderBrush = Xp.Field, BorderThickness = new Thickness(1), Background = Brushes.White, Padding = new Thickness(20, 22, 20, 22), Child = v, SnapsToDevicePixels = true };
    }
    internal FrameworkElement NoteBar(string icon, string title, string text, params UIElement[] buttons) { var d = new DockPanel(); var i = new IconXp(icon, 32) { Margin = new Thickness(0, 0, 10, 0) }; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (buttons.Length > 0) { var h = Ui.H(10, buttons); h.VerticalAlignment = VerticalAlignment.Center; h.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(h, Dock.Right); d.Children.Add(h); } var v = Ui.V(0, T(title, 12, true, wrap: true)); if (text.Length > 0) v.Children.Add(T(text, 12, wrap: true)); v.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(v); return new Box(Part.Need, d); }
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => NoteBar("warning", what, then, button == null ? Array.Empty<UIElement>() : new[] { button });
    public override FrameworkElement NeedRow(Need n) => NoteBar(n.Id.StartsWith("ask:") ? "ai" : n.Icon, n.Title.TrimEnd('.') + ".", n.Detail, n.Later == null ? new UIElement[] { Btn(n.Button, n.Act, true) } : new UIElement[] { Btn(n.Button, n.Act, true), Btn("Not Now", n.Later) });
    /// Settings: the sections are in the task pane, so the page is just the one that's open.
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var name = items.First(i => i.Id == now).Title; var ask = now switch { "phone" => "What may your phone do?", "alerts" => "When should Triage speak up?", "tray" => "How should Triage open and close?", "files" => "How should Files work?", "ai" => "How should AI helpers ask you?", "privacy" => "What does Triage keep?", "advanced" => "How closely should Triage look?", "plan" => "What do you have?", _ => "How should Triage look?" };
        return Ui.Scroller(new StackPanel { Margin = new Thickness(20, 14, 20, 24), Children = { TitleXp("Settings, " + name, ask, "Changes are saved as you make them."), new Border { Height = 8 }, body } });
    }

    // MARK: Lists

    static Col[] Fit(Col[] cols) { var o = cols.ToArray(); for (var i = 0; i < o.Length && o[i].Title.Length == 0; i++) o[i] = o[i] with { Width = Math.Min(o[i].Width, 24) / Math.Max(1, Big) }; return o; }
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.Frame(Fit(cols)); g.Height = 20 + Grow; var from = 0;
        for (var i = 0; i < cols.Length; i++)
        {
            if (cols[i].Title.Length == 0 && i < cols.Length - 1) continue; var c = cols[i]; var on = c.SortKey != null && c.SortKey == sortKey; var h = Ui.H(6, Ui.Lbl(c.Title)); if (on) h.Children.Add(new MarkXp(ascending ? "up" : "down", B(Xp.C(0x8C8976))) { Width = 9, Height = 9 }); h.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; h.Margin = new Thickness(8, 0, 8, 1); h.VerticalAlignment = VerticalAlignment.Center;
            var hot = new Border { Child = h, Background = Brushes.Transparent, BorderBrush = Brushes.Transparent, BorderThickness = new Thickness(0, 0, 0, 2) }; var cell = new Border { BorderBrush = B(Xp.C(0xC7C5B2)), BorderThickness = new Thickness(0, 0, i == cols.Length - 1 ? 0 : 1, 0), Child = hot, SnapsToDevicePixels = true };
            FrameworkElement e = cell; if (c.SortKey is { } key) { var p = new Press(Part.Head, cell, () => sort(key), $"Sort by {c.Title}") { Cursor = Cursors.Arrow, VerticalContentAlignment = VerticalAlignment.Stretch, On = on }; p.Changed += s => { hot.Background = s.Hover ? Xp.HeadHot : Brushes.Transparent; hot.BorderBrush = s.Hover ? Xp.Orange : Brushes.Transparent; }; e = p; }
            Grid.SetColumn(e, from); Grid.SetColumnSpan(e, i - from + 1); g.Children.Add(e); from = i + 1;
        }
        return new HeadXp { Child = g, Background = Xp.Head, BorderBrush = B(Xp.C(0xC7C3AC)), BorderThickness = new Thickness(0, 0, 0, 1), SnapsToDevicePixels = true };
    }
    internal Name95 NameXp(UIElement e, bool on = false) => new(new Thickness(3, 1, 4, 1), Xp.Sel, Xp.C(0xF3D9A0)) { Child = e, On = on, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var g = Table.Frame(Fit(cols)); var named = false;
        for (var i = 0; i < cols.Length && i < cells.Count; i++)
        {
            if (cells[i] is not FrameworkElement e) continue; var lead = cols[i].Title.Length == 0 && !named; e.VerticalAlignment = VerticalAlignment.Center;
            if (!named && Ui.WordsIn(e).Length > 0) { named = true; if (e is StackPanel { Orientation: Orientation.Horizontal } s && s.Children.Count > 1 && s.Children[1] is FrameworkElement w && Ui.WordsIn(s.Children[0]).Length == 0) { s.Children.RemoveAt(1); w.Margin = default; s.Children.Insert(1, NameXp(w)); e.Margin = new Thickness(4, 0, 4, 0); } else { e.HorizontalAlignment = HorizontalAlignment.Left; e = NameXp(e); e.Margin = new Thickness(i == 0 ? 5 : 1, 0, 4, 0); } }
            else e.Margin = lead ? new Thickness(5, 0, 0, 0) : new Thickness(8 + e.Margin.Left, 0, 8, 0); if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right; else if (lead) e.HorizontalAlignment = HorizontalAlignment.Left; Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new RowBox { Child = g, On = on, MinHeight = HeightOf(Part.Row), Cursor = Cursors.Arrow };
    }
    public override bool RowPicked(RowBox row, bool on)
    {
        if (row.Child is not Grid && Find(row.Child) == null) return false; if (Find(row.Child) is not { } n) return false; n.On = on; row.Part = Part.NavChild; return true;
        static Name95? Find(object? o) => o switch { Name95 n => n, Panel p => p.Children.Cast<object>().Select(Find).FirstOrDefault(x => x != null), Decorator d => Find(d.Child), _ => null };
    }

    // MARK: Charts: green on the dark screen

    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels)
    {
        if (pts.Count < 2) return new Border { Height = height }; double lo = min ?? pts.Min(p => p.v), hi = Math.Max(lo + 1e-6, max ?? pts.Max(p => p.v)), a = pts[0].t, b = Math.Max(a + 1e-6, pts[^1].t); string S(double v) => hi >= 1e5 ? Fmt.Bytes(v) : $"{v:0}"; var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto, MinWidth = 30 }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(height) }); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        foreach (var (v, at) in new[] { (hi, VerticalAlignment.Top), ((lo + hi) / 2, VerticalAlignment.Center), (lo, VerticalAlignment.Bottom) }) g.Children.Add(T(S(v), 11, false, Xp.Ink2).Also(t => { t.VerticalAlignment = at; t.HorizontalAlignment = HorizontalAlignment.Right; t.Margin = new Thickness(0, -4, 6, -4); }));
        var c = new TrendXp(pts.Select(p => ((p.t - a) / (b - a), (p.v - lo) / (hi - lo))).ToList()); Grid.SetColumn(c, 1); g.Children.Add(c); if (labels != null) { var m = new Marks95 { Margin = new Thickness(0, 3, 0, 0) }; foreach (var l in labels) m.Children.Add(T(l, 11, false, Xp.Ink2)); Grid.SetColumn(m, 1); Grid.SetRow(m, 1); g.Children.Add(m); } return g;
    }
    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) { var top = max > 0 ? max : Math.Max(1e-6, values.DefaultIfEmpty(0).Max() * 1.2); var c = new TrendXp(values.Select((v, i) => (i / Math.Max(1.0, values.Count - 1), Math.Clamp(v / top, 0, 1))).ToList(), height < 30 ? 6 : 12); if (key == "app") { c.Width = 80; c.Height = 14; c.HorizontalAlignment = HorizontalAlignment.Left; } else c.Height = height; return c; }

    // MARK: Floating things

    public override Brush Shade => Brushes.Transparent;
    protected override void Float(FrameworkElement e) { e.Effect = Drop; }
    internal static readonly System.Windows.Media.Effects.DropShadowEffect Drop = Frozen(); static System.Windows.Media.Effects.DropShadowEffect Frozen() { var d = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, Opacity = 0.35, BlurRadius = 4, ShadowDepth = 3, Direction = 315 }; d.Freeze(); return d; }
    internal Press Cap(string sign, Action? act = null, string? name = null) => new(sign == "close" ? Part.CaptionClose : Part.Caption, new MarkXp(sign) { Width = 19, Height = 19 }, act, name) { Width = 21 + Math.Round(Grow / 2), Height = 21 + Math.Round(Grow / 2), Focusable = false, Cursor = Cursors.Arrow, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(5, 0, 0, 0) };
    internal static T0 Root<T0>(T0 e) where T0 : FrameworkElement { e.UseLayoutRounding = true; e.AddHandler(Mouse.QueryCursorEvent, new QueryCursorEventHandler((_, a) => { if (a.Cursor == Cursors.Hand && Mouse.DirectlyOver is DependencyObject o && !InLink(o)) { a.Cursor = Cursors.Arrow; a.Handled = true; } }), true); return e; }
    static bool InLink(DependencyObject? o) { for (; o != null; o = o is Visual ? VisualTreeHelper.GetParent(o) : LogicalTreeHelper.GetParent(o)) if (o is Press p) return p.Part is Part.Link or Part.Tile; return true; }

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var shell = TriageApplication.Current?.Main; var v = new StackPanel(); v.Children.Add(T(q.Title, 12, true, wrap: true));
        if (q.Rows.Count > 0) { var g = new Grid { Margin = new Thickness(0, 8, 40, 4) }; foreach (var w in new[] { new GridLength(24), new GridLength(1, GridUnitType.Star), GridLength.Auto }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); foreach (var r in q.Rows) { g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); void Put(FrameworkElement e, int c) { e.Margin = new Thickness(0, 2, c == 1 ? 12 : 0, 2); Grid.SetColumn(e, c); Grid.SetRow(e, g.RowDefinitions.Count - 1); g.Children.Add(e); } Put(new IconXp(r.Name switch { "Old downloads" => "download", "App caches" => "processor", "Old iPhone backups" => "phone", _ => r.Icon.Length > 0 ? r.Icon : "document" }) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top }, 0); Put(Ui.V(0, T(r.Name, 12, wrap: true), r.Detail.Length > 0 ? T(r.Detail, 11, false, Xp.Ink2, true) : null!), 1); if (r.Amount.Length > 0) Put(T(r.Amount, 12, true), 2); } v.Children.Add(g); }
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) }); if (q.Text.Length > 0) v.Children.Add(T(q.Text, 12, wrap: true).Also(t => { t.Margin = new Thickness(0, 7, 0, 0); t.LineHeight = 17 * Big; })); var d = new DockPanel { Margin = new Thickness(12, 14, 12, 12) }; var buttons = DialogButtons(q, done); buttons.Margin = new Thickness(0, 15, 0, 0); DockPanel.SetDock(buttons, Dock.Bottom); d.Children.Add(buttons); var icon = new IconXp(q.Danger ? "warning" : q.Icon == "ai" ? "ai" : q.Icon == "info" ? "info" : "help", 32) { VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 0, 13, 0) }; DockPanel.SetDock(icon, Dock.Left); d.Children.Add(icon); d.Children.Add(Ui.Scroller(v));
        var f = new FrameXp(q.From, false, d, null, Cap("close", () => done(null), "Close")) { Width = Math.Min(640, q.Width * Math.Min(1.25, Big)), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(8) };
        var move = new TranslateTransform(); f.RenderTransform = move; Point? from = null; f.Bar.MouseLeftButtonDown += (_, e) => { from = e.GetPosition(shell) - new Vector(move.X, move.Y); f.Bar.CaptureMouse(); }; f.Bar.MouseMove += (_, e) => { if (from is not { } a || !f.Bar.IsMouseCaptured) return; var to = e.GetPosition(shell) - a; move.X = Math.Round(to.X); move.Y = Math.Round(to.Y); }; f.Bar.MouseLeftButtonUp += (_, _) => { from = null; f.Bar.ReleaseMouseCapture(); };
        f.Loaded += (_, _) => (shell?.View as ShellXp)?.Behind(true); f.Unloaded += (_, _) => (shell?.View as ShellXp)?.Behind(false); return f;
    }
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done)
    {
        // Deny and Approve are the same size with neither one lit; a question that can't be undone has Cancel ready instead
        bool Lit((string id, string label, bool main) b) => q.Danger ? b.id == "no" : b.main && b.id != "approve"; var h = Ui.H(6, q.Buttons.OrderBy(b => b.id is "no" or "later" ? 2 : b.id == "deny" ? 0 : 1).Select(b => (UIElement)Btn(b.label, () => done(b.id), Lit(b)).Also(x => { if (Lit(b)) x.Name = "MainButton"; })).ToArray()); h.HorizontalAlignment = HorizontalAlignment.Right; return h;
    }
    /// A balloon from the corner, like the ones by the clock.
    public override FrameworkElement Toast(string text, string? action, Action act, Action close) { var h = Ui.H(10, new IconXp("info"), T(text, 11, wrap: true).Also(t => { t.MaxWidth = 420; t.VerticalAlignment = VerticalAlignment.Center; })); if (action != null) h.Children.Add(Link(action, act)); h.Children.Add(IconButton("close", close, "Close", 10, false)); var b = new Box(Part.Toast, h) { MinHeight = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 16, 34 + Grow) }; Float(b); return b; }
    public override UIElement WindowFrame(Window w, string title, UIElement body) { var x = Cap("close"); Caption.Wire(x, w, Caption.Do.Close); var f = new FrameXp(title, false, new Border { Background = Xp.Face, Child = body }, null, x); Caption.Drag(f.Bar, w); w.Activated += (_, _) => f.Lit = true; w.Deactivated += (_, _) => f.Lit = false; return Root(f); }
    public override FrameworkElement PanelFrame(UIElement body) => Root(new Box(Part.Panel, body) { Margin = new Thickness(4, 4, 10, 10), Padding = new Thickness(4) }).Also(Float);
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); p.Pulse.Height = 60; p.Pulse.Margin = default; p.Body.Margin = new Thickness(0, 8, 0, 0); var well = new WellXp(p.Pulse, new Live(() => Ui.V(0, T($"{Vitals.Bpm:0}", 24, true, Xp.BeamText).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Right; t.LineHeight = 26 * Big; }), T($"bpm, {Vitals.Word}", 11, false, Xp.BeamText).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right))), 90) { Height = 64 };
        var inside = new StackPanel { Children = { well, p.Body } }; var buttons = Ui.H(6, Btn("Open Triage", () => { p.Close(); TriageApplication.Current.ShowMain(); }, true), Btn("Free Up Space", () => { p.Close(); TriageApplication.Current.Go("clean"); })); buttons.HorizontalAlignment = HorizontalAlignment.Right; buttons.Margin = new Thickness(0, 9, 0, 0);
        var f = new FrameXp("Triage", true, new Border { Background = Xp.Face, Padding = new Thickness(9, 10, 9, 10), Child = new StackPanel { Children = { Sheet(p.Tabs(), inside, new Thickness(11)), buttons } } }, null, Cap("close", p.Close, "Close")) { Width = 340 * Math.Min(1.25, Big), Margin = new Thickness(4, 4, 10, 10) }; f.Effect = Drop; return Root(f);
    }

    // MARK: Windows' own controls, whole

    public override string MoreStyles
    {
        get
        {
            string N(double v) => v.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture); var size = N(11 * Big); var h = N(HeightOf(Part.MenuItem)); const string drop = "<Border.Effect><DropShadowEffect Color='#000000' Opacity='0.35' BlurRadius='4' ShadowDepth='3' Direction='315'/></Border.Effect>";
            string Item(bool top) => $@"<Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='Foreground' Value='#000000'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='MenuItem'><Grid MinHeight='{h}'><t:Box x:Name='face' Part='MenuItem'/>
{(top ? "<ContentPresenter ContentSource='Header' RecognizesAccessKey='True' Margin='7,0,7,1' VerticalAlignment='Center'/>" : @"<Grid><Grid.ColumnDefinitions><ColumnDefinition Width='30'/><ColumnDefinition/><ColumnDefinition Width='Auto'/><ColumnDefinition Width='18'/></Grid.ColumnDefinitions><ContentPresenter ContentSource='Icon' HorizontalAlignment='Center' VerticalAlignment='Center'/><t:MarkXp x:Name='tick' Kind='tick' Width='14' Height='14' Visibility='Collapsed'/><ContentPresenter Grid.Column='1' ContentSource='Header' RecognizesAccessKey='True' VerticalAlignment='Center'/><TextBlock Grid.Column='2' Text='{TemplateBinding InputGestureText}' Margin='26,0,0,0' VerticalAlignment='Center'/><t:MarkXp x:Name='more' Grid.Column='3' Kind='right' Width='10' Height='10' Visibility='Collapsed'/></Grid>")}
<Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='{(top ? "Bottom" : "Right")}' {(top ? "" : "HorizontalOffset='-3' VerticalOffset='-3'")} IsOpen='{{Binding IsSubmenuOpen, RelativeSource={{RelativeSource TemplatedParent}}}}' Focusable='False' PopupAnimation='None'><Border Padding='0,0,6,6' UseLayoutRounding='True'><Border>{drop}<t:Box Part='Menu'><ScrollViewer CanContentScroll='False' VerticalScrollBarVisibility='Auto' MaxHeight='640' Margin='3'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle' TextElement.FontSize='{size}'/></ScrollViewer></t:Box></Border></Border></Popup></Grid>
<ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='#FFFFFF'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter Property='Foreground' Value='#6A6858'/></Trigger>{(top ? "" : "<Trigger Property='IsChecked' Value='True'><Setter TargetName='tick' Property='Visibility' Value='Visible'/></Trigger><Trigger Property='HasItems' Value='True'><Setter TargetName='more' Property='Visibility' Value='Visible'/></Trigger><Trigger Property='Header' Value='Open'><Setter Property='FontWeight' Value='Bold'/></Trigger>")}</ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>";
            string Arrow(string cmd, string kind) => $"<RepeatButton Command='ScrollBar.{cmd}Command' Focusable='False' ClickMode='Press'><RepeatButton.Template><ControlTemplate TargetType='RepeatButton'><Grid><t:Box x:Name='b' Part='Thumb'/><t:MarkXp Kind='{kind}'/></Grid><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Hot' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></RepeatButton.Template></RepeatButton>";
            string Track(string a, string b, bool rev) => $"<Track x:Name='PART_Track' IsDirectionReversed='{rev}'><Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.{a}Command' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.{b}Command' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><Grid><t:Box x:Name='b' Part='Thumb'/><t:MarkXp Kind='grip'/></Grid><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Hot' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>";
            return $@"
<Style x:Key='barxp' TargetType='MenuItem'>{Item(true)}</Style><Style TargetType='MenuItem'>{Item(false)}</Style>
<Style TargetType='Menu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='ItemsPanel'><Setter.Value><ItemsPanelTemplate><StackPanel Orientation='Horizontal'/></ItemsPanelTemplate></Setter.Value></Setter><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Menu'><ItemsPresenter/></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ContextMenu'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='HasDropShadow' Value='True'/><Setter Property='FontFamily' Value='{{DynamicResource skin.font}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ContextMenu'><Border Padding='0,0,6,6' UseLayoutRounding='True'><Border>{drop}<t:Box Part='Menu'><ScrollViewer VerticalScrollBarVisibility='Auto' CanContentScroll='False' Margin='3'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></t:Box></Border></Border></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='{{x:Static MenuItem.SeparatorStyleKey}}' TargetType='Separator'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Separator'><Border Height='1' Background='#ACA899' Margin='2,4,2,4' SnapsToDevicePixels='True'/></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ScrollBar'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Width' Value='17'/><Setter Property='MinWidth' Value='17'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Grid><Grid.Background><LinearGradientBrush StartPoint='0,0' EndPoint='1,0'><GradientStop Color='#EEEDE5' Offset='0'/><GradientStop Color='#FEFEFB' Offset='1'/></LinearGradientBrush></Grid.Background><Grid.RowDefinitions><RowDefinition Height='17'/><RowDefinition/><RowDefinition Height='17'/></Grid.RowDefinitions>{Arrow("LineUp", "sup")}<Grid Grid.Row='1'>{Track("PageUp", "PageDown", true)}</Grid><Grid Grid.Row='2'>{Arrow("LineDown", "sdown")}</Grid></Grid></ControlTemplate></Setter.Value></Setter>
<Style.Triggers><Trigger Property='Orientation' Value='Horizontal'><Setter Property='Width' Value='Auto'/><Setter Property='MinWidth' Value='0'/><Setter Property='Height' Value='17'/><Setter Property='MinHeight' Value='17'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Grid Background='#F6F5F0'><Grid.ColumnDefinitions><ColumnDefinition Width='17'/><ColumnDefinition/><ColumnDefinition Width='17'/></Grid.ColumnDefinitions>{Arrow("LineLeft", "sleft")}<Grid Grid.Column='1'>{Track("PageLeft", "PageRight", false).Replace("<t:MarkXp Kind='grip'/>", "")}</Grid><Grid Grid.Column='2'>{Arrow("LineRight", "sright")}</Grid></Grid></ControlTemplate></Setter.Value></Setter></Trigger></Style.Triggers></Style>
<Style TargetType='ComboBox'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='FontSize' Value='{size}'/><Setter Property='Foreground' Value='#000000'/><Setter Property='MinHeight' Value='{N(HeightOf(Part.Field))}'/><Setter Property='VerticalAlignment' Value='Center'/><Setter Property='MaxDropDownHeight' Value='320'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBox'><Grid><t:Box x:Name='face' Part='Field'/><DockPanel Margin='2'><t:DropXp DockPanel.Dock='Right' Width='16'/><t:Box x:Name='lit' Part='Nav' Margin='1,0,2,0'/></DockPanel><ToggleButton Focusable='False' ClickMode='Press' IsChecked='{{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={{RelativeSource TemplatedParent}}}}'><ToggleButton.Template><ControlTemplate TargetType='ToggleButton'><Border Background='Transparent'/></ControlTemplate></ToggleButton.Template></ToggleButton><ContentPresenter x:Name='words' IsHitTestVisible='False' Content='{{TemplateBinding SelectionBoxItem}}' ContentTemplate='{{TemplateBinding SelectionBoxItemTemplate}}' Margin='6,0,22,0' VerticalAlignment='Center'/><TextBox x:Name='PART_EditableTextBox' BorderThickness='0' Visibility='Collapsed' Margin='2,0,20,0' Background='Transparent'/>
<Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='Bottom' IsOpen='{{TemplateBinding IsDropDownOpen}}' Focusable='False' PopupAnimation='None'><t:Box Part='Menu' UseLayoutRounding='True' MinWidth='{{Binding ActualWidth, RelativeSource={{RelativeSource TemplatedParent}}}}'><ScrollViewer MaxHeight='{{TemplateBinding MaxDropDownHeight}}' Margin='1' CanContentScroll='False' VerticalScrollBarVisibility='Auto'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Contained'/></ScrollViewer></t:Box></Popup></Grid><ControlTemplate.Triggers><Trigger Property='IsEditable' Value='True'><Setter TargetName='PART_EditableTextBox' Property='Visibility' Value='Visible'/><Setter TargetName='words' Property='Visibility' Value='Collapsed'/></Trigger><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='lit' Property='On' Value='True'/><Setter TargetName='words' Property='TextElement.Foreground' Value='#FFFFFF'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter TargetName='face' Property='Off' Value='True'/><Setter Property='Foreground' Value='#6A6858'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ComboBoxItem'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='Foreground' Value='#000000'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBoxItem'><Grid MinHeight='{N(16 + Grow)}'><t:Box x:Name='face' Part='MenuItem'/><ContentPresenter Margin='5,0,5,0' VerticalAlignment='Center'/></Grid><ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='face' Property='Hot' Value='True'/><Setter Property='Foreground' Value='#FFFFFF'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='Slider'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='FocusVisualStyle' Value='{{x:Null}}'/><Setter Property='IsMoveToPointEnabled' Value='True'/><Setter Property='VerticalAlignment' Value='Center'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Slider'><Grid Height='23' Background='Transparent'><t:MarkXp Kind='groove'/><Track x:Name='PART_Track' Height='21'><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box x:Name='b' Part='Knob' Width='11' Height='21'/><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Hot' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track><t:Box x:Name='ring' Part='Tile' Visibility='Collapsed' IsHitTestVisible='False'/></Grid><ControlTemplate.Triggers><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='ring' Property='Visibility' Value='Visible'/><Setter TargetName='ring' Property='Lit' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>";
        }
    }
}

sealed class HeadXp : Border { public HeadXp() { Loaded += (_, _) => { if (Margin.Right == 8) Margin = default; }; } }

/// The blue button with an arrow at the end of a list box.
public sealed class DropXp : FrameworkElement
{
    public DropXp() { SnapsToDevicePixels = true; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight, cx = w / 2, cy = h / 2; if (w < 6 || h < 6) return; var pen = new Pen(Skin.B(Xp.C(0x9CB4E8)), 1); pen.Freeze(); dc.DrawRoundedRectangle(Xp.Drop, pen, new Rect(0.5, 0.5, w - 1, h - 1), 2, 2);
        var a = new Pen(Xp.Chev, 2); a.Freeze(); var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(cx - 4, cy - 2), false, false); c.LineTo(new Point(cx, cy + 2), true, false); c.LineTo(new Point(cx + 4, cy - 2), true, false); } g.Freeze(); dc.DrawGeometry(null, a, g);
    }
}

/// A window of the time: round at the top, blue at the sides, and its title in white.
sealed class FrameXp : Decorator
{
    readonly bool full; readonly TextBlock title, shade; readonly DockPanel bar = new() { Background = Brushes.Transparent }; readonly DockPanel all = new(); readonly List<Press> buttons; bool lit = true;
    public FrameworkElement Bar => bar;
    public bool Lit { get => lit; set { if (lit == value) return; lit = value; shade.Visibility = value ? Visibility.Visible : Visibility.Hidden; foreach (var b in buttons) b.Opacity = value ? 1 : 0.72; InvalidateVisual(); } }
    public string Title { set => title.Text = shade.Text = value; }
    static double High => 30 + XpSkin.Grow;
    public FrameXp(string name, bool icon, UIElement body, WindowState? state, params Press[] ends)
    {
        full = state == WindowState.Maximized; buttons = ends.ToList(); SnapsToDevicePixels = true; bar.Height = High; TextBlock Words(Brush b) => new() { Text = name, FontFamily = XpSkin.BarFace, FontWeight = FontWeights.Bold, FontSize = 13 * Look.TextScale, Foreground = b, IsHitTestVisible = false, TextTrimming = TextTrimming.CharacterEllipsis };
        title = Words(Brushes.White); shade = Words(Xp.Shade); shade.RenderTransform = new TranslateTransform(1, 1); var h = Ui.H(5, ends); foreach (Press b in h.Children) b.Margin = new Thickness(b == ends[0] ? 0 : 5, 1, 0, 0); h.Margin = new Thickness(4, 0, full ? 4 : 6, 0); DockPanel.SetDock(h, Dock.Right); bar.Children.Add(h); if (icon) { var i = new IconXp("appmark") { Margin = new Thickness(7, 1, -1, 0) }; DockPanel.SetDock(i, Dock.Left); bar.Children.Add(i); }
        bar.Children.Add(new Grid { Children = { shade, title }, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(7, 1, 0, 0) }); DockPanel.SetDock(bar, Dock.Top); all.Children.Add(bar); all.Children.Add(new Border { Child = body, Margin = full ? default : new Thickness(4, 0, 4, 4), Background = Xp.Face }); Child = all;
    }
    static readonly uint[] left = { 0x0A2AA8, 0x1E5FE6, 0x2F7BF6, 0x0C4FD8 }, right = { 0x07227F, 0x0A38B0, 0x0B46C6, 0x0C4FD8 }, bottom = { 0x07227F, 0x0B46C6, 0x0C4FD8, 0x0C4FD8 }, off = { 0x3F589F, 0x5C78C6, 0x6A86D2, 0x5571C0 }, offBottom = { 0x3F589F, 0x5571C0, 0x5571C0, 0x5571C0 };
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight, t = High; if (w < 20 || h < t) return; var p = new Px(dc, Px.Scale); double S(double v) => p.S(v);
        if (!full) for (var i = 0; i < 4; i++) { double a = S(i), b = S(i + 1); p.Fill(Skin.B(Xp.C((lit ? left : off)[i])), a, t - 1, b - a, h - t + 1 - a); p.Fill(Skin.B(Xp.C((lit ? right : off)[i])), S(w) - b, t - 1, b - a, h - t + 1 - a); p.Fill(Skin.B(Xp.C((lit ? bottom : offBottom)[i])), a, S(h) - b, S(w) - 2 * a, b - a); }
        var g = new StreamGeometry(); double r = full ? 0 : 8; using (var c = g.Open()) { c.BeginFigure(new Point(0, t), true, true); c.LineTo(new Point(0, r), false, false); if (r > 0) c.ArcTo(new Point(r, 0), new Size(r, r), 0, false, SweepDirection.Clockwise, false, false); c.LineTo(new Point(w - r, 0), false, false); if (r > 0) c.ArcTo(new Point(w, r), new Size(r, r), 0, false, SweepDirection.Clockwise, false, false); c.LineTo(new Point(w, t), false, false); } g.Freeze(); dc.DrawGeometry(lit ? Xp.TitleBar : Xp.TitleOff, null, g);
    }
}

/// The dark screen the heart is drawn on, with its squares, and the number at its right end. The squares are their own picture, so the
/// moving line never draws them again.
sealed class WellXp : Grid
{
    public WellXp(PulseLine line, UIElement? readout, double wide)
    {
        SnapsToDevicePixels = true; ClipToBounds = true; ColumnDefinitions.Add(new ColumnDefinition()); ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(readout == null ? 0 : wide * Look.TextScale) });
        var screen = new GridXp { Margin = new Thickness(1) }; SetColumnSpan(screen, 2); line.Margin = new Thickness(1); line.ClipToBounds = true; line.Height = double.NaN; Children.Add(screen); Children.Add(line);
        if (readout != null) { var b = new Border { Background = Xp.Screen, BorderBrush = Xp.Grid, BorderThickness = new Thickness(1, 0, 0, 0), Margin = new Thickness(0, 1, 1, 1), Padding = new Thickness(6, 0, Math.Min(14, wide / 9), 0), Child = readout }; if (readout is FrameworkElement f) f.VerticalAlignment = VerticalAlignment.Center; SetColumn(b, 1); Children.Add(b); }
        var edge = new Border { BorderBrush = Skin.B(Xp.C(0x5B7391)), BorderThickness = new Thickness(1, 1, 0, 0), IsHitTestVisible = false }; var low = new Border { BorderBrush = Skin.B(Xp.C(0xC3D2E2)), BorderThickness = new Thickness(0, 0, 1, 1), IsHitTestVisible = false }; SetColumnSpan(edge, 2); SetColumnSpan(low, 2); Children.Add(edge); Children.Add(low);
    }
}
sealed class GridXp : FrameworkElement
{
    public GridXp() { SnapsToDevicePixels = true; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc) { var p = new Px(dc, Px.Scale); double w = ActualWidth, h = ActualHeight; p.Fill(Xp.Screen, 0, 0, w, h); for (var x = 11.0; x < w; x += 12) p.Fill(Xp.Grid, p.S(x), 0, p.One, h); for (var y = 5.0; y < h; y += 12) p.Fill(Xp.Grid, 0, p.S(y), w, p.One); }
}
/// A green line on a small dark screen.
sealed class TrendXp : FrameworkElement
{
    readonly IReadOnlyList<(double x, double y)> pts; readonly double step; public bool Bare; public TrendXp(IReadOnlyList<(double x, double y)> pts, double step = 12) { this.pts = pts; this.step = step; SnapsToDevicePixels = true; ClipToBounds = true; }
    protected override void OnRender(DrawingContext dc)
    {
        var p = new Px(dc, Px.Scale); double w = ActualWidth, h = ActualHeight; if (w < 6 || h < 6) return; p.Fill(Xp.Screen, 0, 0, w, h); var across = Math.Max(step, w / 6 > 40 ? w / 12 : w / 6); if (step > 6) { for (var x = across; x < w - 2; x += across) p.Fill(Xp.Grid, p.S(x), 0, p.One, h); for (var i = 1; i < 4; i++) p.Fill(Xp.Grid, 0, p.S(h * i / 4), w, p.One); }
        if (pts.Count > 1) { var g = new StreamGeometry(); using (var c = g.Open()) for (var i = 0; i < pts.Count; i++) { var a = new Point(1 + pts[i].x * (w - 2), h - 3 - Math.Clamp(pts[i].y, 0, 1) * (h - 6)); if (i == 0) c.BeginFigure(a, false, false); else c.LineTo(a, true, true); } g.Freeze(); var pen = new Pen(Skin.B(Xp.C(0x3DFF55)), step > 6 ? 1.5 : 1.2) { LineJoin = PenLineJoin.Round }; pen.Freeze(); dc.DrawGeometry(null, pen, g); }
        if (!Bare) p.Ring(p.S(new Rect(0, 0, w, h)), Skin.B(Xp.C(0x5B7391)), Skin.B(Xp.C(0xC3D2E2)));
    }
}
/// A disk with a side to it, cut in slices.
sealed class PieXp : FrameworkElement
{
    readonly (double part, uint top, uint side)[] slices; const double Rx = 100, Ry = 52, Deep = 20;
    public PieXp(params (double, uint, uint)[] slices) { this.slices = slices; Width = 236; Height = 142; }
    protected override void OnRender(DrawingContext dc)
    {
        double cx = 118, cy = 64, sum = Math.Max(1e-9, slices.Sum(s => s.part)); var pen = new Pen(Xp.Outline, 1) { LineJoin = PenLineJoin.Round }; pen.Freeze(); Point At(double a) => new(cx + Rx * Math.Cos(a), cy + Ry * Math.Sin(a)); var from = Math.PI * 1.05; var cuts = new List<(double a, double b, uint top, uint side)>(); foreach (var (part, top, side) in slices) { var to = from + 2 * Math.PI * part / sum; if (part > 0) cuts.Add((from, to, top, side)); from = to; }
        foreach (var (a, b, _, side) in cuts) foreach (var turn in new[] { 0, 2 * Math.PI }) { double s = Math.Max(a, turn), e = Math.Min(b, turn + Math.PI); if (e - s < 0.002) continue; Point p = At(s), q = At(e); var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(p, true, true); c.ArcTo(q, new Size(Rx, Ry), 0, false, SweepDirection.Clockwise, true, false); c.LineTo(new Point(q.X, q.Y + Deep), true, false); c.ArcTo(new Point(p.X, p.Y + Deep), new Size(Rx, Ry), 0, false, SweepDirection.Counterclockwise, true, false); } g.Freeze(); dc.DrawGeometry(Skin.B(Xp.C(side)), pen, g); }
        if (cuts.Count == 1) { dc.DrawEllipse(Skin.B(Xp.C(cuts[0].top)), pen, new Point(cx, cy), Rx, Ry); return; }
        foreach (var (a, b, top, _) in cuts) { var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(cx, cy), true, true); c.LineTo(At(a), true, false); c.ArcTo(At(b), new Size(Rx, Ry), 0, b - a > Math.PI, SweepDirection.Clockwise, true, false); } g.Freeze(); dc.DrawGeometry(Skin.B(Xp.C(top)), pen, g); }
    }
}
