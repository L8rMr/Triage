using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;

namespace Triage.App;

/// Slumber Party: a glittery vanity case from 1998, open on the carpet. A mirror with bulbs shows the pulse, every reading is a tube of
/// lip gloss, every page is a pan of color in a tray, and the computer's name is spelled in beads. One rule holds it together: glitter
/// and shine belong to the case and the gloss; the page itself is calm, flat, and nearly white.
[Skin("slumber")]
public sealed partial class SlumberSkin : Skin
{
    internal static SlumberSkin Me => Worn<SlumberSkin>.Now;
    internal static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    internal static Color A(Color c, double a) => Color.FromArgb((byte)Math.Round(255 * Math.Clamp(a, 0, 1)), c.R, c.G, c.B);
    /// What holds words grows with Text size, and never shrinks below 100%.
    internal static double Grow => Math.Max(1, Look.TextScale);
    static double Up(double v) => Math.Round(v * Grow);

    // MARK: Colors

    internal Color Deep => More("deep", C(0x7A0F4C));
    internal Color Edge => More("edge", C(0xD977AC));
    internal Color Rim => T.Dark ? Edge : C(0xE88ABB);
    internal Color Pale => T.Dark ? Tokens.Blend(T.Surface, T.Bg, 0.35) : C(0xFFEAF4);
    /// The dark edge under a button, and the color of every soft shade.
    static readonly Color plum = C(0x7A0F4C), berry = C(0xB00A62);
    internal Color Shady => T.Dark ? C(0x0C0008) : plum;
    internal Color Inside => T.Dark ? C(0x0C0008) : berry;

    static JsonElement? Given(string key) => Kit.Theme("slumber") is { } j && j.TryGetProperty("more", out var m) && m.TryGetProperty(key, out var v) ? v : null;
    static Color[] Hues(JsonElement? e, params uint[] or) => e is { ValueKind: JsonValueKind.Array } a ? a.EnumerateArray().Select(x => Kit.Hex(x.GetString()) ?? Colors.Magenta).ToArray() : or.Select(C).ToArray();
    static readonly Lazy<Color[]> beadColors = new(() => Hues(Given("beads"), 0xFF5FAE, 0xFF8A3D, 0xA6CF2C, 0x22B5C4, 0x9B6BE0, 0xF0B400)), flecks = new(() => Hues(Given("glitter"), 0xFFFFFF, 0xFFE3F2, 0xFFD36B, 0xB9F3F6)), silver = new(() => Hues(Given("metal"), 0xFFFFFF, 0xC9CFDA, 0xF7F9FB, 0xA8B0BE, 0xEEF1F5, 0xB7BFCC)), lamp = new(() => Hues(Given("bulb"), 0xFFFFFF, 0xFFF1B8, 0xFFD36B));
    internal static Color[] BeadColors => beadColors.Value; internal static Color[] Flecks => flecks.Value; internal static Color[] Lamp => lamp.Value;
    /// The metal, a little dimmer with the lights down.
    internal Color Metal(int i) => T.Dark ? Tokens.Blend(silver.Value[i], C(0x2B0A20), 0.42) : silver.Value[i];
    internal Color MetalEdge => T.Dark ? C(0x5C5468) : C(0x8892A2);

    /// The pan of a page, a group of tools, or a thing that asks.
    internal static Color PanOf(string key) => Given("pans") is { } p && p.TryGetProperty(key switch { "clean" => "space", "utilities" => "tools", "Make room" => "makeRoom", "Speed up" => "speedUp", "Files and PDFs" => "filesAndPDFs", "This computer" => "thisComputer", _ => key }, out var v) && Kit.Hex(v.GetString()) is { } c ? c : C(0xC86AA0);
    /// One gloss per reading, the same on every page.
    internal static (Color a, Color z) GlossOf(string id)
    {
        var key = id switch { "cpu" => "processor", "mem" => "memory", "hot" => "heat", "disk" => "storage", "net" or "gpu" => "network", _ => id };
        return Given("gloss") is { } g && g.TryGetProperty(key, out var v) && Hues(v) is { Length: 2 } c ? (c[0], c[1]) : (C(0xFF86C1), C(0xD3127B));
    }

    // MARK: The case

    internal static readonly string[] Cases = { "Bubblegum", "Grape Soda", "Tangerine", "Pool Party" };
    internal static string CaseName => Store.Str("slumber.case") is { } p && Cases.Contains(p) ? p : Cases[0];
    static Color[] CaseColors(string name) => Hues(Given("cases") is { } c && c.TryGetProperty(name, out var v) ? v : null, 0xFFB3D8, 0xFF7DBC, 0xF2559F, 0xB51468);
    /// The color a case goes by in Settings.
    internal static Color CaseDot(string name) => name switch { "Grape Soda" => C(0x9B6BE0), "Tangerine" => C(0xFF8A3D), "Pool Party" => C(0x22B5C4), _ => C(0xF2559F) };
    Color[]? shell;
    /// Light, middle, and deep; then the edge and the lip.
    internal Color[] Case
    {
        get
        {
            if (shell != null) return shell; var name = CaseName;
            if (name == Cases[0]) return shell = new[] { More("case1", C(0xFFB3D8)), More("case2", C(0xFF7DBC)), More("case3", C(0xF2559F)), More("caseEdge", C(0xB51468)), More("caseLip", C(0xFFD6EA)) };
            var c = CaseColors(name); Color Dim(Color x, double k) => Tokens.Blend(x, C(0x0A0010), k);
            return shell = T.Dark ? new[] { Dim(c[2], 0.42), Dim(c[3], 0.24), Dim(c[3], 0.52), Dim(c[3], 0.84), Dim(c[2], 0.2) } : new[] { c[0], c[1], c[2], c[3], Tokens.Blend(c[0], Colors.White, 0.5) };
        }
    }

    protected override void Prepare()
    {
        T.Faint = Tokens.Blend(T.Dim, T.Bg, 0.16); T.Edge = Edge; T.LineUp = T.Line; T.Hover = Tokens.Blend(T.Bg, T.Selection, 0.55); T.Track = T.TrackUp = T.Dark ? C(0x5A2745) : C(0xF7DCEA); T.WindowEdge = T.Line; T.WarnInk = T.Dark ? T.Bg : Colors.White; T.Pad = 26;
    }
    public override bool TakesColors => false;      // the raspberry is the page's; the case has colors of its own
    /// Windows cuts a window's corners at half the radius it's given, so this is twice the case's own 44.
    public override WindowShape Shape => new(Round: false, Corners: new CornerRadius(88));
    public override Color Series(string key) => key switch { "cpu" or "app" => T.Dark ? GlossOf("cpu").a : GlossOf("cpu").z, "mem" => GlossOf("mem").z, "net" => T.Dark ? GlossOf("net").a : GlossOf("net").z, "heat" or "hot" => GlossOf("hot").z, "disk" => GlossOf("disk").z, _ => T.Accent };

    public override IReadOnlyList<Extra> Extras { get; } = new[]
    {
        new Extra("glitter", "Glitter", "The flecks in the plastic and the lip gloss."), new Extra("beads", "Name in beads", "Your computer's name on a string, in the top bar."), new Extra("clips", "Butterfly clips", "They hold two corners of the window."),
    };
    internal bool Glitters => IsOn("glitter");

    // MARK: Letters

    static readonly Uri pack = new("pack://application:,,,/");
    // Sniglet has no Cyrillic: those letters come from Nunito, just as heavy
    static readonly Lazy<FontFamily> bubbly = new(() => new FontFamily(pack, "./Themes/fonts/#Sniglet, ./Themes/fonts/#Nunito, Segoe UI")), round = new(() => Kit.Font("Nunito"));
    public override FontFamily Font => round.Value; public override FontFamily TitleFont => bubbly.Value; public override FontFamily NumberFont => bubbly.Value;
    public override double Size(double asked) => asked switch { <= 12 => 13, < 15 => 14, < 16 => 15, < 19 => 17, < 24 => 21, < 28 => 24, _ => 32 };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.ExtraBold : asked >= FontWeights.Medium ? FontWeights.Bold : FontWeights.SemiBold;
    public override double Leading(double size) => size switch { <= 13 => 18, <= 14 => 20, <= 15 => 21, <= 17 => 22, <= 21 => 27, <= 24 => 30, <= 32 => 38, _ => Math.Round(size * 0.89) };
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Ideal;
    public override FontWeight MenuWeight => FontWeights.Bold;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var t = base.Text(text, asked, weight, color, mono, wrap);
        if (asked >= 16 && !mono) { t.FontFamily = TitleFont; t.FontWeight = FontWeights.ExtraBold; if (color == null) t.Foreground = B(asked >= 23 ? T.Accent : Deep); }
        return t;
    }
    /// `w`: 6 plain, 7 bold, 8 heavy, 9 in the bubbly letters.
    internal TextBlock Say(string text, double size = 14, int w = 6, Color? c = null, bool wrap = false, double line = 0)
    {
        var t = new TextBlock
        {
            Text = text, FontFamily = w == 9 ? TitleFont : Font, FontSize = size * Look.TextScale, FontWeight = w >= 8 ? FontWeights.ExtraBold : w == 7 ? FontWeights.Bold : FontWeights.SemiBold, Foreground = B(c ?? T.Ink),
            TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center,
        };
        t.LineHeight = (line > 0 ? line : Leading(size)) * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; return t;
    }
    internal TextBlock Small(string text, bool wrap = false, Color? c = null) => Say(text, 13, c: c ?? T.Dim, wrap: wrap);
    /// "bpm, " and then a heavy "Calm".
    internal TextBlock Two(string a, string b, double size = 14, Color? c = null) { var t = Say("", size, c: c); t.Inlines.Clear(); t.Inlines.Add(new Run(a)); t.Inlines.Add(new Run(b) { FontWeight = FontWeights.ExtraBold }); return t; }

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 11 ? 16 : asked <= 13 ? 18 : asked <= 18 ? 20 : asked;
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        // quiet pictures are raspberry here, not gray or black
        if (brush is SolidColorBrush s && (s.Color == T.Dim || s.Color == T.Faint || s.Color == T.Ink)) brush = B(T.Accent);
        return base.Icon(symbol, asked, brush, false);
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        var i = base.FileIcon(path, kind, dir, size >= 90 ? 64 : size); if (i is KitIcon k) { k.Foreground = B(T.Accent); k.On = false; } return i;
    }
    static readonly string[] letters = { "hardware", "files", "apps", "tools", "makeRoom" };
    static int Pick(string s, int of) { var n = 7; foreach (var c in s) n = n * 31 + c & 0xFFFFFF; return n % of; }
    internal static Color LetterPan(string name) => PanOf(letters[Pick(name, letters.Length)]);
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new Pan(this, LetterPan(name), size, Letter(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", size));
    }
    internal TextBlock Letter(string text, double size) => new() { Text = text, FontFamily = TitleFont, FontWeight = FontWeights.ExtraBold, FontSize = size * 0.47, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };

    // MARK: Painting

    public override double Corner(Part p) => p switch
    {
        Part.Tick => 8, Part.Field or Part.Search or Part.Popup or Part.ChoiceFrame => 18 * Grow, Part.Choice => 15 * Grow, Part.Need => 18, Part.Menu or Part.Well => 16, Part.Card or Part.Side or Part.Tile => 20, Part.Dialog => 28, Part.Panel => 22, Part.MenuItem or Part.Tip => 10,
        Part.Row or Part.Line or Part.Nav or Part.NavChild or Part.Code or Part.Act => 14, Part.Page or Part.Window => 0, _ => 99,
    };
    readonly Dictionary<string, Brush> made = new();
    /// A gradient made once for this look.
    internal Brush Made(string key, Func<Brush> make) { if (made.TryGetValue(key, out var b)) return b; b = make(); if (b.CanFreeze) b.Freeze(); return made[key] = b; }
    internal static Brush Down(params (Color c, double at)[] s) { var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) }; foreach (var (c, at) in s) b.GradientStops.Add(new GradientStop(c, at)); b.Freeze(); return b; }
    /// A gradient at an angle, as the design counts them: 180 runs down, 90 to the right, and it reaches exactly into the corners.
    internal static Brush Slant(Rect r, double degrees, params (Color c, double at)[] s)
    {
        double a = degrees * Math.PI / 180, x = Math.Sin(a), y = -Math.Cos(a), half = (Math.Abs(r.Width * x) + Math.Abs(r.Height * y)) / 2, cx = r.X + r.Width / 2, cy = r.Y + r.Height / 2;
        var b = new LinearGradientBrush { MappingMode = BrushMappingMode.Absolute, StartPoint = new Point(cx - x * half, cy - y * half), EndPoint = new Point(cx + x * half, cy + y * half) }; foreach (var (c, at) in s) b.GradientStops.Add(new GradientStop(c, at)); b.Freeze(); return b;
    }
    internal static Brush Glow(double x, double y, double r, params (Color c, double at)[] s) { var b = new RadialGradientBrush { Center = new Point(x, y), GradientOrigin = new Point(x, y), RadiusX = r, RadiusY = r }; foreach (var (c, at) in s) b.GradientStops.Add(new GradientStop(c, at)); b.Freeze(); return b; }
    internal static Rect In(Rect r, double d) => new(r.X + d, r.Y + d, Math.Max(0, r.Width - 2 * d), Math.Max(0, r.Height - 2 * d));
    internal static Rect Move(Rect r, double x, double y) => new(r.X + x, r.Y + y, r.Width, r.Height);
    static double Fits(Rect r, double c) => Math.Max(0, Math.Min(c, Math.Min(r.Width, r.Height) / 2));
    internal static void Box(DrawingContext dc, Rect r, double c, Brush? fill, Pen? pen = null) { c = Fits(r, c); dc.DrawRoundedRectangle(fill, pen, r, c, c); }
    /// A line of this width just inside the edge.
    internal static void Ring(DrawingContext dc, Rect r, double c, Color ink, double w) { if (r.Width > w && r.Height > w) Box(dc, In(r, w / 2), c - w / 2, null, P(ink, w)); }
    /// Where each of the steps of a soft shade lies, so together they fall off the way a real blur does.
    static double Step(int i, int steps, double blur) { var p = (i + 0.5) / steps; return blur * 0.5 * Math.Log(p / (1 - p)) / 1.7; }
    /// A soft shade cast inside a shape from its edge.
    internal static void Inner(DrawingContext dc, Rect r, double c, double down, double blur, Color k, int steps = 5)
    {
        if (r.Width < 4 || r.Height < 4) return; c = Fits(r, c); var clip = new RectangleGeometry(r, c, c); clip.Freeze(); dc.PushClip(clip); var ink = B(k, 1.0 / steps);
        for (var i = 0; i < steps; i++)
        {
            var d = Step(i, steps, blur); var q = Move(In(r, d), 0, down); if (q.Width <= 0 || q.Height <= 0) continue; var g = new GeometryGroup { FillRule = FillRule.EvenOdd }; g.Children.Add(new RectangleGeometry(In(r, -40))); g.Children.Add(new RectangleGeometry(q, Fits(q, c - d), Fits(q, c - d))); g.Freeze(); dc.DrawGeometry(ink, null, g);
        }
        dc.Pop();
    }
    /// A soft shade cast outside it.
    internal static void Under(DrawingContext dc, Rect r, double c, double down, double blur, Color k, int steps = 6)
    {
        var ink = B(k, 1.0 / steps); c = Fits(r, c); for (var i = 0; i < steps; i++) { var d = Step(i, steps, blur); var q = Move(In(r, -d), 0, down); if (q.Width > 0 && q.Height > 0) Box(dc, q, c + d, ink); }
    }
    /// A shape whose corners differ.
    internal static StreamGeometry Corners(Rect r, double tl, double tr, double br, double bl)
    {
        var most = Math.Min(r.Width, r.Height) / 2; tl = Math.Min(tl, most); tr = Math.Min(tr, most); br = Math.Min(br, most); bl = Math.Min(bl, most); var g = new StreamGeometry();
        using (var o = g.Open())
        {
            void Arc(double x, double y, double q) { if (q > 0) o.ArcTo(new Point(x, y), new Size(q, q), 0, false, SweepDirection.Clockwise, true, false); }
            o.BeginFigure(new Point(r.X + tl, r.Y), true, true); o.LineTo(new Point(r.Right - tr, r.Y), true, false); Arc(r.Right, r.Y + tr, tr); o.LineTo(new Point(r.Right, r.Bottom - br), true, false); Arc(r.Right - br, r.Bottom, br); o.LineTo(new Point(r.X + bl, r.Bottom), true, false); Arc(r.X, r.Bottom - bl, bl); o.LineTo(new Point(r.X, r.Y + tl), true, false); Arc(r.X + tl, r.Y, tl);
        }
        g.Freeze(); return g;
    }

    Brush Rasp(bool hover) => Made("main" + hover, () => { Color H(Color c) => hover ? Tokens.Blend(c, Colors.White, 0.10) : c; return Down((H(More("button1", C(0xE23C95))), 0), (H(More("button2", C(0xC80F72))), 0.55), (H(More("button3", C(0xB00A62))), 1)); });
    Brush Soft(bool hover) => Made("soft" + hover, () => T.Dark ? Down((Tokens.Blend(T.Button, Colors.White, hover ? 0.16 : 0.08), 0), (T.Button, 1)) : Down((Colors.White, 0), (hover ? C(0xFFD0E7) : C(0xFFE4F1), 1)));
    Color Lit => T.Dark ? Color.FromArgb(130, 255, 235, 246) : C(0xFFB9DB);
    /// White to pink with an edge: every button but the main one, and the round ones in the bar.
    internal void PaintSoft(DrawingContext dc, Rect r, double c, State s, Color? edge = null, bool flat = false)
    {
        if (s.Off) { Box(dc, r, c, B(Tokens.Blend(T.Bg, T.Line, 0.25))); Ring(dc, r, c, T.Line, 1.5); return; }
        if (!s.Down && !flat) Under(dc, r, c, 3, 4, A(Shady, T.Dark ? 0.35 : 0.13));
        Box(dc, r, c, s.Down || s.On ? B(T.Selection) : Soft(s.Hover)); if (!s.Down) { Inner(dc, r, c, -3, 4, T.Dark ? Color.FromArgb(70, 0, 0, 0) : C(0xFFC2DF), 3); if (!T.Dark) Inner(dc, r, c, 2, 1, A(Colors.White, 0.9), 2); }
        Ring(dc, r, c, s.On ? T.Accent : edge ?? Rim, s.On ? 2 : 1.5);
    }
    void PaintMain(DrawingContext dc, Rect r, double c, State s)
    {
        if (s.Off) { Box(dc, r, c, B(Tokens.Blend(T.Bg, T.Line, 0.8))); return; }
        var low = T.Dark ? C(0x7A1F54) : plum; if (s.Down) r = Move(r, 0, 2); else { Under(dc, r, c, 4, 7, A(Shady, T.Dark ? 0.4 : 0.27)); Box(dc, Move(r, 0, 2), c, B(low)); }
        Box(dc, r, c, Rasp(s.Hover)); Inner(dc, r, c, -3, 5, A(C(0x8A064B), 0.5)); Inner(dc, r, c, 2, 1, Lit, 2);
    }
    /// One of the window's gold gems, in the middle of its place.
    void PaintGem(DrawingContext dc, Rect r, State s)
    {
        var m = new Point(r.X + r.Width / 2, r.Y + r.Height / 2); dc.DrawEllipse(B(plum), null, m, 12.5, 12.5); dc.DrawEllipse(Made("gem", () => Glow(0.38, 0.30, 0.93, (Colors.White, 0), (Colors.White, 0.18), (C(0xFFE27A), 0.6), (C(0xF0B400), 1))), null, m, 11, 11); if (s.Down) dc.DrawEllipse(B(A(plum, 0.3)), null, m, 11, 11); else if (s.Hover) dc.DrawEllipse(B(A(Colors.White, 0.4)), null, m, 11, 11);
    }

    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (r.Width < 1 || r.Height < 1) return; var c = Corner(part);
        switch (part)
        {
            case Part.Main: PaintMain(dc, r, c, s); break;
            case Part.Other or Part.Chip: PaintSoft(dc, r, c, s); break;
            case Part.Icon: PaintSoft(dc, r, c, s, flat: true); break;
            case Part.ChoiceFrame: Box(dc, r, c, B(T.Dark ? T.Field : C(0xFFD6EA))); Inner(dc, r, c, 2, 4, A(Inside, 0.27)); break;
            case Part.Choice: if (s.On) { Box(dc, r, c, B(T.Dark ? T.Selection : Colors.White)); Ring(dc, In(r, -1), c + 1, T.Accent, 2); } else if (s.Hover) Box(dc, r, c, B(A(T.Dark ? T.Selection : Colors.White, 0.55))); break;
            case Part.Tick:
                if (s.On || s.Partial) { Box(dc, r, c, s.Off ? B(T.Faint) : Made("tick", () => Down((More("button1", C(0xE23C95)), 0), (More("button2", C(0xC80F72)), 1)))); Check(dc, r, s.Partial, T.AccentInk); } else { Box(dc, r, c, B(s.Hover ? T.Selection : T.Dark ? T.Field : Colors.White)); Ring(dc, r, c, s.Off ? T.Line : Edge, 2); }
                break;
            case Part.Radio:
                Box(dc, r, 99, B(s.Hover && !s.On ? T.Selection : T.Dark ? T.Field : Colors.White)); Ring(dc, r, 99, s.Off ? T.Line : s.On ? T.Accent : Edge, 2); if (s.On) Box(dc, In(r, 6), 99, B(T.Accent)); break;
            case Part.Switch:
                Box(dc, r, 99, s.On && !s.Off ? Rasp(s.Hover) : B(T.Dark ? T.Field : C(0xF1D6E4))); Inner(dc, r, 99, 2, 4, A(Shady, 0.27)); Ring(dc, r, 99, s.On ? T.Dark ? Edge : berry : T.Dark ? Edge : C(0xC98AAC), 1.5);
                var k = r.Height - 6; Knob(dc, new Rect(s.On ? r.Right - k - 3 : r.X + 3, r.Y + 3, k, k), s.Off); break;
            case Part.Field or Part.Search or Part.Popup:
                Box(dc, r, c, B(T.Field)); Inner(dc, r, c, 2, 4, A(Shady, T.Dark ? 0.5 : 0.2)); Ring(dc, r, c, s.Focus ? T.Accent : s.Hover ? Edge : T.Dark ? Tokens.Blend(Edge, T.Bg, 0.35) : Edge, s.Focus ? 2.5 : 1.5); return;
            case Part.Row or Part.Line or Part.Nav or Part.NavChild:
                if (s.On || s.Down) { Box(dc, r, c, B(T.Selection)); Ring(dc, r, c, T.Dark ? Edge : C(0xE36AA8), 2); } else { if (part == Part.Row) dc.DrawRectangle(B(T.Dark ? A(T.Line, 0.6) : C(0xF9DCEA)), null, new Rect(r.X + 10, r.Bottom - 1, Math.Max(0, r.Width - 20), 1)); if (s.Hover) Box(dc, r, c, B(T.Hover)); }
                break;
            case Part.MenuItem: if (s.Hover || s.On) Box(dc, r, c, B(T.Selection)); return;
            case Part.MenuLine: Dots(dc, r.X, r.Y + Math.Floor(r.Height / 2), r.Width); return;
            case Part.Card or Part.Tile:
                Box(dc, r, c, B(s.Down ? T.Selection : s.Hover ? T.Hover : T.Surface)); Inner(dc, r, c, 2, 5, A(Inside, T.Dark ? 0.4 : 0.17)); Ring(dc, In(r, -0.5), c, s.On ? T.Accent : T.Line, s.On ? 3 : 1.5); break;
            case Part.Side:
                if (r.Width < 90) { dc.DrawRectangle(Slant(r, 170, (Case[0], 0), (Case[1], 0.4), (Case[2], 1)), null, r); break; }      // in Settings' small pictures it's the case
                Box(dc, r, c, B(Pale)); Inner(dc, r, c, 2, 5, A(Inside, T.Dark ? 0.4 : 0.17)); Ring(dc, In(r, -0.5), c, T.Line, 1.5); break;
            case Part.Need: Box(dc, r, c, B(More("needs", C(0xFFF0B8)))); Ring(dc, In(r, -1), c + 1, More("needsEdge", C(0xE8B417)), 2); break;
            case Part.Well: Glass(dc, r, c); break;
            case Part.Code: Box(dc, r, c, B(Pale)); Ring(dc, r, c, T.Line, 1.5); break;
            case Part.Page or Part.Window: dc.DrawRectangle(B(T.Bg), null, r); break;
            case Part.Panel: Box(dc, r, c, B(T.Bg)); Ring(dc, r, c, Edge, 1.5); break;
            case Part.Menu: Box(dc, r, c, B(T.Surface)); Ring(dc, r, c, T.Dark ? Edge : Rim, 1.5); break;
            case Part.Dialog: SmallCase(dc, r, c, 7); break;
            case Part.Toast: Under(dc, r, c, 6, 14, A(Shady, 0.35), 14); Box(dc, r, c, B(T.Surface)); Ring(dc, r, c, T.Dark ? Edge : Rim, 1.5); break;
            case Part.Tip: Box(dc, r, c, B(plum)); if (T.Dark) Ring(dc, r, c, Edge, 1); break;
            case Part.Tag: Box(dc, r, c, B(T.Hover)); Ring(dc, r, c, T.Line, 1.5); break;
            case Part.Badge: Box(dc, r, c, B(T.Dark ? T.Accent : plum)); break;
            case Part.Thumb: Box(dc, r, 99, s.Hover || s.Down ? B(T.Accent) : r.Height > r.Width ? Made("thumb", () => { var b = new LinearGradientBrush(T.Dark ? C(0x8E3A6C) : C(0xFF9CCB), T.Dark ? C(0xC24A8E) : C(0xD3127B), 0); return b; }) : Made("thumbx", () => Down((T.Dark ? C(0x8E3A6C) : C(0xFF9CCB), 0), (T.Dark ? C(0xC24A8E) : C(0xD3127B), 1)))); break;
            case Part.Knob: var q = Math.Min(r.Width, r.Height) - 2; Knob(dc, new Rect(r.X + (r.Width - q) / 2, r.Y + (r.Height - q) / 2, q, q), s.Off, s.Hover || s.Down); break;
            case Part.Caption or Part.CaptionClose: PaintGem(dc, r, s); break;
            case Part.Act or Part.Link or Part.Head: break;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    void Knob(DrawingContext dc, Rect r, bool off, bool hot = false) { Under(dc, r, 99, 1, 3, A(Shady, 0.5)); Box(dc, r, 99, B(MetalEdge)); Box(dc, In(r, 0.75), 99, Made("knob", () => Down((Colors.White, 0), (C(0xD9DEE6), 1)))); if (hot) Ring(dc, r, 99, T.Accent, 2); if (off) Box(dc, r, 99, B(T.Bg, 0.5)); }
    /// The mirror's glass: pale, with two shines across it.
    internal void Glass(DrawingContext dc, Rect r, double c)
    {
        Box(dc, r, c, Slant(r, 160, (More("mirror1", C(0xFFF9FC)), 0), (More("mirror2", C(0xFBE4F2)), 0.55), (More("mirror3", C(0xE9E1FA)), 1))); var on = A(Colors.White, T.Dark ? 0.06 : 0.69); var off = A(Colors.White, 0);
        Box(dc, r, c, Slant(r, 118, (off, 0), (off, 0.56), (on, 0.56), (on, 0.63), (off, 0.63), (off, 0.66), (on, 0.66), (on, 0.68), (off, 0.68), (off, 1))); Inner(dc, r, c, 2, 8, A(Shady, T.Dark ? 0.6 : 0.27), 9);
    }
    /// A small pink case with its page inside: questions, the tray's panel.
    void SmallCase(DrawingContext dc, Rect r, double c, double frame)
    {
        Under(dc, r, c, 18, 36, A(C(0x3D0A2B), T.Dark ? 0.8 : 0.4), 26); var k = Case; Box(dc, r, c, B(k[3])); var q = In(r, 2); Box(dc, q, c - 2, Slant(q, 170, (k[0], 0), (k[2], 1))); Inner(dc, q, c - 2, 2, 2, A(Colors.White, T.Dark ? 0.3 : 0.9), 3); var page = In(q, frame); Box(dc, page, 22, B(T.Bg));
    }
    /// The dotted pink rule.
    internal void Dots(DrawingContext dc, double x, double y, double w) { var p = new Pen(B(Rim), 2) { DashStyle = new DashStyle(new double[] { 0, 2 }, 0), DashCap = PenLineCap.Round, StartLineCap = PenLineCap.Round }; p.Freeze(); if (w > 3) dc.DrawLine(p, new Point(x + 1, y), new Point(x + w - 1, y)); }
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Row or Part.Line or Part.MenuItem or Part.Choice or Part.Nav or Part.NavChild ? -2.0 : part is Part.Caption or Part.CaptionClose ? 0 : 3.5; Ring(dc, In(r, -o), Corner(part) + Math.Max(0, o), T.Ink, 2.5);
    }
    protected override void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var p = new Pen(B(ink), 3) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; p.Freeze(); Point At(double x, double y) => new(r.X + r.Width * x, r.Y + r.Height * y); if (partial) { dc.DrawLine(p, At(0.3, 0.5), At(0.7, 0.5)); return; }
        var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(At(0.27, 0.53), false, false); o.LineTo(At(0.43, 0.69), true, true); o.LineTo(At(0.74, 0.33), true, true); } g.Freeze(); dc.DrawGeometry(null, p, g);
    }

    public override Brush InkOf(Part p, State s) => p switch
    {
        Part.Tip => Brushes.White, Part.Badge => T.Dark ? B(T.AccentInk) : Brushes.White, Part.Caption or Part.CaptionClose => B(plum), _ when s.Off => B(T.Faint), Part.Main => B(T.AccentInk), Part.Other or Part.Chip or Part.Icon => B(T.ButtonInk), Part.Link => B(T.Accent),
        Part.Choice => B(s.On ? T.Accent : T.Ink), Part.Head => B(s.Hover ? T.Accent : Deep), Part.Nav or Part.NavChild or Part.Row or Part.MenuItem when s.On => B(T.SelectionInk), _ => B(T.Ink),
    };
    public override Vector Nudge(Part p, State s) => p == Part.Main && s.Down ? new(0, 2) : default;
    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other => new(18, 0, 18, 0), Part.Link => new(6, 0, 6, 0), Part.Choice => new(16, 0, 16, 0), Part.ChoiceFrame => new(3), Part.Chip => new(13, 0, 13, 0), Part.Nav => new(10, 0, 10, 0), Part.NavChild => new(36, 0, 10, 0), Part.Row => new(12, 0, 12, 0), Part.MenuItem => new(12, 0, 12, 0), Part.Menu => new(7),
        Part.Field or Part.Search or Part.Popup => new(14, 0, 14, 0), Part.Need => new(14, 8, 14, 8), Part.Card => new(16, 14, 16, 14), Part.Well => new(14), Part.Code => new(16, 12, 16, 12), Part.Tip => new(12, 7, 12, 7), Part.Tag => new(10, 0, 10, 0), Part.Badge => new(5, 0, 5, 0), Part.Toast => new(9, 0, 9, 0), Part.Dialog => new(9), Part.Panel => new(16), _ => base.PadOf(p),
    };
    public override double HeightOf(Part p, bool small = false) => p switch
    {
        Part.Main or Part.Other => Up(small ? 32 : 36), Part.Link => Up(28), Part.Icon => Up(34), Part.Field or Part.Search or Part.Popup or Part.ChoiceFrame => Up(36), Part.Choice => Up(30), Part.Chip => Up(30), Part.Nav => Up(38), Part.NavChild => Up(30), Part.Row => Up(42), Part.Line => Up(52), Part.MenuItem => Up(32), Part.MenuLine => 13, Part.Head => Up(32),
        Part.Tick or Part.Radio => 22, Part.Switch => 30, Part.Badge => 18, Part.Tag => Up(24), Part.Toast => Up(48), Part.Knob => 28, _ => double.NaN,
    };
    public override double KnobWidth => 28; public override double BarWidth => 14; public override double ThumbInset => 3; public override Thickness SignPad => new(14, 0, -6, 0); public override double PanelTitle => 17; public override double PageWidth => 1180;

    // MARK: Lip gloss, and the other bars

    public override double MeterHeight => 28;
    public override bool MeterMoves => Glitters;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        if (m.Slider) { var h = Math.Min(18, r.Height); Tube.Draw(this, dc, new Rect(r.X, r.Y + (r.Height - h) / 2, r.Width, h), m.Fraction, GlossOf("disk"), null, false, 3); return; }
        var tall = Math.Min(26, r.Height - 2); Tube.Draw(this, dc, new Rect(r.X, r.Y + (r.Height - 2 - tall) / 2, r.Width, tall), m.Fraction, GlossOf("disk"), m.Mark, true, 2, m.Live && !Look.ReduceMotion && !PulseLine.Still ? Meter.Clock * 14 % 330 : 0);
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) { if (on) { Box(dc, r, 8, Made("strip", () => Down((GlossOf("disk").a, 0), (GlossOf("disk").z, 1)))); Inner(dc, r, 8, 2, 1, A(Colors.White, 0.5), 2); } else { Box(dc, r, 8, B(Pale)); Ring(dc, r, 8, Edge, 1.5); } }
    public override ChartPen Chart(string key) => new(key == "heart" ? Beat(60) : Series(key), 2.4, key != "app", key == "app");
    static readonly string[] map = { "disk", "mem", "net", "cpu", "battery", "hot" };
    public override Color MapColor(int i, bool folder) => Tokens.Blend(GlossOf(map[i % map.Length]).a, T.Bg, T.Dark ? folder ? 0.42 : 0.62 : folder ? 0.35 : 0.6);
    public override Color MapInk(int i, bool folder) => Tokens.Contrast(T.Ink, MapColor(i, folder)) >= 4.5 ? T.Ink : T.Dark ? T.Bg : C(0x3D0A2B);

    public override PulseStyle Pulse(PulseSize size) => new()
    {
        Width = size switch { PulseSize.Heart => 3, PulseSize.Big => 2.6, _ => 2 }, Speed = size switch { PulseSize.Heart => 165, PulseSize.Big => 150, _ => 95 }, Gap = size is PulseSize.Big or PulseSize.Heart ? 26 : 18, Old = 0.35, Glow = size is PulseSize.Big or PulseSize.Heart ? 4 : 2.5, Fade = 8, Base = 0.74, Top = size is PulseSize.Big or PulseSize.Heart ? 0.09 : 0.12, Dot = 1.6,
        DotColor = Colors.White, Color = Beat,
    };
}
