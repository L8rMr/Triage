using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

// Small drawing helpers any skin can use. None of them knows a theme.

/// Big figures, exactly as tall as the digits themselves: no room above or below, so they can be set against a baseline or a chart.
/// `even`: digits share one width, so a number that changes doesn't twitch.
public sealed class Figures : FrameworkElement
{
    string text; double size; readonly Typeface face; readonly double cap, spacing; readonly bool even; Brush? ink;
    readonly List<(FormattedText t, double x)> run = new(); double wide;

    /// `cap`: how tall a digit is, as a share of the size. `spacing`: between letters, as a share of the size.
    public Figures(string text, double size, FontFamily font, FontWeight weight, Brush? ink = null, double cap = 0.667, double spacing = 0, bool even = true)
    {
        this.text = text; this.size = size; this.ink = ink; this.cap = cap; this.spacing = spacing; this.even = even;
        face = new Typeface(font, FontStyles.Normal, weight, FontStretches.Normal);
        VerticalAlignment = VerticalAlignment.Bottom; HorizontalAlignment = HorizontalAlignment.Left; IsHitTestVisible = false; Shape();
    }
    public string Text { get => text; set { if (text == value) return; text = value; Shape(); InvalidateMeasure(); InvalidateVisual(); } }
    public double Size { get => size; set { if (Math.Abs(size - value) < 0.1) return; size = value; Shape(); InvalidateMeasure(); InvalidateVisual(); } }
    public Brush? Ink { get => ink; set { ink = value; Shape(); InvalidateVisual(); } }
    FormattedText One(string s) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, face, size, ink ?? Skin.B(Skin.Current.T.Ink), 1.25);
    void Shape()
    {
        run.Clear(); var x = 0.0; var zero = even && text.Any(char.IsDigit) ? "0123456789".Max(c => One(c.ToString()).WidthIncludingTrailingWhitespace) : 0;
        foreach (var c in text)
        {
            var t = One(c.ToString()); var w = t.WidthIncludingTrailingWhitespace; var cell = even && char.IsDigit(c) && text.Length > 1 ? zero : w;
            run.Add((t, x + (cell - w) / 2)); x += cell + size * spacing;
        }
        wide = Math.Max(0, x - size * spacing);
    }
    protected override Size MeasureOverride(Size a) => new(wide, size * cap);
    protected override void OnRender(DrawingContext dc) { foreach (var (t, x) in run) dc.DrawText(t, new Point(x, ActualHeight - t.Baseline)); }
}

/// A small drawing from SVG paths, in the color of the words around it (or its own).
public sealed class Sketch : FrameworkElement
{
    public sealed record Stroke(string Path, double Width = 0, Color? Color = null, double Opacity = 1);
    readonly (Geometry g, Stroke s)[] parts; readonly double box, tall;
    public static readonly DependencyProperty ForegroundProperty = System.Windows.Documents.TextElement.ForegroundProperty.AddOwner(typeof(Sketch), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    public Brush Foreground { get => (Brush)GetValue(ForegroundProperty); set => SetValue(ForegroundProperty, value); }
    static readonly Dictionary<string, Geometry> known = new();
    /// `box` and `tall`: the size of the paper the paths were drawn on.
    public Sketch(double width, double box, double tall, params Stroke[] strokes)
    {
        this.box = box; this.tall = tall; Width = width; Height = width * tall / box; IsHitTestVisible = false; VerticalAlignment = VerticalAlignment.Center;
        parts = strokes.Select(s => { if (!known.TryGetValue(s.Path, out var g)) { g = Geometry.Parse(s.Path); g.Freeze(); known[s.Path] = g; } return (g, s); }).ToArray();
    }
    protected override void OnRender(DrawingContext dc)
    {
        dc.PushTransform(new ScaleTransform(ActualWidth / box, ActualHeight / tall));
        foreach (var (g, s) in parts)
        {
            Brush b = s.Color is { } c ? Skin.B(c, s.Opacity) : s.Opacity < 1 && Foreground is SolidColorBrush f ? Skin.B(f.Color, s.Opacity) : Foreground;
            if (s.Width <= 0) dc.DrawGeometry(b, null, g);
            else { var p = new Pen(b, s.Width) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; p.Freeze(); dc.DrawGeometry(null, p, g); }
        }
        dc.Pop();
    }
}

/// Stacks its children, and shares out what's left of Room (the height of the window's page) between the ones that may grow. When they
/// need more than that, it's simply taller, and the scroller around it scrolls.
public sealed class Fill : Panel
{
    public static readonly DependencyProperty GrowProperty = DependencyProperty.RegisterAttached("Grow", typeof(double), typeof(Fill), new PropertyMetadata(0.0));
    public static readonly DependencyProperty MostProperty = DependencyProperty.RegisterAttached("Most", typeof(double), typeof(Fill), new PropertyMetadata(double.PositiveInfinity));
    readonly double gap; double room; double[] heights = Array.Empty<double>();
    public Fill(double gap) { this.gap = gap; }
    public double Room { get => room; set { if (Math.Abs(room - value) < 0.5) return; room = value; InvalidateMeasure(); } }
    /// `grow`: its share of the spare height. `most`: how tall it may get.
    public void Add(FrameworkElement e, double grow = 0, double most = double.PositiveInfinity) { e.SetValue(GrowProperty, grow); e.SetValue(MostProperty, most); Children.Add(e); }
    /// In a scroller of its own, as tall as the page.
    public ScrollViewer Scroller(Thickness margin)
    {
        Margin = margin; var s = Ui.Scroller(this); s.SizeChanged += (_, e) => Room = e.NewSize.Height - margin.Top - margin.Bottom; return s;
    }
    protected override Size MeasureOverride(Size a)
    {
        var n = Children.Count; heights = new double[n]; var width = 0.0;
        for (var i = 0; i < n; i++) { Children[i].Measure(new Size(a.Width, double.PositiveInfinity)); heights[i] = Children[i].DesiredSize.Height; width = Math.Max(width, Children[i].DesiredSize.Width); }
        var shown = heights.Count(h => h > 0); var need = heights.Sum() + gap * Math.Max(0, shown - 1); var spare = room - need;
        var grow = Enumerable.Range(0, n).Select(i => heights[i] > 0 ? (double)Children[i].GetValue(GrowProperty) : 0).ToArray();
        while (spare > 0.5 && grow.Sum() > 0)
        {
            var sum = grow.Sum(); var given = 0.0;
            for (var i = 0; i < n; i++)
            {
                if (grow[i] <= 0) continue;
                var most = (double)Children[i].GetValue(MostProperty); var add = Math.Min(spare * grow[i] / sum, Math.Max(0, most - heights[i]));
                heights[i] += add; given += add; if (heights[i] >= most - 0.5) grow[i] = 0;
            }
            if (given < 0.5) break; spare -= given;
        }
        for (var i = 0; i < n; i++) Children[i].Measure(new Size(a.Width, heights[i]));
        return new Size(double.IsInfinity(a.Width) ? width : a.Width, heights.Sum() + gap * Math.Max(0, shown - 1));
    }
    protected override Size ArrangeOverride(Size f)
    {
        var y = 0.0; for (var i = 0; i < Children.Count; i++) { if (heights[i] <= 0) { Children[i].Arrange(new Rect(0, y, f.Width, 0)); continue; } Children[i].Arrange(new Rect(0, y, f.Width, heights[i])); y += heights[i] + gap; }
        return f;
    }
}

/// A row that comes in a few versions, roomiest first, and shows the first one that fits.
public sealed class Fit : Decorator
{
    readonly Func<int, FrameworkElement> build; readonly int versions; double at = -1;
    public Fit(int versions, Func<int, FrameworkElement> build) { this.versions = versions; this.build = build; }
    /// What it shows has changed: build it again.
    public void Again() { at = -1; InvalidateMeasure(); }
    protected override Size MeasureOverride(Size a)
    {
        if (Child == null || Math.Abs(a.Width - at) > 0.5)
        {
            at = a.Width;
            for (var i = 0; i < versions; i++)
            {
                Child = build(i); Child.Measure(new Size(double.PositiveInfinity, a.Height));
                if (Child.DesiredSize.Width <= a.Width + 0.5) break;
            }
        }
        return base.MeasureOverride(a);
    }
}

/// Its child with rounded corners cut from it. For things that stay still: not around the heart line.
public sealed class RoundClip : Decorator
{
    readonly CornerRadius r;
    public RoundClip(double r, UIElement child) : this(new CornerRadius(r), child) { }
    public RoundClip(CornerRadius r, UIElement child) { this.r = r; Child = child; }
    protected override Size ArrangeOverride(Size f)
    {
        var o = base.ArrangeOverride(f); double w = f.Width, h = f.Height; if (w <= 0 || h <= 0) return o;
        if (r.TopLeft == r.TopRight && r.TopLeft == r.BottomLeft && r.TopLeft == r.BottomRight) { Clip = new RectangleGeometry(new Rect(0, 0, w, h), r.TopLeft, r.TopLeft); return o; }
        var g = new StreamGeometry();
        using (var c = g.Open())
        {
            void Turn(double x, double y, double q) { if (q > 0) c.ArcTo(new Point(x, y), new Size(q, q), 0, false, SweepDirection.Clockwise, false, false); }
            c.BeginFigure(new Point(r.TopLeft, 0), true, true); c.LineTo(new Point(w - r.TopRight, 0), false, false); Turn(w, r.TopRight, r.TopRight); c.LineTo(new Point(w, h - r.BottomRight), false, false); Turn(w - r.BottomRight, h, r.BottomRight);
            c.LineTo(new Point(r.BottomLeft, h), false, false); Turn(0, h - r.BottomLeft, r.BottomLeft); c.LineTo(new Point(0, r.TopLeft), false, false); Turn(r.TopLeft, 0, r.TopLeft);
        }
        g.Freeze(); Clip = g; return o;
    }
}

/// Never half a row: where a scrolled page meets the end of its window, the row that would be cut waits until there's room for all of it.
public static class WholeRows
{
    public static ScrollViewer On(ScrollViewer s)
    {
        s.ScrollChanged += (_, e) => { if (ReferenceEquals(e.OriginalSource, s)) Trim(s); }; s.SizeChanged += (_, _) => Trim(s); s.Loaded += (_, _) => Trim(s); return s;
    }
    static void Trim(ScrollViewer s)
    {
        if (s.Content is not UIElement || Ui.Find<ScrollContentPresenter>(s) is not { ActualHeight: > 0 } view) return; double tall = view.ActualHeight, cut = tall;
        if (s.VerticalOffset < s.ScrollableHeight - 1)
            for (var i = 0; i < 6; i++) { var up = Top(view, view, cut); if (up >= cut - 0.5) break; cut = up; if (cut < Math.Max(tall * 0.5, tall - 180)) { cut = tall; break; } }
        if (cut >= tall - 0.5) { if (view.Clip != null) view.Clip = null; return; }
        if (view.Clip is RectangleGeometry was && Math.Abs(was.Rect.Bottom - cut) < 0.5) return; view.Clip = new RectangleGeometry(new Rect(-40, -40, view.ActualWidth + 80, cut + 40));
    }
    /// The top of the highest row that crosses this line.
    static double Top(Visual view, DependencyObject at, double line)
    {
        var best = line; var n = VisualTreeHelper.GetChildrenCount(at); var from = 0;
        // a long list is in order: go straight to the row at the line instead of asking every one
        if (n > 40 && at is StackPanel { Orientation: Orientation.Vertical } list)
        {
            var want = line - list.TransformToAncestor(view).Transform(new Point()).Y; int lo = 0, hi = n - 1; while (lo < hi) { var mid = (lo + hi + 1) / 2; if (VisualTreeHelper.GetOffset((Visual)VisualTreeHelper.GetChild(list, mid)).Y < want) lo = mid; else hi = mid - 1; }
            from = Math.Max(0, lo - 1); n = Math.Min(n, lo + 2);
        }
        for (var i = from; i < n; i++)
        {
            if (VisualTreeHelper.GetChild(at, i) is not FrameworkElement { IsVisible: true } e || e.ActualHeight <= 0) continue; var y = e.TransformToAncestor(view).Transform(new Point()).Y; if (y >= line - 0.5 || y + e.ActualHeight <= line + 0.5) continue;
            // words over several lines may end after any of them
            if (e is TextBlock { LineHeight: > 0 and var one } && e.ActualHeight > one * 1.5) { best = Math.Min(best, y + Math.Floor((line - y + 0.5) / one) * one); continue; }
            var row = e is Press or RowBox or System.Windows.Controls.Control and not ContentControl ? e.ActualHeight <= 120 : e.ActualHeight <= 60 && VisualTreeHelper.GetChildrenCount(e) == 0; best = Math.Min(best, row ? y : Top(view, e, line));
        }
        return best;
    }
}
