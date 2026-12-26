using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class SavePointSkin
{
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }

    // MARK: Pressed things

    internal Press Plate(string? text, Action act, bool main = false, string? icon = null, bool big = false, double h = 0, string? tip = null)
    {
        var words = text == null ? null : new Words(text, big); UIElement inside = icon == null ? words! : Ui.H(4, Icon(icon, 14, null), words!);
        return new Press(main ? Part.Main : Part.Other, inside, act, text ?? tip) { Height = h > 0 ? h : HeightOf(Part.Other), Tag = text, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center, Padding = icon != null ? new Thickness(8, 0, 12, 0) : PadOf(Part.Other) };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Plate(text, act, main, icon);
    public override FrameworkElement Link(string text, Action act) => new Press(Part.Link, new Words(text, false), act, text) { Height = HeightOf(Part.Link) };
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        var tiny = size <= 11; return new Press(Part.Icon, Icon(icon, 14, null), act, tip ?? icon) { On = on, ToolTip = tip, Width = tiny ? 32 : 40, Height = tiny ? 32 : tip == "Quick fixes and more" ? 28 : HeightOf(Part.Icon), VerticalAlignment = VerticalAlignment.Center };
    }
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        Panel p = wide ? new Grid() : new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (v, label) in items) { var val = v; p.Children.Add(new Press(Part.Choice, new Words(label, false), () => pick(val), label) { On = Equals(v, current), Height = HeightOf(Part.Choice), Padding = wide ? new Thickness(1, 0, 0, 0) : PadOf(Part.Choice) }); }
        if (p is Grid even) for (var n = 0; n < items.Count; n++) { even.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(items[n].label.Length + 4, GridUnitType.Star) }); Grid.SetColumn(even.Children[n], n); }
        System.Windows.Input.KeyboardNavigation.SetDirectionalNavigation(p, System.Windows.Input.KeyboardNavigationMode.Cycle); p.VerticalAlignment = VerticalAlignment.Center; if (!wide) p.HorizontalAlignment = HorizontalAlignment.Left; return p;
    }
    public override FrameworkElement Views(string now, Action<string> pick) => Ui.H(0, new[] { ("list", "List"), ("icons", "Grid") }.Select(v => (UIElement)new Press(Part.Choice, Ui.H(2, Icon(v.Item1 == "list" ? "list" : "grid", 14, null), new Words(v.Item2, false)), () => pick(v.Item1), v.Item2) { On = now == v.Item1, Height = HeightOf(Part.Icon), Padding = new Thickness(6, 0, 10, 0) }).ToArray());
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => { s.Width = 104; });

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Name(text, Gold, true);
    public override FrameworkElement Label(string text) => Say(text, Gold);
    public override FrameworkElement Tag(string text, string tone) => new Box(Part.Tag, Say(text, tone switch { "good" => Teal, "warm" => Gold, "warn" => Rose, _ => Blue })) { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, new TextBlock { Text = n > 9 ? "9+" : n.ToString(), FontFamily = Font, FontSize = 20, Foreground = B(Ivory), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }) { Height = 22, MinWidth = 22, IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center };
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(8, new Digits(value), Ui.V(-8, Name(unit, Blue), Name(word, Beat(Vitals.Bpm))));

    // MARK: A page: one window, its name in gold, and what it has to say

    public override double PageWidth => 1500;
    public override FrameworkElement PageHead(PageSpec p)
    {
        var words = new StackPanel(); if (p.Sentence != null) words.Children.Add(Say(p.Name, Gold)); words.Children.Add(Name(p.Sentence ?? p.Name, p.Sentence != null ? Ivory : Gold, true)); if (p.Note != null) words.Children.Add(Say(p.Note, Blue, true).Also(t => t.Margin = new Thickness(0, 2, 0, 0)));
        AutomationProperties.SetHeadingLevel(words, AutomationHeadingLevel.Level1); var d = new DockPanel(); if (p.Actions is FrameworkElement a) { a.VerticalAlignment = VerticalAlignment.Center; a.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } d.Children.Add(words);
        return Ui.V(0, d, Line2(8, 10));
    }
    public override UIElement Page(PageSpec p)
    {
        if (p.Fill)
        {
            if (settings != null && p.Name == "Settings" && p.Body.Count == 1) { var s = p.Body[0]; settings = null; return s; }
            var f = new DockPanel(); var h = PageHead(p); DockPanel.SetDock(h, Dock.Top); f.Children.Add(h); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); f.Children.Add(foot); } foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); f.Children.Add(b); } return new Pane16(f);
        }
        var col = new StackPanel { Margin = new Thickness(0, 0, 4, 8) }; foreach (var b in p.Body) col.Children.Add(b); var d = new DockPanel(); var head = PageHead(p); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head);
        if (p.Foot is FrameworkElement bottom) { var v = Ui.V(0, Line2(4, 6), bottom); DockPanel.SetDock(v, Dock.Bottom); d.Children.Add(v); } d.Children.Add(Ui.Scroller(col)); return new Pane16(d);
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => Ui.Row(Ui.V(0, Name(title), Say(note, Blue, true)), button);
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 14, 0, 0) }; if (title.Length > 0) { v.Children.Add(Heading(title)); v.Children.Add(Line2(0, 4)); } if (note != null) v.Children.Add(Say(note, Blue, true).Also(t => t.Margin = new Thickness(0, 0, 0, 4))); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows) { var v = new StackPanel(); foreach (var r in rows) if (r != null) v.Children.Add(r); return v; }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(0, Say(title, null, true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(Say(hint, Blue, true)); words.VerticalAlignment = VerticalAlignment.Center;
        return new Beside16(words, control as FrameworkElement) { MinHeight = 40, Margin = new Thickness(0, 4, 0, 4), Uid = "setting" };
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, Say(title, click == null ? null : Ivory)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Say(sub, tone switch { "warn" => Rose, "warm" => Gold, _ => Blue }, true)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 44, Margin = new Thickness(0, 3, 0, 3) }; if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 10, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(14, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value) { var g = Cols(-0.9, -2); g.ColumnDefinitions[0].MaxWidth = 220; At(g, Say(name, Gold), 0); At(g, Say(value, null, true).Also(t => t.ToolTip = value), 1); g.Margin = new Thickness(0, 1, 0, 1); return g; }

    static string PicOf(string id) => id switch { "cpu" or "gpu" => "processor", "mem" => "memory", "disk" => "storage", "net" => "network", _ => id };
    internal FrameworkElement PicFor(string id) => id == "hot" ? Sprite("art/heat.png", 32, 32) : Icon(PicOf(id), 14, null);
    static string Mood(Reading r) => r.Past ? r.Id switch { "hot" => "Hot", "disk" => "Nearly full", "battery" => "Low", _ => "Past its mark" } : r.Id switch { "cpu" or "mem" or "gpu" => "Calm", "hot" => r.Fraction <= 0 ? "" : r.Fraction < 0.7 ? "Cool" : "Warm", "disk" => "Room left", "battery" => r.Who, _ => r.Of };
    /// A reading as the party screen writes it: the picture, the name over its gauge, and at the end the number over how it feels.
    public override FrameworkElement Line(Reading r)
    {
        var g = Cols(42, -1, 0); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(28) }); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(22) }); g.Height = 50;
        var p = PicFor(r.Id); p.HorizontalAlignment = HorizontalAlignment.Left; Grid.SetRowSpan(p, 2); At(g, p, 0); At(g, Ui.Lbl(r.Name, 16).Also(t => t.Margin = new Thickness(0, -4, 0, 0)), 1); var bar = At(g, new Bar16(r.Id, r.Fraction, r.Mark, r.Past), 1, 1); bar.Margin = new Thickness(2, 0, 24, 4);
        TextBlock End(string t, Color c, int row) => At(g, Say(t, c), 2, row).Also(x => { x.HorizontalAlignment = HorizontalAlignment.Right; x.VerticalAlignment = VerticalAlignment.Center; });
        End(r.Id == "disk" ? $"{r.Value} free" : r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]} {r.Of[5..]}" : r.Value, Ivory, 0); End(Mood(r), r.Past ? Rose : r.Id is "battery" or "net" ? Blue : Teal, 1); g.ColumnDefinitions[2].MinWidth = 120;
        g.ToolTip = r.Who.Length > 0 ? $"{r.Who}. {r.Tip}" : r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {$"{r.Value} {r.Of}".Trim()}. {r.Who}"; if (r.Open == null) { AutomationProperties.SetName(g, say); return g; } var tip = g.ToolTip; g.ToolTip = null; return new Press(Part.Line, g, r.Open, say) { ToolTip = tip, Padding = new Thickness(6, 0, 6, 0), Margin = new Thickness(-6, 0, -6, 0) };
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = Cols(96 * K, -1, 0); g.Height = 28; At(g, Say(r.Name).Also(t => t.VerticalAlignment = VerticalAlignment.Center), 0); At(g, new Bar16(r.Id, r.Fraction, r.Mark, r.Past), 1).Margin = new Thickness(0, 0, 10, 0); At(g, Say(value, r.Past ? Rose : Ivory).Also(t => { t.VerticalAlignment = VerticalAlignment.Center; t.HorizontalAlignment = HorizontalAlignment.Right; }), 2).MinWidth = 92; g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open) => new Press(Part.Tile, Ui.H(10, Icon(icon, 14, null), Ui.Lbl(title, 13)), open, $"{title}. {note}") { ToolTip = note, Height = 50, Padding = new Thickness(8, 0, 4, 0), HorizontalContentAlignment = HorizontalAlignment.Left };
    public override FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child) { Padding = new Thickness(Math.Max(10, pad)) };
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button) => Notice(icon, title, text, button, Ivory);
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => Notice("warning", what, then, button, Gold);
    FrameworkElement Notice(string icon, string title, string text, UIElement? button, Color c)
    {
        var v = Ui.V(0, Say(title, c, true)); if (text.Length > 0) v.Children.Add(Say(text, Blue, true).Also(t => t.MaxWidth = 640)); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 10, 0, 0); v.Children.Add(b); }
        var d = new DockPanel { Margin = new Thickness(0, 12, 0, 12) }; var i = Icon(icon, 14, null); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(2, 2, 10, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(v); return d;
    }
    public override FrameworkElement Waiting(string text) => Say(text, Blue, true).Also(t => t.Margin = new Thickness(0, 12, 0, 12));
    public override FrameworkElement NeedRow(Need n) => Ui.Row(Ui.V(4, Name(n.Title), Say(n.Detail, Blue)), Ui.H(8, n.Later != null ? Plate("Not Now", n.Later) : null!, Plate(n.Button, n.Act, true, big: true, h: 44)));
    public override FrameworkElement Act(HomeAction a, bool narrow) { Press p = null!; p = Plate(a.Title, () => a.Act(p), false, a.Icon, h: 38, tip: a.Caption); return p; }

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort) { var h = base.TableHead(Fit(cols), sortKey, ascending, sort); if (h is Border b) { Table.NamesFirst((Grid)b.Child, Fit(cols), K > 1 ? 148 : 196); b.BorderThickness = default; foreach (var t in ((Grid)b.Child).Children.OfType<Panel>().SelectMany(p => p.Children.OfType<TextBlock>())) t.Foreground = B(Gold); foreach (var i in ((Grid)b.Child).Children.OfType<Press>().Select(p => p.Content).OfType<Panel>().SelectMany(p => p.Children.OfType<Image>())) i.Width = i.Height = 32; } return Ui.V(0, h, Line2(0, 2)); }

    // MARK: Questions. The answers say what they do, and the hand starts on the safe one unless there's an Undo

    static readonly Dictionary<string, string> yes = new() { ["Cancel"] = "No, leave it", ["Not Now"] = "Not now" };
    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel(); var d = new DockPanel(); var face = q.Icon == "ai" ? Framed(Sprite("art/cast-helper.png", 96, 96), 96) : q.Danger ? Framed(Sprite("icons/warning.png", 96, 96), 96) : Leader(); face.VerticalAlignment = VerticalAlignment.Top; face.Margin = new Thickness(0, 4, 18, 0); DockPanel.SetDock(face, Dock.Left); d.Children.Add(face);
        var words = Ui.V(6, Name(q.Title, Gold, true)); foreach (var r in q.Rows) words.Children.Add(Ui.V(0, Ui.Row(Say(r.Name, null, true), r.Amount.Length > 0 ? Say(r.Amount) : null), r.Detail.Length > 0 ? Say(r.Detail, Blue, true) : null!)); if (q.Text.Length > 0) words.Children.Add(Say(q.Text, q.Rows.Count > 0 ? Blue : Ivory, true)); if (q.Body != null) words.Children.Add(q.Body); d.Children.Add(words); v.Children.Add(d);
        if (q.Title.StartsWith("Free up") && !q.Danger) { v.Children.Add(Line2(10, 8)); v.Children.Add(Ui.H(10, Sprite("art/lantern.png", 32, 32), Say("Undo puts your own files back until the Recycle Bin is emptied.").Also(t => t.VerticalAlignment = VerticalAlignment.Center))); }
        // yes on the left, no on the right
        var safe = q.Danger || q.Icon == "ai"; var row = Ui.H(14); var order = q.Buttons.OrderByDescending(b => b.main).ToList(); var first = safe ? order.FirstOrDefault(b => b.id is "deny" or "no" or "close") : order.FirstOrDefault(b => b.main); if (first.id == null) first = order[0];
        foreach (var b in order) { var id = b.id; row.Children.Add(Plate(yes.GetValueOrDefault(b.label) ?? (q.Buttons.Count == 2 && q.Buttons.Any(x => x.id == "no") && b.main ? b.label.StartsWith("Free Up") ? "Yes, free it up" : "Yes, " + char.ToLowerInvariant(b.label[0]) + b.label[1..] : b.label), () => done(id), b.main, big: q.Buttons.Count < 3 && b.label.Length < 16, h: 48).Also(p => { if (b.id == first.id) { p.Name = "MainButton"; if (row.Children.Count > 0) p.Margin = new Thickness(28, 0, 0, 0); } })); }
        row.HorizontalAlignment = HorizontalAlignment.Right; row.Margin = new Thickness(36, 16, 0, 0); v.Children.Add(row);
        var box = new Box(Part.Dialog, new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }) { Width = Math.Max(680, q.Width) * (K > 1 ? 1.15 : 1) };
        return new Border { Child = new Hand(box, true), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20), Effect = new System.Windows.Media.Effects.DropShadowEffect { Color = Pit, BlurRadius = 0, ShadowDepth = 11.3, Direction = 315, Opacity = 0.6 } };
    }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(14, Say(text).Also(t => t.VerticalAlignment = VerticalAlignment.Center), action != null ? Plate(action, act, icon: "undo") : IconButton("close", close, "Close", 10, false)); return new Box(Part.Toast, row) { Padding = new Thickness(24, 18, 22, 18), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16) };
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var d = new DockPanel { Background = B(Black) }; var bar = TitleBar(w, title, false); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(new Pane16(body, new Thickness(0))); return d;
    }
    public override FrameworkElement PanelFrame(UIElement body) => new Box(Part.Panel, body) { Margin = new Thickness(8), Padding = new Thickness(16, 8, 16, 14) };

    /// The dark bar along the top: plates for the window, Triage in the middle.
    internal static FrameworkElement TitleBar(Window w, string title, bool all)
    {
        var g = new Grid { Height = 32 }; g.Children.Add(new Stripes()); var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); g.Children.Add(drag);
        var mid = Ui.H(8, Sprite("icons/appmark.png", 32, 32), new Words(title, true) { Foreground = B(Ivory) }); mid.HorizontalAlignment = HorizontalAlignment.Center; mid.IsHitTestVisible = false; g.Children.Add(mid);
        Press P(string pic, Caption.Do what) { var b = new Press(what == Caption.Do.Close ? Part.CaptionClose : Part.Caption, Sprite($"art/{pic}.png", 16, 16)) { Width = 24, Height = 24, Focusable = false, VerticalAlignment = VerticalAlignment.Center, Cursor = System.Windows.Input.Cursors.Arrow }; Caption.Wire(b, w, what); return b; }
        var ends = all ? Ui.H(6, P("x-min", Caption.Do.Minimize), P("x-max", Caption.Do.Maximize), P("x-close", Caption.Do.Close)) : Ui.H(6, P("x-close", Caption.Do.Close)); ends.HorizontalAlignment = HorizontalAlignment.Right; ends.Margin = new Thickness(0, 0, 10, 0); g.Children.Add(ends); return g;
    }
    sealed class Stripes : FrameworkElement { protected override void OnRender(DrawingContext dc) { Px(dc, C(0x292163), 0, 0, ActualWidth, ActualHeight); for (var y = 0.0; y < ActualHeight - 2; y += 4) Px(dc, C(0x31296B), 0, y, ActualWidth, 2); Px(dc, Black, 0, ActualHeight - 2, ActualWidth, 2); } }
}

/// A setting: its words, and its control at the end of the line, or under them when that would leave the words no room.
sealed class Beside16 : Panel
{
    readonly FrameworkElement words; readonly FrameworkElement? control; bool under;
    public Beside16(FrameworkElement words, FrameworkElement? control) { this.words = words; this.control = control; Children.Add(words); if (control != null) Children.Add(control); }
    protected override Size MeasureOverride(Size a)
    {
        if (control == null) { words.Measure(a); return words.DesiredSize; }
        control.Measure(new Size(a.Width, double.PositiveInfinity)); var c = control.DesiredSize; under = a.Width - c.Width - 16 < 150;
        words.Measure(new Size(Math.Max(0, under ? a.Width : a.Width - c.Width - 16), double.PositiveInfinity)); var w = words.DesiredSize;
        return under ? new Size(Math.Max(w.Width, c.Width), w.Height + 6 + c.Height) : new Size(Math.Min(a.Width, w.Width + 16 + c.Width), Math.Max(w.Height, c.Height));
    }
    protected override Size ArrangeOverride(Size f)
    {
        if (control == null) { words.Arrange(new Rect(f)); return f; }
        var c = control.DesiredSize; var w = words.DesiredSize;
        if (under) { words.Arrange(new Rect(0, 0, f.Width, w.Height)); control.Arrange(new Rect(0, w.Height + 6, Math.Min(f.Width, c.Width), c.Height)); }
        else { words.Arrange(new Rect(0, 0, Math.Max(0, f.Width - c.Width - 16), f.Height)); control.Arrange(new Rect(f.Width - c.Width, (f.Height - c.Height) / 2, c.Width, c.Height)); }
        return f;
    }
}
