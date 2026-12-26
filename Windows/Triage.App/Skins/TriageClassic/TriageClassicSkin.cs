using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Triage Classic: the app as it was before the redesign (1.1.14). Flat cards with 16-point corners, small capital headings, a color
/// for every reading, a narrow rail of icons, and a heart pill at the top. The measures and colors are the old source's own.
[Skin("classic")]
public sealed partial class TriageClassicSkin : Skin
{
    internal static TriageClassicSkin Me => Worn<TriageClassicSkin>.Now;
    /// Things that hold words grow with Text size, and never shrink below 100%.
    internal static double Big => Math.Max(1, Look.TextScale);
    internal static double Up(double v) => Big <= 1 ? v : Math.Round(v * Big);

    protected override void Prepare()
    {
        T.Pad = 28; T.Radius = 16; T.LineUp = T.Line;
        // a wash over whatever is under it: 7% white on the dark, 5% black on the light
        T.Hover = T.Dark ? Color.FromArgb(18, 255, 255, 255) : Color.FromArgb(14, 0, 0, 0); T.Track = T.TrackUp = T.Dark ? Color.FromArgb(26, 255, 255, 255) : Color.FromArgb(22, 0, 0, 0);
        T.Edge = T.Dark ? Color.FromRgb(0x33, 0x47, 0x74) : Color.FromRgb(0xC3, 0xCB, 0xD5); T.WindowEdge = T.Dark ? Color.FromRgb(0x26, 0x3A, 0x64) : Color.FromRgb(0xCB, 0xD2, 0xDB); T.Field = T.Surface;
    }
    internal SolidColorBrush Dim => B(T.Dim); internal SolidColorBrush Quiet => B(T.Faint); internal SolidColorBrush Ink => B(T.Ink); internal SolidColorBrush LineB => B(T.Line); internal SolidColorBrush Wash => B(T.Hover);

    // MARK: A color per reading

    static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    /// The old theme's colors, dark and light. "time" and "pc" were Home's own: the purple of screen time and the blue of the computer.
    public override Color Series(string key) => key switch
    {
        "cpu" or "app" => C(T.Dark ? 0x5A82B3u : 0x2F6FDB), "mem" => C(T.Dark ? 0xB5B1D8u : 0x7C4DDB), "net" => C(T.Dark ? 0xF3A257u : 0xD9822B), "heat" or "hot" => C(T.Dark ? 0xFFDD00u : 0xB98200),
        "time" => C(0x7C5CFF), "pc" or "gpu" => C(T.Dark ? 0x2FA8FFu : 0x1F7FD0), "warn" => T.Warn, _ => T.Good == T.Accent ? Accent : T.Good,
    };
    /// A color as words on a card: moved toward the ink until it reads. Big figures need less.
    internal SolidColorBrush Say(Color c, bool big = false) { var need = big ? 3.0 : 4.5; for (var i = 0; i < 12 && Tokens.Contrast(c, T.Surface) < need; i++) c = Tokens.Blend(c, T.Ink, 0.1); return B(c); }
    internal static Color Soft(Color c, double a) => Color.FromArgb((byte)(255 * a), c.R, c.G, c.B);
    /// On the monitor, which is black in light and dark.
    internal Color Glow(double bpm) => BpmWord.Level(bpm) switch { 0 => Accent == T.Accent ? C(0x00B49B) : Accent, 1 => C(0xF3A257), _ => C(0xF15A30) };
    /// "Resting", "Active", "Working hard": what this look has always called it.
    internal static string Status => BpmWord.Level(Vitals.Bpm) switch { 0 => Vitals.Bpm < 80 ? "Resting" : "Active", 1 => "Busy", _ => "Working hard" };

    // MARK: Type: 13 for most words, 12 for what's beside them, bold titles, and figures that keep their places

    public override double Size(double asked) => asked switch { <= 12 => 12, < 14 => 13, < 15 => 14, < 16 => 15, < 18 => 16, < 23 => 20, < 28 => 24, <= 30 => 28, _ => 30 };
    public override FontWeight Weight(FontWeight asked) => asked;
    public override double ChartWord => 11;
    internal TextBlock W(string text, double size = 13, FontWeight? weight = null, Brush? ink = null, bool wrap = false, bool mono = false) => new()
    {
        Text = text, FontFamily = mono ? Mono : size >= 20 ? TitleFont : Font, FontSize = size * Look.TextScale, FontWeight = weight ?? FontWeights.Normal, Foreground = ink ?? Ink, HorizontalAlignment = HorizontalAlignment.Left,
        TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap,
    };
    /// A small heading in spaced capitals.
    internal TextBlock Caps(string text, double size = 11)
    {
        var t = W(string.Join('\u200A', text.ToUpperInvariant().ToCharArray()), size, FontWeights.SemiBold, Dim); System.Windows.Automation.AutomationProperties.SetName(t, text); System.Windows.Automation.AutomationProperties.SetHeadingLevel(t, System.Windows.Automation.AutomationHeadingLevel.Level2); return t;
    }

    // MARK: The heart line

    public override PulseStyle Pulse(PulseSize size) => size switch
    {
        PulseSize.Heart => new() { Width = 2, Speed = 220, Gap = 40, Old = 0.55, Fade = 14, Base = 0.68, Top = 0.14, Dot = 1.75, Color = Glow },
        PulseSize.Big => new() { Width = 1.75, Speed = 80, Gap = 18, Old = 0.55, Fade = 10, Base = 0.74, Top = 0.05, Dot = 1.75, Color = Beat },
        PulseSize.Panel => new() { Width = 1.75, Speed = 80, Gap = 18, Old = 0.55, Fade = 10, Base = 0.72, Top = 0.05, Dot = 1.75, Color = Beat },
        _ => new() { Width = 1.4, Speed = 20, Gap = 4, Old = 0.85, Flat = true, Fade = 0, Base = 0.72, Top = 0.08, Dot = 1, Color = Beat },
    };

    // MARK: Painting

    public override double Corner(Part p) => p switch
    {
        Part.Card or Part.Need or Part.Tile or Part.Dialog => 16, Part.Panel => 14, Part.Act or Part.Toast or Part.Well => 12, Part.Menu or Part.ChoiceFrame or Part.Search or Part.Code => 10,
        Part.Tick => 4, Part.Tip or Part.MenuItem => 6, Part.Link or Part.Icon or Part.Radio or Part.Switch or Part.Knob or Part.Badge or Part.Tag or Part.Chip => 99, Part.Page or Part.Window or Part.Side or Part.Caption or Part.CaptionClose => 0, _ => 8,
    };
    /// Buttons: a tint of the accent, with its words in the accent.
    Color Tint(double a) => Soft(Accent, T.Dark ? a : a * 0.85);
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (r.Width < 1 || r.Height < 1) return; var c = Corner(part);
        switch (part)
        {
            case Part.Main: Fill(dc, r, s.Off ? T.Track : s.Down ? Tokens.Blend(ButtonFill, Colors.Black, 0.22) : s.Hover ? Tokens.Blend(ButtonFill, T.Dark ? Colors.White : Colors.Black, 0.12) : ButtonFill, radius: c); break;
            case Part.Other or Part.Chip: Fill(dc, r, s.Off ? T.Hover : s.On ? T.Selection : Tint(s.Down ? 0.34 : s.Hover ? 0.25 : 0.16), radius: c); break;
            case Part.Icon: Fill(dc, r, s.On ? T.Selection : s.Down ? T.Track : s.Hover && !s.Off ? T.Hover : Colors.Transparent, radius: c); break;
            case Part.Choice: if (s.On) Fill(dc, r, ChoiceFill ?? T.Selection, Soft(Accent, 0.35), c); else if (s.Hover) Fill(dc, r, T.Hover, radius: c); break;
            case Part.ChoiceFrame: Fill(dc, r, T.Dark ? T.Bg : T.Sidebar, T.Line, c); break;
            case Part.Nav or Part.NavChild: Fill(dc, r, s.On ? T.Selection : s.Hover || s.Down ? T.Hover : Colors.Transparent, radius: r.Height > 40 && r.Width < 200 ? 14 : c); break;      // the rail's tiles are rounder
            case Part.MenuItem: Fill(dc, r, s.On || s.Hover ? T.Selection : Colors.Transparent, radius: c); break;
            case Part.Row: Fill(dc, r, s.On ? T.Selection : s.Hover ? T.Hover : Colors.Transparent, radius: c); break;
            case Part.Line: if (s.Hover || s.Down) Fill(dc, new Rect(r.X - 8, r.Y + 2, r.Width + 16, Math.Max(1, r.Height - 4)), T.Hover, radius: c); break;
            case Part.Act: Fill(dc, r, s.Down ? T.Track : s.Hover ? T.Hover : Colors.Transparent, radius: c); break;
            case Part.Tile or Part.Card or Part.Need: Fill(dc, r, s.Down ? Tokens.Blend(T.Surface, T.Ink, 0.07) : s.Hover ? Tokens.Blend(T.Surface, T.Ink, 0.035) : T.Surface, T.Line, c); break;
            case Part.Well or Part.Code: Fill(dc, r, T.Dark ? T.Sidebar : T.Bg, T.Line, c); break;
            case Part.Switch:
                var k = r.Height - 6; Fill(dc, r, s.On ? s.Off ? T.Track : ButtonFill : T.Dark ? Color.FromArgb(46, 255, 255, 255) : Color.FromArgb(56, 0, 0, 0), radius: 99);
                Fill(dc, new Rect(s.On ? r.Right - k - 3 : r.X + 3, r.Y + 3, k, k), s.Off ? T.Faint : Colors.White, radius: 99); break;
            case Part.Tick or Part.Radio when !s.On && !s.Partial: Fill(dc, r, s.Hover ? T.Hover : null, s.Off ? T.Edge : T.Faint, c, 1.5); break;
            case Part.Field or Part.Search or Part.Popup: Fill(dc, r, T.Dark || part == Part.Search ? T.Field : T.Surface, s.Focus ? Accent : s.Hover ? T.Faint : T.Edge, c, s.Focus ? 1.5 : 1); return;
            case Part.Thumb: Fill(dc, r, T.Dark ? Color.FromArgb((byte)(s.Hover || s.Down ? 0x88 : 0x55), 255, 255, 255) : Color.FromArgb((byte)(s.Hover || s.Down ? 0x77 : 0x44), 0, 0, 0), radius: 3); break;
            case Part.Knob: var q = new Rect(r.X + (r.Width - 16) / 2, r.Y + (r.Height - 16) / 2, 16, 16); Fill(dc, new Rect(q.X - 1, q.Y - 0.5, 18, 18), Color.FromArgb((byte)(T.Dark ? 60 : 105), 0, 0, 0), radius: 99); Fill(dc, q, s.Off ? T.Faint : Colors.White, radius: 99); break;
            case Part.Menu or Part.Tip or Part.Dialog: Fill(dc, r, T.Surface, T.WindowEdge, c); break;
            case Part.Panel: Fill(dc, r, T.Bg, T.WindowEdge, c); break;
            case Part.Toast: Fill(dc, r, C(T.Dark ? 0x22272Eu : 0x1D1D1F), T.Dark ? T.WindowEdge : null, c); break;
            case Part.Side: Fill(dc, r, T.Sidebar); Fill(dc, new Rect(r.Right - 1, r.Y, 1, r.Height), T.Line); break;
            case Part.Tag: Fill(dc, r, T.Hover, radius: c); break;
            case Part.CaptionClose when !s.Hover && !s.Down: break;
            default: base.Paint(dc, part, r, s); return;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var inside = part is Part.Nav or Part.NavChild or Part.Row or Part.MenuItem or Part.Choice or Part.Line or Part.Act or Part.Caption or Part.CaptionClose; var o = inside ? -1.0 : 3; var c = part == Part.Nav && r.Height > 40 && r.Width < 200 ? 14 : Corner(part);
        Fill(dc, new Rect(r.X - o, r.Y - o, Math.Max(0, r.Width + 2 * o), Math.Max(0, r.Height + 2 * o)), null, T.Dark ? C(0x78CDD0) : T.Accent, Math.Min(c, r.Height / 2) + Math.Max(0, o), 2);
    }
    public override Brush InkOf(Part part, State s) => part switch
    {
        _ when s.Off => B(T.Faint, part is Part.Icon ? 0.45 : 0.8), Part.Main => B(ButtonText), Part.Other or Part.Chip => s.On ? B(T.SelectionInk) : AccentInk_, Part.Link => AccentInk_, Part.Icon => s.On ? B(T.SelectionInk) : s.Hover ? Ink : Dim,
        Part.Choice => s.On ? B(ChoiceFill is { } f ? Tokens.On(f) : T.SelectionInk) : s.Hover ? Ink : Dim, Part.Nav or Part.NavChild => s.On ? B(T.SelectionInk) : Ink, Part.MenuItem => s.Hover || s.On ? B(T.SelectionInk) : Ink, Part.Row => Ink,
        Part.Caption => Dim, Part.CaptionClose => s.Hover || s.Down ? Brushes.White : Dim, _ => base.InkOf(part, s),
    };
    SolidColorBrush AccentInk_ => Say(Accent);
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other => new(14, 0, 14, 1), Part.Choice => new(14, 0, 14, 1), Part.ChoiceFrame => new(3), Part.Chip => new(12, 0, 12, 1), Part.Nav => new(10, 0, 10, 0), Part.NavChild => new(34, 0, 10, 0), Part.Row => new(8, 0, 8, 0), Part.Field or Part.Search => new(10, 0, 10, 0), Part.Popup => new(12, 0, 12, 0),
        Part.Menu => new(5), Part.MenuItem => new(10, 0, 10, 0), Part.MenuLine => new(10, 0, 10, 0), Part.Card => new(16), Part.Need => new(14, 10, 12, 10), Part.Dialog => new(22, 20, 22, 18), Part.Toast => new(16, 0, 10, 0), Part.Tag => new(9, 0, 9, 1), _ => base.PadOf(part),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other => Up(small ? 26 : 30), Part.Link => Up(26), Part.Icon => Up(28), Part.Field or Part.Search or Part.Popup => Up(32), Part.ChoiceFrame => Up(32), Part.Choice => Up(26), Part.Chip => Up(28), Part.Nav => Up(34), Part.NavChild => Up(28), Part.Row => Up(34), Part.Line => Up(44),
        Part.MenuItem => Up(28), Part.MenuLine => 11, Part.Head => Up(28), Part.Tick or Part.Radio => 18, Part.Switch => 22, Part.Badge => Up(16), Part.Tag => Up(20), Part.Toast => Up(44), Part.Knob => 24, _ => double.NaN,
    };
    public override Thickness SignPad => new(12, 0, -3, 0); public override double KnobWidth => 18; public override double BarWidth => 10; public override double ThumbInset => 2; public override double MeterHeight => 8; public override string HintLook => $"FontSize='{(13 * Look.TextScale).ToString("0.##", System.Globalization.CultureInfo.InvariantCulture)}'";

    /// A thick capsule. The mark is a small cut in it, where Triage speaks up.
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        if (m.Slider) { var y = r.Y + (r.Height - 4) / 2; Fill(dc, new Rect(r.X, y, r.Width, 4), T.Track, radius: 2); Fill(dc, new Rect(r.X, y, Math.Max(4, r.Width * Math.Clamp(m.Fraction, 0, 1)), 4), ButtonFill, radius: 2); return; }
        Bar(dc, r, m.Fraction, m.Mark, m.Past ? m.Warn ? T.Warn : T.Busy : m.Live ? ButtonFill : Accent, T.Surface);
    }
    internal void Bar(DrawingContext dc, Rect r, double fraction, double? mark, Color color, Color under)
    {
        Fill(dc, r, T.Track, radius: 99); if (fraction > 0.001) Fill(dc, new Rect(r.X, r.Y, Math.Max(r.Height, r.Width * Math.Clamp(fraction, 0, 1)), r.Height), color, radius: 99);
        if (mark is not double k || k is <= 0.01 or >= 0.99) return; var x = Math.Round(r.X + r.Width * k); dc.DrawRectangle(B(under), null, new Rect(x - 1.5, r.Y, 4, r.Height)); dc.DrawRectangle(Dim, null, new Rect(x, r.Y - 1, 1, r.Height + 2));
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Fill(dc, r, on ? Accent : T.Track, radius: 6);
    static readonly uint[] map = { 0x00B49B, 0x5A82B3, 0xB5B1D8, 0xF3A257, 0xF15A30, 0xFFDD00, 0x62C6BF, 0xB6BFC1, 0xC27544, 0x96D1AA };
    public override Color MapColor(int i, bool folder) => Tokens.Blend(C(map[i % map.Length]), T.Surface, folder ? 0.28 : 0.5);
    public override Color MapInk(int i, bool folder) { var c = MapColor(i, folder); var dark = C(0x061428); return Tokens.Contrast(dark, c) > Tokens.Contrast(Colors.White, c) ? dark : Colors.White; }

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 11 ? 14 : asked <= 13 ? 16 : asked <= 15 ? 17 : asked <= 18 ? 19 : asked;
    /// Files show Windows' own pictures, as they did.
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        if (!Demo.On && Thumbs.Icon(path, size > 32 ? 96 : size > 20 ? 48 : 32) is { } own) return new Image { Source = own, Width = size, Height = size };
        var hue = dir ? Series(path.Length <= 3 ? "pc" : "cpu") : kind switch { "Image" or "Picture" => Series("good"), "Video" or "Movie" => Series("time"), "Audio" or "Sound" => Series("mem"), "PDF document" or "PDF" => T.Warn, "Archive" => Series("net"), "Spreadsheet" => Series("good"), "Program" or "Installer" => Series("pc"), _ => T.Dim };
        var i = base.FileIcon(path, kind, dir, size); if (i is KitIcon k) k.Foreground = Say(hue, true); return i;
    }
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        var hue = new[] { "cpu", "mem", "net", "good", "time", "pc" }.Select(Series).ElementAt(Math.Abs(name.Sum(c => c)) % 6);
        return new Border { Width = size, Height = size, CornerRadius = new CornerRadius(size * 0.24), Background = B(hue), VerticalAlignment = VerticalAlignment.Center, Child = new TextBlock { Text = name.Length > 0 ? name[..1].ToUpperInvariant() : "?", FontFamily = Font, FontSize = size * 0.52, FontWeight = FontWeights.Bold, Foreground = B(Tokens.On(hue)), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center } };
    }

    // MARK: Charts: a line with its color fading out under it

    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) => new SparkTc(values, max, key == "heart" ? Beat(Vitals.Bpm) : Series(key)) { Height = height };
    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels) =>
        new Box(Part.Card, new AreaTc(pts, key == "heart" ? Beat(60) : Series(key), min, max) { Height = height, Labels = labels?.Select((l, i) => (labels.Length < 2 ? 0 : i / (labels.Length - 1.0), l)).ToArray() ?? Array.Empty<(double, string)>() }) { Padding = new Thickness(14) };
    public override FrameworkElement BarChart(IReadOnlyList<(string label, double value)> data, string key, double height) => new BarsTc(data, Series(key)) { Height = height };
}

/// Recent values, edge to edge, in their own color. `Mark`: a faint line where Triage speaks up.
sealed class SparkTc : FrameworkElement
{
    readonly IReadOnlyList<double> values; readonly double max; readonly Color color; public double? Mark;
    public SparkTc(IReadOnlyList<double> values, double max, Color color) { this.values = values; this.max = max; this.color = color; IsHitTestVisible = false; }
    internal static LinearGradientBrush Fade(Color c, double from) { var b = new LinearGradientBrush(TriageClassicSkin.Soft(c, from), TriageClassicSkin.Soft(c, 0), 90); b.Freeze(); return b; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight; if (values.Count < 2 || w <= 0 || h <= 0) return; var top = max > 0 ? max : Math.Max(1, values.Max() * 1.1); double Y(double v) => h - 1 - Math.Clamp(v / top, 0, 1) * (h - 2);
        StreamGeometry Line(bool shut) { var g = new StreamGeometry(); using (var c = g.Open()) { if (shut) c.BeginFigure(new Point(0, h), true, true); for (var i = 0; i < values.Count; i++) { var p = new Point(i * w / (values.Count - 1), Y(values[i])); if (i == 0 && !shut) c.BeginFigure(p, false, false); else c.LineTo(p, !shut, true); } if (shut) c.LineTo(new Point(w, h), false, false); } g.Freeze(); return g; }
        dc.DrawGeometry(Fade(color, 0.30), null, Line(true)); if (Mark is double m) { var y = Math.Round(Y(m * top)) + 0.5; dc.DrawLine(new Pen(Skin.B(Skin.Current.T.Faint, 0.7), 1) { DashStyle = new DashStyle(new double[] { 2, 3 }, 0) }, new Point(0, y), new Point(w, y)); }
        dc.DrawGeometry(null, new Pen(Skin.B(color), 1.6) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, Line(false));
    }
}

/// Values over time with hours under them. Point at it to read a moment, where `Read` says how.
sealed class AreaTc : FrameworkElement
{
    readonly IReadOnlyList<(double t, double v)> pts; readonly Color color; readonly double? min, max; double? at; public (double at, string text)[] Labels = Array.Empty<(double, string)>(); public Func<double, double, string>? Read;
    public AreaTc(IReadOnlyList<(double t, double v)> pts, Color color, double? min = null, double? max = null) { this.pts = pts; this.color = color; this.min = min; this.max = max; MouseMove += (_, e) => { if (Read == null) return; at = e.GetPosition(this).X; InvalidateVisual(); }; MouseLeave += (_, _) => { at = null; InvalidateVisual(); }; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight - (Labels.Length > 0 ? ChartWords.Height : 0); if (pts.Count < 2 || w <= 0 || h <= 4) return; dc.DrawRectangle(Brushes.Transparent, null, new Rect(RenderSize)); double t0 = pts[0].t, t1 = Math.Max(t0 + 1e-9, pts[^1].t), lo = min ?? pts.Min(p => p.v), hi = max ?? pts.Max(p => p.v); if (hi - lo < 1e-6) { hi += 1; lo -= 1; }
        Point P((double t, double v) p) => new((p.t - t0) / (t1 - t0) * w, h - 1 - (Math.Clamp(p.v, lo, hi) - lo) / (hi - lo) * (h - 3)); var step = Math.Max(1, (int)(pts.Count / Math.Max(1, w))); var keep = pts.Where((_, i) => i % step == 0 || i == pts.Count - 1).Select(P).ToList();
        StreamGeometry Line(bool shut) { var g = new StreamGeometry(); using (var c = g.Open()) { if (shut) c.BeginFigure(new Point(keep[0].X, h), true, true); for (var i = 0; i < keep.Count; i++) if (i == 0 && !shut) c.BeginFigure(keep[0], false, false); else c.LineTo(keep[i], !shut, true); if (shut) c.LineTo(new Point(keep[^1].X, h), false, false); } g.Freeze(); return g; }
        dc.DrawGeometry(SparkTc.Fade(color, 0.45), null, Line(true)); dc.DrawGeometry(null, new Pen(Skin.B(color), 1.5) { LineJoin = PenLineJoin.Round }, Line(false)); var edge = -10.0;
        foreach (var (x, text) in Labels) { var from = x * w - (x < 0.04 ? 0 : x > 0.96 ? 1 : 0.5) * text.Length * 6.5; if (from < edge) continue; edge = x * w + ChartWords.Draw(dc, text, x * w, h + 2, x < 0.04 ? 0 : x > 0.96 ? 1 : 0.5) + 6; }
        if (at is not double px || Read == null || px < 0 || px > w) return; var near = pts.MinBy(p => Math.Abs(P(p).X - px)); var q = P(near); var left = q.X > w * 0.55; dc.DrawLine(new Pen(Look.Secondary, 1), new Point(Math.Round(q.X) + 0.5, 0), new Point(Math.Round(q.X) + 0.5, h)); dc.DrawEllipse(Skin.B(color), null, q, 3, 3); ChartWords.Draw(dc, Read(near.t, near.v), q.X + (left ? -7 : 7), -2, left ? 1 : 0, Look.Text, true);
    }
}

/// Upright bars that fade toward the bottom, with a word under each.
sealed class BarsTc : FrameworkElement
{
    readonly IReadOnlyList<(string label, double value)> data; readonly Color color;
    public BarsTc(IReadOnlyList<(string label, double value)> data, Color color) { this.data = data; this.color = color; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight - ChartWords.Height - 1; if (data.Count == 0 || w <= 0 || h <= 4) return; var most = Math.Max(data.Max(d => d.value), 1e-9); var slot = w / data.Count; var wide = Math.Max(3, Math.Min(44, slot * 0.66)); var ink = new LinearGradientBrush(color, TriageClassicSkin.Soft(color, 0.35), 90); ink.Freeze();
        for (var i = 0; i < data.Count; i++) { var tall = Math.Max(data[i].value > 0 ? 3 : 0, h * data[i].value / most); dc.DrawRoundedRectangle(ink, null, new Rect(Math.Round(i * slot + (slot - wide) / 2), h - tall, wide, tall), Math.Min(4, tall / 2), Math.Min(4, tall / 2)); ChartWords.Draw(dc, data[i].label, i * slot + slot / 2, h + 1, 0.5); }
    }
}

/// A ring that fills to a fraction: how long it's been on, how full the drive is.
sealed class RingTc : FrameworkElement
{
    readonly double part, thick, ghost; readonly Color color;
    /// `ghost`: how much of it is drawn faded at the end.
    public RingTc(double part, Color color, double thick = 8, double ghost = 0) { this.part = Math.Clamp(part, 0, 1); this.color = color; this.thick = thick; this.ghost = Math.Clamp(ghost, 0, this.part); IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        var r = Math.Min(ActualWidth, ActualHeight) / 2 - thick / 2; if (r <= 0) return; var c = new Point(ActualWidth / 2, ActualHeight / 2); dc.DrawEllipse(null, new Pen(Skin.B(color, 0.15), thick), c, r, r);
        void Arc(double to, Color ink)
        {
            if (to <= 0) return; if (to >= 0.999) { dc.DrawEllipse(null, new Pen(Skin.B(ink), thick), c, r, r); return; } var a = Math.Max(to, 0.004) * 2 * Math.PI; var g = new StreamGeometry(); using (var x = g.Open()) { x.BeginFigure(new Point(c.X, c.Y - r), false, false); x.ArcTo(new Point(c.X + r * Math.Sin(a), c.Y - r * Math.Cos(a)), new Size(r, r), 0, to > 0.5, SweepDirection.Clockwise, true, false); } g.Freeze(); dc.DrawGeometry(null, new Pen(Skin.B(ink), thick) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, g);
        }
        if (ghost > 0.002) Arc(part, TriageClassicSkin.Soft(color, 0.4)); Arc(part - ghost, color);
    }
}

/// A bar in the reading's own color, with the mark where Triage speaks up.
sealed class BarTc : FrameworkElement
{
    readonly double part; readonly double? mark; readonly Color color; public BarTc(double part, Color color, double? mark = null) { this.part = part; this.color = color; this.mark = mark; Height = 8; SnapsToDevicePixels = true; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc) { if (ActualWidth > 8) TriageClassicSkin.Me.Bar(dc, new Rect(RenderSize), part, mark, color, Skin.Current.T.Surface); }
}

/// The big soft circle in a card's top right corner, cut by the card's round one.
sealed class CircleTc : FrameworkElement
{
    readonly Color color; public CircleTc(Color color) { this.color = color; IsHitTestVisible = false; }
    protected override void OnRender(DrawingContext dc)
    {
        var a = Skin.Current.T.Dark ? 0.17 : 0.10; var b = new RadialGradientBrush(new GradientStopCollection { new(TriageClassicSkin.Soft(color, a), 0), new(TriageClassicSkin.Soft(color, a), 0.95), new(TriageClassicSkin.Soft(color, 0), 1) }); b.Freeze();
        dc.PushClip(new RectangleGeometry(new Rect(1, 1, Math.Max(0, ActualWidth - 2), Math.Max(0, ActualHeight - 2)), 15, 15)); dc.DrawEllipse(b, null, new Point(ActualWidth - 40, 30), 92, 92); dc.Pop();
    }
}

/// Cards of one height in a row, as many across as fit; a last row that isn't full shares the width.
sealed class TilesTc : Panel
{
    readonly double min, gap; public TilesTc(double min, double gap, IEnumerable<UIElement> kids) { this.min = min * TriageClassicSkin.Big; this.gap = gap; foreach (var k in kids) Children.Add(k); }
    /// Each row: where it starts, how many are in it, how tall it is.
    List<(int from, int count, double tall)> rows = new();
    protected override Size MeasureOverride(Size a)
    {
        rows = new(); var n = Children.Count; if (n == 0) return new Size(); var w = double.IsInfinity(a.Width) ? min * 3 : a.Width; var across = Math.Clamp((int)((w + gap) / (min + gap)), 1, n); var sum = 0.0;
        for (var i = 0; i < n; i += across) { var count = Math.Min(across, n - i); var one = Math.Max(0, (w - gap * (count - 1)) / count); var tall = 0.0; for (var k = i; k < i + count; k++) { Children[k].Measure(new Size(one, double.PositiveInfinity)); tall = Math.Max(tall, Children[k].DesiredSize.Height); } rows.Add((i, count, tall)); sum += tall + (i > 0 ? gap : 0); }
        return new Size(w, sum);
    }
    protected override Size ArrangeOverride(Size f) { var y = 0.0; foreach (var (from, count, tall) in rows) { var one = Math.Max(0, (f.Width - gap * (count - 1)) / count); for (var k = 0; k < count; k++) Children[from + k].Arrange(new Rect(k * (one + gap), y, one, tall)); y += tall + gap; } return f; }
}
