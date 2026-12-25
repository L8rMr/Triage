using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// A bevel around something. No bevel: the etched line of a group.
sealed class Frame95 : Decorator
{
    readonly Bevel? bevel; public Brush? Fill; public Thickness Padding;
    public Frame95(Bevel? bevel, UIElement? child) { this.bevel = bevel; Child = child!; SnapsToDevicePixels = true; }
    double Two => bevel is null ? 0 : (bevel == Bevel.Status ? 1 : 2) * ((Skin.Current as Win95Skin)?.One ?? 1);
    protected override Size MeasureOverride(Size a)
    {
        double e = Two, w = Padding.Left + Padding.Right + 2 * e, h = Padding.Top + Padding.Bottom + 2 * e; if (Child == null) return new Size(w, h);
        Child.Measure(new Size(Math.Max(0, a.Width - w), Math.Max(0, a.Height - h))); return new Size(Child.DesiredSize.Width + w, Child.DesiredSize.Height + h);
    }
    protected override Size ArrangeOverride(Size f)
    {
        var e = Two; Child?.Arrange(new Rect(Padding.Left + e, Padding.Top + e, Math.Max(0, f.Width - Padding.Left - Padding.Right - 2 * e), Math.Max(0, f.Height - Padding.Top - Padding.Bottom - 2 * e))); return f;
    }
    protected override void OnRender(DrawingContext dc) { if (Skin.Current is not Win95Skin s) return; if (bevel is { } b) s.Edge(dc, new Rect(RenderSize), b, Fill); else s.Etched(dc, new Rect(RenderSize)); }
}

/// The heads of a list. Told apart so a page can put its rows in the same white well.
sealed class Head95 : Decorator
{
    // a page may leave room at the end for its own scroll bar; in a well there isn't any to leave
    public Head95() { Loaded += (_, _) => { if (Margin.Right == 8) Margin = default; if (Parent is StackPanel p && p.Children.IndexOf(this) < p.Children.Count - 1) (Skin.Current as Win95Skin)?.Gather(p); }; }
}
/// Words under a chart, each where it belongs: the first at the start, the last at the end, the rest centered on their place.
sealed class Marks95 : Panel
{
    protected override Size MeasureOverride(Size a) { double h = 0; foreach (UIElement e in Children) { e.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity)); h = Math.Max(h, e.DesiredSize.Height); } return new Size(0, h); }
    protected override Size ArrangeOverride(Size f)
    {
        var n = Children.Count; for (var i = 0; i < n; i++) { var w = Children[i].DesiredSize.Width; var k = n < 2 ? 0 : i / (double)(n - 1); Children[i].Arrange(new Rect(Math.Round(Math.Max(0, i == 0 ? 0 : i == n - 1 ? f.Width - w : f.Width * k - w / 2)), 0, w, f.Height)); }
        return f;
    }
}
sealed class HeadPress : ButtonBase
{
    readonly Frame95 up, down;
    public HeadPress(FrameworkElement words, Action act, string name)
    {
        Focusable = false; Template = null; Background = Brushes.Transparent; up = new Frame95(Bevel.Button, words); down = new Frame95(Bevel.Pressed, null); AddVisualChild(up); AddVisualChild(down); down.Opacity = 0;
        Click += (_, _) => act(); System.Windows.Automation.AutomationProperties.SetName(this, name);
    }
    protected override void OnIsPressedChanged(DependencyPropertyChangedEventArgs e) { base.OnIsPressedChanged(e); down.Opacity = IsPressed ? 1 : 0; }
    protected override int VisualChildrenCount => up == null ? 0 : 2;
    protected override Visual GetVisualChild(int i) => i == 0 ? up : down;
    protected override Size MeasureOverride(Size a) { up.Measure(a); down.Measure(a); return up.DesiredSize; }
    protected override Size ArrangeOverride(Size f) { up.Arrange(new Rect(f)); down.Arrange(new Rect(f)); return f; }
}

/// A name that turns navy when it's picked, with a dotted yellow edge; nothing else in its row changes.
sealed class Name95 : Decorator
{
    bool on; readonly Thickness pad; readonly Brush fill = W95.Navy; readonly Color dots = W95.FocusOnNavy;
    public Name95(Thickness pad, Brush fill, Color dots) { this.pad = pad; this.fill = fill; this.dots = dots; }
    /// `low`: a row down, as in a list; in the tree the words sit higher.
    public Name95(bool low = true) => pad = low ? new(2, 2, 3, 1) : new(2, 1, 3, 2);
    public bool On { get => on; set { if (on == value) return; on = value; Ink(Child); InvalidateVisual(); } }
    readonly Dictionary<TextBlock, object> was = new();
    void Ink(object? o)
    {
        if (o is TextBlock t) { if (on) { was[t] = t.ReadLocalValue(TextBlock.ForegroundProperty); t.Foreground = W95.Hi; } else if (was.Remove(t, out var v)) { if (v == DependencyProperty.UnsetValue) t.ClearValue(TextBlock.ForegroundProperty); else t.SetValue(TextBlock.ForegroundProperty, v); } }
        else if (o is Panel p) foreach (var c in p.Children) Ink(c); else if (o is Decorator d) Ink(d.Child);
    }
    protected override Size MeasureOverride(Size a) { double w = pad.Left + pad.Right, h = pad.Top + pad.Bottom; if (Child == null) return default; Child.Measure(new Size(Math.Max(0, a.Width - w), Math.Max(0, a.Height - h))); return new Size(Child.DesiredSize.Width + w, Child.DesiredSize.Height + h); }
    protected override Size ArrangeOverride(Size f) { Child?.Arrange(new Rect(pad.Left, pad.Top, Math.Max(0, f.Width - pad.Left - pad.Right), Math.Max(0, f.Height - pad.Top - pad.Bottom))); return f; }
    protected override void OnRender(DrawingContext dc)
    {
        if (!on) return; var k = Px.Scale;
        var p = new Px(dc, k); var r = p.S(new Rect(RenderSize)); p.Fill(fill, r); p.Dotted(r, Px.Check(dots, Colors.Transparent, k));
    }
}

/// A gray line and a white one: between things.
public sealed class Rule95 : FrameworkElement
{
    double One => (Skin.Current as Win95Skin)?.One ?? 1;
    public Rule95() { SnapsToDevicePixels = true; }
    protected override Size MeasureOverride(Size a) => new(0, 2 * One);
    protected override void OnRender(DrawingContext dc) { var o = One; dc.DrawRectangle(W95.Shadow, null, new Rect(0, 0, ActualWidth, o)); dc.DrawRectangle(W95.Hi, null, new Rect(0, o, ActualWidth, o)); }
}

/// The small drawn parts of Windows' own controls, by name, for the templates.
public sealed class Part95 : FrameworkElement
{
    public static readonly DependencyProperty ForegroundProperty = System.Windows.Documents.TextElement.ForegroundProperty.AddOwner(typeof(Part95), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    public string Kind { get; set; } = "";
    public Part95() { IsHitTestVisible = false; SnapsToDevicePixels = true; VerticalAlignment = VerticalAlignment.Stretch; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor); }
    protected override void OnRender(DrawingContext dc)
    {
        if (Skin.Current is not Win95Skin s) return; var r = new Rect(RenderSize); var ink = (Brush)GetValue(ForegroundProperty); var p = new Px(dc, s.At);
        switch (Kind)
        {
            case "dither": dc.DrawRectangle(s.Dither, null, r); break;
            case "groove":
                s.Edge(dc, new Rect(0, 9, r.Width, 4), Bevel.Field, W95.Dark); var n = 11; if (TemplatedParent is Slider { IsSnapToTickEnabled: true, TickFrequency: > 0 } q) n = Math.Clamp((int)Math.Round((q.Maximum - q.Minimum) / q.TickFrequency) + 1, 2, 21);
                for (var i = 0; i < n; i++) p.Fill(W95.Dark, p.S(5 + i * (r.Width - 11) / (n - 1)), p.S(24), s.One, p.S(4)); break;
            default: s.Dots(dc, Kind switch { "up" => W95.Up, "down" => W95.Down, "left" => W95.Left, "right" => W95.Right, _ => W95.Tick }, ink, r); break;
        }
    }
}

/// A black screen with a dotted green grid. The grid is its own picture, so the moving line never draws it again.
sealed class Scope95 : Decorator
{
    readonly double step;
    public Scope95(PulseLine line, double step) { this.step = step; line.ClipToBounds = true; Child = new Border { Child = line, ClipToBounds = true }; SnapsToDevicePixels = true; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor); }
    double Two => 2 * ((Skin.Current as Win95Skin)?.One ?? 1);
    protected override Size MeasureOverride(Size a) { var e = 2 * Two; Child.Measure(new Size(Math.Max(0, a.Width - e), Math.Max(0, a.Height - e))); return new Size(Child.DesiredSize.Width + e, Child.DesiredSize.Height + e); }
    protected override Size ArrangeOverride(Size f) { var e = Two; Child.Arrange(new Rect(e, e, Math.Max(0, f.Width - 2 * e), Math.Max(0, f.Height - 2 * e))); return f; }
    protected override void OnRender(DrawingContext dc)
    {
        if (Skin.Current is not Win95Skin s) return; var i = s.Edge(dc, new Rect(RenderSize), Bevel.Field, W95.Dark); if (step <= 0) return;
        var p = new Px(dc, s.At); var dots = Px.Check(Color.FromRgb(0, 0x80, 0), Colors.Black, s.At);
        for (var x = step - 1; x < i.Width; x += step) p.Fill(dots, p.S(i.X + x), i.Y, s.One, i.Height); for (var y = step - 1; y < i.Height; y += step) p.Fill(dots, i.X, p.S(i.Y + y), i.Width, s.One);
    }
}

/// A full round slice cut from a solid disk: used and free.
sealed class Pie95 : FrameworkElement
{
    readonly double free, rx, ry, deep;
    public Pie95(double free, double rx = 100, double ry = 54, double deep = 24) { this.free = Math.Clamp(free, 0.002, 0.998); this.rx = rx; this.ry = ry; this.deep = deep; Width = 2 * rx + 2; Height = 2 * ry + deep + 3; RenderOptions.SetEdgeMode(this, EdgeMode.Aliased); }
    protected override void OnRender(DrawingContext dc)
    {
        var o = (Skin.Current as Win95Skin)?.One ?? 1; var pen = new Pen(W95.Dark, o); pen.Freeze(); double cx = rx + 1, cy = ry + 1; var a = -2 * Math.PI * free; var end = new Point(cx + rx * Math.Cos(a), cy + ry * Math.Sin(a)); var r = new Size(rx, ry);
        var wall = new StreamGeometry(); using (var c = wall.Open()) { c.BeginFigure(new Point(cx - rx, cy), true, true); c.LineTo(new Point(cx - rx, cy + deep), true, false); c.ArcTo(new Point(cx + rx, cy + deep), r, 0, false, SweepDirection.Counterclockwise, true, false); c.LineTo(new Point(cx + rx, cy), true, false); } wall.Freeze();
        dc.DrawGeometry(W95.Navy, pen, wall);
        // free space past half the disk comes around to the front, and its side shows too
        if (free > 0.5) { var side = new StreamGeometry(); using (var c = side.Open()) { c.BeginFigure(new Point(cx - rx, cy), true, true); c.LineTo(new Point(cx - rx, cy + deep), true, false); c.ArcTo(new Point(end.X, end.Y + deep), r, 0, false, SweepDirection.Counterclockwise, true, false); c.LineTo(end, true, false); } side.Freeze(); dc.DrawGeometry(W95.Purple, pen, side); }
        dc.DrawEllipse(W95.Blue, pen, new Point(cx, cy), rx, ry);
        var slice = new StreamGeometry(); using (var c = slice.Open()) { c.BeginFigure(new Point(cx, cy), true, true); c.LineTo(new Point(cx + rx, cy), true, false); c.ArcTo(end, r, 0, free > 0.5, SweepDirection.Counterclockwise, true, false); } slice.Freeze(); dc.DrawGeometry(W95.Pink, pen, slice);
    }
}

/// A filled chart in whole-pixel steps: the fill, then the grid, then the edge on top so it never breaks. `pts`: across (0 to 1) and up (0 to 1).
sealed class Chart95 : FrameworkElement
{
    readonly IReadOnlyList<(double x, double y)> pts; readonly Brush fill, edge; readonly int rows;
    public Chart95(IReadOnlyList<(double x, double y)> pts, Brush fill, Brush edge, int rows = 4) { this.pts = pts; this.fill = fill; this.edge = edge; this.rows = rows; SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc)
    {
        if (Skin.Current is not Win95Skin s) return; var p = new Px(dc, s.At); double o = s.One, w = p.S(ActualWidth), h = p.S(ActualHeight); if (w < 4 || h < 4) return;
        if (rows > 0) p.Fill(W95.Hi, 0, 0, w, h); if (pts.Count < 2) return;
        var n = (int)Math.Round(w / o); var ys = new double[n]; var at = 0;
        for (var i = 0; i < n; i++)
        {
            var x = i / Math.Max(1.0, n - 1); while (at < pts.Count - 2 && pts[at + 1].x < x) at++;
            var (a, b) = (pts[at], pts[at + 1]); var k = b.x > a.x ? Math.Clamp((x - a.x) / (b.x - a.x), 0, 1) : 0; ys[i] = Math.Round((h - Math.Clamp(a.y + (b.y - a.y) * k, 0, 1) * h) / o) * o;
        }
        // one shape for the whole fill, one for the edge
        StreamGeometry Steps(Func<int, (double top, double bottom)> of)
        {
            var g = new StreamGeometry(); using (var c = g.Open()) for (var i = 0; i < n; i++) { var (t, b) = of(i); if (b <= t) continue; double x = i * o; c.BeginFigure(new Point(x, t), true, true); c.LineTo(new Point(x + o, t), false, false); c.LineTo(new Point(x + o, b), false, false); c.LineTo(new Point(x, b), false, false); }
            g.Freeze(); return g;
        }
        var area = new StreamGeometry(); using (var c = area.Open()) { c.BeginFigure(new Point(0, h), true, true); for (var i = 0; i < n; i++) { c.LineTo(new Point(i * o, ys[i]), false, false); c.LineTo(new Point((i + 1) * o, ys[i]), false, false); } c.LineTo(new Point(n * o, h), false, false); } area.Freeze();
        dc.DrawGeometry(fill, null, area);
        for (var i = 1; i < rows; i++) p.Fill(W95.Face, 0, p.S(h * i / rows), w, o); if (rows > 0) for (var i = 1; i < 6; i++) p.Fill(W95.Face, p.S(w * i / 6), 0, o, h);
        dc.DrawGeometry(edge, null, Steps(i => { var y = Math.Min(ys[i], h - o); var before = i == 0 ? y : Math.Min(ys[i - 1], h - o); return (Math.Min(y, before), Math.Max(y, before) + o); }));
    }
}

/// The drive, one square a gigabyte (four on a very big one). Ticked squares turn red with a yellow slash at once.
sealed class DriveMap95 : FrameworkElement
{
    readonly double used, ticked, free; public readonly int Each; const double Side = 14;
    public DriveMap95(double usedGb, double tickedGb, double freeGb) { Each = usedGb + freeGb > 2048 ? 4 : 1; used = usedGb / Each; ticked = tickedGb / Each; free = freeGb / Each; SnapsToDevicePixels = true; }
    int Count => (int)Math.Round(used + free);
    static int Across(double w) => Math.Max(1, (int)Math.Floor((w + 1) / Side));
    protected override Size MeasureOverride(Size a) { var c = Across(double.IsInfinity(a.Width) ? 900 : a.Width); return new Size(0, Math.Ceiling(Count / (double)c) * Side - 1); }
    protected override void OnRender(DrawingContext dc)
    {
        if (Skin.Current is not Win95Skin s) return; var p = new Px(dc, s.At); var o = s.One; int c = Across(ActualWidth), all = Count, u = (int)Math.Round(used), t = ticked > 0 ? Math.Max(1, (int)Math.Round(ticked)) : 0;
        // spread evenly in small runs, the same every time: amounts, not places
        var lit = new HashSet<int>(); if (t > 0) { var seed = 41; while (lit.Count < Math.Min(t, u)) { var run = 1 + seed % 3; for (var i = 0; i < run && lit.Count < t; i++) lit.Add((seed + i) % Math.Max(1, u)); seed = (seed * 31 + 147) % Math.Max(1, u * 7); if (lit.Count < t && lit.Contains(seed % Math.Max(1, u))) seed += 5; } }
        for (var i = 0; i < all; i++)
        {
            double x = p.S(i % c * Side), y = p.S(i / c * Side), w = p.S((i % c + 1) * Side) - x - o, h = p.S((i / c + 1) * Side) - y - o;
            if (i >= u) { p.Fill(W95.Shadow, x, y, w, h); p.Fill(W95.Hi, x + o, y + o, w - 2 * o, h - 2 * o); continue; }
            var on = lit.Contains(i); p.Fill(on ? W95.Maroon : W95.Teal, x, y, w, h); if (!on) continue;
            Slash(p, x + 2, y + 2, 7, s.Glyph);
        }
    }
    public static void Slash(Px p, double x, double y, int n, double g) { for (var i = 0; i < n; i++) p.Fill(W95.Yellow, p.S(x) + i * g, p.S(y) + i * g, 2 * g, 2 * g); }
}
/// The key to the map's colors.
sealed class MapKey95 : FrameworkElement
{
    readonly char kind; public MapKey95(char kind) { this.kind = kind; Width = Height = 11; VerticalAlignment = VerticalAlignment.Center; SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc)
    {
        if (Skin.Current is not Win95Skin s) return; var p = new Px(dc, s.At); var r = p.S(new Rect(RenderSize)); p.Fill(kind switch { 't' => W95.Maroon, 'f' => W95.Shadow, _ => W95.Teal }, r);
        if (kind == 'f') p.Fill(W95.Hi, r.X + s.One, r.Y + s.One, r.Width - 2 * s.One, r.Height - 2 * s.One); if (kind == 't') DriveMap95.Slash(p, 2, 2, 6, s.Glyph);
    }
}
/// A plain filled bar in a thin well.
sealed class Bar95 : FrameworkElement
{
    readonly double part; public Bar95(double part) { this.part = part; Width = 80; Height = 12; VerticalAlignment = VerticalAlignment.Center; SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc) { if (Skin.Current is not Win95Skin s) return; var i = s.Edge(dc, new Rect(RenderSize), Bevel.Status); var p = new Px(dc, s.At); p.Fill(W95.Navy, i.X, i.Y, p.S(i.Width * Math.Clamp(part, 0, 1)), i.Height); }
}
/// A page as tall as its window when there's room, that scrolls when there isn't.
sealed class Tall : ScrollViewer
{
    public Tall(FrameworkElement inside) { VerticalScrollBarVisibility = ScrollBarVisibility.Auto; HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled; Focusable = false; Content = new Fit(this) { Child = inside }; }
    sealed class Fit : Decorator
    {
        readonly Tall view; public Fit(Tall v) => view = v;
        // measured with no height by the scroller: first as short as it goes, then as tall as the window
        protected override Size MeasureOverride(Size a) { if (Child == null) return default; Child.Measure(a); var h = view.room; if (!double.IsInfinity(h) && h > Child.DesiredSize.Height) { Child.Measure(new Size(a.Width, h)); return new Size(Child.DesiredSize.Width, h); } return Child.DesiredSize; }
    }
    double room = double.PositiveInfinity;
    protected override Size MeasureOverride(Size a) { if (a.Height != room) { room = a.Height; (Content as UIElement)?.InvalidateMeasure(); } return base.MeasureOverride(a); }
}
