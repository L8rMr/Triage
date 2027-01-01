using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// Save Point: Triage as the menu of a 16-bit role-playing game from 1994. The computer and its busiest apps are the party, one hand
/// shows where you are, the window at the bottom explains what it points at, and Undo is a save point. Every name is the app's plain
/// one and every number is real. One art pixel is 2 units, and everything sits on that grid; only the heart line is finer.
[Skin("rpg")]
public sealed partial class SavePointSkin : Skin
{
    internal static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
    internal static readonly Color Black = C(0x100829), Ivory = C(0xFFF7D6), Gold = C(0xFFCE52), Blue = C(0x94D6FF), Teal = C(0x73FFCE), Rose = C(0xFFBDCE), Mist = C(0xADADD6), Well = C(0x0C0C34), Violet = C(0x291042), Pit = C(0x080418), Rule = C(0x6B63BD);
    /// Sentences grow in one step, so their dots stay whole. Names are big already.
    internal static double K => Look.TextScale >= 1.12 ? 1.5 : 1;

    protected override void Prepare() { T.Small = 20 * K / Look.TextScale + 1; T.Body = T.Small; T.LineUp = T.Line = Rule; T.Faint = Mist; T.Track = Black; T.WarnInk = Ivory; T.Hover = C(0x39398C); T.Shade = Color.FromArgb(0x88, 0x10, 0x08, 0x29); T.WindowEdge = Black; Sky.Forget(); }

    public override bool TakesColors => false;
    public override Color Beat(double bpm) => BpmWord.Level(bpm) switch { 0 => Teal, 1 => Gold, _ => Rose };
    public override Color Series(string key) => key == "heart" ? Teal : Blue;
    public override WindowShape Shape => new(Round: false);

    // MARK: Letters

    static readonly Lazy<FontFamily> main = new(() => Kit.Font("Triage Main")), small = new(() => Kit.Font("Triage Small"));
    public override FontFamily Font => small.Value;
    public override FontFamily TitleFont => main.Value;
    public override FontFamily Mono => small.Value;
    public override FontFamily NumberFont => main.Value;
    static bool Large(double asked) => asked >= 15;
    public override double Size(double asked) => Large(asked) ? 32 / Look.TextScale : 20 * K / Look.TextScale;
    public override FontWeight Weight(FontWeight asked) => FontWeights.Normal;
    public override double Leading(double size) => double.NaN;
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Display;
    public override bool Smooth => false;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var big = Large(asked) && !mono; var t = new TextBlock { Text = text, FontFamily = big ? TitleFont : Font, FontSize = big ? 32 : 20 * K, Foreground = color ?? B(T.Ink), TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, HorizontalAlignment = HorizontalAlignment.Left };
        if (!big) { t.LineHeight = 22 * K; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; } return t;
    }
    internal static TextBlock Say(string text, Color? c = null, bool wrap = false) => Ui.T(text, 13, color: B(c ?? Ivory), wrap: wrap);
    internal static TextBlock Name(string text, Color? c = null, bool wrap = false) => Ui.T(text, 16, color: B(c ?? Ivory), wrap: wrap);

    /// Words with their own shadow, for the top of a plate or a band, where the window's shadow can't fall between them.
    internal sealed class Words : FrameworkElement
    {
        public static readonly DependencyProperty ForegroundProperty = System.Windows.Documents.TextElement.ForegroundProperty.AddOwner(typeof(Words), new FrameworkPropertyMetadata(Brushes.Black, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
        public Brush Foreground { get => (Brush)GetValue(ForegroundProperty); set => SetValue(ForegroundProperty, value); }
        readonly string text; readonly bool big; public Words(string text, bool big) { this.text = text; this.big = big; VerticalAlignment = VerticalAlignment.Center; }
        FormattedText F(Brush b, double wide = 0) { var f = new FormattedText(text, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(big ? main.Value : small.Value, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), big ? 32 : 20 * K, b, null, TextFormattingMode.Display, 1) { MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis }; if (wide > 0) f.MaxTextWidth = wide; return f; }
        protected override Size MeasureOverride(Size a) { var f = F(Brushes.Black); return new Size(Math.Min(a.Width, Math.Ceiling(f.WidthIncludingTrailingWhitespace) + 2), big ? 32 : 22 * K); }
        protected override void OnRender(DrawingContext dc)
        {
            var c = (Foreground as SolidColorBrush)?.Color ?? Ivory; var y = big ? 0 : Math.Round((ActualHeight - 20 * K) / 2); var room = Math.Max(1, ActualWidth);
            var under = c == Violet ? Color.FromArgb(0x66, 0xFF, 0xF7, 0x9C) : c == Mist ? Colors.Transparent : Black; dc.DrawText(F(B(under), room), new Point(2, y + 2)); dc.DrawText(F(Foreground, room), new Point(0, y));
        }
    }

    /// The bpm in the tall figures, filled in five flat steps of gold.
    internal sealed class Digits : FrameworkElement
    {
        string text; public Digits(string text) { this.text = text; VerticalAlignment = VerticalAlignment.Top; HorizontalAlignment = HorizontalAlignment.Left; }
        public string Text { get => text; set { if (text == value) return; text = value; InvalidateMeasure(); InvalidateVisual(); } }
        static readonly Brush steps = Make();
        static Brush Make()
        {
            var b = new LinearGradientBrush { MappingMode = BrushMappingMode.Absolute, StartPoint = new Point(0, 0), EndPoint = new Point(0, 48) }; var at = new[] { 0, 12, 20, 28, 36, 48.0 }; var c = new uint[] { 0xFFF7D6u, 0xFFF79C, 0xFFE77B, 0xFFCE52, 0xF7AD31 };
            for (var i = 0; i < 5; i++) { b.GradientStops.Add(new GradientStop(C(c[i]), at[i] / 48)); b.GradientStops.Add(new GradientStop(C(c[i]), at[i + 1] / 48)); } b.Freeze(); return b;
        }
        FormattedText F(Brush b) => new(text, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Kit.Font("Triage Big"), FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), 48, b, null, TextFormattingMode.Display, 1);
        protected override Size MeasureOverride(Size a) => new(Math.Ceiling(F(Brushes.Black).WidthIncludingTrailingWhitespace), 48);
        protected override void OnRender(DrawingContext dc) { dc.DrawText(F(B(Black)), new Point(2, 2)); dc.DrawText(F(steps), new Point(0, 0)); }
    }

    // MARK: Pictures

    public override double IconSize(double asked) => asked <= 11 ? 16 : 32;
    /// One of the theme's pictures at whole dots.
    internal static Image Sprite(string path, double w, double h) => new Image { Source = Kit.Picture("rpg/" + path), Width = w, Height = h, Stretch = Stretch.Fill, SnapsToDevicePixels = true, IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center }.Also(i => RenderOptions.SetBitmapScalingMode(i, BitmapScalingMode.NearestNeighbor));
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        var n = Kit.Name(symbol); if (n == null || Kit.Picture($"rpg/icons/{n}.png") == null) n = symbol switch { "bluetooth" or "mic" or "headphones" or "wave.3.right" => "sound", "mute" => "volume", "computermouse" => "trackpad", _ => "info" };
        var arrow = n is "down" or "chevron"; var s = asked <= 11 && !arrow && n is not ("up" or "forward" or "back" or "close") ? 16 : 32; if (arrow || asked <= 11 && s == 32) return Sprite($"icons/{n}.png", 32, 32).Also(i => i.Margin = new Thickness(-7));
        return Sprite(s == 16 ? $"icons/{n}-s.png" : $"icons/{n}.png", s, s);
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        if (!dir && !Demo.On && kind is "Program" or "Shortcut" or "Steam game" or "Epic Games game" or "GOG game" or "Battle.net game" && Thumbs.Icon(path, 32) is { } own) return new Image { Source = own, Width = 32, Height = 32 };
        var n = dir ? path.Length <= 3 ? "storage" : "folder" : kind switch { "Image" or "Picture" => "picture", "Video" or "Movie" => "video", "Audio" or "Sound" => "music", "PDF document" or "PDF" => "pdf", "Archive" => "archive", "Spreadsheet" => "sheet", "Program" or "Installer" => "installer", _ => "document" };
        var s = size >= 90 ? 96 : size >= 60 ? 64 : 32; return Sprite($"icons/{n}.png", s, s);
    }

    /// Everyone in the computer has a monitor for a head. What an app does decides who plays it, never its brand.
    static readonly (string cast, string kind, string[] names)[] party =
    {
        ("smith", "Developer tools", new[] { "visual studio", "code", "devenv", "rider", "pycharm", "intellij", "webstorm", "android studio", "terminal", "powershell", "docker", "github", "git", "postman", "node", "python", "wsl", "cursor", "eclipse" }),
        ("scout", "Web browser", new[] { "firefox", "chrome", "edge", "brave", "opera", "vivaldi", "arc", "safari", "browser", "tor" }),
        ("courier", "Messages", new[] { "slack", "discord", "teams", "mail", "outlook", "thunderbird", "whatsapp", "telegram", "signal", "messenger", "zoom", "skype", "phone link" }),
        ("painter", "Photos and design", new[] { "photo", "paint", "figma", "gimp", "illustrator", "lightroom", "affinity", "blender", "canva", "krita", "inkscape", "indesign" }),
        ("bard", "Music and video", new[] { "spotify", "music", "itunes", "vlc", "media player", "netflix", "obs", "audacity", "premiere", "resolve", "tidal", "youtube", "plex", "kodi" }),
        ("scribe", "Documents", new[] { "word", "excel", "powerpoint", "onenote", "notepad", "acrobat", "reader", "notion", "obsidian", "evernote", "calendar", "libreoffice", "calculator" }),
        ("guard", "Security", new[] { "defender", "security", "malwarebytes", "norton", "mcafee", "bitdefender", "1password", "bitwarden", "vpn", "antivirus" }),
        ("helper", "AI", new[] { "claude", "chatgpt", "copilot", "ollama", "gemini", "lm studio" }),
    };
    static (string cast, string kind)? Cast(string name) { var n = name.ToLowerInvariant(); foreach (var (c, k, names) in party) if (names.Any(n.Contains)) return (c, k); return null; }
    internal static string KindOf(string name) => Cast(name)?.kind ?? "App";
    static FrameworkElement Framed(UIElement inside, double size) => new Border { BorderBrush = B(Black), BorderThickness = new Thickness(2), Background = B(Black), Width = size + 8, Height = size + 8, VerticalAlignment = VerticalAlignment.Center, Child = new Border { BorderBrush = B(C(0xD69429)), BorderThickness = new Thickness(2), Child = new Border { BorderBrush = B(Black), BorderThickness = new Thickness(0), Child = inside } } };
    internal static FrameworkElement Portrait(AppUsage a) => Cast(a.Name) is var (cast, _) ? Framed(Sprite($"art/cast-{cast}.png", 64, 64), 64) : Framed(Thumbs.Icon(a.ExePath, 48) is { } own ? new Image { Source = own, Width = 48, Height = 48 } : Sprite("icons/installer.png", 64, 64), 64);
    internal static FrameworkElement Leader() => Framed(Sprite("art/cast-leader.png", 96, 96), 96);
    public override FrameworkElement AppIcon(string? path, string name, double size) => Cast(name) is var (cast, _) ? Sprite($"art/cast-{cast}.png", 32, 32) : Thumbs.Icon(path, 32) is { } own ? new Image { Source = own, Width = 32, Height = 32, VerticalAlignment = VerticalAlignment.Center } : Sprite("icons/installer.png", 32, 32);

    // MARK: Windows

    internal static void Px(DrawingContext dc, Color c, double x, double y, double w, double h) { if (w > 0 && h > 0) dc.DrawRectangle(B(c), null, new Rect(x, y, w, h)); }
    static readonly ImageSource?[] pieces = new ImageSource?[9];
    static ImageSource? Piece(int i)
    {
        if (pieces[i] is { } p) return p; if (Kit.Picture("rpg/art/frame.png") is not { } all) return null;
        var c = new CroppedBitmap(all, new Int32Rect(i % 3 * 8, i / 3 * 8, 8, 8)); c.Freeze(); return pieces[i] = c;
    }
    static readonly Brush?[] bars = new Brush?[9];
    static Brush? Bar(int i, double x, double y)
    {
        if (Piece(i) is not { } p) return null; if (bars[i] == null) { var b = new ImageBrush(p) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 16, 16), ViewportUnits = BrushMappingMode.Absolute, Stretch = Stretch.Fill }; b.Freeze(); bars[i] = b; }
        var m = bars[i]!.Clone(); m.Transform = new TranslateTransform(x, y); m.Freeze(); return m;
    }
    /// The brass frame, and the one sky behind every window, seen from where this one hangs.
    internal static void Frame(DrawingContext dc, Rect r, double hangs, Rect? all = null)
    {
        if (Ground.Any)     // yours instead of the sky, one picture behind every window
        {
            var b = Ground.Under(Colors.Black); if (b is ImageBrush i && all is { } v) { b = new DrawingBrush(new ImageDrawing(i.ImageSource, Fit(i.ImageSource, v))) { ViewboxUnits = BrushMappingMode.Absolute, Viewbox = r, ViewportUnits = BrushMappingMode.Absolute, Viewport = r, Stretch = Stretch.None }; RenderOptions.SetBitmapScalingMode(b, BitmapScalingMode.HighQuality); b.Freeze(); }
            dc.DrawRectangle(b, null, r);
        }
        else dc.DrawRectangle(Sky.From(r.Y - hangs), null, r);
        double w = r.Width - 32, h = r.Height - 32; if (w <= 0 || h <= 0) return;
        dc.DrawRectangle(Bar(1, r.X, r.Y), null, new Rect(r.X + 16, r.Y, w, 16)); dc.DrawRectangle(Bar(7, r.X, r.Bottom), null, new Rect(r.X + 16, r.Bottom - 16, w, 16)); dc.DrawRectangle(Bar(3, r.X, r.Y), null, new Rect(r.X, r.Y + 16, 16, h)); dc.DrawRectangle(Bar(5, r.Right, r.Y), null, new Rect(r.Right - 16, r.Y + 16, 16, h));
        foreach (var (i, x, y) in new[] { (0, r.X, r.Y), (2, r.Right - 16, r.Y), (6, r.X, r.Bottom - 16), (8, r.Right - 16, r.Bottom - 16) }) if (Piece(i) is { } p) dc.DrawImage(p, new Rect(x, y, 16, 16));
    }

    /// The picture big enough to cover `v`, in its middle.
    static Rect Fit(ImageSource i, Rect v) { var k = Math.Max(v.Width / i.Width, v.Height / i.Height); double w = i.Width * k, h = i.Height * k; return new Rect(v.X + (v.Width - w) / 2, v.Y + (v.Height - h) / 2, w, h); }

    /// The sky: one gradient from the top of the screen to the bottom, in steps of 0 to 31, softened by alternate lines.
    internal static class Sky
    {
        static ImageBrush? brush; static string made = "";
        public static (int r, int g, int b) Top { get { var p = (Store.Str("rpg.sky") ?? "").Split(','); return p.Length == 3 && int.TryParse(p[0], out var r) && int.TryParse(p[1], out var g) && int.TryParse(p[2], out var b) ? (Math.Clamp(r, 0, 31), Math.Clamp(g, 0, 31), Math.Clamp(b, 0, 31)) : (9, 7, 20); } }
        public static void Forget() { if (made != (Store.Str("rpg.sky") ?? "")) brush = null; }
        static double[][] Stops()
        {
            double r = Top.r, g = Top.g, b = Top.b; if (Top == (9, 7, 20)) return new[] { new[] { 0.0, 9, 7, 20 }, new[] { 0.32, 7, 6, 19 }, new[] { 0.62, 4, 6, 17 }, new[] { 0.85, 3, 7, 14 }, new[] { 1.0, 2, 8, 12 } };
            // blue words have to read on the brightest line
            while (Tokens.Contrast(Blue, Of(r, g, b)) < 4.5 && r + g + b > 0) { r *= 0.96; g *= 0.96; b *= 0.96; }
            return new[] { new[] { 0, r, g, b }, new[] { 0.32, r * 0.8, g * 0.9, b * 0.95 }, new[] { 0.62, r * 0.45, g * 0.9, b * 0.85 }, new[] { 0.85, r * 0.35, g, b * 0.7 }, new[] { 1, r * 0.25, Math.Min(31, g * 1.1), b * 0.6 } };
        }
        static Color Of(double r, double g, double b) { byte V(double x) => (byte)Math.Round(Math.Clamp(x, 0, 31) * 255 / 31); return Color.FromRgb(V(r), V(g), V(b)); }
        public static Brush From(double shift)
        {
            if (brush == null)
            {
                made = Store.Str("rpg.sky") ?? ""; const int n = 424; var px = new byte[n * 4]; var s = Stops();
                for (var y = 0; y < n; y++)
                {
                    var t = y / (n - 1.0); var i = 0; while (i < s.Length - 2 && t > s[i + 1][0]) i++; var k = (t - s[i][0]) / (s[i + 1][0] - s[i][0]);
                    double At(int c) { var v = s[i][c] + (s[i + 1][c] - s[i][c]) * k; var low = Math.Floor(v); var f = v - low; return f < 0.25 ? low : f > 0.75 ? low + 1 : low + y % 2; }
                    var c = Of(At(1), At(2), At(3)); px[y * 4] = c.B; px[y * 4 + 1] = c.G; px[y * 4 + 2] = c.R; px[y * 4 + 3] = 255;
                }
                var pic = BitmapSource.Create(1, n, 96, 96, PixelFormats.Bgra32, null, px, 4); pic.Freeze(); brush = new ImageBrush(pic) { TileMode = TileMode.FlipY, Viewport = new Rect(0, 0, 8, n * 2), ViewportUnits = BrushMappingMode.Absolute, Stretch = Stretch.Fill }; brush.Freeze();
            }
            var b = brush.Clone(); b.Transform = new TranslateTransform(0, Math.Round(shift)); b.Freeze(); return b;
        }
    }

    static readonly Effect shadow = Make(); static Effect Make() { var e = new DropShadowEffect { Color = Black, BlurRadius = 0, ShadowDepth = 2 * Math.Sqrt(2), Direction = 315, Opacity = 1, RenderingBias = RenderingBias.Performance }; e.Freeze(); return e; }

    /// A window. What's in it stands on the sky with a one-dot shadow; `over` is for what moves (the heart line), above the shadow so the
    /// window isn't shaded again for every frame.
    internal sealed class Pane16 : Grid
    {
        readonly Back back = new(); public readonly Grid Over = new() { IsHitTestVisible = false };
        public Pane16(UIElement inside, Thickness? pad = null)
        {
            var p = pad ?? new Thickness(6, 2, 6, 2); var m = new Thickness(16 + p.Left, 16 + p.Top, 16 + p.Right, 16 + p.Bottom); Over.Margin = m; Children.Add(back); Children.Add(new Border { Child = inside, Margin = m, Effect = shadow }); Children.Add(Over);
        }
        sealed class Back : FrameworkElement
        {
            double hangs = double.NaN; Rect? view;
            public Back() { RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor); SnapsToDevicePixels = true; LayoutUpdated += (_, _) => { if (IsVisible && Math.Abs(Where() - hangs) > 0.5) InvalidateVisual(); }; }
            double Where() { try { DependencyObject at = this, top = this; while (VisualTreeHelper.GetParent(at) is { } up) { if (up is ShellView) { top = up; break; } at = up; top = up; } view = null; if (top is not Visual v || top == this) return 0; var p = TransformToAncestor(v).Transform(new Point()); if (v is ShellView s) view = new Rect(-p.X, -p.Y, s.ActualWidth, s.ActualHeight); return p.Y; } catch { return 0; } }
            protected override void OnRender(DrawingContext dc) { hangs = Where(); Frame(dc, new Rect(RenderSize), hangs, view); }
        }
    }
    /// The line between two groups: a dark dot, a light one.
    internal static FrameworkElement Line2(double above = 6, double below = 6) => new Border { Height = 4, Margin = new Thickness(0, above, 0, below), BorderBrush = B(Rule), BorderThickness = new Thickness(0, 0, 0, 2), Background = B(Pit), SnapsToDevicePixels = true };

    // MARK: Painting

    static void Plate(DrawingContext dc, Rect r, bool gold, State s)
    {
        double x = r.X, y = r.Y, w = r.Width, h = r.Height, half = Math.Floor(h / 4) * 2; Px(dc, Black, x, y, w, h); x += 2; y += 2; w -= 4; h -= 4; half = Math.Max(4, half - 2); if (w <= 4 || h <= 4) return;
        if (s.Off) { Px(dc, C(0x29295A), x, y, w, h); Edge(C(0x42427B), C(0x1C1C42)); return; }
        if (s.Down || s.On) { Px(dc, C(0x211C52), x, y, w, h); Edge(Black, C(0x5A6BD6)); return; }
        var c = gold ? new uint[] { 0xFFF79Cu, s.Hover ? 0xFFE07Bu : 0xFFD663, 0xF7B542, 0xB56B21, 0xFFF7D6, 0x8C5221 } : s.Hover || s.Focus ? new uint[] { 0x7B8CF7u, 0x5A6BD6, 0x4A5AC6, 0x39429C, 0x94A5F7, 0x211C52 } : new uint[] { 0x5A6BD6u, 0x4252B5, 0x39429C, 0x29296B, 0x94A5F7, 0x211C52 };
        Px(dc, C(c[0]), x, y, w, 4); Px(dc, C(c[1]), x, y + 4, w, half - 4); Px(dc, C(c[2]), x, y + half, w, h - half); Px(dc, C(c[3]), x, y + h - 4, w, 4); Edge(C(c[4]), C(c[5]));
        void Edge(Color a, Color b) { Px(dc, b, x, y + h - 2, w, 2); Px(dc, b, x + w - 2, y, 2, h); Px(dc, a, x, y, w, 2); Px(dc, a, x, y, 2, h); }
    }
    internal static void Band(DrawingContext dc, Rect r)
    {
        Px(dc, C(0x39398C), r.X, r.Y, r.Width, r.Height); for (var y = r.Y; y < r.Bottom - 1; y += 4) Px(dc, C(0x4A4AA5), r.X, y, r.Width, 2); Px(dc, C(0x8C9CF7), r.X, r.Y, r.Width, 2); Px(dc, C(0x211C52), r.X, r.Bottom - 2, r.Width, 2);
    }
    internal static void Hole(DrawingContext dc, Rect r, Color light) { Px(dc, light, r.X, r.Y, r.Width, r.Height); Px(dc, Pit, r.X, r.Y, r.Width - 2, 2); Px(dc, Pit, r.X, r.Y, 2, r.Height - 2); Px(dc, Well, r.X + 2, r.Y + 2, r.Width - 4, r.Height - 4); }

    static ImageSource? Pic(string p) => Kit.Picture("rpg/" + p);
    public override double Corner(Part p) => 0;
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        r = new Rect(Math.Round(r.X), Math.Round(r.Y), Math.Round(r.Width), Math.Round(r.Height)); if (r.Width < 2 || r.Height < 2) return;
        switch (part)
        {
            case Part.Main: Plate(dc, r, true, s); break;
            case Part.Other or Part.Icon or Part.Chip or Part.Choice: Plate(dc, r, false, s); break;
            case Part.Caption or Part.CaptionClose: Plate(dc, r, false, s); break;
            case Part.Nav or Part.NavChild or Part.MenuItem or Part.Row or Part.Line or Part.Tile or Part.Act: if (s.On && part is not Part.Act || s.Hover || s.Focus || s.Down) Band(dc, r); break;
            case Part.Tick:
                Px(dc, C(0x8C94DE), r.X, r.Y, r.Width, r.Height); Px(dc, Black, r.X + 2, r.Y + 2, r.Width - 4, r.Height - 4); Px(dc, Well, r.X + 4, r.Y + 4, r.Width - 8, r.Height - 8);
                if (s.Partial) Px(dc, Teal, r.X + 8, r.Y + 12, r.Width - 16, 4); else if (s.On && Pic("icons/check.png") is { } c) dc.DrawImage(c, new Rect(r.X - 2, r.Y - 4, 32, 32)); break;
            case Part.Radio: if (Pic(s.On ? "art/gem-on.png" : "art/gem-off.png") is { } g) dc.DrawImage(g, new Rect(r.X, r.Y, 22, 22)); break;
            case Part.Switch:
                var half = Math.Floor(r.Width / 4) * 2; foreach (var (on, x, word) in new[] { (true, r.X, "On"), (false, r.X + half, "Off") }) { var box = new Rect(x, r.Y, half, r.Height); Plate(dc, box, false, s with { On = s.On == on, Down = false }); var f = new FormattedText(word, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(Font, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), 20, B(s.Off ? Mist : Ivory), null, TextFormattingMode.Display, 1); dc.DrawText(f, new Point(Math.Round(x + (half - f.Width) / 2), Math.Round(r.Y + (r.Height - 20) / 2))); } break;
            case Part.Field: Hole(dc, r, s.Focus ? Gold : C(0x7B84DE)); break;
            case Part.Well or Part.Code: Hole(dc, r, C(0x5A52A5)); break;
            case Part.Card or Part.Need: Px(dc, Rule, r.X, r.Y, r.Width, r.Height); Px(dc, Color.FromRgb(0x29, 0x21, 0x63), r.X + 2, r.Y + 2, r.Width - 4, r.Height - 4); break;
            case Part.Thumb: Plate(dc, r, false, s); break;
            case Part.Knob: Plate(dc, r, true, s with { Down = false }); break;
            case Part.Page or Part.Window: Px(dc, T.Bg, r.X, r.Y, r.Width, r.Height); break;
            case Part.Side: dc.DrawRectangle(Sky.From(0), null, r); break;
            case Part.Menu or Part.Panel or Part.Toast: Frame(dc, r, 0); break;
            case Part.Dialog: Px(dc, Black, r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4); Frame(dc, r, 200); break;
            case Part.Tip: Px(dc, Black, r.X, r.Y, r.Width, r.Height); Px(dc, C(0xD69429), r.X + 2, r.Y + 2, r.Width - 4, r.Height - 4); Px(dc, Black, r.X + 4, r.Y + 4, r.Width - 8, r.Height - 8); break;
            case Part.Tag: Px(dc, Black, r.X, r.Y, r.Width, r.Height); break;
            case Part.Badge: Px(dc, Black, r.X, r.Y, r.Width, r.Height); Px(dc, C(0xFF5A52), r.X + 2, r.Y + 2, r.Width - 4, r.Height - 4); Px(dc, C(0xAD2139), r.X + 4, r.Y + 4, r.Width - 6, r.Height - 6); break;
        }
    }
    public override Brush InkOf(Part p, State s) => p switch { _ when s.Off => B(Mist), Part.Main => B(Violet), Part.Link => B(s.Hover || s.Focus ? Ivory : Gold), Part.Head => B(Gold), Part.Nav or Part.NavChild or Part.MenuItem or Part.Line or Part.Tile when s.On || s.Hover || s.Focus => B(Gold), _ => B(Ivory) };
    public override Vector Nudge(Part p, State s) => s.Down && p is Part.Main or Part.Other or Part.Icon ? new(2, 2) : default;
    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other => new(11, 0, 11, 0), Part.Choice => new(14, 0, 14, 0), Part.ChoiceFrame => new(0), Part.Chip => new(12, 0, 12, 0), Part.Link => new(6, 0, 6, 0), Part.Nav => new(4, 0, 6, 0), Part.NavChild => new(38, 0, 6, 0), Part.Row => new(6, 0, 6, 0), Part.Line => new(6, 0, 6, 0), Part.MenuItem => new(8, 0, 10, 0), Part.Menu => new(18), Part.Tag => new(6, 0, 6, 0), Part.Badge => new(6, 0, 4, 0), Part.Card => new(14), Part.Need => new(14, 10, 14, 10), Part.Well => new(10), Part.Code => new(10, 6, 10, 6), Part.Dialog => new(22, 18, 22, 20), Part.Tip => new(14, 8, 14, 8), Part.Field => new(8, 0, 8, 0), _ => new(0),
    };
    public override double HeightOf(Part p, bool small = false) => p switch
    {
        Part.Main or Part.Other or Part.Icon => 36 * (K > 1 ? 1.2 : 1), Part.Link => 28 * K, Part.Choice or Part.ChoiceFrame or Part.Field or Part.Chip => 34 * (K > 1 ? 1.2 : 1), Part.Nav => 32, Part.NavChild => 26, Part.Row => 34 * (K > 1 ? 1.2 : 1), Part.Line => 50, Part.MenuItem => 32 * (K > 1 ? 1.2 : 1), Part.Head => 24 * K, Part.Tick => 26, Part.Radio => 22, Part.Switch => 32, Part.Badge => 22, Part.Tag => 24 * K, Part.Knob => 30, _ => double.NaN,
    };
    /// Under this a page stacks its windows.
    static double Wide => K > 1 ? 940 : 720;
    public override bool WholeRows => true;
    /// Names in one list wear one style: the big letters when every one of them fits, else the small.
    static double Style(IEnumerable<string> names, double room) => K <= 1 && names.All(n => n.Length * 16 <= room) ? 16 : 13;
    public override double PanelTitle => 13;
    public override double KnobWidth => 18;
    public override double BarWidth => 20;
    public override double ThumbInset => 1;

    // MARK: Gauges

    static readonly Dictionary<string, uint[]> inks = new() { ["disk"] = new uint[] { 0x94D6FFu, 0x4A84EF, 0x294AA5 }, ["mem"] = new uint[] { 0xFFA5BDu, 0xA573F7, 0x6339B5 }, ["battery"] = new uint[] { 0xFFEF7Bu, 0x8CE74A, 0x399442 }, ["cpu"] = new uint[] { 0xD6FFF0u, 0x4AD6AD, 0x29846F }, ["hot"] = new uint[] { 0xFFF79Cu, 0xFFB531, 0xB56B21 }, ["past"] = new uint[] { 0xFFA5BDu, 0xFF5A52, 0xAD2139 } };
    internal static void Gauge(DrawingContext dc, Rect r, string kind, double f, double? mark, bool past)
    {
        double x = Math.Round(r.X), y = Math.Round(r.Y), w = Math.Round(r.Width), h = r.Height; Px(dc, C(0x5A52A5), x, y + 2, w, h); Px(dc, Black, x, y, w, h);
        var c = inks[past ? "past" : inks.ContainsKey(kind) ? kind : "cpu"]; var on = Math.Round((w - 4) * Math.Clamp(f, 0, 1) / 2) * 2; if (f > 0.003 && on < 2) on = 2;
        Px(dc, C(c[0]), x + 2, y + 2, on, 2); Px(dc, C(c[1]), x + 2, y + 4, on, h - 8); Px(dc, C(c[2]), x + 2, y + h - 4, on, 2);
        if (mark is double m) { var at = x + 2 + Math.Round((w - 4) * Math.Clamp(m, 0, 1) / 2) * 2; Px(dc, Black, at - 2, y - 2, 6, h + 4); Px(dc, Ivory, at, y - 2, 2, h + 4); }
    }
    internal sealed class Bar16 : FrameworkElement
    {
        readonly string kind; readonly double f; readonly double? mark; readonly bool past; readonly double tall;
        public Bar16(string kind, double f, double? mark = null, bool past = false, double tall = 14) { this.kind = kind; this.f = f; this.mark = mark; this.past = past; this.tall = tall; Height = tall + 2; VerticalAlignment = VerticalAlignment.Center; }
        protected override void OnRender(DrawingContext dc) => Gauge(dc, new Rect(0, 0, ActualWidth, tall), kind, f, mark, past);
    }
    public override double MeterHeight => 18;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m) => Gauge(dc, new Rect(r.X, r.Y + 2, r.Width, 14), m.Live ? "disk" : "cpu", m.Fraction, m.Mark, m.Past);
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) => Gauge(dc, new Rect(r.X, r.Y, r.Width, r.Height - 2), on ? "hot" : "disk", 1, null, false);

    public override PulseStyle Pulse(PulseSize size) => new() { Width = size is PulseSize.Big or PulseSize.Heart ? 2.4 : 1.8, Speed = size switch { PulseSize.Big => 106, PulseSize.Heart => 176, PulseSize.Panel => 100, _ => 62 }, Gap = size is PulseSize.Big or PulseSize.Heart ? 18 : 10, Old = 0.5, Base = 0.76, Top = 0.06, Fade = 0, Dot = 0, Color = _ => C(0xA5FFE0), Over = Well };

    /// A line drawn in dots, with the ground under it filled, then dithered.
    internal sealed class Land : FrameworkElement
    {
        readonly IReadOnlyList<double> v; readonly double lo, hi; public Land(IReadOnlyList<double> v, double lo, double hi) { this.v = v; this.lo = lo; this.hi = hi; }
        protected override void OnRender(DrawingContext dc)
        {
            var r = new Rect(0, 0, Math.Floor(ActualWidth), Math.Floor(ActualHeight)); if (r.Width < 12 || r.Height < 8) return; Hole(dc, r, C(0x5A52A5)); if (v.Count < 2) return; double w = r.Width - 4, h = r.Height - 4; var last = -1.0; var deep = Math.Round(h * 0.16) * 2;
            var ground = new StreamGeometry(); var line = new StreamGeometry(); var dots = new StreamGeometry(); static void Box(StreamGeometryContext c, double x, double y, double w, double h) { if (h <= 0) return; c.BeginFigure(new Point(x, y), true, true); c.LineTo(new Point(x + w, y), false, false); c.LineTo(new Point(x + w, y + h), false, false); c.LineTo(new Point(x, y + h), false, false); }
            using (var g = ground.Open()) using (var l = line.Open()) using (var d = dots.Open())
                for (var x = 0.0; x < w; x += 2)
                {
                    var at = x / w * (v.Count - 1); var i = (int)at; var y0 = v[i] + (v[Math.Min(v.Count - 1, i + 1)] - v[i]) * (at - i); var y = Math.Round((1 - Math.Clamp((y0 - lo) / Math.Max(1e-6, hi - lo), 0, 1)) * (h - 6) / 2) * 2 + 2; if (last < 0) last = y;
                    Box(g, 2 + x, 2 + y, 2, h - y); Box(l, 2 + x, 2 + Math.Min(y, last), 2, Math.Abs(y - last) + 2); for (var q = Math.Max(y + 4, h - deep) + (x / 2 % 2 == 0 ? 0 : 2); q < h; q += 4) Box(d, 2 + x, 2 + q, 2, Math.Min(2, h - q)); last = y;
                }
            ground.Freeze(); line.Freeze(); dots.Freeze(); dc.DrawGeometry(B(C(0x1C5A6B)), null, ground); dc.DrawGeometry(B(Well), null, dots); dc.DrawGeometry(B(Teal), null, line);
        }
    }
    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) => new Land(values, 0, max > 0 ? max : Math.Max(1, values.DefaultIfEmpty(1).Max() * 1.1)) { Height = Math.Max(44, height) };
    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels)
    {
        var land = new Land(pts.Select(p => p.v).ToList(), min ?? pts.Select(p => p.v).DefaultIfEmpty(0).Min() - 2, max ?? pts.Select(p => p.v).DefaultIfEmpty(1).Max() + 2) { Height = height }; if (labels == null) return land;
        var g = new Grid { Margin = new Thickness(0, 2, 0, 0) }; for (var i = 0; i < labels.Length; i++) g.Children.Add(Say(labels[i], Blue).Also(t => t.HorizontalAlignment = i == 0 ? HorizontalAlignment.Left : i == labels.Length - 1 ? HorizontalAlignment.Right : HorizontalAlignment.Center)); if (labels.Length > 3) { g.Children.Clear(); var u = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1 }; foreach (var l in labels) u.Children.Add(Say(l, Blue)); g.Children.Add(u); }
        return Ui.V(0, land, g);
    }
    static readonly uint[] lands = { 0x3A5FBE, 0x7A4FBE, 0x2B7F72, 0x9A5A2B, 0x4A7A35, 0x9A3A5A };
    public override Color MapColor(int i, bool folder) => folder ? C(lands[i % lands.Length]) : C(0x29215F);
    public override ChartPen Chart(string key) => new(key == "heart" ? Teal : Gold, 2, Rounded: false);
}
