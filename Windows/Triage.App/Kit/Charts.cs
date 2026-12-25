using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Vertical bars with labels underneath (screen time by day).
public sealed class Bars : FrameworkElement
{
    readonly IReadOnlyList<(string label, double value)> data; readonly Skin.ChartPen pen;
    public Bars(IReadOnlyList<(string, double)> data, Skin.ChartPen pen) { this.data = data; this.pen = pen; }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; var h = ActualHeight - ChartWords.Height - 4;
        if (data.Count == 0 || w <= 0 || h <= 0) return;
        var max = Math.Max(data.Max(d => d.value), 1e-9); var slot = w / data.Count; var bw = Math.Max(3, Math.Min(36, slot * 0.6)); var r = pen.Rounded ? Math.Min(4, Look.Radius) : 0;
        for (var i = 0; i < data.Count; i++)
        {
            var bh = Math.Max(data[i].value > 0 ? 3 : 0, h * data[i].value / max);
            dc.DrawRoundedRectangle(Skin.B(pen.Color), null, new Rect(Math.Round(i * slot + (slot - bw) / 2), h - bh, bw, bh), r, r);
            ChartWords.Draw(dc, data[i].label, i * slot + slot / 2, h + 4, 0.5);
        }
    }
}

/// The small words on a chart, in the theme's smallest size.
public static class ChartWords
{
    public static double Height => 16 * Look.TextScale;
    /// `anchor`: 0 starts at x, 0.5 is centered on it, 1 ends there.
    public static double Draw(DrawingContext dc, string text, double x, double y, double anchor = 0, Brush? ink = null, bool bold = false)
    {
        var t = new FormattedText(text, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Skin.Current.SmallFont, FontStyles.Normal, bold ? FontWeights.SemiBold : FontWeights.Normal, FontStretches.Normal),
            Skin.Current.ChartWord * Look.TextScale, ink ?? Look.Secondary, 1.25);
        dc.DrawText(t, new Point(x - t.Width * anchor, y));
        return t.Width;
    }
}

/// A line over time (health history).
public sealed class Area : FrameworkElement
{
    readonly IReadOnlyList<(double t, double v)> pts; readonly Skin.ChartPen pen; readonly double? min, max;
    public string[]? XLabels;
    public Area(IReadOnlyList<(double t, double v)> pts, Skin.ChartPen pen, double? min = null, double? max = null) { this.pts = pts; this.pen = pen; this.min = min; this.max = max; }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; var h = ActualHeight - (XLabels != null ? ChartWords.Height + 4 : 0);
        if (pts.Count < 2 || w <= 0 || h <= 0) return;
        var t0 = pts[0].t; var t1 = pts[^1].t; var lo = min ?? pts.Min(p => p.v); var hi = max ?? pts.Max(p => p.v);
        if (hi - lo < 1e-6) { hi += 1; lo -= 1; }
        Point P((double t, double v) p) => new((p.t - t0) / Math.Max(1e-9, t1 - t0) * w, h - (Math.Clamp(p.v, lo, hi) - lo) / (hi - lo) * (h - 3) - 1.5);
        dc.DrawLine(new Pen(Look.Stroke, 1), new Point(0, Math.Round(h) - 0.5), new Point(w, Math.Round(h) - 0.5));
        var line = new StreamGeometry(); var fill = new StreamGeometry();
        using (var g = line.Open())
        using (var f = fill.Open())
        {
            var first = P(pts[0]); g.BeginFigure(first, false, false); f.BeginFigure(new Point(first.X, h), true, true); f.LineTo(first, false, false);
            for (var i = 1; i < pts.Count; i++) { g.LineTo(P(pts[i]), true, true); f.LineTo(P(pts[i]), false, false); }
            f.LineTo(new Point(P(pts[^1]).X, h), false, false);
        }
        if (pen.Filled) dc.DrawGeometry(Skin.B(pen.Color, 0.22), null, fill);
        dc.DrawGeometry(null, new Pen(Skin.B(pen.Color), pen.Width) { LineJoin = PenLineJoin.Round }, line);
        if (XLabels != null) for (var i = 0; i < XLabels.Length; i++) { var k = XLabels.Length == 1 ? 0 : i / (double)(XLabels.Length - 1); ChartWords.Draw(dc, XLabels[i], w * k, h + 4, k); }
    }
}

/// The last 24 hours on one clock: the heart on top, warm where it was Busy, and when the PC was in use as a bar beneath.
/// Point at it to read a moment.
public sealed class DayChart : FrameworkElement
{
    readonly List<(double at, double bpm)> heart; readonly List<(double from, double to)> used; readonly DateTime end; double? point;
    /// Heart: when (0 to 1 across the 24 hours) and how fast.
    public DayChart(List<(double at, double bpm)> heart, List<(double from, double to)> used, DateTime end)
    {
        this.heart = heart; this.used = used; this.end = end; Height = 94;
        MouseMove += (_, e) => { point = e.GetPosition(this).X; InvalidateVisual(); }; MouseLeave += (_, _) => { point = null; InvalidateVisual(); };
        System.Windows.Automation.AutomationProperties.SetName(this, "Heart rate and screen time over the last 24 hours");
    }

    protected override void OnRender(DrawingContext dc)
    {
        var s = Skin.Current; var all = ActualWidth; double right = 38, w = all - right; if (w < 60) return;
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(RenderSize));
        double top = 8, h = 48, bar = 66, words = ActualHeight - ChartWords.Height;
        double lo = 50, hi = Math.Max(118, heart.Count > 0 ? heart.Max(p => p.bpm) + 4 : 118);
        double Y(double b) => top + h - (Math.Clamp(b, lo, hi) - lo) / (hi - lo) * h;
        var rule = new Pen(Look.Stroke, 1);
        foreach (var g in new[] { 100.0, 60 }) { var y = Math.Round(Y(g)) + 0.5; dc.DrawLine(rule, new Point(0, y), new Point(w, y)); ChartWords.Draw(dc, $"{g:0}", w + 8, y - ChartWords.Height / 2); }
        if (heart.Count > 1)
        {
            var g = new StreamGeometry();
            using (var c = g.Open()) for (var i = 0; i < heart.Count; i++) { var p = new Point(heart[i].at * w, Y(heart[i].bpm)); if (i == 0 || heart[i].at - heart[i - 1].at > 0.03) c.BeginFigure(p, false, false); else c.LineTo(p, true, true); }
            g.Freeze();
            Pen Line(Color k) { var p = new Pen(Skin.B(k), 2) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; p.Freeze(); return p; }
            // above 100 it's Busy, above 140 it's Working hard: the same line, cut where the word changes
            foreach (var (from, to, b) in new[] { (lo - 20.0, 100.0, 60.0), (100.0, 140.0, 120.0), (140.0, 260.0, 160.0) })
            {
                double y1 = to > hi ? 0 : top + h - (to - lo) / (hi - lo) * h, y2 = from < lo ? bar - 4 : top + h - (from - lo) / (hi - lo) * h;
                if (y2 <= y1) continue;
                dc.PushClip(new RectangleGeometry(new Rect(-4, y1, w + 8, y2 - y1))); dc.DrawGeometry(null, Line(s.Beat(b)), g); dc.Pop();
            }
            dc.DrawEllipse(Skin.B(s.Beat(heart[^1].bpm)), null, new Point(heart[^1].at * w, Y(heart[^1].bpm)), 3.5, 3.5);
        }
        var round = Look.Radius > 0 ? 3 : 0;
        dc.DrawRoundedRectangle(Skin.B(s.T.Track), null, new Rect(0, bar, w, 6), round, round);
        foreach (var (a, b) in used) dc.DrawRoundedRectangle(Look.Text, null, new Rect(a * w, bar, Math.Max(3, (b - a) * w), 6), round, round);
        // the hours that say something: noon, six, midnight, six, now
        var start = end.AddHours(-24); var edge = ChartWords.Draw(dc, "Now", w, words, 1);
        for (var t = start.Date.AddHours(Math.Ceiling(start.TimeOfDay.TotalHours / 6) * 6); t < end; t = t.AddHours(6))
        {
            var x = (t - start).TotalHours / 24 * w; if (x > w - edge - 40) break;
            ChartWords.Draw(dc, t.Hour switch { 0 => "Midnight", 12 => "Noon", _ => t.ToString("h tt") }, x, words, x < 24 ? 0 : 0.5);
        }
        if (point is not double px || px > w || heart.Count == 0) return;
        var near = heart.MinBy(p => Math.Abs(p.at * w - px)); var nx = Math.Round(near.at * w) + 0.5;
        dc.DrawLine(new Pen(Look.Text, 1), new Point(nx, 0), new Point(nx, bar + 6));
        var say = $"{Math.Round(near.bpm):0} bpm at {start.AddHours(near.at * 24):h:mm tt}";
        ChartWords.Draw(dc, say, nx + (nx > w * 0.6 ? -8 : 8), -4, nx > w * 0.6 ? 1 : 0, Look.Text, true);
    }
}

/// A clickable treemap of sizes (Disk Map, Space).
public sealed class Treemap : FrameworkElement
{
    readonly List<(string label, double size, object tag)> items;
    readonly Action<object> click;
    readonly List<(Rect r, object tag, string label, double size)> laid = new();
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
            if (i != hover) { hover = i; InvalidateVisual(); ToolTip = i >= 0 ? $"{laid[i].label}, {Fmt.Bytes(laid[i].size)}" : null; }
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
        var k = Skin.Current; var round = Math.Min(4, Look.Radius);
        for (var i = 0; i < laid.Count; i++)
        {
            var (r, tag, label, size) = laid[i]; var folder = tag is not DiskNode { Dir: false };
            if (k.PaintMapBox(dc, r, i, folder, i == hover, label, Fmt.Bytes(size))) continue;
            var inner = new Rect(r.X + 1, r.Y + 1, Math.Max(0, r.Width - 2), Math.Max(0, r.Height - 2));
            dc.DrawRoundedRectangle(Skin.B(k.MapColor(i, folder)), i == hover ? new Pen(Look.Text, 2) : new Pen(Skin.B(k.T.Edge), 1), inner, round, round);
            if (inner.Width < 60 || inner.Height < 30) continue;
            var ink = Skin.B(k.MapInk(i, folder)); FormattedText F(string t, FontWeight w, double px) => new(t, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Look.Font, FontStyles.Normal, w, FontStretches.Normal), px * Look.TextScale, ink, 1.25)
                { MaxTextWidth = inner.Width - 16, MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis };
            dc.DrawText(F(label, FontWeights.SemiBold, k.T.Body), new Point(inner.X + 8, inner.Y + 6));
            if (inner.Height > 50) dc.DrawText(F(Fmt.Bytes(size), FontWeights.Normal, k.T.Small), new Point(inner.X + 8, inner.Y + 6 + k.T.Body * 1.45 * Look.TextScale));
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
