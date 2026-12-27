using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace Triage.App;

// What the case is made of. All of it is our own drawing.

public sealed partial class SlumberSkin
{
    /// A pan of color in a silver ring, with a white picture or letter on it. The ring stands outside its size.
    internal sealed class Pan : Grid
    {
        public Pan(SlumberSkin k, Color color, double size, FrameworkElement inside)
        {
            Width = Height = size; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; IsHitTestVisible = false; Children.Add(new Face(k, color)); Children.Add(inside);
        }
        public Pan(SlumberSkin k, string icon, Color color, double size) : this(k, color, size, Picture(k, icon, Math.Round(size * 0.56))) { }
        static FrameworkElement Picture(SlumberSkin k, string icon, double size)
        {
            var name = Kit.Name(icon) ?? "info"; var g = new Grid { Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };
            g.Children.Add(new KitIcon(name, size) { Foreground = B(Color.FromArgb(70, 0, 0, 0)), RenderTransform = new TranslateTransform(0, 1) }); g.Children.Add(new KitIcon(name, size) { Foreground = Brushes.White }); return g;
        }
        sealed class Face : FrameworkElement
        {
            readonly SlumberSkin k; readonly Color color; public Face(SlumberSkin k, Color color) { this.k = k; this.color = color; }
            protected override void OnRender(DrawingContext dc)
            {
                var r = ActualWidth / 2; if (r < 3) return; var m = new Point(r, r); var wide = r < 14 ? 1.5 : 2.0; dc.DrawEllipse(B(k.Metal(3)), null, m, r + wide + 1.5, r + wide + 1.5); dc.DrawEllipse(B(k.T.Dark ? C(0xD8C4D0) : Colors.White), null, m, r + wide, r + wide); dc.DrawEllipse(B(color), null, m, r, r);
                Inner(dc, new Rect(0, 0, r * 2, r * 2), 99, -4 * r / 18, 5 * r / 18, Color.FromArgb(52, 0, 0, 0), 4); dc.DrawEllipse(k.Made("shine", () => Glow(0.36, 0.26, 0.97, (A(Colors.White, 0.67), 0), (A(Colors.White, 0.67), 0.08), (A(Colors.White, 0), 0.34))), null, m, r, r);
            }
        }
    }
    internal Pan PanFor(string icon, string key, double size) => new(this, icon, PanOf(key), size);

    /// A tube of lip gloss lying down: clear plastic rounded at the left, gloss from the left with a few flecks, a dark mark where Triage
    /// speaks up, and a ridged silver cap when there's room for one.
    internal sealed class Tube : FrameworkElement
    {
        readonly double part; readonly string id; readonly double? mark; readonly bool cap; readonly double tall;
        public Tube(double part, string id, double? mark = null, double tall = 28, bool cap = true) { this.part = double.IsFinite(part) ? part : 0; this.id = id; this.mark = mark; this.tall = tall; this.cap = cap; Height = tall + 2; VerticalAlignment = VerticalAlignment.Center; IsHitTestVisible = false; }
        public Tube(Reading r, double tall = 28, bool cap = true) : this(r.Fraction, r.Id, r.Mark, tall, cap) { }
        protected override void OnRender(DrawingContext dc) => Draw(Me, dc, new Rect(0, 0, ActualWidth, tall), part, GlossOf(id), mark, cap, Pick(id, 5));

        static readonly Dictionary<int, Geometry[]> sets = new();
        /// Flecks for one tube, a layer for each color, scattered the same way every time.
        static Geometry[] Scatter(int seed)
        {
            if (sets.TryGetValue(seed, out var was)) return was; var r = new Random(seed * 77 + 5); var o = Enumerable.Range(0, 4).Select(_ => new StreamGeometry()).ToArray(); var pens = o.Select(g => g.Open()).ToArray();
            for (var i = 0; i < 46; i++) { double s = new[] { 0.7, 0.9, 1.1, 1.5 }[r.Next(4)], x = r.NextDouble() * 330, y = r.NextDouble() * 20; var p = pens[r.Next(4)]; for (var turn = -1; turn < 6; turn++) Fleck(p, x + turn * 330, y, s); }      // the same again every 330, so they can drift for good
            foreach (var q in pens) ((IDisposable)q).Dispose(); foreach (var g in o) g.Freeze(); return sets[seed] = o;
        }
        internal static void Fleck(StreamGeometryContext c, double x, double y, double s) { c.BeginFigure(new Point(x, y - s), true, true); c.LineTo(new Point(x + s, y), false, false); c.LineTo(new Point(x, y + s), false, false); c.LineTo(new Point(x - s, y), false, false); }

        /// `shift`: how far the flecks have drifted, for something underway.
        internal static void Draw(SlumberSkin k, DrawingContext dc, Rect r, double part, (Color a, Color z) gloss, double? mark, bool cap, int seed, double shift = 0)
        {
            var s = r.Height / 28; if (r.Width < 10 || s < 0.2) return; cap = cap && r.Width >= 140; var end = cap ? Math.Round(58 * s) : 0; var g = new Rect(r.X, r.Y, r.Width - end, r.Height); double round = 14 * s, tight = cap ? 5 * s : round; var glass = Corners(g, round, tight, tight, round); var soft = B(A(k.Shady, k.T.Dark ? 0.3 : 0.10));
            foreach (var d in new[] { 1.0, 2.0 }) { dc.DrawGeometry(soft, null, Corners(Move(g, 0, d), round, tight, tight, round)); if (cap) Box(dc, new Rect(g.Right, r.Y + 2 * s + d, end, 24 * s), 5 * s, soft); }
            dc.DrawGeometry(k.Made("glass", () => Down((k.More("glass1", Colors.White), 0), (k.More("glass2", C(0xFFEAF4)), 0.45), (k.More("glass3", C(0xF8CFE3)), 1))), null, glass);
            var room = new Rect(g.X + 4 * s, g.Y + 4 * s, Math.Max(0, g.Width - 8 * s), 20 * s); var w = room.Width * Math.Clamp(part, 0, 1); if (part > 0.001) w = Math.Max(w, 5 * s);
            if (w > 0.5)
            {
                var full = part > 0.985; var fill = Corners(new Rect(room.X, room.Y, w, room.Height), 10 * s, full && !cap ? 10 * s : 4 * s, full && !cap ? 10 * s : 4 * s, 10 * s); dc.DrawGeometry(k.Made($"gloss{gloss.a}{gloss.z}", () => Down((gloss.a, 0), (gloss.z, 1))), null, fill);
                if (k.Glitters) { dc.PushClip(fill); dc.PushTransform(new TranslateTransform(room.X + shift, room.Y)); var l = Scatter(seed % 5); for (var i = 0; i < 4; i++) dc.DrawGeometry(B(A(Flecks[i], 0.75)), null, l[i]); dc.Pop(); dc.Pop(); }
            }
            Box(dc, new Rect(g.X + 12 * s, g.Y + 5 * s, Math.Max(0, g.Width - 20 * s), 5 * s), 9, B(A(Colors.White, k.T.Dark ? 0.26 : 0.72)));
            if (mark is double m) { var x = Math.Round(room.X + room.Width * Math.Clamp(m, 0, 1)) - 1; dc.DrawRectangle(B(k.Deep), null, new Rect(x, g.Y, 2, g.Height)); }
            dc.DrawGeometry(null, P(k.Edge, 1.5), Corners(In(g, 0.75), round - 0.75, tight - 0.75, tight - 0.75, round - 0.75)); if (!cap) return;
            var c = new Rect(g.Right, r.Y + 2 * s, end, 24 * s); dc.DrawGeometry(k.Made("cap", () => Down((k.Metal(0), 0), (Tokens.Blend(k.Metal(1), k.Metal(0), 0.3), 0.35), (k.Metal(3), 0.7), (k.Metal(4), 1))), P(k.MetalEdge, 1), Corners(In(c, 0.5), 2 * s, 6 * s, 6 * s, 2 * s)); var rib = B(A(C(0x8E9AA8), k.T.Dark ? 0.45 : 0.3));
            for (var x = c.X + 5; x < c.Right - 3; x += 6) dc.DrawRectangle(rib, null, new Rect(Math.Round(x), c.Y + 1, 1, c.Height - 2));
        }
    }

    /// The mirror's silver frame and its glass.
    internal sealed class Frame : FrameworkElement
    {
        readonly SlumberSkin k; readonly double wide, round; public Frame(SlumberSkin k, double wide = 7, double round = 30) { this.k = k; this.wide = wide; this.round = round; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc)
        {
            var r = new Rect(RenderSize); if (r.Width < 30 || r.Height < 20) return; Under(dc, r, round, wide > 5 ? 5 : 2, wide > 5 ? 11 : 4, A(k.Shady, k.T.Dark ? 0.45 : 0.27), 10); Box(dc, In(r, -1.5), round + 1.5, B(k.MetalEdge));
            Box(dc, r, round, Slant(r, 135, (k.Metal(0), 0), (k.Metal(1), 0.22), (k.Metal(2), 0.4), (k.Metal(3), 0.62), (k.Metal(4), 0.8), (k.Metal(5), 1))); k.Glass(dc, In(r, wide), round - wide);
        }
    }
    /// Seven warm bulbs along the mirror's top edge. They say how the computer is: warm when Calm, amber when Busy, violet when Working hard.
    internal sealed class Bulbs : FrameworkElement
    {
        readonly SlumberSkin k; readonly int level; public Bulbs(SlumberSkin k, int level) { this.k = k; this.level = level; IsHitTestVisible = false; Height = 20; VerticalAlignment = VerticalAlignment.Top; }
        protected override void OnRender(DrawingContext dc)
        {
            var w = ActualWidth; if (w < 160) return; var n = w < 560 ? 5 : 7; var (a, b, c, light) = level switch { 0 => (Lamp[0], Lamp[1], Lamp[2], C(0xFFE48F)), 1 => (C(0xFFF6E8), C(0xFFC27A), C(0xF08A1A), C(0xFFA53D)), _ => (C(0xF6EFFF), C(0xCDAEFF), C(0x8A4FE0), C(0xB286FF)) };
            var glow = k.Made("glow" + level, () => Glow(0.5, 0.5, 0.5, (A(light, 0.85), 0), (A(light, 0.8), 0.42), (A(light, 0.32), 0.68), (A(light, 0), 1))); var face = k.Made("bulb" + level, () => Glow(0.4, 0.35, 0.88, (a, 0), (a, 0.3), (b, 0.55), (c, 1)));
            for (var i = 0; i < n; i++) { var m = new Point(62 + i * (w - 124) / (n - 1), 10); dc.DrawEllipse(glow, null, m, k.T.Dark ? 30 : 25, k.T.Dark ? 30 : 25); dc.DrawEllipse(B(k.Metal(1)), null, m, 12, 12); dc.DrawEllipse(face, null, m, 10, 10); }
        }
    }
    /// The pulse in a mirror, with whatever stands beside it. `left`: how much of the glass the words take.
    internal FrameworkElement Mirror(PulseSize size, double tall, double left, FrameworkElement? words, bool bulbs)
    {
        var g = new Grid { Height = tall }; g.Children.Add(new Frame(this)); var line = Ui.Pulse(size); line.Margin = new Thickness(7 + left, 13, 21, 13); g.Children.Add(line); if (words != null) { words.IsHitTestVisible = false; g.Children.Add(words); }
        if (bulbs) g.Children.Add(new Live(() => new Bulbs(this, BpmWord.Level(Vitals.Bpm))) { Margin = new Thickness(0, -12, 0, 0), VerticalAlignment = VerticalAlignment.Top, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, IsHitTestVisible = false }); return g;
    }
    /// The small one, without bulbs.
    internal Grid SmallMirror(PulseLine line, double tall)
    {
        line.Margin = new Thickness(9, 5, 9, 5); line.Height = double.NaN; return new Grid { Height = tall, Children = { new Frame(this, 4, 16), line } };
    }

    /// The plastic: three steps of pink, a light lip inside a dark edge, and glitter wherever nothing stands on it. The color and the
    /// glitter are one picture, drawn once for each size.
    internal sealed class Plastic : FrameworkElement
    {
        readonly SlumberSkin k; readonly double round; ImageSource? pic; Size at; DispatcherTimer? wait;
        /// Where words and pages stand: no glitter there.
        public Func<Size, IEnumerable<Rect>>? Quiet;
        public Plastic(SlumberSkin k, double round) { this.k = k; this.round = round; IsHitTestVisible = false; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality); Unloaded += (_, _) => wait?.Stop(); }
        void Make(double w, double h)
        {
            var r = new Rect(0, 0, w, h); var c = k.Case; var v = new DrawingVisual(); var quiet = Quiet?.Invoke(new Size(w, h)).ToList() ?? new();
            using (var dc = v.RenderOpen())
            {
                dc.DrawRectangle(Slant(r, 170, (c[0], 0), (c[1], 0.4), (c[2], 1)), null, r); Inner(dc, r, round, -8, 16, A(Tokens.Blend(c[3], c[2], 0.15), k.T.Dark ? 0.8 : 0.53), 20);
                if (k.Glitters)
                {
                    // 40 flecks to every 200 by 200: they keep their places while the window grows
                    var pens = new Dictionary<int, (StreamGeometry g, StreamGeometryContext c)>();
                    for (var gx = 0; gx * 200 < w; gx++) for (var gy = 0; gy * 200 < h; gy++)
                    {
                        var d = new Random(gx * 7919 + gy * 104729 + 3); for (var i = 0; i < 40; i++)
                        {
                            double x = gx * 200 + d.NextDouble() * 200, y = gy * 200 + d.NextDouble() * 200, s = new[] { 0.7, 0.9, 1.1, 1.5 }[d.Next(4)]; var layer = d.Next(4) * 3 + d.Next(3); if (x > w - 6 || y > h - 6 || x < 6 || y < 6 || quiet.Any(q => q.Contains(x, y))) continue;
                            if (!pens.TryGetValue(layer, out var p)) { var g = new StreamGeometry(); pens[layer] = p = (g, g.Open()); } Tube.Fleck(p.c, x, y, s);
                        }
                    }
                    foreach (var (layer, p) in pens) { ((IDisposable)p.c).Dispose(); p.g.Freeze(); dc.DrawGeometry(B(A(Flecks[layer / 3], (0.45 + layer % 3 * 0.22) * (k.T.Dark ? 0.75 : 1))), null, p.g); }
                }
            }
            var z = Demo.On ? 2 : Math.Clamp(Skin.Dpi, 1, 2); z = Math.Min(z, Math.Sqrt(8_000_000 / Math.Max(1, w * h))); var b = new RenderTargetBitmap(Math.Max(1, (int)(w * z)), Math.Max(1, (int)(h * z)), 96 * z, 96 * z, PixelFormats.Pbgra32); b.Render(v); b.Freeze(); pic = b; at = new Size(w, h);
        }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight; if (w < 20 || h < 20) return; if (pic == null) Make(w, h); else if (at != RenderSize) { wait ??= Again(); wait.Stop(); wait.Start(); }
            var r = new Rect(0, 0, w, h); var c = k.Case; var face = new ImageBrush(pic) { Stretch = Stretch.Fill }; face.Freeze(); Box(dc, r, round, face); Ring(dc, In(r, 2), Math.Max(0, round - 2), c[4], 3); Inner(dc, In(r, 2), Math.Max(0, round - 2), 3, 3, A(Colors.White, k.T.Dark ? 0.28 : 1), 4); Ring(dc, r, round, c[3], 2);
        }
        DispatcherTimer Again() { var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(160) }; t.Tick += (_, _) => { t.Stop(); if (IsVisible) { Make(ActualWidth, ActualHeight); InvalidateVisual(); } }; return t; }
    }
    /// A place sunk into the case: the page, and the tray.
    internal sealed class Sunk : FrameworkElement
    {
        readonly SlumberSkin k; readonly Brush fill; readonly double round, down, blur; public Sunk(SlumberSkin k, Brush fill, double round, double down, double blur) { this.k = k; this.fill = fill; this.round = round; this.down = down; this.blur = blur; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc) { var r = new Rect(RenderSize); if (r.Width < 20 || r.Height < 20) return; Box(dc, Move(r, 0, 1), round, B(A(Colors.White, k.T.Dark ? 0.12 : 0.5))); Box(dc, r, round, fill); Inner(dc, r, round, down, blur, A(Tokens.Blend(k.Case[3], k.Inside, 0.5), k.T.Dark ? 0.7 : 0.4), 12); }
    }

    // MARK: Sparkles and clips

    /// A four-pointed glint in the plastic.
    internal static Sketch Glint(double size, Color c) => new(size * 2, 20, 20, new Sketch.Stroke("M10 0 C10.9 7.8 12.2 9.1 20 10 C12.2 10.9 10.9 12.2 10 20 C9.1 12.2 7.8 10.9 0 10 C7.800 9.100 9.100 7.800 10 0 Z", 0, c)) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top };
    /// A butterfly clip.
    internal static Sketch Clip(double width, double turn, Color wing, Color light)
    {
        const string left = "M29 24 C24 6 6 1 3 9 C0 17 7 27 28 26 C10 27 7 38 14 43 C21 48 28 37 29 26 Z", right = "M31 24 C36 6 54 1 57 9 C60 17 53 27 32 26 C50 27 53 38 46 43 C39 48 32 37 31 26 Z", bright = "M27 21 C22 11 13 8 11 12 C9 16 16 21 27 21 Z M33 21 C38 11 47 8 49 12 C51 16 44 21 33 21 Z", pin = "M30 13 A2.5 2.5 0 0 1 32.5 15.5 V37.5 A2.5 2.5 0 0 1 27.5 37.5 V15.5 A2.5 2.5 0 0 1 30 13 Z";
        return new Sketch(width, 60, 48, new(left, 0, wing), new(right, 0, wing), new(left, 2, plum), new(right, 2, plum), new(bright, 0, light), new(pin, 0, Colors.White), new(pin, 2, plum)) { RenderTransformOrigin = new Point(0.5, 0.5), RenderTransform = new RotateTransform(turn), IsHitTestVisible = false };
    }

    /// Bubbly white words with a plum edge, for the plastic. They end in "…" when there isn't room.
    internal sealed class Outlined : FrameworkElement
    {
        readonly string text; readonly double size; readonly FormattedText shape; public double Room = double.PositiveInfinity;
        public Outlined(SlumberSkin k, string text, double size, bool bubbly = true) { this.text = text; this.size = size; IsHitTestVisible = false; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Left; shape = new FormattedText(text, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(bubbly ? k.TitleFont : k.Font, FontStyles.Normal, FontWeights.ExtraBold, FontStretches.Normal), size, Brushes.White, 1.25) { MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis }; }
        public double Wide => shape.WidthIncludingTrailingWhitespace + 4;
        double fit; protected override Size MeasureOverride(Size a) { var all = Math.Min(a.Width, Room); fit = Math.Min(natural ??= Wide, all); shape.MaxTextWidth = Math.Max(10, fit - 3); return new Size(fit, shape.Height + 2); }
        double? natural;
        protected override void OnRender(DrawingContext dc)
        {
            var g = shape.BuildGeometry(new Point(2, 0)); var edge = new Pen(B(plum), 3) { LineJoin = PenLineJoin.Round }; edge.Freeze(); dc.PushTransform(new TranslateTransform(0, 1.5)); dc.DrawGeometry(null, edge, g); dc.Pop(); dc.DrawGeometry(null, edge, g); dc.DrawGeometry(Brushes.White, null, g);
        }
    }

    /// The computer's name on a string: letters and digits in cubes, a white bead for a space, a small one for anything else, and two
    /// round ones at each end. Too long for the room, the beads get smaller; still too long, it's plain words.
    internal sealed class Beads : Grid
    {
        readonly SlumberSkin k; readonly string name; readonly List<string> marks = new(); readonly bool strung; double bead = -1;
        public Beads(SlumberSkin k, string name, bool strung) { this.k = k; this.name = name; this.strung = strung; VerticalAlignment = VerticalAlignment.Center; Background = Brushes.Transparent; var e = StringInfo.GetTextElementEnumerator(name); while (e.MoveNext()) marks.Add((string)e.Current); }
        static bool Cube(string m) => char.IsLetterOrDigit(m, 0);
        double Wide(double b) => (marks.Sum(m => Cube(m) ? 22.0 : 15) + 4 * 15 + marks.Count + 3) * b / 22;
        const double Tail = 22;
        /// The room it would like: at full size, or at the smaller one.
        public double Want(double b) => strung ? Wide(b) + 2 * Tail : Math.Min(260, new Outlined(k, name, 16).Wide + 18);
        /// Shows itself as well as this much room allows. Returns how much it takes.
        public double Take(double room)
        {
            var b = !strung ? 0 : Want(22) <= room ? 22.0 : Want(16) <= room ? 16 : 0; var w = b > 0 ? Want(b) : Math.Min(room, new Outlined(k, name, 16).Wide + 18);
            if (b != bead) { bead = b; Children.Clear(); if (b > 0) Children.Add(new String_(this, b)); else Children.Add(new DockPanel { VerticalAlignment = VerticalAlignment.Center }.Also(d => { var s = new Sketch(11, 12, 12, new Sketch.Stroke("M2 4 L6 8.2 L10 4", 3.6, plum), new Sketch.Stroke("M2 4 L6 8.2 L10 4", 1.8, Colors.White)) { Margin = new Thickness(5, 0, 0, 0) }; DockPanel.SetDock(s, Dock.Right); d.Children.Add(s); d.Children.Add(new Outlined(k, name, 16)); })); }
            return w;
        }
        sealed class String_ : FrameworkElement
        {
            readonly Beads o; readonly double b; public String_(Beads o, double b) { this.o = o; this.b = b; Height = b + 4; Width = o.Want(b); IsHitTestVisible = false; }
            protected override void OnRender(DrawingContext dc)
            {
                double s = b / 22, y = ActualHeight / 2, x = Tail; dc.DrawRectangle(B(A(plum, 0.3)), null, new Rect(0, y + 1, ActualWidth, 1.5)); dc.DrawRectangle(Brushes.White, null, new Rect(0, y - 1, ActualWidth, 2)); var n = 0;
                void Round(Color c) { var r = 7.5 * s; var m = new Point(x + r, y); dc.DrawEllipse(B(A(plum, 0.2)), null, new Point(m.X, m.Y + 1), r, r); dc.DrawEllipse(o.k.Made("bead" + c, () => Glow(0.35, 0.28, 0.97, (Colors.White, 0), (Colors.White, 0.14), (c, 0.42), (Tokens.Blend(c, plum, c == Colors.White ? 0.12 : 0.3), 1))), null, m, r, r); x += 16 * s; }
                Round(C(0xFFD1E7)); Round(C(0x22B5C4));
                foreach (var m in o.marks)
                {
                    if (!Cube(m)) { Round(string.IsNullOrWhiteSpace(m) ? Colors.White : C(0xFFD1E7)); continue; }
                    var c = BeadColors[n++ % BeadColors.Length]; var r = new Rect(x, y - 11 * s, 22 * s, 22 * s); Box(dc, Move(r, 0, 1), 6 * s, B(A(plum, 0.25))); Box(dc, r, 6 * s, o.k.Made("cube", () => Down((Colors.White, 0), (C(0xF6E9F1), 1)))); Inner(dc, r, 6 * s, -4 * s, 0.5, A(c, 0.35), 1); Ring(dc, r, 6 * s, c, 1.5);
                    var t = new FormattedText(m.ToUpper(CultureInfo.CurrentCulture), CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(o.k.TitleFont, FontStyles.Normal, FontWeights.ExtraBold, FontStretches.Normal), 13 * s, B(C(0x3D0A2B)), 1.25); dc.DrawText(t, new Point(r.X + (r.Width - t.Width) / 2, r.Y + (r.Height - 1.5 * s) / 2 - (t.Baseline - 13 * s * 0.35))); x += 23 * s;
                }
                Round(C(0xA6CF2C)); Round(C(0xFFD1E7));
            }
        }
    }

    // MARK: Small pieces

    internal sealed class Dotted : FrameworkElement { public Dotted(double above = 0, double below = 0) { Height = 2; Margin = new Thickness(0, above, 0, below); IsHitTestVisible = false; } protected override void OnRender(DrawingContext dc) => Me.Dots(dc, 0, 1, ActualWidth); }
    /// A cut gem: beside an app, and for picking a case.
    internal sealed class Gem : FrameworkElement
    {
        readonly Color c; readonly bool on; public Gem(Color c, double size, bool on = false) { this.c = c; this.on = on; Width = Height = size; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc)
        {
            var w = ActualWidth; var r = new Rect(0, 0, w, w); dc.PushTransform(new RotateTransform(45, w / 2, w / 2)); if (on) { Box(dc, In(r, -5), w * 0.23 + 5, B(Me.T.Accent)); Box(dc, In(r, -2.5), w * 0.23 + 2.5, B(Me.T.Surface)); } Box(dc, r, w * 0.23, B(c));
            var b = new LinearGradientBrush(new GradientStopCollection { new(A(Colors.White, 0.8), 0), new(A(Colors.White, 0), 0.45) }, new Point(0, 0), new Point(1, 1)); b.Freeze(); Box(dc, r, w * 0.23, b); dc.Pop();
        }
    }
    /// The insides of a Press that paints itself.
    internal sealed class Skinned : Decorator
    {
        readonly Action<DrawingContext, Rect, State> paint; State s; public Skinned(Action<DrawingContext, Rect, State> paint, UIElement? child) { this.paint = paint; Child = child!; }
        public State State { set { if (s == value) return; s = value; InvalidateVisual(); } }
        protected override void OnRender(DrawingContext dc) { var r = new Rect(RenderSize); if (r.Width < 4 || r.Height < 4) return; dc.DrawRectangle(Brushes.Transparent, null, r); paint(dc, r, s); }
    }
    internal Press Own(Action<DrawingContext, Rect, State> paint, UIElement? inside, Action? act, string name, double w = double.NaN, double h = double.NaN)
    {
        var face = new Skinned(paint, inside); var p = new Press(Part.Act, face, act, name) { Width = w, Height = h, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Center }; p.Changed += s => face.State = s; face.State = p.State; return p;
    }
    /// A round button for the plastic: white to pink, with the case's dark edge.
    internal Press Round(string icon, double size, double pic, Action? act, string name) => Own((dc, r, s) => { PaintSoft(dc, In(r, 1), 99, s, Case[3], true); if (s.Focus) Ring(dc, In(r, -3), 99, Colors.White, 2.5); }, new KitIcon(Kit.Name(icon) ?? icon, pic) { Foreground = B(T.Dark ? T.ButtonInk : T.Accent) }, act, name, size, size).Also(p => { void Fade() => p.Opacity = p.IsEnabled ? 1 : 0.6; p.IsEnabledChanged += (_, _) => Fade(); Fade(); });
    /// A window button in Windows' own order: a gold gem.
    internal Press Gold(Window w, Caption.Do what)
    {
        var path = what switch { Caption.Do.Close => "M3.300 3.300 L8.700 8.700 M8.700 3.300 L3.300 8.700", Caption.Do.Minimize => "M2.800 6 H9.200", _ => w.WindowState == WindowState.Maximized ? "M2.600 4.800 H7.200 V9.400 H2.600 Z M4.900 4.800 V2.600 H9.400 V7.100 H7.200" : "M3 3 H9 V9 H3 Z" };
        var b = new Press(what == Caption.Do.Close ? Part.CaptionClose : Part.Caption, new Sketch(12, 12, 12, new Sketch.Stroke(path, 1.5, plum))) { Width = 31, Height = 36, Focusable = false, Cursor = System.Windows.Input.Cursors.Arrow, Padding = default, VerticalAlignment = VerticalAlignment.Center }; Caption.Wire(b, w, what); return b;
    }

    /// A title with its buttons at the right; under it when they don't fit side by side.
    internal sealed class HeadRow : Panel
    {
        readonly FrameworkElement left; readonly FrameworkElement? right; bool under; double tall;
        public HeadRow(FrameworkElement left, FrameworkElement? right) { this.left = left; this.right = right; Children.Add(left); if (right != null) { right.Margin = default; Children.Add(right); } }
        protected override Size MeasureOverride(Size a)
        {
            var w = double.IsInfinity(a.Width) ? 900 : a.Width; if (right == null) { left.Measure(new Size(w, double.PositiveInfinity)); return new Size(w, left.DesiredSize.Height); }
            right.Measure(new Size(w, double.PositiveInfinity)); left.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity)); var beside = w - right.DesiredSize.Width - 20; under = left.DesiredSize.Width > beside && right.DesiredSize.Width > w * 0.36;
            left.Measure(new Size(under ? w : Math.Max(60, beside), double.PositiveInfinity)); tall = under ? left.DesiredSize.Height + 8 + right.DesiredSize.Height : Math.Max(left.DesiredSize.Height, right.DesiredSize.Height); return new Size(w, tall);
        }
        protected override Size ArrangeOverride(Size f)
        {
            var h = left.DesiredSize.Height; if (right == null) { left.Arrange(new Rect(0, 0, f.Width, h)); return f; } var r = right.DesiredSize;
            if (under) { left.Arrange(new Rect(0, 0, f.Width, h)); right.Arrange(new Rect(0, h + 8, Math.Min(f.Width, r.Width), r.Height)); } else { left.Arrange(new Rect(0, (tall - h) / 2, Math.Max(0, f.Width - r.Width - 20), h)); right.Arrange(new Rect(Math.Max(0, f.Width - r.Width), (tall - r.Height) / 2, Math.Min(f.Width, r.Width), r.Height)); } return f;
        }
    }
}
