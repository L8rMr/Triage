using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;

namespace Triage.App;

/// Vertical bars with labels underneath (screen time by day, spikes by hour).
public sealed class Bars : FrameworkElement
{
    readonly IReadOnlyList<(string label, double value)> data;
    readonly Color color;

    public Bars(IReadOnlyList<(string, double)> data, Color color) { this.data = data; this.color = color; }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; var h = ActualHeight;
        if (data.Count == 0 || w <= 0 || h <= 14) return;
        var max = Math.Max(data.Max(d => d.value), 1e-9);
        var slot = w / data.Count;
        var bw = Math.Max(3, slot * 0.6);
        var labelH = 13;
        var tf = new Typeface(Look.Font, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);
        for (var i = 0; i < data.Count; i++)
        {
            var bh = Math.Max(data[i].value > 0 ? 3 : 0, (h - labelH - 2) * data[i].value / max);
            var x = i * slot + (slot - bw) / 2;
            var r = new Rect(x, h - labelH - bh, bw, bh);
            dc.DrawRoundedRectangle(new LinearGradientBrush(color, Color.FromArgb(90, color.R, color.G, color.B), 90), null, r, 4, 4);
            var ft = new FormattedText(data[i].label, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, tf, 9, Look.Secondary, 1.0);
            dc.DrawText(ft, new Point(i * slot + (slot - ft.Width) / 2, h - labelH + 1));
        }
    }
}

/// A filled area line over time (heart over 24 hours, health history).
public sealed class Area : FrameworkElement
{
    readonly IReadOnlyList<(double t, double v)> pts;
    readonly Color color;
    readonly double? min, max;
    public string[]? XLabels;

    public Area(IReadOnlyList<(double t, double v)> pts, Color color, double? min = null, double? max = null)
    { this.pts = pts; this.color = color; this.min = min; this.max = max; }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; var h = ActualHeight - (XLabels != null ? 13 : 0);
        if (pts.Count < 2 || w <= 0 || h <= 0) return;
        var t0 = pts[0].t; var t1 = pts[^1].t;
        var lo = min ?? pts.Min(p => p.v); var hi = max ?? pts.Max(p => p.v);
        if (hi - lo < 1e-6) { hi += 1; lo -= 1; }
        Point P((double t, double v) p) => new((p.t - t0) / Math.Max(1e-9, t1 - t0) * w, h - (p.v - lo) / (hi - lo) * (h - 2) - 1);
        var line = new StreamGeometry();
        var fill = new StreamGeometry();
        using (var g = line.Open())
        using (var f = fill.Open())
        {
            var first = P(pts[0]);
            g.BeginFigure(first, false, false);
            f.BeginFigure(new Point(first.X, h), true, true);
            f.LineTo(first, false, false);
            for (var i = 1; i < pts.Count; i++)
            {
                var a = P(pts[i - 1]); var b = P(pts[i]);
                var c1 = new Point((a.X + b.X) / 2, a.Y); var c2 = new Point((a.X + b.X) / 2, b.Y);
                g.BezierTo(c1, c2, b, true, true);
                f.BezierTo(c1, c2, b, false, false);
            }
            f.LineTo(new Point(P(pts[^1]).X, h), false, false);
        }
        dc.DrawGeometry(new LinearGradientBrush(Color.FromArgb(115, color.R, color.G, color.B), Color.FromArgb(5, color.R, color.G, color.B), 90), null, fill);
        dc.DrawGeometry(null, new Pen(new SolidColorBrush(color), 1.5), line);
        if (XLabels != null)
        {
            var tf = new Typeface(Look.Font, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);
            for (var i = 0; i < XLabels.Length; i++)
            {
                var ft = new FormattedText(XLabels[i], System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, tf, 9, Look.Secondary, 1.0);
                var x = XLabels.Length == 1 ? 0 : i * (w - ft.Width) / (XLabels.Length - 1);
                dc.DrawText(ft, new Point(x, h + 1));
            }
        }
    }
}

/// A ring that fills to a fraction (uptime, health score).
public sealed class Ring : FrameworkElement
{
    readonly double fraction, thickness;
    readonly Color color;
    public Ring(double fraction, Color color, double thickness = 8) { this.fraction = Math.Clamp(fraction, 0, 1); this.color = color; this.thickness = thickness; }

    protected override void OnRender(DrawingContext dc)
    {
        var r = Math.Min(ActualWidth, ActualHeight) / 2 - thickness / 2;
        if (r <= 0) return;
        var c = new Point(ActualWidth / 2, ActualHeight / 2);
        dc.DrawEllipse(null, new Pen(new SolidColorBrush(Color.FromArgb(38, color.R, color.G, color.B)), thickness), c, r, r);
        if (fraction <= 0) return;
        if (fraction >= 0.999) { dc.DrawEllipse(null, new Pen(new SolidColorBrush(color), thickness), c, r, r); return; }
        var a = fraction * 2 * Math.PI;
        var start = new Point(c.X, c.Y - r);
        var end = new Point(c.X + r * Math.Sin(a), c.Y - r * Math.Cos(a));
        var g = new StreamGeometry();
        using (var x = g.Open())
        {
            x.BeginFigure(start, false, false);
            x.ArcTo(end, new Size(r, r), 0, fraction > 0.5, SweepDirection.Clockwise, true, false);
        }
        dc.DrawGeometry(null, new Pen(new SolidColorBrush(color), thickness) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, g);
    }
}

/// A clickable treemap of sizes (Disk Map, Space).
public sealed class Treemap : FrameworkElement
{
    readonly List<(string label, double size, object tag)> items;
    readonly Action<object> click;
    readonly List<(Rect r, object tag, string label, double size)> laid = new();
    static readonly uint[] Palette = { 0x00B49B, 0x5A82B3, 0xB5B1D8, 0xF3A257, 0xF15A30, 0xFFDD00, 0x62C6BF, 0xB6BFC1, 0xC27544, 0x96D1AA };
    int hover = -1;

    public Treemap(List<(string, double, object)> items, Action<object> click)
    {
        this.items = items.Where(i => i.Item2 > 0).OrderByDescending(i => i.Item2).ToList();
        this.click = click;
        Cursor = System.Windows.Input.Cursors.Hand;
        MouseMove += (_, e) =>
        {
            var p = e.GetPosition(this);
            var i = laid.FindIndex(l => l.r.Contains(p));
            if (i != hover) { hover = i; InvalidateVisual(); ToolTip = i >= 0 ? $"{laid[i].label} · {Fmt.Bytes(laid[i].size)}" : null; }
        };
        MouseLeave += (_, _) => { hover = -1; InvalidateVisual(); };
        MouseLeftButtonUp += (_, e) =>
        {
            var p = e.GetPosition(this);
            var hit = laid.FirstOrDefault(l => l.r.Contains(p));
            if (hit.tag != null) click(hit.tag);
        };
    }

    protected override void OnRender(DrawingContext dc)
    {
        laid.Clear();
        var rect = new Rect(0, 0, ActualWidth, ActualHeight);
        if (rect.Width <= 0 || rect.Height <= 0 || items.Count == 0) return;
        Squarify(items.Take(60).ToList(), rect);
        var tf = new Typeface(Look.Font, FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
        for (var i = 0; i < laid.Count; i++)
        {
            var (r, _, label, size) = laid[i];
            var c = Look.C(Palette[i % Palette.Length]);
            var inner = new Rect(r.X + 1.5, r.Y + 1.5, Math.Max(0, r.Width - 3), Math.Max(0, r.Height - 3));
            dc.DrawRoundedRectangle(new SolidColorBrush(Color.FromArgb((byte)(i == hover ? 230 : 175), c.R, c.G, c.B)), null, inner, 6, 6);
            if (inner.Width > 60 && inner.Height > 30)
            {
                var ft = new FormattedText(label, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, tf, 12, Brushes.Black, 1.0)
                { MaxTextWidth = inner.Width - 12, MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis };
                dc.DrawText(ft, new Point(inner.X + 6, inner.Y + 5));
                var st = new FormattedText(Fmt.Bytes(size), System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Look.Font, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), 11, new SolidColorBrush(Color.FromArgb(180, 0, 0, 0)), 1.0)
                { MaxTextWidth = inner.Width - 12, MaxLineCount = 1 };
                if (inner.Height > 46) dc.DrawText(st, new Point(inner.X + 6, inner.Y + 21));
            }
        }
    }

    void Squarify(List<(string label, double size, object tag)> list, Rect r)
    {
        var total = list.Sum(x => x.size);
        if (total <= 0) return;
        var area = r.Width * r.Height;
        var a = list.Select(x => x.size / total * area).ToList();
        var row = new List<int>();
        var rest = r;
        double Worst(List<int> rw, double side)
        {
            var s = rw.Sum(k => a[k]); var mx = rw.Max(k => a[k]); var mn = rw.Min(k => a[k]);
            return Math.Max(side * side * mx / (s * s), s * s / (side * side * mn));
        }
        var i = 0;
        while (i < a.Count)
        {
            var side = Math.Min(rest.Width, rest.Height);
            var cand = new List<int>(row) { i };
            if (row.Count == 0 || Worst(cand, side) <= Worst(row, side)) { row.Add(i); i++; }
            else { rest = Lay(row, a, list, rest); row.Clear(); }
        }
        if (row.Count > 0) Lay(row, a, list, rest);
    }

    Rect Lay(List<int> row, List<double> a, List<(string label, double size, object tag)> list, Rect r)
    {
        var s = row.Sum(k => a[k]);
        if (r.Width >= r.Height)
        {
            var w = s / r.Height; var y = r.Y;
            foreach (var k in row) { var h = a[k] / w; laid.Add((new Rect(r.X, y, w, h), list[k].tag, list[k].label, list[k].size)); y += h; }
            return new Rect(r.X + w, r.Y, Math.Max(0, r.Width - w), r.Height);
        }
        else
        {
            var h = s / r.Width; var x = r.X;
            foreach (var k in row) { var w = a[k] / h; laid.Add((new Rect(x, r.Y, w, h), list[k].tag, list[k].label, list[k].size)); x += w; }
            return new Rect(r.X, r.Y + h, r.Width, Math.Max(0, r.Height - h));
        }
    }
}

/// A dashboard tile: tinted glow in the corner, small labelled header, then content. Every tile the same height.
public static class Tile
{
    public const double Height = 250, Short = 206;

    public static FrameworkElement Make(string title, string symbol, Color tint, UIElement content, Action? action = null, double height = Height)
    {
        var head = Ui.Row(Ui.H(6,
            new Border { Width = 22, Height = 22, CornerRadius = new CornerRadius(6), Background = Look.B(Color.FromArgb(38, tint.R, tint.G, tint.B)), Child = Ui.Icon(symbol, 11, Look.B(tint)) },
            Ui.T(title, 10, FontWeights.SemiBold, Look.Secondary)),
            action != null ? Ui.Icon("arrow.up.right", 10, Look.Tertiary) : null);
        var stack = new StackPanel { Margin = new Thickness(16) };
        stack.Children.Add(head);
        content.SetValue(FrameworkElement.MarginProperty, new Thickness(0, 10, 0, 0));
        stack.Children.Add(content);
        // the soft tinted glow in the top-right corner: a radial fill, so nothing gets clipped into a hard edge
        var glow = new Border
        {
            IsHitTestVisible = false,
            Background = new RadialGradientBrush(Color.FromArgb(46, tint.R, tint.G, tint.B), Color.FromArgb(0, tint.R, tint.G, tint.B))
            { Center = new Point(0.92, 0.02), GradientOrigin = new Point(0.92, 0.02), RadiusX = 0.55, RadiusY = 0.75 },
        };
        var g = new Grid();
        g.Children.Add(glow);
        g.Children.Add(stack);
        var card = Ui.Card(g, 0);
        card.CornerRadius = new CornerRadius(Look.Theme.Radius == 0 ? 0 : Math.Max(Look.Radius, 18));
        card.Height = height;
        card.ClipToBounds = true;
        if (action != null) card.Hand(action);
        return card;
    }
}
