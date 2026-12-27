using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// The one clock every heart line keeps time by. A new reading eases in over a second and a half.
public static class BeatClock
{
    static readonly System.Diagnostics.Stopwatch watch = System.Diagnostics.Stopwatch.StartNew();
    static double at, from = 60, to = 60, since, shown = 60;
    /// Beats so far.
    public static double Beats { get; private set; }
    public static double Bpm => shown;
    static TimeSpan frame;

    public static void Advance(TimeSpan rendering)
    {
        if (rendering == frame) return;      // several lines, one frame
        frame = rendering;
        var now = watch.Elapsed.TotalSeconds; var dt = Math.Min(0.1, now - at); at = now;
        var want = Math.Clamp(Vitals.Bpm, 35, 200);
        if (Math.Abs(want - to) > 0.01) { from = shown; to = want; since = now; }
        var k = Math.Clamp((now - since) / 1.5, 0, 1); shown = from + (to - from) * k * k * (3 - 2 * k);
        Beats += dt * shown / 60;
    }
}

/// The heart line: a pen crosses the page and starts again, drawing over the last pass. Spikes are exactly 60 / bpm seconds
/// apart, one pass holds a whole number of beats (so old and new meet evenly), and the shape is math at every half pixel, so the
/// narrow spike is never missed. What's drawn stays drawn: a new bpm changes only what comes next. A skin sets the pen
/// (PulseStyle), never the timing.
public sealed class PulseLine : FrameworkElement
{
    readonly PulseSize size;
    double w, h, per, head = -1, last; int n;
    double[] fresh = Array.Empty<double>(), old = Array.Empty<double>(), beats = Array.Empty<double>();
    StreamGeometry? freshLine, oldLine; double drawnBpm; bool stale;
    const double At = 0.42;      // where the spike sits in its share of the line
    /// For the build's pictures: the pen stops between two beats, so no spike is ever cut.
    public static bool Still;

    public PulseLine(PulseSize size = PulseSize.Big)
    {
        this.size = size; IsHitTestVisible = false; ClipToBounds = false;
        Loaded += (_, _) => { CompositionTarget.Rendering -= Tick; CompositionTarget.Rendering += Tick; };
        Unloaded += (_, _) => CompositionTarget.Rendering -= Tick;
    }

    /// One heartbeat, in heights: t is seconds from the tall spike, rr the seconds between beats.
    public static double Shape(double t, double rr)
    {
        // measured against recorded hearts (lead II): a spike under a tenth of a second wide with its two small dips
        // tucked in close, and a last wave that climbs slowly and drops away faster
        double k = Math.Sqrt(rr), pr = 0.115 + 0.0375 * Math.Min(rr, 1.2);
        double G(double c, double l, double r) { var z = (t - c) / (t < c ? l : r); return Math.Exp(-0.5 * z * z); }
        return 0.12 * G(-pr, 0.026, 0.019) - 0.09 * G(-0.0235, 0.0055, 0.0055) + G(0, 0.0078, 0.0072) - 0.20 * G(0.0225, 0.0065, 0.0065) + 0.26 * G(0.285 * k, 0.075 * k, 0.036 * k);
    }

    /// The line's height at a place on the beat clock; the beats on either side count too, so they join smoothly.
    /// No two beats are quite alike: each is a little taller or shorter, and a little early or late, with the breath. `first`
    /// counts the beats before this pass, so the next one never repeats it.
    static double Wobble(double x) { var s = Math.Sin(x * 12.9898) * 43758.5453; return (s - Math.Floor(s)) * 2 - 1; }
    static double Tall(double beat) => 0.86 + 0.09 * Math.Sin(beat * 2 * Math.PI / 5.3) + 0.05 * Wobble(beat);
    static double Late(double beat) => 0.05 * Math.Sin(beat * 2 * Math.PI / 5.6) + 0.02 * Wobble(beat + 0.5);
    double first;

    double Level(double b, double rr)
    {
        var i = Math.Floor(b); var y = 0.0;
        for (var j = i - 1; j <= i + 1; j++) y += Shape((b - j - At - Late(first + j)) * rr, rr) * Tall(first + j);
        return y;
    }

    static double Now => Still ? Math.Clamp(Vitals.Bpm, 35, 200) : BeatClock.Bpm;

    void Layout(PulseStyle s) { var rr = 60 / Now; n = Math.Max(1, (int)Math.Round(w / (s.Speed * rr))); per = w / n; }

    /// Fill the page as if the pen had just crossed it. Also on a new width: filled again, never stretched.
    void FillAll(PulseStyle s)
    {
        Layout(s);
        var count = (int)(w * 2) + 1; var rr = 60 / Now;
        fresh = new double[count]; beats = new double[count];
        for (var i = 0; i < count; i++) { beats[i] = i / 2.0 / per; fresh[i] = Level(beats[i], rr); }
        old = (double[])fresh.Clone(); drawnBpm = Now;
        head = Still ? (Math.Max(1, Math.Round(n * 0.6)) - 1 + At + 0.4 * Math.Sqrt(rr) / rr) * per : BeatClock.Beats % n * per;
        last = BeatClock.Beats; stale = true; oldLine = null;
    }

    int Col(double x) => Math.Clamp((int)Math.Round(x * 2), 0, Math.Max(0, fresh.Length - 1));

    void Ahead(double from) { var rr = 60 / Now; for (var i = Col(from); i < fresh.Length; i++) { beats[i] = i / 2.0 / per; fresh[i] = Level(beats[i], rr); } drawnBpm = Now; stale = true; }

    static readonly System.Diagnostics.Stopwatch frames = System.Diagnostics.Stopwatch.StartNew();
    double drawnAt;

    void Tick(object? _, EventArgs e)
    {
        if (!IsVisible || ActualWidth < 4 || ActualHeight < 4) return;
        if (e is RenderingEventArgs r) BeatClock.Advance(r.RenderingTime);
        var s = Skin.Current.PulseFor(size);
        if (Math.Abs(ActualWidth - w) > 0.5 || Math.Abs(ActualHeight - h) > 0.5 || head < 0) { w = ActualWidth; h = ActualHeight; FillAll(s); InvalidateVisual(); return; }
        if (Still) { if (Math.Abs(Now - drawnBpm) >= 0.5) { FillAll(s); InvalidateVisual(); } return; }
        if (Look.ReduceMotion) { if (Math.Abs(Now - drawnBpm) >= 3) { FillAll(s); InvalidateVisual(); } return; }
        if (Saver && frames.Elapsed.TotalSeconds - drawnAt < 1 / 31.0) return;
        drawnAt = frames.Elapsed.TotalSeconds;
        head += (BeatClock.Beats - last) * per; last = BeatClock.Beats;
        if (head >= w)
        {
            head -= w; old = fresh; oldLine = stale ? null : freshLine; fresh = new double[old.Length];
            first += n; var before = per; Layout(s); head *= per / before;
            Ahead(0);
        }
        else if (Math.Abs(Now - drawnBpm) >= 0.5) Ahead(head);
        InvalidateVisual();
    }

    StreamGeometry Line(double[] ys, PulseStyle s)
    {
        var g = new StreamGeometry { FillRule = FillRule.Nonzero }; double b = h * s.Base, amp = b - h * s.Top;
        using (var c = g.Open())
        {
            if (s.Pixel > 0)
            {
                // drawn in dots: one block a column, as tall as the step to the next
                double p = s.Pixel; double Snap(double at) => Math.Round((b - amp * ys[Math.Min(ys.Length - 1, (int)(at * 2))]) / p) * p;
                for (var x = 0.0; x < w; x += p)
                {
                    double top = double.MaxValue, bottom = double.MinValue;
                    for (var q = x; q <= x + p; q += 0.5) { var y = Snap(q); top = Math.Min(top, y); bottom = Math.Max(bottom, y); }
                    c.BeginFigure(new Point(x, top), true, true); c.LineTo(new Point(x + p * s.Pen, top), false, false); c.LineTo(new Point(x + p * s.Pen, bottom + p * s.Pen), false, false); c.LineTo(new Point(x, bottom + p * s.Pen), false, false);
                }
            }
            else for (var i = 0; i < ys.Length; i++) { var pt = new Point(i / 2.0, b - amp * ys[i]); if (i == 0) c.BeginFigure(pt, false, false); else c.LineTo(pt, true, true); }
        }
        g.Freeze();
        return g;
    }

    static readonly int[] bayer = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
    /// The old line between two places, thicker with dots the farther along it is.
    StreamGeometry? Dots(PulseStyle s, double from, double to)
    {
        double p = s.Pixel, b = h * s.Base, amp = b - h * s.Top; double Snap(double at) => Math.Round((b - amp * old[Math.Clamp((int)(at * 2), 0, old.Length - 1)]) / p);
        var g = new StreamGeometry();
        using (var c = g.Open())
            for (var x = from; x < to; x += p)
            {
                double top = double.MaxValue, bottom = double.MinValue; for (var q = x; q <= x + p; q += 0.5) { var y = Snap(q); top = Math.Min(top, y); bottom = Math.Max(bottom, y); }
                var col = (int)Math.Round(x / p); var level = (x - from) / Math.Max(1, to - from) * 16;
                for (var y = (int)top; y <= bottom + s.Pen - 1; y++)
                    if (bayer[(y & 3) * 4 + (col & 3)] < level) { c.BeginFigure(new Point(x, y * p), true, true); c.LineTo(new Point(x + p, y * p), false, false); c.LineTo(new Point(x + p, (y + 1) * p), false, false); c.LineTo(new Point(x, (y + 1) * p), false, false); }
            }
        g.Freeze(); return g;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var s = Skin.Current.PulseFor(size);
        if (s.Back != null) dc.DrawRectangle(s.Back, null, new Rect(RenderSize));
        if (w <= 0 || h <= 0 || fresh.Length == 0) return;
        if (s.Grid != null)
        {
            var q = s.GridStep > 0 ? s.GridStep : per / (60 / Now) / 5; var gp = new Pen(s.Grid, 1); gp.Freeze();
            for (var x = q; x < w; x += q) dc.DrawLine(gp, new Point(Math.Round(x) + 0.5, 0), new Point(Math.Round(x) + 0.5, h));
            for (var gy = q; gy < h - 3; gy += q) dc.DrawLine(gp, new Point(0, Math.Round(gy) + 0.5), new Point(w, Math.Round(gy) + 0.5));
        }
        if (stale || freshLine == null) { freshLine = Line(fresh, s); stale = false; }
        var color = s.Color(Now); var still = Look.ReduceMotion && !Still;
        Color Ink(double a) => s.Over is { } over ? Tokens.Blend(over, color, a) : Color.FromArgb((byte)(255 * a * color.A / 255), color.R, color.G, color.B);
        double Age(double x) => still ? 1 : s.Flat ? x <= head ? 1 : s.Old : 1 - (1 - s.Old) * ((x <= head ? head - x : head - x + w) / w);
        var f = Math.Min(s.Fade, w / 4);
        var brush = new LinearGradientBrush { MappingMode = BrushMappingMode.Absolute, StartPoint = new Point(0, 0), EndPoint = new Point(w, 0) };
        void Stop(double x, double a) => brush.GradientStops.Add(new GradientStop(Ink(a), Math.Clamp(x / w, 0, 1)));
        Stop(0, f > 0 ? 0 : Age(0)); if (f > 0) Stop(f, Age(f));
        if (!still && head > f + 1 && head < w - f - 1) { Stop(head, 1); Stop(head + 0.01, s.Old); }
        if (f > 0) Stop(w - f, Age(w - f)); Stop(w, f > 0 ? 0 : Age(w));
        brush.Freeze();
        void Draw(StreamGeometry g, double from, double to, bool glow = true)
        {
            if (to - from < 1) return;
            dc.PushClip(new RectangleGeometry(new Rect(from, -h, to - from, h * 3)));
            if (s.Pixel > 0) dc.DrawGeometry(brush, null, g);
            else
            {
                if (s.Glow > 0 && glow) for (var i = 3; i >= 1; i--) { var gl = brush.Clone(); gl.Opacity = s.GlowInk; gl.Freeze(); var wide = new Pen(gl, s.Width + s.Glow * i * 0.6) { LineJoin = PenLineJoin.Round }; wide.Freeze(); dc.DrawGeometry(null, wide, g); }
                var pen = new Pen(brush, s.Width) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; pen.Freeze();
                dc.DrawGeometry(null, pen, g);
            }
            dc.Pop();
        }
        if (still) { Draw(freshLine, 0, w); return; }
        var p = s.Pixel; double at = p > 0 ? Math.Floor(head / p) * p : head, back = head + s.Gap;      // a narrow gap just ahead of the pen, as on a monitor: it wipes a sliver, never a whole beat
        if (p > 0) back = Math.Ceiling(back / p) * p;
        Draw(freshLine, 0, at);
        if (p > 0 && s.Dither > 0 && back < w)
        {
            var end = Math.Min(w, back + s.Dither); if (Dots(s, back, end) is { } some) dc.DrawGeometry(Skin.B(color), null, some);
            back = end;
        }
        if (back < w) Draw(oldLine ??= Line(old, s), back, w, !s.Flat);
        var y = h * s.Base - (h * s.Base - h * s.Top) * fresh[Col(head)];
        if (p > 0 && s.Head != 0)
        {
            double cy = Math.Round(y / p), cx = at / p; int r = s.Head;
            for (var j = -r; j <= r; j++) { var half = 0; while (half < r && (half + 1) * (half + 1) + j * j <= r * r + 1) half++; if (j * j <= r * r + 1) dc.DrawRectangle(Skin.B(color), null, new Rect((cx - half) * p, (cy + j) * p, (2 * half + 1) * p, p)); }
        }
        else if (p > 0) dc.DrawRectangle(Skin.B(color), null, new Rect(at, Math.Round(y / p) * p - p, p * 2, p * 2));
        else if (s.Dot > 0) dc.DrawEllipse(Skin.B(s.DotColor ?? color), null, new Point(head, y), s.Width * s.Dot, s.Width * s.Dot);
    }

    // MARK: Battery saver: 30 frames a second is plenty

    static bool saver; static DateTime saverAt;
    static bool Saver
    {
        get
        {
            if ((DateTime.UtcNow - saverAt).TotalSeconds > 10) { saverAt = DateTime.UtcNow; try { saver = GetSystemPowerStatus(out var p) && p.Saver == 1; } catch { } }
            return saver;
        }
    }
    [StructLayout(LayoutKind.Sequential)] struct Power { public byte Ac, Flag, Percent, Saver; public int Left, Full; }
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out Power p);
}
