using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Linux: header bars, boxed lists, plain icons, and one orange button a page. The heartbeat sits at the foot of the sidebar the way a
/// music player keeps what's playing, and steps aside where a page shows it big.
[Skin("gnome")]
public sealed partial class LinuxSkin : Skin
{
    internal static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    internal static double Big => Math.Max(1, Look.TextScale);

    // MARK: Colors

    /// Black on light and white on dark, this strong: every plain ground is made of it.
    internal Color Tint(double light, double dark) => T.Dark ? Color.FromArgb((byte)(255 * dark), 255, 255, 255) : Color.FromArgb((byte)(255 * light), 0, 0, 6);
    internal Color HoverC => Tint(0.056, 0.07); internal Color Chosen => Tint(0.08, 0.10); internal Color ButtonHover => Tint(0.12, 0.15); internal Color ButtonDown => Tint(0.24, 0.30); internal Color TrackC => Tint(0.12, 0.15); internal Color Between => Tint(0.12, 0.15);
    internal Color Orange => Accent == T.Accent ? More("orange", C(0xE95420)) : Accent; internal Color OrangeText => Accent == T.Accent ? More("orangeText", C(0xB93D10)) : T.Dark ? Tokens.Blend(Accent, Colors.White, 0.35) : Accent;
    internal Color View_ => More("view", Colors.White); internal Color HeaderBar => More("headerBar", Colors.White); internal Color Places_ => More("places", C(0xF3F3F5)); internal Color DialogC => More("dialog", C(0xFAFAFB)); internal Color MenuC => More("menu", Colors.White); internal Color CheckOff => Tint(0.48, 0.5);
    /// One color for each vital, the same everywhere. They name the thing, not how it is.
    internal Color Vital(string id) => id switch { "heart" => Orange, "cpu" or "gpu" => More("processor", C(0x1C71D8)), "mem" => More("memory", C(0x9141AC)), "disk" => More("storage", C(0x1B7F91)), "hot" or "heat" => More("heat", C(0x8A5A33)), "battery" => More("battery", C(0x1F8A54)), "net" => More("network", C(0x5F7387)), "time" => More("processor", C(0x1C71D8)), _ => T.Dim };
    internal static string PicOf(string id) => id switch { "cpu" or "gpu" => "processor", "mem" => "memory", "disk" => "storage", "net" => "network", "hot" => "sensors", _ => id };
    protected override void Prepare()
    {
        if (T.Dark) T.Surface = Tokens.Blend(T.Bg, Colors.White, 0.08); T.Hover = Tokens.Blend(T.Bg, T.Dark ? Colors.White : C(6), 0.056); T.Track = Tokens.Blend(T.Bg, T.Dark ? Colors.White : C(6), T.Dark ? 0.15 : 0.12); T.TrackUp = T.Track; T.LineUp = T.Line; T.Edge = Tokens.Blend(T.Bg, T.Dark ? Colors.White : C(6), T.Dark ? 0.5 : 0.48); T.Faint = Tokens.Blend(T.Dim, T.Bg, 0.35); T.WindowEdge = Tokens.Blend(T.Bg, T.Dark ? Colors.White : C(6), 0.15); T.Shade = T.Dark ? Color.FromArgb(128, 0, 0, 6) : Color.FromArgb(61, 0, 0, 6);
        T.Selection = Color.FromArgb(64, Orange.R, Orange.G, Orange.B); T.SelectionInk = T.Ink;
    }
    public override Color Series(string key) => Vital(key switch { "memory" => "mem", _ => key });
    public override WindowShape Shape => new();
    public override Color Beat(double bpm) => Orange;

    // MARK: Letters

    static readonly Lazy<FontFamily> ubuntu = new(() => Kit.Font("Ubuntu"));
    public override FontFamily Font => ubuntu.Value; public override FontFamily TitleFont => ubuntu.Value; public override FontFamily NumberFont => ubuntu.Value;
    public override double Size(double asked) => asked switch { < 13 => 12.5, < 19 => 14.67, < 23 => 20, _ => 26.5 };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Normal;
    public override double Leading(double size) => size switch { < 13 => 17, < 15 => 20, < 18 => 22, < 21 => 26, _ => 32 };
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Ideal;
    public override double PanelTitle => 14;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap) { var t = base.Text(text, asked, weight, color, mono, wrap); if (asked >= 19 && !mono) t.FontWeight = FontWeights.Bold; Even(t); return t; }
    static void Even(TextBlock t) => System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular);
    internal TextBlock Say(string text, double size = 14.67, bool bold = false, Color? c = null, bool wrap = false)
    {
        var t = new TextBlock { Text = text, FontFamily = Font, FontSize = size * Look.TextScale, FontWeight = bold ? FontWeights.Bold : FontWeights.Normal, Foreground = B(c ?? T.Ink), TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        t.LineHeight = Leading(size) * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; Even(t); return t;
    }
    internal TextBlock Dim(string text, double size = 14.67, bool wrap = false) => Say(text, size, c: T.Dim, wrap: wrap);
    internal TextBlock Small(string text, bool wrap = false, bool bold = false) => Say(text, 12.5, bold, T.Dim, wrap);
    /// Titles and the names of groups have capitals on every word that counts.
    internal static string Caps(string s) => string.Join(" ", s.Split(' ').Select((w, i) => w.Length == 0 || i > 0 && small.Contains(w) || w.Length > 1 && w.Skip(1).Any(char.IsUpper) ? w : char.ToUpper(w[0]) + w[1..]));
    static readonly HashSet<string> small = new() { "a", "an", "and", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with" };

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 11 ? 14 : asked <= 18 ? 16 : asked <= 24 ? 20 : asked;
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        if (!dir && kind is "Program" or "Shortcut" or "Steam game" or "Epic Games game" or "GOG game" or "Battle.net game" && Thumbs.Icon(path, 32) is { } own) return new Image { Source = own, Width = size, Height = size }; if (dir && path.Length <= 3) return new KitIcon("storage", size) { Foreground = B(T.Ink) };
        var name = dir ? "folder" : kind switch { "Image" or "Picture" => "picture", "Video" or "Movie" => "video", "Audio" or "Sound" => "music", "PDF document" or "PDF" => "pdf", "Archive" => "archive", "Spreadsheet" => "sheet", "Program" or "Installer" => "installer", _ => "document" };
        var i = new Image { Source = Kit.Art("gnome", $"kind-{name}.png"), Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center }; RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.HighQuality); return i;
    }
    static readonly uint[] tiles = { 0x1C71D8, 0x8547A8, 0xC04A83, 0x26935A, 0x1B7F91, 0xB4642D, 0x5F7387 };
    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        var n = 7; foreach (var ch in name) n = n * 31 + ch & 0xFFFFFF; var c = C(tiles[n % tiles.Length]); var w = Say(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", size * 0.56 / Look.TextScale, true, Colors.White); w.LineHeight = size * 0.7; w.HorizontalAlignment = HorizontalAlignment.Center; w.Margin = new Thickness(0, 0, 0, 1.5);
        return new Border { Width = size, Height = size, CornerRadius = new CornerRadius(size * 0.25), Background = B(Tokens.Blend(c, Colors.Black, 0.25)), VerticalAlignment = VerticalAlignment.Center, Child = new Border { CornerRadius = new CornerRadius(size * 0.25), Background = B(c), Margin = new Thickness(0, 0, 0, 1.5), Child = w } };
    }

    // MARK: Painting

    public override double Corner(Part p) => p switch { Part.Tick => 6, Part.Radio or Part.Switch or Part.Badge or Part.Toast or Part.Knob or Part.Thumb => 99, Part.Card or Part.Need or Part.Well or Part.Code => 12, Part.Menu or Part.Panel => 15, Part.Dialog => 18, Part.Choice => 6, Part.Line => 0, _ => 9 };
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var inside = part is Part.Row or Part.Line or Part.MenuItem or Part.Nav or Part.NavChild or Part.Field or Part.Choice; var o = inside ? -1.0 : 2; var c = Math.Min(Corner(part) + Math.Max(0, o), (r.Height + 2 * o) / 2); dc.DrawRoundedRectangle(null, P(Color.FromArgb(178, OrangeText.R, OrangeText.G, OrangeText.B), 2), new Rect(r.X - o, r.Y - o, Math.Max(0, r.Width + 2 * o), Math.Max(0, r.Height + 2 * o)), c, c);
    }
    /// White, round, and lifted a hair: the ground of a card or a boxed list.
    internal void Lift(DrawingContext dc, Rect r, double c, Color fill)
    {
        if (T.Dark) { dc.DrawRoundedRectangle(B(Color.FromArgb(30, 0, 0, 6)), null, new Rect(r.X - 1, r.Y - 1, r.Width + 2, r.Height + 2), c + 1, c + 1); dc.DrawRoundedRectangle(B(Color.FromArgb(10, 0, 0, 6)), null, new Rect(r.X - 1.5, r.Y, r.Width + 3, r.Height + 2.5), c + 1.5, c + 1.5); }
        else foreach (var (o, y, a) in new[] { (3.0, 2.0, 5), (2, 1.5, 6), (1, 1, 9), (1, 0, 10) }) dc.DrawRoundedRectangle(B(Color.FromArgb((byte)a, 0, 0, 6)), null, new Rect(r.X - o, r.Y - o + y, r.Width + 2 * o, r.Height + 2 * o), c + o, c + o);
        dc.DrawRoundedRectangle(B(fill), null, r, c, c);
    }
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var c = Corner(part); Color Gray() => s.Down ? ButtonDown : s.Hover ? ButtonHover : Chosen;
        switch (part)
        {
            case Part.Main: Fill(dc, r, Suggested(s), radius: c); break;
            case Part.Other: Fill(dc, r, s.Off ? Tint(0.04, 0.05) : s.On ? ButtonHover : Gray(), radius: c); break;
            case Part.Chip: Fill(dc, r, s.On ? ButtonDown : Gray(), radius: 99); break;
            case Part.Icon or Part.Link: if (s.Hover || s.Down || s.On) Fill(dc, r, s.Down ? ButtonDown : s.On ? Tint(0.10, 0.13) : HoverC, radius: c); break;
            case Part.ChoiceFrame: Fill(dc, r, Chosen, radius: 9); break;
            case Part.Choice: if (s.On) { if (T.Dark) Fill(dc, r, Tint(0, 0.22), radius: c); else Lift(dc, r, c, Colors.White); } else if (s.Hover) Fill(dc, r, HoverC, radius: c); break;
            case Part.Nav or Part.NavChild: if (s.On || s.Hover || s.Down) Fill(dc, r, s.Down ? ButtonHover : s.On ? Chosen : HoverC, radius: c); break;
            case Part.MenuItem: if (s.Hover || s.On) Fill(dc, r, Chosen, radius: c); break;
            case Part.Row: if (s.On || s.Hover) Fill(dc, r, s.On ? T.Selection : HoverC, radius: c); break;
            case Part.Line or Part.Tile: if (s.Hover || s.Down) dc.DrawRectangle(B(s.Down ? Chosen : Tint(0.035, 0.045)), null, r); break;
            case Part.Tick: if (s.On || s.Partial) { Fill(dc, r, s.Off ? Color.FromArgb(128, ButtonFill.R, ButtonFill.G, ButtonFill.B) : ButtonFill, radius: c); Check(dc, r, s.Partial, ButtonText); } else Fill(dc, r, s.Hover ? HoverC : null, s.Off ? Tint(0.24, 0.25) : CheckOff, c, 2); break;
            case Part.Radio: if (s.On) { Fill(dc, r, ButtonFill, radius: 99); dc.DrawEllipse(B(ButtonText), null, new Point(r.X + r.Width / 2, r.Y + r.Height / 2), 4, 4); } else Fill(dc, r, s.Hover ? HoverC : null, CheckOff, 99, 2); break;
            case Part.Switch: Fill(dc, r, s.On ? s.Off ? Color.FromArgb(128, ButtonFill.R, ButtonFill.G, ButtonFill.B) : ButtonFill : s.Off ? Tint(0.2, 0.2) : CheckOff, radius: 99); var k = r.Height - 6; dc.DrawEllipse(B(Color.FromArgb(40, 0, 0, 6)), null, new Point(s.On ? r.Right - 3 - k / 2 : r.X + 3 + k / 2, r.Y + r.Height / 2 + 0.75), k / 2 + 0.75, k / 2 + 0.75); dc.DrawEllipse(Brushes.White, null, new Point(s.On ? r.Right - 3 - k / 2 : r.X + 3 + k / 2, r.Y + r.Height / 2), k / 2, k / 2); break;
            case Part.Field: Fill(dc, r, s.Hover && !s.Focus ? Tint(0.10, 0.12) : Chosen, radius: c); if (s.Focus) FocusRing(dc, part, r); return;
            case Part.Thumb: Fill(dc, r, Tint(s.Hover || s.Down ? 0.4 : 0.2, s.Hover || s.Down ? 0.4 : 0.22), radius: 99); break;
            case Part.Knob: var kr = new Rect(r.X, r.Y + (r.Height - 18) / 2, r.Width, 18); Lift(dc, kr, 9, T.Dark ? C(0xD8D8DC) : Colors.White); break;
            case Part.Page or Part.Window: dc.DrawRectangle(B(T.Bg), null, r); break;
            case Part.Side: dc.DrawRectangle(B(T.Sidebar), null, r); break;
            case Part.Card or Part.Need: Lift(dc, r, c, T.Surface); break;
            case Part.Well: Fill(dc, r, Tint(0.04, 0.05), radius: c); break;
            case Part.Code: Fill(dc, r, Tint(0.05, 0.06), radius: 9); break;
            case Part.Menu or Part.Panel: Fill(dc, r, MenuC, T.WindowEdge, c); break;
            case Part.Dialog: Fill(dc, r, DialogC, T.Dark ? Tint(0, 0.10) : null, c); break;
            case Part.Tip: Fill(dc, r, Color.FromArgb(222, 0, 0, 0), radius: 9); break;
            case Part.Toast: Lift(dc, r, r.Height / 2, More("toast", C(0x505053))); break;
            case Part.Tag: Fill(dc, r, Chosen, radius: 6); break;
            case Part.Badge: Fill(dc, r, ButtonFill, radius: 99); break;
            case Part.Caption or Part.CaptionClose or Part.Act: break;
        }
        if (s.Focus && part != Part.Act) FocusRing(dc, part, r);
    }
    internal Color Suggested(State s) => s.Off ? Color.FromArgb(128, ButtonFill.R, ButtonFill.G, ButtonFill.B) : s.Down ? Tokens.Blend(ButtonFill, Colors.Black, 0.2) : s.Hover ? Tokens.Blend(ButtonFill, Colors.White, 0.1) : ButtonFill;
    protected override void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var p = new Pen(B(ink), 2) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; p.Freeze(); Point At(double x, double y) => new(r.X + r.Width * x, r.Y + r.Height * y); if (partial) { dc.DrawLine(p, At(0.28, 0.5), At(0.72, 0.5)); return; }
        var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(At(0.27, 0.53), false, false); o.LineTo(At(0.43, 0.68), true, true); o.LineTo(At(0.73, 0.34), true, true); } g.Freeze(); dc.DrawGeometry(null, p, g);
    }
    public override Brush InkOf(Part p, State s) => p switch
    {
        Part.Tip or Part.Toast => Brushes.White, Part.Badge => B(ButtonText), Part.Main => B(ButtonText), _ when s.Off => B(T.Faint), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), _ => B(T.Ink),
    };
    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other => new(17, 0, 17, 0), Part.Link => new(9, 0, 9, 0), Part.Choice => new(12, 0, 12, 0), Part.ChoiceFrame => new(3), Part.Chip => new(14, 0, 14, 0), Part.Nav => new(12, 0, 12, 0), Part.NavChild => new(36, 0, 12, 0), Part.Row => new(12, 0, 12, 0), Part.Line => new(12, 0, 12, 0), Part.Tile => new(12, 0, 12, 0), Part.MenuItem => new(12, 0, 12, 0), Part.Menu => new(6), Part.Field => new(10, 0, 10, 0), Part.Card => new(15), Part.Need => new(12, 8, 12, 8), Part.Well => new(12), Part.Tag => new(7, 0, 7, 0), Part.Badge => new(6, 0, 6, 0), Part.Tip => new(10, 6, 10, 6), Part.Dialog => new(24), Part.Toast => new(17, 0, 6, 0), _ => base.PadOf(p),
    };
    public override double HeightOf(Part p, bool small = false) => p switch
    {
        Part.Main or Part.Other or Part.Link or Part.ChoiceFrame or Part.Field or Part.Chip => 34 * Big, Part.Icon => 34, Part.Choice => 28 * Big, Part.Nav or Part.NavChild => 36 * Big, Part.Row => 38 * Big, Part.Line => 54 * Big, Part.MenuItem => 32 * Big, Part.Head => 28 * Big, Part.Tick or Part.Radio => 20, Part.Switch => 26, Part.Badge => 18, Part.Tag => 22 * Big, Part.Toast => 46 * Big, Part.Knob => 24, _ => base.HeightOf(p, small),
    };
    public override double KnobWidth => 24; public override double BarWidth => 12; public override double ThumbInset => 4; public override Thickness SignPad => new(10, 0, -4, 0);

    // MARK: Bars and charts

    internal void Bar(DrawingContext dc, Rect r, double f, Color fill, double? mark = null)
    {
        var c = r.Height / 2; Fill(dc, r, TrackC, radius: c); var w = r.Width * Math.Clamp(f, 0, 1); if (w > 0.5) { dc.PushClip(new RectangleGeometry(r, c, c)); Fill(dc, new Rect(r.X, r.Y, Math.Max(w, r.Height), r.Height), fill, radius: c); dc.Pop(); }
        if (mark is double k) Fill(dc, new Rect(Math.Round(r.X + r.Width * Math.Clamp(k, 0, 1)) - 1, r.Bottom + 2, 2, 3), T.Dim, radius: 1);
    }
    internal sealed class Gauge : FrameworkElement
    {
        readonly double f, tall; readonly Color fill; readonly double? mark; public Gauge(double f, Color fill, double tall = 8, double? mark = null) { this.f = f; this.fill = fill; this.tall = tall; this.mark = mark; Height = tall + (mark != null ? 10 : 0); VerticalAlignment = VerticalAlignment.Center; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc) => (Current as LinuxSkin)?.Bar(dc, new Rect(0, (ActualHeight - tall) / 2, ActualWidth, tall), f, fill, mark);
    }
    public override double MeterHeight => 18;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m) { var tall = m.Live ? 6 : 8; Bar(dc, new Rect(r.X, r.Y + (r.Height - tall) / 2, r.Width, tall), m.Fraction, m.Past ? T.Warn : Orange, m.Live ? null : m.Mark); }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Fill(dc, r, on ? Orange : TrackC, radius: 6);
    public override ChartPen Chart(string key) => new(key == "app" ? Vital("cpu") : Series(key), 2, key != "app");
    static readonly string[] blocks = { "cpu", "mem", "disk", "hot", "battery" };
    public override Color MapColor(int i, bool folder) => Tokens.Blend(T.Bg, Vital(blocks[i % 5]), folder ? T.Dark ? 0.55 : 0.32 : T.Dark ? 0.35 : 0.18);

    // MARK: The pen: orange whatever the bpm, because orange is this look's own color

    public override PulseStyle Pulse(PulseSize size) => new() { Width = 2, Speed = size is PulseSize.Big or PulseSize.Heart ? 150 : 95, Gap = size is PulseSize.Big or PulseSize.Heart ? 12 : 8, Old = 0.38, Flat = true, Fade = 0, Dot = 0, Base = size is PulseSize.Big or PulseSize.Heart ? 0.74 : 0.72, Top = 0.05, Color = _ => Orange };
    /// The pulse with a breath of its own color under it.
    internal FrameworkElement Trace(PulseLine line, double tall)
    {
        line.Height = tall; var at = PulseFor(tall > 100 ? PulseSize.Big : PulseSize.Tiny).Base; var wash = new LinearGradientBrush(Color.FromArgb(26, Orange.R, Orange.G, Orange.B), Color.FromArgb(8, Orange.R, Orange.G, Orange.B), 90); wash.Freeze(); return new Grid { Height = tall, ClipToBounds = true, Children = { new Border { Background = wash, Margin = new Thickness(0, tall * at, 0, 0) }, line } };
    }
}
