using System;
using System.Collections.Concurrent;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// Drawing in whole device pixels, for the looks from when every line was one (Windows 95 and XP). A line is `One` wide: one pixel up
/// to 199%, two from 200%, so nothing is ever blurred or uneven, whatever Windows' scaling is.
readonly struct Px
{
    /// For the build's pictures: pretend the screen is at this scale.
    public static double? Test;
    /// Device pixels to a unit where the window is.
    public static double Scale => Test ?? VisualTreeHelper.GetDpi((Visual?)TriageApplication.Current?.Main ?? new DrawingVisual()).DpiScaleX;

    readonly DrawingContext dc;
    public readonly double K, One;
    public Px(DrawingContext dc, double k) { this.dc = dc; K = k; One = Dot(k); }
    public static double Dot(double k) => Math.Max(1, Math.Floor(k + 0.01)) / k;

    public double S(double v) => Math.Round(v * K) / K;
    public Rect S(Rect r) { double x = S(r.X), y = S(r.Y); return new Rect(x, y, Math.Max(0, S(r.Right) - x), Math.Max(0, S(r.Bottom) - y)); }

    public void Fill(Brush b, double x, double y, double w, double h) { if (w > 0 && h > 0) dc.DrawRectangle(b, null, new Rect(x, y, w, h)); }
    public void Fill(Brush b, Rect r) => Fill(b, r.X, r.Y, r.Width, r.Height);

    /// One line around, light on the top and left; where they meet, the bottom and right win. Gives back what's inside.
    public Rect Ring(Rect r, Brush tl, Brush br)
    {
        if (r.Width < 2 * One || r.Height < 2 * One) return r;
        Fill(tl, r.X, r.Y, r.Width, One); Fill(tl, r.X, r.Y, One, r.Height);
        Fill(br, r.X, r.Bottom - One, r.Width, One); Fill(br, r.Right - One, r.Y, One, r.Height);
        return new Rect(r.X + One, r.Y + One, r.Width - 2 * One, r.Height - 2 * One);
    }

    /// A small picture written as rows of dots ('#'), its top left at (x, y).
    public void Dots(string[] rows, Brush b, double x, double y)
    {
        for (var j = 0; j < rows.Length; j++)
            for (var i = 0; i < rows[j].Length; i++)
            {
                if (rows[j][i] != '#') continue;
                var from = i; while (i + 1 < rows[j].Length && rows[j][i + 1] == '#') i++;
                Fill(b, x + from * One, y + j * One, (i - from + 1) * One, One);
            }
    }
    /// The same, in the middle of a rectangle.
    public void Dots(string[] rows, Brush b, Rect r, double dx = 0, double dy = 0) =>
        Dots(rows, b, S(r.X + Math.Floor((r.Width - rows[0].Length * One) / 2 * K) / K) + dx, S(r.Y + Math.Floor((r.Height - rows.Length * One) / 2 * K) / K) + dy);

    static readonly ConcurrentDictionary<(Color, Color, double), ImageBrush> checks = new();
    /// Every other dot: toolbar buttons that are on, scroll bars, and dotted lines (one dot thick). `b` can be transparent.
    public static ImageBrush Check(Color a, Color b, double k) => checks.GetOrAdd((a, b, k), _ =>
    {
        int n = (int)Math.Round(Dot(k) * k), side = 16 * n; var px = new byte[side * side * 4];
        for (var y = 0; y < side; y++)
            for (var x = 0; x < side; x++)
            {
                var c = (x / n + y / n) % 2 == 0 ? a : b; var i = (y * side + x) * 4;
                px[i] = c.B; px[i + 1] = c.G; px[i + 2] = c.R; px[i + 3] = c.A;
            }
        var m = BitmapSource.Create(side, side, 96, 96, PixelFormats.Bgra32, null, px, side * 4); m.Freeze();
        var o = new ImageBrush(m) { TileMode = TileMode.Tile, Stretch = Stretch.Fill, ViewportUnits = BrushMappingMode.Absolute, Viewport = new Rect(0, 0, side / k, side / k) }; o.Freeze();
        return o;
    });
    /// A dotted box, one dot thick.
    public void Dotted(Rect r, Brush b) { Fill(b, r.X, r.Y, r.Width, One); Fill(b, r.X, r.Bottom - One, r.Width, One); Fill(b, r.X, r.Y + One, One, r.Height - 2 * One); Fill(b, r.Right - One, r.Y + One, One, r.Height - 2 * One); }
}
