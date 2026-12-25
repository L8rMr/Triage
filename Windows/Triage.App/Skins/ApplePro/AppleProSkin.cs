using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;

namespace Triage.App;

/// Apple Pro: the computer's condition is the content, the controls float over it on glass, and there are very few boxes. Green means two
/// things only: the pulse, and something to press.
[Skin("apple")]
public sealed partial class AppleProSkin : Skin
{
    internal static AppleProSkin Me => Worn<AppleProSkin>.Now;
    internal static double Big => Math.Max(1, Look.TextScale);
    internal static double Up(double v) => Big <= 1 ? v : Math.Round(v * Big);
    /// A color of this theme's own, by its name in theme.json.
    internal SolidColorBrush K(string name) => B(More(name, T.Ink));
    Color With(Color c, double alpha) => Color.FromArgb((byte)Math.Clamp(alpha * 255, 0, 255), c.R, c.G, c.B);
    /// Gray controls: 12% of a cool gray, 18 while pointed at, 24 while pressed (about twice that in the dark).
    Color Gray(double light) => Color.FromArgb((byte)(255 * (T.Dark ? light * 2.1 : light)), 0x76, 0x76, 0x80);
    internal SolidColorBrush Glass => B(T.Dark ? Color.FromArgb(0xF2, 0x34, 0x34, 0x38) : Color.FromArgb(0xF0, 0xFC, 0xFC, 0xFD));
    internal SolidColorBrush SideFill => B(T.Dark ? Color.FromRgb(0x2A, 0x2A, 0x2D) : Color.FromRgb(0xF6, 0xF6, 0xF8));
    internal SolidColorBrush Sel => B(T.Dark ? Color.FromArgb(0x24, 0xEB, 0xEB, 0xF5) : Color.FromArgb(0x1C, 0x3C, 0x3C, 0x43));
    internal SolidColorBrush Dim => B(T.Dim); internal SolidColorBrush InkB => B(T.Ink); internal SolidColorBrush LineB => B(T.Line);
    /// Words to press, and the pulse: the brighter green in the dark. A person's own color wins for what's pressed.
    internal SolidColorBrush Go => B(Accent == T.Accent ? T.Good : Accent);

    public override double Size(double asked) => asked switch { < 11 => 11, <= 12 => 12, < 15 => 13, < 18 => 15, < 24 => 17, <= 30 => 26, _ => 32 };
    public override double Leading(double size) => size switch { <= 11 => 14, <= 12 => 15, <= 13 => 17, <= 15 => 20, <= 17 => 22, <= 22 => 26, <= 26 => 32, <= 32 => 38, _ => double.NaN };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.Bold ? FontWeights.Bold : asked >= FontWeights.SemiBold ? FontWeights.SemiBold : FontWeights.Normal;
    public override double ChartWord => 11;
    /// 0: plain, 1: semibold, 2: bold.
    internal TextBlock W(string text, double size = 13, int heavy = 0, Brush? ink = null, bool wrap = false)
    {
        var t = new TextBlock { Text = text, FontFamily = Font, FontSize = size * Look.TextScale, FontWeight = heavy switch { 0 => FontWeights.Normal, 1 => FontWeights.SemiBold, _ => FontWeights.Bold }, Foreground = ink ?? InkB, TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        if (Leading(size) is var l && !double.IsNaN(l)) { t.LineHeight = l * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; } return t;
    }

    protected override void Prepare()
    {
        T.Edge = T.Dark ? Color.FromRgb(0x5A, 0x5A, 0x60) : Color.FromRgb(0xC6, 0xC6, 0xCB); T.Hover = With(T.Ink, T.Dark ? 0.07 : 0.05); T.Track = T.TrackUp = T.Dark ? Color.FromRgb(0x3E, 0x3E, 0x43) : Color.FromRgb(0xE4, 0xE4, 0xE7); T.LineUp = T.Line; T.Faint = More("mark", T.Dim); T.Selection = T.Accent; T.SelectionInk = Colors.White; T.Field = T.Dark ? Color.FromRgb(0x36, 0x36, 0x39) : Color.FromRgb(0xEF, 0xEF, 0xF1); T.WarnInk = Colors.White; T.Surface = T.Dark ? Color.FromRgb(0x2C, 0x2C, 0x2E) : Color.FromRgb(0xF6, 0xF6, 0xF8); T.Shade = More("dim", T.Shade); T.Pad = 24;
    }
    public override double Corner(Part p) => p switch { Part.Tick => 5, Part.Radio or Part.Switch or Part.Knob or Part.Badge or Part.Thumb or Part.Toast or Part.Tag => 99, Part.Menu or Part.Tip => p == Part.Tip ? 7 : 11, Part.MenuItem => 6, Part.Dialog => 26, Part.Panel => 22, Part.Card or Part.Need or Part.Well => 14, Part.Code => 10, Part.Page or Part.Window or Part.Side or Part.Line or Part.Caption or Part.CaptionClose => 0, _ => 8 };
    public override Color Beat(double bpm) => T.Good;
    public override Color Series(string key) => More("meter", T.Dim);
    public override PulseStyle Pulse(PulseSize size) => size switch
    {
        PulseSize.Heart => new() { Width = 2.5, Speed = 118, Gap = 28, Old = 1, Flat = true, Fade = 0, Dot = 0, Base = 0.76, Top = 0.07, Color = Beat }, PulseSize.Big => new() { Width = 2.25, Speed = 118, Gap = 28, Old = 1, Flat = true, Fade = 0, Dot = 0, Base = 0.80, Top = 0.03, Color = Beat },
        PulseSize.Panel => new() { Width = 2, Speed = 80, Gap = 22, Old = 1, Flat = true, Fade = 0, Dot = 0, Base = 0.8, Top = 0.04, Color = Beat }, _ => new() { Width = 1.75, Speed = 40, Gap = 8, Old = 0.55, Flat = true, Fade = 0, Dot = 0, Base = 0.8, Top = 0.06, Color = Beat },
    };

    // MARK: Painting

    /// A soft shadow, one hairline, a bright rim inside it, and the fill.
    internal void Float_(DrawingContext dc, Rect r, double radius, Brush? fill = null, bool deep = false)
    {
        var n = deep ? 14 : 8; var a = (T.Dark ? 0.045 : 0.0085) * (deep ? 1.3 : 1); radius = Math.Min(radius, Math.Min(r.Width, r.Height) / 2); for (var i = n; i > 0; i--) { var d = i * (deep ? 2.0 : 1.7); dc.DrawRoundedRectangle(B(Color.FromArgb((byte)(255 * a), 0, 0, 0)), null, new Rect(r.X - d, r.Y - d + (deep ? 7 : 4), r.Width + 2 * d, r.Height + 2 * d), radius + d, radius + d); }
        dc.DrawRoundedRectangle(K("glassLine"), null, new Rect(r.X - 0.6, r.Y - 0.6, r.Width + 1.2, r.Height + 1.2), radius + 0.6, radius + 0.6); dc.DrawRoundedRectangle(B(T.Bg), null, r, radius, radius); dc.DrawRoundedRectangle(fill ?? Glass, null, r, radius, radius); var rim = P(More("glassRim", Colors.White), 0.8); dc.DrawRoundedRectangle(null, rim, new Rect(r.X + 0.4, r.Y + 0.4, Math.Max(0, r.Width - 0.8), Math.Max(0, r.Height - 0.8)), radius - 0.4, radius - 0.4);
    }
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (r.Width < 1 || r.Height < 1) return; var c = Corner(part);
        switch (part)
        {
            case Part.Main: Fill(dc, r, s.Off ? Gray(0.12) : s.Down ? Tokens.Blend(ButtonFill, Colors.Black, 0.12) : s.Hover ? Tokens.Blend(ButtonFill, Colors.White, 0.07) : ButtonFill, radius: r.Height > 34 * Big ? 99 : c); break;
            case Part.Other or Part.Chip: Fill(dc, r, s.On ? Sel.Color : Gray(s.Down ? 0.24 : s.Hover && !s.Off ? 0.17 : 0.12), radius: r.Height > 34 * Big ? 99 : c); break;
            case Part.Icon: Fill(dc, r, s.Down ? Gray(0.22) : s.On ? Gray(0.18) : s.Hover && !s.Off ? Gray(0.10) : Colors.Transparent, radius: c); break;
            case Part.Choice: if (s.On) { dc.DrawRoundedRectangle(B(Colors.Black, 0.10), null, new Rect(r.X, r.Y + 1, r.Width, r.Height), 6, 6); Fill(dc, r, ChoiceFill ?? (T.Dark ? Color.FromRgb(0x63, 0x63, 0x68) : Colors.White), radius: 6); } break;
            case Part.ChoiceFrame: Fill(dc, r, Gray(0.12), radius: c); break;
            case Part.Nav or Part.NavChild: Fill(dc, r, s.On ? Sel.Color : s.Down ? Gray(0.16) : s.Hover ? Gray(0.08) : Colors.Transparent, radius: c); break;
            case Part.Row: Fill(dc, r, s.On ? ButtonFill : s.Hover ? Gray(0.10) : s.Alt ? Gray(0.05) : Colors.Transparent, radius: c); break;
            case Part.Line: if (s.Hover) Fill(dc, new Rect(r.X - 10, r.Y + 1, r.Width + 20, r.Height - 2), Gray(s.Down ? 0.12 : 0.06), radius: 10); break;
            case Part.Tile or Part.Act: if (s.Hover) Fill(dc, r, Gray(s.Down ? 0.14 : 0.07), radius: 10); break;
            case Part.MenuItem: if (s.Hover || s.On) Fill(dc, r, ButtonFill, radius: c); break;
            case Part.Tick or Part.Radio:
                var w = Math.Min(r.Width, r.Height); var b = new Rect(r.X + (r.Width - w) / 2, r.Y + (r.Height - w) / 2, w, w); if (s.On || s.Partial) { Fill(dc, b, s.Off ? Gray(0.3) : ButtonFill, radius: c); if (part == Part.Radio) dc.DrawEllipse(B(ButtonText), null, new Point(b.X + w / 2, b.Y + w / 2), w * 0.2, w * 0.2); else Check(dc, b, s.Partial, ButtonText); } else Fill(dc, b, s.Down ? Gray(0.24) : s.Hover ? Gray(0.08) : null, s.Off ? T.Track : More("mark", T.Dim), c, 1.1); break;
            case Part.Switch: Fill(dc, r, s.On ? s.Off ? Gray(0.3) : ButtonFill : Gray(0.26), radius: 99); var k = r.Height - 4; var wide = k * 1.32; var x = s.On ? r.Right - wide - 2 : r.X + 2; dc.DrawRoundedRectangle(B(Colors.Black, 0.14), null, new Rect(x, r.Y + 2.8, wide, k), k / 2, k / 2); Fill(dc, new Rect(x, r.Y + 2, wide, k), Colors.White, radius: 99); break;
            case Part.Field or Part.Search or Part.Popup: Fill(dc, r, Gray(s.Hover && part == Part.Popup ? 0.17 : 0.12), radius: c); if (s.Focus) FocusRing(dc, part, r); return;
            case Part.Thumb: Fill(dc, r, Gray(s.Hover || s.Down ? 0.75 : 0.42), radius: 99); break;
            case Part.Knob: var q = new Rect(r.X, r.Y + (r.Height - 18) / 2, r.Width, 18); for (var i = 3; i > 0; i--) dc.DrawRoundedRectangle(B(Colors.Black, 0.05), null, new Rect(q.X - i * 0.7, q.Y - i * 0.7 + 1, q.Width + i * 1.4, q.Height + i * 1.4), 11, 11); Fill(dc, q, s.Off ? T.Track : Colors.White, radius: 99); break;
            case Part.Page or Part.Window: Fill(dc, r, T.Bg); break;
            case Part.Side: Fill(dc, r, SideFill.Color); break;
            case Part.Card or Part.Well: Fill(dc, r, T.Dark ? Color.FromRgb(0x26, 0x26, 0x29) : Color.FromRgb(0xF7, 0xF7, 0xF9), radius: c); break;
            case Part.Code: Fill(dc, r, T.Dark ? Color.FromRgb(0x2C, 0x2C, 0x2E) : Color.FromRgb(0xEC, 0xEC, 0xF1), radius: c); break;
            case Part.Need: Fill(dc, r, More("warnRow", T.Surface), radius: c); break;
            case Part.Menu or Part.Tip: Fill(dc, r, T.Dark ? Color.FromRgb(0x32, 0x32, 0x36) : Color.FromRgb(0xFA, 0xFA, 0xFB), T.Dark ? Color.FromRgb(0x4E, 0x4E, 0x54) : Color.FromRgb(0xD4, 0xD4, 0xD8), c); break;
            case Part.Dialog or Part.Panel: Fill(dc, r, T.Dark ? Color.FromRgb(0x30, 0x30, 0x33) : Color.FromRgb(0xF6, 0xF6, 0xF8), T.Dark ? Color.FromRgb(0x55, 0x55, 0x5A) : Colors.White, c); break;
            case Part.Toast: Float_(dc, r, 99); break;
            case Part.Tag: Fill(dc, r, Gray(0.12), radius: c); break;
            case Part.Badge: Fill(dc, r, More("badge", T.Warn), radius: c); break;
            default: base.Paint(dc, part, r, s); return;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    /// Three wide, the accent at 55%, two outside the control's own shape.
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Nav or Part.NavChild or Part.Row or Part.MenuItem or Part.Choice or Part.Act or Part.Tile or Part.Line or Part.Caption or Part.CaptionClose ? -1.5 : 3.5; var rad = Math.Min(part is Part.Main or Part.Other && r.Height > 34 * Big ? 99 : Corner(part), r.Height / 2) + o; var pen = P(With(Go.Color, 0.6), 3); dc.DrawRoundedRectangle(null, pen, new Rect(r.X - o, r.Y - o, Math.Max(0, r.Width + 2 * o), Math.Max(0, r.Height + 2 * o)), Math.Max(2, rad), Math.Max(2, rad));
    }
    public override Brush InkOf(Part part, State s) => part switch
    {
        _ when s.Off => K("mark"), Part.Main => B(ButtonText), Part.Link => Go, Part.MenuItem => s.Hover || s.On ? B(ButtonText) : InkB, Part.Row => s.On ? Brushes.White : InkB, Part.Badge => Brushes.White, Part.Choice => s.On && ChoiceFill is { } f ? B(Tokens.On(f)) : InkB, Part.Head => s.On || s.Hover ? InkB : Dim, Part.CaptionClose when s.Hover || s.Down => Brushes.White, _ => InkB,
    };
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other => new(12, 0, 12, 0), Part.Link => new(2, 0, 2, 0), Part.Choice => new(12, 0, 12, 0), Part.ChoiceFrame => new(2), Part.Chip => new(10, 0, 10, 0), Part.Nav => new(8, 0, 8, 0), Part.NavChild => new(26, 0, 8, 0), Part.Row => new(8, 0, 8, 0), Part.Field or Part.Search => new(9, 0, 9, 0), Part.Popup => new(11, 0, 26, 0), Part.Menu => new(5), Part.MenuItem => new(9, 0, 12, 0), Part.MenuLine => new(9, 0, 9, 0), Part.Tip => new(8, 4, 8, 5),
        Part.Card => new(16), Part.Need => new(16, 10, 12, 10), Part.Well => new(12), Part.Code => new(12, 9, 12, 9), Part.Dialog => new(20), Part.Toast => new(16, 0, 7, 0), Part.Tag => new(8, 0, 8, 0), Part.Badge => new(4, 0, 4, 0), _ => new(0),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other or Part.Link or Part.Icon or Part.Field or Part.Search or Part.Popup or Part.ChoiceFrame => Up(small ? 24 : 28), Part.Choice => Up(24), Part.Chip => Up(24), Part.Nav or Part.NavChild or Part.Row => Up(28), Part.Line => Up(46), Part.MenuItem => Up(26), Part.MenuLine => 11, Part.Head => Up(24), Part.Tick or Part.Radio => 16, Part.Switch => 22, Part.Badge => Up(17), Part.Tag => Up(20), Part.Toast => Up(44), Part.Knob => 22, _ => double.NaN,
    };
    public override Thickness SignPad => new(8, 0, -4, 0); public override double KnobWidth => 24; public override double BarWidth => 12; public override double ThumbInset => 3; public override double MeterHeight => 8; public override string PopupSign => "down";
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        if (m.Slider) { var y = r.Y + (r.Height - 6) / 2; Fill(dc, new Rect(r.X, y, r.Width, 6), T.Track, radius: 3); Fill(dc, new Rect(r.X, y, Math.Max(6, r.Width * Math.Clamp(m.Fraction, 0, 1)), 6), ButtonFill, radius: 3); return; }
        MeterAp.Draw(dc, r, 4, T.Track, (m.Fraction, m.Past ? m.Warn ? T.Warn : T.Busy : m.Live ? ButtonFill : More("meter", T.Dim))); if (m.Mark is not double k) return; var x = Math.Round(r.X + r.Width * Math.Clamp(k, 0, 1)); Fill(dc, new Rect(x - 1.5, r.Y, 1.5, r.Height), T.Bg);      // where Triage speaks up: a thin cut
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Fill(dc, r, on ? ButtonFill : More("meter2", T.Dim), radius: 5);
    static readonly uint[] shades = { 0xA9D8C5, 0xBFD3E8, 0xD9D3E9, 0xEFDCC3, 0xD6D6DB }, night = { 0x1F5F49, 0x2E4A66, 0x4A3F66, 0x66502E, 0x48484D };
    public override Color MapColor(int i, bool folder) { var v = (T.Dark ? night : shades)[i % 5]; var c = Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v); return folder ? c : Tokens.Blend(c, T.Bg, 0.45); }

    // MARK: Pictures: one color, that of the words around them

    public override double IconSize(double asked) => asked <= 11 ? 13 : asked <= 14 ? 16 : asked <= 20 ? 18 : asked <= 26 ? 22 : asked;
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false) => base.Icon(symbol, asked, brush is SolidColorBrush b && (b.Color == Accent || b.Color == T.Accent) && asked > 13 ? InkB : brush, false);
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size) { var v = size > 24 ? size : 18; if (path.Length > 3 && !Demo.On && kind is "Program" or "Shortcut" or "Steam game" or "Epic Games game" or "GOG game" or "Battle.net game" && Thumbs.Icon(path, size > 24 ? 48 : 32) is { } own) return new Image { Source = own, Width = v, Height = v }; return path.Length <= 3 ? new KitIcon("storage", v) : new FileAp(kind, dir, path) { Width = v, Height = v }; }
    public override FrameworkElement AppIcon(string? path, string name, double size) { if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center }; return new LetterAp(name) { Width = size, Height = size }; }

    // MARK: Charts

    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) { var e = new LineAp(values.Select((v, i) => (i / Math.Max(1.0, values.Count - 1), v)).ToList(), 0, max > 0 ? max : Math.Max(1e-6, values.DefaultIfEmpty(0).Max() * 1.25)) { Height = key == "app" ? 18 : height, Thin = 1.5, Color = key == "heart" ? T.Good : More("meter", T.Dim) }; if (key == "app") { e.Width = 64; e.HorizontalAlignment = HorizontalAlignment.Left; } return e; }
    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels)
    {
        if (pts.Count < 2) return new Border { Height = height }; double a = pts[0].t, b = Math.Max(a + 1e-6, pts[^1].t); var heart = key == "heart"; var top = heart ? Math.Max(125, pts.Max(p => p.v) * 1.04) : (max ?? Math.Max(1e-6, pts.Max(p => p.v))) * 1.05; return new LineAp(pts.Select(p => ((p.t - a) / (b - a), p.v)).ToList(), heart ? 45 : min ?? 0, top) { Height = height + 20, Color = heart ? T.Good : More("meter", T.Dim), Lines = heart ? new[] { 60.0, 90, 120 } : new[] { 0, top / 2.1, top / 1.05 }, Labels = labels ?? Array.Empty<string>(), Bytes = top >= 1e5 };
    }
    public override FrameworkElement BarChart(IReadOnlyList<(string label, double value)> data, string key, double height) => new Bars(data, new ChartPen(More("meter", T.Dim))) { Height = height };
}

/// A bar in one or more parts, with a hair of space between them.
sealed class MeterAp : FrameworkElement
{
    readonly (double part, Color color)[] parts; readonly double radius; public MeterAp(double radius, params (double part, Color color)[] parts) { this.radius = radius; this.parts = parts; Height = 8; }
    protected override void OnRender(DrawingContext dc) { if (ActualWidth > 4) Draw(dc, new Rect(RenderSize), radius, Skin.Current.T.Track, parts); }
    public static void Draw(DrawingContext dc, Rect r, double radius, Color track, params (double part, Color color)[] parts)
    {
        radius = Math.Min(radius, r.Height / 2); dc.PushClip(new RectangleGeometry(r, radius, radius)); dc.DrawRectangle(Skin.B(track), null, r); var x = r.X; foreach (var (part, color) in parts) { var w = r.Width * Math.Clamp(part, 0, 1); if (part > 0) w = Math.Max(w, 3); w = Math.Min(w, r.Right - x); if (w <= 0) continue; dc.DrawRectangle(Skin.B(color), null, new Rect(x, r.Y, w, r.Height)); x += w; if (parts.Length > 1) { dc.DrawRectangle(Skin.B(Skin.Current.T.Bg), null, new Rect(x, r.Y, 1.5, r.Height)); x += 1.5; } } dc.Pop();
    }
}

/// A smooth line with quiet level lines, their numbers at the right, hours under it, and its highest point named.
sealed class LineAp : FrameworkElement
{
    readonly IReadOnlyList<(double x, double v)> pts; readonly double low, high; public double Thin = 2; public Color Color; public double[] Lines = Array.Empty<double>(); public string[] Labels = Array.Empty<string>(); public (double at, string text)[] Ticks = Array.Empty<(double, string)>(); public (double at, double v, string text)? Peak; public bool Bytes;
    public LineAp(IReadOnlyList<(double x, double v)> pts, double low, double high) { this.pts = pts; this.low = low; this.high = high; }
    protected override void OnRender(DrawingContext dc)
    {
        var s = Skin.Current; double w = ActualWidth, h = ActualHeight; if (w < 8 || h < 6) return; var big = Look.TextScale; FormattedText F(string t, Brush b, bool bold = false) => new(t, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(s.Font, FontStyles.Normal, bold ? FontWeights.SemiBold : FontWeights.Normal, FontStretches.Normal), 11 * big, b, 1.25);
        var dim = Skin.B(s.T.Dim); var nums = Lines.Select(l => F(Bytes ? Fmt.Bytes(l) : $"{l:0}", dim)).ToList(); var right = nums.Count > 0 ? w - Math.Max(30 * big, nums.Max(n => n.Width) + 10) : w; var foot = h - (Labels.Length + Ticks.Length > 0 ? 18 * big : 1); var top = nums.Count > 0 ? 6 * big : 1; double Y(double v) => foot - (Math.Clamp(v, low, high) - low) / Math.Max(1e-9, high - low) * (foot - top);
        for (var i = 0; i < Lines.Length; i++) { var y = Math.Round(Y(Lines[i])) + 0.5; dc.DrawLine(new Pen(Skin.B(s.T.Line), 1), new Point(0, y), new Point(right, y)); dc.DrawText(nums[i], new Point(w - nums[i].Width, y - nums[i].Height / 2)); }
        foreach (var (at, text) in Ticks) { var x = Math.Round(at * right) + 0.5; dc.DrawLine(new Pen(Skin.B(s.T.Line), 1) { DashStyle = new DashStyle(new double[] { 3, 3 }, 0) }, new Point(x, top), new Point(x, foot)); var t = F(text, dim); if (x + 4 + t.Width < right + 6) dc.DrawText(t, new Point(x + 4, foot + 3)); }
        for (var i = 0; i < Labels.Length; i++) { var t = F(Labels[i], dim); var x = Labels.Length == 1 ? 0 : (right - t.Width) * i / (Labels.Length - 1.0); dc.DrawText(t, new Point(x, foot + 3)); }
        if (pts.Count < 2) return; var keep = pts.Count > w / 3 ? (int)Math.Ceiling(pts.Count / (w / 3)) : 1; var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(pts[0].x * right, Y(pts[0].v)), false, false); for (var i = keep; i < pts.Count; i += keep) c.LineTo(new Point(pts[i].x * right, Y(pts[i].v)), true, true); c.LineTo(new Point(pts[^1].x * right, Y(pts[^1].v)), true, true); } g.Freeze();
        dc.DrawGeometry(null, new Pen(Skin.B(Color), Thin) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, g); if (Peak is not { } p) return; var at0 = new Point(p.at * right, Y(p.v)); dc.DrawEllipse(Skin.B(s.T.Bg), new Pen(Skin.B(Color), 2), at0, 3.6, 3.6); var words = F(p.text, Skin.B(s.T.Ink), true); var left = at0.X + 10 + words.Width > right; var spot = new Point(left ? at0.X - 10 - words.Width : at0.X + 10, at0.Y - words.Height / 2 + 1); dc.DrawRoundedRectangle(Skin.B(s.T.Bg, 0.85), null, new Rect(spot.X - 3, spot.Y, words.Width + 6, words.Height), 3, 3); dc.DrawText(words, spot);
    }
}

/// A folder in quiet blue, or a sheet with its kind on a small colored band.
sealed class FileAp : FrameworkElement
{
    readonly string kind, ext; readonly bool dir; public FileAp(string kind, bool dir, string path) { this.kind = kind; this.dir = dir; ext = dir ? "" : System.IO.Path.GetExtension(path).TrimStart('.').ToUpperInvariant(); if (ext.Length > 4) ext = ext[..3]; VerticalAlignment = VerticalAlignment.Center; IsHitTestVisible = false; }
    static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    protected override void OnRender(DrawingContext dc)
    {
        var k = Math.Min(ActualWidth, ActualHeight) / 18; if (k <= 0) return; dc.PushTransform(new ScaleTransform(k, k)); var dark = Skin.Current.T.Dark; var edge = new Pen(Skin.B(dark ? C(0x8E8E93) : C(0xB4B4BA)), 0.8); var paper = Skin.B(dark ? C(0xE8E8EC) : Colors.White); void Box(uint c, double x, double y, double w, double h, double r) => dc.DrawRoundedRectangle(Skin.B(C(c)), null, new Rect(x, y, w, h), r, r);
        if (dir) { Box(0x7FA6C9, 0.5, 2.4, 8, 5, 1.6); Box(0x7FA6C9, 0.5, 3.8, 17, 10, 1.8); Box(0xA3C2DE, 0.5, 5.6, 17, 10, 1.8); }
        else if (kind is "Image" or "Picture") { dc.DrawRoundedRectangle(paper, edge, new Rect(0.6, 2.8, 16.8, 12.4), 1.6, 1.6); Box(0xBFE0F2, 2, 4.2, 14, 9.6, 0.6); dc.DrawEllipse(Skin.B(C(0xF6D365)), null, new Point(12.4, 6.6), 1.3, 1.3); dc.PushClip(new RectangleGeometry(new Rect(2, 4.2, 14, 9.6))); MarkAq.Solid(dc, Skin.B(C(0x5E9C76)), 1, 14, 6.4, 7.8, 9.8, 11.4, 11.8, 9.6, 17, 14); dc.Pop(); }
        else if (kind is "Program" or "Installer") { MarkAq.Solid(dc, Skin.B(C(0xDDDFE4)), 3.6, 8.6, 5, 1.8, 13, 1.8, 14.4, 8.6); dc.DrawRoundedRectangle(paper, edge, new Rect(1.2, 8.2, 15.6, 7.4), 2, 2); dc.DrawEllipse(Skin.B(C(0x8E8E93)), null, new Point(13.6, 12), 1, 1); var a = new Pen(Skin.B(C(0x6C6C72)), 1.3) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; dc.DrawLine(a, new Point(9, 2.8), new Point(9, 6.4)); dc.DrawLine(a, new Point(7.2, 4.9), new Point(9, 6.6)); dc.DrawLine(a, new Point(10.8, 4.9), new Point(9, 6.6)); }
        else
        {
            var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(3.4, 2), true, true); c.LineTo(new Point(3.4, 1), true, true); c.LineTo(new Point(10.6, 1), true, true); c.LineTo(new Point(14.6, 5), true, true); c.LineTo(new Point(14.6, 17), true, true); c.LineTo(new Point(3.4, 17), true, true); } g.Freeze(); dc.DrawGeometry(paper, new Pen(edge.Brush, 0.8) { LineJoin = PenLineJoin.Round }, g); MarkAq.Solid(dc, Skin.B(C(0xD9DADF)), 10.6, 1, 14.6, 5, 10.6, 5);
            if (ext.Length > 0) { uint band = kind switch { "PDF document" or "PDF" => 0xC23B3Bu, "Spreadsheet" => 0x2F8F5B, "Audio" or "Sound" => 0x7A56B8, "Video" or "Movie" => 0x2F6FA8, "Archive" => 0x6C6C72, "Presentation" => 0xC9772B, _ => 0x3F7FC1 }; Box(band, 4.8, 9.2, 8.4, 4.4, 0.8); var t = new FormattedText(ext, System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(Skin.Current.Font, FontStyles.Normal, FontWeights.Bold, FontStretches.Normal), ext.Length > 3 ? 2.7 : 3.3, Brushes.White, 2); dc.DrawText(t, new Point(9 - t.Width / 2, 11.4 - t.Height / 2)); }
        }
        dc.Pop();
    }
}

/// An app that brought no icon: its first letter on a soft rounded square.
sealed class LetterAp : FrameworkElement
{
    static readonly uint[] hues = { 0x4C7DB8, 0x2F8F72, 0xB8683A, 0x7A60B0, 0x4E8C9C, 0xA85470 }; readonly string name; public LetterAp(string name) { this.name = name; VerticalAlignment = VerticalAlignment.Center; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc) { var w = Math.Min(ActualWidth, ActualHeight); if (w < 4) return; var v = hues[Math.Abs(name.Sum(c => c)) % hues.Length]; dc.DrawRoundedRectangle(Skin.B(Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v)), null, new Rect(0, 0, w, w), w * 0.24, w * 0.24); var t = new FormattedText(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(Skin.Current.Font, FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal), w * 0.6, Brushes.White, 2); dc.DrawText(t, new Point((w - t.Width) / 2, (w - t.Height) / 2)); }
}

/// Something that floats: glass over the page, a hairline, a bright rim, and a soft shadow.
sealed class GlassAp : Decorator
{
    readonly double radius; readonly bool side; public GlassAp(UIElement? child, double radius = 99, bool side = false) { this.radius = radius; this.side = side; Child = child!; }
    protected override void OnRender(DrawingContext dc) { if (ActualWidth > 4 && ActualHeight > 4) AppleProSkin.Me.Float_(dc, new Rect(RenderSize), radius, side ? AppleProSkin.Me.SideFill : null); }
}
