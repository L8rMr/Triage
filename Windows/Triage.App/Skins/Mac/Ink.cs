using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// Drawing in whole dots: patterns, stepped corners, dotted lines, and a few small pictures. Black and white, nothing between.
public static class Ink
{
    static readonly Dictionary<string, Brush> made = new();
    /// A pattern as a brush. '1' is ink. Repeats from the element's corner. `clear`: the paper is see-through.
    static Brush Tile(string key, int w, int h, Func<int, int, bool> ink, bool clear = false)
    {
        lock (made) if (made.TryGetValue(key, out var b)) return b;
        var px = new byte[w * h * 4];
        for (var y = 0; y < h; y++) for (var x = 0; x < w; x++) { var i = (y * w + x) * 4; var on = ink(x, y); px[i] = px[i + 1] = px[i + 2] = (byte)(on ? 0 : 255); px[i + 3] = (byte)(on || !clear ? 255 : 0); }
        var bmp = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); bmp.Freeze();
        var o = new ImageBrush(bmp) { TileMode = TileMode.Tile, ViewportUnits = BrushMappingMode.Absolute, Viewport = new Rect(0, 0, w, h), Stretch = Stretch.Fill };
        RenderOptions.SetBitmapScalingMode(o, BitmapScalingMode.NearestNeighbor); RenderOptions.SetCachingHint(o, CachingHint.Cache); o.Freeze();
        lock (made) made[key] = o;
        return o;
    }
    static Brush Rows(string key, params string[] rows) => Tile(key, 64, 64, (x, y) => rows[y % rows.Length][x % rows[0].Length] == '1');

    public static Brush Medium => Rows("medium", "10", "01");
    public static Brush Light => Rows("light", "1000", "0010");
    public static Brush Dark => Rows("dark", "0111", "1101");
    public static Brush Slanted => Rows("slanted", "0001", "0010", "0100", "1000");
    /// A dotted line, for a rectangle one dot high or one dot wide.
    public static Brush Dots => Tile("dots", 64, 64, (x, y) => (x + y) % 2 == 0, clear: true);
    /// Ruled paper for the heart line: a dot every `step`, and a dotted line every fifth step.
    public static Brush Paper(int step) => Tile("paper" + step, step * 5, step * 5, (x, y) => (y % step == 0 && (y == 0 ? x % 2 == 0 : x % step == 0)) || (x == 0 && y % 2 == 0));

    public static void Box(DrawingContext dc, double x, double y, double w, double h, Brush b) { if (w > 0 && h > 0) dc.DrawRectangle(b, null, new Rect(x, y, w, h)); }
    /// A one-dot frame around `fill`.
    public static void Frame(DrawingContext dc, Rect r, Brush? fill, double thick = 1)
    {
        if (fill != null) Box(dc, r.X, r.Y, r.Width, r.Height, fill);
        Box(dc, r.X, r.Y, r.Width, thick, Brushes.Black); Box(dc, r.X, r.Bottom - thick, r.Width, thick, Brushes.Black);
        Box(dc, r.X, r.Y, thick, r.Height, Brushes.Black); Box(dc, r.Right - thick, r.Y, thick, r.Height, Brushes.Black);
    }
    public static void DottedFrame(DrawingContext dc, Rect r, double corner = 0)
    {
        for (var x = r.X + corner; x < r.Right - corner; x += 2) { Box(dc, x, r.Y, 1, 1, Brushes.Black); Box(dc, x, r.Bottom - 1, 1, 1, Brushes.Black); }
        for (var y = r.Y + corner; y < r.Bottom - corner; y += 2) { Box(dc, r.X, y, 1, 1, Brushes.Black); Box(dc, r.Right - 1, y, 1, 1, Brushes.Black); }
    }
    /// A shape with stepped corners: how far in each of the first rows starts.
    static void Steps(DrawingContext dc, Rect r, int[] ins, Brush b)
    {
        for (var k = 0; k < ins.Length; k++) { Box(dc, r.X + ins[k], r.Y + k, r.Width - 2 * ins[k], 1, b); Box(dc, r.X + ins[k], r.Bottom - 1 - k, r.Width - 2 * ins[k], 1, b); }
        Box(dc, r.X, r.Y + ins.Length, r.Width, r.Height - 2 * ins.Length, b);
    }
    static readonly int[] small = { 3, 1, 1 }, inside = { 2, 1 }, ring = { 5, 3, 2, 1, 1 };
    /// A button: a one-dot line with corners of three.
    public static void Button(DrawingContext dc, Rect r, bool filled)
    {
        Steps(dc, r, small, Brushes.Black);
        if (!filled) Steps(dc, new Rect(r.X + 1, r.Y + 1, Math.Max(0, r.Width - 2), Math.Max(0, r.Height - 2)), inside, Brushes.White);
    }
    /// The three-dot ring around the button Return presses.
    public static void Ring(DrawingContext dc, Rect r)
    {
        Steps(dc, r, ring, Brushes.Black); Steps(dc, new Rect(r.X + 3, r.Y + 3, Math.Max(0, r.Width - 6), Math.Max(0, r.Height - 6)), small, Brushes.White);
    }
    public static void Shadow(DrawingContext dc, Rect r) { Box(dc, r.X + 1, r.Bottom, r.Width, 1, Brushes.Black); Box(dc, r.Right, r.Y + 1, 1, r.Height, Brushes.Black); }

    static readonly Dictionary<string, string[]> art = new()
    {
        ["up"] = new[] { "......##......", ".....#..#.....", "....#....#....", "...#......#...", "..#........#..", ".####....####.", "....#....#....", "....#....#....", "....#....#....", "....######...." },
        ["size"] = new[] { "#######...", "#.....#...", "#.....#...", "#.....####", "#.....#..#", "#.....#..#", "#######..#", "...#.....#", "...#.....#", "...#######" },
        ["x"] = new[] { "#........#", ".#......#.", "..#....#..", "...#..#...", "....##....", "....##....", "...#..#...", "..#....#..", ".#......#.", "#........#" },
        ["ring"] = new[] { "....####....", "..##....##..", ".#........#.", ".#........#.", "#..........#", "#..........#", "#..........#", "#..........#", ".#........#.", ".#........#.", "..##....##..", "....####...." },
        ["dot"] = new[] { ".####.", "######", "######", "######", "######", ".####." },
        ["corner"] = new[] { "######", "####..", "##....", "##....", "#.....", "#....." },
        ["mark"] = new[] { "#####", ".###.", "..#.." },
    };
    /// A small picture of dots. `turn`: upside down; `flip`: left to right.
    public static void Art(DrawingContext dc, string name, double x, double y, Brush? ink = null, bool turn = false, bool flip = false)
    {
        var a = art[name];
        for (var j = 0; j < a.Length; j++)
        {
            var row = a[turn ? a.Length - 1 - j : j];
            for (var i = 0; i < row.Length;)
            {
                if (row[flip ? row.Length - 1 - i : i] != '#') { i++; continue; }
                var from = i; while (i < row.Length && row[flip ? row.Length - 1 - i : i] == '#') i++;
                Box(dc, x + from, y + j, i - from, 1, ink ?? Brushes.Black);
            }
        }
    }
    public static (int w, int h) SizeOf(string name) => (art[name][0].Length, art[name].Length);

    /// A photo in black and white dots: each dot takes the nearer of the two, and its error is handed on to its neighbors.
    public static BitmapSource OneBit(BitmapSource b, int maxW, int maxH)
    {
        var k = Math.Min(1, Math.Min((double)maxW / b.PixelWidth, (double)maxH / b.PixelHeight));
        var f = new FormatConvertedBitmap(new TransformedBitmap(b, new ScaleTransform(k, k)), PixelFormats.Gray8, null, 0);
        int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h]; f.CopyPixels(px, w, 0);
        var v = new double[w * h]; for (var i = 0; i < v.Length; i++) v[i] = px[i];
        void Give(int x, int y, double e) { if (x >= 0 && x < w && y < h) v[y * w + x] += e; }
        for (var y = 0; y < h; y++)
            for (var x = 0; x < w; x++)
            {
                var i = y * w + x; var on = v[i] >= 128; var e = (v[i] - (on ? 255 : 0)) / 8; px[i] = (byte)(on ? 255 : 0);
                Give(x + 1, y, e); Give(x + 2, y, e); Give(x - 1, y + 1, e); Give(x, y + 1, e); Give(x + 1, y + 1, e); Give(x, y + 2, e);
            }
        var o = BitmapSource.Create(w, h, 96, 96, PixelFormats.Gray8, null, px, w); o.Freeze();
        return o;
    }
}

/// A pattern or a line that fills its place: "medium", "light", "dark", "slanted", "black", "dots" (a dotted line).
public sealed class Pat : FrameworkElement
{
    public static readonly DependencyProperty KindProperty = DependencyProperty.Register(nameof(Kind), typeof(string), typeof(Pat), new FrameworkPropertyMetadata("light", FrameworkPropertyMetadataOptions.AffectsRender));
    public string Kind { get => (string)GetValue(KindProperty); set => SetValue(KindProperty, value); }
    public Pat() { SnapsToDevicePixels = true; IsHitTestVisible = false; }
    public Pat(string kind) : this() => Kind = kind;
    public static Pat Across(bool dotted = true) => new(dotted ? "dots" : "black") { Height = 1, VerticalAlignment = VerticalAlignment.Bottom };
    public static Pat Down(bool dotted = true) => new(dotted ? "dots" : "black") { Width = 1 };
    public static Brush Of(string kind) => kind switch { "medium" => Ink.Medium, "dark" => Ink.Dark, "slanted" => Ink.Slanted, "black" => Brushes.Black, "dots" => Ink.Dots, "white" => Brushes.White, _ => Ink.Light };
    protected override void OnRender(DrawingContext dc) => dc.DrawRectangle(Of(Kind), null, new Rect(RenderSize));
}

/// One of the small pictures, in the middle of its place.
public sealed class Dot : FrameworkElement
{
    public string Kind { get; set; } = "up"; public bool Turn { get; set; } public bool Flip { get; set; }
    public static readonly DependencyProperty DownProperty = DependencyProperty.Register(nameof(Down), typeof(bool), typeof(Dot), new FrameworkPropertyMetadata(false, FrameworkPropertyMetadataOptions.AffectsRender));
    public bool Down { get => (bool)GetValue(DownProperty); set => SetValue(DownProperty, value); }
    public Dot() { SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc)
    {
        dc.DrawRectangle(Down ? Brushes.Black : Brushes.White, null, new Rect(RenderSize)); var (w, h) = Ink.SizeOf(Kind);
        Ink.Art(dc, Kind, Math.Floor((ActualWidth - w) / 2), Math.Floor((ActualHeight - h) / 2), Down ? Brushes.White : null, Turn, Flip);
    }
}

/// A bar: what's used in a pattern, a black part for what you can act on, and white for the rest.
public sealed class MacBar : FrameworkElement
{
    readonly (string kind, double share)[] parts;
    public MacBar(double height, params (string kind, double share)[] parts) { this.parts = parts; Height = height; SnapsToDevicePixels = true; }
    /// The place on it where Triage speaks up.
    public double? Mark;
    protected override void OnRender(DrawingContext dc)
    {
        double w = Math.Round(ActualWidth), h = Height, x = 0; if (w < 4) return;
        Ink.Frame(dc, new Rect(0, 0, w, h), Brushes.White);
        foreach (var (kind, share) in parts)
        {
            var to = Math.Min(w - 1, Math.Max(x + (share > 0 ? 3 : 0), x + Math.Round(share * w))); if (to <= x) continue;
            Ink.Box(dc, Math.Max(1, x), 1, to - Math.Max(1, x), h - 2, Pat.Of(kind)); if (to < w - 1) Ink.Box(dc, to, 0, 1, h, Brushes.Black);
            x = to;
        }
        if (Mark is double m) MacSkin.PaintMark(dc, new Rect(0, 0, w, h), m);
    }
}
