using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// The blue scheme's colors and gradients, made once.
static class Xp
{
    public static readonly Brush GoFill = Fixed(new LinearGradientBrush(new GradientStopCollection { new(Color.FromRgb(0xC9, 0xF5, 0xA6), 0), new(Color.FromRgb(0x5C, 0xCB, 0x3A), 0.45), new(Color.FromRgb(0x1F, 0x8A, 0x1C), 1) }, 90)); public static readonly Pen GoEdge = Fixed(new Pen(new SolidColorBrush(Color.FromRgb(0x1A, 0x6B, 0x14)), 1)); static T Fixed<T>(T f) where T : Freezable { f.Freeze(); return f; }
    public static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    static SolidColorBrush S(uint v) => Skin.B(C(v));
    /// A gradient from stops of (where, color): down the thing, or across it.
    public static LinearGradientBrush G(bool down, params (double at, uint c)[] stops)
    {
        var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = down ? new Point(0, 1) : new Point(1, 0) }; foreach (var (at, c) in stops) g.GradientStops.Add(new GradientStop(C(c), at)); g.Freeze(); return g;
    }
    static RadialGradientBrush R(params (double at, uint c)[] stops) { var g = new RadialGradientBrush { Center = new Point(0.25, 0.2), GradientOrigin = new Point(0.25, 0.2), RadiusX = 1.05, RadiusY = 1.05 }; foreach (var (at, c) in stops) g.GradientStops.Add(new GradientStop(C(c), at)); g.Freeze(); return g; }
    public static readonly Brush Face = S(0xECE9D8), FaceLine = S(0xC5C1AC), FaceLow = S(0xACA899), Ink2 = S(0x4B4B4B), Title = S(0x0A2F86), Process = S(0x3C5A99), Link = S(0x0B3FB3), PaneInk = S(0x1549A5), Field = S(0x7F9DB9), Sel = S(0x316AC5), GroupBody = S(0xD8E1F8), FirstBody = S(0xEFF3FF), Detail = S(0x10243F), Hint = S(0x5F5F5F), Off = S(0x6A6858), OffFill = S(0xF5F4EA), OffEdge = S(0xC6C2AE),
        Note = S(0xFFFFE1), NoteEdge = S(0x8C8A5E), Edge = S(0x003C74), CheckEdge = S(0x1C5180), Screen = S(0x04110A), Grid = S(0x0E5A35), BeamText = S(0x7DFF8A), RowLine = S(0xEDEBDF), Picked = S(0xEEF3FD), Shade = S(0x0A1F83), Chev = S(0x3A5488), Label = S(0x3D3B30), Outline = S(0x1B2F5E), Orange = S(0xF7A21B), TabEdge = S(0x919B9C), Side = S(0xFBFAF5), Dots = S(0xA9A58F);
    public static readonly Brush TitleBar = G(true, (0, 0x0B49C4), (0.05, 0x5AA6FF), (0.10, 0x3A8BF8), (0.22, 0x0F62E6), (0.42, 0x0957DD), (0.74, 0x0A5FEB), (0.88, 0x0C68F5), (0.95, 0x0A52D8), (1, 0x0938AC)),
        TitleOff = G(true, (0, 0x5B77C4), (0.06, 0x8FA9E6), (0.14, 0x6883CC), (0.40, 0x516DBB), (0.80, 0x5571C0), (0.94, 0x4C67B4), (1, 0x3F589F)), Pane = G(true, (0, 0x7DA3E8), (1, 0x5F74D3)), GroupHead = G(false, (0, 0xFFFFFF), (0.35, 0xFFFFFF), (1, 0xC4D2F7)), FirstHead = G(false, (0, 0x0F43AE), (1, 0x2D62D0)),
        ButtonFill = G(true, (0, 0xFFFFFF), (0.45, 0xF6F5EF), (0.86, 0xECEAE0), (1, 0xD9D3C5)), ButtonDown = G(true, (0, 0xD5D0C1), (0.2, 0xE3DFD2), (1, 0xEDEBE2)), Toolbar = G(true, (0, 0xF7F6EE), (0.6, 0xECE9D8), (1, 0xE6E2CF)), ToolHot = G(true, (0, 0xFFFFFF), (1, 0xF1EFE4)), ToolOn = G(true, (0, 0xDDE7F8), (1, 0xF6F9FF)),
        Head = G(true, (0, 0xF4F3EA), (0.8, 0xEBEADB), (1, 0xDEDBC8)), HeadHot = G(true, (0, 0xFDFCF6), (1, 0xF8F6EC)), Well = new LinearGradientBrush(C(0xDADAD0), Colors.White, new Point(0, 0), new Point(0.8, 0.8)), Drop = G(true, (0, 0xE9F0FF), (1, 0xBDD0F9)), Meter = G(true, (0, 0xD9D9D9), (0.4, 0xFFFFFF), (0.7, 0xFFFFFF), (1, 0xEDEDED)),
        Green = G(true, (0, 0xB9F2B6), (0.45, 0x46D24A), (0.60, 0x23B02B), (1, 0x8BE58A)), Red = G(true, (0, 0xFFC5B5), (0.45, 0xEE5A3C), (0.60, 0xC93318), (1, 0xF79C86)), Thumb = G(false, (0, 0xD3E0FE), (0.6, 0xC2D3FC), (1, 0xAEC4F6)), Track = G(false, (0, 0xEEEDE5), (1, 0xFEFEFB)), Tab = G(true, (0, 0xFFFFFF), (1, 0xECEBE6)),
        Blue = R((0, 0x86AEF8), (0.45, 0x3A71EA), (0.85, 0x1C4CCB)), Crimson = R((0, 0xF6A287), (0.45, 0xE3552F), (0.9, 0xBE3312)), GreenDot = R((0, 0x7DE06C), (1, 0x1F9A1C));
    public static readonly Brush UnderHead = Fade(); static Brush Fade() { var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) }; g.GradientStops.Add(new GradientStop(C(0x5C93EC), 0)); g.GradientStops.Add(new GradientStop(C(0xC9DBF8), 0.45)); g.GradientStops.Add(new GradientStop(Color.FromArgb(0, 255, 255, 255), 1)); g.Freeze(); return g; }
}

/// Windows XP, 2001 to 2004: a blue title bar, a task pane that says what you can do here, and a page that asks one question.
[Skin("xp")]
public sealed partial class XpSkin : Skin
{
    double k; double K => k > 0 ? k : k = Px.Scale;
    internal double One => Px.Dot(K);
    static double Big => Look.TextScale;
    /// How much taller than normal a line of text is; bars and rows grow by it.
    internal static double Grow => Math.Max(0, Math.Round(14 * (Big - 1)));

    static readonly Uri pack = new("pack://application:,,,/");
    static FontFamily F(string names) => new(pack, names);
    internal static readonly FontFamily Ui11 = F("Tahoma, ./Themes/fonts/#DejaVu Sans Condensed, Segoe UI"), TitleFace = F("Franklin Gothic Medium, ./Themes/fonts/#Libre Franklin, Segoe UI"), BarFace = F("Trebuchet MS, ./Themes/fonts/#Fira Sans, Segoe UI"), Code = F("Lucida Console, Consolas");
    public override FontFamily Font => Ui11; public override FontFamily TitleFont => TitleFace; public override FontFamily NumberFont => Ui11; public override FontFamily Mono => Code;
    /// 11 for bars and lists, 12 on pages, 15 for a wizard's title, 28 for a page's.
    public override double Size(double asked) => asked switch { < 14 => 11, < 19 => 12, <= 24 => 15, _ => 28 };
    public override double Leading(double size) => size switch { <= 11 => 14, <= 12 => 16, <= 15 => 20, <= 28 => 34, _ => double.NaN };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Normal;
    public override double ChartWord => 11;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var t = base.Text(text, mono ? 14 : asked, asked >= 25 ? FontWeights.Normal : asked is >= 13 and < 14 ? FontWeights.Normal : weight, color ?? (asked >= 25 ? Xp.Title : null), mono, wrap); return t;
    }
    internal TextBlock T(string s, double size = 11, bool bold = false, Brush? ink = null, bool wrap = false) => new()
    {
        Text = s, FontFamily = Ui11, FontSize = size * Big, FontWeight = bold ? FontWeights.Bold : FontWeights.Normal, Foreground = ink ?? Brushes.Black, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left,
        LineHeight = (size <= 11 ? 15 : size <= 12 ? 16 : size * 1.25) * Big, LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
    };
    /// Some of it in bold: "**268 GB free** of 994 GB".
    internal TextBlock Rich(string marked, double size = 11, Brush? ink = null, bool wrap = false) { var t = T("", size, false, ink, wrap); t.Inlines.Clear(); var b = false; foreach (var p in marked.Split("**")) { if (p.Length > 0) t.Inlines.Add(new Run(p) { FontWeight = b ? FontWeights.Bold : FontWeights.Normal }); b = !b; } return t; }

    protected override void Prepare()
    {
        T_.H1 = 28; T_.Pad = 20; T_.Line = Color.FromRgb(0xE2, 0xDF, 0xD0); T_.LineUp = Xp.C(0xD2CDB8); T_.Edge = Xp.C(0xACA899); T_.Hover = Xp.C(0xEEF3FD); T_.Track = Xp.C(0xDDDACB); T_.TrackUp = T_.Track; T_.Faint = Xp.C(0x6A6858); T_.Surface = Colors.White; T_.WindowEdge = Xp.C(0x808080);
        T_.Good = Xp.C(0x1F7A1C); T_.Busy = Xp.C(0x9A5B00); T_.Warn = Xp.C(0xB3260B); T_.WarnInk = Colors.White; T_.Accent = Xp.C(0x0B3FB3); T_.Number = 28; T_.Side = 212;
    }
    Tokens T_ => base.T;

    public override bool TakesColors => false;
    public override bool FolderNav => true;
    public override WindowShape Shape => new(Round: false, Shadow: true, Corners: new CornerRadius(8, 8, 0, 0));
    public override double Corner(Part p) => p is Part.Radio or Part.Knob ? 99 : p is Part.Main or Part.Other or Part.Icon or Part.Chip ? 3 : 0;
    public override Color Beat(double bpm) => BpmWord.Level(bpm) switch { 0 => Xp.C(0x3DFF55), 1 => Xp.C(0xFFC23D), _ => Xp.C(0xFF7A5C) };
    public override Color Series(string key) => Xp.C(0x3DFF55);
    public override Thickness SignPad => new(5, 0, 0, 0);
    public override PulseStyle Pulse(PulseSize size)
    {
        var (speed, dot) = size switch { PulseSize.Big => (104.0, 1.4), PulseSize.Heart => (127, 1.75), PulseSize.Panel => (80, 1.3), _ => (60, 1.0) };
        return new PulseStyle { Width = 1.6, Speed = speed, Gap = size == PulseSize.Tiny ? 11 : 20, Old = 0.62, Flat = true, Fade = 0, Dot = dot, DotColor = Colors.White, Base = 0.68, Top = size == PulseSize.Tiny ? 0.16 : 0.18, Color = Beat };
    }

    // MARK: Painting

    void Round(DrawingContext dc, Rect r, Brush? fill, Brush? edge, double radius) { var p = new Px(dc, K); r = p.S(r); var o = One; if (r.Width <= o || r.Height <= o) return; Pen? pen = null; if (edge != null) { pen = new Pen(edge, o); pen.Freeze(); } dc.DrawRoundedRectangle(fill, pen, edge == null ? r : new Rect(r.X + o / 2, r.Y + o / 2, r.Width - o, r.Height - o), radius, radius); }
    void Dotted(DrawingContext dc, Rect r) { var p = new Px(dc, K); p.Dotted(p.S(r), Px.Check(Colors.Black, Colors.Transparent, K)); }
    void Band(DrawingContext dc, Rect r, uint top, uint side, uint bottom)
    {
        var p = new Px(dc, K); r = p.S(r); var o = One; var i = new Rect(r.X + o, r.Y + o, r.Width - 2 * o, r.Height - 2 * o); if (i.Width < 6 || i.Height < 6) return; dc.PushClip(new RectangleGeometry(i, 2, 2));
        p.Fill(B(Xp.C(side)), i.X, i.Y, 2 * o, i.Height); p.Fill(B(Xp.C(side)), i.Right - 2 * o, i.Y, 2 * o, i.Height); p.Fill(B(Xp.C(top)), i.X, i.Y, i.Width, 2 * o); p.Fill(B(Xp.C(bottom)), i.X, i.Bottom - 2 * o, i.Width, 2 * o); dc.Pop();
    }
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var p = new Px(dc, K); var o = One;
        switch (part)
        {
            case Part.Main or Part.Other:
                if (s.Off) { Round(dc, r, Xp.OffFill, Xp.OffEdge, 3); return; }
                Round(dc, r, s.Down || s.On ? Xp.ButtonDown : Xp.ButtonFill, null, 3); if (!s.Down && !s.On) { if (s.Hover) Band(dc, r, 0xFEE9BE, 0xF9CB73, 0xE89A12); else if (part == Part.Main || s.Focus) Band(dc, r, 0xCFE1FD, 0xA9C3F5, 0x6D8FE6); }
                Round(dc, r, null, Xp.Edge, 3); if (s.Focus) Dotted(dc, new Rect(r.X + 3, r.Y + 3, Math.Max(0, r.Width - 6), Math.Max(0, r.Height - 6))); break;
            case Part.Icon or Part.Chip:
                if (s.On || s.Down) Round(dc, r, Xp.ToolOn, B(Xp.C(0x8FA8CF)), 3); else if (s.Hover) Round(dc, r, Xp.ToolHot, B(Xp.C(0xB9B4A0)), 3); if (s.Focus) Dotted(dc, new Rect(r.X + 2, r.Y + 2, Math.Max(0, r.Width - 4), Math.Max(0, r.Height - 4))); break;
            case Part.Caption or Part.CaptionClose:
                var x = p.S(r); Round(dc, r, part == Part.Caption ? Xp.Blue : Xp.Crimson, null, 3); if (s.Hover || s.Down) Round(dc, r, B(s.Down ? Color.FromArgb(0x50, 0, 0, 0) : Color.FromArgb(0x38, 255, 255, 255)), null, 3); Round(dc, r, null, Brushes.White, 3); break;
            case Part.Tick:
                if (s.Off) { Round(dc, r, Xp.OffFill, B(Xp.C(0xB9B6A4)), 0); }
                else { p.Fill(Xp.Well, p.S(r)); if (s.Hover) { var i = p.S(new Rect(r.X + o, r.Y + o, r.Width - 2 * o, r.Height - 2 * o)); var w = B(Xp.C(0xF9CB73)); p.Fill(w, i.X, i.Y, i.Width, 2 * o); p.Fill(w, i.X, i.Bottom - 2 * o, i.Width, 2 * o); p.Fill(w, i.X, i.Y, 2 * o, i.Height); p.Fill(w, i.Right - 2 * o, i.Y, 2 * o, i.Height); } p.Ring(p.S(r), Xp.CheckEdge, Xp.CheckEdge); }
                if (s.Partial) p.Fill(B(Xp.C(0x33B033)), p.S(new Rect(r.X + 3, r.Y + 3, r.Width - 6, r.Height - 6)));
                else if (s.On) { var pen = new Pen(s.Off ? Xp.OffEdge : B(Xp.C(0x1C9A1C)), r.Width * 0.16); pen.Freeze(); var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(r.X + r.Width * 0.24, r.Y + r.Height * 0.47), false, false); c.LineTo(new Point(r.X + r.Width * 0.43, r.Y + r.Height * 0.66), true, false); c.LineTo(new Point(r.X + r.Width * 0.77, r.Y + r.Height * 0.28), true, false); } g.Freeze(); dc.DrawGeometry(null, pen, g); }
                if (s.Focus) Dotted(dc, new Rect(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4)); break;
            case Part.Radio:
                var mid = new Point(r.X + r.Width / 2, r.Y + r.Height / 2); var line = new Pen(s.Off ? B(Xp.C(0xB9B6A4)) : Xp.CheckEdge, o); line.Freeze(); dc.DrawEllipse(s.Off ? Xp.OffFill : Xp.Well, line, mid, r.Width / 2 - o / 2, r.Width / 2 - o / 2);
                if (s.Hover && !s.Off) { var hot = new Pen(B(Xp.C(0xF9CB73)), 2); hot.Freeze(); dc.DrawEllipse(null, hot, mid, r.Width / 2 - 2, r.Width / 2 - 2); } if (s.On) dc.DrawEllipse(s.Off ? Xp.OffEdge : Xp.GreenDot, null, mid, r.Width * 0.24, r.Width * 0.24); if (s.Focus) Dotted(dc, new Rect(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4)); break;
            case Part.Choice:
                var tab = p.S(r); dc.PushClip(new RectangleGeometry(tab)); var tall = new Rect(tab.X, tab.Y, tab.Width, tab.Height + 5); Round(dc, tall, s.On ? B(Xp.C(0xFCFCFE)) : Xp.Tab, null, 3); if (s.On || s.Hover) { dc.PushClip(new RectangleGeometry(new Rect(tab.X, tab.Y, tab.Width, 3))); Round(dc, tall, Xp.Orange, null, 3); dc.Pop(); } Round(dc, tall, null, Xp.TabEdge, 3); dc.Pop(); if (s.Focus) Dotted(dc, new Rect(r.X + 4, r.Y + 5, Math.Max(0, r.Width - 8), Math.Max(0, r.Height - 8))); break;
            case Part.ChoiceFrame or Part.NavChild or Part.Act or Part.Head: break;
            case Part.Link: if (s.Focus) Dotted(dc, r); break;
            case Part.Nav or Part.MenuItem: if (s.On || s.Hover) p.Fill(Xp.Sel, p.S(r)); break;
            case Part.Row: if (s.On) p.Fill(Xp.Sel, p.S(r)); else if (s.Hover) p.Fill(Xp.Picked, p.S(r)); break;
            case Part.Line or Part.Tile: if (s.Hover && part == Part.Line) p.Fill(Xp.Picked, p.S(r)); if (s.Focus) Dotted(dc, r); break;
            case Part.Field or Part.Well or Part.Code: var f = p.S(r); p.Fill(s.Off ? B(Xp.C(0xEBEBE4)) : Brushes.White, f); p.Ring(f, Xp.Field, Xp.Field); break;
            case Part.Page or Part.Window: p.Fill(Brushes.White, r); break;
            case Part.Side: dc.DrawRectangle(Xp.Pane, null, r); break;
            case Part.Need: var n = p.S(r); p.Fill(Xp.Note, n); p.Ring(n, Xp.NoteEdge, Xp.NoteEdge); break;
            case Part.Card: var c0 = p.S(r); p.Fill(Xp.Side, c0); p.Ring(c0, Xp.FaceLine, Xp.FaceLine); break;
            case Part.Menu: var m = p.S(r); p.Fill(Brushes.White, m); var grey = B(Xp.C(0x808080)); p.Ring(m, grey, grey); break;
            case Part.Dialog or Part.Panel: var d = p.S(r); p.Fill(Xp.Face, d); p.Ring(d, Xp.FaceLow, Xp.FaceLow); break;
            case Part.Tip: var q = p.S(r); p.Fill(Xp.Note, q); p.Ring(q, Brushes.Black, Brushes.Black); break;
            case Part.Toast: Round(dc, r, Xp.Note, Brushes.Black, 7); break;
            case Part.Tag: Round(dc, r, null, Xp.FaceLine, 0); break;
            case Part.Badge: Round(dc, r, B(Xp.C(0xC32A10)), Brushes.White, 99); break;
            case Part.Thumb: Round(dc, new Rect(r.X + 1, r.Y, Math.Max(0, r.Width - 2), r.Height), s.Hover || s.Down ? B(Xp.C(0xDCE7FF)) : Xp.Thumb, B(Xp.C(0x8FA9E0)), 2); break;
            case Part.Knob: Knob(dc, r, s); break;
        }
    }
    void Knob(DrawingContext dc, Rect r, State s)
    {
        var g = new StreamGeometry(); double b = r.Y + r.Height * 0.72, h = One / 2; using (var c = g.Open()) { c.BeginFigure(new Point(r.X + h, r.Y + h), true, true); c.LineTo(new Point(r.Right - h, r.Y + h), true, true); c.LineTo(new Point(r.Right - h, b), true, true); c.LineTo(new Point(r.X + r.Width / 2, r.Bottom - h), true, true); c.LineTo(new Point(r.X + h, b), true, true); } g.Freeze();
        var pen = new Pen(B(Xp.C(0x778892)), One) { LineJoin = PenLineJoin.Round }; pen.Freeze(); dc.DrawGeometry(B(Xp.C(0xF6F5EF)), pen, g); var hot = B(Xp.C(s.Hover || s.Down ? 0xF7A21Bu : 0x3DB546)); dc.DrawRectangle(hot, null, new Rect(r.X + 1, r.Y + 1, r.Width - 2, 2)); var v = new Pen(hot, 2); v.Freeze(); dc.DrawLine(v, new Point(r.X + 1.5, b - 0.5), new Point(r.X + r.Width / 2, r.Bottom - 2)); dc.DrawLine(v, new Point(r.Right - 1.5, b - 0.5), new Point(r.X + r.Width / 2, r.Bottom - 2));
    }
    public override Brush InkOf(Part part, State s) => s.Off ? Xp.Off : part switch { Part.MenuItem when s.Hover || s.On => Brushes.White, Part.Nav when s.On => Brushes.White, Part.Row when s.On => Brushes.White, Part.Link => Xp.Link, Part.Badge => Brushes.White, _ => Brushes.Black };
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other => new(10, 0, 10, 0), Part.Link => new(1, 0, 1, 0), Part.Choice => new(9, 0, 9, 0), Part.ChoiceFrame or Part.Row or Part.Panel or Part.Dialog => new(0), Part.Chip => new(8, 0, 8, 0), Part.Field => new(3, 0, 3, 0), Part.Menu => new(3), Part.MenuItem => new(36, 0, 15, 0), Part.Tip => new(6, 3, 6, 4),
        Part.Card => new(14), Part.Need => new(10, 8, 10, 8), Part.Well => new(5), Part.Code => new(8, 6, 8, 6), Part.Toast => new(12, 0, 8, 0), Part.Tag => new(6, 0, 6, 1), Part.Badge => new(4, 0, 4, 0), _ => new(0),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other => 23 + Grow, Part.Link => 18 + Grow, Part.Icon or Part.Chip => 22 + Grow, Part.Field or Part.ChoiceFrame => 21 + Grow, Part.Choice => 20 + Grow, Part.Row => 19 + Grow, Part.Head or Part.MenuItem => 20 + Grow, Part.Line => 40 + Grow, Part.Nav or Part.NavChild => 20 + Grow, Part.Tick or Part.Radio => 13, Part.Switch => 13, Part.Badge => 16 + Grow, Part.Tag => 17 + Grow, Part.Knob => 21, Part.Toast => 34 + Grow, _ => double.NaN,
    };
    public override double KnobWidth => 11; public override double BarWidth => 17; public override double ThumbInset => 0; public override double MeterHeight => 13;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        Round(dc, r, Xp.Meter, B(Xp.C(0x6E6E6E)), 3); var p = new Px(dc, K); double x = p.S(r.X + 3), end = r.Right - 3, w = p.S(6), step = p.S(8); var f = Math.Clamp(m.Fraction, 0, 1); var n = (int)Math.Floor((end - x + step - w) / step + 0.01); var lit = f > 0 ? Math.Max(1, (int)Math.Round(n * f)) : 0;
        for (var i = 0; i < lit; i++) p.Fill(m.Past ? Xp.Red : Xp.Green, x + i * step, p.S(r.Y + 3), w, p.S(r.Bottom - 3) - p.S(r.Y + 3));
        if (m.Mark is double k0) p.Fill(Xp.Process, p.S(r.X + 1 + (r.Width - 2) * Math.Clamp(k0, 0, 1)), p.S(r.Y + 1), One, p.S(r.Bottom - 1) - p.S(r.Y + 1));      // where Triage speaks up
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Round(dc, r, on ? B(Xp.C(0xF6A21E)) : B(Xp.C(0xFBE09A)), Xp.Outline, 0);
    static readonly uint[] shades = { 0x5C8FEA, 0x7DA3E8, 0x9DB9F2, 0xF6A21E, 0xFBE09A, 0x8FC98A };
    public override Color MapColor(int i, bool folder) => folder ? Xp.C(shades[i % shades.Length]) : Xp.C(0xE4EAF6);
    public override Color MapInk(int i, bool folder) => Colors.Black;

    // MARK: Icons

    public override double IconSize(double asked) => asked <= 20 ? 16 : asked <= 26 ? 24 : asked <= 44 ? 32 : asked;
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        var mark = asked > 14 ? null : symbol switch { "down" or "chevron.down" => "down", "up" => "up", "forward" or "chevron.right" or "chevron" => "right", "back" or "chevron.left" => "left", "close" or "xmark" => "x", _ => null };
        if (mark != null) return new MarkXp(mark) { Width = 16, Height = 16 };
        var e = base.Icon(symbol, asked, brush, on); return e is TextBlock ? new IconXp("info") : e;
    }
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        size = IconSize(size); if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new IconXp(name switch { "Firefox" or "Microsoft Edge" or "Google Chrome" => "browsers", "Photos" => "picture", "Spotify" => "music", "Mail" => "send", "OneNote" => "document", "Calendar" => "sheet", "Calculator" => "keyboard", "Windows" => "computer", _ => "apps" }, size);
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size) => base.FileIcon(path, kind, dir, IconSize(size));
}

/// A kit picture that turns gray when what it's on is off.
sealed class IconXp : FrameworkElement
{
    static readonly Dictionary<string, BitmapSource> grays = new();
    readonly string name; bool off; public bool Off { get => off; set { if (off != value) { off = value; InvalidateVisual(); } } }
    public IconXp(string name, double size = 16) { this.name = Kit.Name(name) ?? name; Width = Height = size; IsHitTestVisible = false; VerticalAlignment = VerticalAlignment.Center; SnapsToDevicePixels = true; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality); }
    protected override void OnRender(DrawingContext dc)
    {
        if (Kit.Picture($"xp/icons/{name}.png") is not { } b) return; if (off) { b = Gray(name, b); dc.PushOpacity(0.45); } dc.DrawImage(b, new Rect(RenderSize)); if (off) dc.Pop();
    }
    static BitmapSource Gray(string n, BitmapSource b)
    {
        if (grays.TryGetValue(n, out var g)) return g; var f = new FormatConvertedBitmap(b, PixelFormats.Bgra32, null, 0); int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h * 4]; f.CopyPixels(px, w * 4, 0);
        for (var i = 0; i < px.Length; i += 4) px[i] = px[i + 1] = px[i + 2] = (byte)(px[i] * 0.11 + px[i + 1] * 0.59 + px[i + 2] * 0.3); g = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); g.Freeze(); return grays[n] = g;
    }
}

/// Arrows, the double arrow of a task group, and the signs on the window's buttons, as lines.
public sealed class MarkXp : FrameworkElement
{
    public static readonly DependencyProperty ForegroundProperty = TextElement.ForegroundProperty.AddOwner(typeof(MarkXp), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    public string Kind { get; set; } = ""; public Brush? Ink;
    public MarkXp() { IsHitTestVisible = false; SnapsToDevicePixels = true; }
    public MarkXp(string kind, Brush? ink = null) : this() { Kind = kind; Ink = ink; HorizontalAlignment = HorizontalAlignment.Center; VerticalAlignment = VerticalAlignment.Center; }
    protected override void OnRender(DrawingContext dc)
    {
        var ink = Ink ?? (Brush)GetValue(ForegroundProperty); double cx = ActualWidth / 2, cy = ActualHeight / 2; var k = Px.Scale; double S(double v) => Math.Round(v * k) / k;
        void Line(Brush b, double w, bool round, params double[] at) { var pen = new Pen(b, w) { LineJoin = PenLineJoin.Miter, StartLineCap = round ? PenLineCap.Square : PenLineCap.Flat, EndLineCap = round ? PenLineCap.Square : PenLineCap.Flat }; pen.Freeze(); var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(cx + at[0], cy + at[1]), false, false); for (var i = 2; i < at.Length; i += 2) c.LineTo(new Point(cx + at[i], cy + at[i + 1]), true, false); } g.Freeze(); dc.DrawGeometry(null, pen, g); }
        void Solid(params double[] at) { var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(cx + at[0], cy + at[1]), true, true); for (var i = 2; i < at.Length; i += 2) c.LineTo(new Point(cx + at[i], cy + at[i + 1]), false, false); } g.Freeze(); dc.DrawGeometry(ink, null, g); }
        switch (Kind)
        {
            case "go": var at0 = new Rect(S(cx - 7), S(cy - 7), 14, 14); dc.DrawRoundedRectangle(Xp.GoFill, Xp.GoEdge, new Rect(at0.X + 0.5, at0.Y + 0.5, 13, 13), 2, 2); Line(Brushes.White, 1.8, true, -3, 0, 2.6, 0); Line(Brushes.White, 1.8, false, -0.4, -3.4, 3, 0, -0.4, 3.4); break;
            case "down": Solid(-3.5, -1.5, 3.5, -1.5, 0, 2.5); break; case "up": Solid(-3.5, 2, 3.5, 2, 0, -2); break; case "right": Solid(-1.5, -3.5, 2.5, 0, -1.5, 3.5); break; case "left": Solid(1.5, -3.5, -2.5, 0, 1.5, 3.5); break;
            case "x": Line(ink, 1.6, false, -3.5, -3.5, 3.5, 3.5); Line(ink, 1.6, false, 3.5, -3.5, -3.5, 3.5); break;
            case "drop": Line(Xp.Chev, 2, false, -4, -2, 0, 2, 4, -2); break; case "sup": Line(Xp.Chev, 2, false, -4, 1.7, 0, -2.3, 4, 1.7); break; case "sdown": Line(Xp.Chev, 2, false, -4, -1.7, 0, 2.3, 4, -1.7); break; case "sleft": Line(Xp.Chev, 2, false, 1.7, -4, -2.3, 0, 1.7, 4); break; case "sright": Line(Xp.Chev, 2, false, -1.7, -4, 2.3, 0, -1.7, 4); break;
            case "shut": Line(ink, 1.5, false, -3, -0.2, 0, -3.2, 3, -0.2); Line(ink, 1.5, false, -3, 3.8, 0, 0.8, 3, 3.8); break; case "open": Line(ink, 1.5, false, -3, -3.8, 0, -0.8, 3, -3.8); Line(ink, 1.5, false, -3, 0.2, 0, 3.2, 3, 0.2); break;
            case "more": Line(ink, 1.1, false, -4, -3, -1, 0, -4, 3); Line(ink, 1.1, false, 0, -3, 3, 0, 0, 3); break;
            case "tick": Line(ink, 1.6, false, -3.5, -0.5, -1, 2, 3.5, -3); break;
            case "min": dc.DrawRectangle(Brushes.White, null, new Rect(S(cx - 5), S(cy + 2.7), 6, S(2.6))); break;
            case "max": { var o = Px.Dot(k); var p = new Px(dc, k); var r = new Rect(S(cx - 5), S(cy - 5), S(10), S(10)); p.Fill(Brushes.White, r.X, r.Y, r.Width, S(3)); p.Ring(r, Brushes.White, Brushes.White); break; }
            case "restore": { var p = new Px(dc, k); var a = new Rect(S(cx - 2), S(cy - 5), S(7), S(7)); p.Fill(Brushes.White, a.X, a.Y, a.Width, S(2)); p.Ring(a, Brushes.White, Brushes.White); var b = new Rect(S(cx - 5), S(cy - 2), S(7), S(7)); p.Fill(Skin.B(Xp.C(0x3A71EA)), b); p.Fill(Brushes.White, b.X, b.Y, b.Width, S(2)); p.Ring(b, Brushes.White, Brushes.White); break; }
            case "close": Line(Brushes.White, 2.3, true, -3.9, -3.9, 3.9, 3.9); Line(Brushes.White, 2.3, true, 3.9, -3.9, -3.9, 3.9); break;
            case "grip": { var q = new[] { -3.0, -1, 1, 3 }; foreach (var y in q) { dc.DrawRectangle(Skin.B(Xp.C(0xEFF4FF)), null, new Rect(S(cx - 4), S(cy + y), S(7), Px.Dot(k))); dc.DrawRectangle(Skin.B(Xp.C(0x8CA5E0)), null, new Rect(S(cx - 3), S(cy + y + 1), S(7), Px.Dot(k))); } break; }
            case "size": foreach (var (x, y) in new[] { (9, 1), (9, 5), (5, 5), (9, 9), (5, 9), (1, 9) }) { dc.DrawRectangle(Brushes.White, null, new Rect(S(x + 1), S(y + 1), 2, 2)); dc.DrawRectangle(Xp.Dots, null, new Rect(S(x), S(y), 2, 2)); } break;
            case "groove": { var y = S(cy - 2); dc.DrawRoundedRectangle(Skin.B(Xp.C(0xF1EFE7)), new Pen(Skin.B(Xp.C(0x9D9C99)), 1), new Rect(0.5, y + 0.5, Math.Max(0, ActualWidth - 1), 3), 1.5, 1.5); break; }
        }
    }
}
