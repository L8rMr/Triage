using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Windows;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// Themes/ at the top of the repo, built into the exe: theme.json, icons, art, and fonts. Read once, when first asked for.
public static class Kit
{
    static readonly ConcurrentDictionary<string, JsonElement?> themes = new();
    static readonly ConcurrentDictionary<string, BitmapSource?> pictures = new();
    static readonly ConcurrentDictionary<(string, uint), BitmapSource> tinted = new();

    internal static System.IO.Stream? Open(string path)
    {
        try { return Application.GetResourceStream(new Uri("pack://application:,,,/Themes/" + path))?.Stream; } catch { return null; }
    }

    /// A theme's own theme.json, or null when the kit hasn't got it yet.
    public static JsonElement? Theme(string id) => themes.GetOrAdd(id, i =>
    {
        using var s = Open(i + "/theme.json");
        if (s == null) return null;
        try { using var d = JsonDocument.Parse(s); return d.RootElement.Clone(); } catch { return null; }
    });

    static readonly Lazy<Dictionary<string, string>> aliases = new(() =>
    {
        var o = new Dictionary<string, string>();
        using var s = Open("names.json");
        if (s != null) using (var d = JsonDocument.Parse(s))
            if (d.RootElement.TryGetProperty("aliases", out var a)) foreach (var p in a.EnumerateObject()) o[p.Name] = p.Value.GetString() ?? "";
        return o;
    });

    /// The kit's name for a tool id, or for one of the symbol names the core and the pages use. Null: there's no picture for it.
    public static string? Name(string symbol)
    {
        if (aliases.Value.TryGetValue(symbol, out var a)) return a;
        return symbol switch
        {
            "house" or "house.fill" => "home", "heart.fill" or "waveform.path.ecg" => "heart", "folder.fill" => "folder",
            "internaldrive" or "internaldrive.fill" or "externaldrive" => "storage", "externaldrive.badge.minus" => "space",
            "square.grid.2x2" or "square.grid.2x2.fill" => "apps", "wrench.and.screwdriver" => "tools", "gearshape" => "settings",
            "doc.richtext" => "pdf", "doc.fill" or "doc" => "document", "doc.on.clipboard" => "clips", "stethoscope" => "drives",
            "magnifyingglass" => "search", "questionmark" or "questionmark.circle" => "help", "chevron.left" => "back", "chevron.right" => "forward",
            "chevron.down" => "down", "xmark" or "xmark.circle" => "close", "trash.square" => "uninstall", "slider.vertical.3" => "sound", "speaker.wave.2" => "volume",
            "globe" or "globe.americas" => "browsers", "server.rack" => "ports", "chart.xyaxis.line" => "history", "power" => "startup", "doc.on.doc" => "dupes",
            "clock.badge.questionmark" or "clock" or "hourglass" => "forgotten", "clock.arrow.circlepath" => "history", "square.grid.3x3.square" => "diskmap",
            "arrow.triangle.2.circlepath" or "arrow.clockwise" => "convert", "character.cursor.ibeam" or "pencil" => "rename", "wand.and.stars" => "autopilot",
            "tray.and.arrow.down" => "tidy", "arrow.down.circle" or "arrow.down.circle.fill" => "download", "battery.100" or "bolt" => "battery",
            "cpu" => "processor", "memorychip" => "memory", "iphone" or "iphone.radiowaves.left.and.right" => "phone", "checkmark.circle" or "checkmark.seal.fill" => "ok",
            "checkmark" => "check", "exclamationmark.triangle" => "warning", "flame" => "sensors", "photo" or "photo.fill" or "photo.on.rectangle" => "picture",
            "film" or "film.fill" => "video", "video" => "privacy", "music.note" => "music", "shippingbox" => "archive", "square.stack.3d.up" => "apps",
            "laptopcomputer" or "desktopcomputer" or "pc" or "menubar.dock.rectangle" => "computer", "eye" => "preview", "lock" or "lock.shield" => "lock",
            "paintpalette" => "appearance", "bell" => "alerts", "plus" => "add", "square.and.arrow.up" or "arrow.up.forward.square" or "arrow.up.right" or "square.and.arrow.up.on.square" => "send",
            "list.bullet" => "list", "arrow.up" => "up", "rectangle.split.2x1" => "panes", "folder.badge.plus" => "newfolder", "arrow.uturn.backward" => "undo",
            "sparkles" or "bubble" => "ai", "gamecontroller" => "game", "moon" => "sleep", "ellipsis" => "more", "info.circle" => "info", "gauge" => "speedup", "creditcard" => "plan",
            _ => HasName(symbol) ? symbol : null,
        };
    }
    static bool HasName(string n) => Picture($"vitalos/icons/{n}.png") != null;

    /// A picture by its path under Themes/. Null when it isn't there.
    public static BitmapSource? Picture(string path) => pictures.GetOrAdd(path, p =>
    {
        using var s = Open(p);
        if (s == null) return null;
        try
        {
            var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.StreamSource = s; b.EndInit(); b.Freeze();
            return b;
        }
        catch { return null; }
    });

    /// A theme's art, Themes/<id>/art/<name>.
    public static BitmapSource? Art(string id, string name) => Picture($"{id}/art/{name}");

    /// A one-color picture (black with alpha) in the color asked for.
    public static BitmapSource Tint(string path, BitmapSource b, Color c) => tinted.GetOrAdd((path, (uint)(c.A << 24 | c.R << 16 | c.G << 8 | c.B)), _ =>
    {
        var f = new FormatConvertedBitmap(b, PixelFormats.Bgra32, null, 0);
        int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h * 4];
        f.CopyPixels(px, w * 4, 0);
        for (var i = 0; i < px.Length; i += 4) { px[i] = c.B; px[i + 1] = c.G; px[i + 2] = c.R; px[i + 3] = (byte)(px[i + 3] * c.A / 255); }
        var o = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); o.Freeze();
        return o;
    });

    /// A black-and-white picture with the two swapped inside its outline.
    public static BitmapSource Flip(string path, BitmapSource b) => tinted.GetOrAdd((path, 0), _ =>
    {
        var f = new FormatConvertedBitmap(b, PixelFormats.Bgra32, null, 0); int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h * 4];
        f.CopyPixels(px, w * 4, 0);
        for (var i = 0; i < px.Length; i++) if (i % 4 != 3) px[i] = (byte)(255 - px[i]);
        var o = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); o.Freeze();
        return o;
    });

    static readonly Uri pack = new("pack://application:,,,/");
    /// A font by its family name: the kit's copy, then an installed one, then Segoe UI.
    public static FontFamily Font(string? family, string fallback = "Segoe UI")
    {
        if (string.IsNullOrEmpty(family) || family == "system") return new FontFamily("Segoe UI Variable Text, Segoe UI");
        if (family == "system-title") return new FontFamily("Segoe UI Variable Display, Segoe UI");
        if (family == "system-mono") return new FontFamily("Cascadia Mono, Consolas");
        return new FontFamily(pack, $"./Themes/fonts/#{family}, ./Assets/Fonts/#{family}, {family}, {fallback}");
    }

    /// "#RRGGBB" or "#RRGGBBAA" (alpha last).
    public static Color? Hex(string? s)
    {
        if (s is not { Length: 7 or 9 } || s[0] != '#' || !uint.TryParse(s[1..], System.Globalization.NumberStyles.HexNumber, null, out var v)) return null;
        if (s.Length == 7) v = v << 8 | 0xFF;
        return Color.FromArgb((byte)v, (byte)(v >> 24), (byte)(v >> 16), (byte)(v >> 8));
    }
}

/// A theme's colors and measures, for one mode. From Themes/<id>/theme.json when it's there, else from the old palette in
/// Triage.Core/Core/Theme.cs. Anything only one theme has is in More ("windowEdge") or under Json ("more").
public sealed class Tokens
{
    public string Id = "vitalos"; public bool Dark;
    public Color Bg, Surface, Sidebar, Ink, Dim, Faint, Line, Edge, Track, Hover, Accent, AccentInk, Good, Busy, Warn, WarnInk, Selection, SelectionInk, Field, Button, ButtonInk;
    public Color LineUp, TrackUp, Shade, Shadow, WindowEdge;      // LineUp and TrackUp: a line and an empty bar on a raised surface
    public double Row = 44, ButtonH = 32, FieldH = 32, Tab = 32, Radius = 8, Border = 1, Pad = 32, Gap = 16, Side = 212;
    public double Body = 14, Small = 13, Title = 20, H1 = 28, H2 = 17, Number = 28;
    public string? FBody, FBold, FTitle, FMono, FNumber;
    public bool Tint = true; public int Pixel;
    public readonly Dictionary<string, Color> More = new();
    public JsonElement? Json;

    public static string Scheme(string id) => Kit.Theme(id) is { } j && j.TryGetProperty("scheme", out var s) ? s.GetString() ?? "both"
        : AppTheme.HasModes(id) ? "both" : AppTheme.All.FirstOrDefault(t => t.Id == id)?.Dark == true ? "dark" : "light";

    static double Light(Color c)
    {
        static double L(byte v) { var x = v / 255.0; return x <= 0.03928 ? x / 12.92 : Math.Pow((x + 0.055) / 1.055, 2.4); }
        return 0.2126 * L(c.R) + 0.7152 * L(c.G) + 0.0722 * L(c.B);
    }
    /// How well one color reads on another: 4.5 or more for words.
    public static double Contrast(Color a, Color b) { double x = Light(a), y = Light(b); return (Math.Max(x, y) + 0.05) / (Math.Min(x, y) + 0.05); }
    static Color Mix(Color a, Color b, double k) => Color.FromRgb((byte)(a.R + (b.R - a.R) * k), (byte)(a.G + (b.G - a.G) * k), (byte)(a.B + (b.B - a.B) * k));
    /// Part of the way from one color to another, for a skin's own shades.
    public static Color Blend(Color a, Color b, double k) => Mix(a, b, k);
    /// Black or white, whichever reads better on it.
    public static Color On(Color c) => Light(c) > 0.3 ? Color.FromRgb(0x06, 0x14, 0x0E) : Colors.White;

    public static Tokens Load(string id, bool dark)
    {
        var t = new Tokens { Id = id, Dark = dark };
        if (Kit.Theme(id) is { } j && (j.TryGetProperty(dark ? "dark" : "light", out var c) || j.TryGetProperty(dark ? "light" : "dark", out c)) && c.ValueKind == JsonValueKind.Object) t.FromKit(j, c);
        else t.FromPalette(id, dark);
        return t;
    }

    void FromKit(JsonElement j, JsonElement c)
    {
        Json = j;
        JsonElement more = default;
        if (j.TryGetProperty("more", out var all) && all.ValueKind == JsonValueKind.Object && all.TryGetProperty(Dark ? "dark" : "light", out var m) && m.ValueKind == JsonValueKind.Object) more = m;
        Color? C(string k) => c.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String && Kit.Hex(v.GetString()) is { } x ? Ground.Dress(x, k, Id, Dark) : null;
        Color? M(string k) => More.TryGetValue(k, out var v) ? v : null;
        foreach (var p in c.EnumerateObject()) if (p.Value.ValueKind == JsonValueKind.String && Kit.Hex(p.Value.GetString()) is { } x) More[p.Name] = Ground.Dress(x, p.Name, Id, Dark);
        if (more.ValueKind == JsonValueKind.Object) foreach (var p in more.EnumerateObject()) if (p.Value.ValueKind == JsonValueKind.String && Kit.Hex(p.Value.GetString()) is { } x) More[p.Name] = Ground.Dress(x, p.Name, Id, Dark);
        Bg = C("bg") ?? Colors.White; Surface = C("surface") ?? Bg; Sidebar = C("sidebar") ?? Bg; Ink = C("ink") ?? Colors.Black; Dim = C("dim") ?? Ink; Line = C("line") ?? Dim;
        Accent = C("accent") ?? Ink; AccentInk = C("accentInk") ?? On(Accent); Good = C("good") ?? Accent; Busy = C("busy") ?? Accent; Warn = C("warn") ?? Accent;
        Selection = C("selection") ?? Accent; SelectionInk = C("selectionInk") ?? On(Selection); Field = C("field") ?? Surface; Button = C("button") ?? Surface; ButtonInk = C("buttonInk") ?? Ink;
        Rest(M("ink3"), M("edge"), M("track"), M("hover"));
        WarnInk = M("warnInk") ?? On(Warn); LineUp = M("lineOnSurface") ?? Line; TrackUp = M("trackOnSurface") ?? Track; Shade = M("shade") ?? Shade; Shadow = M("shadow") ?? Shadow; WindowEdge = M("windowEdge") ?? WindowEdge;
        double N(string g, string k, double d) => j.TryGetProperty(g, out var o) && o.ValueKind == JsonValueKind.Object && o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetDouble() : d;
        string? S(string k) => j.TryGetProperty("fonts", out var o) && o.ValueKind == JsonValueKind.Object && o.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        Row = N("metrics", "row", Row); ButtonH = N("metrics", "button", ButtonH); FieldH = N("metrics", "field", FieldH); Tab = N("metrics", "tab", Tab); Radius = N("metrics", "radius", Radius);
        Border = N("metrics", "border", Border); Pad = N("metrics", "pad", Pad); Gap = N("metrics", "gap", Gap); Side = N("metrics", "sidebar", Side);
        Body = N("sizes", "body", Body); Small = N("sizes", "small", Small); Title = N("sizes", "title", Title); H1 = N("sizes", "h1", H1); H2 = N("sizes", "h2", H2); Number = N("sizes", "number", Number);
        FBody = S("body"); FBold = S("bold"); FTitle = S("title"); FMono = S("mono"); FNumber = S("number");
        Tint = !j.TryGetProperty("tint", out var tint) || tint.ValueKind != JsonValueKind.False;
        Pixel = j.TryGetProperty("pixel", out var px) && px.ValueKind == JsonValueKind.Number ? (int)px.GetDouble() : 0;
    }

    void FromPalette(string id, bool dark)
    {
        var t = AppTheme.All.FirstOrDefault(x => x.Id == id) ?? AppTheme.All[0];
        if (!dark && id is "vitalos" or "classic") t = AppTheme.LightTriage; else if (!dark && id == "apple") t = AppTheme.LightApple; else if (dark && id == "win11") t = AppTheme.DarkWin11;
        Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
        Bg = C(t.Bg); Surface = C(t.Card); Sidebar = C(t.Sidebar); Line = C(t.Stroke); Accent = C(t.Accent); AccentInk = On(Accent); Good = C(t.Good); Busy = C(t.Net); Warn = C(t.Warn); WarnInk = On(Warn);
        Ink = dark ? C(0xF2F4F5) : C(0x1D1D1F); Dim = dark ? C(0x9AA3AB) : C(0x5C5C61); Selection = C(t.Selection); SelectionInk = C(t.SelectionText); Field = Surface; Button = Mix(Surface, Ink, 0.06); ButtonInk = Ink;
        Radius = t.Radius; FBody = t.Font; FMono = t.Mono;
        Rest(null, null, null, null);
        LineUp = Line; TrackUp = Track;
    }

    void Rest(Color? faint, Color? edge, Color? track, Color? hover)
    {
        Faint = faint ?? Mix(Dim, Bg, 0.2); Edge = edge ?? Mix(Line, Dim, 0.6); Track = track ?? Mix(Bg, Ink, 0.14); Hover = hover ?? Mix(Bg, Ink, 0.05);
        Shade = Color.FromArgb((byte)(Dark ? 0x9E : 0x52), 0, 0, 0); Shadow = Color.FromArgb((byte)(Dark ? 0x80 : 0x3D), 0, 0, 0); WindowEdge = Mix(Line, Ink, 0.2); LineUp = Line; TrackUp = Track;
    }
}

/// One of the theme's icons. Its color is the text color around it unless Tint says otherwise, so an icon in a button changes with
/// the button. Pixel themes draw whole-number copies of their true pixels.
public sealed class KitIcon : FrameworkElement
{
    public static readonly DependencyProperty ForegroundProperty = TextElement.ForegroundProperty.AddOwner(typeof(KitIcon), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    public Brush Foreground { get => (Brush)GetValue(ForegroundProperty); set => SetValue(ForegroundProperty, value); }
    readonly string name; readonly double size;
    bool on;
    /// The chosen look, for themes that draw one.
    public bool On { get => on; set { if (on != value) { on = value; InvalidateVisual(); } } }
    public string Theme = Skin.Current.Id;

    public KitIcon(string name, double size, bool on = false)
    {
        this.name = name; this.size = size; this.on = on; Width = Height = size;
        VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; IsHitTestVisible = false; SnapsToDevicePixels = true;
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
    }

    (string, BitmapSource)? Find(string file)
    {
        foreach (var id in new[] { Theme, "vitalos" })
            foreach (var n in on ? new[] { file + "-on", file } : new[] { file })
                foreach (var d in Skin.Current.T.Dark ? new[] { n + "-dark", n } : new[] { n })
                    if (Kit.Picture($"{id}/icons/{d}.png") is { } b) return ($"{id}/icons/{d}.png", b);
        return null;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var skin = Skin.Current; var t = skin.T; var dpi = VisualTreeHelper.GetDpi(this).DpiScaleX * skin.ZoomNow;
        var small = t.Pixel > 0 && (skin.OneBit ? size : size * dpi) < 32 ? Find(name + "-s") : null;
        if ((small ?? Find(name)) is not var (path, b)) return;
        if (name != "appmark" && (t.Tint || path.StartsWith("vitalos/"))) b = Kit.Tint(path, b, Foreground is SolidColorBrush s ? s.Color : t.Ink);
        if (skin.OneBit && name != "appmark" && path.StartsWith(Theme + "/") && Foreground is SolidColorBrush { Color: { R: > 200, G: > 200 } }) b = Kit.Flip(path, b);
        if (t.Pixel > 0 && path.StartsWith(Theme + "/") && Theme != "vitalos")
        {
            RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor);
            var k = Math.Max(1, Math.Floor(size * dpi / b.PixelWidth)); var side = b.PixelWidth * k / dpi;
            double Snap(double v) => Math.Round(v * dpi) / dpi;
            dc.DrawImage(b, new Rect(Snap((ActualWidth - side) / 2), Snap((ActualHeight - side) / 2), side, side));
        }
        else dc.DrawImage(b, new Rect(0, 0, ActualWidth, ActualHeight));
    }
}
