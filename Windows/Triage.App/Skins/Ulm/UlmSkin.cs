using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Ulm: Triage as one instrument with a fixed face. The scale and the paper stay at the top, the keys at the bottom, and only the middle
/// changes. Square keys stay down, round keys spring back, and every color has a job: orange is only the needle, yellow only the answer.
[Skin("braun")]
public sealed partial class UlmSkin : Skin
{
    internal static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    internal static double Big => Math.Max(1, Look.TextScale);

    // MARK: Colors

    internal Color Recess => More("recess", C(0xDFDACE)); internal Color Glass => More("glass", C(0x262421)); internal Color GlassEdge => More("glassEdge", C(0x15130F)); internal Color Lit => More("lit", C(0xEFEBE1)); internal Color LitDim => More("litDim", C(0xB3AC9E));
    internal Color KeyDown => More("keyDown", C(0x2E2B27)); internal Color OnDown => T.SelectionInk; internal Color Paper => More("paper", C(0xF7F4EC)); internal Color Pen => More("pen", C(0x23211E)); internal Color Grid1 => More("grid1", C(0xEDE6D9)); internal Color Grid5 => More("grid5", C(0xDCD1BE));
    internal Color Hole => More("hole", C(0xD6D0C2)); internal Color HoleLine => More("holeLine", C(0xA29A8A)); internal Color HoleFull => More("holeFull", C(0x23211E)); internal Color Needle => More("needle", C(0xF0641E));
    Color KeyTop => More("keyTop", C(0xF6F3EB)); Color KeyBottom => More("keyBottom", C(0xE9E4D9)); Color KeyThick => More("keyThick", C(0xA79F8F)); Color Ring => T.Dark ? C(0x0E0D0B) : C(0xB4AC9C);

    protected override void Prepare()
    {
        // yellow and orange have one job each, so what pages color with the accent is ink here
        T.Accent = T.Ink; T.AccentInk = T.SelectionInk; T.Good = T.Busy = T.Ink; T.Faint = T.Dim; T.Hover = Tokens.Blend(T.Bg, Recess, T.Dark ? 1 : 0.6); T.Track = Hole; T.LineUp = T.Line; T.TrackUp = T.Track; T.Shade = Colors.Transparent;
        if (T.Dark) { T.Field = T.Surface; T.Warn = C(0xE8796C); T.WarnInk = C(0x23211E); } else T.WarnInk = C(0xFFFFFF);
    }
    public override bool TakesColors => false;
    public override WindowShape Shape => new();
    public override Color Series(string key) => T.Ink;
    public override Brush Shade => Brushes.Transparent;
    public override bool WholeRows => true;

    // MARK: Letters

    static readonly Lazy<FontFamily> heros = new(() => Kit.Font("TeX Gyre Heros", "Arial"));
    public override FontFamily Font => heros.Value; public override FontFamily TitleFont => heros.Value; public override FontFamily NumberFont => heros.Value;
    public override double Size(double asked) => asked switch { < 13 => 12, < 14 => 13, < 16 => 14, < 18 => 13, < 23 => 17, <= 30 => 24, _ => 32 };
    /// Two weights, no others. Titles and big numbers are the plain one.
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Normal;
    public override double Leading(double size) => size switch { <= 13 => 16, <= 14 => 20, <= 17 => 24, <= 24 => 28, _ => 40 };
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Ideal;
    public override double PanelTitle => 14;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var t = base.Text(text, asked, weight, color, mono, wrap); if (asked >= 19) t.FontWeight = FontWeights.Normal; if (asked is 13 or 14 && wrap) t.LineHeight = 20 * Look.TextScale; Even(t); return t;
    }
    static void Even(TextBlock t) => System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular);
    /// Words at a size of the design's own.
    internal TextBlock Say(string text, double size = 13, bool bold = false, Color? c = null, bool wrap = false, double line = 0)
    {
        var t = new TextBlock { Text = text, FontFamily = Font, FontSize = size * Look.TextScale, FontWeight = bold ? FontWeights.Bold : FontWeights.Normal, Foreground = B(c ?? T.Ink), TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        t.LineHeight = (line > 0 ? line : Leading(size)) * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; Even(t); return t;
    }
    internal TextBlock Dim(string text, double size = 13, bool wrap = false) => Say(text, size, c: T.Dim, wrap: wrap);
    /// Readings and the names of groups are lowercase; names of things keep their capitals.
    internal static string Low(string s) => s.Length < 2 || char.IsUpper(s[1]) || s[1] == ' ' || names.Any(n => s.StartsWith(n, StringComparison.Ordinal)) ? s : char.ToLowerInvariant(s[0]) + s[1..];
    static readonly string[] names = { "Wi-Fi", "Windows", "Triage", "Bluetooth", "Claude", "ChatGPT", "Codex", "Android", "Google", "Microsoft", "Recycle Bin", "Discord", "Steam" };

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 11 ? 14 : asked <= 18 ? 16 : asked <= 24 ? 20 : asked;
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new Border { Width = size, Height = size, BorderBrush = B(T.Edge), BorderThickness = new Thickness(1), VerticalAlignment = VerticalAlignment.Center, Child = Say(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", size * 0.5 / Look.TextScale, true, line: size * 0.6 / Look.TextScale).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center) };
    }
    /// The monitor seen square on, in one color.
    internal FrameworkElement Mark(double size) => new Sketch(size, 24, 24, new Sketch.Stroke("M4.5 2.5H19.5A2.5 2.5 0 0 1 22 5V16.5A2.5 2.5 0 0 1 19.5 19H16V21.5H8V19H4.5A2.5 2.5 0 0 1 2 16.5V5A2.5 2.5 0 0 1 4.5 2.5Z", 0, T.Ink), new Sketch.Stroke("M6 5H18A1.5 1.5 0 0 1 19.5 6.5V15A1.5 1.5 0 0 1 18 16.5H6A1.5 1.5 0 0 1 4.5 15V6.5A1.5 1.5 0 0 1 6 5Z", 0, T.Bg), new Sketch.Stroke("M4.8 11.5H8.5L9.7 10.3L10.7 11.5L11.4 12.5L12.6 6.7L13.8 13.7L14.6 11.5H19.2", 1.3, T.Ink));

    // MARK: Keys

    internal static StreamGeometry Shape4(Rect r, double l, double q)
    {
        var g = new StreamGeometry(); using (var o = g.Open()) { void A(double x, double y, double z) { if (z > 0) o.ArcTo(new Point(x, y), new Size(z, z), 0, false, SweepDirection.Clockwise, true, false); } o.BeginFigure(new Point(r.X + l, r.Y), true, true); o.LineTo(new Point(r.Right - q, r.Y), true, false); A(r.Right, r.Y + q, q); o.LineTo(new Point(r.Right, r.Bottom - q), true, false); A(r.Right - q, r.Bottom, q); o.LineTo(new Point(r.X + l, r.Bottom), true, false); A(r.X, r.Bottom - l, l); o.LineTo(new Point(r.X, r.Y + l), true, false); A(r.X + l, r.Y, l); }
        g.Freeze(); return g;
    }
    static readonly Dictionary<(Color, Color), Brush> falls = new();
    internal static Brush Fall(Color a, Color b) { if (!falls.TryGetValue((a, b), out var x)) { x = new LinearGradientBrush(a, b, 90); x.Freeze(); falls[(a, b)] = x; } return x; }
    /// A square key: `l` and `q` round its left and right corners, for the ends of a bank.
    internal void Slab(DrawingContext dc, Rect r, double l, double q, State s, double thick = 2)
    {
        var line = new Rect(r.X + 0.5, r.Y + 0.5, Math.Max(0, r.Width - 1), Math.Max(0, r.Height - 1));
        if (s.Off && !s.On) dc.DrawGeometry(B(Recess), P(T.Line), Shape4(line, l, q));
        else if (s.On || s.Partial)
        {
            var k = T.Dark ? C(0x857E6F) : GlassEdge; dc.DrawGeometry(B(KeyDown), P(k), Shape4(line, l, q)); if (!T.Dark && r.Height > 8) dc.DrawRectangle(Fall(Color.FromArgb(220, 0x0E, 0x0D, 0x0B), Color.FromArgb(0, 0x0E, 0x0D, 0x0B)), null, new Rect(r.X + 1, r.Y + 1, Math.Max(0, r.Width - 2), Math.Min(6, r.Height / 4)));
        }
        else
        {
            if (!s.Down) dc.DrawGeometry(B(KeyThick), null, Shape4(new Rect(r.X, r.Y + thick, r.Width, r.Height), l, q));
            dc.DrawGeometry(s.Down ? B(KeyBottom) : Fall(KeyTop, KeyBottom), P(T.Edge), Shape4(line, l, q)); if (!s.Down) dc.DrawRectangle(B(Colors.White, T.Dark ? 0.08 : 1), null, new Rect(r.X + 1 + l / 2, r.Y + 1, Math.Max(0, r.Width - 2 - l / 2 - q / 2), 1)); if (s.Hover && !s.Down) dc.DrawGeometry(B(Colors.White, T.Dark ? 0.08 : 0.45), null, Shape4(line, l, q));
        }
        if (s.Focus) dc.DrawRoundedRectangle(null, P(T.Ink, 2), new Rect(r.X - 3, r.Y - 3, r.Width + 6, r.Height + 6), 5, 5);
    }

    // MARK: Painting

    public override double Corner(Part p) => p switch { Part.Radio or Part.Badge => 99, Part.Tick or Part.Menu or Part.Tip or Part.Toast => 2, Part.Panel or Part.Dialog => 8, Part.Row or Part.Line or Part.Nav or Part.NavChild or Part.MenuItem or Part.Thumb => 0, _ => 3 };
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Row or Part.Line or Part.MenuItem or Part.Nav or Part.NavChild or Part.Choice ? -1.0 : 3; dc.DrawRoundedRectangle(null, P(part is Part.Row or Part.Nav or Part.NavChild ? T.Edge : T.Ink, 2), new Rect(r.X - o, r.Y - o, Math.Max(0, r.Width + 2 * o), Math.Max(0, r.Height + 2 * o)), o > 0 ? 5 : 0, o > 0 ? 5 : 0);
    }
    static Color Soft(Color c, double a) => Color.FromArgb((byte)(255 * a), c.R, c.G, c.B);
    internal double SlotAt => Word("off", true).Width + 8;
    FormattedText Word(string s, bool bold, Color? c = null) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Font, FontStyles.Normal, bold ? FontWeights.Bold : FontWeights.Normal, FontStretches.Normal), 13 * Look.TextScale, B(c ?? T.Ink), 1.25);
    internal double SwitchWide => Math.Ceiling(SlotAt + 44 + 8 + Word("on", true).Width);
    void Slide(DrawingContext dc, Rect r, State s)
    {
        // "off", the slot with its ribbed thumb, "on": the true one is bold
        var off = Word("off", !s.On, s.On || s.Off ? T.Dim : T.Ink); var on = Word("on", s.On, !s.On || s.Off ? T.Dim : T.Ink); var x = r.X + SlotAt; var y = r.Y + Math.Round((r.Height - 20) / 2); dc.DrawText(off, new Point(x - 8 - off.Width, r.Y + (r.Height - off.Height) / 2)); dc.DrawText(on, new Point(x + 52, r.Y + (r.Height - on.Height) / 2));
        var slot = new Rect(x, y, 44, 20); Fill(dc, slot, s.Off ? Recess : C(0x3A3732), s.Off ? T.Line : GlassEdge, 2); if (!s.Off) dc.DrawRectangle(Fall(Color.FromArgb(200, 0x0E, 0x0D, 0x0B), Color.FromArgb(0, 0x0E, 0x0D, 0x0B)), null, new Rect(x + 1, y + 1, 42, 4)); var t = x + (s.On ? 22 : 2); if (s.Off) { Fill(dc, new Rect(t, y + 2, 20, 16), T.Line, radius: 1); return; }
        Fill(dc, new Rect(t, y + 2, 20, 16), s.Hover ? Colors.White : C(0xF6F3EB), radius: 1); for (var i = 1; i < 5; i++) dc.DrawRectangle(B(C(0xC6BFB0)), null, new Rect(t + i * 4 - 1, y + 2, 1, 16)); if (s.Focus) dc.DrawRoundedRectangle(null, P(T.Ink, 2), new Rect(x - 3, y - 3, 50, 26), 4, 4);
    }
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var c = Corner(part);
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip or Part.Choice: Slab(dc, r, 3, 3, s, 1); return;
            case Part.Icon: if (s.Hover || s.On) Fill(dc, r, Recess, radius: c); break;
            case Part.Tick: Slab(dc, r, 2, 2, s with { Focus = false }, 1); if (s.On || s.Partial) Check(dc, r, s.Partial, OnDown); break;
            case Part.Radio: dc.DrawEllipse(B(s.On ? HoleFull : s.Hover ? Recess : Hole), P(s.On ? HoleFull : HoleLine), new Point(r.X + r.Width / 2, r.Y + r.Height / 2), r.Width / 2 - 1, r.Height / 2 - 1); break;
            case Part.Switch: Slide(dc, r, s); return;
            case Part.ChoiceFrame or Part.Act or Part.Link: return;
            case Part.Nav or Part.NavChild or Part.MenuItem or Part.Row: if (s.On || part == Part.MenuItem && s.Hover) dc.DrawRectangle(B(KeyDown), null, r); else if (s.Hover) dc.DrawRectangle(B(T.Hover), null, r); if (part == Part.Row && !s.On) dc.DrawRectangle(B(T.Line), null, new Rect(r.X, r.Bottom - 1, r.Width, 1)); break;
            case Part.Line or Part.Tile: if (s.Hover || s.Down) dc.DrawRectangle(B(T.Hover), null, r); break;
            case Part.Field: Fill(dc, r, T.Field, s.Focus ? T.Ink : T.Edge, 3, s.Focus ? 2 : 1); if (!T.Dark) dc.DrawRectangle(Fall(Color.FromArgb(30, 35, 33, 30), Color.FromArgb(0, 35, 33, 30)), null, new Rect(r.X + 2, r.Y + 1, Math.Max(0, r.Width - 4), 3)); return;
            case Part.Thumb: dc.DrawRectangle(B(s.Hover || s.Down ? T.Dim : T.Edge), null, r); break;
            case Part.Knob: var k = new Rect(r.X, r.Y + (r.Height - 20) / 2, r.Width, 20); Slab(dc, k, 1.5, 1.5, s with { On = false, Focus = false }, 1); dc.DrawRectangle(B(T.Ink), null, new Rect(k.X + k.Width / 2 - 0.75, k.Y + 4, 1.5, 12)); break;
            case Part.Page or Part.Window or Part.Side: dc.DrawRectangle(B(T.Bg), null, r); break;
            case Part.Card or Part.Need: dc.DrawRectangle(B(T.Ink), null, new Rect(r.X, r.Y, r.Width, 1)); break;
            case Part.Well: Fill(dc, r, Recess, T.Line, 0); break;
            case Part.Code: Fill(dc, r, T.Surface, T.Edge, c); break;
            case Part.Menu or Part.Tip or Part.Toast: Fill(dc, r, T.Surface, T.Edge, c); break;
            case Part.Dialog or Part.Panel: Fill(dc, r, T.Bg, T.WindowEdge, c); break;
            case Part.Tag: Fill(dc, r, null, T.Edge, 2); break;
            case Part.Badge: Fill(dc, new Rect(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4), T.Bg, radius: 99); Fill(dc, r, T.Ink, radius: 99); break;
            case Part.Caption or Part.CaptionClose: break;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    protected override void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var p = new Pen(B(ink), 1.5) { LineJoin = PenLineJoin.Miter }; p.Freeze(); Point At(double x, double y) => new(r.X + r.Width * x, r.Y + r.Height * y); if (partial) { dc.DrawLine(p, At(0.26, 0.52), At(0.74, 0.52)); return; }
        var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(At(0.26, 0.53), false, false); o.LineTo(At(0.43, 0.70), true, true); o.LineTo(At(0.76, 0.34), true, true); } g.Freeze(); dc.DrawGeometry(null, p, g);
    }
    public override Brush InkOf(Part p, State s) => p switch
    {
        Part.Badge => B(T.Bg), _ when s.Off => B(T.Dim), Part.Main or Part.Other or Part.Chip or Part.Choice or Part.Nav or Part.NavChild => B(s.On ? OnDown : T.Ink), Part.MenuItem => B(s.Hover || s.On ? OnDown : T.Ink), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), _ => B(T.Ink),
    };
    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other or Part.Choice or Part.Chip => new(12, 0, 12, 0), Part.Link => new(2, 0, 2, 0), Part.ChoiceFrame => new(0), Part.Nav => new(8, 0, 8, 0), Part.NavChild => new(24, 0, 8, 0), Part.Row => new(8, 0, 8, 0), Part.MenuItem => new(12, 0, 12, 0), Part.Menu => new(1), Part.Field => new(11, 0, 11, 0), Part.Need => new(0, 12, 0, 12), Part.Card => new(0, 12, 0, 12), Part.Well => new(12), Part.Tag => new(6, 0, 6, 0), Part.Badge => new(5, 0, 5, 0), Part.Tip => new(10, 5, 10, 5), Part.Dialog => new(24), _ => base.PadOf(p),
    };
    public override double HeightOf(Part p, bool small = false) => p switch
    {
        Part.Main or Part.Other or Part.Choice or Part.ChoiceFrame or Part.Chip or Part.Link => 28 * Big, Part.Field => 28 * Big, Part.Icon => 28, Part.Nav or Part.NavChild or Part.Row or Part.MenuItem => 28 * Big, Part.Line => 40 * Big, Part.Head => 31 * Big, Part.Tick => 20, Part.Radio => 18, Part.Switch => Math.Max(24, 20 * Big), Part.Badge => 18, Part.Tag => 20 * Big, Part.Toast => 32 * Big, Part.Knob => 24, _ => base.HeightOf(p, small),
    };
    public override double KnobWidth => 14; public override double BarWidth => 10; public override double ThumbInset => 0;
    public override Thickness SignPad => new(10, 0, -5, 0);
    static string H(Color c) => $"#{c.A:X2}{c.R:X2}{c.G:X2}{c.B:X2}";
    /// The scroll bar runs in a groove, with square ends.
    public override string MoreStyles => $@"<Style TargetType='ScrollBar'><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Width' Value='10'/><Setter Property='MinWidth' Value='10'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Border Background='{H(Recess)}' BorderBrush='{H(T.Line)}' BorderThickness='1'><Track x:Name='PART_Track' IsDirectionReversed='True' Margin='-1'>
<Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.PageUpCommand' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.PageDownCommand' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton>
<Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box x:Name='b' Part='Thumb'/><ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Hot' Value='True'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Border></ControlTemplate></Setter.Value></Setter>
<Style.Triggers><Trigger Property='Orientation' Value='Horizontal'><Setter Property='Width' Value='Auto'/><Setter Property='MinWidth' Value='0'/><Setter Property='Height' Value='10'/><Setter Property='MinHeight' Value='10'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'><Border Background='{H(Recess)}' BorderBrush='{H(T.Line)}' BorderThickness='1'><Track x:Name='PART_Track' Margin='-1'>
<Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.PageLeftCommand' Opacity='0' Focusable='False'/></Track.DecreaseRepeatButton><Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.PageRightCommand' Opacity='0' Focusable='False'/></Track.IncreaseRepeatButton>
<Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'><t:Box Part='Thumb'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Border></ControlTemplate></Setter.Value></Setter></Trigger></Style.Triggers></Style>";

    // MARK: Holes that count

    internal void OneHole(DrawingContext dc, Point at, double rad, double f)
    {
        dc.DrawEllipse(B(Hole), P(HoleLine, 0.8), at, rad - 0.4, rad - 0.4); if (f <= 0.02) return; if (f >= 0.999) { dc.DrawEllipse(B(HoleFull), null, at, rad, rad); return; }
        dc.PushClip(new RectangleGeometry(new Rect(at.X - rad, at.Y - rad, 2 * rad * f, 2 * rad))); dc.DrawEllipse(B(HoleFull), null, at, rad, rad); dc.Pop();
    }
    /// A grille as a gauge: a filled hole is something used, and a part of one fills from the left. The first and last touch the edges.
    internal sealed class Holes : FrameworkElement
    {
        readonly int cols, rows, count; readonly double value, pitch; readonly bool up;
        /// `wide`: how wide all of it is. `up`: fills from the bottom row.
        public Holes(int cols, int rows, double value, double wide, bool up = false, int count = 0) { this.cols = cols; this.rows = rows; this.value = value; this.up = up; this.count = count > 0 ? count : cols * rows; pitch = wide / (cols - 0.34); Width = wide; Height = (rows - 0.34) * pitch; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Center; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc) { if (Current is not UlmSkin k) return; var rad = pitch * 0.33; for (var i = 0; i < count; i++) { int c = i % cols, r = up ? rows - 1 - i / cols : i / cols; k.OneHole(dc, new Point(rad + c * pitch, rad + r * pitch), rad, value - i); } }
    }
    public override double MeterHeight => 16;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        if (m.Live) { Fill(dc, new Rect(r.X, r.Y + r.Height / 2 - 2, r.Width, 4), T.Dark ? HoleLine : T.Ink, radius: 2); return; }
        // twenty holes, five percent each; ten when there's little room
        var n = r.Width < 150 ? 10 : 20; var pitch = Math.Min(r.Width / (n - 0.34), 17); if (pitch < 17) { } else if (r.Width > 17 * 39.66) { n = 40; pitch = Math.Min(r.Width / 39.66, 17); } var rad = Math.Min(pitch * 0.33, 5.2); var y = r.Y + 6; var wide = pitch * (n - 0.34);
        for (var i = 0; i < n; i++) OneHole(dc, new Point(r.X + pitch * 0.33 + i * pitch, y), rad, Math.Clamp(m.Fraction, 0, 1) * n - i); if (m.Mark is double k) dc.DrawRectangle(B(T.Dim), null, new Rect(Math.Round(r.X + wide * Math.Clamp(k, 0, 1)) - 0.5, r.Y + 12, 1, 4));
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Fill(dc, r, on ? HoleFull : Hole, on ? null : HoleLine, 0);
    public override ChartPen Chart(string key) => new(T.Ink, 1.5, Rounded: false);
    public override Color MapColor(int i, bool folder) => T.Dark ? Tokens.Blend(Recess, T.Edge, 0.12 * (i % 3)) : (i % 3) switch { 0 => C(0xDFDACE), 1 => C(0xD6D0C2), _ => C(0xC6BFB0) };

    // MARK: The pen. The paper under it is drawn by the page

    public override PulseStyle Pulse(PulseSize size) => new()
    {
        Width = size switch { PulseSize.Heart => 1.75, PulseSize.Big => 1.5, _ => 1.4 }, Speed = size switch { PulseSize.Heart => 200, PulseSize.Big => 100, PulseSize.Panel => 75, _ => 75 }, Gap = size == PulseSize.Heart ? 16 : 10, Old = 0.42, Flat = true, Fade = 0, Dot = 1.67, Base = 0.68, Top = size switch { PulseSize.Heart => 0.14, PulseSize.Big => 0.16, _ => 0.12 }, Color = _ => Pen, Over = Paper,
    };
}
