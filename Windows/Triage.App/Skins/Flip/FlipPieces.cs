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

public sealed partial class FlipSkin
{
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    /// 0: as wide as it needs. Less than 0: a share of the rest.
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }
    static T Gap<T>(T e, double l, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }
    static T Loose<T>(T e) where T : FrameworkElement { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; return e; }

    // MARK: Pressed things

    internal Press Btn(string text, Action act, bool main = false, string? icon = null, bool small = false)
    {
        var t = Ui.Lbl(text, small ? 12 : 13, FontWeights.Bold); return new Press(main ? Part.Main : Part.Other, icon == null ? t : Ui.H(6, main ? Printed(icon, 18) : Icon(icon, 11, null), t), act, text) { Height = HeightOf(Part.Other, small), Tag = text, VerticalAlignment = VerticalAlignment.Center, Padding = small ? new Thickness(11, 0, 11, 0) : PadOf(Part.Other) };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, icon, small);
    internal FrameworkElement Chevron() => new Sketch(12, 12, 12, new Sketch.Stroke("M4 2l4.2 4L4 10", 1.8, T.Ink));
    public override FrameworkElement Link(string text, Action act) { var t = Ui.Lbl(text, 12, FontWeights.Bold); return new Press(Part.Link, t, act, text) { Height = HeightOf(Part.Link), VerticalAlignment = VerticalAlignment.Center }.Also(p => p.Changed += s => t.TextDecorations = s.Hover ? TextDecorations.Underline : null); }
    internal Press Go(string text, Action act) => new(Part.Link, Ui.H(4, Ui.Lbl(text, 12, FontWeights.Bold), Chevron()), act, text) { Height = HeightOf(Part.Link), VerticalAlignment = VerticalAlignment.Center };
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        Panel p = wide ? new UniformGrid { Rows = 1 } : new StackPanel { Orientation = Orientation.Horizontal }; var i = 0;
        foreach (var (v, label) in items) { var on = Equals(v, current); var val = v; p.Children.Add(new Press(Part.Choice, Ui.Lbl(label, 13, FontWeights.Bold), () => pick(val), label) { On = on, Partial = i++ > 0, Height = HeightOf(Part.Choice), Padding = wide ? new Thickness(3, 0, 3, 0) : PadOf(Part.Choice) }); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return new Box(Part.ChoiceFrame, new RoundClip(8.5, p)) { HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Height = HeightOf(Part.ChoiceFrame) };
    }
    public override FrameworkElement Views(string now, Action<string> pick)
    {
        var p = Ui.H(0, new[] { ("list", "List"), ("icons", "Icons") }.Select((v, i) => (UIElement)new Press(Part.Choice, Icon(v.Item1 == "list" ? "list" : "grid", 12, null), () => pick(v.Item1), v.Item2) { On = now == v.Item1, Partial = i > 0, Width = 34, Height = 27, Padding = default, ToolTip = v.Item2 }).ToArray()); return new Box(Part.ChoiceFrame, new RoundClip(8.5, p)) { Height = 30, VerticalAlignment = VerticalAlignment.Center };
    }
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) => base.IconButton(icon, act, tip, size, on).Also(b => { if (tip == "Quick fixes and more") b.Height = 24; });
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => { s.Width = 46; s.Height = 26; });
    protected override void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var p = new Pen(B(ink), 3) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; if (partial) { dc.DrawLine(p, new Point(r.X + 6.5, r.Y + 11), new Point(r.X + 15.5, r.Y + 11)); return; }
        var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(new Point(r.X + 6, r.Y + 11.4), false, false); o.LineTo(new Point(r.X + 9.6, r.Y + 15), true, true); o.LineTo(new Point(r.X + 16.4, r.Y + 7.6), true, true); } g.Freeze(); dc.DrawGeometry(null, p, g);
    }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Say(text, 14, 8);
    public override FrameworkElement Label(string text) => Say(text, 13, 7, T.Dim);
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(8, Say(value, small ? 46 : 68, 8, line: small ? 48 : 62), Ui.V(0, Say(unit, c: T.Dim), Say(word, 14, 7)));
    /// A dark well with the pulse in it, and the number at its left.
    FrameworkElement Beating(PulseSize size, double tall, double left, Func<FrameworkElement> words)
    {
        var g = new Grid { Height = tall, ClipToBounds = true }; g.Children.Add(new Box { Part = Part.Well }); var line = Ui.Pulse(size); line.Margin = new Thickness(left, 0, 1, 0); g.Children.Add(line); g.Children.Add(new Live(words) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false }); return g;
    }

    // MARK: A page: its name in the band along the top, then what it found

    public override double PageWidth => 1180;
    /// The band: a picture, the page's name, and what goes at its right.
    internal FrameworkElement Titled(string icon, string name, UIElement? right, string? note = null)
    {
        var d = new DockPanel { Margin = new Thickness(16, 0, 12, 0) }; var i = Icon(icon, 14, null); i.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (right is FrameworkElement r) { r.VerticalAlignment = VerticalAlignment.Center; r.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } else if (note != null) { var n = Say(note, 14, c: T.Dim); n.Margin = new Thickness(16, 0, 4, 0); DockPanel.SetDock(n, Dock.Right); d.Children.Add(n); }
        d.Children.Add(Say(name, 19, 8).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1))); return new Border { Background = B(Band), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1.5), MinHeight = 42 * Grow, CornerRadius = new CornerRadius(15, 15, 0, 0), Child = d };
    }
    static FrameworkElement Under(FrameworkElement title, UIElement body) { var d = new DockPanel(); DockPanel.SetDock(title, Dock.Top); d.Children.Add(title); d.Children.Add(body); return d; }
    static string IconOf(PageSpec p) => p.Name switch { "Settings" => "settings", "Hardware" => "hardware", "Apps" => "apps", "Tools" => "tools", "Free Up Space" => "space", "Heart" => "heart", "Search" => "search", _ => Tools.All.FirstOrDefault(t => t.Title == p.Name)?.Symbol ?? "info" };
    public override FrameworkElement PageHead(PageSpec p)
    {
        var v = new StackPanel { Margin = new Thickness(0, 0, 0, 10) }; if (p.Sentence != null) v.Children.Add(Say(p.Sentence, 19, 8, wrap: true)); if (p.Note != null) v.Children.Add(Say(p.Note, c: T.Dim, wrap: true).Also(t => t.MaxWidth = 780)); return v;
    }
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings" && p.Fill && p.Body.Count == 1) return Under(Titled("settings", "Settings", null), p.Body[0]);
        // the band is one line: what doesn't fit beside the name goes under it
        var acts = p.Actions as FrameworkElement; var top = Titled(IconOf(p), p.Name, acts); var head = PageHead(p); var body = new DockPanel(); if (acts != null) body.SizeChanged += (_, e) => { if (!e.WidthChanged) return; acts.Measure(new Size(double.PositiveInfinity, 100)); var tight = acts.DesiredSize.Width > e.NewSize.Width - 60 - p.Name.Length * 12 * Grow; if (tight == (acts.Tag as string == "under")) return; Loose(acts); acts.Tag = tight ? "under" : null; if (tight) { acts.HorizontalAlignment = HorizontalAlignment.Left; acts.Margin = new Thickness(0, 0, 0, 10); ((Panel)head).Children.Insert(0, acts); } else { acts.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(acts, Dock.Right); ((DockPanel)((Border)top).Child).Children.Insert(1, acts); } };
        if (p.Fill)
        {
            body.Margin = new Thickness(18, 12, 18, 14); DockPanel.SetDock(head, Dock.Top); body.Children.Add(head); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); body.Children.Add(foot); } foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); body.Children.Add(b); } return Under(top, body);
        }
        var col = new StackPanel { MaxWidth = PageWidth, Margin = new Thickness(22, 14, 22, 18) }; col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); if (p.Foot is FrameworkElement end) { end.Margin = new Thickness(22, 0, 22, 0); var f = new Border { Child = end, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 1.5, 0, 0) }; DockPanel.SetDock(f, Dock.Bottom); body.Children.Add(f); }
        body.Children.Add(Ui.Scroller(new LeftColumn { Child = col })); return Under(top, body);
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => new Border { Child = Ui.Row(Ui.V(0, Say(title, 14, 7), Small(note, wrap: true)), button), Padding = new Thickness(0, 10, 0, 12) };
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 18, 0, 0) }; if (title.Length > 0) v.Children.Add(Heading(title)); if (note != null) v.Children.Add(Small(note, wrap: true)); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 4 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows) { var v = new StackPanel(); foreach (var r in rows) if (r != null) { if (v.Children.Count > 0) v.Children.Add(new Dotted()); v.Children.Add(r); } return v; }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, Say(title, 14, 7)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Small(sub, wrap: true)); words.VerticalAlignment = VerticalAlignment.Center; if (tone == "warn") words.Children.OfType<TextBlock>().Last().Foreground = B(T.Ink);
        var d = new DockPanel { MinHeight = 34, Margin = new Thickness(click == null ? 0 : 8, 6, click == null ? 0 : 8, 6) }; if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 12, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(14, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value) { var g = Cols(-1, -2); g.ColumnDefinitions[0].MaxWidth = 190 * Grow; g.Margin = new Thickness(0, 3, 0, 3); At(g, Small(name).Also(t => t.Margin = new Thickness(0, 0, 10, 0)), 0).VerticalAlignment = VerticalAlignment.Top; At(g, Say(value, 13, 7, wrap: true).Also(t => t.ToolTip = value), 1); return g; }

    static string Said(Reading r) => r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]} {r.Of[5..]}" : r.Id == "disk" ? $"{r.Value} free" : r.Past && r.Of.Length > 0 ? $"{r.Value}, {r.Of}" : r.Value;
    static string PicOf(string id) => id switch { "cpu" or "gpu" => "processor", "mem" => "memory", "disk" => "storage", "net" => "network", "hot" => "sensors", _ => id };
    static string Behind(Reading r) => r.Who.Replace(" is using the most", "") is var w && w != r.Who ? "Mostly " + w : r.Who;
    /// A reading: its picture and name, its bar in its own color, the number, and who's behind it.
    public override FrameworkElement Line(Reading r)
    {
        var g = Cols(32, 78 * Grow, -1, 116 * Grow, -0.95, 16); g.ColumnDefinitions[2].MaxWidth = 260; g.Height = HeightOf(Part.Line); g.Margin = new Thickness(4, 0, 4, 0); At(g, Icon(PicOf(r.Id), 14, null), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(r.Name, 14, 7), 1); At(g, new Gauge(r), 2).Margin = new Thickness(0, 0, 12, 0); At(g, Say(Said(r), 14, 7), 3); At(g, Small(Behind(r)), 4).Margin = new Thickness(0, 0, 6, 0); if (r.Open != null) At(g, Chevron(), 5);
        var say = $"{r.Name}, {$"{r.Value} {r.Of}".Trim()}. {r.Who}"; g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; if (r.Open == null) { AutomationProperties.SetName(g, say); return g; } var tip = g.ToolTip; g.ToolTip = null; return new Press(Part.Line, g, r.Open, say) { ToolTip = tip };
    }
    public override FrameworkElement SmallLine(Reading r, string value) { var g = Cols(78 * Grow, -1, 96 * Grow); g.Height = 30 * Grow; At(g, Say(r.Name), 0); At(g, new Gauge(r), 1); At(g, Say(value, 14, r.Past ? 7 : 5).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g; }
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var d = new DockPanel { Margin = new Thickness(8, 0, 4, 0) }; var i = Icon(icon, 18, null); i.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Ui.V(0, Say(title, 14, 7, line: 18), Small(note).Also(t => t.LineHeight = 16 * Look.TextScale)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Press(Part.Tile, d, open, $"{title}. {note}") { ToolTip = note, Height = 42 * Grow };
    }
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(0, Say(title, 15, 7, wrap: true)); if (text.Length > 0) v.Children.Add(Small(text, wrap: true).Also(t => t.MaxWidth = 560)); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 10, 0, 0); v.Children.Add(b); } var d = new DockPanel { Margin = new Thickness(4, 18, 0, 18) }; var i = Icon(icon, 40, null); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 0, 16, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(v); return d;
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var d = new DockPanel(); var i = Icon("warning", 26, null); i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); if (button is FrameworkElement b) { b.VerticalAlignment = VerticalAlignment.Center; b.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); } var v = Ui.V(0, Say(what, 14, 7, wrap: true)); if (then.Length > 0) v.Children.Add(Say(then, 13, wrap: true)); v.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(v);
        return new Border { Background = B(More("trouble", C(0xFFE1DC))), BorderBrush = B(T.Ink), BorderThickness = new Thickness(1.5), CornerRadius = new CornerRadius(12), Padding = new Thickness(14, 8, 12, 8), Margin = new Thickness(0, 8, 0, 8), Child = d };
    }
    public override FrameworkElement NeedRow(Need n)
    {
        var d = new DockPanel(); var i = Icon(n.Icon, 26, null); i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); var b = Ui.H(8); if (n.Later != null) b.Children.Add(Btn("Not Now", n.Later)); b.Children.Add(Btn(n.Button, n.Act, true)); b.Margin = new Thickness(12, 0, 0, 0); b.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); d.Children.Add(Ui.V(0, Say(n.Title, 14, 7, wrap: true, line: 18), Say(n.Detail, 13, wrap: true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Box(Part.Need, d) { MinHeight = 48 };
    }
    public override FrameworkElement Act(HomeAction a, bool narrow) { Press p = null!; p = Btn(a.Title, () => a.Act(p), false, a.Icon); p.ToolTip = a.Caption; return p; }
    static Col[] Fitted(Col[] cols) => cols.Select(c => c.SortKey == "date" ? c with { Width = 104 } : c.SortKey == "size" && c.Width < 96 ? c with { Width = 80 } : c).ToArray();
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort) { var h = base.TableHead(Fitted(cols), sortKey, ascending, sort); if (h is Border b) { b.BorderBrush = B(T.Ink); b.BorderThickness = new Thickness(0, 0, 0, 1.5); Table.NamesFirst((Grid)b.Child, Fitted(cols), 166); } return h; }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) => base.TableRow(Fitted(cols), cells, on, false).Also(r => Table.NamesFirst((Grid)r.Child, Fitted(cols), 150));

    // MARK: Questions stand on the screen; the plastic stays bright and the lit keys go dark

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel { Margin = new Thickness(18, 12, 18, 18) };
        foreach (var (r, i) in q.Rows.Select((r, i) => (r, i))) { var d = new DockPanel { MinHeight = 34 * Grow, Margin = new Thickness(0, 3, 0, 3) }; if (r.Icon.Length > 0) { var pic = Icon(r.Icon, 14, null); pic.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(pic, Dock.Left); d.Children.Add(pic); } if (r.Amount.Length > 0) { var a = Say(r.Amount, 14, 7); a.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } d.Children.Add(Ui.V(0, Say(r.Name, 14, 7, wrap: true), r.Detail.Length > 0 ? Small(r.Detail, wrap: true) : null!).Also(x => x.VerticalAlignment = VerticalAlignment.Center)); v.Children.Add(d); }
        if (q.Rows.Count > 0) v.Children.Add(new Dotted(4, 10)); if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 0, 0, 8) }); if (q.Text.Length > 0) v.Children.Add(Say(q.Text, 14, wrap: true)); var foot = Ui.H(12, q.Buttons.Select(b => (UIElement)Btn(b.label, () => done(b.id), b.main).Also(x => { if (q.Danger ? b.id == "no" : b.main) x.Name = "MainButton"; })).ToArray()); foot.HorizontalAlignment = HorizontalAlignment.Right; foot.Margin = new Thickness(0, 16, 0, 0); v.Children.Add(foot);
        var name = Say(q.Title, 19, 8, wrap: true); var head = new DockPanel { Margin = new Thickness(16, 8, 16, 8) }; var icon = Icon(q.Icon, 14, null); icon.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(icon, Dock.Left); head.Children.Add(icon); head.Children.Add(name); var top = new Border { Background = B(Band), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1.5), CornerRadius = new CornerRadius(14.5, 14.5, 0, 0), Child = head, Margin = new Thickness(1.5, 1.5, 1.5, 0) };
        var box = new Box(Part.Dialog, Under(top, new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false })) { Width = Math.Max(510, q.Width) * Math.Min(1.2, Grow), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(12) };
        var shade = new Border { Background = B(C(0x261254), 0.4), CornerRadius = new CornerRadius(15) }; var g = new Grid { Children = { shade, box } }; g.Loaded += (_, _) => { if (Window.GetWindow(g) is Shell && View is { } s) { g.Margin = s.Screen; s.Dark(true); } else shade.Background = null; }; g.Unloaded += (_, _) => View?.Dark(false); return g;
    }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(14, Say(text, c: T.Bg)); var b = action != null ? Btn(action, act, true, small: true) : IconButton("close", close, "Close", 10, false); row.Children.Add(b); var s = View?.Screen ?? new Thickness(171, 0, 21, 130); return new Box(Part.Toast, row) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(s.Left + 12, 0, s.Right + 12, s.Bottom + 12) };
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        w.Background = B(Tint); var bar = new Grid { Height = 40 }; var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag); bar.Children.Add(Say(title, 15, 8, OnPlastic).Also(t => { t.Margin = new Thickness(18, 0, 60, 0); t.IsHitTestVisible = false; })); bar.Children.Add(Cap(w, Caption.Do.Close).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.Margin = new Thickness(0, 0, 14, 0); }));
        var screen = new Border { Background = B(T.Bg), BorderBrush = B(Glass), BorderThickness = new Thickness(5), CornerRadius = new CornerRadius(14), Margin = new Thickness(11, 0, 11, 11), Child = body }; var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(screen); return new Grid { Children = { new Plastic(this, false, 0, new CornerRadius(38, 38, 46, 46)), d } };
    }
    public override FrameworkElement PanelFrame(UIElement body)
    {
        var screen = new Border { Background = B(T.Bg), BorderBrush = B(Glass), BorderThickness = new Thickness(5), CornerRadius = new CornerRadius(19), Margin = new Thickness(12), Child = body }; return new Grid { Margin = new Thickness(14), Children = { new Plastic(this, false, 0, new CornerRadius(28)), screen } };
    }
}
