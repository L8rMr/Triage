using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;

namespace Triage.App;

public sealed partial class DaybookSkin
{
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    /// 0: as wide as it needs. Less than 0: a share of the rest.
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }
    FrameworkElement Ruled(UIElement e) => new Border { Child = e, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1) };
    static T Gap<T>(T e, double l, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }

    // MARK: The open book

    /// Where one page ends and the next begins: the paper falls into the fold.
    internal sealed class Fold : FrameworkElement
    {
        public Fold() { Width = 80; HorizontalAlignment = HorizontalAlignment.Center; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc)
        {
            if (Current is not DaybookSkin k) return; var c = k.Shade2; var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) };
            foreach (var (at, a) in new[] { (0.0, 0.0), (0.34, 0.06), (0.494, 0.2), (0.5, 0.36), (0.508, 0.12), (0.64, 0.045), (1, 0) }) b.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(255 * a), c.R, c.G, c.B), at)); b.Freeze(); dc.DrawRectangle(b, null, new Rect(RenderSize));
        }
    }
    /// Under this the book folds to one page.
    internal static double FoldAt => 980 * Grow;
    /// Two pages, or one when there's no room for both. `wide` gets both pages side by side; narrow puts the right one under the left.
    static UIElement Book(Func<UIElement> left, Func<UIElement> right, bool ownLeft = false, bool ownRight = false) => new Adapt(narrow =>
    {
        if (narrow) { var v = new StackPanel(); v.Children.Add(left()); v.Children.Add(right()); if (ownLeft || ownRight) foreach (FrameworkElement e in v.Children) if (e is not ScrollViewer) e.MinHeight = 0; return Leaf(v); }
        var g = Cols(-1, -1); At(g, ownLeft ? Pad(left()) : Leaf(left(), true), 0); At(g, ownRight ? Pad(right()) : Leaf(right()), 1); var f = At(g, new Fold(), 0); Grid.SetColumnSpan(f, 2); Panel.SetZIndex(f, -1); return g;
    }, FoldAt);
    static readonly Thickness Margins = new(40, 28, 40, 20);
    static FrameworkElement Pad(UIElement e) => new Border { Child = e, Padding = Margins };
    /// `inner`: a left page keeps its scroll bar out of the fold.
    static ScrollViewer Leaf(UIElement e, bool inner = false) => Ui.Scroller(new Border { Child = e, Padding = inner ? new Thickness(40, 28, 20, 20) : Margins }).Also(s => { if (inner) s.Margin = new Thickness(0, 0, 20, 0); });

    // MARK: Pressed things

    internal Press Btn(string text, Action act, bool main = false, string? icon = null, bool small = false)
    {
        var t = Ui.Lbl(text, 12, FontWeights.Bold); return new Press(main ? Part.Main : Part.Other, icon == null ? t : Ui.H(7, Icon(icon, 11, null), t), act, text) { Height = HeightOf(Part.Other, small), Tag = text, VerticalAlignment = VerticalAlignment.Center, Padding = small ? new Thickness(12, 0, 12, 0) : PadOf(Part.Other) };
    }
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => Btn(text, act, main, icon, small);
    internal Press Go(string text, Action act) => new(Part.Link, Ui.H(3, Ui.Lbl(text, 12, FontWeights.Bold), Chevron(Yours)), act, text) { Height = HeightOf(Part.Link), VerticalAlignment = VerticalAlignment.Center };
    internal FrameworkElement Chevron(Color? c = null) => new Sketch(12, 12, 12, new Sketch.Stroke("M4 2l4.2 4L4 10", 1.5, c ?? T.Ink));
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        Panel p = wide ? new UniformGrid { Rows = 1 } : new StackPanel { Orientation = Orientation.Horizontal }; var i = 0;
        foreach (var (v, label) in items) { var on = Equals(v, current); var val = v; p.Children.Add(new Press(Part.Choice, Ui.Lbl(label, 12, on ? FontWeights.Bold : FontWeights.Medium), () => pick(val), label) { On = on, Partial = i++ > 0, Height = HeightOf(Part.Choice), Padding = wide ? new Thickness(3, 0, 3, 0) : PadOf(Part.Choice) }); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); return new Box(Part.ChoiceFrame, new RoundClip(6.8, p)) { HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Height = HeightOf(Part.ChoiceFrame) };
    }
    public override FrameworkElement Views(string now, Action<string> pick) => Ui.H(0, new[] { ("list", "List"), ("icons", "Icons") }.Select(v => (UIElement)new Press(Part.Icon, Icon(v.Item1 == "list" ? "list" : "grid", 13, null), () => pick(v.Item1), v.Item2) { On = now == v.Item1, Width = 30, Height = 30, ToolTip = v.Item2 }).ToArray());
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => { s.Width = 44; s.Height = 24; });

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Taped(text);
    public override FrameworkElement Label(string text) => Say(text, 13, true, T.Dim);
    public override FrameworkElement Tag(string text, string tone) => new Box(Part.Tag, Say(text, 12, false, tone == "warn" ? T.Accent : T.Ink)) { Height = HeightOf(Part.Tag), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(14, Big(value, Plum, small ? 60 : 80), Say($"{unit}, {word}", 19, face: News, line: 22, weight: FontWeights.Medium));
    internal FrameworkElement Bpm(string under) => new Live(() => Ui.H(14, Big($"{Vitals.Bpm:0}", Plum), Ui.V(0, Say($"bpm, {Vitals.Word}", 19, face: News, weight: FontWeights.Medium, line: 22), Say(under.Length > 0 ? under : $"Processor {Vitals.Snap.Cpu:0}%{(Vitals.Degrees is double d ? $", {d:0} °C" : "")}", 13, c: T.Dim, line: 20))).Also(h => h.Height = 60 * Grow));

    // MARK: A page

    public override double PageWidth => 1400;
    TextBlock Title(string s, double size = 34) => Say(s, size, face: News, weight: FontWeights.Normal, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1));
    public override FrameworkElement PageHead(PageSpec p)
    {
        var v = Ui.V(0, Title(p.Sentence != null ? p.Name : p.Name)); if (p.Sentence != null) v.Children.Add(Say(p.Sentence, 19, face: News, weight: FontWeights.Medium, wrap: true)); if (p.Note != null) v.Children.Add(Say(p.Note, 14, c: T.Dim, wrap: true).Also(t => { t.MaxWidth = 720; t.Margin = new Thickness(0, 4, 0, 0); }));
        var d = new DockPanel { Margin = new Thickness(0, 0, 0, 14) }; if (p.Actions is FrameworkElement a) { a.VerticalAlignment = VerticalAlignment.Top; a.Margin = new Thickness(20, 6, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } d.Children.Add(v); return d;
    }
    /// Pages that read well as a spread. The rest (tables, maps, the editor) get one wide sheet.
    static readonly HashSet<string> spreads = new() { "Hardware", "Health History", "Startup Items", "Browser Cleanup", "Crash History", "Camera and Mic", "Temperatures and Fans", "Drive Health", "Wi-Fi", "Sound Mixer", "Game Overlay", "Alerts", "Clipboard" };
    static readonly string[] stems = { "olive", "lavender", "fern", "camellia", "ginkgo", "poppy", "cornflower" };
    bool Drawings => IsOn("drawings");
    public override UIElement Page(PageSpec p)
    {
        if (p.Name == "Settings" && p.Fill && p.Body.Count == 1) return p.Body[0];
        if (p.Fill)
        {
            var f = new DockPanel(); var h = PageHead(p); DockPanel.SetDock(h, Dock.Top); f.Children.Add(h); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); f.Children.Add(foot); } foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); f.Children.Add(b); } return Pad(f);
        }
        if (spreads.Contains(p.Name)) return new Spread(this, p);
        var col = new StackPanel(); col.Children.Add(PageHead(p)); foreach (var b in p.Body) col.Children.Add(b); if (p.Foot is not FrameworkElement end) return Leaf(col); var d = new DockPanel(); DockPanel.SetDock(end, Dock.Bottom); end.Margin = new Thickness(40, 0, 40, 0); d.Children.Add(end); d.Children.Add(Leaf(col)); return d;
    }
    /// A page's parts over two pages: they go on the left until it's full, and the rest on the right. One part alone goes on the right, where there's room.
    sealed class Spread : Grid
    {
        readonly StackPanel left = new(), right = new(); readonly List<FrameworkElement> parts; readonly FrameworkElement head; readonly FrameworkElement? foot; readonly ScrollViewer one, two; readonly Fold fold = new(); readonly Image? stem; int at = -1; bool narrow;
        public Spread(DaybookSkin k, PageSpec p)
        {
            // what the page's buttons are for reads better under its words, on a page this narrow
            var actions = p.Actions as FrameworkElement; p.Actions = null; head = k.PageHead(p); if (actions != null) { actions.HorizontalAlignment = HorizontalAlignment.Left; actions.Margin = new Thickness(0, 0, 0, 10); head = Ui.V(0, head, new Border { Child = actions }); }
            parts = p.Body.OfType<FrameworkElement>().ToList(); foot = p.Foot as FrameworkElement; ColumnDefinitions.Add(new ColumnDefinition()); ColumnDefinitions.Add(new ColumnDefinition()); SetColumnSpan(fold, 2); Children.Add(fold);
            stem = k.Drawings ? Pressed(stems[Pick(p.Name, stems.Length)], 150).Also(i => { i.HorizontalAlignment = HorizontalAlignment.Right; i.VerticalAlignment = VerticalAlignment.Bottom; i.Margin = new Thickness(0, 0, 60, 6); }) : null; if (stem != null) Children.Add(stem);
            one = Leaf(left); two = Leaf(right); SetColumn(two, 1); Children.Add(one); Children.Add(two); left.Children.Add(head); foreach (var e in parts) right.Children.Add(e); if (foot != null) left.Children.Add(foot);
            SizeChanged += (_, _) => Lay(); Loaded += (_, _) => Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, Lay);
        }
        void Lay()
        {
            if (ActualWidth < 10) return; var slim = ActualWidth < FoldAt; var n = 0;
            if (slim) n = parts.Count;
            else if (parts.Count > 1)
            {
                var w = ActualWidth / 2 - 80; double Tall(FrameworkElement e) { e.Measure(new Size(w, double.PositiveInfinity)); return e.DesiredSize.Height; }
                var tall = parts.Select(Tall).ToList(); var used = Tall(head) + (foot != null ? Tall(foot) : 0) + 48; while (n < parts.Count - 1 && used + tall[n] <= ActualHeight) used += tall[n++];
                foreach (var e in parts) e.InvalidateMeasure(); head.InvalidateMeasure();
            }
            if (n == at && slim == narrow) return; at = n; narrow = slim; left.Children.Clear(); right.Children.Clear(); left.Children.Add(head); for (var i = 0; i < parts.Count; i++) (i < n ? left : right).Children.Add(parts[i]); if (foot != null) left.Children.Add(foot);
            two.Visibility = fold.Visibility = slim ? Visibility.Collapsed : Visibility.Visible; SetColumnSpan(one, slim ? 2 : 1); if (stem != null) stem.Visibility = !slim && n == 0 && foot == null ? Visibility.Visible : Visibility.Collapsed;
        }
    }
    public override FrameworkElement Foot(string title, string note, UIElement? button) => Ui.Row(Ui.V(0, Say(title, 19, face: News, weight: FontWeights.Medium), Say(note, 13, c: T.Dim, wrap: true)), button).Also(r => r.Margin = new Thickness(0, 14, 0, 16));
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 20, 0, 0) }; if (title.Length > 0) v.Children.Add(Taped(title)); if (note != null) v.Children.Add(Say(note, 13, c: T.Dim, wrap: true).Also(t => t.Margin = new Thickness(0, 6, 0, 0))); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 6 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows) { var v = new StackPanel(); foreach (var r in rows) if (r != null) v.Children.Add(Ruled(r)); return v; }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, Say(title, 14, true)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Say(sub, 13, c: tone == "warn" ? T.Accent : T.Dim, wrap: true)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 36, Margin = new Thickness(0, 6, 0, 6) }; if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 12, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(12, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value) { var g = Cols(-1, -2); g.ColumnDefinitions[0].MaxWidth = 180 * Grow; At(g, Say(name, 13, c: T.Dim).Also(t => t.Margin = new Thickness(0, 0, 10, 0)), 0).VerticalAlignment = VerticalAlignment.Top; At(g, Say(value, 13, wrap: true).Also(t => t.ToolTip = value), 1); return Ruled(Gap(g, 0, 5, 0, 5)); }

    static string Said(Reading r) => r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]}" : r.Value;
    static string Rest(Reading r) => r.Of.StartsWith("used of") ? $" {r.Of[5..]}" : r.Of.Length > 0 ? " " + r.Of : "";
    static string PicOf(string id) => id switch { "cpu" or "gpu" => "processor", "mem" => "memory", "disk" => "storage", "net" => "network", "hot" => "sensors", _ => id };
    /// A reading: its picture and name, a row of circles colored in, the number over who's behind it.
    public override FrameworkElement Line(Reading r)
    {
        var g = Cols(29, 75 * Grow, 160, -1, 16); g.Height = HeightOf(Part.Line) - 1; At(g, Icon(PicOf(r.Id), 14, null), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(r.Name), 1); At(g, new Dots20(r, 14), 2); At(g, Ui.V(0, Lead(Said(r), Rest(r), 14), Say(r.Who, 12, c: T.Dim)).Also(v => v.VerticalAlignment = VerticalAlignment.Center), 3).Margin = new Thickness(4, 0, 4, 0); if (r.Open != null) At(g, Chevron(), 4);
        var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}"; g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; if (r.Open == null) { AutomationProperties.SetName(g, say); return g; } var tip = g.ToolTip; g.ToolTip = null; return new Press(Part.Line, g, r.Open, say) { ToolTip = tip };
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = Cols(70 * Grow, 110, -1); g.Height = 30 * Grow; At(g, Say(r.Name, 13), 0); At(g, new Dots20(r, 10), 1); At(g, Say(value, 13, r.Past).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var d = new DockPanel(); var i = Icon(icon, 20, null); i.Margin = new Thickness(0, 0, 11, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); d.Children.Add(Ui.V(0, Say(title, 14, true, line: 18), Say(note, 12, c: T.Dim)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Press(Part.Tile, d, open, $"{title}. {note}") { ToolTip = note };
    }
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button) => Notice(Pressed(new[] { "sticker-pot", "sticker-cup", "sticker-env", "sticker-candle" }[Pick(title, 4)], 64), title, text, button);
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => Notice(Pressed("sticker-roll", 54), what, then, button);
    FrameworkElement Notice(FrameworkElement pic, string title, string text, UIElement? button)
    {
        var v = Ui.V(2, Say(title, 19, face: News, weight: FontWeights.Medium, wrap: true)); if (text.Length > 0) v.Children.Add(Say(text, 14, c: T.Dim, wrap: true).Also(t => t.MaxWidth = 460)); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 10, 0, 0); v.Children.Add(b); } v.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { Margin = new Thickness(4, 22, 0, 22) }; pic.Margin = new Thickness(0, 0, 26, 0); pic.VerticalAlignment = VerticalAlignment.Top; if (Drawings) { DockPanel.SetDock(pic, Dock.Left); d.Children.Add(pic); } d.Children.Add(v); return d;
    }
    /// A to-do. The box opens the question, and is ticked by answering it.
    public override FrameworkElement NeedRow(Need n)
    {
        var d = new DockPanel { MinHeight = 60 }; var t = (FrameworkElement)Tick(false, false, 20, n.Act, n.Title); t.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t);
        var b = Ui.H(8); if (n.Later != null) b.Children.Add(Btn("Not Now", n.Later)); b.Children.Add(Btn(n.Button, n.Act, true)); b.Margin = new Thickness(12, 0, 0, 0); b.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); d.Children.Add(Ui.V(0, Say(n.Title, 14, true, wrap: true), Say(n.Detail, 13, c: T.Dim, wrap: true)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return d;
    }
    public override FrameworkElement Act(HomeAction a, bool narrow)
    {
        if (narrow) { Press q = null!; var row = new DockPanel { Height = 43 * Grow }; var i = Icon(a.Icon, 20, null); i.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); row.Children.Add(i); var c = Chevron(); DockPanel.SetDock(c, Dock.Right); row.Children.Add(c); row.Children.Add(Say(a.Title)); q = new Press(Part.Line, row, () => a.Act(q), $"{a.Title}. {a.Caption}") { ToolTip = a.Caption }; return Ruled(q); }
        var disc = new Border { Width = 50, Height = 50, CornerRadius = new CornerRadius(25), BorderThickness = new Thickness(1.2), BorderBrush = B(Edge), Background = B(T.Surface), Child = Icon(a.Icon, 24, null) }; var under = new Border { Width = 50, Height = 50, CornerRadius = new CornerRadius(25), Background = B(Shade2, 0.18), Margin = new Thickness(0, 1.5, 0, -1.5) };
        Press p = null!; p = new Press(Part.Act, Ui.V(5, new Grid { Children = { under, disc }, HorizontalAlignment = HorizontalAlignment.Center }, Say(a.Title, 13).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)), () => a.Act(p), $"{a.Title}. {a.Caption}") { ToolTip = a.Caption }; p.Changed += s => disc.Background = B(s.Down ? High : s.Hover ? High2 : T.Surface); return p;
    }
    static Col[] Narrower(Col[] cols) => cols.Select(c => c.SortKey == "date" ? c with { Width = 98 } : c.SortKey == "size" && c.Width < 96 ? c with { Width = 78 } : c).ToArray();
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort) { var h = base.TableHead(Narrower(cols), sortKey, ascending, sort); if (h is Border b) { b.BorderBrush = B(Edge); b.BorderThickness = new Thickness(0, 0, 0, 1.2); b.Margin = new Thickness(8, 0, 8, 0); b.Padding = default; ((Grid)b.Child).Margin = new Thickness(-6, 0, -6, 0); Table.NamesFirst((Grid)b.Child, Narrower(cols), 164); } return h; }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) => base.TableRow(Narrower(cols), cells, on, false).Also(r => Table.NamesFirst((Grid)r.Child, Narrower(cols), 150));

    // MARK: Slips

    static Effect Soft(double blur, double depth, double o) { var e = new DropShadowEffect { Color = ((DaybookSkin)Current).Shade2, BlurRadius = blur, ShadowDepth = depth, Direction = 270, Opacity = o, RenderingBias = RenderingBias.Performance }; e.Freeze(); return e; }
    protected override void Float(FrameworkElement e) { if (e is Box) e.Effect = Soft(40, 14, 0.4); }
    /// A slip taped over the right page, so the left one can still be read.
    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel(); v.Children.Add(Title(q.Title, 28).Also(t => { t.LineHeight = 34 * Look.TextScale; t.Margin = new Thickness(0, 0, 0, 10); }));
        foreach (var r in q.Rows) { var tick = (FrameworkElement)Tick(true, false, 20, null, null); tick.Margin = new Thickness(0, 0, 12, 0); var d = new DockPanel { Margin = new Thickness(0, 7, 0, 7) }; DockPanel.SetDock(tick, Dock.Left); d.Children.Add(tick); if (r.Amount.Length > 0) { var a = Say(r.Amount, 14, true); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); } d.Children.Add(Ui.V(0, Say(r.Name, 14, wrap: true), r.Detail.Length > 0 ? Say(r.Detail, 12, c: T.Dim, wrap: true) : null!)); v.Children.Add(Ruled(d)); }
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 8, 0, 0) }); if (q.Text.Length > 0) v.Children.Add(Say(q.Text, 14, wrap: true).Also(t => t.Margin = new Thickness(0, q.Rows.Count > 0 ? 14 : 0, 0, 0))); var buttons = DialogButtons(q, done); buttons.Margin = new Thickness(0, 22, 0, 0); v.Children.Add(buttons);
        var box = new Box(Part.Dialog, new ScrollViewer { Content = new Border { Child = v, Padding = new Thickness(4, 6, 4, 4) }, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }) { Padding = new Thickness(28, 28, 28, 22), Width = Math.Max(404, q.Width - 20) * Math.Min(1.3, Grow), Effect = Soft(40, 14, 0.4), VerticalAlignment = VerticalAlignment.Center };
        var tape = new Tape(Tab("Home"), 0, -1.6) { Width = 96, Height = 24, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, -12, 0, 0) }; var g = new Grid { Children = { box, tape }, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) };
        // over the middle of the right page, when there is one
        void Place() { if (VisualTreeHelper.GetParent(g) is not FrameworkElement on) return; var book = Math.Min(1400, on.ActualWidth - 138); if (book < FoldAt) { g.HorizontalAlignment = HorizontalAlignment.Center; g.Margin = new Thickness(20); return; } var x = (on.ActualWidth - book - 138) / 2 + 10 + book * 0.75 - box.Width / 2; g.HorizontalAlignment = HorizontalAlignment.Left; g.Margin = new Thickness(Math.Max(20, Math.Min(x, on.ActualWidth - box.Width - 20)), 20, 0, 20); }
        g.Loaded += (_, _) => { Place(); if (VisualTreeHelper.GetParent(g) is FrameworkElement on) on.SizeChanged += (_, _) => Place(); }; return g;
    }
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done) => Ui.H(12, q.Buttons.Select(b => (UIElement)Btn(b.label, () => done(b.id), b.main).Also(x => { if (q.Danger ? b.id is "no" : b.main) x.Name = "MainButton"; })).ToArray()).Also(h => h.HorizontalAlignment = HorizontalAlignment.Right);
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(12, Icon(text.Contains("Recycle Bin") ? "trash" : "ok", 14, null), Say(text)); row.Children.Add(action != null ? new Press(Part.Link, Ui.Lbl(action, 12, FontWeights.Bold), act, action) { Height = 28, Padding = new Thickness(18, 0, 0, 0) } : IconButton("close", close, "Close", 10, false)); return new Box(Part.Toast, row) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16, 16, 128, 28), Effect = Soft(40, 14, 0.4) };
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 42 }; bar.Children.Add(new Box { Part = Part.Side }); var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag); bar.Children.Add(Say(title, 14, true, OnCover).Also(t => { t.Margin = new Thickness(20, 0, 60, 0); t.IsHitTestVisible = false; })); bar.Children.Add(Cap(w, Caption.Do.Close, 42).Also(b => b.HorizontalAlignment = HorizontalAlignment.Right));
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(new Grid { Children = { new Box { Part = Part.Page }, body } }); return d;
    }
    internal static Press Cap(Window w, Caption.Do what, double tall)
    {
        var path = what switch { Caption.Do.Close => "M1.5 1.5l9 9M10.5 1.5l-9 9", Caption.Do.Minimize => "M1 6.5h10", _ => w.WindowState == WindowState.Maximized ? "M1.5 3.5h7v7h-7zM3.5 3.5v-2h7v7h-2" : "M1.5 1.5h9v9h-9z" };
        var b = new Press(what == Caption.Do.Close ? Part.CaptionClose : Part.Caption, new Sketch(12, 12, 12, new Sketch.Stroke(path, 1.4))) { Width = 44, Height = tall, Focusable = false, Cursor = Cursors.Arrow }; Caption.Wire(b, w, what); return b;
    }
    public override FrameworkElement PanelFrame(UIElement body) => new Box(Part.Panel, body) { Margin = new Thickness(18), Padding = new Thickness(0, 4, 0, 4), Effect = Soft(24, 6, 0.4) };
}
