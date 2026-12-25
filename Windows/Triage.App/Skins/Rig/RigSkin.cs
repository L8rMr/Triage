using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using Microsoft.Win32;

namespace Triage.App;

/// Rig, for people who play on a PC: dark plates that butt together, giant numbers you can read from across the room, and one light
/// color that belongs to the player. The light marks the heart, where you are, what's on, and the main button, and nothing else. A
/// warning never uses color: the plate flips, pale with dark words, so it works in any light, red included.
[Skin("rig")]
public sealed partial class RigSkin : Skin
{
    internal static RigSkin? On => Current as RigSkin;
    Color Seam => T.Bg; Color Plate => T.Surface; Color Raise => More("raise", T.Selection); Color Over => More("over", T.Hover); Color Low => More("press", T.Bg); Color Empty_ => More("empty", T.Track); Color Rim => More("edge", T.Dim);
    internal Color Dark => More("dark", Colors.Black); internal Color Ink => More("flipped", T.Ink); internal Color FlipDim => More("flippedDim", T.Bg);
    internal static double Grow => Math.Max(1, Look.TextScale);

    // MARK: The light

    internal static readonly (string name, Color color)[] Lights = { ("Amber", C(0xFFC04A)), ("Coral", C(0xFF9478)), ("Pink", C(0xFF9AC9)), ("Violet", C(0xBFAEFF)), ("Blue", C(0x86BEFF)), ("Aqua", C(0x62D8D2)), ("Green", C(0x85DD88)), ("White", C(0xF6F3EC)) };
    static Color C(uint v) => Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);

    /// The color picked, or Windows' own accent.
    internal static Color Light(Color plate)
    {
        var how = Store.Str("rig.light") ?? "FFC04A"; Color? c = null;
        if (how == "windows") try { using var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\DWM"); if (k?.GetValue("AccentColor") is int v) c = Color.FromRgb((byte)v, (byte)(v >> 8), (byte)(v >> 16)); } catch { }
        else c = Kit.Hex("#" + how);
        return Lift(c ?? Lights[0].color, plate);
    }

    /// A dark color, lightened until it reads on a plate. The hue stays.
    static Color Lift(Color c, Color plate)
    {
        if (Tokens.Contrast(c, plate) >= 5.5) return c;
        static double Lin(byte v) { var x = v / 255.0; return x <= 0.04045 ? x / 12.92 : Math.Pow((x + 0.055) / 1.055, 2.4); }
        static double Gam(double x) => x <= 0.0031308 ? 12.92 * x : 1.055 * Math.Pow(x, 1 / 2.4) - 0.055;
        double r = Lin(c.R), g = Lin(c.G), b = Lin(c.B);
        double l = Math.Cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = Math.Cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = Math.Cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        double L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        for (; L < 0.99; L += 0.01)
            for (var k = 1.0; k > 0; k -= 0.1)
            {
                double l1 = Math.Pow(L + 0.3963377774 * A * k + 0.2158037573 * B * k, 3), m1 = Math.Pow(L - 0.1055613458 * A * k - 0.0638541728 * B * k, 3), s1 = Math.Pow(L - 0.0894841775 * A * k - 1.2914855480 * B * k, 3);
                double R = 4.0767416621 * l1 - 3.3077115913 * m1 + 0.2309699292 * s1, G = -1.2684380046 * l1 + 2.6097574011 * m1 - 0.3413193965 * s1, U = -0.0041960863 * l1 - 0.7034186147 * m1 + 1.7076147010 * s1;
                if (Math.Min(R, Math.Min(G, U)) < -0.002 || Math.Max(R, Math.Max(G, U)) > 1.002) continue;
                byte To(double v) => (byte)Math.Round(255 * Math.Clamp(Gam(Math.Clamp(v, 0, 1)), 0, 1)); var o = Color.FromRgb(To(R), To(G), To(U));
                if (Tokens.Contrast(o, plate) >= 5.5) return o; break;
            }
        return Colors.White;
    }

    protected override void Prepare()
    {
        T.Accent = Light(T.Surface); T.AccentInk = Dark; T.Line = T.Bg; T.LineUp = Empty_; T.Track = T.TrackUp = Empty_; T.Edge = Rim; T.Faint = More("disabled", T.Dim); T.Hover = More("hover", T.Hover); T.WarnInk = Dark; T.WindowEdge = Rim;
        T.Shade = More("shade", T.Shade);
    }
    protected override void Attach() => RigPad.Start();
    protected override void Detach() => RigPad.Stop();
    /// Windows' accent moved, and Triage's light is the same as Windows'.
    internal void Follow() { if (Store.Str("rig.light") == "windows" && Light(Plate) != T.Accent) Look.Reload(); }

    public override bool TakesColors => false;
    public override Color Beat(double bpm) => T.Accent;
    public override Color Series(string key) => T.Ink;

    // MARK: Type

    public override double Size(double asked) => asked switch { <= 12 => 16, < 15 => 18, < 23 => 20, <= 30 => 28, _ => 32 };
    public override double Leading(double size) => size switch { <= 16 => 20, <= 18 => 23, <= 20 => 24, <= 28 => 32, _ => 36 };
    public override FontWeight Weight(FontWeight asked) => asked >= FontWeights.SemiBold ? FontWeights.Bold : asked >= FontWeights.Medium ? FontWeights.SemiBold : FontWeights.Medium;
    public override double IconSize(double asked) => asked <= 11 ? 16 : asked <= 14 ? 18 : asked <= 17 ? 20 : asked <= 20 ? 22 : asked;
    internal Figures Big(string text, double size, Brush? ink = null) => new(text, size * Look.TextScale, NumberFont, FontWeights.ExtraBold, ink, 0.661, size > 100 ? -0.02 : -0.005, false);
    internal static TextBlock Words(string text, double asked = 13, FontWeight? w = null, Brush? ink = null, bool wrap = false) => Ui.T(text, asked, w, ink, wrap: wrap);

    // MARK: Painting

    public override double Corner(Part p) => p switch
    {
        Part.Radio or Part.Badge or Part.Thumb => 99, Part.Choice or Part.MenuItem or Part.Tag or Part.Knob => 3, Part.Card or Part.Need or Part.Panel or Part.Well or Part.Side or Part.Menu => 6, Part.Dialog => 8,
        Part.Nav or Part.NavChild or Part.Row or Part.Line or Part.Tile or Part.Act or Part.Page or Part.Window or Part.Caption or Part.CaptionClose => 0, _ => 4,
    };

    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        var c = Corner(part);
        switch (part)
        {
            // Partial, on things that can't be half on: the same button on another ground. On ink it's dark, on a raised dialog it's a step up.
            case Part.Main:
                if (s.Off) Fill(dc, r, null, Empty_, c, 1.5);
                else if (s.Partial) Fill(dc, r, s.Down ? Low : s.Hover ? Raise : Dark, radius: c);
                else Fill(dc, r, s.Down ? Tokens.Blend(T.Accent, Colors.Black, 0.2) : s.Hover ? Tokens.Blend(T.Accent, Colors.White, 0.25) : T.Accent, radius: c);
                break;
            case Part.Other or Part.Chip or Part.Icon:
                if (part == Part.Icon && s.Partial) { Fill(dc, r, s.Down ? Low : s.On ? Raise : s.Hover && !s.Off ? T.Hover : Colors.Transparent, radius: c); break; }
                if (s.Off) Fill(dc, r, null, Empty_, c, 1.5);
                else Fill(dc, r, s.On ? Ink : s.Down ? Low : s.Partial ? s.Hover ? Tokens.Blend(Empty_, Colors.White, 0.12) : Empty_ : s.Hover ? Over : Raise, radius: c);
                break;
            case Part.Link or Part.Head: if (s.Hover && part == Part.Link) Fill(dc, r, T.Hover, radius: c); break;
            case Part.ChoiceFrame: Fill(dc, r, Seam, radius: c); break;
            case Part.Choice: Fill(dc, r, s.On ? Ink : s.Down ? Low : s.Hover ? Over : Raise, radius: c); break;
            case Part.Nav or Part.NavChild: Fill(dc, r, s.On ? Raise : s.Down ? Low : s.Hover ? T.Hover : Colors.Transparent); break;
            case Part.Row: Fill(dc, r, s.On ? Raise : s.Hover ? T.Hover : Plate); break;
            case Part.Tile: Fill(dc, r, s.Partial ? Ink : s.On ? Raise : s.Down ? Low : s.Hover ? T.Hover : Plate); break;
            case Part.Line: if (s.Partial) Fill(dc, r, Ink, radius: 5); else if (s.Hover || s.Down) Fill(dc, r, s.Down ? Low : T.Hover, radius: 5); break;
            case Part.Act: break;
            case Part.MenuItem: if (s.Hover || s.On) Fill(dc, r, T.Accent, radius: c); break;
            case Part.Tick:
                if (s.On || s.Partial) { Fill(dc, r, s.Off ? Empty_ : T.Accent, radius: c); Check(dc, r, s.Partial, Dark); } else Fill(dc, r, s.Hover ? T.Hover : null, s.Off ? Empty_ : Rim, c, 2);
                break;
            case Part.Radio: if (s.On) Fill(dc, r, null, s.Off ? Empty_ : T.Accent, 99, 7); else Fill(dc, r, null, s.Off ? Empty_ : Rim, 99, 2); break;
            case Part.Switch:
                if (s.On) { Fill(dc, r, s.Off ? Empty_ : T.Accent, radius: c); Fill(dc, new Rect(r.Right - 20, r.Y + 5, 15, r.Height - 10), Dark, radius: 2); }
                else { Fill(dc, r, null, s.Off ? Empty_ : Rim, c, 2); Fill(dc, new Rect(r.X + 5, r.Y + 5, 15, r.Height - 10), s.Off ? Empty_ : Rim, radius: 2); }
                break;
            case Part.Field: Fill(dc, r, Seam, s.Focus ? T.Accent : s.Off ? Empty_ : Rim, c, s.Focus ? 3 : 1.5); return;
            case Part.Thumb: Fill(dc, r, s.Hover || s.Down ? T.Dim : Rim, radius: 99); break;
            case Part.Knob: Fill(dc, r, s.Off ? Empty_ : Ink, radius: c); break;
            case Part.Page or Part.Window: Fill(dc, r, Seam); break;
            case Part.Side or Part.Card: Fill(dc, r, Plate, radius: c); break;
            case Part.Need: Fill(dc, r, Ink, radius: c); break;
            case Part.Well: Fill(dc, r, Raise, radius: c); break;
            case Part.Code: Fill(dc, r, Seam, radius: c); break;
            case Part.Menu: Fill(dc, r, Raise, Rim, c, 1.5); break;
            case Part.Dialog: Fill(dc, r, Raise, Rim, c, 2); break;
            case Part.Panel: Fill(dc, r, Seam, Rim, 8, 1.5); break;
            case Part.Toast: Fill(dc, r, Raise, Rim, c, 1.5); break;
            case Part.Tip or Part.Badge: Fill(dc, r, Ink, radius: c); break;
            case Part.Tag: Fill(dc, r, Raise, radius: c); break;
            case Part.Caption: if (s.Hover || s.Down) Fill(dc, r, s.Down ? Low : Raise); break;
            default: base.Paint(dc, part, r, s with { Focus = false }); break;
        }
        if (s.Focus) FocusRing(dc, part, r);
    }

    protected override void FocusRing(DrawingContext dc, Part part, Rect r)
    {
        var inside = part is Part.Nav or Part.NavChild or Part.Row or Part.Line or Part.Tile or Part.Act or Part.MenuItem or Part.Choice or Part.Caption or Part.CaptionClose or Part.Head; var o = inside ? 0 : 6;
        Fill(dc, new Rect(r.X - o, r.Y - o, r.Width + 2 * o, r.Height + 2 * o), null, part == Part.MenuItem ? Dark : T.Accent, inside ? part == Part.Line ? 5 : 0 : Corner(part) + 5, 3);
    }

    protected override void Check(DrawingContext dc, Rect r, bool partial, Color ink)
    {
        var pen = new Pen(B(ink), 2.8) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round }; Point At(double x, double y) => new(r.X + r.Width * x, r.Y + r.Height * y);
        if (partial) { dc.DrawLine(pen, At(0.3, 0.5), At(0.7, 0.5)); return; }
        var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(At(0.27, 0.52), false, false); c.LineTo(At(0.43, 0.68), true, true); c.LineTo(At(0.74, 0.34), true, true); }
        dc.DrawGeometry(null, pen, g);
    }

    public override Brush InkOf(Part p, State s) => p switch
    {
        Part.Main when !s.Off => B(s.Partial ? Ink : Dark), Part.Choice or Part.Other or Part.Chip or Part.Icon when s.On && !s.Off && !(p == Part.Icon && s.Partial) => B(Dark), Part.MenuItem when s.Hover || s.On => B(Dark), Part.Tile or Part.Line when s.Partial => B(Dark),
        Part.Tip or Part.Badge => B(Dark), _ when s.Off => B(T.Faint), Part.Head => B(s.On || s.Hover ? T.Ink : T.Dim), Part.CaptionClose when s.Hover || s.Down => Brushes.White, _ => B(T.Ink),
    };

    public override Thickness PadOf(Part p) => p switch
    {
        Part.Main or Part.Other => new(14, 0, 14, 0), Part.Link => new(8, 0, 8, 0), Part.Choice => new(12, 0, 12, 0), Part.ChoiceFrame => new(2), Part.Chip => new(12, 0, 12, 0), Part.Nav => new(14, 0, 14, 0), Part.NavChild => new(44, 0, 10, 0),
        Part.Row => new(14, 0, 14, 0), Part.Line => new(14, 0, 14, 0), Part.MenuItem => new(10, 0, 10, 0), Part.Menu => new(7.5), Part.Tag => new(8, 1, 8, 1), Part.Badge => new(4, 0, 4, 0), Part.Card or Part.Need => new(16, 12, 16, 12), Part.Well => new(14, 12, 14, 12),
        Part.Code => new(12, 9, 12, 9), Part.Dialog => new(24), Part.Tip => new(10, 5, 10, 5), Part.Toast => new(16, 0, 10, 0), Part.Field => new(11, 0, 11, 0), Part.Panel => new(0), _ => new(0),
    };
    public override double HeightOf(Part p, bool small = false) => Grow * (p switch
    {
        Part.Main or Part.Other or Part.Link => small ? 32 : 36, Part.Icon or Part.Field or Part.ChoiceFrame => 36, Part.Choice or Part.Chip => 32, Part.Nav => 38, Part.NavChild => 30, Part.Row => 40, Part.Line => 55, Part.MenuItem => 34, Part.Head => 32,
        Part.Tick or Part.Radio or Part.Switch or Part.Knob => 24 / Grow, Part.Badge => 18, Part.Tag => 24, Part.Toast => 48, _ => double.NaN,
    });
    public override bool WholeRows => true;
    public override double KnobWidth => 12;
    public override double BarWidth => 12;
    public override double ThumbInset => 3;

    /// The scroll bar lies over the edge of what scrolls, so nothing moves when it comes.
    public override string MoreStyles => OverBars;
    internal const string OverBars = @"<Style TargetType='ScrollViewer'><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollViewer'><Grid Background='{TemplateBinding Background}'>
<ScrollContentPresenter x:Name='PART_ScrollContentPresenter' Margin='{TemplateBinding Padding}' Content='{TemplateBinding Content}' ContentTemplate='{TemplateBinding ContentTemplate}' CanContentScroll='{TemplateBinding CanContentScroll}'/>
<ScrollBar x:Name='PART_VerticalScrollBar' HorizontalAlignment='Right' Maximum='{TemplateBinding ScrollableHeight}' ViewportSize='{TemplateBinding ViewportHeight}' Value='{Binding VerticalOffset, Mode=OneWay, RelativeSource={RelativeSource TemplatedParent}}' Visibility='{TemplateBinding ComputedVerticalScrollBarVisibility}'/>
<ScrollBar x:Name='PART_HorizontalScrollBar' Orientation='Horizontal' VerticalAlignment='Bottom' Maximum='{TemplateBinding ScrollableWidth}' ViewportSize='{TemplateBinding ViewportWidth}' Value='{Binding HorizontalOffset, Mode=OneWay, RelativeSource={RelativeSource TemplatedParent}}' Visibility='{TemplateBinding ComputedHorizontalScrollBarVisibility}'/>
</Grid><ControlTemplate.Triggers><Trigger Property='Name' Value='PART_ContentHost'><Setter TargetName='PART_ScrollContentPresenter' Property='Margin' Value='0'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>";

    // MARK: Blocks: twenty lamps in a row, with the thin line where Triage speaks up

    public override double MeterHeight => 18;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        // a slider, or something underway
        if (m.Live)
        {
            var y0 = Math.Round(r.Y + (r.Height - 6) / 2); Fill(dc, new Rect(r.X, y0, r.Width, 6), Empty_); Fill(dc, new Rect(r.X, y0, r.Width * Math.Clamp(m.Fraction, 0, 1), 6), T.Accent); return;
        }
        // Raised: on a plate that has flipped
        var lit = m.Raised ? Dark : Ink; var dark = m.Raised ? Color.FromRgb(0xA9, 0xA9, 0xA4) : Empty_; var on = (int)Math.Round(Math.Clamp(m.Fraction, 0, 1) * 20); if (on == 0 && m.Fraction > 0.004) on = 1; var y = Math.Round(r.Y + (r.Height - 10) / 2);
        for (var i = 0; i < 20; i++) { double a = Math.Round(r.X + r.Width * i / 20), b = Math.Round(r.X + r.Width * (i + 1) / 20) - 2; if (b > a) dc.DrawRectangle(B(i < on ? lit : dark), null, new Rect(a, y, b - a, 10)); }
        if (m.Mark is not double k) return;
        var x = Math.Round(r.X + r.Width * Math.Round(Math.Clamp(k, 0.05, 0.95) * 20) / 20) - 2;      // in the gap between two blocks
        Fill(dc, new Rect(x - 2, y - 4, 6, 18), m.Raised ? Ink : Plate); Fill(dc, new Rect(x, y - 4, 2, 18), lit);
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) { if (on) Fill(dc, r, Ink); else Fill(dc, r, null, Rim, 0, 1.5); }

    public override PulseStyle Pulse(PulseSize size)
    {
        var w = size switch { PulseSize.Big => 4.0, PulseSize.Heart => 5, PulseSize.Panel => 3, _ => 2.5 }; var flip = size is PulseSize.Big or PulseSize.Heart;
        return new() { Width = w, Speed = size switch { PulseSize.Big => 125, PulseSize.Heart => 150, _ => 95 }, Gap = w * 8, Old = 0.42, Base = 0.79, Top = size == PulseSize.Heart ? 0.09 : 0.06, Fade = size == PulseSize.Panel ? 14 : 0, Dot = 1.6,
            Color = b => flip && b >= 140 ? Dark : T.Accent, Over = size is PulseSize.Rule or PulseSize.Panel ? Seam : Plate, Grid = size == PulseSize.Heart ? B(Color.FromRgb(0x4A, 0x51, 0x59)) : null };
    }
    public override ChartPen Chart(string key) => new(key == "heart" ? T.Accent : T.Ink, key == "heart" ? 3 : 2.5);
    public override Color MapColor(int i, bool folder) => folder ? Tokens.Blend(Raise, Plate, 0.35 * (i % 3)) : Low;

    // MARK: Pieces

    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small)
    {
        var part = main ? Part.Main : Part.Other; UIElement words = Ui.Lbl(text, 13, FontWeights.SemiBold);
        if (icon != null) words = Ui.H(9, Icon(icon, small ? 11 : 12, null), words);
        return new Press(part, words, act) { Height = HeightOf(part, small), Padding = small ? new Thickness(12, 0, 12, 0) : PadOf(part), Tag = text, VerticalAlignment = VerticalAlignment.Center };
    }
    /// A button with nothing behind it: the arrows, the bell.
    internal Press Bare(string icon, Action act, string tip, double size = 14) => new Press(Part.Icon, Icon(icon, size, null), act, tip) { Partial = true, Width = 36, Height = 36, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center };
    /// Bare unless it stands in a row of buttons (Files), where the page's head gives it its plate.
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on) => base.IconButton(icon, act, tip, size, on).Also(b => { if (b is Press p) p.Partial = true; });
    static T Seams<T>(T frame) where T : FrameworkElement { if (frame is Box { Child: Panel p }) foreach (var (k, i) in p.Children.OfType<FrameworkElement>().Select((k, i) => (k, i))) if (i > 0) k.Margin = new Thickness(2, 0, 0, 0); return frame; }
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false) => Seams(base.Choice(items, current, pick, wide)).Also(f => { if (wide && f is Box { Child: Panel p }) foreach (var b in p.Children.OfType<Press>()) { b.Padding = default; if (items.Count > 2 && b.Content is TextBlock t) t.FontSize = 16.5 * Look.TextScale; } });
    public override FrameworkElement Views(string now, Action<string> pick) => Seams(base.Views(now, pick));
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => { s.Width = 46; });
    public override FrameworkElement Tag(string text, string tone) => new Box(Part.Tag, Words(text, 11, FontWeights.SemiBold)) { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, new TextBlock { Text = n > 9 ? "9+" : n.ToString(), FontFamily = Font, FontSize = 14, FontWeight = FontWeights.Bold, Foreground = B(Dark), LineHeight = 18, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }) { Height = 18, MinWidth = 18, IsHitTestVisible = false };
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(8, Big(value, small ? 52 : 72), Words(unit, 13, FontWeights.Medium, B(T.Dim)).Also(t => t.VerticalAlignment = VerticalAlignment.Bottom));

    /// A number with its unit beside its foot.
    internal FrameworkElement Value(string value, string unit, double size, bool flag = false, double unitSize = 13)
    {
        var n = Big(value, size, flag ? B(Dark) : null); var u = Words(unit, unitSize, FontWeights.Medium, B(flag ? FlipDim : T.Dim)); u.VerticalAlignment = VerticalAlignment.Bottom; u.Margin = new Thickness(Math.Max(5, size / 9), 0, 0, -4 * Look.TextScale); u.LineHeight = double.NaN;
        var d = new DockPanel { HorizontalAlignment = HorizontalAlignment.Left }; DockPanel.SetDock(n, Dock.Left); d.Children.Add(n); d.Children.Add(u); return d;
    }

    /// One plate of a deck.
    internal Border Plated(UIElement? child, Thickness pad, CornerRadius r = default, bool flag = false) => new Border { Child = child, Padding = pad, CornerRadius = r, Background = B(flag ? Ink : Plate), Uid = "plate" }.Also(b => { if (flag) TextElement.SetForeground(b, B(Dark)); });

    /// Plates one under another, with the seam showing between them and the corners rounded at both ends.
    internal sealed class Deck : StackPanel
    {
        public void Add(FrameworkElement e, double seam = 2) { if (Children.Count > 0) e.Margin = new Thickness(0, seam, 0, 0); Children.Add(e); }
        public Deck Round(bool top = true, bool bottom = true)
        {
            var n = Children.Count; if (n == 0) return this;
            foreach (var (c, i) in Children.OfType<FrameworkElement>().Select((c, i) => (c, i)))
            {
                bool t = top && i == 0, b = bottom && i == n - 1;
                if (c is Deck d) d.Round(t, b); else if (c is Border { Uid: "plate" } p) p.CornerRadius = new CornerRadius(t ? 6 : 0, t ? 6 : 0, b ? 6 : 0, b ? 6 : 0);
            }
            return this;
        }
    }

    public override double PageWidth => 1400;
    /// The sentence under a page's title goes on the hint line, where there's always room for one.
    internal readonly Dictionary<string, string> Notes = new();
    string? section;

    public override FrameworkElement PageHead(PageSpec p)
    {
        var known = p.Sentence == null || Nav.All.Any(n => n.Title == p.Name) || Nav.Pinned.Any(n => n.Title == p.Name);
        var title = Words(p.Name == "Settings" && section != null ? section : p.Sentence ?? p.Name, 28, FontWeights.Bold, wrap: true); AutomationProperties.SetHeadingLevel(title, AutomationHeadingLevel.Level1); title.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 42 * Grow, Margin = new Thickness(0, 0, 0, 8) };
        if (p.Actions is FrameworkElement a) { a.VerticalAlignment = VerticalAlignment.Center; a.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); }
        if (!known) { var where = Words(p.Name, 11, ink: B(T.Dim)); where.VerticalAlignment = VerticalAlignment.Bottom; where.Margin = new Thickness(14, 0, 0, 9); DockPanel.SetDock(where, Dock.Right); var w = new WrapPanel { VerticalAlignment = VerticalAlignment.Center }; title.Margin = new Thickness(0, 0, 14, 0); where.Margin = new Thickness(0, 8, 0, 0); w.Children.Add(title); w.Children.Add(where); d.Children.Add(w); }
        else d.Children.Add(title);
        return d;
    }

    public override UIElement Page(PageSpec p)
    {
        if (p.Note != null) { Notes[p.Name] = p.Note; Application.Current?.Dispatcher.BeginInvoke(() => (TriageApplication.Current?.Main?.View as RigShell)?.Say()); }
        if (p.Fill) return base.Page(p) is DockPanel d ? d.Also(x => x.Margin = new Thickness(14, 10, 14, 2)) : base.Page(p);
        var col = new StackPanel { MaxWidth = PageWidth, Margin = new Thickness(14, 10, 14, p.Foot == null ? 14 : 8) }; col.Children.Add(PageHead(p));
        foreach (var b in p.Body) col.Children.Add(b);
        var s = Ui.Scroller(new LeftColumn { Child = col }); if (p.Foot is not FrameworkElement f) return s;
        f.Margin = new Thickness(14, 0, 14, 2); f.MaxWidth = PageWidth; return new FootPanel(s, new LeftColumn { Child = f });
    }

    public override FrameworkElement Foot(string title, string note, UIElement? button) =>
        Plated(Ui.Row(Ui.H(12, Words(title, 13, FontWeights.Bold), Words(note, 11, ink: B(T.Dim))).Also(h => { foreach (FrameworkElement k in h.Children) k.VerticalAlignment = VerticalAlignment.Center; }), button), new Thickness(16, 8, 9, 8), new CornerRadius(6));

    /// The plate at the head of a deck: what it is, and a few words at the end of the line.
    internal Border HeadPlate(string title, string? note)
    {
        UIElement t = Words(title, 16, FontWeights.Bold).Also(x => { x.VerticalAlignment = VerticalAlignment.Center; AutomationProperties.SetHeadingLevel(x, AutomationHeadingLevel.Level2); });
        if (note != null) t = note.Length <= 96 ? Ui.Row(t, Words(note, 11, ink: B(T.Dim)).Also(x => { x.Margin = new Thickness(16, 0, 0, 0); x.VerticalAlignment = VerticalAlignment.Center; })) : Ui.V(2, t, Words(note, 11, ink: B(T.Dim), wrap: true));
        return Plated(t, new Thickness(14, 7, 14, 7)).Also(b => b.MinHeight = 38 * Grow);
    }
    static bool OwnPlates(UIElement e) => e is Deck or Live or Adapt or RowBox or Border { Uid: "plate" } or Border { Child: RowBox } || e is Panel { Children.Count: > 0 } p and (StackPanel) && p.Children.OfType<UIElement>().All(OwnPlates);

    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var d = new Deck { Margin = new Thickness(0, 8 * Look.Density, 0, 0) }; if (title.Length > 0 || note != null) d.Add(HeadPlate(title, note));
        StackPanel? loose = null;      // things that aren't plates yet share one
        foreach (var k in kids.OfType<FrameworkElement>())
        {
            if (OwnPlates(k)) { loose = null; d.Add(k); continue; }
            if (loose == null) { loose = new StackPanel(); d.Add(Plated(loose, new Thickness(14, 12, 14, 12))); }
            loose.Children.Add(k);
        }
        return d.Round();
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var d = new Deck();
        foreach (var r in rows.OfType<FrameworkElement>()) d.Add(r as Border is { Uid: "plate" } own ? own : Plated(r, r is Press ? new Thickness() : new Thickness(14, 0, 14, 0), flag: r is Press { Partial: true }));
        return d.Round();
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(0, Words(title, 13, FontWeights.Bold, wrap: true)); if (!string.IsNullOrEmpty(hint)) words.Children.Add(Words(hint, 11, ink: B(T.Dim), wrap: true).Also(t => t.MaxWidth = 620));
        words.VerticalAlignment = VerticalAlignment.Center;
        return Ui.Row(words, (control as FrameworkElement)?.Also(c => c.Margin = new Thickness(20, 0, 0, 0))).Also(r => { r.MinHeight = 54 * Look.Density; r.Margin = new Thickness(2, 4, 2, 4); });
    }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, Words(title, 13, FontWeights.Bold)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Words(sub, 11, ink: B(T.Dim), wrap: true)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 44 * Look.Density, Margin = new Thickness(0, 6, 0, 6) };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 14, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); }
        if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value)
    {
        var g = new Grid { MinHeight = 28 }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(0.9, GridUnitType.Star), MaxWidth = 210 }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star) });
        g.Children.Add(Words(name, 11, ink: B(T.Dim)).Also(t => t.VerticalAlignment = VerticalAlignment.Center)); var v = Words(value, 13, FontWeights.Medium, wrap: true); v.ToolTip = value; v.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(v, 1); g.Children.Add(v); return g;
    }

    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size) => base.FileIcon(path, kind, dir, size).Also(i => { if (i is KitIcon k) k.Foreground = B(T.Ink); });

    internal static string IconOf(string id) => id switch { "cpu" => "hardware", "gpu" => "processor", "mem" => "memory", "hot" => "sensors", "disk" => "storage", "battery" => "battery", "net" => "network", _ => id };
    /// "268 GB" in giant figures and "free of 994" beside them. Past its mark the whole line flips.
    public override FrameworkElement Line(Reading r) => Line(r, null);
    internal FrameworkElement Line(Reading r, (string label, Action act)? button)
    {
        var flag = r.Past; var dim = B(flag ? FlipDim : T.Dim); var g = new Grid { Height = HeightOf(Part.Line) * Look.Density - 2 }; var k = Grow;
        foreach (var w in new[] { new GridLength(36), new GridLength(104 * k), new GridLength(218 * k), new GridLength(240), new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(28) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c, double left = 0) { e.VerticalAlignment = VerticalAlignment.Center; if (left > 0) e.Margin = new Thickness(left, 0, 0, 0); Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Icon(IconOf(r.Id), 16, null).Also(i => i.HorizontalAlignment = HorizontalAlignment.Left), 0); Put(Ui.Lbl(r.Name, 13, FontWeights.SemiBold), 1); var ram = r.Of.StartsWith("used of"); var of = ram ? r.Of[5..] : r.Of.Length > 0 ? r.Of.Replace(" GB", "") : r.Past ? "" : r.Id switch { "cpu" or "gpu" => "busy", "hot" when r.Fraction > 0 => r.Fraction < 0.7 ? "cool" : "warm", _ => "" };
        Put(Value(ram ? r.Value.Split(' ')[0] : r.Value, of, 40, flag, 11), 2);
        Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, Raised = flag }, 3); var who = Words(r.Who, 13, ink: flag ? B(Dark) : null); Put(who, 4, 16);
        if (button is { } b) Put(new Press(flag ? Part.Main : Part.Other, Ui.Lbl(b.label, 13, FontWeights.SemiBold), b.act) { Partial = flag, Height = 32, Padding = new Thickness(12, 0, 12, 0) }, 5, 12);
        if (r.Open != null) Put(Icon("chevron", 9, dim).Also(i => i.HorizontalAlignment = HorizontalAlignment.Right), 6);
        g.SizeChanged += (_, e) => { var slim = e.NewSize.Width < 960; g.ColumnDefinitions[3].Width = slim ? new GridLength(1, GridUnitType.Star) : new GridLength(240); g.ColumnDefinitions[4].Width = slim ? new GridLength(0) : new GridLength(1, GridUnitType.Star); who.Visibility = slim ? Visibility.Collapsed : Visibility.Visible; };
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}";
        return r.Open == null ? Plated(g, new Thickness(14, 0, 14, 0), flag: flag).Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say) { Partial = flag };
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var flag = r.Past; var g = new Grid { Height = 38 * Grow }; var k = Grow; foreach (var w in new[] { new GridLength(82 * k), new GridLength(1, GridUnitType.Star), new GridLength(96 * k) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Words(r.Name, 13, FontWeights.SemiBold, flag ? B(Dark) : null), 0); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, Raised = flag, Margin = new Thickness(8, 0, 10, 0) }, 1);
        Put(Words(value, 13, FontWeights.SemiBold, flag ? B(Dark) : null).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null;
        return Plated(g, new Thickness(12, 0, 12, 0), flag: flag).Also(p => { p.Margin = new Thickness(0, 0, 0, 2); AutomationProperties.SetName(p, $"{r.Name}, {value}"); });
    }

    public override FrameworkElement Strip(IReadOnlyList<Share> parts) => Plated(base.Strip(parts).Also(s => s.Margin = default), new Thickness(16, 14, 16, 10), new CornerRadius(6)).Also(p => p.Margin = new Thickness(0, 0, 0, 8));
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var d = new DockPanel { Margin = new Thickness(16, 0, 10, 0), LastChildFill = true }; var i = Icon(icon, 26, null); i.Width = i.Height = 26; i.Margin = new Thickness(0, 0, 13, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        d.Children.Add(Ui.V(-1, Ui.Lbl(title, 13, FontWeights.SemiBold), Words(note, 11, ink: B(T.Dim))).Also(v => v.VerticalAlignment = VerticalAlignment.Center));
        return new Press(Part.Tile, d, open, $"{title}. {note}") { MinHeight = 59 * Grow };
    }
    public override FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child) { Padding = new Thickness(pad) };
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button) => Notice(icon, title, text, button, false);
    public override FrameworkElement Trouble(string what, string then, UIElement? button) => Notice("warning", what, then, button, true);
    FrameworkElement Notice(string icon, string title, string text, UIElement? button, bool flag)
    {
        var words = Ui.V(1, Words(title, 13, FontWeights.Bold, flag ? B(Dark) : null, true)); if (text.Length > 0) words.Children.Add(Words(text, 11, ink: B(flag ? FlipDim : T.Dim), wrap: true).Also(t => t.MaxWidth = 720)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 46 }; var i = Icon(icon, 24, B(flag ? Dark : T.Ink)); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 3, 16, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        if (button is FrameworkElement b) { if (flag && b is Press { Part: Part.Main } m) m.Partial = true; b.VerticalAlignment = VerticalAlignment.Center; b.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); }
        d.Children.Add(words); return Plated(d, new Thickness(16, 12, 14, 12), new CornerRadius(6), flag);
    }
    public override FrameworkElement Waiting(string text) => Plated(Words(text, 13, ink: B(T.Dim), wrap: true), new Thickness(16, 14, 16, 14), new CornerRadius(6));

    public override FrameworkElement NeedRow(Need n) => NeedRow(n, null, false);
    /// The one pale bar on the page: it's the thing to look at, so it needs no color.
    internal FrameworkElement NeedRow(Need n, string? lead, bool narrow)
    {
        var d = new DockPanel { Height = 54 * Grow - 0.0 }; var i = Icon(n.Icon, 24, B(Dark)); i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        var go = Ui.H(6); if (n.Later != null) go.Children.Add(new Press(Part.Main, Ui.Lbl("Not Now", 13, FontWeights.SemiBold), n.Later) { Partial = true, Height = HeightOf(Part.Main), VerticalAlignment = VerticalAlignment.Center });
        go.Children.Add(new Press(Part.Main, Ui.H(9, RigShell.Hands == "pad" ? RigShell.Pad('s', 20) : null!, Ui.Lbl(n.Button, 13, FontWeights.SemiBold)), n.Act, $"{n.Button}. {n.Title}") { Partial = true, Height = HeightOf(Part.Main), VerticalAlignment = VerticalAlignment.Center });
        go.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(go, Dock.Right); d.Children.Add(go);
        void Say(string t, double size, FontWeight w, Color c) { var x = Words(t, size, w, B(c)); x.VerticalAlignment = VerticalAlignment.Center; x.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(x, Dock.Left); d.Children.Add(x); }
        d.LastChildFill = false; if (lead != null) Say(lead, 16, FontWeights.Bold, Dark); Say(n.Title.TrimEnd('.') + ".", 13, lead != null ? FontWeights.Normal : FontWeights.Bold, Dark); if (!narrow && n.Detail.Length > 0) { d.LastChildFill = true; Say(n.Detail, 11, FontWeights.Normal, FlipDim); }
        return new Box(Part.Need, d) { Padding = new Thickness(16, 0, 9, 0) };
    }

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort) => base.TableHead(cols, sortKey, ascending, sort).Also(h => { if (h is Border b) { b.Background = B(Plate); b.BorderThickness = default; b.CornerRadius = new CornerRadius(6, 6, 0, 0); Table.NamesFirst((Grid)b.Child, cols, 154); } });
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) => base.TableRow(cols, cells, on, false).Also(r => { r.Margin = new Thickness(0, 2, 0, 0); Table.NamesFirst((Grid)r.Child, cols, 140); });

    // MARK: Floating things

    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel(); v.Children.Add(Words(q.Title, 36, FontWeights.Bold, wrap: true));
        if (q.Rows.Count > 0)
        {
            var d = new StackPanel(); var pics = q.Rows.Any(r => r.Icon.Length > 0);
            foreach (var r in q.Rows)
            {
                var row = new DockPanel { MinHeight = 54 * Grow }; if (pics) { var i = Icon(r.Icon.Length > 0 ? r.Icon : "document", 20, null); i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); row.Children.Add(i); }
                if (r.Amount.Length > 0) { var a = Big(r.Amount, 34); a.VerticalAlignment = VerticalAlignment.Center; a.Margin = new Thickness(14, 0, 0, 0); DockPanel.SetDock(a, Dock.Right); row.Children.Add(a); }
                var w = Ui.V(0, Words(r.Name, 13, FontWeights.Bold, wrap: true)); if (r.Detail.Length > 0) w.Children.Add(Words(r.Detail, 11, ink: B(T.Dim), wrap: true)); w.VerticalAlignment = VerticalAlignment.Center; w.Margin = new Thickness(0, 5, 0, 5); row.Children.Add(w);
                d.Children.Add(new Border { Background = B(Plate), Padding = new Thickness(14, 0, 14, 0), Margin = new Thickness(0, d.Children.Count > 0 ? 2 : 0, 0, 0), Child = row });
            }
            v.Children.Add(new RoundClip(5, d) { Margin = new Thickness(0, 14, 0, 0) });
        }
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 14, 0, 0) });
        if (q.Text.Length > 0) v.Children.Add(Words(q.Text, 13, wrap: true).Also(t => t.Margin = new Thickness(0, 14, 0, 0)));
        v.Children.Add(DialogButtons(q, done).Also(b => b.Margin = new Thickness(0, 22, 0, 0)));
        var box = new Box(Part.Dialog, new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }) { Width = Math.Max(560, q.Width) * Math.Min(1.3, Grow), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) };
        Float(box); return box;
    }
    protected override FrameworkElement DialogButtons(Question q, Action<string?> done) => Ui.H(14, q.Buttons.Select((b, i) =>
    {
        var pad = RigShell.Hands != "pad" ? null : b.main ? RigShell.Pad('s', 20) : i == 0 ? RigShell.Pad('e', 20) : null;
        return (UIElement)new Press(b.main ? Part.Main : Part.Other, Ui.H(9, pad!, Ui.Lbl(b.label, 13, FontWeights.SemiBold)), () => done(b.id), b.label) { Partial = !b.main, Height = 44 * Grow, Padding = new Thickness(18, 0, 18, 0), Name = b.main ? "MainButton" : "" };
    }).ToArray()).Also(h => h.HorizontalAlignment = HorizontalAlignment.Right);

    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 44, Background = Brushes.Transparent }; Caption.Drag(bar, w); bar.Children.Add(Words(title, 16, FontWeights.Bold).Also(t => { t.Margin = new Thickness(16, 0, 60, 0); t.VerticalAlignment = VerticalAlignment.Center; t.IsHitTestVisible = false; }));
        bar.Children.Add(RigShell.Cap(w, Caption.Do.Close).Also(b => b.HorizontalAlignment = HorizontalAlignment.Right)); var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(body);
        return new Border { Background = B(Seam), BorderBrush = B(Raise), BorderThickness = new Thickness(1), Child = d };
    }
}
