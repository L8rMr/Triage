using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Flip: Triage as a see-through gadget from the spring of 2001 that opens on a hinge, a bright screen above and keys below. One rule
/// holds it together: shine belongs to plastic, and the screen is flat. Pearl keys never change; lit keys change with the page.
[Skin("flip")]
public sealed partial class FlipSkin : Skin
{
    internal static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    internal static double Grow => Math.Max(1, Look.TextScale);

    // MARK: Faceplates

    internal static readonly string[] Plates = { "Grape", "Sea Glass", "Peach Ice", "Clear" };
    internal static string Plate => Store.Str("flip.plate") is { } p && Plates.Contains(p) ? p : "Grape";
    /// One of a faceplate's colors, by the design's name for it.
    internal static Color Of(string plate, string key, Color or) => Kit.Theme("flip") is { } j && j.TryGetProperty("more", out var m) && m.TryGetProperty("faceplates", out var f) && f.TryGetProperty(plate, out var p) && p.TryGetProperty(key, out var v) && v.ValueKind == JsonValueKind.String && Kit.Hex(v.GetString()) is { } c ? c : or;
    static readonly Dictionary<string, (uint bright, uint low)> fills = new() { ["aqua"] = (0x8FE3E8, 0x3FA9B4), ["lilac"] = (0xCDBBFF, 0x8E73DE), ["peach"] = (0xFFC49C, 0xD98A58), ["lemon"] = (0xFFE27A, 0xC9A53C), ["leaf"] = (0xA8E39A, 0x5FA85A), ["melon"] = (0xFF9A94, 0xD8645F) };
    internal Color Fill6(string name) => C(T.Dark ? fills[name].low : fills[name].bright);
    /// Every reading has its color, the same on every screen.
    internal static string InkFor(string id) => id switch { "cpu" or "net" => "aqua", "mem" or "gpu" => "lilac", "hot" => "peach", "disk" => "lemon", "battery" => "leaf", _ => "aqua" };
    internal Color Band => More("titleBar", C(0xECE5FD)); internal Color Mark => More("mark", C(0x8268C0)); internal Color Well => More("well", C(0x1C0E40)); internal Color Speck => More("wellDots", C(0x33206B)); internal Color Glass => More("glassFrame", C(0x150C2C));
    internal Color Thin => More("thinEdge", C(0xDECDFF)); internal Color Deep => More("deepEdge", C(0x462494)); internal Color OnPlastic => More("onPlastic", C(0x22134A)); internal Color Tint { get { var t = T.Sidebar; return Color.FromRgb(t.R, t.G, t.B); } } internal double Strength => T.Sidebar.A / 255.0; internal Color WellDim => More("onWellDim", C(0xC9B9F2));

    internal Color Calm => More("calm", T.Good);
    protected override void Prepare()
    {
        var p = Plate; if (p != "Grape")
        {
            Color G(string k, Color or) => Of(p, k, or); var tint = G("tint", T.Sidebar); var solid = Color.FromRgb(tint.R, tint.G, tint.B); var well = G("well", Well); T.Sidebar = tint; T.Accent = G("accent", T.Accent); T.AccentInk = G("onPlastic", T.AccentInk); T.Good = G("calm", T.Good); T.Busy = G("busy", T.Busy); T.Warn = G("hard", T.Warn); T.More["thinEdge"] = G("thinEdge", Thin); T.More["deepEdge"] = G("deepEdge", Deep); T.More["onPlastic"] = G("onPlastic", OnPlastic); T.More["wellDots"] = G("wellDots", Speck);
            if (!T.Dark) { T.Bg = G("bg", T.Bg); T.Selection = G("selection", T.Selection); T.Line = G("line", T.Line); T.Ink = T.SelectionInk = T.ButtonInk = G("ink", T.Ink); T.Dim = G("dim", T.Dim); T.More["titleBar"] = G("titleBar", Band); T.More["mark"] = G("mark", Mark); T.More["well"] = well; }
            else { Color S(double k) => Tokens.Blend(well, solid, k); T.Bg = S(0.08); T.Surface = T.Field = Tokens.Blend(well, Colors.Black, 0.06); T.Selection = S(0.42); T.Line = S(0.5); T.Dim = Tokens.Blend(solid, Colors.White, 0.62); T.More["titleBar"] = S(0.21); T.More["mark"] = Tokens.Blend(solid, Colors.White, 0.12); T.More["well"] = Tokens.Blend(well, Colors.Black, 0.28); }
        }
        // the lights are for the dark wells; words on the screen are ink
        T.More["calm"] = T.Good; T.More["busyLight"] = T.Busy; T.More["hardLight"] = T.Warn; T.Good = T.Busy = T.Warn = T.Ink; T.WarnInk = T.Bg;
        T.Edge = T.Ink; T.Faint = T.Dim; T.Hover = Band; T.LineUp = T.Line; T.Track = T.Surface; T.WindowEdge = T.Ink; T.Shade = Colors.Transparent;
    }
    public override bool TakesColors => false;
    public override WindowShape Shape => new(Round: false, Corners: new CornerRadius(38, 38, 46, 46));
    public override Color Series(string key) => T.Ink;
    public override bool WholeRows => true;

    // MARK: Letters

    static readonly Lazy<FontFamily> round = new(() => Kit.Font("M PLUS Rounded 1c"));
    public override FontFamily Font => round.Value; public override FontFamily TitleFont => round.Value; public override FontFamily NumberFont => round.Value; public override FontFamily Mono => Kit.Font("M PLUS 1 Code");
    public override double Size(double asked) => asked switch { < 11 => 12, <= 12 => 13, < 20 => 14, < 23 => 19, _ => 25 };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Medium;
    public override double Leading(double size) => size switch { <= 12 => 16, <= 13 => 18, <= 14 => 20, <= 19 => 26, _ => 30 };
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Ideal;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var t = base.Text(text, asked, weight, color, mono, wrap); if (asked >= 16 && !mono) t.FontWeight = FontWeights.ExtraBold; System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); return t;
    }
    /// `w`: 5 plain, 7 bold, 8 for headings and figures.
    internal TextBlock Say(string text, double size = 14, int w = 5, Color? c = null, bool wrap = false, double line = 0)
    {
        var t = new TextBlock { Text = text, FontFamily = Font, FontSize = size * Look.TextScale, FontWeight = w == 8 ? FontWeights.ExtraBold : w == 7 ? FontWeights.Bold : FontWeights.Medium, Foreground = B(c ?? T.Ink), TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        t.LineHeight = (line > 0 ? line : Leading(size)) * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); return t;
    }
    internal TextBlock Small(string text, Color? c = null, bool wrap = false) => Say(text, 13, c: c ?? T.Dim, wrap: wrap);

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 10 ? 14 : asked <= 12 ? 18 : asked <= 16 ? 22 : asked <= 20 ? 26 : asked;
    /// Pearl and plastic keep the light pictures whatever the screen does.
    internal static FrameworkElement Printed(string symbol, double size) => new Image { Source = Kit.Picture($"flip/icons/{Kit.Name(symbol) ?? symbol}.png"), Width = size, Height = size, IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center }.Also(i => RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.HighQuality));
    static readonly string[] caps = { "aqua", "lilac", "lemon", "peach", "leaf" };
    static int Pick(string s, int of) { var n = 7; foreach (var c in s) n = n * 31 + c & 0xFFFFFF; return n % of; }
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center }; var ink = T.Dark ? C(0x160B33) : T.Ink;
        return new Border { Width = size, Height = size, CornerRadius = new CornerRadius(size * 0.3), BorderBrush = B(T.Ink), BorderThickness = new Thickness(1.5), Background = B(Fill6(caps[Pick(name, 5)])), VerticalAlignment = VerticalAlignment.Center, Child = Say(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", size * 0.5 / Look.TextScale, 8, ink, line: size * 0.62 / Look.TextScale).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center) };
    }

    // MARK: Painting. On the screen: one ink outline, flat fills, no shade

    public override double Corner(Part p) => p switch { Part.Tick => 7, Part.Radio or Part.Badge or Part.Switch => 99, Part.Need or Part.Well or Part.Card or Part.Menu or Part.Toast or Part.Code => 12, Part.Dialog => 16, Part.Nav or Part.NavChild or Part.Tile => 9, Part.Tag => 7, Part.Row or Part.Line => 0, _ => 10 };
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Row or Part.Line or Part.MenuItem or Part.Choice or Part.Nav or Part.NavChild or Part.Tile ? 1.5 : -4.5; var q = new Rect(r.X + o, r.Y + o, Math.Max(0, r.Width - 2 * o), Math.Max(0, r.Height - 2 * o)); var c = Math.Min(q.Height / 2, Corner(part) + Math.Max(0, -o)); dc.DrawRoundedRectangle(null, P(T.Ink, 3), q, c, c);
    }
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var c = Corner(part); var ink = T.Ink; void Out(Color? fill, Color? edge = null, double w = 1.5) => Fill(dc, r, fill, edge ?? ink, c, w); void Drop() => Fill(dc, new Rect(r.X + 5, r.Y + 5, r.Width, r.Height), Color.FromArgb(89, 20, 8, 48), radius: c);
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip: Out(s.Off ? T.Bg : s.Down ? ink : part == Part.Main ? s.Hover ? Tokens.Blend(T.Accent, Colors.White, 0.35) : T.Accent : s.On ? T.Selection : s.Hover ? Band : T.Surface, s.Off ? T.Line : ink); break;
            case Part.Icon: Out(s.Down ? ink : s.On ? T.Selection : s.Hover ? Band : T.Surface, s.Off ? T.Line : ink); break;
            case Part.ChoiceFrame: Out(T.Surface); break;
            case Part.Choice: if (s.On || s.Hover) dc.DrawRectangle(B(s.On ? T.Selection : Band), null, r); if (s.Partial) dc.DrawRectangle(B(ink), null, new Rect(r.X, r.Y, 1.5, r.Height)); break;
            case Part.Nav or Part.NavChild or Part.Tile or Part.MenuItem: if (s.On || s.Hover || s.Down || part == Part.MenuItem && s.Focus) Fill(dc, r, s.On || s.Down || part == Part.MenuItem ? T.Selection : Band, radius: c); if (part == Part.MenuItem) return; break;
            case Part.Row or Part.Line: if (s.On || s.Hover || s.Down) dc.DrawRectangle(B(s.On || s.Down ? T.Selection : Band), null, r); if (part == Part.Row) Dots(dc, r.X, r.Bottom - 1, r.Width); break;
            case Part.Tick: Out(s.Off ? T.Bg : s.On || s.Partial ? T.Accent : s.Hover ? Band : T.Surface, s.Off ? T.Line : ink); if (s.On || s.Partial) Check(dc, r, s.Partial, OnPlastic); break;
            case Part.Radio: Out(s.Hover ? Band : T.Surface, s.Off ? T.Line : ink); if (s.On) dc.DrawEllipse(B(ink), null, new Point(r.X + r.Width / 2, r.Y + r.Height / 2), 5, 5); break;
            case Part.Switch: Out(s.On ? T.Accent : T.Surface, s.Off ? T.Line : ink); var k = r.Height - 8; Fill(dc, new Rect(s.On ? r.Right - k - 4 : r.X + 4, r.Y + 4, k, k), s.On ? C(0xFFFFFF) : Band, s.On ? OnPlastic : ink, 99, 1.5); break;
            case Part.Field: Out(T.Surface); if (s.Focus) FocusRing(dc, part, r); return;
            case Part.Thumb: Fill(dc, r, s.Down || s.Hover ? T.Dim : Mark, radius: 99); break;
            case Part.Knob: Fill(dc, new Rect(r.X, r.Y + (r.Height - 20) / 2, r.Width, 20), s.Hover || s.Down ? Band : T.Surface, ink, 7, 1.5); break;
            case Part.Page or Part.Window: dc.DrawRectangle(B(T.Bg), null, r); break;
            case Part.Side: dc.DrawRectangle(B(Tokens.Blend(Colors.White, Tint, 0.75)), null, r); break;
            case Part.Card: Out(T.Surface); break;
            case Part.Need: Out(More("needs", C(0xFFF3C4))); break;
            case Part.Well: Fill(dc, r, Well, radius: c); dc.DrawRoundedRectangle(Specks, null, r, c, c); break;
            case Part.Code: Out(T.Surface); break;
            case Part.Menu or Part.Dialog: Drop(); Out(T.Bg); break;
            case Part.Panel: Out(T.Bg); break;
            case Part.Toast or Part.Tip: Fill(dc, r, ink, radius: part == Part.Tip ? 8 : c); break;
            case Part.Tag: Out(T.Surface, null, 1.2); break;
            case Part.Badge: Fill(dc, new Rect(r.X - 1.5, r.Y - 1.5, r.Width + 3, r.Height + 3), Colors.White, radius: 99); Fill(dc, r, C(0xB3261E), radius: 99); break;
            case Part.Caption or Part.CaptionClose or Part.Act or Part.Link: break;      // keys paint themselves (Keycap)
        }
        if (s.Focus && part is not Part.Act) FocusRing(dc, part, r);
    }
    /// The dotted rule between rows: two units high.
    internal void Dots(DrawingContext dc, double x, double y, double w) { var p = new Pen(B(T.Line), 2) { DashStyle = new DashStyle(new double[] { 0, 2 }, 0), DashCap = PenLineCap.Round, StartLineCap = PenLineCap.Round }; p.Freeze(); dc.DrawLine(p, new Point(x + 1, y), new Point(x + w - 1, y)); }
    internal sealed class Dotted : FrameworkElement { public Dotted(double above = 0, double below = 0) { Height = 2; Margin = new Thickness(0, above, 0, below); IsHitTestVisible = false; } protected override void OnRender(DrawingContext dc) => (Current as FlipSkin)?.Dots(dc, 0, 1, ActualWidth); }
    static readonly Dictionary<Color, Brush> specks = new();
    /// Dots every 12, for the dark wells.
    internal Brush Specks { get { if (specks.TryGetValue(Speck, out var b)) return b; var d = new DrawingBrush(new GeometryDrawing(B(Speck), null, new EllipseGeometry(new Point(6, 6), 1, 1))) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 12, 12), ViewportUnits = BrushMappingMode.Absolute, Viewbox = new Rect(0, 0, 12, 12), ViewboxUnits = BrushMappingMode.Absolute, Stretch = Stretch.None }; d.Freeze(); return specks[Speck] = d; } }

    public override Brush InkOf(Part p, State s) => p switch
    {
        Part.Toast or Part.Tip => B(T.Bg), Part.Badge => Brushes.White, _ when s.Off => B(T.Dim), Part.Main => B(s.Down ? T.Bg : OnPlastic), Part.Other or Part.Icon or Part.Chip when s.Down => B(T.Bg), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), _ => B(T.Ink),
    };
    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other => new(14, 0, 14, 0), Part.Link => new(6, 0, 6, 0), Part.Choice => new(13, 0, 13, 0), Part.ChoiceFrame => new(1.5), Part.Nav => new(8, 0, 8, 0), Part.Row => new(10, 0, 10, 0), Part.MenuItem => new(11, 0, 11, 0), Part.Menu => new(6), Part.Field => new(11, 0, 11, 0), Part.Need => new(14, 6, 10, 6), Part.Tip => new(11, 6, 11, 6), Part.Tag => new(7, 0, 7, 0), Part.Badge => new(5, 0, 5, 0), Part.Card => new(14), Part.Toast => new(16, 0, 9, 0), Part.Dialog => new(0), _ => base.PadOf(p),
    };
    public override double HeightOf(Part p, bool small = false) => p switch
    {
        Part.Main or Part.Other => (small ? 28 : 32) * Grow, Part.Icon => 30, Part.Chip or Part.Link => 28 * Grow, Part.ChoiceFrame or Part.Field => 32 * Grow, Part.Choice => 29 * Grow, Part.Nav => 33 * Grow, Part.Row => 37 * Grow, Part.Line => 41 * Grow, Part.MenuItem => 31 * Grow, Part.Head => 30 * Grow, Part.Tick or Part.Radio => 22, Part.Switch => 26, Part.Badge => 19, Part.Tag => 22 * Grow, Part.Toast => 42 * Grow, Part.Knob => 22, _ => base.HeightOf(p, small),
    };
    public override double KnobWidth => 18;
    public override double BarWidth => 14;
    public override double ThumbInset => 3;

    // MARK: Bars

    internal void Bar(DrawingContext dc, Rect r, double f, Color fill, double? mark)
    {
        var c = r.Height / 2; Fill(dc, r, T.Surface, radius: c); var w = Math.Round(r.Width * Math.Clamp(f, 0, 1)); if (w > 1) { dc.PushClip(new RectangleGeometry(r, c, c)); dc.DrawRectangle(B(fill), null, new Rect(r.X, r.Y, w, r.Height)); if (w < r.Width - 2) dc.DrawRectangle(B(T.Ink), null, new Rect(r.X + w - 1.5, r.Y, 1.5, r.Height)); dc.Pop(); }
        Fill(dc, r, null, T.Ink, c, 1.5); if (mark is double m) dc.DrawRectangle(B(Mark), null, new Rect(Math.Round(r.X + r.Width * Math.Clamp(m, 0, 1)) - 1, r.Bottom + 1.5, 2, 3.5));
    }
    internal sealed class Gauge : FrameworkElement
    {
        readonly double f; readonly string ink; readonly double? mark; readonly double tall; public Gauge(double f, string ink, double? mark = null, double tall = 14) { this.f = f; this.ink = ink; this.mark = mark; this.tall = tall; Height = tall + 10; VerticalAlignment = VerticalAlignment.Center; } public Gauge(Reading r) : this(r.Fraction, r.Past ? "melon" : InkFor(r.Id), r.Mark) { }
        protected override void OnRender(DrawingContext dc) { if (Current is not FlipSkin k) return; k.Bar(dc, new Rect(0, 5, ActualWidth, tall), f, k.Fill6(ink), mark); }
    }
    public override double MeterHeight => 24;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m) { var tall = m.Live ? 8 : 14; Bar(dc, new Rect(r.X, r.Y + (r.Height - tall) / 2, r.Width, tall), m.Fraction, m.Past ? C(0xFF9A94) : T.Dark ? C(0x3FA9B4) : C(0x8FE3E8), m.Mark); }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Fill(dc, r, on ? Fill6("aqua") : T.Surface, T.Ink, 9, 1.5);
    public override ChartPen Chart(string key) => new(T.Ink, 1.75, key != "app");
    public override Color MapColor(int i, bool folder) => Fill6(caps[i % 5]);
    public override PulseStyle Pulse(PulseSize size) => new() { Width = size switch { PulseSize.Heart => 3, PulseSize.Big => 2.5, _ => 2 }, Speed = size switch { PulseSize.Heart => 170, PulseSize.Big => 165, _ => 92 }, Gap = size switch { PulseSize.Heart => 32, PulseSize.Big => 26, _ => 14 }, Old = 0.34, Glow = 4.25, Fade = 0, Base = 0.76, Top = size == PulseSize.Tiny ? 0.16 : 0.1, Dot = 1.35, DotColor = Colors.White, Color = b => BpmWord.Level(b) switch { 0 => Calm, 1 => More("busyLight", T.Busy), _ => More("hardLight", T.Warn) }, Back = size == PulseSize.Panel ? B(Well) : null };
}
