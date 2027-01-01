using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// What's under everything: your own background color, a wallpaper, and inverted colors (Settings, Appearance). The rules are
/// GroundMath's. The Mac: Ground.swift.
public static class Ground
{
    public static readonly (string Id, string Title, string What)[] Papers =
    {
        ("longline", "Long Line", "One line that's a pulse, then the city, then a pulse again"), ("waiting", "Waiting Room", "Everybody here is a little unwell"),
        ("platter", "Platter", "A hard disk with its lid off"), ("night", "Night Shift", "The servers are on, and somebody's keeping them company"), ("hot", "Hot Spots", "A circuit board, mapped like mountains"),
    };
    /// "theme.background": the color you picked. "theme.wallpaper": one of ours, or "own". "theme.invert": "smart" (light and dark swap) or "full".
    public static Rgb? Pick => Rgb.Of(Store.Str("theme.background"));
    public static string Paper => Store.Str("theme.wallpaper") ?? "";
    public static double Strength => Store.Dbl("theme.wallpaperStrength", 0.7);
    public static string Turned => Store.Str("theme.invert") ?? "";
    public static bool Smart => Turned == "smart";
    /// Everything here, off.
    public static readonly string[] Settings = { "theme.background", "theme.wallpaper", "theme.wallpaperStrength", "theme.invert" };

    // MARK: Colors

    static readonly ConcurrentDictionary<(string, bool), GroundMath.Words?> words = new();
    static GroundMath.Words? WordsOf(string id, bool dark) => words.GetOrAdd((id, dark), _ =>
    {
        if (Kit.Theme(id) is not { } j || !(j.TryGetProperty(dark ? "dark" : "light", out var c) || j.TryGetProperty(dark ? "light" : "dark", out c))) return null;
        Color? H(string k) => c.TryGetProperty(k, out var v) ? Kit.Hex(v.GetString()) : null;
        if (H("bg") is not { } bg || H("ink") is not { } ink || H("dim") is not { } dim) return null;
        // an ink that's partly see-through is as strong as it looks on the page
        Rgb Solid(Color x) => new(bg.R + (x.R - bg.R) * x.A / 255, bg.G + (x.G - bg.G) * x.A / 255, bg.B + (x.B - bg.B) * x.A / 255);
        return new(Solid(ink), Solid(dim), new(bg.R, bg.G, bg.B));
    });
    static readonly ConcurrentDictionary<(string, bool, Rgb), Rgb> grounds = new();
    /// Your color, in the nearest shade this theme's words can be read on; the theme's own page without one.
    static Rgb? Page(string id, bool dark) => WordsOf(id, dark) is not { } w ? null : Pick is not { } p ? w.Bg : grounds.GetOrAdd((id, dark, p), _ => GroundMath.Readable(p, w.Ink, w.Dim, w.Bg));
    /// In a theme with both, your color says whether it's light or dark. null: nothing to say.
    public static bool? Dark(string id) => Pick is { } p && Kit.Theme(id) is { } j && j.TryGetProperty("light", out _) && j.TryGetProperty("dark", out _) && WordsOf(id, false) is { } l && WordsOf(id, true) is { } d ? GroundMath.Darker(p, l, d) : null;

    static readonly HashSet<string> inks = new() { "dim", "heading", "title", "hint", "disabled", "onCase", "onCover", "onPlastic", "onWell", "onWellDim", "bold", "strong", "yours", "screenText", "glowText", "orangeText", "flippedDim", "litDim", "pen", "phoneDetail", "phoneValue", "shade", "shadow", "veil", "windowEdge" };
    static readonly HashSet<string> accents = new() { "accent", "good", "busy", "warn", "link", "heart", "heat", "phoneLink" };
    /// One of the kit's colors, moved to suit your background.
    public static Color Dress(Color c, string name, string id, bool dark)
    {
        if (Pick == null || inks.Contains(name) || name.Contains("ink", StringComparison.OrdinalIgnoreCase) || WordsOf(id, dark) is not { } w || Page(id, dark) is not { } g) return c;
        var was = new Rgb(c.R, c.G, c.B); var now = name == "bg" ? g : accents.Contains(name) ? GroundMath.Legible(was, w.Bg, g) : GroundMath.Shift(was, w, g);
        return Color.FromArgb(c.A, (byte)now.R, (byte)now.G, (byte)now.B);
    }

    // MARK: Wallpaper

    public static string Own => Path.Combine(Store.Dir, "wallpaper.jpg");
    static (string Key, BitmapSource Image)? made;

    /// The wallpaper as this theme wears it, for a page that's wide or tall. `small`: for the little pictures in Settings.
    public static BitmapSource? Image(string paper, bool wide, bool small = false)
    {
        if (paper == "") return null;
        var id = Look.Theme.Id; var dark = Look.Dark;
        if (WordsOf(id, dark) is not { } w || Page(id, dark) is not { } g) return null;
        var s = Skin.Current; var key = $"{paper}|{wide}|{id}|{dark}|{g.Hex}|{Strength}|{s.Accent}|{Smart}|{(paper == "own" && File.Exists(Own) ? File.GetLastWriteTimeUtc(Own).Ticks : 0)}";
        if (!small && made is { } m && m.Key == key) return m.Image;
        try
        {
            BitmapSource? o;
            if (paper == "own")
            {
                if (!File.Exists(Own)) return null;
                var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.CreateOptions = BitmapCreateOptions.IgnoreImageCache; if (small) b.DecodePixelWidth = 260; b.UriSource = new Uri(Own); b.EndInit();
                // with light and dark swapped, the picture is for the page as it ends up, and is turned over once more on the way
                var dim = Smart ? GroundMath.Swap(w.Dim) : w.Dim; var page = Smart ? GroundMath.Swap(g) : g; var light = (GroundMath.Lum(w.Ink) < GroundMath.Lum(w.Bg)) != Smart; var turn = Smart;
                var lut = GroundMath.Photo(dim, light, GroundMath.Target(dim, page, Strength));
                o = Redraw(b, 1, (px, i) => { px[i] = lut[px[i]]; px[i + 1] = lut[px[i + 1]]; px[i + 2] = lut[px[i + 2]]; if (turn) Turn(px, i); });
            }
            else
            {
                using var f = Kit.Open($"wallpapers/{paper}-{(wide ? "wide" : "tall")}.png"); if (f == null) return null;
                var b = BitmapFrame.Create(f, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad);
                var ac = new Rgb(s.Accent.R, s.Accent.G, s.Accent.B); var go = GroundMath.Target(w.Dim, g, Strength); double a = GroundMath.Reach(w.Ink, g, w.Dim, go), k = GroundMath.Reach(ac, g, w.Dim, go);
                double[] Mix(int x, int y) => Enumerable.Range(0, 256).Select(v => x + (y - x) * a * v / 255).ToArray();
                double[] r = Mix(g.R, w.Ink.R), gr = Mix(g.G, w.Ink.G), bl = Mix(g.B, w.Ink.B);
                o = Redraw(b, small ? 260.0 / b.PixelWidth : 1, (px, i) =>
                {
                    int v = px[i + 2]; var c = px[i + 1] / 255.0 * k;
                    px[i + 2] = (byte)(r[v] + (ac.R - r[v]) * c); px[i + 1] = (byte)(gr[v] + (ac.G - gr[v]) * c); px[i] = (byte)(bl[v] + (ac.B - bl[v]) * c);
                });
            }
            if (!small) made = (key, o);
            return o;
        }
        catch (Exception e) { Store.Trouble("drawing the wallpaper", e); return null; }
    }
    static BitmapSource Redraw(BitmapSource b, double scale, Action<byte[], int> each)
    {
        if (scale < 1) b = new TransformedBitmap(b, new ScaleTransform(scale, scale));
        var f = new FormatConvertedBitmap(b, PixelFormats.Bgr32, null, 0); int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h * 4];
        f.CopyPixels(px, w * 4, 0);
        for (var i = 0; i < px.Length; i += 4) each(px, i);
        var o = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgr32, null, px, w * 4); o.Freeze();
        return o;
    }
    static void Turn(byte[] px, int i) { var c = GroundMath.Swap(new(px[i + 2], px[i + 1], px[i])); px[i] = (byte)c.B; px[i + 1] = (byte)c.G; px[i + 2] = (byte)c.R; }

    /// Anything of yours under the page?
    public static bool Any => Pick != null || Paper != "";
    /// For a shell that paints its own page: your wallpaper, or your color, or `page`, the color it has anyway.
    public static Brush Under(Color page)
    {
        if (Paper != "" && Image(Paper, true) is { } i) { var b = new ImageBrush(i) { Stretch = Stretch.UniformToFill }; b.Freeze(); return b; }
        return Plain(page);
    }
    /// Only the color, for a word that covers a line behind it.
    public static Brush Plain(Color page) => Skin.B(Pick != null && Page(Look.Theme.Id, Look.Dark) is { } g ? Color.FromRgb((byte)g.R, (byte)g.G, (byte)g.B) : page);

    /// Over a theme's own page, under everything on it.
    public static void Draw(DrawingContext dc, Rect r)
    {
        if (Paper == "" || r.Width < 240 || r.Height < 160 || Image(Paper, r.Width > r.Height * 0.85) is not { } i) return;
        dc.DrawRectangle(new ImageBrush(i) { Stretch = Stretch.UniformToFill, AlignmentX = AlignmentX.Center, AlignmentY = AlignmentY.Center }, null, r);
    }

    /// Your own picture: a copy is kept with Triage, no bigger than it needs to be and without where it was taken. Returns what went wrong.
    public static string? Keep(string from)
    {
        try
        {
            var first = BitmapDecoder.Create(new Uri(from), BitmapCreateOptions.DelayCreation, BitmapCacheOption.None).Frames[0]; var turn = 0;
            try { if (first.Metadata is BitmapMetadata m && m.ContainsQuery("System.Photo.Orientation") && m.GetQuery("System.Photo.Orientation") is ushort n) turn = n is 6 or 5 ? 90 : n is 3 or 4 ? 180 : n is 8 or 7 ? 270 : 0; } catch { }
            BitmapSource b = first; var k = 3000.0 / Math.Max(b.PixelWidth, b.PixelHeight);
            var t = new TransformGroup(); if (k < 1) t.Children.Add(new ScaleTransform(k, k)); if (turn != 0) t.Children.Add(new RotateTransform(turn));
            b = new FormatConvertedBitmap(new TransformedBitmap(b, t), PixelFormats.Bgr24, null, 0);
            var e = new JpegBitmapEncoder { QualityLevel = 90 }; e.Frames.Add(BitmapFrame.Create(b, null, null, null));
            using var o = File.Create(Own + ".new"); e.Save(o); o.Close(); File.Move(Own + ".new", Own, true);
            return null;
        }
        catch { return "That file isn't a picture Triage can open."; }
    }

    // MARK: Inverted colors

    /// A picture for a window that's turned over afterward, so it comes out as it was. Only when light and dark are swapped.
    public static BitmapSource Natural(BitmapSource b)
    {
        if (!Smart) return b;
        var f = new FormatConvertedBitmap(b, PixelFormats.Bgra32, null, 0); int w = f.PixelWidth, h = f.PixelHeight; var px = new byte[w * h * 4];
        f.CopyPixels(px, w * 4, 0);
        for (var i = 0; i < px.Length; i += 4) Turn(px, i);
        var o = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); o.Freeze();
        return o;
    }

    /// Put on a window's contents. null while colors are as they should be.
    public static Effect? Effect => Turned is "smart" or "full" && Turner.Shader is { } s ? new Turner(s, Turned == "full") : null;
    /// Over something that has to stay as it is (a code a camera reads).
    public static Effect? Upright => Smart ? Effect : null;

    /// Our other windows (questions, Help, the tray panel) turn over too. The main one does it itself (Shell.cs); what's drawn over a game or
    /// over the screen stays as it is.
    public static void Watch()
    {
        EventManager.RegisterClassHandler(typeof(Window), FrameworkElement.LoadedEvent, new RoutedEventHandler((o, _) => Wear((Window)o)));
        Look.Changed += () => { foreach (Window w in Application.Current.Windows) Wear(w); };
    }
    static void Wear(Window w)
    {
        if (w is Shell or GameOverlay or TextGrab || VisualTreeHelper.GetChildrenCount(w) == 0 || VisualTreeHelper.GetChild(w, 0) is not UIElement e) return;
        if (Effect is { } now) e.Effect = now; else if (e.Effect is Turner) e.Effect = null;
    }

    sealed class Turner : ShaderEffect
    {
        static readonly DependencyProperty InputProperty = RegisterPixelShaderSamplerProperty("Input", typeof(Turner), 0);
        static readonly DependencyProperty FullProperty = DependencyProperty.Register("Full", typeof(double), typeof(Turner), new UIPropertyMetadata(0.0, PixelShaderConstantCallback(0)));
        public Turner(PixelShader s, bool full) { PixelShader = s; UpdateShaderValue(InputProperty); UpdateShaderValue(FullProperty); SetValue(FullProperty, full ? 1.0 : 0.0); }

        const string Source = @"sampler2D s : register(s0); float4 k : register(c0);
float4 main(float2 uv : TEXCOORD) : COLOR {
  float4 c = tex2D(s, uv); float3 v = c.a - c.rgb;
  float3 h = float3(dot(v, float3(-0.574, 1.430, 0.144)), dot(v, float3(0.426, 0.430, 0.144)), dot(v, float3(0.426, 1.430, -0.856)));
  return float4(min(max(lerp(h, v, k.x), 0), c.a), c.a); }";

        // the compiler comes with Windows; level 2 also runs without a graphics card (over Remote Desktop, say)
        [DllImport("d3dcompiler_47.dll")] static extern int D3DCompile([MarshalAs(UnmanagedType.LPStr)] string source, IntPtr length, string? name, IntPtr defines, IntPtr include, [MarshalAs(UnmanagedType.LPStr)] string entry, [MarshalAs(UnmanagedType.LPStr)] string target, uint f1, uint f2, out IBlob? code, out IBlob? errors);
        [ComImport, Guid("8BA5FB08-5195-40e2-AC58-0D989C3A0102"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IBlob { [PreserveSig] IntPtr Pointer(); [PreserveSig] IntPtr Size(); }

        static PixelShader? shader; static bool tried;
        public static PixelShader? Shader
        {
            get
            {
                if (tried) return shader;
                tried = true;
                try
                {
                    if (D3DCompile(Source, (IntPtr)Source.Length, null, IntPtr.Zero, IntPtr.Zero, "main", "ps_2_0", 0, 0, out var code, out _) < 0 || code == null) throw new InvalidOperationException("the color shader didn't compile");
                    var b = new byte[(int)code.Size()]; Marshal.Copy(code.Pointer(), b, 0, b.Length);
                    shader = new PixelShader(); shader.SetStreamSource(new MemoryStream(b));
                }
                catch (Exception e) { Store.Trouble("inverting colors", e); }
                return shader;
            }
        }
    }
}
