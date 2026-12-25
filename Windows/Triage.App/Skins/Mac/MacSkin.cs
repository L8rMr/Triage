using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// Macintosh, 1984 to 1991: black dots on white paper. Every command is in the menu bar, pages are windows on a patterned desktop, and
/// the pulse is ink on ruled paper. There is no gray, no hover, and nothing is ever drawn between two dots.
[Skin("mac1bit")]
public sealed partial class MacSkin : Skin
{
    // MARK: Type: 12 dots (Ward 9), 16 (Ward 12), 32 (Ward 24), and 64 (Ward 48), and never a size between

    static bool Big => Look.TextScale >= 1.15;
    /// Larger text: the small words become body words. The other sizes can only double, which wouldn't fit.
    static double Dots(double asked) => asked <= 12 ? Big ? 16 : 12 : asked < 23 ? 16 : asked < 40 ? 32 : 64;
    static readonly FontFamily ward9 = Kit.Font("Ward 9"), ward12 = Kit.Font("Ward 12"), ward24 = Kit.Font("Ward 24"), ward48 = Kit.Font("Ward 48"), wardMono = Kit.Font("Ward Mono 12", "Consolas");
    static FontFamily Face(double dots) => dots switch { <= 12 => ward9, <= 16 => ward12, <= 32 => ward24, _ => ward48 };

    // pages multiply by the text size a person picked; dots don't stretch, so it's divided out again
    public override double Size(double asked) => Dots(asked) / Look.TextScale;
    public override FontFamily Font => ward12;
    public override FontFamily TitleFont => ward24;
    public override FontFamily NumberFont => ward48;
    public override FontFamily SmallFont => Big ? ward12 : ward9;
    public override FontFamily Mono => wardMono;
    public override double ChartWord => Dots(11) / Look.TextScale;
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : FontWeights.Normal;
    public override FontWeight MenuWeight => FontWeights.Bold;
    public override double MenuMark => 16;
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Display;
    public override bool Smooth => false;
    public override bool OneBit => true;
    public override bool Animates => false;
    public override bool TakesColors => false;
    /// One dot is a whole number of the screen's pixels: 1 at 100% and 125%, 2 at 150% to 225%.
    public override double Zoom(double dpi) => Math.Max(1, Math.Round(dpi, MidpointRounding.AwayFromZero)) / dpi;
    public override WindowShape Shape => new(Round: false, Shadow: true, MinWidth: Math.Max(900, Math.Ceiling(760 * Zoom(Dpi))));

    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var d = mono ? 16 : Dots(asked);
        var t = new TextBlock
        {
            Text = text, FontSize = d, FontFamily = mono ? wardMono : Face(d), FontWeight = d >= 32 ? FontWeights.Bold : Weight(weight), Foreground = Brushes.Black, TextTrimming = TextTrimming.CharacterEllipsis,
            HorizontalAlignment = HorizontalAlignment.Left, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
        };
        t.LineHeight = d == 12 ? wrap ? 14 : 12 : d == 16 ? wrap ? 18 : 16 : d;
        return t;
    }
    static TextBlock Bold(string text) => Ui.T(text, 13, FontWeights.Bold);
    static TextBlock Small(string text, bool bold = false) => Ui.T(text, 11, bold ? FontWeights.Bold : null);

    protected override void Prepare()
    {
        T.Dim = T.Faint = T.Edge = T.Line = T.LineUp = T.Ink = T.Accent = T.Good = T.Busy = T.Warn = T.Selection = T.WindowEdge = Colors.Black;
        T.Bg = T.Surface = T.Sidebar = T.Field = T.Track = T.TrackUp = T.Hover = T.SelectionInk = T.AccentInk = T.WarnInk = Colors.White;
        T.Shade = T.Shadow = Colors.Transparent; T.Radius = 0; T.Pad = 18;
    }
    public override Color Beat(double bpm) => Colors.Black;
    public override Color Series(string key) => Colors.Black;
    public override Brush Shade => Brushes.Transparent;

    // MARK: Icons: 16 dots in a line of text, 32 on their own

    public override double IconSize(double asked) => asked < 24 ? 16 : asked < 64 ? 32 : 64;
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        var size = IconSize(asked);
        if (Kit.Name(symbol) is { } n) return new KitIcon(n, size);      // black, or white on black, with the words around it
        return new TextBlock { Text = Glyph.Of(symbol), FontFamily = Look.Icons, FontSize = size == 16 ? 14 : size - 6, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, IsHitTestVisible = false };
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        var name = dir ? path.Length <= 3 ? "storage" : "folder" : kind switch
        {
            "Image" or "Picture" => "picture", "Video" or "Movie" => "video", "Audio" or "Sound" => "music", "PDF document" or "PDF" => "pdf", "Archive" => "archive", "Spreadsheet" => "sheet", "Program" or "Installer" => "installer", _ => "document",
        };
        return new KitIcon(name, IconSize(size));
    }
    /// An app is a small window with its first letter in it.
    public override FrameworkElement AppIcon(string? path, string name, double size) => new AppWindow(name.Length > 0 ? name[..1].ToUpperInvariant() : "?");
    sealed class AppWindow : FrameworkElement
    {
        readonly string letter;
        public AppWindow(string letter) { this.letter = letter; Width = Height = 16; SnapsToDevicePixels = true; VerticalAlignment = VerticalAlignment.Center; }
        protected override void OnRender(DrawingContext dc)
        {
            Ink.Frame(dc, new Rect(0, 1, 15, 14), Brushes.White); Ink.Box(dc, 0, 1, 15, 3, Brushes.Black);
            var t = new FormattedText(letter, System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(ward9, FontStyles.Normal, FontWeights.Bold, FontStretches.Normal), 12, Brushes.Black, null, TextFormattingMode.Display, 1);
            dc.DrawText(t, new Point(Math.Round((15 - t.Width) / 2), 4));
        }
    }

    // MARK: Painting

    public override double Corner(Part p) => 0;
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        r = new Rect(Math.Round(r.X), Math.Round(r.Y), Math.Round(r.Width), Math.Round(r.Height));
        if (r.Width < 2 || r.Height < 2) return; if (part == Part.Search) part = Part.Field;
        Rect Mid(double w, double h) => new(r.X + Math.Floor((r.Width - w) / 2), r.Y + Math.Floor((r.Height - h) / 2), w, h);
        Rect Shadowed() { var a = new Rect(r.X, r.Y, r.Width - 1, r.Height - 1); Ink.Shadow(dc, a); return a; }
        switch (part)
        {
            case Part.Main or Part.Other or Part.Chip:
                if (s.Off) { Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.White); Ink.DottedFrame(dc, r, 3); } else Ink.Button(dc, r, s.Down || s.On);
                break;
            case Part.Icon or Part.Choice:
                if (s.Off) { Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.White); Ink.DottedFrame(dc, r); } else Ink.Frame(dc, r, s.On || s.Down ? Brushes.Black : Brushes.White);
                break;
            case Part.Nav or Part.NavChild or Part.Row or Part.Head: if (s.On || s.Down && part != Part.Row) Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.Black); break;
            case Part.MenuItem: if (s.Hover || s.On || s.Down) Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.Black); break;
            case Part.MenuLine: for (var x = r.X; x < r.Right; x += 2) Ink.Box(dc, x, r.Y + Math.Floor(r.Height / 2), 1, 1, Brushes.Black); break;
            case Part.Tick or Part.Switch:
                var t = Mid(12, 12);
                if (s.Off) { Ink.Box(dc, t.X, t.Y, 12, 12, Brushes.White); Ink.DottedFrame(dc, t); } else Ink.Frame(dc, t, Brushes.White, s.Down ? 2 : 1);
                if (s.On) Ink.Art(dc, "x", t.X + 1, t.Y + 1); else if (s.Partial) Ink.Box(dc, t.X + 3, t.Y + 5, 6, 2, Brushes.Black);
                break;
            case Part.Radio:
                var o = Mid(12, 12); if (s.Off) Ink.DottedFrame(dc, o, 2); else { Ink.Art(dc, "ring", o.X, o.Y); if (s.Down) Ink.Art(dc, "ring", o.X, o.Y + 1); }
                if (s.On) Ink.Art(dc, "dot", o.X + 3, o.Y + 3);
                break;
            case Part.Field: if (s.Off) { Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.White); Ink.DottedFrame(dc, r); } else Ink.Frame(dc, r, Brushes.White); return;
            case Part.Popup:
                if (s.Off) { Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.White); Ink.DottedFrame(dc, r); } else Ink.Frame(dc, Shadowed(), Brushes.White);
                break;
            case Part.Menu or Part.Tip or Part.Toast: Ink.Frame(dc, Shadowed(), Brushes.White); break;
            case Part.Dialog: Dialog(dc, r); break;
            case Part.Card or Part.Well or Part.Code or Part.Tag or Part.Window or Part.Panel: Ink.Frame(dc, r, Brushes.White); break;
            case Part.Badge: Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.Black); break;
            case Part.Page or Part.Side: Ink.Box(dc, r.X, r.Y, r.Width, r.Height, Brushes.White); if (part == Part.Side) Ink.Box(dc, r.Right - 1, r.Y, 1, r.Height, Brushes.Black); break;
            case Part.Knob: var k = Mid(12, 16); Ink.Frame(dc, k, s.Down ? Brushes.Black : Brushes.White); Ink.Box(dc, k.X + 5, k.Y + 4, 2, 8, s.Down ? Brushes.White : Brushes.Black); break;
            case Part.Caption or Part.CaptionClose:      // the close and zoom boxes of a title bar; On is the zoom box
                var c = Mid(11, 11); Ink.Box(dc, c.X - 1, c.Y, 13, 11, Brushes.White); Ink.Frame(dc, c, s.Down ? Brushes.Black : Brushes.White);
                if (s.On && !s.Down) Ink.Frame(dc, new Rect(c.X, c.Y, 7, 7), null);
                break;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }
    /// One black, one white, two black.
    static void Dialog(DrawingContext dc, Rect r) { Ink.Frame(dc, r, Brushes.White); Ink.Frame(dc, new Rect(r.X + 2, r.Y + 2, r.Width - 4, r.Height - 4), null, 2); }

    /// Two dots thick, two dots away; inside where a neighbor is.
    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Nav or Part.NavChild or Part.Row or Part.Line or Part.MenuItem or Part.Choice or Part.Head or Part.Icon ? 0 : 4;
        Ink.Frame(dc, new Rect(r.X - o, r.Y - o, r.Width + 2 * o, r.Height + 2 * o), null, 2);
    }

    public override Brush InkOf(Part part, State s) => !s.Off && part switch
    {
        Part.Main or Part.Other or Part.Chip or Part.Icon or Part.Choice or Part.Nav or Part.NavChild or Part.Head or Part.Tile => s.On || s.Down,
        Part.MenuItem => s.Hover || s.On || s.Down, Part.Row => s.On, Part.Badge => true, _ => false,
    } ? Brushes.White : Brushes.Black;

    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other or Part.Chip => new(10, 0, 10, 0), Part.Link => new(0), Part.Choice => new(8, 0, 8, 0), Part.ChoiceFrame => new(0), Part.Nav or Part.NavChild or Part.Row => new(10, 0, 10, 0),
        Part.Menu => new(1, 1, 2, 2), Part.MenuItem => new(6, 0, 10, 0), Part.MenuLine => new(0), Part.Field => new(4, 0, 4, 0), Part.Popup => new(10, 0, 6, 0), Part.Tag => new(4, 0, 4, 0), Part.Badge => new(4, 0, 3, 0),
        Part.Tip => new(8, 5, 9, 6), Part.Card => new(10), Part.Need => new(0), Part.Well => new(8), Part.Code => new(8, 6, 8, 6), Part.Dialog => new(23, 20, 23, 23), Part.Toast => new(18, 0, 14, 0), Part.Panel => new(0), _ => new(0),
    };
    public override double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Main or Part.Other or Part.Chip or Part.Icon or Part.Choice or Part.ChoiceFrame or Part.Link => 20, Part.Field => 22, Part.Popup => 20, Part.Nav or Part.NavChild => 24, Part.Row => 22, Part.Line => 46,
        Part.MenuItem => 16, Part.MenuLine => 16, Part.Head => 20, Part.Tick or Part.Radio => 12, Part.Switch => 20, Part.Badge => 12, Part.Tag => 16, Part.Toast => 44, Part.Knob => 16, _ => double.NaN,
    };

    // MARK: Bars and charts

    public override double MeterHeight => 14;
    public override double KnobWidth => 12;
    public override double BarWidth => 15;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        r = new Rect(Math.Round(r.X), Math.Round(r.Y), Math.Round(r.Width), Math.Round(r.Height));
        if (m.Slider) { var y = r.Y + Math.Floor((r.Height - 6) / 2); Ink.Frame(dc, new Rect(r.X, y, r.Width, 6), Ink.Light); return; }
        Ink.Frame(dc, r, Brushes.White);
        var w = Math.Round(r.Width * Math.Clamp(m.Fraction, 0, 1)); if (m.Fraction > 0) w = Math.Clamp(w, 3, r.Width - 1);
        if (w > 1) { Ink.Box(dc, r.X + 1, r.Y + 1, w - 1, r.Height - 2, m.Past ? Brushes.Black : m.Live ? Ink.Dark : Ink.Medium); if (w < r.Width - 1) Ink.Box(dc, r.X + w, r.Y, 1, r.Height, Brushes.Black); }
        if (m.Mark is double k) PaintMark(dc, r, k);
    }
    /// Where Triage speaks up: a black line across the bar with white on either side.
    internal static void PaintMark(DrawingContext dc, Rect r, double at)
    {
        var x = Math.Clamp(Math.Round(r.X + r.Width * Math.Clamp(at, 0, 1)), r.X + 3, r.Right - 5); Ink.Box(dc, x - 1, r.Y + 1, 4, r.Height - 2, Brushes.White); Ink.Box(dc, x, r.Y, 2, r.Height, Brushes.Black);
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Ink.Frame(dc, new Rect(Math.Round(r.X), Math.Round(r.Y), Math.Round(r.Width), Math.Round(r.Height)), on ? Brushes.Black : Ink.Medium);

    public override ChartPen Chart(string key) => new(Colors.Black, 1, false, false, false);
    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) => new MacTrace(values, max) { Height = key == "app" ? 14 : Math.Round(height) };
    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels)
    {
        var top = key == "heart" ? Math.Max(120, max ?? 0) : max ?? Math.Max(1, pts.Select(p => p.v).DefaultIfEmpty(1).Max());
        return new MacBars(pts, top, key == "heart", key == "heart" ? new[] { 60.0, 120 } : new[] { top / 2, top }, labels, null) { Height = Math.Round(height) };
    }
    public override FrameworkElement BarChart(IReadOnlyList<(string label, double value)> data, string key, double height)
    {
        var top = Math.Max(1e-9, data.Select(d => d.value).DefaultIfEmpty(1).Max());
        return new MacBars(data.Select((d, i) => ((double)i, d.value)).ToList(), top, false, Array.Empty<double>(), data.Select(d => d.label).ToArray(), data.Count) { Height = height };
    }
    /// The Disk Map: five patterns, each name in a white box.
    public override bool PaintMapBox(DrawingContext dc, Rect r, int i, bool folder, bool hot, string name, string size)
    {
        r = new Rect(Math.Round(r.X), Math.Round(r.Y), Math.Round(r.Right) - Math.Round(r.X), Math.Round(r.Bottom) - Math.Round(r.Y)); if (r.Width < 2 || r.Height < 2) return true;
        var fill = !folder ? Brushes.White : (i % 5) switch { 0 => Ink.Medium, 1 => Ink.Light, 2 => Ink.Slanted, 3 => Ink.Dark, _ => Brushes.White };
        Ink.Frame(dc, r, fill, hot ? 3 : 1); if (r.Width < 44 || r.Height < 24) return true;
        FormattedText F(string t, FontFamily f, double d, FontWeight w) => new(t, System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(f, FontStyles.Normal, w, FontStretches.Normal), d, Brushes.Black, null, TextFormattingMode.Display, 1) { MaxTextWidth = r.Width - 14, MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis };
        var a = F(name, ward12, 16, FontWeights.Bold); var b = r.Height > 48 ? F(size, SmallFont, Dots(11), FontWeights.Normal) : null;
        Ink.Box(dc, r.X + 4, r.Y + 4, Math.Ceiling(Math.Max(a.Width, b?.Width ?? 0)) + 6, b == null ? 17 : 19 + Dots(11), Brushes.White);
        dc.DrawText(a, new Point(r.X + 7, r.Y + 4)); if (b != null) dc.DrawText(b, new Point(r.X + 7, r.Y + 21));
        return true;
    }

    // MARK: The pulse: ink on ruled paper. The old line comes back dot by dot.

    public override PulseStyle Pulse(PulseSize size)
    {
        var s = new PulseStyle { Pixel = 1, Pen = 2, Old = 1, Fade = 0, Glow = 0, Color = _ => Colors.Black };
        return size switch
        {
            PulseSize.Heart => s with { Speed = 180, Gap = 30, Dither = 60, Head = 4, Base = 0.667, Top = 0.117, Back = Ink.Paper(8) },
            PulseSize.Panel => s with { Speed = 60, Gap = 12, Dither = 20, Head = 2, Base = 0.71, Top = 0.12, Back = Ink.Paper(6) },
            PulseSize.Tiny => s with { Speed = 40, Pen = 1, Gap = 4, Head = -1, Base = 0.667, Top = 0.11, Color = b => BpmWord.Level(b) == 2 ? Colors.White : Colors.Black },
            _ => s with { Speed = 120, Gap = 22, Dither = 44, Head = 3, Base = 0.662, Top = 0.135, Back = Ink.Paper(8) },
        };
    }
}

/// A line of recent values, one dot thick, a dot for every dot across.
sealed class MacTrace : FrameworkElement
{
    readonly IReadOnlyList<double> values; readonly double max;
    public MacTrace(IReadOnlyList<double> values, double max) { this.values = values; this.max = max > 0 ? max : Math.Max(1, values.DefaultIfEmpty(1).Max()); SnapsToDevicePixels = true; }
    protected override void OnRender(DrawingContext dc)
    {
        var w = (int)ActualWidth; var h = ActualHeight; if (values.Count < 2 || w < 4 || h < 4) return;
        double? was = null;
        for (var x = 0; x < w; x++)
        {
            var at = x / (double)(w - 1) * (values.Count - 1); var i = (int)at; var v = values[i] + (values[Math.Min(i + 1, values.Count - 1)] - values[i]) * (at - i);
            var y = Math.Round((h - 1) * (1 - Math.Clamp(v / max, 0, 1))); var top = was is double q ? Math.Min(q, y) : y; var bottom = was is double z ? Math.Max(z, y) : y;
            Ink.Box(dc, x, top, 1, bottom - top + 1, Brushes.Black); was = y;
        }
    }
}

/// Bars from zero, with dotted lines and their numbers. For the heart: gray is Calm, black is Busy, and slanted is Working hard.
sealed class MacBars : FrameworkElement
{
    readonly IReadOnlyList<(double t, double v)> pts; readonly double top; readonly bool heart; readonly double[] lines; readonly string[]? labels; readonly int? count; readonly bool words;
    public MacBars(IReadOnlyList<(double t, double v)> pts, double top, bool heart, double[] lines, string[]? labels, int? count, bool words = false)
    {
        this.pts = pts; this.top = top; this.heart = heart; this.lines = lines; this.labels = labels; this.count = count; this.words = words; SnapsToDevicePixels = true;
        AutomationProperties.SetName(this, heart ? "Heart rate over time" : "Chart");
    }
    protected override void OnRender(DrawingContext dc)
    {
        double left = lines.Length > 0 ? 26 : 0, w = Math.Floor(ActualWidth) - left - 1, foot = (labels != null || words ? 18 : 1) + (words && heart ? 18 : 0), h = Math.Floor(ActualHeight) - foot; if (w < 30 || h < 10 || pts.Count == 0) return;
        double Y(double v) => h - Math.Round(Math.Clamp(v / top, 0, 1) * (h - 6));
        foreach (var l in lines) { for (var x = left; x < left + w; x += 2) Ink.Box(dc, x, Y(l), 1, 1, Brushes.Black); ChartWords.Draw(dc, $"{l:0}", left - 6, Y(l) - 6, 1, Brushes.Black); }
        var n = count ?? Math.Clamp((int)(w / 13), 8, 60); var step = Math.Floor(w / n); double t0 = pts[0].t, t1 = pts[^1].t; var best = new double[n];
        if (count != null) for (var i = 0; i < n && i < pts.Count; i++) best[i] = pts[i].v;
        else foreach (var (t, v) in pts) { var i = Math.Clamp((int)((t - t0) / Math.Max(1e-9, t1 - t0) * n), 0, n - 1); best[i] = Math.Max(best[i], v); }
        for (var i = 0; i < n; i++)
        {
            if (best[i] <= 0) continue; var y = Y(best[i]); var level = heart ? BpmWord.Level(best[i]) : 0;
            Ink.Frame(dc, new Rect(left + i * step, y, step - 2, h - y + 1), level switch { 0 => Ink.Medium, 1 => Brushes.Black, _ => Ink.Slanted });
        }
        Ink.Box(dc, left, h, n * step - 2, 1, Brushes.Black);
        if (labels != null) for (var i = 0; i < labels.Length; i++)
        {
            var k = count != null ? 0 : labels.Length == 1 ? 0 : i / (double)(labels.Length - 1);
            ChartWords.Draw(dc, labels[i], count != null ? words ? left + i * step + (i == labels.Length - 1 ? step - 2 : 0) : left + i * step + step / 2 - 1 : Math.Round(left + (n * step - 2) * k), h + 4, count != null ? words ? i == labels.Length - 1 ? 1 : 0 : 0.5 : i == 0 ? 0 : i == labels.Length - 1 ? 1 : 0.5, Brushes.Black);
        }
        if (!words || !heart) return;
        var at = left; foreach (var (level, word) in new[] { (0, "Calm"), (1, "Busy"), (2, "Working hard") })
            if (best.Any(b => b > 0 && BpmWord.Level(b) == level)) { Ink.Frame(dc, new Rect(at, h + 24, 12, 12), level switch { 0 => Ink.Medium, 1 => Brushes.Black, _ => Ink.Slanted }); at += 18 + Math.Ceiling(ChartWords.Draw(dc, word, at + 18, h + 24, 0, Brushes.Black)) + 24; }
    }
}
