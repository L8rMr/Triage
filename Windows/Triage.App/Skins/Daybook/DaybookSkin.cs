using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// Daybook: Triage as a cloth-covered planner lying open. The tabs down the edge are the navigation, the ribbon shows where you are, and
/// the pulse is a pen line across both pages. Printed is soft black, you are blue ink, the computer is plum, and what needs you is
/// persimmon. In the evening the pages are blue, like a cyanotype.
[Skin("daybook")]
public sealed partial class DaybookSkin : Skin
{
    internal static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    internal Color Edge => More("edge", C(0x8A7E6B)); internal Color Yours => More("yours", C(0x2B4C7E)); internal Color Plum => More("pulse", C(0x7A3B5E)); internal Color Under => More("under", C(0xEADFC9)); internal Color Dot => More("dot", C(0xE0D5BF));
    Color High => T.Selection; Color High2 => More("highlightHover", C(0xFAEDC8)); internal Color Shade2 => More("shadow", C(0x5C3A26));
    internal Color Tab(string key) => More("tape" + key, C(0xDFD5C3));
    internal static double Grow => Math.Max(1, Look.TextScale);

    protected override void Prepare()
    {
        T.Edge = Edge; T.LineUp = T.Line; T.Faint = T.Dim; T.Hover = High2; T.Track = Edge; T.Shade = Color.FromArgb(38, Shade2.R, Shade2.G, Shade2.B); T.WindowEdge = Cover;
        T.Busy = T.Ink; T.WarnInk = T.AccentInk;
    }
    public override bool TakesColors => false;
    public override Color Beat(double bpm) => Plum;
    public override Color Series(string key) => Plum;

    /// The cloth on the outside. Only this changes, never the inks.
    internal static readonly (string id, string name, uint color)[] Covers = { ("plum", "Plum", 0x5B3148), ("moss", "Moss", 0x4F5A36), ("ink", "Ink blue", 0x2D4666), ("persimmon", "Persimmon", 0xA9502B), ("walnut", "Walnut", 0x6B5A48) };
    internal Color Cover { get { var id = Store.Str("daybook.cover") ?? "plum"; if (id == "plum") return More("cover", C(0x5B3148)); var c = C(Covers.FirstOrDefault(x => x.id == id).color); return T.Dark ? Tokens.Blend(c, Colors.Black, 0.3) : c; } }
    internal Color OnCover => More("onCover", C(0xF6EBDD));

    // MARK: Letters

    static readonly Lazy<FontFamily> news = new(() => Kit.Font("Newsreader")), maru = new(() => Kit.Font("Zen Maru Gothic"));
    internal static FontFamily News => news.Value; internal static FontFamily Hand => Kit.Font("Mynerve");
    public override FontFamily Font => maru.Value;
    public override FontFamily TitleFont => news.Value;
    public override FontFamily NumberFont => news.Value;
    public override double Size(double asked) => asked switch { < 11 => 12, <= 12 => 13, < 16 => 14, < 20 => 19, < 23 => 22, _ => 34 };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Medium;
    public override double Leading(double size) => size switch { <= 12 => 16, <= 13 => 18, <= 14 => 20, <= 19 => 24, <= 22 => 28, _ => 40 };
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Ideal;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var title = asked >= 16 && !mono; var t = base.Text(text, asked, weight, color, mono, wrap); if (title) { t.FontFamily = News; t.FontWeight = asked < 20 ? FontWeights.Medium : FontWeights.Normal; }
        return Lined(t);
    }
    /// Figures stand on the line and share one width; the degree sign is Newsreader's, because the round face has only a wide one.
    static TextBlock Lined(TextBlock t)
    {
        Typography.SetNumeralStyle(t, FontNumeralStyle.Lining); Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); var s = t.Text; var at = s.IndexOf('°'); if (at < 0 || t.FontFamily == News) return t;
        t.Inlines.Clear(); t.Inlines.Add(new Run(s[..at])); t.Inlines.Add(new Run("°") { FontFamily = News }); t.Inlines.Add(new Run(s[(at + 1)..])); return t;
    }
    internal TextBlock Say(string text, double size = 14, bool bold = false, Color? c = null, bool wrap = false, FontFamily? face = null, FontWeight? weight = null, double line = 0)
    {
        var t = new TextBlock { Text = text, FontFamily = face ?? Font, FontSize = size * Look.TextScale, FontWeight = weight ?? (bold ? FontWeights.Bold : FontWeights.Medium), Foreground = B(c ?? T.Ink), TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        t.LineHeight = (line > 0 ? line : Leading(size)) * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; return Lined(t);
    }
    /// The first words in bold, the rest plain: "268 GB free of 994 GB".
    internal TextBlock Lead(string bold, string rest, double size = 13) { var t = Say(bold + rest, size); if (bold.Contains('°')) { t.FontWeight = FontWeights.Bold; return t; } t.Inlines.Clear(); t.Inlines.Add(new Run(bold) { FontWeight = FontWeights.Bold }); if (rest.Length > 0) t.Inlines.Add(new Run(rest)); return t; }
    internal TextBlock Big(string text, Color? c = null, double size = 80) => Say(text, size, c: c, face: News, weight: FontWeights.Light, line: size * 0.75).Also(t => { t.TextTrimming = TextTrimming.None; t.RenderTransform = new TranslateTransform(0, size * 0.09 * Look.TextScale); });

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 10 ? 14 : asked <= 12 ? 18 : asked <= 16 ? 20 : asked <= 20 ? 24 : asked;
    static readonly Dictionary<string, ImageSource?> pressed = new();
    /// A drawing from the theme. In the evening it's a plant laid on blue paper: the same drawing in white and pale blue.
    internal static ImageSource? Art(string name)
    {
        var dark = Current.T.Dark; var key = name + dark; if (pressed.TryGetValue(key, out var had)) return had; var p = Kit.Picture($"daybook/art/{name}.png"); if (p == null || !dark) return pressed[key] = p;
        var f = new FormatConvertedBitmap(p, PixelFormats.Bgra32, null, 0); int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h * 4]; f.CopyPixels(px, w * 4, 0);
        for (var i = 0; i < px.Length; i += 4) { var l = Math.Clamp((px[i] * 0.114 + px[i + 1] * 0.587 + px[i + 2] * 0.299) / 255 * 1.15, 0, 1); px[i] = (byte)(205 + 45 * l); px[i + 1] = (byte)(160 + 90 * l); px[i + 2] = (byte)(120 + 130 * l); }
        var o = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); o.Freeze(); return pressed[key] = o;
    }
    internal static Image Pressed(string name, double height) => new Image { Source = Art(name), Height = height, Stretch = Stretch.Uniform, IsHitTestVisible = false }.Also(i => RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.HighQuality));
    static readonly string[] tapes = { "Home", "Heart", "Files", "Space", "Apps", "Settings", "Tools", "Pinned" };
    static int Pick(string s, int of) { var n = 7; foreach (var c in s) n = n * 31 + c & 0xFFFFFF; return n % of; }
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        var s = Math.Max(28, size + 4); return new Border { Width = s, Height = s, CornerRadius = new CornerRadius(s / 2), Background = B(Tab(tapes[Pick(name, tapes.Length)])), BorderBrush = B(Shade2, 0.35), BorderThickness = new Thickness(1.2), VerticalAlignment = VerticalAlignment.Center, Child = Say(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", s * 0.57 / Look.TextScale, face: News, weight: FontWeights.Medium, line: s * 0.72 / Look.TextScale).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center) };
    }

    // MARK: Paper and tape

    static readonly Dictionary<string, Brush> cached = new();
    static Brush Tile(string key, double w, double h, Action<DrawingContext> draw)
    {
        if (cached.TryGetValue(key, out var b)) return b; var g = new DrawingGroup(); using (var dc = g.Open()) { dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, w, h)); draw(dc); }
        g.ClipGeometry = new RectangleGeometry(new Rect(0, 0, w, h)); var t = new DrawingBrush(g) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, w, h), ViewportUnits = BrushMappingMode.Absolute, Viewbox = new Rect(0, 0, w, h), ViewboxUnits = BrushMappingMode.Absolute, Stretch = Stretch.None }; RenderOptions.SetCachingHint(t, CachingHint.Cache); t.Freeze(); return cached[key] = t;
    }
    /// Dots 20 apart, the first at 20, 20.
    internal Brush Dots => Tile("dots" + Dot, 20, 20, dc => { foreach (var x in new[] { 0.0, 20 }) foreach (var y in new[] { 0.0, 20 }) dc.DrawEllipse(B(Dot), null, new Point(x, y), 1, 1); });
    /// Woven cloth.
    internal static Brush Cloth => Tile("cloth", 6, 6, dc => { for (var y = 0; y < 6; y += 2) dc.DrawRectangle(B(Color.FromArgb(13, 255, 255, 255)), null, new Rect(0, y, 6, 1)); for (var x = 0; x < 6; x += 3) dc.DrawRectangle(B(Color.FromArgb(23, 0, 0, 0)), null, new Rect(x, 0, 1, 6)); });
    static Brush Pattern(int kind, bool dark)
    {
        var a = dark ? 0.22 : 1; Color W(double v) => Color.FromArgb((byte)(255 * v * a), 255, 255, 255);
        return kind switch
        {
            0 => Tile("stripe" + dark, 21.3, 21.3, dc => { var p = new Pen(B(W(0.34)), 3); for (var i = -2; i < 4; i++) dc.DrawLine(p, new Point(i * 10.65, 22.3), new Point(i * 10.65 + 10.65, -0.9)); }),
            1 => Tile("spots" + dark, 10, 10, dc => dc.DrawEllipse(B(W(0.55)), null, new Point(5, 5), 1.7, 1.7)),
            2 => Tile("grid" + dark, 8, 8, dc => { dc.DrawRectangle(B(W(0.42)), null, new Rect(0, 0, 8, 1)); dc.DrawRectangle(B(W(0.42)), null, new Rect(0, 0, 1, 8)); }),
            _ => B(W(0.1)),
        };
    }
    /// A strip of washi tape: its ends cut in small teeth, and only the tape tilts, never the words on it.
    internal static void Strip(DrawingContext dc, Rect r, Color c, int pattern, double tilt)
    {
        var g = new StreamGeometry(); using (var o = g.Open())
        {
            var n = Math.Max(2, (int)Math.Round(r.Height / 6)); var s = r.Height / n / 2; o.BeginFigure(r.TopLeft, true, true); for (var i = 1; i <= 2 * n; i++) o.LineTo(new Point(r.X + (i % 2 == 1 ? 3 : 0), r.Y + i * s), false, false);
            o.LineTo(r.BottomRight, false, false); for (var i = 2 * n - 1; i >= 0; i--) o.LineTo(new Point(r.Right - (i % 2 == 1 ? 3 : 0), r.Y + i * s), false, false);
        }
        g.Freeze(); dc.PushTransform(new RotateTransform(tilt, r.X + r.Width / 2, r.Y + r.Height / 2)); dc.DrawGeometry(B(c, 0.93), null, g); dc.DrawGeometry(Pattern(pattern, Current.T.Dark), null, g); dc.Pop();
    }
    internal sealed class Tape : Decorator
    {
        readonly Color c; readonly int p; readonly double tilt; public Tape(Color c, int pattern, double tilt, UIElement? child = null) { this.c = c; p = pattern; this.tilt = tilt; Child = child!; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Center; }
        protected override void OnRender(DrawingContext dc) { if (ActualWidth > 8) Strip(dc, new Rect(RenderSize), c, p, tilt); }
    }
    /// A section's name on its tape.
    internal FrameworkElement Taped(string text, string? tape = null, int pattern = -1)
    {
        var h = Pick(text, 997); if (pattern < 0) pattern = h % 3; var words = Say(text, 13, true); words.Margin = new Thickness(14, 0, 16, 0);
        var t = new Tape(Tab(tape ?? tapes[h % 7]), pattern, h % 2 == 0 ? -0.5 : 0.5, words) { Height = 24 * Look.TextScale }; AutomationProperties.SetHeadingLevel(words, AutomationHeadingLevel.Level2); return t;
    }
    /// A highlighter stroke, its corners slightly uneven.
    static void Stroke(DrawingContext dc, Rect r, Color c)
    {
        if (r.Width < 20 || r.Height < 12) { Fill(dc, r, c, radius: 4); return; }
        var g = new StreamGeometry(); using (var o = g.Open())
        {
            Size S(double a, double b) => new(a, b); void A(double x, double y, Size s) => o.ArcTo(new Point(x, y), s, 0, false, SweepDirection.Clockwise, false, false);
            o.BeginFigure(new Point(r.X + 3, r.Y + 0.6), true, true); o.LineTo(new Point(r.Right - 7, r.Y - 0.4), false, false); A(r.Right, r.Y + 4, S(7, 4.4)); o.LineTo(new Point(r.Right - 0.4, r.Bottom - 7.4), false, false); A(r.Right - 4, r.Bottom - 0.4, S(4, 7)); o.LineTo(new Point(r.X + 8, r.Bottom + 0.4), false, false); A(r.X, r.Bottom - 2.6, S(8, 3)); o.LineTo(new Point(r.X, r.Y + 8), false, false); A(r.X + 3, r.Y + 0.6, S(3, 7.4));
        }
        g.Freeze(); dc.DrawGeometry(B(c), null, g);
    }

    // MARK: Painting

    static Pen Dashed(Color c, double w, double on, double off) { var p = new Pen(B(c), w) { DashStyle = new DashStyle(new[] { on, off }, 0), DashCap = PenLineCap.Flat }; p.Freeze(); return p; }
    static Pen Ink(Color c, double w) { var p = new Pen(B(c), w) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; p.Freeze(); return p; }
    public override double Corner(Part p) => p switch { Part.Main or Part.Other or Part.Icon or Part.Chip or Part.Choice or Part.ChoiceFrame => 8, Part.Tick => 4.5, Part.Radio or Part.Badge or Part.Switch => 99, Part.Tag => 4, Part.Panel => 10, _ => 6 };
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Choice or Part.MenuItem or Part.Caption or Part.CaptionClose or Part.Nav or Part.NavChild ? -2.0 : 3; var c = Math.Min(Corner(part) + Math.Max(0, o) - 1, (r.Height + 2 * o) / 2);
        dc.DrawRoundedRectangle(null, Dashed(part is Part.Caption or Part.CaptionClose ? OnCover : Yours, 2, 2, 1.5), new Rect(r.X - o, r.Y - o, Math.Max(0, r.Width + 2 * o), Math.Max(0, r.Height + 2 * o)), c, c);
    }
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        void Slip(Color fill, double round) { Fill(dc, new Rect(r.X, r.Y + 1, r.Width, r.Height), Color.FromArgb(60, Shade2.R, Shade2.G, Shade2.B), radius: round); Fill(dc, r, fill, T.Dark ? T.Line : null, round); }
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip:
                if (s.Off) { dc.DrawRoundedRectangle(null, Dashed(Edge, 1.2, 3, 2.4), new Rect(r.X + 0.6, r.Y + 0.6, Math.Max(0, r.Width - 1.2), Math.Max(0, r.Height - 1.2)), 7.4, 7.4); break; }
                var need = part == Part.Main; var fill = need ? s.Hover && !s.Down ? Tokens.Blend(T.Accent, T.Dark ? Colors.White : Colors.Black, 0.1) : T.Accent : s.On ? High : s.Hover && !s.Down ? High2 : T.Surface; var at = s.Down ? new Rect(r.X, r.Y + 1, r.Width, r.Height) : r;
                if (!s.Down) Fill(dc, new Rect(r.X, r.Y + 1.2, r.Width, r.Height), Color.FromArgb(56, Shade2.R, Shade2.G, Shade2.B), radius: 8); Fill(dc, at, fill, need ? T.Accent : Edge, 8, 1.2);
                if (s.Down) { Fill(dc, new Rect(at.X + 1.2, at.Y + 1.2, at.Width - 2.4, 2), Color.FromArgb(60, Shade2.R, Shade2.G, Shade2.B), radius: 1); r = at; } break;
            case Part.Icon: if (s.On || s.Down || s.Hover) Fill(dc, r, s.On || s.Down ? High : High2, radius: 8); break;
            case Part.ChoiceFrame: Fill(dc, r, T.Surface, Edge, 8, 1.2); break;
            case Part.Choice: if (s.On || s.Hover) dc.DrawRectangle(B(s.On ? High : High2), null, r); if (s.Partial) dc.DrawRectangle(B(T.Line), null, new Rect(r.X, r.Y, 1.2, r.Height)); break;
            case Part.Nav or Part.NavChild: if (s.On) Stroke(dc, new Rect(r.X, r.Y + 2, r.Width, Math.Max(0, r.Height - 4)), High); else if (s.Hover || s.Down) Fill(dc, new Rect(r.X, r.Y + 2, r.Width, Math.Max(0, r.Height - 4)), High2, radius: 4); break;
            case Part.Row: dc.DrawRectangle(B(T.Line), null, new Rect(r.X + 8, r.Bottom - 1, Math.Max(0, r.Width - 16), 1)); if (s.On) Stroke(dc, new Rect(r.X, r.Y + 2, r.Width, Math.Max(0, r.Height - 5)), High); else if (s.Hover) dc.DrawRectangle(B(High2), null, new Rect(r.X, r.Y, r.Width, Math.Max(0, r.Height - 1))); break;
            case Part.Line or Part.Tile or Part.Act: if (s.On) Stroke(dc, new Rect(r.X - 8, r.Y + 3, r.Width + 16, Math.Max(0, r.Height - 6)), High); else if ((s.Hover || s.Down) && part != Part.Act) Fill(dc, new Rect(r.X - 8, r.Y + 1, r.Width + 16, Math.Max(0, r.Height - 2)), High2, radius: 4); break;
            case Part.MenuItem: if (s.On || s.Hover || s.Focus) dc.DrawRectangle(B(High), null, new Rect(r.X - 6, r.Y, r.Width + 12, r.Height)); return;
            case Part.Tick:
                var box = new Rect(r.X + 0.75, r.Y + 0.75, Math.Max(0, r.Width - 1.5), Math.Max(0, r.Height - 1.5)); dc.DrawRoundedRectangle(s.Off ? null : B(s.Hover ? High2 : T.Surface), s.Off ? Dashed(Edge, 1.5, 2, 1.6) : P(T.Ink, 1.5), box, 4, 4); double k = r.Width / 20;
                if (s.Partial) dc.DrawLine(Ink(Yours, 2.6), new Point(r.X + 5.5 * k, r.Y + 10 * k), new Point(r.X + 14.5 * k, r.Y + 10 * k));
                else if (s.On) { var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(new Point(r.X + 4.5 * k, r.Y + 9.5 * k), false, false); o.QuadraticBezierTo(new Point(r.X + 7.5 * k, r.Y + 12 * k), new Point(r.X + 9 * k, r.Y + 15.2 * k), true, true); o.QuadraticBezierTo(new Point(r.X + 14.5 * k, r.Y + 4.5 * k), new Point(r.X + 24 * k, r.Y - 3 * k), true, true); } g.Freeze(); dc.DrawGeometry(null, Ink(Yours, 2.6), g); } break;
            case Part.Radio: var mid = new Point(r.X + r.Width / 2, r.Y + r.Height / 2); dc.DrawEllipse(B(s.Hover ? High2 : T.Surface), P(s.Off ? Edge : T.Ink, 1.5), mid, r.Width / 2 - 0.75, r.Width / 2 - 0.75); if (s.On) dc.DrawEllipse(B(Yours), null, mid, r.Width * 0.26, r.Width * 0.26); break;
            case Part.Switch:
                var knob = r.Height - 9; var y = r.Y + r.Height / 2; Fill(dc, r, s.On ? Tab("Space") : T.Surface, s.Off ? Edge : T.Ink, 99, 1.5);
                if (s.On) dc.DrawEllipse(B(T.Dark ? C(0xD3E3EE) : C(0x566533)), null, new Point(r.Right - 4.5 - knob / 2, y), knob / 2, knob / 2); else dc.DrawEllipse(B(T.Bg), P(s.Off ? Edge : T.Ink, 1.5), new Point(r.X + 4.5 + knob / 2, y), knob / 2 - 0.75, knob / 2 - 0.75); break;
            case Part.Field: var thick = s.Focus ? 2.5 : 1.5; dc.DrawRectangle(B(T.Surface, 0.01), null, r); dc.DrawRectangle(B(s.Focus ? Yours : Edge), null, new Rect(r.X, r.Bottom - thick, r.Width, thick)); return;
            case Part.Thumb: Fill(dc, r, s.Hover || s.Down ? T.Dim : Edge, radius: 99); break;
            case Part.Knob: var c = new Point(r.X + r.Width / 2, r.Y + r.Height / 2); dc.DrawEllipse(B(T.Surface), P(T.Ink, 1.5), c, 8.25, 8.25); break;
            case Part.Page or Part.Window: dc.DrawRectangle(B(T.Bg), null, r); dc.DrawRectangle(Dots, null, r); break;
            case Part.Side: dc.DrawRectangle(B(Cover), null, r); dc.DrawRectangle(Cloth, null, r); break;
            case Part.Card or Part.Well or Part.Code: Fill(dc, r, T.Surface, T.Line, 6); break;
            case Part.Need: break;
            case Part.Menu or Part.Dialog or Part.Toast: Slip(T.Surface, 6); break;
            case Part.Panel: Slip(T.Bg, 10); dc.DrawRoundedRectangle(Dots, null, r, 10, 10); break;
            case Part.Tip: Fill(dc, r, T.Ink, radius: 6); break;
            case Part.Tag: Fill(dc, r, Tab("Settings"), radius: 4); break;
            case Part.Badge: Fill(dc, r, C(0xF0A077), radius: 99); break;
            case Part.Caption: if (s.Hover || s.Down) dc.DrawRectangle(B(Color.FromArgb((byte)(s.Down ? 60 : 36), 255, 255, 255)), null, r); break;
            case Part.CaptionClose: if (s.Hover || s.Down) dc.DrawRectangle(B(s.Down ? C(0xA82014) : C(0xC42B1C)), null, r); break;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    public override Brush InkOf(Part p, State s) => p switch
    {
        Part.Caption => B(OnCover), Part.CaptionClose => s.Hover || s.Down ? Brushes.White : B(OnCover), Part.Tip => B(T.Bg), Part.Badge => B(C(0x33170A)), _ when s.Off => B(T.Dim), Part.Main => B(T.AccentInk), Part.Link => B(Yours), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), _ => B(T.Ink),
    };
    public override Vector Nudge(Part p, State s) => s.Down && p is Part.Main or Part.Other or Part.Chip ? new(0, 1) : default;
    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other => new(14, 0, 14, 0), Part.Link => new(4, 0, 0, 0), Part.Choice => new(12, 0, 12, 0), Part.ChoiceFrame => new(1.2), Part.Nav => new(8, 0, 8, 0), Part.Row => new(8, 0, 8, 0), Part.MenuItem => new(10, 0, 10, 0), Part.Menu => new(6, 8, 6, 8), Part.Field => new(7, 0, 7, 0), Part.Dialog => new(32, 34, 32, 26), Part.Tip => new(10, 6, 10, 6), Part.Tag => new(8, 0, 8, 0), Part.Badge => new(4, 0, 4, 0), Part.Card => new(16), Part.Need => new(0), Part.Well => new(12), Part.Code => new(12, 8, 12, 8), Part.Toast => new(16, 0, 14, 0), _ => base.PadOf(p),
    };
    public override double HeightOf(Part p, bool small = false) => p switch
    {
        Part.Main or Part.Other => (small ? 28 : 32) * Grow, Part.Chip => 28 * Grow, Part.Link => 24 * Grow, Part.Icon => 30, Part.ChoiceFrame or Part.Field => 30 * Grow, Part.Choice => 27.6 * Grow, Part.Nav => 30 * Grow, Part.Row => 38 * Grow, Part.Line => 52 * Grow, Part.MenuItem => 32 * Grow, Part.Head => 26 * Grow, Part.Tick or Part.Radio => 20, Part.Switch => 24, Part.Badge => 16, Part.Tag => 20 * Grow, Part.Toast => 48 * Grow, Part.Knob => 22, _ => base.HeightOf(p, small),
    };
    public override bool WholeRows => true;
    public override double KnobWidth => 20;
    public override double BarWidth => 11;
    public override double ThumbInset => 3;

    // MARK: Levels: a row of circles colored in, 5% each

    public override double MeterHeight => 14;
    internal void Level(DrawingContext dc, double x, double mid, int n, double f, double? mark, bool past)
    {
        var c = past ? T.Accent : Plum; var pen = P(Edge, 1.2); f = Math.Clamp(f, 0, 1);
        for (var i = 0; i < n; i++)
        {
            var at = new Point(x + 4.5 + i * 11, mid); var part = Math.Clamp(f * n - i, 0, 1); if (part >= 0.97) { dc.DrawEllipse(B(c), null, at, 4.5, 4.5); continue; }
            dc.DrawEllipse(null, pen, at, 3.9, 3.9); if (part > 0.03) { dc.PushClip(new RectangleGeometry(new Rect(at.X - 4.5, at.Y - 5, 9 * part, 10))); dc.DrawEllipse(B(c), null, at, 4.5, 4.5); dc.Pop(); }
        }
        if (mark is double m) { var at = x + Math.Clamp(m, 0, 1) * (n * 11 - 2); dc.DrawLine(Ink(T.Dim, 1.4), new Point(at, mid + 7), new Point(at, mid + 10)); }
    }
    internal sealed class Dots20 : FrameworkElement
    {
        readonly int n; readonly double f; readonly double? mark; readonly bool past; public Dots20(Reading r, int n = 20) : this(r.Fraction, n, r.Mark, r.Past) { } public Dots20(double f, int n, double? mark = null, bool past = false) { this.f = f; this.n = n; this.mark = mark; this.past = past; Width = n * 11 - 2; Height = 20; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Center; }
        protected override void OnRender(DrawingContext dc) => (Current as DaybookSkin)?.Level(dc, 0, ActualHeight / 2, n, f, mark, past);
    }
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        var mid = r.Y + r.Height / 2; if (!m.Live) { Level(dc, r.X, mid - 1, Math.Clamp((int)((r.Width + 2) / 11), 4, 20), m.Fraction, m.Mark, m.Past); return; }
        // a pen line: thin where it could go, thick where it has been
        var at = r.X + r.Width * Math.Clamp(m.Fraction, 0, 1); dc.DrawLine(Ink(Edge, 1.5), new Point(at, mid), new Point(r.Right, mid)); if (at > r.X + 1) dc.DrawLine(Ink(Yours, 3.5), new Point(r.X, mid), new Point(at, mid));
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Strip(dc, r, Tab(on ? "Home" : "Settings"), on ? 0 : 3, 0);
    public override ChartPen Chart(string key) => new(Plum, 1.6, key is not "app", key == "app");
    public override Color MapColor(int i, bool folder) => Tab(new[] { "Files", "Heart", "Space", "Apps", "Home", "Pinned", "Tools", "Settings" }[i % 8]);

    public override PulseStyle Pulse(PulseSize size) => new() { Width = size switch { PulseSize.Heart => 2.1, PulseSize.Big => 1.75, PulseSize.Tiny => 1.5, _ => 1.75 }, Speed = size switch { PulseSize.Tiny => 55, PulseSize.Panel => 100, _ => 130 }, Gap = size == PulseSize.Tiny ? 12 : 24, Old = 0.62, Base = 0.8, Top = 0.04, Fade = 0, Dot = size == PulseSize.Tiny ? 1 : 1.4, Color = size == PulseSize.Tiny ? _ => C(0xF0B9CB) : _ => Plum };
}
