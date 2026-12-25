using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// Aqua's colors and gels, made once, and the few shapes everything is drawn with.
static class Aq
{
    public static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    public static SolidColorBrush S(uint v) => Skin.B(C(v));
    public static SolidColorBrush Black(double a) => Skin.B(Color.FromArgb((byte)(a * 255), 0, 0, 0));
    public static SolidColorBrush White_(double a) => Skin.B(Color.FromArgb((byte)(a * 255), 255, 255, 255));
    public static Brush G(bool down, params (double at, uint c)[] stops)
    {
        var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = down ? new Point(0, 1) : new Point(1, 0) }; foreach (var (at, c) in stops) g.GradientStops.Add(new GradientStop(C(c), at)); g.Freeze(); return g;
    }
    static Brush Edge(uint top, uint sides, uint bottom) => G(true, (0, top), (0.12, sides), (0.88, sides), (1, bottom));

    public static readonly Brush White = G(true, (0, 0xFFFFFF), (0.44, 0xF4F4F4), (0.5, 0xE3E3E3), (0.78, 0xF1F1F1), (1, 0xFFFFFF)), Blue = G(true, (0, 0xE1EFFD), (0.44, 0xA7CEF5), (0.5, 0x6FB0EE), (0.76, 0x8FC8F8), (1, 0xC9ECFF)), Pressed = G(true, (0, 0x9FC3EC), (0.44, 0x6CA5E4), (0.5, 0x4589D8), (0.76, 0x64A9EC), (1, 0x9AD2F8)),
        Off = G(true, (0, 0xFAFAFA), (0.48, 0xF0F0F0), (0.52, 0xEAEAEA), (1, 0xF6F6F6)), Segment = G(true, (0, 0xFFFFFF), (0.44, 0xF4F4F4), (0.5, 0xE0E0E0), (1, 0xF3F3F3)), SegmentOn = G(true, (0, 0x8F8F8F), (0.45, 0xB7B7B7), (0.5, 0xA9A9A9), (1, 0xC9C9C9)),
        BarBlue = G(true, (0, 0xD8EAFC), (0.42, 0x8DBFF1), (0.5, 0x4F97E3), (0.78, 0x7FBEF4), (1, 0xC5EBFF)), BarGreen = G(true, (0, 0xE4F9D6), (0.42, 0xA4DB82), (0.5, 0x63B33C), (0.78, 0x93D66C), (1, 0xD6F9BE)), BarAmber = G(true, (0, 0xFFF0CF), (0.42, 0xFAC96F), (0.5, 0xE89C22), (0.78, 0xFBCB67), (1, 0xFFF0BC)), BarEmpty = G(true, (0, 0xD3D3D3), (0.6, 0xF9F9F9), (1, 0xFFFFFF)),
        Chrome = G(true, (0, 0xEDEDED), (0.33, 0xDADADA), (1, 0xBEBEBE)), ChromeOff = G(true, (0, 0xF4F4F4), (1, 0xE2E2E2)), Bottom = G(true, (0, 0xF2F2F2), (1, 0xD2D2D2)), Strip = G(true, (0, 0xF4F4F4), (1, 0xD6D6D6)),
        Head = G(true, (0, 0xFFFFFF), (0.48, 0xF1F1F1), (0.52, 0xE1E1E1), (1, 0xF4F4F4)), HeadOn = G(true, (0, 0xE1EFFD), (0.46, 0xA7CEF5), (0.52, 0x79B5EE), (1, 0xBDE3FF)), Source = G(true, (0, 0x4576C6), (1, 0x2A58AE)), MenuHot = G(true, (0, 0x3E70C9), (1, 0x2A5AB4)), Badge = G(true, (0, 0xEE8D86), (0.48, 0xD9352B), (0.52, 0xC10B06), (1, 0xC91D12)),
        Glass = G(true, (0, 0xCBD5B0), (0.6, 0xE6EDD0), (1, 0xDEE7C5)), ThumbDown = G(false, (0, 0x5CA0E8), (0.3, 0xC4E1FB), (0.55, 0x7DB6EF), (1, 0xA9DAFC)), ThumbAcross = G(true, (0, 0x5CA0E8), (0.3, 0xC4E1FB), (0.55, 0x7DB6EF), (1, 0xA9DAFC)), Groove = G(true, (0, 0x8C8C8C), (1, 0xDCDCDC)), Tick = G(true, (0, 0xEDEDED), (1, 0xFFFFFF)), TickOn = G(true, (0, 0xD5E8FC), (0.45, 0x8DBFF1), (0.52, 0x5CA3EA), (1, 0xB4E2FF));
    public static readonly Brush WhiteEdge = Edge(0x9B9B9B, 0x868686, 0x6E6E6E), BlueEdge = Edge(0x2F5F9E, 0x24528F, 0x1D467D), OffEdge = Edge(0xC0C0C0, 0xB5B5B5, 0xABABAB), SegmentEdge = Edge(0x8E8E8E, 0x7D7D7D, 0x6A6A6A), SearchEdge = Edge(0x6F6F6F, 0x949494, 0xB0B0B0);
    public static readonly Brush Shine = Fade(0x80, 0x14), Dim = S(0x555555), OffInk = S(0x6B6B6B), Etch = S(0xC2C2C2), Sel = S(0x3568C4), Row = S(0xEDF3FE), Ink = S(0x26331A), Ink2 = S(0x46532F), GlassEdge = S(0x6C7659), Ring = Skin.B(Color.FromArgb(0xB8, 0x3A, 0x7A, 0xD9)), GridLine = Skin.B(Color.FromArgb(0x57, 0x7E, 0x8C, 0x5C)), GlassLine = Skin.B(Color.FromArgb(0x90, 0x7E, 0x8C, 0x5C));
    static Brush Fade(byte a, byte b) { var g = new LinearGradientBrush(Color.FromArgb(a, 255, 255, 255), Color.FromArgb(b, 255, 255, 255), 90); g.Freeze(); return g; }
    /// The display's ink: dark, and dark red when the computer is working hard.
    public static Brush InkNow => BpmWord.Level(Vitals.Bpm) == 2 ? S(0x9C1408) : Ink;

    static readonly ConcurrentDictionary<double, Brush> stripes = new();
    /// Pinstripes: two light, two a little darker, in whole pixels at any scaling.
    public static Brush Stripes(double k) => stripes.GetOrAdd(k, _ =>
    {
        int n = Math.Max(1, (int)Math.Round(2 * k)), h = 16 * n * 2; var px = new byte[8 * h * 4];
        for (var y = 0; y < h; y++) for (var x = 0; x < 8; x++) { var i = (y * 8 + x) * 4; px[i] = px[i + 1] = px[i + 2] = (byte)(y / n % 2 == 0 ? 0xEC : 0xE6); px[i + 3] = 255; }
        var m = BitmapSource.Create(8, h, 96, 96, PixelFormats.Bgra32, null, px, 32); m.Freeze();
        var b = new ImageBrush(m) { TileMode = TileMode.Tile, Stretch = Stretch.Fill, ViewportUnits = BrushMappingMode.Absolute, Viewport = new Rect(0, 0, 8 / k, h / k) }; RenderOptions.SetBitmapScalingMode(b, BitmapScalingMode.NearestNeighbor); RenderOptions.SetCachingHint(b, CachingHint.Cache); b.Freeze(); return (Brush)b;
    });

    /// A rounded shape with a line that's darker at the bottom, and (raised) a small shadow under it.
    public static void Pill(DrawingContext dc, Rect r, Brush? fill, Brush? edge, double radius, bool raised = false)
    {
        var k = Px.Scale; var o = Px.Dot(k); r = new Px(dc, k).S(r); if (r.Width <= 2 * o || r.Height <= 2 * o) return; radius = Math.Min(radius, Math.Min(r.Width, r.Height) / 2);
        if (raised) { dc.DrawRoundedRectangle(Black(0.13), null, new Rect(r.X - 0.5, r.Y + 1, r.Width + 1, r.Height + 1), radius, radius); dc.DrawRoundedRectangle(Black(0.13), null, new Rect(r.X, r.Y + 1, r.Width, r.Height), radius, radius); }
        Pen? pen = null; if (edge != null) { pen = new Pen(edge, o); pen.Freeze(); } var i = edge == null ? r : new Rect(r.X + o / 2, r.Y + o / 2, r.Width - o, r.Height - o); dc.DrawRoundedRectangle(fill, pen, i, Math.Max(0, radius - o / 2), Math.Max(0, radius - o / 2));
    }
    /// A square one: its four edges each have a color, as on a sunken list or field.
    public static void Sunk(DrawingContext dc, Rect r, Brush? fill, uint top, uint sides, uint bottom, bool shade = true)
    {
        var p = new Px(dc, Px.Scale); var o = p.One; r = p.S(r); if (fill != null) p.Fill(fill, r);
        if (shade) { p.Fill(Black(0.10), r.X + o, r.Y + o, r.Width - 2 * o, o); p.Fill(Black(0.04), r.X + o, r.Y + 2 * o, r.Width - 2 * o, o); }
        p.Fill(S(sides), r.X, r.Y, o, r.Height); p.Fill(S(sides), r.Right - o, r.Y, o, r.Height); p.Fill(S(bottom), r.X, r.Bottom - o, r.Width, o); p.Fill(S(top), r.X, r.Y, r.Width, o);
    }
    public static void Halo(DrawingContext dc, Rect r, double radius) { var pen = new Pen(Ring, 3); pen.Freeze(); dc.DrawRoundedRectangle(null, pen, new Rect(r.X - 1.5, r.Y - 1.5, r.Width + 3, r.Height + 3), radius + 1.5, radius + 1.5); }
    public static void Bar(DrawingContext dc, Rect r, params (double part, Brush fill, uint end)[] parts)
    {
        var p = new Px(dc, Px.Scale); var o = p.One; r = p.S(r); p.Fill(Brushes.White, r.X, r.Bottom, r.Width, o); p.Fill(BarEmpty, r); var x = r.X + o; var room = r.Width - 2 * o;
        foreach (var (part, fill, end) in parts) { var w = p.S(room * Math.Clamp(part, 0, 1)); if (part > 0) w = Math.Max(w, 3); w = Math.Min(w, r.Right - o - x); if (w <= 0) continue; p.Fill(fill, x, r.Y + o, w, r.Height - 2 * o); p.Fill(S(end), x + w - o, r.Y + o, o, r.Height - 2 * o); x += w; }
        Sunk(dc, r, null, 0x7E7E7E, 0xA2A2A2, 0xB8B8B8, false);
    }
}

/// Aqua, the summer of 2007: pinstripes, gel buttons, a toolbar of drawn pictures, sheets that slide from under it, and the heart on a
/// pale green display set into the window. The blue button beats with it.
[Skin("aqua")]
public sealed partial class AquaSkin : Skin
{
    internal static double Big => Math.Max(1, Look.TextScale);
    /// A control's height with larger text: the same share bigger, rounded to two.
    internal static double Up(double v) => Big <= 1 ? v : Math.Round(v * Big / 2) * 2;
    /// The toolbar: pictures of 32 and one line of words, which stop growing at 14.
    internal static double BarHeight => 44 + Math.Round(14 * Math.Min(1.27, Big));
    public override bool WholeRows => true;
    internal static AquaSkin Me => Worn<AquaSkin>.Now;

    public override double Leading(double size) => size switch { <= 10 => 13, <= 11 => 14, <= 12 => 15, <= 13 => 16, <= 18 => 24, _ => double.NaN };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Normal;
    public override double ChartWord => 10;
    public override FontFamily Mono => Kit.Font("Go Mono", "Consolas");
    /// A line of text at one of this theme's own sizes: 10, 11, 12, 13, 18.
    internal TextBlock W(string text, double size = 13, bool bold = false, Brush? ink = null, bool wrap = false)
    {
        var t = new TextBlock { Text = text, FontFamily = Font, FontSize = size * Look.TextScale, FontWeight = bold ? FontWeights.Bold : FontWeights.Normal, Foreground = ink ?? Brushes.Black, TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        if (Leading(size) is var l && !double.IsNaN(l)) { t.LineHeight = l * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; } return t;
    }
    /// Some of it in bold ("**1 thing needs you.** The rest is fine.") or, between tildes, in gray.
    internal TextBlock Rich(string marked, double size = 13, bool wrap = false)
    {
        var t = W("", size, wrap: wrap); t.Inlines.Clear(); var bold = false; foreach (var p in marked.Split("**")) { var gray = false; foreach (var q in p.Split('~')) { if (q.Length > 0) { var r = new Run(q) { FontWeight = bold ? FontWeights.Bold : FontWeights.Normal }; if (gray) r.Foreground = Aq.Dim; t.Inlines.Add(r); } gray = !gray; } bold = !bold; } return t;
    }
    /// Words pressed into gray metal: a white copy one down.
    internal FrameworkElement Etched(TextBlock t) { var low = new TextBlock { Text = t.Text, FontFamily = t.FontFamily, FontSize = t.FontSize, FontWeight = t.FontWeight, LineHeight = t.LineHeight, LineStackingStrategy = t.LineStackingStrategy, TextTrimming = t.TextTrimming, HorizontalAlignment = t.HorizontalAlignment, VerticalAlignment = t.VerticalAlignment, Foreground = Aq.White_(0.65), RenderTransform = new TranslateTransform(0, 1) }; return new Grid { Children = { low, t }, IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center }; }

    protected override void Prepare()
    {
        T.Edge = Aq.C(0xB4B4B4); T.LineUp = Aq.C(0xD4D4D4); T.Faint = Aq.C(0x6B6B6B); T.Hover = Aq.C(0xECECEC); T.Track = T.TrackUp = Aq.C(0xDADADA); T.WindowEdge = Aq.C(0x868686); T.WarnInk = Colors.White; T.Accent = Aq.C(0x2A5AB4); T.Busy = Aq.C(0x8A5A08); T.Shade = Colors.Transparent;
    }
    public override bool TakesColors => false;
    public override WindowShape Shape => new(Round: false, Shadow: true, Corners: new CornerRadius(6, 6, 0, 0));
    public override double Corner(Part p) => p switch { Part.Main or Part.Other or Part.Chip or Part.Search or Part.Radio or Part.Knob or Part.Badge or Part.Toast => 99, Part.Icon or Part.Choice or Part.ChoiceFrame or Part.Popup => 5, Part.Tick or Part.Switch => 3, _ => 0 };
    public override Color Beat(double bpm) => BpmWord.Level(bpm) == 2 ? Aq.C(0x9C1408) : Aq.C(0x26331A);
    public override Color Series(string key) => Aq.C(0x2B5C9A);
    public override Brush Shade => Brushes.Transparent;
    public override Thickness SignPad => new(6, 0, -3, 0);

    public override PulseStyle Pulse(PulseSize size)
    {
        var (width, speed, gap) = size switch { PulseSize.Big => (2.2, 122.0, 18.0), PulseSize.Heart => (2.6, 150, 22), PulseSize.Panel => (2, 88, 12), _ => (1.6, 68, 9) };
        return new PulseStyle { Width = width, Speed = speed, Gap = gap, Old = 0.48, Flat = true, Fade = 0, Dot = 1.35, Base = 0.74, Top = 0.16, Color = Beat };
    }

    // MARK: Painting

    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (r.Width < 3 || r.Height < 1) return; var p = new Px(dc, Px.Scale); var o = p.One;
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip:
                var blue = s.Down || part == Part.Main && !s.Off; if (s.Focus) Aq.Halo(dc, r, Math.Min(r.Height / 2, 14));
                Aq.Pill(dc, r, s.Off ? Aq.Off : s.Down ? Aq.Pressed : s.On ? Aq.SegmentOn : blue ? Aq.Blue : Aq.White, s.Off ? Aq.OffEdge : blue ? Aq.BlueEdge : Aq.WhiteEdge, Math.Min(r.Height / 2, 14), !s.Off); return;
            case Part.Icon:
                if (s.Focus) Aq.Halo(dc, r, 5); Aq.Pill(dc, r, s.Off ? Aq.Off : s.Down || s.On ? Aq.SegmentOn : Aq.Segment, s.Off ? Aq.OffEdge : Aq.SegmentEdge, 5); return;
            case Part.Popup:
                if (s.Focus) Aq.Halo(dc, r, 5); Aq.Pill(dc, r, s.Off ? Aq.Off : s.Down ? Aq.SegmentOn : Aq.White, s.Off ? Aq.OffEdge : Aq.WhiteEdge, 5, !s.Off); var cap = new Rect(r.Right - Math.Min(20, r.Height), r.Y, Math.Min(20, r.Height), r.Height);
                dc.PushClip(new RectangleGeometry(p.S(cap))); Aq.Pill(dc, new Rect(cap.X - 8, r.Y, cap.Width + 8, r.Height), s.Off ? Aq.Off : Aq.Blue, s.Off ? Aq.OffEdge : Aq.BlueEdge, 5); p.Fill(s.Off ? Aq.S(0xB5B5B5) : Aq.S(0x2B5C9A), p.S(cap.X), r.Y + o, o, r.Height - 2 * o); dc.Pop();
                double cx = cap.X + cap.Width / 2 + 0.5, cy = r.Y + r.Height / 2, q = Math.Min(3.4, r.Height * 0.17); MarkAq.Solid(dc, s.Off ? Aq.OffInk : Brushes.Black, cx - q, cy - 1.7, cx + q, cy - 1.7, cx, cy - 1.7 - q * 1.4); MarkAq.Solid(dc, s.Off ? Aq.OffInk : Brushes.Black, cx - q, cy + 1.7, cx + q, cy + 1.7, cx, cy + 1.7 + q * 1.4); return;
            case Part.ChoiceFrame: Aq.Pill(dc, r, Aq.Segment, Aq.SegmentEdge, 5); return;
            case Part.Tick or Part.Switch or Part.Radio:
                var side = Math.Min(r.Width, r.Height); var b = p.S(new Rect(r.X + (r.Width - side) / 2, r.Y + (r.Height - side) / 2, side, side)); var round = part == Part.Radio ? side / 2 : 3; if (s.Focus) Aq.Halo(dc, b, round); var lit = (s.On || s.Partial) && !s.Off;
                Aq.Pill(dc, b, s.Off ? Aq.Off : s.Down ? Aq.Pressed : lit ? Aq.TickOn : Aq.Tick, s.Off ? Aq.OffEdge : lit || s.Down ? Aq.S(0x24528F) : Aq.S(0x7D7D7D), round, !s.Off); if (!lit && !s.Off && !s.Down && part != Part.Radio) p.Fill(Aq.Black(0.10), b.X + 2 * o, b.Y + o, b.Width - 4 * o, o);
                var ink = s.Off ? Aq.OffInk : Brushes.Black; if (part == Part.Radio) { if (s.On) dc.DrawEllipse(ink, null, new Point(b.X + side / 2, b.Y + side / 2), side * 0.19, side * 0.19); }
                else if (s.Partial) p.Fill(ink, p.S(new Rect(b.X + side * 0.22, b.Y + side * 0.42, side * 0.56, side * 0.15)));
                else if (s.On) { var pen = new Pen(ink, side * 0.157); pen.Freeze(); Point A(double x, double y) => new(b.X + side * x, b.Y + side * y); var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(A(0.25, 0.36), false, false); c.LineTo(A(0.5, 0.65), true, false); c.LineTo(A(0.98, -0.12), true, false); } g.Freeze(); dc.DrawGeometry(null, pen, g); }
                return;
            case Part.Field or Part.Code: if (s.Focus) Aq.Halo(dc, r, 0); Aq.Sunk(dc, r, s.Off ? Aq.S(0xF4F4F4) : Brushes.White, 0x6F6F6F, 0xA9A9A9, 0xC6C6C6); return;
            case Part.Search:
                if (s.Focus) Aq.Halo(dc, r, r.Height / 2); dc.DrawRoundedRectangle(Aq.White_(0.8), null, new Rect(r.X, r.Y + 1, r.Width, r.Height), r.Height / 2, r.Height / 2); Aq.Pill(dc, r, Brushes.White, Aq.SearchEdge, 99);
                dc.PushClip(new RectangleGeometry(new Rect(r.X, r.Y + 1, r.Width, 3))); Aq.Pill(dc, new Rect(r.X + 1, r.Y + 1, r.Width - 2, r.Height - 2), null, Aq.Black(0.13), 99); dc.Pop(); return;
            case Part.Nav:      // an item of the toolbar
                if (s.On || s.Down) { var a = p.S(r); p.Fill(NavOn, a); p.Fill(Aq.Black(0.27), a.X, a.Y, o, a.Height); p.Fill(Aq.Black(0.27), a.Right - o, a.Y, o, a.Height); p.Fill(Aq.Black(0.07), a.X + o, a.Y, o, a.Height); p.Fill(Aq.Black(0.07), a.Right - 2 * o, a.Y, o, a.Height); } if (s.Focus) FocusRing(dc, part, r); return;
            case Part.NavChild: if (s.On) { p.Fill(Aq.Source, p.S(r)); p.Fill(Aq.S(0x2C5AA6), p.S(r.X), p.S(r.Y), r.Width, o); } else if (s.Down) p.Fill(Aq.Black(0.08), r); if (s.Focus) FocusRing(dc, part, r); return;
            case Part.Row:
                var w = p.S(r); p.Fill(s.On ? Aq.Sel : s.Alt ? Aq.Row : Brushes.White, w);
                if (!s.Partial) { var line = Aq.S(0xB4B4B4); p.Fill(line, w.X, w.Y, o, w.Height); p.Fill(line, w.Right - o, w.Y, o, w.Height); p.Fill(Aq.S(0xC4C4C4), w.X, w.Bottom, w.Width, o); }      // the last line shows only under the last row
                if (s.Focus) FocusRing(dc, part, r); return;
            case Part.MenuItem: if (s.Hover || s.On) p.Fill(Aq.MenuHot, p.S(r)); return;
            case Part.MenuLine: p.Fill(Aq.S(0xC8C8C8), p.S(new Rect(r.X, r.Y + Math.Floor(r.Height / 2), r.Width, 1))); return;
            case Part.Page or Part.Window: p.Fill(Aq.Stripes(p.K), r); return;
            case Part.Side: p.Fill(Aq.S(0xE3E9F1), r); p.Fill(Aq.S(0x9AA3AE), p.S(r.Right - 1), r.Y, o, r.Height); return;
            case Part.Card or Part.Need or Part.Well: Aq.Sunk(dc, r, Brushes.White, 0x8A8A8A, 0xB4B4B4, 0xC4C4C4, false); return;
            case Part.Menu or Part.Panel: var m = p.S(r); p.Fill(Aq.S(0xFCFCFC), m); p.Ring(m, Aq.S(0xB0B0B0), Aq.S(0x9A9A9A)); return;
            case Part.Dialog: var d = p.S(r); p.Fill(Aq.S(0xF1F1F1), d); p.Ring(d, Aq.S(0x868686), Aq.S(0x868686)); return;
            case Part.Tip: var t = p.S(r); p.Fill(Aq.S(0xFFFFC7), t); p.Ring(t, Aq.S(0xC9C98F), Aq.S(0xC9C98F)); return;
            case Part.Toast: Aq.Pill(dc, r, Aq.Bottom, Aq.WhiteEdge, 12, true); return;
            case Part.Tag: Aq.Pill(dc, r, Aq.S(0xF4F4F4), Aq.S(0xB4B4B4), 99); return;
            case Part.Badge: Aq.Pill(dc, r, Aq.Badge, null, 99); return;
            case Part.Thumb:
                var up = r.Height >= r.Width; var tb = up ? new Rect(r.X + 1, r.Y, r.Width - 1, r.Height) : new Rect(r.X, r.Y + 1, r.Width, r.Height - 1); Aq.Pill(dc, tb, up ? Aq.ThumbDown : Aq.ThumbAcross, Aq.S(0x2B5C9A), 7); if (up) for (var y = tb.Y + 9; y < tb.Bottom - 9; y += 6) p.Fill(Aq.White_(0.22), p.S(new Rect(tb.X + 1, y, tb.Width - 2, 3))); else for (var x = tb.X + 9; x < tb.Right - 9; x += 6) p.Fill(Aq.White_(0.22), p.S(new Rect(x, tb.Y + 1, 3, tb.Height - 2))); if (s.Down) Aq.Pill(dc, tb, Aq.Black(0.12), null, 7); return;
            case Part.Knob: Aq.Pill(dc, r, s.Off ? Aq.Off : s.Down ? Aq.Pressed : Aq.Blue, s.Off ? Aq.OffEdge : Aq.S(0x2B5C9A), 99, true); return;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    static readonly Brush NavOn = Shaded(); static Brush Shaded() { var g = new LinearGradientBrush(Color.FromArgb(26, 0, 0, 0), Color.FromArgb(44, 0, 0, 0), 90); g.Freeze(); return g; }
    protected override void FocusRing(DrawingContext dc, Part part, Rect r) { if (r.Width < 6 || r.Height < 6) return; var pen = new Pen(Aq.Ring, 3); pen.Freeze(); dc.DrawRoundedRectangle(null, pen, new Rect(r.X + 1.5, r.Y + 1.5, r.Width - 3, r.Height - 3), 3, 3); }

    public override Brush InkOf(Part part, State s) => s.Off ? Aq.OffInk : part switch { Part.MenuItem when s.Hover || s.On => Brushes.White, Part.NavChild or Part.Row when s.On => Brushes.White, Part.Badge => Brushes.White, _ => Brushes.Black };
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other => new(14, 0, 14, 0), Part.Chip or Part.Link => new(10, 0, 10, 0), Part.Choice => new(12, 0, 12, 0), Part.ChoiceFrame => new(0), Part.Nav => new(6, 0, 6, 0), Part.NavChild => new(12, 0, 8, 0), Part.Field => new(5, 0, 5, 0), Part.Search => new(6, 0, 8, 0), Part.Popup => new(9, 0, 26, 0), Part.Menu => new(0, 4, 0, 4), Part.MenuItem => new(21, 0, 21, 0), Part.MenuLine => new(1, 0, 1, 0),
        Part.Tip => new(5, 2, 5, 3), Part.Card => new(14), Part.Need => new(12, 10, 12, 10), Part.Well => new(1), Part.Code => new(8, 6, 8, 6), Part.Dialog => new(24, 20, 20, 20), Part.Toast => new(14, 0, 10, 0), Part.Tag => new(7, 0, 7, 0), Part.Badge => new(4, 0, 4, 0), _ => new(0),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other => Up(small ? 17 : 20), Part.Chip or Part.Link => Up(17), Part.Icon => Up(21), Part.Choice or Part.ChoiceFrame => Up(23), Part.Popup => Up(20), Part.Field or Part.Search => Up(22), Part.Nav => BarHeight, Part.NavChild => Up(22), Part.Row => Up(20), Part.Line => Up(44), Part.MenuItem => Up(19), Part.MenuLine => 13, Part.Head => Up(17), Part.Tick or Part.Radio or Part.Switch => 14, Part.Badge => Up(14), Part.Tag => Up(17), Part.Toast => Up(34), Part.Knob => 15, _ => double.NaN,
    };
    public override string PopupSign => ""; public override double KnobWidth => 15; public override double BarWidth => 15; public override double ThumbInset => 0; public override double MeterHeight => 14; public override double PanelTitle => 13;

    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        if (m.Slider) { var g = new Rect(r.X, r.Y + (r.Height - 5) / 2, r.Width, 5); dc.DrawRoundedRectangle(Brushes.White, null, new Rect(g.X, g.Y + 1, g.Width, g.Height), 2.5, 2.5); Aq.Pill(dc, g, Aq.Groove, Aq.S(0x808080), 2.5); return; }
        Aq.Bar(dc, r, (m.Fraction, m.Past ? Aq.BarAmber : m.Live ? Aq.BarBlue : Aq.BarGreen, m.Past ? 0x8A5A08u : m.Live ? 0x2B5C9Au : 0x2F6B1Eu)); if (m.Mark is not double k) return; var p = new Px(dc, Px.Scale); p.Fill(Aq.Black(0.5), p.S(r.X + r.Width * Math.Clamp(k, 0, 1)), r.Y + p.One, p.One, r.Height - 2 * p.One);      // where Triage speaks up
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Aq.Bar(dc, r, (1, on ? Aq.BarAmber : Aq.BarBlue, on ? 0x8A5A08u : 0x2B5C9Au));

    static readonly (Brush fill, uint edge)[] map = { (Aq.BarBlue, 0x2B5C9A), (Aq.BarGreen, 0x2F6B1E), (Aq.BarAmber, 0x8A5A08), (Aq.G(true, (0, 0xEADFF8), (0.42, 0xC4A9E8), (0.5, 0x9F7BD2), (0.78, 0xC0A2E6), (1, 0xE8DAFA)), 0x4C2A8A), (Aq.White, 0x868686) };
    static readonly Brush[] soft = { Aq.G(true, (0, 0xD3E7FB), (1, 0x9CC8F2)), Aq.G(true, (0, 0xD9F2C8), (1, 0xA5D886)), Aq.G(true, (0, 0xFDEBC4), (1, 0xF6CB7E)), Aq.G(true, (0, 0xE6DBF5), (1, 0xC3ABE4)), Aq.G(true, (0, 0xF7F7F7), (1, 0xDEDEDE)) };
    public override Color MapColor(int i, bool folder) => Aq.C(folder ? 0x8DBFF1u : 0xEDF3FEu);
    /// The Disk Map in gel, each folder its own color, with its name on a light plate.
    public override bool PaintMapBox(DrawingContext dc, Rect r, int i, bool folder, bool hot, string name, string size)
    {
        if (r.Width < 4 || r.Height < 4) return true; var (fill, edge) = folder ? map[i % map.Length] : (Aq.White, 0xA0A0A0u); if (folder && r.Height > 44) fill = soft[i % soft.Length]; Aq.Pill(dc, r, fill, Aq.S(edge), Math.Min(4, r.Height / 3)); if (hot) FocusRing(dc, Part.Tile, r); if (r.Width < 48 || r.Height < 24) return true;
        FormattedText F(string t, double d, FontWeight w) => new(t, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Font, FontStyles.Normal, w, FontStretches.Normal), d * Look.TextScale, Brushes.Black, Px.Scale) { MaxTextWidth = Math.Max(10, r.Width - 16), MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis };
        var a = F(name, 12, FontWeights.Bold); var b = r.Height > 46 * Big ? F(size, 11, FontWeights.Normal) : null; dc.DrawRoundedRectangle(Aq.White_(0.72), null, new Rect(r.X + 4, r.Y + 4, Math.Max(a.Width, b?.Width ?? 0) + 8, a.Height + (b?.Height ?? 0) + 3), 3, 3); dc.DrawText(a, new Point(r.X + 8, r.Y + 5)); if (b != null) dc.DrawText(b, new Point(r.X + 8, r.Y + 5 + a.Height)); return true;
    }

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 20 ? 16 : asked <= 26 ? 24 : asked <= 36 ? 32 : asked;
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        if (asked <= 14 && symbol switch { "down" or "chevron.down" => "down", "up" => "up", "forward" or "chevron.right" or "chevron" => "right", "back" or "chevron.left" => "left", "close" or "xmark" => "x", _ => null } is { } mark) return new MarkAq { Kind = mark, Width = 14, Height = 14 };
        var e = base.Icon(symbol, asked, null, on); return e is TextBlock ? new KitIcon("info", IconSize(asked)) : e;
    }
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        size = IconSize(size); if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new KitIcon(name switch { "Firefox" or "Microsoft Edge" or "Google Chrome" => "browsers", "Photos" => "picture", "Spotify" => "music", "Mail" => "send", "OneNote" => "document", "Calendar" => "history", "Calculator" => "keyboard", "Slack" => "ai", "Windows" => "computer", _ => "apps" }, size);
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size) => dir && path.EndsWith("Downloads") ? new KitIcon("download", IconSize(size)) : base.FileIcon(path, kind, dir, IconSize(size));

    // MARK: Charts, in white boxes

    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) { var e = new WaveAq(values, max > 0 ? max : Math.Max(1e-6, values.DefaultIfEmpty(0).Max() * 1.2), false) { Height = key == "app" ? 14 : height }; if (key == "app") { e.Width = 60; e.HorizontalAlignment = HorizontalAlignment.Left; } return e; }
    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels)
    {
        if (pts.Count < 2) return new Border { Height = height }; var heart = key == "heart"; var top = Math.Max(1e-6, max ?? pts.Max(p => p.v)); if (heart) top = Math.Max(120, top); double a = pts[0].t, b = Math.Max(a + 1e-6, pts[^1].t); var n = 48; var bars = new double[n]; foreach (var (t, v) in pts) { var i = Math.Clamp((int)((t - a) / (b - a) * n), 0, n - 1); bars[i] = Math.Max(bars[i], v); } for (var i = 1; i < n; i++) if (bars[i] == 0) bars[i] = bars[i - 1];
        return new Border { Child = new BarsAq(bars, top, heart ? new[] { 0.0, 40, 80, 120 } : new[] { 0, top / 2, top }, labels ?? Array.Empty<string>(), heart ? v => v >= 100 : _ => false, top >= 1e5) { Height = height + 24 } };
    }
    public override FrameworkElement BarChart(IReadOnlyList<(string label, double value)> data, string key, double height) { var top = Math.Max(1e-6, data.Select(d => d.value).DefaultIfEmpty(1).Max()); return new BarsAq(data.Select(d => d.value).ToArray(), top, new[] { 0, top }, data.Select(d => d.label).ToArray(), _ => false, top >= 1e5) { Height = height + 24, Each = true, Plain = true }; }
}

/// Small arrows and signs, drawn as shapes.
public sealed class MarkAq : FrameworkElement
{
    public static readonly DependencyProperty ForegroundProperty = TextElement.ForegroundProperty.AddOwner(typeof(MarkAq), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    string kind = ""; public string Kind { get => kind; set { kind = value; InvalidateVisual(); } } public Brush? Ink;
    public MarkAq() { IsHitTestVisible = false; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; }
    public static void Solid(DrawingContext dc, Brush b, params double[] at) { var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(at[0], at[1]), true, true); for (var i = 2; i < at.Length; i += 2) c.LineTo(new Point(at[i], at[i + 1]), false, false); } g.Freeze(); dc.DrawGeometry(b, null, g); }
    protected override void OnRender(DrawingContext dc)
    {
        var ink = Ink ?? (Brush)GetValue(ForegroundProperty); double x = ActualWidth / 2, y = ActualHeight / 2; void Line(double w, params double[] at) { var pen = new Pen(ink, w) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; pen.Freeze(); for (var i = 0; i + 3 < at.Length; i += 2) dc.DrawLine(pen, new Point(x + at[i], y + at[i + 1]), new Point(x + at[i + 2], y + at[i + 3])); }
        switch (kind)
        {
            case "down": Solid(dc, ink, x - 4, y - 2.5, x + 4, y - 2.5, x, y + 3.5); break; case "up": Solid(dc, ink, x - 4, y + 2.5, x + 4, y + 2.5, x, y - 3.5); break; case "right": Solid(dc, ink, x - 2.5, y - 4.5, x + 4.5, y, x - 2.5, y + 4.5); break; case "left": Solid(dc, ink, x + 2.5, y - 4.5, x - 4.5, y, x + 2.5, y + 4.5); break;
            case "drop": Solid(dc, ink, x - 3.5, y - 2, x + 3.5, y - 2, x, y + 3); break; case "x": Line(1.8, -3, -3, 3, 3); Line(1.8, 3, -3, -3, 3); break; case "tick": Line(1.8, -3.5, 0, -1, 3, 3.8, -4); break; case "more": Line(1.6, -4, -3, -1, 0, -4, 3); Line(1.6, 1, -3, 4, 0, 1, 3); break;
            case "grip": { var c = new Rect(0, 0, ActualWidth, ActualHeight); for (var i = 3.0; i < ActualWidth + 1; i += 4) { var a = new Pen(Aq.S(0x8B8B8B), 1); var b = new Pen(Brushes.White, 1); dc.DrawLine(a, new Point(c.Right - i, c.Bottom), new Point(c.Right, c.Bottom - i)); dc.DrawLine(b, new Point(c.Right - i + 1, c.Bottom), new Point(c.Right, c.Bottom - i + 1)); } break; }
            case "gear": { var pen = new Pen(ink, 2.4); pen.Freeze(); for (var i = 0; i < 8; i++) { var a = i * Math.PI / 4; dc.DrawLine(pen, new Point(x + 3.5 * Math.Cos(a), y + 3.5 * Math.Sin(a)), new Point(x + 6.4 * Math.Cos(a), y + 6.4 * Math.Sin(a))); } var ring = new Pen(ink, 2.6); ring.Freeze(); dc.DrawEllipse(null, ring, new Point(x, y), 3.2, 3.2); break; }
        }
    }
}

/// White, in light blue stripes a row apart, with a sunken edge. The stripes carry on down through empty space.
sealed class WellAq : Decorator
{
    readonly double row, skip; readonly bool edge;
    public WellAq(UIElement? child, double row = 0, double skip = 0, bool edge = true) { this.row = row; this.skip = skip; this.edge = edge; Child = child!; SnapsToDevicePixels = true; }
    double In => edge ? 1 : 0;
    protected override Size MeasureOverride(Size a) { Child?.Measure(new Size(Math.Max(0, a.Width - 2 * In), Math.Max(0, a.Height - 2 * In))); return Child == null ? new Size(2 * In, 2 * In) : new Size(Child.DesiredSize.Width + 2 * In, Child.DesiredSize.Height + 2 * In); }
    protected override Size ArrangeOverride(Size f) { Child?.Arrange(new Rect(In, In, Math.Max(0, f.Width - 2 * In), Math.Max(0, f.Height - 2 * In))); return f; }
    protected override void OnRender(DrawingContext dc)
    {
        var p = new Px(dc, Px.Scale); double w = ActualWidth, h = ActualHeight; p.Fill(Brushes.White, 0, 0, w, h); if (row > 4) for (var y = In + skip + row; y < h - In; y += 2 * row) p.Fill(Aq.Row, p.S(new Rect(0, y, w, Math.Min(row, h - In - y)))); if (edge) Aq.Sunk(dc, new Rect(0, 0, w, h), null, 0x8A8A8A, 0xB4B4B4, 0xC4C4C4, false);
    }
}

/// The green glass the heart is drawn on: its shine, its squares (only behind the line), and the lines between its parts. It never moves,
/// so the heart line never draws it again.
sealed class GlassAq : FrameworkElement
{
    public double From, To, Step, Below; public double? Cut; readonly double radius;
    public GlassAq(double radius = 5) { this.radius = radius; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight; if (w < 10 || h < 10) return; var p = new Px(dc, Px.Scale); var o = p.One; var r = new Rect(0, 0, w, h); dc.DrawRoundedRectangle(Brushes.White, null, new Rect(0, 1, w, h), radius, radius); dc.PushClip(new RectangleGeometry(r, radius, radius)); p.Fill(Aq.Glass, r);
        dc.DrawRoundedRectangle(Aq.Shine, null, new Rect(1, 1, w - 2, h * 0.46), 4, 4); double a = From, b = w - To, d = h - Below;
        if (Step > 0) { for (var x = a + Step; x < b; x += Step) p.Fill(Aq.GridLine, p.S(x), 0, o, d); for (var y = Step; y < d; y += Step) p.Fill(Aq.GridLine, p.S(a), p.S(y), b - a, o); }
        if (From > 0) p.Fill(Aq.GlassLine, p.S(a), 0, o, h); if (To > 0) p.Fill(Aq.GlassLine, p.S(b), 0, o, h); if (Below > 0) p.Fill(Aq.GlassLine, p.S(a), p.S(d), b - a, o);
        var ink = Color.FromRgb(40, 52, 20); foreach (var (y, k) in new[] { (0.0, 0.30), (1, 0.20), (2, 0.12), (3, 0.06), (4, 0.03) }) p.Fill(Skin.B(ink, k), 0, y, w, 1); foreach (var (x, k) in new[] { (0.0, 0.18), (1, 0.09), (2, 0.04) }) { p.Fill(Skin.B(ink, k), x, 0, 1, h); p.Fill(Skin.B(ink, k), w - 1 - x, 0, 1, h); } dc.Pop();
        Aq.Pill(dc, r, null, Aq.GlassEdge, radius);
    }
}

/// Ten small dark cells, as many lit as the reading.
sealed class CellsAq : FrameworkElement
{
    readonly double f; public CellsAq(double f) { this.f = f; Width = 65; Height = 10; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Left; }
    protected override void OnRender(DrawingContext dc) { var p = new Px(dc, Px.Scale); var n = (int)Math.Round(Math.Clamp(f, 0, 1) * 10); if (f > 0) n = Math.Max(1, n); for (var i = 0; i < 10; i++) p.Fill(i < n ? Aq.InkNow : Skin.B(Aq.C(0x26331A), 0.13), p.S(new Rect(i * 6.5, 0, 5.2, 10))); }
}

/// A thin line of recent values.
sealed class WaveAq : FrameworkElement
{
    readonly IReadOnlyList<double> values; readonly double max; readonly bool glass; public WaveAq(IReadOnlyList<double> values, double max, bool glass) { this.values = values; this.max = max; this.glass = glass; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight; if (values.Count < 2 || w < 4 || h < 4) return; var g = new StreamGeometry(); using (var c = g.Open()) { Point At(int i) => new(w * i / (values.Count - 1.0), h - 1 - (h - 2) * Math.Clamp(values[i] / max, 0, 1)); c.BeginFigure(At(0), false, false); for (var i = 1; i < values.Count; i++) c.LineTo(At(i), true, true); } g.Freeze();
        var pen = new Pen(glass ? Aq.InkNow : Aq.S(0x2B5C9A), glass ? 1.7 : 1.2) { LineJoin = PenLineJoin.Round }; pen.Freeze(); dc.DrawGeometry(null, pen, g);
    }
}

/// Blue gel columns from zero, with gray lines and numbers beside them.
sealed class BarsAq : FrameworkElement
{
    readonly double[] v; readonly double top; readonly double[] lines; readonly string[] labels; readonly Func<double, bool> amber; readonly bool bytes; public bool Each, Plain;
    public BarsAq(double[] v, double top, double[] lines, string[] labels, Func<double, bool> amber, bool bytes = false) { this.v = v; this.top = top; this.lines = lines; this.labels = labels; this.amber = amber; this.bytes = bytes; SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc)
    {
        var p = new Px(dc, Px.Scale); double w = ActualWidth, h = ActualHeight; if (w < 40 || h < 30) return; if (!Plain) Aq.Sunk(dc, new Rect(0, 0, w, h), Brushes.White, 0x8A8A8A, 0xB4B4B4, 0xC4C4C4, false); FormattedText F(string t) => new(t, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Skin.Current.Font, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), 10 * Look.TextScale, Brushes.Black, Px.Scale);
        string S(double x) => bytes ? Fmt.Bytes(x) : $"{x:0}"; var nums = lines.Select(l => F(S(l))).ToList(); double left = nums.Max(n => n.Width) + 12, right = w - 5, foot = h - (labels.Length > 0 ? 13 * Look.TextScale + 10 : 8), head = 12 * Math.Max(1, Look.TextScale), k = (foot - head) / Math.Max(1e-9, Math.Max(top, lines.Max())); double Y(double x) => p.S(foot - x * k);
        for (var i = 0; i < lines.Length; i++) { p.Fill(lines[i] == 0 ? Aq.S(0x8A8A8A) : Aq.S(0xD9D9D9), left, Y(lines[i]), right - left, p.One); dc.DrawText(nums[i], new Point(left - 7 - nums[i].Width, Y(lines[i]) - nums[i].Height / 2)); }
        double step = (right - left - 3) / Math.Max(1, v.Length), wide = Math.Max(1.5, Math.Min(step * 0.85, 40)); for (var i = 0; i < v.Length; i++) { var y = Y(v[i]); if (foot - y < 1) continue; var r = p.S(new Rect(left + 3 + i * step + (Each ? (step - wide) / 2 : 0), y, wide, foot - y)); var hot = amber(v[i]); dc.DrawRectangle(hot ? AmberUp : BlueUp, null, r); var e = Aq.S(hot ? 0x8A5A08u : 0x2B5C9Au); p.Fill(e, r.X, r.Y, p.One, r.Height); p.Fill(e, r.Right - p.One, r.Y, p.One, r.Height); p.Fill(e, r.X, r.Y, r.Width, p.One); }
        var last = double.NegativeInfinity; for (var i = 0; i < labels.Length; i++) { if (labels[i].Length == 0) continue; var t = F(labels[i]); var x = Each ? left + 3 + (i + 0.5) * step - t.Width / 2 : labels.Length == 1 ? left : left + (right - left) * i / (labels.Length - 1) - (i == 0 ? 0 : i == labels.Length - 1 ? t.Width : t.Width / 2); x = Math.Clamp(x, left - 4, right - t.Width); if (x < last + 6) continue; dc.DrawText(t, new Point(x, foot + 6)); last = x + t.Width; }
    }
    static readonly Brush BlueUp = Aq.G(false, (0, 0xD8EAFC), (0.42, 0x8DBFF1), (0.5, 0x6FAEEC), (0.78, 0x8DC6F6), (1, 0xC5EBFF)), AmberUp = Aq.G(false, (0, 0xFFF0CF), (0.42, 0xFAC96F), (0.5, 0xE89C22), (0.78, 0xFBCB67), (1, 0xFFF0BC));
}
