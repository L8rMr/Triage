using System.Collections.Generic;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// The few pictures the kit has no name for (a pushpin, the red cross of Delete, an archive box), dot by dot: a digit is one of the
/// sixteen colors, a point is nothing, and a capital after one says how many times it repeats (C is three).
static class Art95
{
    static readonly uint[] colors = { 0x000000, 0x800000, 0x008000, 0x808000, 0x000080, 0x800080, 0x008080, 0xC0C0C0, 0x808080, 0xFF0000, 0x00FF00, 0xFFFF00, 0x0000FF, 0xFF00FF, 0x00FFFF, 0xFFFFFF };
    static readonly Dictionary<string, (int side, string dots)> drawn = new()
    {
        ["pin"] = (16, ".Y0.O00.M0f90.K0f9C0.F0Df9E0.F09I0.F09F00.H09D0.J00990.J08.090.I08.C00.H08.E0.G08.M08.Z.C"),
        ["props"] = (16, ".R8G0.H8fF00.G8fF070.F8fF0D.E8fI0.E8f0Fff0.E8fI0.E8f0Fff0C.C8fE9ff0070.C8fD9f007D0..8f9f9ff07E0..8ff9fD07C0.C8fG0700.D8fH00.E0K.C"),
        ["delete"] = (16, ".Z.H11.I11.D11.G11.F11.E11.H11.C11.J11.11.L1C.M1C.L11.11.J11.C11.H11.E11.F11.G11.D11.I11.Z.G"),
        ["helper"] = (16, ".P8O084N084N084N08f7L808f0L808f00a0I808f0Ca0H808f0Da0G808f0Ca0H808f00a0CaD00808f0L808f8M0Q.P"),
        ["cache"] = (16, ".R8K0.D8fJ0.D8f770D7780.D8f8I0.D0L.D8K0.D8fJ0.D8fbb0Dbb80.D8f8I0.D0L.D8K0.D8fJ0.D8f770D7780.D8f8I0.D0L.."),
        ["backup"] = (16, ".C8I0.F8fH0.F8f6F80.F8f60D680.F8f60aa0680.F8f60aa0680.F80Caa0D.F8f0aD080.F8f0aC0680.F8f60aa0680.F8f66006680.F8f6F80.F8f7F80.F8f7F80.F8f8G0.F0J.C"),
        ["vlist"] = (16, ".Z.G4C.M4C.0J..4C.Z.S4C.M4C.0J..4C.Z.S4C.M4C.0J..4C.Z.."),
        ["stop"] = (32, ".Z.R0H.V001H00.R00119H1100.O0119L110.M019P10.K019R10.I019T10.G019V10.F019Ff9Hf9F10.E019FfC9FfC9F10.D019EfE9DfE9E10.C019GfE99fE9G10..019HfJ9H10..019IfH9I10..019JfF9J10..019JfF9J10..019IfH9I10..019HfJ9H10..019GfE99fE9G10.C019EfE9DfE9E10.D019FfC9FfC9F10.E019Ff9Hf9F10.F019V10.G019T10.I019R10.K019P10.M0119L110.O00119H1100.R001H00.V0H.Z.R"),
    };
    static readonly Dictionary<string, BitmapSource> made = new();

    public static BitmapSource? Get(string name)
    {
        if (made.TryGetValue(name, out var m)) return m; if (!drawn.TryGetValue(name, out var d)) return null;
        var px = new byte[d.side * d.side * 4]; var at = 0;
        for (var i = 0; i < d.dots.Length; i++)
        {
            var c = d.dots[i]; var n = i + 1 < d.dots.Length && d.dots[i + 1] is >= 'A' and <= 'Z' ? d.dots[++i] - 'A' + 1 : 1;
            for (; n > 0; n--, at += 4) if (c != '.') { var v = colors[System.Convert.ToInt32(c.ToString(), 16)]; px[at] = (byte)v; px[at + 1] = (byte)(v >> 8); px[at + 2] = (byte)(v >> 16); px[at + 3] = 255; }
        }
        var b = BitmapSource.Create(d.side, d.side, 96, 96, PixelFormats.Bgra32, null, px, d.side * 4); b.Freeze(); return made[name] = b;
    }
}
