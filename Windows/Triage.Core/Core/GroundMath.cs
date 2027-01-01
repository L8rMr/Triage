using System.Text.Json;

namespace Triage;

/// A plain color, 0 to 255 each.
public readonly record struct Rgb(int R, int G, int B)
{
    public static Rgb? Of(string? hex)
    {
        var t = hex?.Trim('#', ' ');
        return t is { Length: 6 or 8 } && uint.TryParse(t[..6], System.Globalization.NumberStyles.HexNumber, null, out var v) ? new((int)(v >> 16), (int)(v >> 8 & 0xFF), (int)(v & 0xFF)) : null;
    }
    public string Hex => $"{R:X2}{G:X2}{B:X2}";
}

/// The color rules behind "your own background". Tools/wallpapers/ground.py is the original, and Themes/ground.json holds the cases
/// every app's copy is tested with (GroundTests.cs).
public static class GroundMath
{
    static double Lin(double x) { var v = x / 255; return v <= 0.04045 ? v / 12.92 : Math.Pow((v + 0.055) / 1.055, 2.4); }
    static readonly double[] table = Enumerable.Range(0, 256).Select(v => Lin(v)).ToArray();
    static int Enc(double x) { var v = Math.Min(1, Math.Max(0, x)); return (int)Math.Floor((v <= 0.0031308 ? v * 12.92 : 1.055 * Math.Pow(v, 1 / 2.4) - 0.055) * 255 + 0.5); }
    public static double Lum(Rgb c) => 0.2126 * table[c.R] + 0.7152 * table[c.G] + 0.0722 * table[c.B];
    static double Contrast(double a, double b) => (Math.Max(a, b) + 0.05) / (Math.Min(a, b) + 0.05);
    public static double Contrast(Rgb a, Rgb b) => Contrast(Lum(a), Lum(b));

    static (double L, double A, double B) Lab(Rgb c)
    {
        double r = table[c.R], g = table[c.G], b = table[c.B];
        double l = Math.Cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = Math.Cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = Math.Cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
    }
    static Rgb Back(double L, double a, double b)
    {
        static double Cube(double v) => v * v * v;
        double l = Cube(L + 0.3963377774 * a + 0.2158037573 * b), m = Cube(L - 0.1055613458 * a - 0.0638541728 * b), s = Cube(L - 0.0894841775 * a - 1.2914855480 * b);
        return new(Enc(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), Enc(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s), Enc(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s));
    }

    /// c, made lighter (or darker) a hundredth at a time until it's ok.
    static Rgb Walk(Rgb c, bool up, Func<Rgb, bool> ok)
    {
        if (ok(c)) return c;
        var (L, a, b) = Lab(c);
        for (var i = 1; i <= 100; i++)
        {
            var n = L + (up ? 0.01 : -0.01) * i;
            if (n >= 1 || n <= 0) break;
            var k = Math.Min(1, up && L < 1 ? (1 - n) / (1 - L) : L > 0 ? n / L : 1); var d = Back(n, a * k, b * k);
            if (ok(d)) return d;
        }
        return up ? new(255, 255, 255) : new(0, 0, 0);
    }
    /// The nearest shade of `c` that this theme's words can be read on.
    public static Rgb Readable(Rgb c, Rgb ink, Rgb dim, Rgb bg)
    {
        double i = Math.Min(7, Contrast(ink, bg)), d = Math.Min(4.5, Contrast(dim, bg)), li = Lum(ink), ld = Lum(dim);
        return Walk(c, li < Lum(bg), x => { var l = Lum(x); return Contrast(l, li) >= i - 0.005 && Contrast(l, ld) >= d - 0.005; });
    }
    public sealed record Words(Rgb Ink, Rgb Dim, Rgb Bg);
    /// In a theme that comes in both: does this color suit the dark one better? The one that changes it least wins.
    public static bool Darker(Rgb c, Words light, Words dark)
    {
        double Moved(Words w) => Math.Abs(Lab(c).L - Lab(Readable(c, w.Ink, w.Dim, w.Bg)).L);
        return Moved(dark) < Moved(light);
    }
    /// A surface near the page's own color keeps its distance from it, as far as words on it can still be read. Anything further away is left alone.
    public static Rgb Shift(Rgb role, Words w, Rgb ground)
    {
        var (r, b, g) = (Lab(role), Lab(w.Bg), Lab(ground));
        if (Math.Abs(r.L - b.L) > 0.24 || Math.Sqrt((r.A - b.A) * (r.A - b.A) + (r.B - b.B) * (r.B - b.B)) > 0.06) return role;
        double i = Math.Min(6, Contrast(w.Ink, role)), d = Math.Min(3.8, Contrast(w.Dim, role)), li = Lum(w.Ink), ld = Lum(w.Dim);
        return Walk(Back(g.L + r.L - b.L, g.A + r.A - b.A, g.B + r.B - b.B), li < Lum(w.Bg), x => { var l = Lum(x); return Contrast(l, li) >= i - 0.005 && Contrast(l, ld) >= d - 0.005; });
    }
    /// An accent that could be told from the theme's page can still be told from yours.
    public static Rgb Legible(Rgb c, Rgb bg, Rgb ground)
    {
        double t = Math.Min(3, Contrast(c, bg)), g = Lum(ground);
        return Walk(c, g < 0.18, x => Contrast(Lum(x), g) >= t - 0.005);
    }
    /// How well the faintest words must still read over a wallpaper this strong (0 to 1).
    public static double Target(Rgb dim, Rgb ground, double strength) { var o = Contrast(dim, ground); return o <= 3 ? o : o + (3 - o) * strength; }
    /// How much of `mix` can go over the page before the faintest words are hard to read.
    public static double Reach(Rgb mix, Rgb ground, Rgb dim, double target, double most = 0.9)
    {
        bool Ok(double a) => Contrast(0.2126 * Lin(ground.R + (mix.R - ground.R) * a) + 0.7152 * Lin(ground.G + (mix.G - ground.G) * a) + 0.0722 * Lin(ground.B + (mix.B - ground.B) * a), Lum(dim)) >= target;
        if (Ok(most)) return most;
        double lo = 0, hi = most;
        for (var i = 0; i < 20; i++) { var m = (lo + hi) / 2; if (Ok(m)) lo = m; else hi = m; }
        return lo;
    }
    /// Your own picture, squeezed into the range words can be read on: where each channel's 256 values go.
    public static byte[] Photo(Rgb dim, bool light, double target)
    {
        if (light) { var lo = Math.Min(0.95, Math.Max(0, target * (Lum(dim) + 0.05) - 0.05)); return table.Select(v => (byte)Enc(lo + (1 - lo) * v)).ToArray(); }
        var hi = Math.Min(1, Math.Max(0.004, (Lum(dim) + 0.05) / target - 0.05)); return table.Select(v => (byte)Enc(hi * Math.Pow(v, 0.6))).ToArray();
    }
    /// Light and dark change places and hues stay. Twice is where you started, or near it.
    public static Rgb Swap(Rgb c)
    {
        double r = 255 - c.R, g = 255 - c.G, b = 255 - c.B;
        static int Q(double v) => (int)Math.Floor(Math.Min(255, Math.Max(0, v)) + 0.5);
        return new(Q(-0.574 * r + 1.430 * g + 0.144 * b), Q(0.426 * r + 0.430 * g + 0.144 * b), Q(0.426 * r + 1.430 * g - 0.856 * b));
    }

    /// Runs Themes/ground.json: how many cases, and the ones that came out differently here. One step in 255 is rounding.
    public static (int Ran, List<string> Wrong) Check(JsonElement all)
    {
        var wrong = new List<string>(); var ran = 0;
        static bool Near(Rgb a, string? s) => Rgb.Of(s) is { } b && Math.Abs(a.R - b.R) <= 1 && Math.Abs(a.G - b.G) <= 1 && Math.Abs(a.B - b.B) <= 1;
        foreach (var c in all.EnumerateArray())
        {
            ran++;
            string S(string k) => c.GetProperty(k).GetString() ?? ""; Rgb H(string k) => Rgb.Of(S(k)) ?? default;
            (Rgb, string) Two(string k) => (Rgb.Of(c.GetProperty(k)[0].GetString()) ?? default, c.GetProperty(k)[1].GetString() ?? "");
            string name = S("theme") + " " + S("pick"); Rgb bg = H("bg"), ink = H("ink"), dim = H("dim"), g = H("ground"); var t = Target(dim, g, 0.7);
            var mine = Readable(H("pick"), ink, dim, bg); if (!Near(mine, S("ground"))) wrong.Add($"{name} ground {mine.Hex}");
            var (su, suTo) = Two("surface"); var (li, liTo) = Two("line"); var (ac, acTo) = Two("accent");
            if (!Near(Shift(su, new(ink, dim, bg), g), suTo)) wrong.Add(name + " surface");
            if (!Near(Shift(li, new(ink, dim, bg), g), liTo)) wrong.Add(name + " line");
            if (!Near(Legible(ac, bg, g), acTo)) wrong.Add(name + " accent");
            if (Math.Abs(Reach(ink, g, dim, t) - c.GetProperty("inkReach").GetDouble()) > 0.01) wrong.Add(name + " reach");
            var lut = Photo(dim, Lum(ink) < Lum(bg), t); var i = 0;
            foreach (var p in new[] { "000000", "3060C0", "FFFFFF" }) { var q = Rgb.Of(p)!.Value; if (!Near(new(lut[q.R], lut[q.G], lut[q.B]), c.GetProperty("photo")[i++].GetString())) wrong.Add($"{name} photo {p}"); }
            if (!Near(Swap(H("pick")), S("swap"))) wrong.Add(name + " swap");
        }
        return (ran, wrong);
    }
}
