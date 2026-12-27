using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;

namespace Triage.App;

/// Windows 11: a soft window base, one sheet with a round corner on it, quiet cards, and one accent. Light and dark.
/// Every color comes from the kit; most are black or white at some strength, so they sit right on what's under them.
[Skin("win11")]
public sealed partial class Win11Skin : Skin
{
    internal Color C(string key) => More(key, T.Ink);
    internal Brush K(string key) => B(C(key));
    internal Brush Dim => B(T.Dim); internal Brush B0 => B(T.Line);
    internal static double Big => Math.Max(1, Look.TextScale);
    /// One whole pixel of the screen, for hairlines at 125 and 150%.
    internal static double One { get { var k = Px.Scale; return Math.Max(1, Math.Floor(k + 0.25)) / k; } }

    protected override void Prepare() { T.Hover = C("rowDown"); T.Track = T.TrackUp = C("track"); T.Edge = C("strong"); T.LineUp = T.Line; T.Faint = C("disabled"); T.Shade = C("smoke"); T.WindowEdge = Color.FromArgb(102, 117, 117, 117); T.WarnInk = T.Dark ? Colors.Black : Colors.White; }

    // MARK: Type

    static readonly FontFamily text = Kit.Font("Segoe UI Variable Text"), display = Kit.Font("Segoe UI Variable Display");
    public override FontFamily Font => text;
    public override FontFamily TitleFont => display;
    public override FontFamily NumberFont => display;
    public override double Size(double asked) => asked switch { <= 12 => 12, < 18 => 14, < 23 => 20, <= 30 => 28, _ => 68 };
    public override double Leading(double size) => size switch { <= 12 => 16, <= 14 => 20, <= 18 => 24, <= 20 => 28, <= 28 => 36, _ => 72 };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.SemiBold : FontWeights.Normal;
    public override TextBlock Text(string words, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var t = base.Text(words, asked, weight, color, mono, wrap); if (!mono) { t.FontFamily = Size(asked) >= 20 ? display : text; Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); } return t;
    }
    /// Words at one of this look's own sizes: 12, 14, 18, 20, 28, 68.
    internal TextBlock W(string words, double size = 14, bool bold = false, Brush? ink = null, bool wrap = false)
    {
        var t = new TextBlock { Text = words, FontFamily = size >= 20 ? display : text, FontSize = size * Look.TextScale, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, Foreground = ink ?? B(T.Ink), LineHeight = Leading(size) * Look.TextScale, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, HorizontalAlignment = HorizontalAlignment.Left };
        Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); return t;
    }

    // MARK: Icons

    public override double IconSize(double asked) => asked <= 18 ? 16 : asked <= 24 ? 20 : asked;
    internal static KitIcon Sym(string name, double size = 16, Brush? ink = null) { var i = new KitIcon(Kit.Name(name) ?? name, size); if (ink != null) i.Foreground = ink; return i; }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        if (!dir && kind is "Program" or "Shortcut" or "Steam game" or "Epic Games game" or "GOG game" or "Battle.net game" && Thumbs.Icon(path, 32) is { } own) return new Image { Source = own, Width = size, Height = size };
        if (dir && path.Length <= 3) return Sym("storage", size, Dim);
        var name = dir ? "folder" : kind switch { "Image" or "Picture" => "picture", "Video" or "Movie" => "video", "Audio" or "Sound" => "music", "PDF document" or "PDF" => "pdf", "Archive" => "archive", "Spreadsheet" => "sheet", "Program" or "Installer" => "installer", _ => "document" };
        if (Kit.Picture($"win11/art/kind-{name}.png") is not { } art) return base.FileIcon(path, kind, dir, size);
        var i = new Image { Source = art, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center }; RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.HighQuality); return i;
    }

    // MARK: The heart line

    public override Color Beat(double bpm) => BpmWord.Level(bpm) switch { 0 => Accent == T.Accent ? C("heart") : Accent, 1 => T.Busy, _ => T.Warn };
    public override PulseStyle Pulse(PulseSize size)
    {
        var (speed, gap, dot, fade) = size switch { PulseSize.Big => (111.0, 18.0, 3.0, 0.0), PulseSize.Heart => (127, 18, 3.5, 0), PulseSize.Panel => (111, 14, 2.5, 8), _ => (40, 8, 2, 8) };
        return new PulseStyle { Width = 1.5, Speed = speed, Gap = gap, Old = 0.45, Flat = true, Fade = fade, Dot = dot / 1.5, Base = 0.76, Top = 0.08, Color = Beat };
    }
    public override Color Series(string key) => key switch { "cpu" or "app" => C("processor"), "mem" => C("memory"), "disk" => C("storage"), "hot" => C("heat"), "battery" => C("battery"), "heart" => C("heart"), _ => Accent };
    public override ChartPen Chart(string key) => new(key == "heart" ? Beat(60) : Series(key), 1.5, Filled: true);

    // MARK: Shapes

    public override double Corner(Part p) => p switch { Part.Menu or Part.Dialog or Part.Panel or Part.Toast => 8, Part.Radio or Part.Switch or Part.Badge or Part.Knob or Part.Thumb => 99, _ => 4 };
    static readonly Dictionary<(Color, Color, bool, int), Brush> edges = new();
    /// A line that is stronger along one side, which makes a button look a little raised.
    static Brush Raised(Color line, Color edge, bool top, double height)
    {
        var key = (line, edge, top, (int)Math.Round(height * 4)); if (edges.TryGetValue(key, out var b)) return b; if (edges.Count > 300) edges.Clear();
        var g = new LinearGradientBrush { MappingMode = BrushMappingMode.Absolute, StartPoint = new Point(0, top ? 0 : height), EndPoint = new Point(0, top ? 3 : height - 3) }; g.GradientStops.Add(new(edge, 0)); g.GradientStops.Add(new(edge, 0.34)); g.GradientStops.Add(new(line, 1)); g.Freeze(); return edges[key] = g;
    }
    static void Shape(DrawingContext dc, Rect r, Color? fill, Brush? line, double radius, bool under = false)
    {
        var o = One; radius = Math.Min(radius, Math.Min(r.Width, r.Height) / 2); if (r.Width <= 2 * o || r.Height <= 2 * o) return;
        if (fill is { } f) { var i = line != null && !under ? o : 0; dc.DrawRoundedRectangle(B(f), null, new Rect(r.X + i, r.Y + i, r.Width - 2 * i, r.Height - 2 * i), Math.Max(0, radius - i), Math.Max(0, radius - i)); }
        if (line != null) { var pen = new Pen(line, o); pen.Freeze(); dc.DrawRoundedRectangle(null, pen, new Rect(r.X + o / 2, r.Y + o / 2, r.Width - o, r.Height - o), Math.Max(0, radius - o / 2), Math.Max(0, radius - o / 2)); }
    }
    void Marker(DrawingContext dc, Rect r) => dc.DrawRoundedRectangle(B(Accent), null, new Rect(r.X, r.Y + (r.Height - 16) / 2, 3, 16), 1.5, 1.5);
    Color Strength(Color c, double k) => Color.FromArgb((byte)(c.A * k), c.R, c.G, c.B);

    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var c = Corner(part); Color sub = T.Selection, subp = C("rowDown"), line = C("buttonLine"), edge = C("buttonEdge"), card = C("cardLine"); Color Subtle() => s.Down ? subp : s.On || s.Hover ? sub : Colors.Transparent;
        switch (part)
        {
            case Part.Main:
                if (s.Off) { Shape(dc, r, C("disabled"), null, c); break; }
                Shape(dc, r, s.Down ? Strength(ButtonFill, T.Dark ? 0.8 : 0.86) : s.Hover ? Strength(ButtonFill, 0.9) : ButtonFill, s.Down ? null : Raised(Color.FromArgb(20, 255, 255, 255), Color.FromArgb((byte)(T.Dark ? 36 : 102), 0, 0, 0), false, r.Bottom), c, true); break;
            case Part.Other or Part.Chip:
                Shape(dc, r, s.Off || s.Down ? C("buttonDown") : s.On ? sub : s.Hover ? C("buttonHover") : T.Button, s.Off || s.Down ? B(line) : Raised(line, edge, T.Dark, T.Dark ? 0 : r.Bottom), c); break;
            case Part.Link or Part.Icon or Part.Head or Part.Act: if (!s.Off) Shape(dc, r, Subtle(), null, c); break;
            case Part.Caption: Fill(dc, r, s.Down ? subp : s.Hover ? sub : Colors.Transparent); break;
            case Part.CaptionClose: Fill(dc, r, s.Down ? Color.FromArgb(230, 0xC4, 0x2B, 0x1C) : s.Hover ? Color.FromRgb(0xC4, 0x2B, 0x1C) : Colors.Transparent); break;
            case Part.ChoiceFrame: Shape(dc, r, sub, B(card), c); break;
            case Part.Choice:
                if (s.On) { Shape(dc, r, T.Dark ? Color.FromArgb(26, 255, 255, 255) : Color.FromArgb(230, 255, 255, 255), Raised(line, edge, T.Dark, T.Dark ? 0 : r.Bottom), c); dc.DrawRoundedRectangle(B(ChoiceFill ?? Accent), null, new Rect(r.X + (r.Width - 16) / 2, r.Bottom - 4, 16, 3), 1.5, 1.5); }
                else if (s.Hover || s.Down) Shape(dc, new Rect(r.X + 3, r.Y + 3, Math.Max(0, r.Width - 6), Math.Max(0, r.Height - 6)), s.Down ? subp : sub, null, c);
                break;
            case Part.Nav or Part.NavChild or Part.Row:
                Shape(dc, r, s.On ? s.Hover ? Strength(sub, 1.5) : sub : s.Down ? subp : s.Hover ? part == Part.Row ? subp : sub : Colors.Transparent, null, c); if (s.On) Marker(dc, r); break;
            case Part.MenuItem: Shape(dc, r, Subtle(), null, c); break;
            case Part.Line or Part.Tile: Shape(dc, r, s.Down ? C("buttonDown") : s.Hover ? C("buttonHover") : C("card"), B(card), c); break;
            case Part.Card: Shape(dc, r, C("card"), B(card), c); break;
            case Part.Well or Part.Code: Shape(dc, r, C("card2"), B(card), c); break;
            case Part.Need: Shape(dc, r, C("infoBg"), B(card), c); break;
            case Part.Menu or Part.Tip or Part.Toast or Part.Panel: Shape(dc, r, C("flyout"), B(T.Dark ? Color.FromArgb(51, 0, 0, 0) : Color.FromArgb(20, 0, 0, 0)), c, true); if (T.Dark) Shape(dc, r, null, B(Color.FromArgb(26, 255, 255, 255)), c); break;
            case Part.Dialog: Shape(dc, r, T.Surface, B(T.WindowEdge), c, true); break;
            case Part.Badge: Shape(dc, r, Accent, null, c); break;
            case Part.Tag: Shape(dc, r, sub, null, c); break;
            case Part.Tick:
                if (s.On || s.Partial) { Shape(dc, r, s.Off ? C("disabled") : s.Down ? Strength(ButtonFill, 0.8) : s.Hover ? Strength(ButtonFill, 0.9) : ButtonFill, null, c); if (s.Partial) dc.DrawRoundedRectangle(B(ButtonText), null, new Rect(r.X + (r.Width - 8) / 2, r.Y + r.Height / 2 - 0.75, 8, 1.5), 0.75, 0.75); else Check(dc, r, false, ButtonText); }
                else Shape(dc, r, s.Off ? null : s.Hover ? sub : subp, B(s.Off ? C("disabled") : T.Edge), c); break;
            case Part.Radio:
                if (s.On) { Shape(dc, r, s.Off ? C("disabled") : ButtonFill, null, c); var hole = s.Hover ? 12 : 10; Shape(dc, new Rect(r.X + (r.Width - hole) / 2, r.Y + (r.Height - hole) / 2, hole, hole), ButtonText, null, 99); } else Shape(dc, r, s.Off ? null : s.Hover ? sub : subp, B(s.Off ? C("disabled") : T.Edge), c); break;
            case Part.Switch:
                double k = s.Hover && !s.Off ? 14 : 12, y = r.Y + (r.Height - k) / 2, side = (r.Height - k) / 2; Shape(dc, r, s.On ? s.Off ? C("disabled") : s.Hover ? Strength(ButtonFill, 0.9) : ButtonFill : s.Off ? null : subp, s.On ? null : B(s.Off ? C("disabled") : T.Edge), c);
                dc.DrawEllipse(B(s.On ? ButtonText : s.Off ? C("disabled") : T.Edge), null, new Point(s.On ? r.Right - side - k / 2 : r.X + side + k / 2, y + k / 2), k / 2, k / 2); break;
            case Part.Field:
                Shape(dc, r, s.Focus ? T.Dark ? Color.FromArgb(0xB2, 0x1E, 0x1E, 0x1E) : Colors.White : s.Off ? C("buttonDown") : T.Field, s.Focus ? B(line) : Raised(line, s.Off ? line : s.Alt ? edge : T.Edge, false, r.Bottom), c);
                if (s.Focus) { dc.PushClip(new RectangleGeometry(new Rect(r.X, r.Bottom - 2, r.Width, 2))); dc.DrawRoundedRectangle(B(Accent), null, new Rect(r.X, r.Bottom - 12, r.Width, 12), c, c); dc.Pop(); } return;
            case Part.Thumb: Shape(dc, r, T.Edge, null, c); break;
            case Part.Knob:
                Point m = new(r.X + r.Width / 2, r.Y + r.Height / 2); dc.DrawEllipse(B(T.Dark ? Color.FromRgb(0x45, 0x45, 0x45) : Colors.White), P(T.Dark ? Color.FromArgb(24, 255, 255, 255) : Color.FromArgb(41, 0, 0, 0), One), m, 9.5, 9.5); var d = s.Down ? 5.0 : s.Hover ? 7 : 6; dc.DrawEllipse(B(s.Off ? C("disabled") : Accent), null, m, d, d); break;
            default: base.Paint(dc, part, r, s); return;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Nav or Part.NavChild or Part.Row or Part.MenuItem or Part.Choice or Part.Head ? 0.0 : 3; var c = Corner(part) >= 99 ? 99 : 4 + o; Fill(dc, new Rect(r.X - o, r.Y - o, r.Width + 2 * o, r.Height + 2 * o), null, T.Ink, c, 2);
    }
    protected override void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var pen = new Pen(B(ink), 1.25) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; double x = r.X + r.Width / 2, y = r.Y + r.Height / 2; var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(x - 4.6, y + 0.4), false, false); c.LineTo(new Point(x - 1.5, y + 3.4), true, true); c.LineTo(new Point(x + 4.8, y - 3.2), true, true); } g.Freeze(); dc.DrawGeometry(null, pen, g);
    }
    public override Brush InkOf(Part part, State s) => part switch
    {
        Part.Main when s.Off => T.Dark ? B(C("disabled")) : Brushes.White, _ when s.Off => B(T.Faint), Part.Main => B(ButtonText, s.Down ? 0.8 : 1), Part.Other or Part.Chip when s.Down => Dim, Part.Link => B(Accent == T.Accent ? C("link") : Accent), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), Part.Badge => B(ButtonText),
        Part.CaptionClose when s.Hover || s.Down => Brushes.White, _ => B(T.Ink),
    };
    public override Thickness SignPad => new(11, 0, -3, 0);
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other or Part.Link or Part.Chip or Part.Choice => new(11, 0, 11, 0), Part.ChoiceFrame => new(0), Part.Nav => new(13, 0, 12, 0), Part.NavChild => new(43, 0, 8, 0), Part.Row => new(12, 0, 8, 0), Part.MenuItem => new(11, 0, 11, 0), Part.Menu => new(4), Part.Head => new(8, 0, 8, 0),
        Part.Tag => new(8, 0, 8, 0), Part.Line or Part.Tile => new(16, 0, 16, 0), Part.Need => new(15, 7, 8, 7), Part.Dialog => new(0), Part.Tip => new(9, 6, 9, 8), Part.Toast => new(15, 7, 8, 7), Part.Field => new(11, 0, 10, 0), Part.Badge => new(4, 0, 4, 0), Part.Code => new(12, 10, 12, 10), _ => base.PadOf(part),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other or Part.Link => Up(small ? 28 : 32), Part.Icon => 32, Part.ChoiceFrame or Part.Choice or Part.Field or Part.MenuItem or Part.Nav or Part.Row or Part.Head => Up(32), Part.NavChild => Up(28), Part.Chip => Up(32), Part.Line => 68, Part.Tick or Part.Radio or Part.Switch or Part.Knob => 20, Part.Tag => Up(20), Part.Badge => 16, Part.Toast => 48, _ => base.HeightOf(part, small),
    };
    static double Up(double h) => Math.Round(h * (1 + (Big - 1) * 0.6));
    public override double KnobWidth => 20;
    public override double BarWidth => 12;
    public override double ThumbInset => 5;

    /// A thin bar. A slider's is a pixel thicker, with a stronger empty part.
    public override double MeterHeight => 11;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        double h = m.Live ? 4 : 3, y = r.Y + (r.Height - h) / 2, w = r.Width * Math.Clamp(m.Fraction, 0, 1); dc.DrawRoundedRectangle(m.Live ? B(T.Edge) : B(T.Track), null, new Rect(r.X, y, r.Width, h), h / 2, h / 2);
        if (w > 0.5) dc.DrawRoundedRectangle(B(m.Past ? m.Warn ? T.Warn : T.Busy : Accent), null, new Rect(r.X, y, Math.Max(w, h), h), h / 2, h / 2);
        if (m.Mark is double k) dc.DrawRoundedRectangle(B(T.Dim), null, new Rect(Math.Round(r.X + r.Width * Math.Clamp(k, 0, 1) - 1), r.Y, 1.5, r.Height), 0.75, 0.75);
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Shape(dc, r, on ? Accent : T.Track, null, 4);
    public override Color MapColor(int i, bool folder) { var c = C(new[] { "processor", "memory", "heart", "storage", "heat", "battery" }[i % 6]); return Tokens.Blend(c, T.Bg, folder ? T.Dark ? 0.62 : 0.72 : 0.84); }
}

/// A small graph: a line with a tint under it, from 0 to 1.
sealed class Trend11 : FrameworkElement
{
    readonly IReadOnlyList<double> v; readonly Color c; readonly double top; public Trend11(IReadOnlyList<double> values, Color color, double topRoom = 1) { v = values; c = color; top = topRoom; SnapsToDevicePixels = true; ClipToBounds = true; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight; if (w < 4 || h < 4 || v.Count < 2) return; Point At(int i) => new(w * i / (v.Count - 1), h - 0.75 - Math.Clamp(v[i], 0, 1) * (h - 1.5 - top));
        StreamGeometry Path(bool fill) { var g = new StreamGeometry(); using (var k = g.Open()) { k.BeginFigure(fill ? new Point(0, h) : At(0), fill, fill); for (var i = fill ? 0 : 1; i < v.Count; i++) k.LineTo(At(i), !fill, true); if (fill) k.LineTo(new Point(w, h), false, false); } g.Freeze(); return g; }
        dc.DrawGeometry(Skin.B(c, 0.15), null, Path(true)); var pen = new Pen(Skin.B(c), 1.5) { LineJoin = PenLineJoin.Round }; pen.Freeze(); dc.DrawGeometry(null, pen, Path(false));
    }
}

/// The framed graph a big heart line runs in: ten squares by four. The frame is its own picture, so the moving line never redraws it.
sealed class Plot11 : Grid
{
    sealed class Back : FrameworkElement
    {
        readonly Win11Skin s; readonly Color line; public Back(Win11Skin s, Color line) { this.s = s; this.line = line; SnapsToDevicePixels = true; }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, o = Win11Skin.One; if (w < 8 || h < 8) return; dc.DrawRoundedRectangle(Skin.B(s.T.Dark ? Color.FromArgb(46, 0, 0, 0) : Colors.White), null, new Rect(o / 2, o / 2, w - o, h - o), 4, 4); var k = Px.Scale; double S(double v) => Math.Round(v * k) / k;
            for (var i = 1; i < 10; i++) dc.DrawRectangle(s.K("grid"), null, new Rect(S(w * i / 10), o, o, h - 2 * o)); for (var i = 1; i < 4; i++) dc.DrawRectangle(s.K("grid"), null, new Rect(o, S(h * i / 4), w - 2 * o, o)); var pen = new Pen(Skin.B(line), o); pen.Freeze(); dc.DrawRoundedRectangle(null, pen, new Rect(o / 2, o / 2, w - o, h - o), 4, 4);
        }
    }
    public Plot11(Win11Skin s, FrameworkElement inside, Color line) { inside.Margin = new Thickness(1); Children.Add(new Back(s, line)); Children.Add(inside); }
}

/// The few lines the kit has no picture for.
sealed class Glyph11 : FrameworkElement
{
    readonly string kind; public static readonly DependencyProperty ForegroundProperty = TextElement.ForegroundProperty.AddOwner(typeof(Glyph11), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    public Glyph11(string kind, double size = 16) { this.kind = kind; Width = Height = size; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        var pen = new Pen((Brush)GetValue(ForegroundProperty), Math.Max(1, ActualWidth / 15)) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; var u = ActualWidth / 16; void L(params double[] p) { for (var i = 0; i + 3 < p.Length; i += 2) dc.DrawLine(pen, new Point(p[i] * u, p[i + 1] * u), new Point(p[i + 2] * u, p[i + 3] * u)); }
        switch (kind)
        {
            case "menu": foreach (var y in new[] { 4.0, 8, 12 }) L(2.5, y, 13.5, y); break;
            case "sort": L(5, 3, 5, 13); L(2.5, 10.5, 5, 13, 7.5, 10.5); L(11, 13, 11, 3); L(8.5, 5.5, 11, 3, 13.5, 5.5); break;
            case "arrow": L(8, 13, 8, 3); L(3.8, 7.2, 8, 3, 12.2, 7.2); break; case "down": L(3.5, 6, 8, 10.5, 12.5, 6); break; case "up": L(3.5, 10, 8, 5.5, 12.5, 10); break; case "right": L(6, 3.5, 10.5, 8, 6, 12.5); break;
        }
    }
}

/// A page's margins: 32 at the sides, 24 in a narrow window. What's in it stops growing at its MaxWidth.
sealed class Gutter : Decorator
{
    static double Pad(double w) => w < 960 ? 24 : 32;
    protected override Size MeasureOverride(Size a) { var p = Pad(a.Width); Child?.Measure(new Size(Math.Max(0, a.Width - 2 * p), a.Height)); return new Size(double.IsInfinity(a.Width) ? 0 : a.Width, Child?.DesiredSize.Height ?? 0); }
    protected override Size ArrangeOverride(Size f) { var p = Pad(f.Width); var w = Math.Max(0, f.Width - 2 * p); if (Child is FrameworkElement e) { if (!double.IsInfinity(e.MaxWidth)) w = Math.Min(w, e.MaxWidth); e.Arrange(new Rect(p, 0, w, f.Height)); } return f; }
}
