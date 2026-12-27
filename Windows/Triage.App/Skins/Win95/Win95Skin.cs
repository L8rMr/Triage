using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// The sixteen colors, and the pictures drawn from dots.
static class W95
{
    static Brush C(byte r, byte g, byte b) => Skin.B(Color.FromRgb(r, g, b));
    public static readonly Brush Face = C(0xC0, 0xC0, 0xC0), Hi = C(255, 255, 255), Light = C(0xDF, 0xDF, 0xDF), Shadow = C(0x80, 0x80, 0x80), Dark = C(0, 0, 0), Navy = C(0, 0, 0x80), Tip = C(255, 255, 0xE1), Lime = C(0, 255, 0),
        Blue = C(0, 0, 255), Pink = C(255, 0, 255), Purple = C(0x80, 0, 0x80), Green = C(0, 0x80, 0), DeepGreen = C(0, 0x40, 0), Teal = C(0, 0x80, 0x80), Maroon = C(0x80, 0, 0), Yellow = C(255, 255, 0);
    public static readonly Color Gray = Color.FromRgb(0xC0, 0xC0, 0xC0), Mid = Color.FromRgb(0x80, 0x80, 0x80), FocusOnNavy = Color.FromRgb(255, 255, 0x7F);
    public static readonly string[] Down = { "#######", ".#####.", "..###..", "...#..." }, Up = { "...#...", "..###..", ".#####.", "#######" }, Right = { "#...", "##..", "###.", "####", "###.", "##..", "#..." }, Left = { "...#", "..##", ".###", "####", ".###", "..##", "...#" },
        Tick = { "......#", ".....##", "#...###", "##.###.", "#####..", ".###...", "..#...." },
        Min = { "######", "######" }, Max = { "#########", "#########", "#.......#", "#.......#", "#.......#", "#.......#", "#.......#", "#.......#", "#########" },
        Restore = { "..######", "..######", "..#....#", "######.#", "######.#", "#....###", "#....#..", "#....#..", "######.." },
        X = { "##....##", ".##..##.", "..####..", "...##...", "..####..", ".##..##.", "##....##" }, Q = { ".####.", "##..##", "....##", "...##.", "..##..", "......", "..##.." };
}

enum Bevel { Window, Button, Pressed, Field, Status, Default, Latched }

/// Triage as one well-made Windows program of August 1995: a tree that holds every page, gray dialogs, and charts in sunken wells.
[Skin("win95")]
public sealed partial class Win95Skin : Skin
{
    double k, one, glyph, grow; double K { get { if (k == 0) { k = Px.Scale; one = Px.Dot(k); glyph = Math.Max(1, Math.Round(k)) / k; } return k; } }
    /// Dots of a small drawn picture are bigger than lines between two whole scales, so a tick still fills its box at 150%.
    internal double Glyph { get { _ = K; return glyph; } }
    internal double One { get { _ = K; return one; } }
    internal double At => K;
    /// How much taller than at the normal size a line of text is: every control grows by that.
    internal double Grow => grow;

    // MARK: Type. Each size is a drawn strike, always used at exactly its own number of pixels.

    internal readonly record struct Strike(string Family, double Size, double Line);
    readonly Dictionary<(double, bool), Strike> strikes = new();
    static readonly (int px, int line)[] dialog = { (11, 13), (13, 16), (16, 20), (19, 24), (24, 29) }, fixedOnes = { (13, 16), (16, 22) };
    internal Strike Of(double size, bool mono = false)
    {
        if (strikes.TryGetValue((size, mono), out var s)) return s;
        double want = size * Look.TextScale * K, dots = Math.Max(1, Math.Floor(K + 0.01)); var all = mono ? fixedOnes : dialog;
        if (want / dots > all[^1].px * 1.2) dots++;
        var best = all[0]; foreach (var a in all) if (a.px * dots <= want * 1.055) best = a;
        return strikes[(size, mono)] = new($"Triage {(mono ? "Fixed" : "Dialog")} {best.px}", best.px * dots / K, best.line * dots / K);
    }
    static readonly Dictionary<string, FontFamily> families = new();
    static FontFamily Family(string n) => families.TryGetValue(n, out var f) ? f : families[n] = Kit.Font(n);
    internal const double Small = 11, Large = 19;

    public override FontFamily Font => Family(Of(Small).Family);
    public override FontFamily TitleFont => Family(Of(Large).Family);
    public override FontFamily NumberFont => TitleFont;
    public override FontFamily Mono => Family(Of(13, true).Family);
    public override double Size(double asked) => Of(asked >= 20 ? Large : Small).Size / Look.TextScale;
    public override double ChartWord => Of(Small).Size / Look.TextScale;
    public override FontWeight Weight(FontWeight asked) => FontWeights.Normal;
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Display;
    public override bool Smooth => false;
    public override bool Animates => false;

    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var s = Of(asked >= 20 && !mono ? Large : mono ? 13 : Small, mono);
        return new TextBlock
        {
            Text = text, FontFamily = Family(s.Family), FontSize = s.Size, FontWeight = asked >= 15 && weight >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Normal, Foreground = color ?? W95.Dark, LineHeight = s.Line, LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
            TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, HorizontalAlignment = HorizontalAlignment.Left,
        };
    }
    internal TextBlock T0(string s, bool bold = false, bool wrap = false) => Text(s, bold ? 15 : 13, bold ? FontWeights.Bold : FontWeights.Normal, null, false, wrap);
    /// Words with some of them in bold: "**78 bpm** Calm".
    internal TextBlock Rich(string marked, bool wrap = false)
    {
        var t = T0("", wrap: wrap); t.Inlines.Clear(); var bold = false;
        foreach (var part in marked.Split("**")) { if (part.Length > 0) t.Inlines.Add(new System.Windows.Documents.Run(part) { FontWeight = bold ? FontWeights.Bold : FontWeights.Normal }); bold = !bold; }
        return t;
    }

    protected override void Prepare()
    {
        var body = Of(Small); grow = Math.Max(0, Math.Round((body.Line - 13) * K) / K);
        T.Body = T.Small = T.Title = T.H2 = body.Size / Look.TextScale; T.H1 = T.Number = Of(Large).Size / Look.TextScale;
        T.Faint = T.Edge = T.Line = T.LineUp = W95.Mid; T.Track = T.TrackUp = T.Hover = W95.Gray; T.WindowEdge = Colors.Black; T.Radius = 0; T.Pad = 12;
        T.Good = T.Busy = T.Warn = Colors.Black; T.WarnInk = Colors.White;      // words are black here; only the trace is green
        T.Side = 224;
    }

    public override bool TakesColors => false;      // sixteen colors, and these are the ones
    public override bool FolderNav => true;
    public override WindowShape Shape => new(Round: false, Shadow: false);
    public override double Corner(Part p) => 0;
    public override Color Beat(double bpm) => Colors.Lime;
    public override Color Series(string key) => key == "heart" ? Color.FromRgb(0, 0x80, 0) : Colors.Blue;

    public override PulseStyle Pulse(PulseSize size)
    {
        var (speed, width, gap) = size switch { PulseSize.Big => (104.0, 1.5, 12.0), PulseSize.Heart => (156, 1.75, 14), PulseSize.Panel => (104, 1.5, 12), _ => (60, 1.25, 7) };
        return new PulseStyle { Speed = speed, Width = width, Gap = gap, Old = 1, Fade = 0, Dot = 0, Glow = 0, Pixel = 0, Base = 0.74, Top = size == PulseSize.Tiny ? 0.08 : 0.12, Color = _ => Colors.Lime };
    }

    // MARK: Painting

    /// Draws a border and what it holds, and gives back the inside.
    internal Rect Edge(DrawingContext dc, Rect r, Bevel b, Brush? fill = null)
    {
        var p = new Px(dc, K); r = p.S(r); p.Fill(fill ?? W95.Face, r);
        switch (b)
        {
            case Bevel.Window: r = p.Ring(r, W95.Light, W95.Dark); return p.Ring(r, W95.Hi, W95.Shadow);
            case Bevel.Button: r = p.Ring(r, W95.Hi, W95.Dark); return p.Ring(r, W95.Light, W95.Shadow);
            case Bevel.Default: r = p.Ring(r, W95.Dark, W95.Dark); r = p.Ring(r, W95.Hi, W95.Dark); return p.Ring(r, W95.Light, W95.Shadow);
            case Bevel.Pressed or Bevel.Latched: r = p.Ring(r, W95.Dark, W95.Hi); return p.Ring(r, W95.Shadow, W95.Light);
            case Bevel.Field: r = p.Ring(r, W95.Shadow, W95.Hi); return p.Ring(r, W95.Dark, W95.Light);
            default: return p.Ring(r, W95.Shadow, W95.Hi);
        }
    }
    internal Brush Dither => Px.Check(Colors.White, W95.Gray, K);

    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var p = new Px(dc, K);
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip or Part.Icon or Part.Caption or Part.CaptionClose:
                if (part is Part.Icon or Part.Chip && s.On && !s.Down) { Edge(dc, r, Bevel.Latched, Dither); break; }
                if (part == Part.Main && s.Down) { r = p.S(r); r = p.Ring(r, W95.Dark, W95.Dark); Edge(dc, r, Bevel.Pressed); }
                else Edge(dc, r, s.Down || s.On ? Bevel.Pressed : part == Part.Main && !s.Off ? Bevel.Default : Bevel.Button);
                if (s.Focus) { var f = p.S(new Rect(r.X + 4, r.Y + 4, Math.Max(0, r.Width - 8), Math.Max(0, r.Height - 8))); p.Dotted(f, Px.Check(Colors.Black, Colors.Transparent, K)); }
                break;
            case Part.Tick:
                var b = Edge(dc, r, Bevel.Field, s.Off ? W95.Face : s.Partial ? Dither : W95.Hi);
                if (s.On || s.Partial) Dots(dc, W95.Tick, s.Off || s.Partial ? W95.Shadow : W95.Dark, b);
                if (s.Focus) p.Dotted(p.S(new Rect(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4)), Px.Check(Colors.Black, Colors.Transparent, K));
                break;
            case Part.Radio: Radio(dc, r, s); break;
            case Part.Choice: Tab(dc, r, s); break;
            case Part.ChoiceFrame or Part.NavChild or Part.Act or Part.Head: break;
            case Part.Nav: if (s.On) p.Fill(W95.Navy, p.S(r)); break;
            case Part.Link: if (s.Focus) p.Dotted(p.S(r), Px.Check(Colors.Black, Colors.Transparent, K)); break;
            case Part.MenuItem: if (s.Hover || s.On) p.Fill(W95.Navy, p.S(r)); break;
            case Part.Row or Part.Line or Part.Tile: if (s.Focus) p.Dotted(p.S(r), Px.Check(Colors.Black, Colors.Transparent, K)); break;
            case Part.Field: Edge(dc, r, Bevel.Field, s.Off ? W95.Face : W95.Hi); break;
            case Part.Well: Edge(dc, r, Bevel.Field, W95.Hi); break;
            case Part.Code: Edge(dc, r, Bevel.Field, W95.Hi); break;
            case Part.Thumb: Edge(dc, r, Bevel.Window); break;
            case Part.Knob: Knob(dc, r); break;
            case Part.Page or Part.Window: p.Fill(W95.Face, r); break;
            case Part.Side: Edge(dc, r, Bevel.Field, W95.Hi); break;
            case Part.Card or Part.Need: Etched(dc, r); break;
            case Part.Menu or Part.Dialog or Part.Panel: Edge(dc, r, Bevel.Window); break;
            case Part.Tip or Part.Toast: r = p.S(r); p.Fill(W95.Dark, r); p.Fill(W95.Tip, r.X + One, r.Y + One, r.Width - 2 * One, r.Height - 2 * One); break;
        }
    }

    internal void Dots(DrawingContext dc, string[] rows, Brush b, Rect r, double dx = 0, double dy = 0)
    {
        var g = Glyph; double S(double v) => Math.Floor(v * K + 0.01) / K; double x = S(r.X + (r.Width - rows[0].Length * g) / 2) + dx, y = S(r.Y + (r.Height - rows.Length * g) / 2) + dy;
        for (var j = 0; j < rows.Length; j++)
            for (var i = 0; i < rows[j].Length; i++)
            {
                if (rows[j][i] != '#') continue;
                var from = i; while (i + 1 < rows[j].Length && rows[j][i + 1] == '#') i++;
                dc.DrawRectangle(b, null, new Rect(x + from * g, y + j * g, (i - from + 1) * g, g));
            }
    }

    /// A gray line with a white one beside it: the edge of a group.
    internal void Etched(DrawingContext dc, Rect r)
    {
        var p = new Px(dc, K); r = p.S(r); if (r.Width < 4 || r.Height < 4) return;
        void Box(Brush b, double at) { var x = new Rect(r.X + at, r.Y + at, r.Width - One, r.Height - One); p.Fill(b, x.X, x.Y, x.Width, One); p.Fill(b, x.X, x.Bottom - One, x.Width, One); p.Fill(b, x.X, x.Y, One, x.Height); p.Fill(b, x.Right - One, x.Y, One, x.Height); }
        Box(W95.Hi, One); Box(W95.Shadow, 0);
    }

    static readonly string[][] radio =
    {
        new[] { "............", "............", "....####....", "..########..", "..########..", "..########..", "..########..", "..########..", "..########..", "...######...", "............", "............" },
        new[] { "....####....", "..##....##..", ".#..........", ".#..........", "#...........", "#...........", "#...........", "#...........", ".#..........", ".#..........", "............", "............" },
        new[] { "............", "....####....", "..##....##..", "..#.........", ".#..........", ".#..........", ".#..........", ".#..........", "..#.........", "............", "............", "............" },
        new[] { "............", "............", "..........#.", "..........#.", "...........#", "...........#", "...........#", "...........#", "..........#.", "..........#.", "..##....##..", "....####...." },
        new[] { "............", "............", "............", ".........#..", "..........#.", "..........#.", "..........#.", "..........#.", ".........#..", "..##....##..", "....####....", "............" },
        new[] { "............", "............", "............", "............", ".....##.....", "....####....", "....####....", ".....##.....", "............", "............", "............", "............" },
    };
    void Radio(DrawingContext dc, Rect r, State s)
    {
        Brush well = s.Off ? W95.Face : W95.Hi, dot = s.Off ? W95.Shadow : W95.Dark;
        if (Math.Abs(K - Math.Round(K)) < 0.01)
        {
            var use = new[] { well, W95.Shadow, W95.Dark, W95.Hi, W95.Light, dot };
            for (var i = 0; i < radio.Length; i++) if (i < 5 || s.On) Dots(dc, radio[i], use[i], r);
        }
        else
        {
            // between two whole scales: the same rings, drawn round
            Pen Ring(Color a, Color b) { var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 1) }; g.GradientStops.Add(new GradientStop(a, 0.5)); g.GradientStops.Add(new GradientStop(b, 0.5)); g.Freeze(); var q = new Pen(g, One); q.Freeze(); return q; }
            var c = new Point(r.X + r.Width / 2, r.Y + r.Height / 2); var rad = r.Width / 2 - One / 2;
            dc.DrawEllipse(well, Ring(W95.Mid, Colors.White), c, rad, rad); dc.DrawEllipse(null, Ring(Colors.Black, Color.FromRgb(0xDF, 0xDF, 0xDF)), c, rad - One, rad - One);
            if (s.On) dc.DrawEllipse(dot, null, c, r.Width / 6, r.Width / 6);
        }
        if (s.Focus) new Px(dc, K).Dotted(new Px(dc, K).S(new Rect(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4)), Px.Check(Colors.Black, Colors.Transparent, K));
    }

    void Tab(DrawingContext dc, Rect r, State s)
    {
        var p = new Px(dc, K); r = p.S(r); var o = One; double x = r.X, y = r.Y, w = r.Width, h = r.Height;
        p.Fill(W95.Face, x + o, y + 2 * o, w - 2 * o, h - 2 * o); p.Fill(W95.Face, x + 2 * o, y + o, w - 4 * o, o);
        p.Fill(W95.Hi, x, y + 2 * o, o, h - 2 * o); p.Fill(W95.Hi, x + o, y + o, o, o); p.Fill(W95.Hi, x + 2 * o, y, w - 4 * o, o);
        p.Fill(W95.Light, x + o, y + 2 * o, o, h - 2 * o); p.Fill(W95.Light, x + 2 * o, y + o, w - 4 * o, o);
        p.Fill(W95.Dark, x + w - o, y + 2 * o, o, h - 2 * o); p.Fill(W95.Dark, x + w - 2 * o, y + o, o, o); p.Fill(W95.Shadow, x + w - 2 * o, y + 2 * o, o, h - 2 * o);
        if (s.Focus) p.Dotted(new Rect(x + 4 * o, y + 3 * o, w - 8 * o, h - 6 * o), Px.Check(Colors.Black, Colors.Transparent, K));
    }

    /// The slider's thumb: a small block that comes to a point.
    void Knob(DrawingContext dc, Rect r)
    {
        var p = new Px(dc, K); r = p.S(r); var o = One; var half = Math.Floor(r.Width / 2 / o) * o; double body = r.Height - half;
        p.Fill(W95.Face, r.X, r.Y, r.Width, body); p.Fill(W95.Hi, r.X, r.Y, r.Width - o, o); p.Fill(W95.Hi, r.X, r.Y, o, body); p.Fill(W95.Dark, r.Right - o, r.Y, o, body); p.Fill(W95.Shadow, r.Right - 2 * o, r.Y + o, o, body - o);
        for (var d = o; d <= half + 0.001; d += o)
        {
            double y = r.Y + body + d - o, x = r.X + d, w = r.Width - 2 * d; if (w <= 0) break;
            p.Fill(W95.Face, x, y, w, o); p.Fill(W95.Hi, x, y, o, o); if (w > 2 * o) p.Fill(W95.Shadow, x + w - 2 * o, y, o, o); p.Fill(W95.Dark, x + w - o, y, o, o);
        }
    }

    public override Brush InkOf(Part part, State s) => s.Off ? W95.Shadow : part switch { Part.MenuItem when s.Hover || s.On => W95.Hi, Part.Nav when s.On => W95.Hi, Part.Link => W95.Navy, _ => W95.Dark };
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other => new(9, 0, 9, 0), Part.Link => new(2, 0, 2, 0), Part.Choice => new(7, 0, 7, 0), Part.ChoiceFrame => new(0), Part.Field => new(3, 0, 3, 0), Part.Menu => new(3), Part.MenuItem => new(21, 0, 18, 0), Part.Tip => new(5, 3, 5, 4),
        Part.Card or Part.Need => new(9), Part.Well => new(2), Part.Code => new(6, 4, 6, 5), Part.Toast => new(8, 0, 8, 0), Part.Dialog or Part.Row or Part.Tag or Part.Badge => new(0), Part.Chip => new(6, 0, 6, 0), _ => new(0),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other => 23 + grow, Part.Link => 17 + grow, Part.Icon or Part.Chip => 22 + grow, Part.Field or Part.ChoiceFrame => 21 + grow, Part.Choice => 20 + grow, Part.Nav or Part.NavChild => 16 + grow, Part.Row => 17 + grow, Part.Head => 18 + grow, Part.Line => 19 + grow, Part.MenuItem => 18 + grow,
        Part.Tick => 13, Part.Radio => 12, Part.Switch => 13, Part.Knob => 21, Part.Tag or Part.Badge => 13 + grow, Part.Toast => 24 + grow, _ => double.NaN,
    };
    public override Vector Nudge(Part p, State s) => s.Down && p is Part.Main or Part.Other or Part.Icon or Part.Chip or Part.Caption or Part.CaptionClose && s.Down || p is Part.Icon && s.On ? new(One, One) : default;
    public override double KnobWidth => 11;
    public override double BarWidth => 16;
    public override double ThumbInset => 0;

    public override double MeterHeight => 16;
    /// Whole blocks only: as many as the percent of the ones that fit, and at least one unless it's nothing.
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        var p = new Px(dc, K); var i = Edge(dc, r, Bevel.Status, m.Raised ? W95.Hi : null); var o = One; double wide = p.S(8), step = wide + p.S(2), x = i.X + o, w = i.Width - 2 * o;
        var n = (int)Math.Floor((w + step - wide) / step + 0.001); var lit = m.Fraction > 0 ? Math.Max(1, (int)Math.Round(n * Math.Clamp(m.Fraction, 0, 1))) : 0;
        for (var j = 0; j < lit; j++) p.Fill(W95.Navy, p.S(x + j * step), i.Y + o, wide, i.Height - 2 * o);
        // where Triage speaks up
        if (m.Mark is double at) { var mx = p.S(i.X + i.Width * Math.Clamp(at, 0, 1)); p.Fill(W95.Maroon, mx, i.Y, o, i.Height); }
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Edge(dc, r, Bevel.Status, on ? W95.Navy : W95.Hi);
    public override Color MapColor(int i, bool folder) => new[] { Color.FromRgb(0, 0x80, 0x80), Color.FromRgb(0xC0, 0xC0, 0xC0), Color.FromRgb(0, 0, 0x80), Color.FromRgb(0x80, 0x80, 0), Color.FromRgb(0x80, 0, 0x80), Color.FromRgb(0, 0x80, 0), Color.FromRgb(0x80, 0, 0), Color.FromRgb(0, 255, 255), Colors.Yellow }[folder ? i % 9 : 1];
    public override Color MapInk(int i, bool folder) => folder && i % 9 is not (1 or 7 or 8) ? Colors.White : Colors.Black;

    // MARK: Icons: 16 and 32 dots, each drawn for its size

    public override double IconSize(double asked) => asked >= 28 ? asked >= 60 ? Math.Floor(asked / 32) * 32 : 32 : 16;
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        string[]? drawn = asked > 14 ? null : symbol switch { "forward" or "chevron.right" or "chevron" => W95.Right, "back" or "chevron.left" => W95.Left, "down" or "chevron.down" => W95.Down, "up" => W95.Up, "close" or "xmark" => W95.X, _ => null };
        if (drawn != null) return new Mark95(drawn) { Width = 16, Height = 16 };
        var e = base.Icon(symbol, asked, brush, on);
        if (e is TextBlock) e = new Glyph95("info");      // no picture of that: never a letter from another decade
        return e;
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        var e = base.FileIcon(path, kind, dir, IconSize(size)); if (e is Image) RenderOptions.SetBitmapScalingMode(e, BitmapScalingMode.HighQuality);
        return e;
    }
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        size = IconSize(size);
        if (Thumbs.Icon(path, size > 24 ? 48 : 16) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center }.Also(x => RenderOptions.SetBitmapScalingMode(x, BitmapScalingMode.HighQuality));
        return new KitIcon(name switch { "Firefox" or "Microsoft Edge" or "Google Chrome" => "browsers", "Photos" => "picture", "Spotify" => "sound", "Mail" => "send", "OneNote" => "document", "Calendar" => "sheet", "Calculator" => "keyboard", "Windows" => "computer", _ => "apps" }, size);
    }
}

/// A small picture of dots in the color of the words around it.
sealed class Mark95 : FrameworkElement
{
    public static readonly DependencyProperty ForegroundProperty = System.Windows.Documents.TextElement.ForegroundProperty.AddOwner(typeof(Mark95), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    readonly string[] rows; public Mark95(string[] rows) { this.rows = rows; IsHitTestVisible = false; SnapsToDevicePixels = true; HorizontalAlignment = HorizontalAlignment.Center; VerticalAlignment = VerticalAlignment.Center; }
    protected override void OnRender(DrawingContext dc) => (Skin.Current as Win95Skin)?.Dots(dc, rows, (Brush)GetValue(ForegroundProperty), new Rect(RenderSize));
}

/// A kit picture that knows how to look switched off: gray, with a white edge below and to the right.
sealed class Glyph95 : FrameworkElement
{
    readonly string name; readonly double size; bool off;
    public bool Off { get => off; set { if (off != value) { off = value; InvalidateVisual(); } } }
    public Glyph95(string name, double size = 16) { this.name = Art95.Get(name) != null ? name : Kit.Name(name) ?? name; this.size = size; Width = Height = size; IsHitTestVisible = false; SnapsToDevicePixels = true; VerticalAlignment = VerticalAlignment.Center; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor); }
    protected override void OnRender(DrawingContext dc)
    {
        var path = $"win95/icons/{name}{(size < 32 ? "-s" : "")}.png"; if ((Art95.Get(name) ?? Kit.Picture(path)) is not { } b || Skin.Current is not Win95Skin s) return;
        var k = s.At; var dots = Math.Max(1, Math.Floor(size * k / b.PixelWidth + 0.01)); double side = b.PixelWidth * dots / k, at = Math.Floor((size - side) / 2 * k) / k;
        if (!off) { dc.DrawImage(b, new Rect(at, at, side, side)); return; }
        dc.DrawImage(Kit.Tint(path, b, Colors.White), new Rect(at + s.One, at + s.One, side, side)); dc.DrawImage(Kit.Tint(path, b, W95.Mid), new Rect(at, at, side, side));
    }
}
