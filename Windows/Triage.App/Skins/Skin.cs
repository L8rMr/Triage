using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Puts a skin class to work for these theme ids. That's the whole registration: one file per skin, no list to edit.
[AttributeUsage(AttributeTargets.Class)]
public sealed class SkinAttribute : Attribute { public readonly string[] Ids; public SkinAttribute(params string[] ids) => Ids = ids; }

/// Everything a skin can be asked to paint. Things you press come with a State; surfaces are painted once.
public enum Part
{
    // pressed
    Main, Other, Link, Icon, Choice, Nav, NavChild, Chip, Tile, Act, Tick, Radio, Switch, Head, Row, Line, MenuItem, Thumb, Knob, Caption, CaptionClose,
    // surfaces
    Page, Side, Card, Need, Well, Menu, Dialog, Toast, Tip, Tag, Badge, Field, ChoiceFrame, Window, Panel, Code,
    /// The face of a drop-down (a field, unless the skin draws it another way) and the line between groups in a menu.
    Popup, MenuLine,
    /// The face of a field with a small picture at its start (a search or a filter). A plain field, unless the skin draws it another way.
    Search,
}

public readonly record struct State(bool Hover = false, bool Down = false, bool On = false, bool Focus = false, bool Off = false, bool Partial = false, bool Alt = false, bool Inactive = false);

/// How the heart line is drawn. The timing and the shape are the same in every theme (Kit/Pulse.cs); this is only the pen.
public sealed record PulseStyle
{
    public double Width = 2, Speed = 165, Gap = 30, Old = 0.45, Glow, Base = 0.8, Top = 0.06, Fade = 16, Dot = 1.5;
    /// The size of one dot in a theme drawn in dots: the line is snapped to them. 0: a smooth line.
    public double Pixel;
    /// Only in a theme drawn in dots. Pen: how many dots thick the line is. Head: a round pen point, this many dots from its middle (0: a
    /// square, -1: none). Dither: past the gap the old line comes back dot by dot over this length, never gray.
    public int Pen = 1, Head; public double Dither;
    /// The last pass is one even shade (Old) instead of fading with age.
    public bool Flat;
    /// The dot at the head, when it isn't the line's own color.
    public Color? DotColor;
    public Func<double, Color> Color = _ => Colors.LimeGreen;      // by bpm
    public Brush? Grid; public double GridStep;                    // 0: a square is a fifth of a second, as on real paper
    public Brush? Back;
    /// The line fades toward this color instead of turning see-through, so a grid under it doesn't show.
    public Color? Over;
    /// How strong each of the glow's three rings is.
    public double GlowInk = 0.10;
}
public enum PulseSize { Big, Heart, Rule, Panel, Tiny }

/// One of a theme's extras (Settings, Appearance, Extras). Never the only way to do something, and always possible to turn off.
public sealed record Extra(string Id, string Title, string About, bool Default = true);

/// A look: the shell, how every piece is drawn, and how Home is arranged. Pages say what they are made of (Ui.*) and never ask
/// which theme is on; the skin draws it. Everything here has a plain default, so a skin overrides only what its era needs.
/// A new skin is one file: a class with [Skin("its id")] in this folder.
public abstract partial class Skin
{
    // MARK: Which one is on

    static readonly Lazy<Dictionary<string, Type>> types = new(() =>
    {
        var o = new Dictionary<string, Type>();
        foreach (var t in typeof(Skin).Assembly.GetTypes().Where(t => !t.IsAbstract && typeof(Skin).IsAssignableFrom(t)))
            foreach (var id in t.GetCustomAttribute<SkinAttribute>()?.Ids ?? Array.Empty<string>()) o[id] = t;
        return o;
    });
    static Skin? current;

    public static Skin Current => current ??= Make(Look.Theme.Id);

    /// A skin of any theme, for the pictures in Settings. Only Current is ever attached.
    public static Skin Make(string id)
    {
        var s = types.Value.TryGetValue(id, out var t) ? (Skin)Activator.CreateInstance(t)! : new ClassicSkin();
        s.Id = id;
        s.T = Tokens.Load(id, Look.DarkFor(id));
        return s;
    }

    /// After a change of theme, mode, color, or text size.
    internal static void Renew()
    {
        var was = current;
        current = null;
        if (was != null && (was.Id != Look.Theme.Id || was.attached)) was.TurnOff();
        Current.Prepare();
        Styles.Apply(Current);
        Current.TurnOn();
    }

    bool attached;
    void TurnOn() { if (attached) return; attached = true; try { Attach(); } catch (Exception e) { Store.Trouble($"starting the {Id} look", e); } }
    void TurnOff() { if (!attached) return; attached = false; try { Detach(); } catch { } }

    public string Id { get; private set; } = "vitalos";
    /// The colors and measures from Themes/<id>/theme.json, for the mode that's on.
    public Tokens T { get; private set; } = null!;
    /// Once, before anything is drawn: change tokens here.
    protected virtual void Prepare() { }
    /// This look is on now / isn't any more: start and stop anything an extra runs (a shortcut, a timer).
    protected virtual void Attach() { }
    protected virtual void Detach() { }

    // MARK: Brushes, and what a person picked in Settings

    static readonly Dictionary<Color, SolidColorBrush> brushes = new();
    public static SolidColorBrush B(Color c) { lock (brushes) { if (!brushes.TryGetValue(c, out var b)) { if (brushes.Count > 4000) brushes.Clear(); b = new SolidColorBrush(c); b.Freeze(); brushes[c] = b; } return b; } }
    public static SolidColorBrush B(Color c, double a) => B(Color.FromArgb((byte)(c.A * a), c.R, c.G, c.B));
    public Color More(string key, Color or) => T.More.TryGetValue(key, out var c) ? c : or;

    /// Settings, Appearance: custom colors. A strict palette (one bit, say) says no, and Settings hides the choice.
    public virtual bool TakesColors => true;
    /// The accent for icons, links, and chart lines; then for buttons and switches; then the chosen segment (null: the theme's own).
    public Color Accent => TakesColors ? Look.Custom("theme.highlightColor") ?? Look.Custom("theme.accent") ?? T.Accent : T.Accent;
    public Color ButtonFill => TakesColors ? Look.Custom("theme.buttonColor") ?? Look.Custom("theme.accent") ?? T.Accent : T.Accent;
    public Color ButtonText => ButtonFill == T.Accent ? T.AccentInk : Tokens.On(ButtonFill);
    public Color? ChoiceFill => TakesColors ? Look.Custom("theme.choiceColor") ?? Look.Custom("theme.accent") : null;

    /// Calm, Busy, Working hard: the line's color, and the word's where a theme colors it.
    public virtual Color Beat(double bpm) => BpmWord.Level(bpm) switch { 0 => T.Good == T.Accent ? Accent : T.Good, 1 => T.Busy, _ => T.Warn };
    /// A chart that isn't the heart: "cpu", "mem", "net", "time", "disk". Readings are plain ink unless a theme colors them.
    public virtual Color Series(string key) => T.Dim;

    // MARK: Type

    public virtual FontFamily Font => Kit.Font(T.FBody);
    public virtual FontFamily TitleFont => Kit.Font(T.FTitle is null or "system" ? T.FBody is null or "system" ? "system-title" : T.FBody : T.FTitle);
    public virtual FontFamily Mono => Kit.Font(T.FMono ?? "system-mono", "Consolas");
    public virtual FontFamily NumberFont => T.FNumber is null or "system" ? TitleFont : Kit.Font(T.FNumber);
    /// A text size a page asks for, as this theme's nearest one. Pages ask in the old scale (9 to 30); a theme has only a few sizes.
    public virtual double Size(double asked) => asked switch
    {
        <= 12 => T.Small, < 15 => T.Body, < 18 => T.H2, < 23 => T.Title, <= 30 => Math.Min(T.H1, 28), _ => T.H1,
    };
    public virtual FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.SemiBold : asked;
    /// Line height for a size; NaN for the font's own.
    public virtual double Leading(double size) => double.NaN;
    /// Crisp whole-pixel letters at 100%, smooth ones above. Pixel themes return Display always.
    public virtual TextFormattingMode Formatting(double dpi) => dpi < 1.25 ? TextFormattingMode.Display : TextFormattingMode.Ideal;
    public virtual bool Smooth => T.Pixel == 0;
    /// The font of small words where only one can be asked for: tips, charts, and hints.
    public virtual FontFamily SmallFont => Font;
    /// How much bigger or smaller the whole window is drawn than Windows asks for, so a theme made of dots can keep each dot a whole
    /// number of the screen's own pixels (at 125% or 150%).
    public virtual double Zoom(double dpi) => 1;
    internal double ZoomNow => Zoom(Dpi);
    internal static double Dpi => TriageApplication.Current?.Main is { } w ? VisualTreeHelper.GetDpi(w).DpiScaleX : 1;
    /// Black and white only: icons swap the two when the words around them are white.
    public virtual bool OneBit => false;
    /// Fades and slides: off with Reduce motion, and in themes from before they existed.
    public virtual bool Animates => !Look.ReduceMotion && !Demo.On;

    /// A line of text. `color` null: this theme's ink.
    public virtual TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var size = Size(asked);
        var t = new TextBlock
        {
            Text = text, FontSize = size * Look.TextScale, FontWeight = Weight(weight), Foreground = color ?? B(T.Ink), TextTrimming = TextTrimming.CharacterEllipsis,
            FontFamily = mono ? Mono : asked >= 23 ? TitleFont : Font, HorizontalAlignment = HorizontalAlignment.Left, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap,
        };
        if (Leading(size) is var l && !double.IsNaN(l)) { t.LineHeight = l * Look.TextScale; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; }
        return t;
    }

    // MARK: Icons

    /// The size an icon is drawn at for the size a page asks (the old scale: 9 to 30).
    public virtual double IconSize(double asked) => asked <= 11 ? 16 : asked <= 13 ? 18 : asked <= 18 ? 20 : asked;

    /// `symbol`: a kit name, a tool id, or one of the core's symbol names. `brush` null: the text color around it.
    public virtual FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        var size = IconSize(asked);
        if (Kit.Name(symbol) is { } n) { var i = new KitIcon(n, size, on); if (brush != null) i.Foreground = brush; return i; }
        var t = new TextBlock { Text = Glyph.Of(symbol), FontFamily = Look.Icons, FontSize = size * 0.8, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, IsHitTestVisible = false };
        if (brush != null) t.Foreground = brush;
        return t;
    }

    /// A file or folder. Folders and everyday kinds get the theme's own picture; programs and shortcuts keep the one they carry.
    public virtual FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        if (!dir && kind is "Program" or "Shortcut" or "Steam game" or "Epic Games game" or "GOG game" or "Battle.net game" && Thumbs.Icon(path, 32) is { } own) return new Image { Source = own, Width = size, Height = size };
        var name = dir ? path.Length <= 3 ? "storage" : "folder" : kind switch
        {
            "Image" or "Picture" => "picture", "Video" or "Movie" => "video", "Audio" or "Sound" => "music", "PDF document" or "PDF" => "pdf", "Archive" => "archive", "Spreadsheet" => "sheet", "Program" or "Installer" => "installer", _ => "document",
        };
        return new KitIcon(name, size, dir) { Foreground = B(dir ? Accent : T.Dim) };
    }

    /// An app: its own icon, or its first letter in a ring when it has none.
    public virtual FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } i) return new Image { Source = i, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new Border
        {
            Width = size, Height = size, CornerRadius = new CornerRadius(size / 2), BorderBrush = B(T.Edge), BorderThickness = new Thickness(1), VerticalAlignment = VerticalAlignment.Center,
            Child = new TextBlock { Text = name.Length > 0 ? name[..1].ToUpperInvariant() : "?", FontFamily = Font, FontSize = size * 0.46, FontWeight = FontWeights.SemiBold, Foreground = B(T.Dim), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center },
        };
    }

    // MARK: The heart line

    readonly Dictionary<PulseSize, PulseStyle> pens = new();
    internal PulseStyle PulseFor(PulseSize size) => pens.TryGetValue(size, out var p) ? p : pens[size] = Pulse(size);
    public virtual PulseStyle Pulse(PulseSize size)
    {
        double N(string k, double d) => T.Json is { } j && j.TryGetProperty("pulse", out var p) && p.TryGetProperty(k, out var v) && v.ValueKind == System.Text.Json.JsonValueKind.Number ? v.GetDouble() : d;
        string? S(string k) => T.Json is { } j && j.TryGetProperty("pulse", out var p) && p.TryGetProperty(k, out var v) && v.ValueKind == System.Text.Json.JsonValueKind.String ? v.GetString() : null;
        Color? Named(string? s) => s == null ? null : Kit.Hex(s) ?? (T.More.TryGetValue(s, out var c) ? c : null);
        var big = size is PulseSize.Big or PulseSize.Heart; var w = N("width", 2);
        var own = Named(S("color"));
        return new PulseStyle
        {
            Width = big ? w : size == PulseSize.Panel ? Math.Min(w, 2) : Math.Max(1, w * 0.78), Speed = big ? 165 : size == PulseSize.Tiny ? 60 : 110, Gap = big ? N("gap", 30) : Math.Min(20, N("gap", 20)), Old = N("old", 0.45), Glow = N("glow", 0),
            Base = big ? 0.8 : 0.82, Pixel = T.Pixel, Color = b => BpmWord.Level(b) == 0 && own is { } c && c != T.Accent ? c : Beat(b), Grid = size == PulseSize.Heart ? B(Named(S("grid")) ?? T.Line) : null,
        };
    }

    // MARK: Painting

    protected static Pen P(Color c, double w = 1) { var p = new Pen(B(c), w); p.Freeze(); return p; }
    protected static void Fill(DrawingContext dc, Rect r, Color? fill, Color? edge = null, double radius = 0, double width = 1)
    {
        radius = Math.Min(radius, Math.Min(r.Width, r.Height) / 2);
        if (edge is { } e) { var h = width / 2; dc.DrawRoundedRectangle(fill is { } f ? B(f) : null, P(e, width), new Rect(r.X + h, r.Y + h, Math.Max(0, r.Width - width), Math.Max(0, r.Height - width)), Math.Max(0, radius - h), Math.Max(0, radius - h)); }
        else if (fill is { } f) dc.DrawRoundedRectangle(B(f), null, r, radius, radius);
    }

    /// The corner of a part. Half the height or more makes a pill.
    public virtual double Corner(Part p) => p switch
    {
        Part.Popup or Part.Search => Corner(Part.Field),
        Part.Main or Part.Other or Part.Choice or Part.ChoiceFrame or Part.Field or Part.Icon or Part.Chip or Part.Switch or Part.Radio or Part.Badge or Part.Tag or Part.Toast => T.Radius >= 4 ? 99 : T.Radius,
        Part.Tick => Math.Min(5, T.Radius), Part.NavChild or Part.Tip => Math.Min(7, T.Radius), Part.Menu => T.Radius * 1.5, Part.Card or Part.Need or Part.Well or Part.Panel => T.Radius * 1.75, Part.Dialog => T.Radius * 2, _ => T.Radius,
    };

    /// Paints a part's background and edges. The words on top are colored by InkOf.
    public virtual void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (part is Part.Popup or Part.Search) { Paint(dc, Part.Field, r, s); return; }
        var c = Corner(part);
        switch (part)
        {
            case Part.MenuLine: Fill(dc, new Rect(r.X, r.Y + Math.Floor(r.Height / 2), r.Width, 1), T.LineUp); return;
            case Part.Main: Fill(dc, r, s.Off ? T.Track : s.Down ? Tokens.Blend(ButtonFill, Colors.Black, 0.2) : s.Hover ? Tokens.Blend(ButtonFill, T.Ink, 0.1) : ButtonFill, radius: c); break;
            case Part.Other: Fill(dc, r, s.Down || s.On ? T.Selection : s.Hover ? T.Hover : Colors.Transparent, s.Off ? T.Track : T.Edge, c); break;
            case Part.Icon: Fill(dc, r, s.On || s.Down ? T.Selection : s.Hover ? T.Hover : Colors.Transparent, radius: c); break;
            case Part.Choice: Fill(dc, r, s.On ? ChoiceFill ?? T.Selection : Colors.Transparent, radius: c); break;
            case Part.ChoiceFrame: Fill(dc, r, null, T.Edge, c); break;
            case Part.Nav or Part.NavChild or Part.MenuItem: Fill(dc, r, s.On ? T.Selection : s.Hover ? part == Part.MenuItem ? T.Selection : T.Hover : Colors.Transparent, radius: c); break;
            case Part.Row: Fill(dc, r, s.On ? T.Selection : s.Hover ? T.Hover : s.Alt ? Color.FromArgb(140, T.Hover.R, T.Hover.G, T.Hover.B) : Colors.Transparent, radius: c); break;
            case Part.Line or Part.Tile or Part.Act: Fill(dc, s.Hover && part != Part.Act ? new Rect(r.X - 12, r.Y, r.Width + 24, r.Height) : r, s.Down ? T.Selection : s.Hover ? T.Hover : Colors.Transparent, radius: part == Part.Line ? 0 : c); break;
            case Part.Chip: Fill(dc, r, s.On ? T.Selection : s.Hover ? T.Hover : Colors.Transparent, T.Edge, c); break;
            case Part.Tick:
                if (s.On || s.Partial) { Fill(dc, r, s.Off ? T.Track : ButtonFill, radius: c); Check(dc, r, s.Partial, s.Off ? T.Faint : ButtonText); }
                else Fill(dc, r, null, s.Off ? T.Track : s.Hover ? T.Dim : T.Edge, c, 1.5);
                break;
            case Part.Radio:
                if (s.On) Fill(dc, r, null, s.Off ? T.Track : ButtonFill, c, r.Width * 0.3); else Fill(dc, r, null, s.Off ? T.Track : s.Hover ? T.Dim : T.Edge, c, 1.5);
                break;
            case Part.Switch:
                var k = r.Height - 8;
                if (s.On) { Fill(dc, r, s.Off ? T.Track : ButtonFill, radius: c); Fill(dc, new Rect(r.Right - k - 4, r.Y + 4, k, k), s.Off ? T.Faint : ButtonText, radius: Corner(Part.Radio)); }
                else { Fill(dc, r, null, s.Off ? T.Track : T.Edge, c, 1.5); Fill(dc, new Rect(r.X + 4, r.Y + 4, k, k), s.Off ? T.Track : T.Edge, radius: Corner(Part.Radio)); }
                break;
            case Part.Field: Fill(dc, r, T.Field, s.Focus ? Accent : T.Edge, c, s.Focus ? 2 : 1); return;
            case Part.Thumb: Fill(dc, r, s.Hover || s.Down ? T.Dim : T.Edge, radius: r.Width / 2); break;
            case Part.Knob: Fill(dc, r, T.Bg, radius: 99); Fill(dc, new Rect(r.X + 3, r.Y + 3, r.Width - 6, r.Height - 6), s.Off ? T.Faint : T.Ink, radius: 99); break;
            case Part.Page or Part.Window: Fill(dc, r, T.Bg); break;
            case Part.Side: Fill(dc, r, T.Sidebar); break;
            case Part.Card: Fill(dc, r, T.Surface, T.Line, c); break;
            case Part.Need or Part.Well or Part.Code: Fill(dc, r, T.Surface, radius: c); break;
            case Part.Menu or Part.Dialog or Part.Panel or Part.Tip or Part.Toast: Fill(dc, r, part == Part.Panel ? T.Bg : T.Surface, T.WindowEdge, c); break;
            case Part.Tag: Fill(dc, r, null, T.Edge, c); break;
            case Part.Badge: Fill(dc, r, T.Warn, radius: c); break;
            case Part.Caption: Fill(dc, r, s.Down ? T.Selection : s.Hover ? T.Hover : Colors.Transparent); break;
            case Part.CaptionClose: Fill(dc, r, s.Down ? Color.FromRgb(0xA8, 0x20, 0x14) : s.Hover ? Color.FromRgb(0xC4, 0x2B, 0x1C) : Colors.Transparent); break;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }

    protected virtual void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var o = part is Part.Nav or Part.NavChild or Part.Row or Part.MenuItem or Part.Choice or Part.Caption or Part.CaptionClose ? -1.0 : 4.0;      // outside, following the shape; inside where a neighbor would hide it
        Fill(dc, new Rect(r.X - o, r.Y - o, Math.Max(0, r.Width + 2 * o), Math.Max(0, r.Height + 2 * o)), null, T.Ink, Corner(part) + Math.Max(0, o), 2);
    }

    protected virtual void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var pen = new Pen(B(ink), Math.Max(1.5, r.Width * 0.12)) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round };
        Point At(double x, double y) => new(r.X + r.Width * x, r.Y + r.Height * y);
        if (partial) { dc.DrawLine(pen, At(0.28, 0.5), At(0.72, 0.5)); return; }
        var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(At(0.26, 0.52), false, false); c.LineTo(At(0.43, 0.69), true, true); c.LineTo(At(0.75, 0.33), true, true); }
        dc.DrawGeometry(null, pen, g);
    }

    /// The color of the words and icons on a part.
    public virtual Brush InkOf(Part part, State s) => part switch
    {
        Part.Popup or Part.Search => InkOf(Part.Field, s),
        _ when s.Off => B(T.Faint, part is Part.Icon ? 0.6 : 1),
        Part.Main => B(ButtonText), Part.Link => B(Accent), Part.Icon => B(s.On ? Accent : T.Ink), Part.Choice => s.On ? B(ChoiceFill is { } f ? Tokens.On(f) : T.SelectionInk) : B(T.Dim), Part.Badge => B(T.WarnInk),
        Part.Nav or Part.NavChild => B(s.On ? T.SelectionInk : T.Ink), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), Part.CaptionClose when s.Hover || s.Down => Brushes.White, _ => B(T.Ink),
    };
    /// Space around what's inside a part.
    /// Around the small picture at the start of a search box.
    public virtual Thickness SignPad => new(12, 0, -5, 0);
    public virtual Thickness PadOf(Part part) => part switch
    {
        Part.Popup or Part.Search => PadOf(Part.Field), Part.MenuLine => new(PadOf(Part.MenuItem).Left, 0, PadOf(Part.MenuItem).Right, 0),
        Part.Main or Part.Other => new(16, 0, 16, 0), Part.Link => new(4, 0, 4, 0), Part.Choice => new(14, 0, 14, 0), Part.ChoiceFrame => new(3), Part.Chip => new(12, 0, 12, 0), Part.Nav => new(10, 0, 10, 0), Part.NavChild => new(40, 0, 10, 0),
        Part.Row => new(10, 0, 10, 0), Part.MenuItem => new(12, 0, 12, 0), Part.Menu => new(5), Part.Tag => new(8, 0, 8, 1), Part.Badge => new(4, 0, 4, 0), Part.Card => new(16), Part.Need => new(16, 14, 16, 14), Part.Well => new(14), Part.Code => new(16, 12, 16, 12),
        Part.Dialog => new(24, 22, 24, 20), Part.Tip => new(9, 5, 9, 6), Part.Toast => new(18, 0, 14, 0), Part.Field => new(12, 0, 12, 0), Part.Panel => new(16), _ => new(0),
    };
    /// How tall a part is; NaN when its insides decide.
    public virtual double HeightOf(Part part, bool small = false) => part switch
    {
        Part.Popup or Part.Search => HeightOf(Part.Field, small), Part.MenuLine => 11,
        Part.Main or Part.Other or Part.Link or Part.Icon => small && part != Part.Icon ? T.ButtonH - 4 : T.ButtonH, Part.ChoiceFrame or Part.Field => T.FieldH, Part.Choice => T.FieldH - 6, Part.Chip => T.ButtonH - 4,
        Part.Nav => T.Tab, Part.NavChild => 22, Part.Row => 34, Part.Line => T.Row, Part.MenuItem => 28, Part.Head => 28, Part.Tick or Part.Radio => 18, Part.Switch => 24, Part.Badge => 16, Part.Tag => 20, Part.Toast => 40, Part.Knob => 26, _ => double.NaN,
    };
    /// How far the insides move while a part is pressed (1, 1 in the nineties).
    public virtual Vector Nudge(Part part, State s) => new(0, 0);

    public sealed record MeterLook(double Fraction, double? Mark, bool Past, bool Warn, bool Live, bool Raised, bool Slider = false);
    public virtual double MeterHeight => 12;
    /// A bar with the small mark where Triage speaks up. `r` is MeterHeight tall.
    public virtual void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        double h = 4, y = r.Y + (r.Height - h) / 2, rad = Corner(Part.Radio) > 0 ? h / 2 : 0;
        Fill(dc, new Rect(r.X, y, r.Width, h), m.Raised ? T.TrackUp : T.Track, radius: rad);
        var w = r.Width * Math.Clamp(m.Fraction, 0, 1);
        if (w > 0.5) Fill(dc, new Rect(r.X, y, Math.Max(w, h), h), m.Past ? m.Warn ? T.Warn : T.Busy : m.Live ? Accent : T.Ink, radius: rad);
        if (m.Mark is not double k) return;
        var x = Math.Round(r.X + r.Width * Math.Clamp(k, 0, 1) - 1);
        Fill(dc, new Rect(x - 2, r.Y - 1, 6, r.Height + 2), m.Raised ? T.Surface : T.Bg);
        Fill(dc, new Rect(x, r.Y, 2, r.Height), T.Dim, radius: rad > 0 ? 1 : 0);
    }

    /// True: the bar of something underway moves while it's on screen (Meter.Clock is the time, in seconds).
    public virtual bool MeterMoves => false;

    // MARK: Extras, and where they plug in

    public virtual IReadOnlyList<Extra> Extras => Array.Empty<Extra>();
    public bool IsOn(string extra) => Store.Bool($"extra.{Id}.{extra}", Extras.FirstOrDefault(e => e.Id == extra)?.Default ?? false);
    /// Something an extra adds to a page. `where`: "home", "heart.foot", "history", "tray", "files.foot", "clean.done", "settings.first" (before the extras' switches), "settings" (after them),
    /// "appearance" (a group of the theme's own in Settings, Appearance). Null for nothing.
    public virtual UIElement? Slot(string where, PageBase? page) => null;
    /// A typed command of the theme's own ("clean downloads" in a terminal), offered first in search. Null when it isn't one.
    public virtual SearchCommand? Command(string typed, Shell shell) => null;
    /// Something happened a theme may want to mark: "cleared" (bytes), "undone", "opened", "alert", "level" (0, 1, 2).
    public virtual void Notice(string what, double amount, Shell? shell) { }
    /// A page only this theme has, by its route ("slow"). Null when it isn't the theme's.
    public virtual PageBase? OwnPage(string route, Shell shell) => null;
}
