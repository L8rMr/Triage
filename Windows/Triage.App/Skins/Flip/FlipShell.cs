using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace Triage.App;

public sealed partial class FlipSkin
{
    public override ShellView MakeShell(Shell shell) => new FlipShell(shell, this);
    internal static FlipShell? View => TriageApplication.Current?.Main?.View as FlipShell;

    /// A key made of plastic: pearl ones that never change, and clear ones lit from below that do.
    internal sealed class Keycap : Decorator
    {
        public enum Kind { Pearl, Pill, Lit, Go, Dead }
        readonly FlipSkin k; readonly Kind kind; State s; public Keycap(FlipSkin k, Kind kind, UIElement? child) { this.k = k; this.kind = kind; Child = child!; }
        public State State { set { if (s == value) return; s = value; InvalidateVisual(); if (Child != null) Child.RenderTransform = new TranslateTransform(0, s.Down ? 1 : 0); } }
        static readonly Brush[] pearl = { Glow(1.2, 0.9, 0.22, 0, Colors.White, 1), Glow(0.9, 1.2, 1, 1, C(0xFFD6E2), 0.55), Glow(0.9, 1.2, 0, 1, C(0xC8ECF0), 0.6) };
        static Brush Glow(double rx, double ry, double x, double y, Color c, double a) { var b = new RadialGradientBrush { Center = new Point(x, y), GradientOrigin = new Point(x, y), RadiusX = rx, RadiusY = ry }; b.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(255 * a), c.R, c.G, c.B), 0)); b.GradientStops.Add(new GradientStop(Color.FromArgb(0, c.R, c.G, c.B), 0.6)); b.Freeze(); return b; }
        static StreamGeometry Shape(Rect r, double left, double right)
        {
            var g = new StreamGeometry(); using (var o = g.Open()) { void A(double x, double y, double q) => o.ArcTo(new Point(x, y), new Size(q, q), 0, false, SweepDirection.Clockwise, true, false); o.BeginFigure(new Point(r.X + left, r.Y), true, true); o.LineTo(new Point(r.Right - right, r.Y), true, false); A(r.Right, r.Y + right, right); o.LineTo(new Point(r.Right, r.Bottom - right), true, false); A(r.Right - right, r.Bottom, right); o.LineTo(new Point(r.X + left, r.Bottom), true, false); A(r.X, r.Bottom - left, left); o.LineTo(new Point(r.X, r.Y + left), true, false); A(r.X + left, r.Y, left); }
            g.Freeze(); return g;
        }
        static Pen Line(Color c, double a, double w) { var p = new Pen(B(c, a), w); p.Freeze(); return p; }
        static Rect In(Rect r, double d) => new(r.X + d, r.Y + d, Math.Max(0, r.Width - 2 * d), Math.Max(0, r.Height - 2 * d));
        protected override void OnRender(DrawingContext dc)
        {
            var r = new Rect(RenderSize); if (r.Width < 8 || r.Height < 8) return; dc.DrawRectangle(Brushes.Transparent, null, r); var deep = k.Deep; var thin = k.Thin; if (s.Down) r.Y += 1;
            if (kind is Kind.Pearl or Kind.Pill)
            {
                double l = kind == Kind.Pill ? r.Height / 2 : 13, q = kind == Kind.Pill ? l : 6; if (!s.Down) { dc.DrawGeometry(B(deep, 0.2), null, Shape(new Rect(r.X - 1, r.Y + 1, r.Width + 2, r.Height + 2.5), l, q)); dc.DrawGeometry(B(deep, 0.3), null, Shape(new Rect(r.X, r.Y + 1, r.Width, r.Height + 1), l, q)); }
                var g = Shape(r, l, q); dc.DrawGeometry(B(s.Down ? C(0xE2DAEA) : C(0xF1ECF4)), null, g); if (!s.Down) foreach (var b in pearl) dc.DrawGeometry(b, null, g); if (s.Hover && !s.Down) dc.DrawGeometry(B(Colors.White, 0.45), null, g); dc.DrawGeometry(null, Line(deep, 0.62, 1), g); if (!s.Down) dc.DrawGeometry(null, Line(Colors.White, 0.7, 1), Shape(In(r, 1), Math.Max(1, l - 1), Math.Max(1, q - 1)));
                if (s.Focus) { dc.DrawGeometry(null, Line(Colors.White, 1, 3), Shape(In(r, -1.5), l + 1.5, q + 1.5)); dc.DrawGeometry(null, Line(k.OnPlastic, 1, 3), Shape(In(r, -4.5), l + 4.5, q + 4.5)); } return;
            }
            void Box(Rect x, Brush? fill, Pen? p, double c) => dc.DrawRoundedRectangle(fill, p, x, Math.Max(0, c), Math.Max(0, c)); var dead = kind == Kind.Dead; var go = kind == Kind.Go; var face = dead ? k.Tint : go ? k.T.Accent : k.T.Bg;
            if (!s.Down) { if (!dead) for (var i = 3; i >= 1; i--) Box(In(r, -2.5 * i), B(go ? k.Calm : Colors.White, go ? 0.13 : 0.09), null, 15 + 2.5 * i); Box(new Rect(r.X - 1, r.Y + 2, r.Width + 2, r.Height + 2), B(deep, 0.32), null, 16); }
            Box(r, B(face, dead ? 0.35 : 1), null, 15); if (!dead && !go && !k.T.Dark) { var low = new LinearGradientBrush(Color.FromArgb(0, k.Tint.R, k.Tint.G, k.Tint.B), Color.FromArgb(50, k.Tint.R, k.Tint.G, k.Tint.B), 90); low.Freeze(); Box(new Rect(r.X, r.Bottom - 16, r.Width, 16), low, null, 15); } if (s.Hover && !s.Down && !dead) Box(r, B(k.Band, go ? 0.35 : 0.8), null, 15); if (s.Down) Box(r, B(deep, 0.18), null, 15);
            Box(In(r, 2), null, Line(go ? Colors.White : thin, dead ? 0.34 : go ? 0.62 : k.T.Dark ? 0.6 : 0.95, 4), 13); Box(In(r, 4.5), null, Line(deep, 0.26, 1), 10.5); Box(In(r, 0.5), null, Line(deep, 0.75, 1), 15); if (s.Focus) { Box(In(r, -1.5), null, Line(Colors.White, 1, 3), 16.5); Box(In(r, -4.5), null, Line(k.OnPlastic, 1, 3), 19.5); }
        }
    }
    internal Press Key(Keycap.Kind kind, UIElement? inside, Action? act, string name, double w = double.NaN, double h = double.NaN)
    {
        var cap = new Keycap(this, kind, inside); var p = new Press(Part.Act, cap, act, name) { Width = w, Height = h, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }; System.Windows.Documents.TextElement.SetForeground(cap, B(kind is Keycap.Kind.Pearl or Keycap.Kind.Pill or Keycap.Kind.Go ? OnPlastic : T.Ink)); p.Changed += s => cap.State = s; return p;
    }
    /// A window key in Windows' own order.
    internal Press Cap(Window w, Caption.Do what)
    {
        var path = what switch { Caption.Do.Close => "M3.5 3.5l5 5M8.5 3.5l-5 5", Caption.Do.Minimize => "M3 6h6", _ => w.WindowState == WindowState.Maximized ? "M3 5h4v4H3zM5 5V3h4v4H7" : "M3.2 3.2h5.6v5.6H3.2z" }; var b = Key(Keycap.Kind.Pill, new Sketch(12, 12, 12, new Sketch.Stroke(path, 1.6, OnPlastic)), null, what.ToString(), 28, 22); b.Focusable = false; b.VerticalAlignment = VerticalAlignment.Center; b.Margin = new Thickness(0, 0, 7, 0); Caption.Wire(b, w, what); return b;
    }

    /// The plastic, with the parts softly showing through it. One picture for each size, drawn again only when the size changes.
    internal sealed class Plastic : FrameworkElement
    {
        readonly FlipSkin k; readonly bool parts; readonly double deck; ImageSource? pic; Size at; DispatcherTimer? wait; readonly CornerRadius round;
        public Plastic(FlipSkin k, bool parts, double deck, CornerRadius round) { this.k = k; this.parts = parts; this.deck = deck; this.round = round; IsHitTestVisible = false; RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality); }
        static Pen Pn(uint c, double w) { var p = new Pen(B(C(c)), w) { LineJoin = PenLineJoin.Round }; p.Freeze(); return p; }
        void Make(double w, double h)
        {
            var v = new DrawingVisual(); using (var dc = v.RenderOpen())
            {
                var back = new LinearGradientBrush(C(0xF3EEE6), C(0xD9D2CA), 90); dc.DrawRectangle(back, null, new Rect(0, 0, w, h)); if (parts) Guts(dc, w, h);
                Color t = k.Tint, d = k.Deep; var a = k.Strength; if (!parts) dc.DrawRectangle(B(Tokens.Blend(Colors.White, t, 0.4)), null, new Rect(0, 0, w, h)); var tint = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) }; void S(Color c, double o, double x) => tint.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(255 * Math.Clamp(o, 0, 1)), c.R, c.G, c.B), x)); S(t, a, 0); S(t, a + 0.1, 0.7); S(d, a + 0.02, 1); dc.DrawRectangle(tint, null, new Rect(0, 0, w, h));
                var shine = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) }; shine.GradientStops.Add(new GradientStop(Color.FromArgb(107, 255, 255, 255), 0)); shine.GradientStops.Add(new GradientStop(Color.FromArgb(26, 255, 255, 255), 0.43)); shine.GradientStops.Add(new GradientStop(Color.FromArgb(0, 255, 255, 255), 1)); dc.DrawRectangle(shine, null, new Rect(0, 0, w, 60)); var foot = new LinearGradientBrush(Color.FromArgb(0, d.R, d.G, d.B), Color.FromArgb(102, d.R, d.G, d.B), 90); dc.DrawRectangle(foot, null, new Rect(0, h - 40, w, 40));
            }
            const double z = 0.72; var b = new RenderTargetBitmap(Math.Max(1, (int)(w * z)), Math.Max(1, (int)(h * z)), 96 * z, 96 * z, PixelFormats.Pbgra32); b.Render(v); b.Freeze(); pic = b; at = new Size(w, h);
        }
        void Guts(DrawingContext dc, double w, double h)
        {
            var y = h - deck; Board(dc, 330, 8, w - 560, 40, 3); Speaker(dc, w - 196, 28, 15); Board(dc, 14, h * 0.62, 160, h * 0.3, 5); Coin(dc, 76, h * 0.6, 26); Chip(dc, 40, h * 0.74, 70, 26); var rib = Geometry.Parse(FormattableString.Invariant($"M120 {h * 0.7}V{y + 40}H240")); dc.DrawGeometry(null, Pn(0xE0A24A, 26), rib);
            Board(dc, 200, y - 4, w - 330, deck - 8, 9); Chip(dc, 300, y + 14, 96, 34, 8); Chip(dc, 560, y + 30, 60, 40, 5); Chip(dc, w - 370, y + 12, 80, 30, 7); foreach (var (x, dy, r) in new[] { (440.0, 20.0, 8.0), (466, 20, 8), (680, 24, 10), (712, 70, 8), (w - 150, 20, 9) }) Can(dc, x, y + dy, r); Coin(dc, 108, y + deck / 2, deck * 0.33); foreach (var (x, dy) in new[] { (28.0, 60.0), (w - 24, 60), (34, h - 34), (w - 34, h - 34) }) Screw(dc, x, dy);
        }
        static void Chip(DrawingContext dc, double x, double y, double w, double h, int n = 6) { for (var i = 0; i < n; i++) { var p = x + (i + 0.7) * w / (n + 0.4); dc.DrawLine(Pn(0xE9E4D8, 3), new Point(p, y - 5), new Point(p, y + h + 5)); } dc.DrawRoundedRectangle(B(C(0x2A2636)), null, new Rect(x, y, w, h), 3, 3); }
        static void Can(DrawingContext dc, double x, double y, double r) { var c = new Point(x, y); dc.DrawEllipse(B(C(0xC9CED8)), Pn(0x6B6F7C, 2), c, r, r); dc.DrawLine(Pn(0x8A8F9C, 1.5), new Point(x - r / 2, y), new Point(x + r / 2, y)); dc.DrawLine(Pn(0x8A8F9C, 1.5), new Point(x, y - r / 2), new Point(x, y + r / 2)); }
        static void Screw(DrawingContext dc, double x, double y) { var c = new Point(x, y); dc.DrawEllipse(B(Colors.White, 0.55), Pn(0x8B8794, 1.5), c, 11, 11); dc.DrawEllipse(B(C(0xD5D3DA)), Pn(0x5E5A68, 1.5), c, 6, 6); dc.DrawLine(Pn(0x5E5A68, 1.8), new Point(x - 3.5, y - 3.5), new Point(x + 3.5, y + 3.5)); dc.DrawLine(Pn(0x5E5A68, 1.8), new Point(x + 3.5, y - 3.5), new Point(x - 3.5, y + 3.5)); }
        static void Speaker(DrawingContext dc, double x, double y, double r) { var c = new Point(x, y); dc.DrawEllipse(B(C(0xA9A6B3)), Pn(0x4E4A5A, 3), c, r, r); dc.DrawEllipse(B(C(0x5B5768)), null, c, r * 0.7, r * 0.7); dc.DrawEllipse(B(C(0xC9C6D2)), null, c, r * 0.32, r * 0.32); }
        static void Coin(DrawingContext dc, double x, double y, double r) { var c = new Point(x, y); dc.DrawEllipse(B(C(0xE2E3E8)), Pn(0x8B8D98, 2.5), c, r, r); dc.DrawEllipse(null, Pn(0xB3B5BF, 1.5), c, r - 6, r - 6); dc.DrawLine(Pn(0x8B8D98, 2.5), new Point(x - 6, y), new Point(x + 6, y)); dc.DrawLine(Pn(0x8B8D98, 2.5), new Point(x, y - 6), new Point(x, y + 6)); }
        void Board(DrawingContext dc, double x, double y, double w, double h, int seed)
        {
            if (w < 40 || h < 24) return; var board = Of(Plate, "board", C(0x79B8B4)); var trace = new Pen(B(Tokens.Blend(board, Colors.White, 0.66)), 2); trace.Freeze(); dc.DrawRoundedRectangle(B(board), new Pen(B(Tokens.Blend(board, Colors.Black, 0.3)), 2), new Rect(x, y, w, h), 12, 12);
            long r = seed * 7919L; double R() => (r = r * 48271 % 2147483647) / 2147483647.0; double X(double v) => Math.Clamp(v, x + 8, x + w - 8); double Y(double v) => Math.Clamp(v, y + 8, y + h - 8);
            for (var i = 0; i < w * h / 2600; i++) { double a = x + 12 + R() * (w - 24), b = y + 10 + R() * (h - 20), l = 20 + R() * 60, d = (8 + R() * 22) * (R() < 0.5 ? -1 : 1), m = 14 + R() * 60; var p = new[] { new Point(a, b), new Point(X(a + l), b), new Point(X(a + l + Math.Abs(d)), Y(b + d)), new Point(X(a + l + Math.Abs(d) + m), Y(b + d)) }; for (var q = 0; q < 3; q++) dc.DrawLine(trace, p[q], p[q + 1]); foreach (var e in new[] { p[0], p[3] }) dc.DrawEllipse(B(C(0xF0C25A)), null, e, 3.2, 3.2); }
        }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight; if (w < 20 || h < 20) return; if (pic == null) Make(w, h); else if (at != RenderSize) { wait ??= Again(); wait.Stop(); wait.Start(); }
            StreamGeometry Ring(double d) { var g = new StreamGeometry(); double a = Math.Max(0, round.TopLeft - d), b = Math.Max(0, round.BottomLeft - d), l = d, r = w - d, t = d, m = h - d; using (var o = g.Open()) { void A(double x, double y, double q) { if (q > 0) o.ArcTo(new Point(x, y), new Size(q, q), 0, false, SweepDirection.Clockwise, true, false); } o.BeginFigure(new Point(l + a, t), true, true); o.LineTo(new Point(r - a, t), true, false); A(r, t + a, a); o.LineTo(new Point(r, m - b), true, false); A(r - b, m, b); o.LineTo(new Point(l + b, m), true, false); A(l, m - b, b); o.LineTo(new Point(l, t + a), true, false); A(l + a, t, a); } g.Freeze(); return g; }
            Pen E(Color c, double a, double t) { var p = new Pen(B(c, a), t); p.Freeze(); return p; }
            var brush = new ImageBrush(pic) { Stretch = Stretch.Fill }; dc.DrawGeometry(brush, null, Ring(0)); dc.DrawGeometry(null, E(k.Deep, 0.2, 5), Ring(5.5)); dc.DrawGeometry(null, E(k.Thin, 0.34, 1), Ring(8.5)); dc.DrawGeometry(null, E(k.Thin, 0.72, 1.5), Ring(2.25)); dc.DrawGeometry(null, E(k.Deep, 0.9, 1.5), Ring(0.75));
        }
        DispatcherTimer Again() { var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(160) }; t.Tick += (_, _) => { t.Stop(); if (IsVisible) { Make(ActualWidth, ActualHeight); InvalidateVisual(); } }; return t; }
    }
}

/// The machine: a strip of plastic with the search window and the round keys, pearl tabs down the side, the screen, the hinge, and the
/// deck with four keys that say what the page can do, the little screen, and the ring.
sealed class FlipShell : ShellView
{
    readonly FlipSkin k; readonly StackPanel tabs = new(); readonly Border last = new(); readonly Grid nav = new(), deck = new(), keys = new(), little = new(); readonly Border glass, lcd, over; readonly Grid hinge = new(); readonly Border count = new() { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, -5, -5, 0), IsHitTestVisible = false }; readonly Press bell, ring;
    readonly TextBlock name; string route = "home"; int alerts = -1; bool low, asking; TextBlock? bpm, word, up; Ringlight? light;
    double Deck => low ? 84 : 104;
    double Tall => ActualHeight > 0 ? ActualHeight : Shell.ActualHeight > 0 ? Shell.ActualHeight : Shell.Height;
    /// How many pinned tools have room above Settings. The rest are in Tools.
    int Fits => Math.Clamp((int)((Tall - (low ? 69 : 78) - Deck - 36 - (Nav.Main.Count + 1) * (low ? 36 : 42) - (low ? 5 : 9)) / (low ? 33 : 38)), 0, low ? 4 : 6); int pins;
    /// Where the screen is, for a question that stands on it.
    public Thickness Screen => new(171, 61, 21, Deck + 31);

    public FlipShell(Shell shell, FlipSkin skin) : base(shell)
    {
        k = skin; var full = shell.WindowState == WindowState.Maximized; low = Tall < 700; Background = Brushes.Transparent; shell.Background = Skin.B(k.Tint);      // the sliver outside the round corners is plastic too
        Children.Add(new FlipSkin.Plastic(k, k.IsOn("parts"), Deck, full ? default : new CornerRadius(38, 38, 46, 46)));

        // the top strip
        var bar = new DockPanel { Height = 40, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(24, 10, 20, 0), Background = Brushes.Transparent }; var drag = new Border { Background = Brushes.Transparent, Height = 56, VerticalAlignment = VerticalAlignment.Top }; Caption.Drag(drag, shell); Children.Add(drag); Caption.Drag(bar, shell);
        void Put(FrameworkElement e, Dock at, double l = 0, double r = 0) { e.Margin = new Thickness(l, 0, r, 0); e.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(e, at); bar.Children.Add(e); }
        var caps = Ui.H(0, k.Cap(shell, Caption.Do.Minimize), k.Cap(shell, Caption.Do.Maximize), k.Cap(shell, Caption.Do.Close)); Put(caps, Dock.Right, 10); var help = k.Key(FlipSkin.Keycap.Kind.Pill, FlipSkin.Printed("help", 22), () => Help.Show(shell), "Help", 36, 36); help.ToolTip = "Help (F1)"; Put(help, Dock.Right, 12);
        bell = k.Key(FlipSkin.Keycap.Kind.Pill, FlipSkin.Printed("alerts", 22), () => shell.Go("tool:alerts"), "Alerts", 36, 36); bell.ToolTip = "Alerts"; Put(new Grid { Children = { bell, count } }, Dock.Right, 12);
        var ink = Skin.B(k.OnPlastic); var pc = k.Say(Vitals.Computer, 14, 7, k.OnPlastic); pc.MaxWidth = 180; var row = Ui.H(8, FlipSkin.Printed("computer", 20), pc, new Sketch(12, 12, 12, new Sketch.Stroke("M2 4l4 4.2L10 4", 1.7, k.OnPlastic))); row.Margin = new Thickness(12, 0, 12, 0); var who = k.Key(FlipSkin.Keycap.Kind.Pill, row, null, $"{Vitals.Computer}. This PC, and your phones", double.NaN, 34); who.Click += (_, _) => Nav.Open(who, Nav.Computers(shell)); Put(who, Dock.Right, 14);
        var brand = Ui.H(8, FlipSkin.Printed("appmark", 26), name = k.Say("Triage", 17, 8, k.OnPlastic, line: 20)); brand.IsHitTestVisible = false; Put(brand, Dock.Left);
        Search = new SearchBox(shell) { MaxWidth = 430, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(24, 0, 0, 0) }; if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box) { box.Height = 32; box.MinHeight = 0; box.BorderThickness = new Thickness(0); box.Background = Brushes.Transparent; Search.Children.Insert(0, new Border { Margin = new Thickness(-5, -4, -5, -5), Background = Skin.B(k.Thin, 0.55), CornerRadius = new CornerRadius(17) }); Search.Children.Insert(1, new Border { Margin = new Thickness(-3), Background = Skin.B(k.Glass), CornerRadius = new CornerRadius(15) }); Search.Children.Insert(2, new Border { Background = Skin.B(k.T.Bg), CornerRadius = new CornerRadius(12), Height = 32 }); Search.SizeChanged += (_, e) => Aid.SetHint(box, e.NewSize.Width < 330 * FlipSkin.Grow ? "Find a file" : "Find a file, or say what you want done"); }
        bar.Children.Add(Search); Children.Add(bar);

        // the screen, and the tabs beside it
        glass = new Border { Background = Skin.B(k.Glass), CornerRadius = new CornerRadius(20), BorderBrush = Skin.B(k.Thin, 0.55), BorderThickness = new Thickness(0, 0, 0, 1.5) }; var rim = new Border { BorderBrush = Skin.B(k.Deep, 0.8), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(21), Margin = new Thickness(-1), IsHitTestVisible = false }; lcd = new Border { Background = Ground.Under(k.T.Bg), CornerRadius = new CornerRadius(15), Margin = new Thickness(5) }; over = new Border { IsHitTestVisible = false, Child = new Frame(k) }; var screen = new Grid { Children = { glass, rim, lcd, new Grid { Margin = new Thickness(5), Children = { Host } }, over } }; Children.Add(screen);
        nav.Children.Add(tabs); last.VerticalAlignment = VerticalAlignment.Bottom; nav.Children.Add(last); nav.HorizontalAlignment = HorizontalAlignment.Left; nav.Width = 160; KeyboardNavigation.SetDirectionalNavigation(nav, KeyboardNavigationMode.Contained); Children.Add(nav);
        hinge.Height = 18; hinge.VerticalAlignment = VerticalAlignment.Bottom; hinge.Children.Add(new Hinge(k)); Children.Add(hinge);

        // the deck
        deck.VerticalAlignment = VerticalAlignment.Bottom; foreach (var w in new[] { new GridLength(1, GridUnitType.Star), GridLength.Auto, GridLength.Auto }) deck.ColumnDefinitions.Add(new ColumnDefinition { Width = w }); deck.Children.Add(keys); Grid.SetColumn(little, 1); deck.Children.Add(little); ring = Ring(shell); Children.Add(deck);
        if (!full) foreach (var (l, t) in new[] { (true, true), (false, true), (true, false), (false, false) }) Children.Add(Caption.Grip(shell, l, t, t ? 20 : 26));      // the corners are too round for Windows' own
        void Lay() { screen.Margin = new Thickness(166, 56, 16, Deck + 26); nav.Margin = new Thickness(18, low ? 69 : 78, 0, Deck + 36); hinge.Margin = new Thickness(26, 0, 26, Deck + 4); deck.Margin = new Thickness(26, 0, 26, 8); deck.Height = Deck - 6; name.Visibility = ActualWidth is > 0 and < 1000 ? Visibility.Collapsed : Visibility.Visible; }
        Lay(); SizeChanged += (_, _) => { var now = Tall < 700; if (now != low) { low = now; Tabs(); Little(); } else if (Fits != pins) Tabs(); Lay(); Keys(); }; KeyDown += (_, e) => { if (e.Key == Key.Escape && !e.Handled && Shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; Shell.GoBack(); } };
    }

    /// The black frame's inner corners, over whatever scrolls to the edge of the screen.
    sealed class Frame : FrameworkElement
    {
        readonly FlipSkin k; public Frame(FlipSkin k) { this.k = k; } protected override void OnRender(DrawingContext dc) { var r = new Rect(RenderSize); if (r.Width < 40) return; var g = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(new Rect(2, 2, r.Width - 4, r.Height - 4), 18, 18), new RectangleGeometry(new Rect(5, 5, r.Width - 10, r.Height - 10), 15, 15)); g.Freeze(); dc.DrawGeometry(Skin.B(k.Glass), null, g); }
    }
    sealed class Hinge : FrameworkElement
    {
        readonly FlipSkin k; public Hinge(FlipSkin k) { this.k = k; }
        protected override void OnRender(DrawingContext dc)
        {
            var r = new Rect(RenderSize); Color M(Color c, double a) => Color.FromArgb((byte)(255 * a), c.R, c.G, c.B); var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) }; foreach (var (c, at) in new[] { (M(k.Deep, 0.75), 0.0), (M(k.Thin, 0.95), 0.28), (M(k.Tint, 0.88), 0.55), (M(k.Deep, 0.92), 1) }) b.GradientStops.Add(new GradientStop(c, at)); b.Freeze();
            dc.DrawRoundedRectangle(Skin.B(k.Deep, 0.3), null, new Rect(r.X, r.Y + 3, r.Width, r.Height), 9, 9); dc.DrawRoundedRectangle(b, new Pen(Skin.B(k.Deep, 0.7), 1), r, 9, 9); foreach (var x in new[] { 120, 132, r.Width - 133.5, r.Width - 121.5 }) { dc.DrawRectangle(Skin.B(k.Deep, 0.75), null, new Rect(x, 0, 1.5, r.Height)); dc.DrawRectangle(Skin.B(k.Thin, 0.7), null, new Rect(x + 1.5, 0, 1.5, r.Height)); }
        }
    }

    // MARK: Tabs

    void Tabs()
    {
        tabs.Children.Clear();
        FrameworkElement Tab(NavItem i, bool pin)
        {
            var on = Nav.IsOn(i.Route, route); double h = pin ? low ? 30 : 33 : low ? 33 : 37; var size = Math.Min((pin ? 13 : 14) * Look.TextScale, pin ? 13 : 14); var t = k.Say(i.Title, 14, on ? 8 : 7, on ? k.T.Ink : k.OnPlastic); t.FontSize = size; t.LineHeight = 20; var pic = on ? k.Icon(i.Icon, 14, null) : FlipSkin.Printed(i.Icon, pin || low ? 20 : 22); var row = new DockPanel { Margin = new Thickness(pin ? 8 : 10, 0, pin ? 0 : 4, 0) }; ((FrameworkElement)pic).Margin = new Thickness(0, 0, pin ? 6 : 8, 0); DockPanel.SetDock(pic, Dock.Left); row.Children.Add(pic); row.Children.Add(t); Press p;
            if (on) { var g = new Grid { Children = { new Border { Background = Skin.B(k.Glass), CornerRadius = new CornerRadius(15, 0, 0, 15), Margin = new Thickness(-4, -3, 0, -3) }, new Border { Background = Skin.B(k.T.Bg), CornerRadius = new CornerRadius(12, 0, 0, 12), Child = row } } }; p = new Press(Part.Act, g, () => Shell.Go(i.Route), i.Title) { Width = 155, Height = h, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }; }
            else p = k.Key(FlipSkin.Keycap.Kind.Pearl, row, () => Shell.Go(i.Route), i.Title, 141, h);
            p.HorizontalAlignment = HorizontalAlignment.Left; p.Margin = new Thickness(0, 0, 0, low ? 3 : 5); if (Tools.Find(i.Id) != null) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } }; return p;
        }
        foreach (var i in Nav.Main) tabs.Children.Add(Tab(i, false)); if (Nav.Pinned.Count > 0 && Fits > 0) tabs.Children.Add(new Border { Height = low ? 5 : 9 }); foreach (var i in Nav.Pinned.Take(pins = Fits)) tabs.Children.Add(Tab(i, true)); last.Child = Tab(Nav.Settings, false); last.Margin = new Thickness(0, 0, 0, low ? 0 : 8);
    }

    // MARK: The deck

    /// The lit keys: what this page can do. A key with no job goes dark.
    public void Keys()
    {
        keys.Children.Clear(); keys.ColumnDefinitions.Clear(); var list = k.KeysFor(Shell, Shell.Page, route); var wide = ActualWidth == 0 || ActualWidth >= 1000;
        for (var i = 0; i < Math.Max(4, list.Count); i++)
        {
            var job = asking || i >= list.Count ? null : list[i]; keys.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = 202 }); FrameworkElement cap;
            if (job == null) cap = new FlipSkin.Keycap(k, FlipSkin.Keycap.Kind.Dead, null) { Height = low ? 46 : 48, VerticalAlignment = VerticalAlignment.Center };
            else { var words = k.Say(job.Title, 14, 7, job.Main ? k.OnPlastic : k.T.Ink, wrap: true, line: 17); words.TextAlignment = TextAlignment.Center; words.MaxHeight = 36 * Look.TextScale; words.FontSize = Math.Min(words.FontSize, 16); words.LineHeight = Math.Min(words.LineHeight, 19); if (!wide && job.Title.Split(' ').Any(x => x.Length > 10)) words.FontSize = Math.Min(words.FontSize, 12);      // a long word would break in two
                var d = new DockPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(9, 0, 9, 0) }; var pic = job.Main ? FlipSkin.Printed(job.Icon, 22) : k.Icon(job.Icon, 14, null); pic.Margin = new Thickness(0, 0, 8, 0); DockPanel.SetDock(pic, Dock.Left); d.Children.Add(pic); d.Children.Add(words); Press p = null!; p = k.Key(job.Main ? FlipSkin.Keycap.Kind.Go : FlipSkin.Keycap.Kind.Lit, d, () => job.Act(p), job.Title, double.NaN, low ? 46 : 48); p.VerticalAlignment = VerticalAlignment.Center; p.ToolTip = job.Tip; cap = p; }
            cap.Margin = new Thickness(0, 0, wide ? 12 : 8, 0); Grid.SetColumn(cap, i); keys.Children.Add(cap);
        }
    }
    /// A question is on the screen: the keys wait in the dark.
    public void Dark(bool on) { if (asking == on) return; asking = on; Keys(); }

    void Little()
    {
        little.Children.Clear(); bpm = word = up = null; double w = low ? 168 : 214, h = low ? 48 : 58; little.Margin = new Thickness(low ? 6 : 10, 0, low ? 18 : 22, 0); var g = new Grid { Width = w, Height = h, VerticalAlignment = VerticalAlignment.Center }; g.Children.Add(new Border { Margin = new Thickness(-6, -6, -6, -7), CornerRadius = new CornerRadius(20), Background = Skin.B(k.Thin, 0.55) }); g.Children.Add(new Border { Margin = new Thickness(-5), CornerRadius = new CornerRadius(19), Background = Skin.B(k.Deep, 0.7) }); g.Children.Add(new Border { Margin = new Thickness(-4), CornerRadius = new CornerRadius(18), Background = Skin.B(k.Glass) }); g.Children.Add(new Border { CornerRadius = new CornerRadius(14), Background = Skin.B(k.Well) }); var white = Colors.White;
        if (route is "home" or "heart") g.Children.Add(Ui.V(0, k.Say(Vitals.Computer, 15, 7, white, line: 20), up = k.Say("", 13, c: k.WellDim)).Also(v => { v.Margin = new Thickness(low ? 12 : 14, 0, 8, 0); v.VerticalAlignment = VerticalAlignment.Center; }));
        else { var line = Ui.Pulse(PulseSize.Tiny); line.Margin = new Thickness(6, 4, low ? 66 : 82, 4); line.ClipToBounds = true; g.Children.Add(line); bpm = k.Say("", 20, 8, white, line: 24); g.Children.Add(Ui.V(-1, Ui.H(3, bpm, k.Say("bpm", 12, c: white)).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right), word = k.Say("", 13, c: k.WellDim).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right)).Also(v => { v.HorizontalAlignment = HorizontalAlignment.Right; v.VerticalAlignment = VerticalAlignment.Center; v.Margin = new Thickness(0, 0, 12, 0); })); }
        var p = new Press(Part.Act, g, () => Shell.Go("heart"), "Heart") { Padding = default, ToolTip = "Open Heart", VerticalAlignment = VerticalAlignment.Center }; little.Children.Add(p);
        ring.Width = ring.Height = low ? 66 : 84; if (ring.Parent == null) { Grid.SetColumn(ring, 2); deck.Children.Add(ring); } Beat();
    }

    /// Left Back, right Forward, up and down move the choice, and the middle opens Heart and glows with it.
    Press Ring(Shell shell)
    {
        var face = new Grid(); face.Children.Add(new Dial(k)); light = new Ringlight(k); face.Children.Add(light); face.Children.Add(new Core(k)); face.Children.Add(new Viewbox { Child = FlipSkin.Printed("heart", 22), Width = 20, Height = 20 });
        void Arm(string path, HorizontalAlignment h, VerticalAlignment v, Action act, string what) { var b = new Press(Part.Act, new Sketch(14, 12, 12, new Sketch.Stroke(path, 1.7, k.OnPlastic)), act, what) { Width = 28, Height = 26, HorizontalAlignment = h, VerticalAlignment = v, ToolTip = what, Padding = default, Focusable = false }; face.Children.Add(b); }
        void Move(FocusNavigationDirection d) { if (Keyboard.FocusedElement is UIElement e && Host.IsAncestorOf(e)) e.MoveFocus(new TraversalRequest(d)); else Host.MoveFocus(new TraversalRequest(FocusNavigationDirection.First)); }
        Arm("M2.5 8L6 4.5 9.5 8", HorizontalAlignment.Center, VerticalAlignment.Top, () => Move(FocusNavigationDirection.Previous), "Previous item"); Arm("M2.5 4L6 7.5 9.5 4", HorizontalAlignment.Center, VerticalAlignment.Bottom, () => Move(FocusNavigationDirection.Next), "Next item"); Arm("M8 2.5L4.5 6 8 9.5", HorizontalAlignment.Left, VerticalAlignment.Center, shell.GoBack, "Back (Alt+Left)"); Arm("M4 2.5L7.5 6 4 9.5", HorizontalAlignment.Right, VerticalAlignment.Center, () => shell.GoForward(), "Forward (Alt+Right)");
        return new Press(Part.Act, face, () => shell.Go("heart"), "Heart") { Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Center };
    }
    sealed class Dial : FrameworkElement
    {
        readonly FlipSkin k; public Dial(FlipSkin k) { this.k = k; }
        protected override void OnRender(DrawingContext dc)
        {
            var r = ActualWidth / 2; var c = new Point(r, r); Pen E(Color x, double a, double w) { var p = new Pen(Skin.B(x, a), w); p.Freeze(); return p; } dc.DrawEllipse(Skin.B(k.Deep, 0.28), null, c, r + 5, r + 5); dc.DrawEllipse(null, E(k.Thin, 0.5, 1), c, r + 5.5, r + 5.5); dc.DrawEllipse(Skin.B(k.Deep, 0.35), null, new Point(r, r + 3), r + 2, r + 2);
            dc.DrawEllipse(Skin.B(FlipSkin.C(0xF1ECF4)), E(k.Deep, 0.7, 1), c, r, r); foreach (var (x, y, col, a) in new[] { (0.35, 0.18, Colors.White, 1.0), (0.05, 0.85, FlipSkin.C(0xC8ECF0), 0.55), (0.95, 0.8, FlipSkin.C(0xFFD6E2), 0.5) }) { var b = new RadialGradientBrush { Center = new Point(x, y), GradientOrigin = new Point(x, y), RadiusX = 0.6, RadiusY = 0.6 }; b.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(a * 255), col.R, col.G, col.B), 0)); b.GradientStops.Add(new GradientStop(Color.FromArgb(0, col.R, col.G, col.B), 1)); b.Freeze(); dc.DrawEllipse(b, null, c, r - 0.5, r - 0.5); }
        }
    }
    sealed class Core : FrameworkElement
    {
        readonly FlipSkin k; public Core(FlipSkin k) { this.k = k; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc) { var r = ActualWidth / 2; var c = new Point(r, r); var q = r * 0.4; Pen E(Color x, double a, double w) { var p = new Pen(Skin.B(x, a), w); p.Freeze(); return p; } dc.DrawEllipse(Skin.B(k.Deep, 0.16), null, c, q + 4, q + 4); dc.DrawEllipse(Skin.B(FlipSkin.C(0xF8F6FF)), E(k.Deep, 0.7, 1), c, q, q); dc.DrawEllipse(null, E(k.Thin, 0.95, 3.5), c, q - 2.25, q - 2.25); }
    }
    /// The light under the ring's heart: up in 80 ms at each beat, and back in 300.
    sealed class Ringlight : FrameworkElement
    {
        readonly Brush b; public Ringlight(FlipSkin k)
        {
            IsHitTestVisible = false; var c = k.Calm; var g = new RadialGradientBrush(); g.GradientStops.Add(new GradientStop(Color.FromArgb(230, c.R, c.G, c.B), 0.45)); g.GradientStops.Add(new GradientStop(Color.FromArgb(0, c.R, c.G, c.B), 1)); g.Freeze(); b = g; Opacity = 0.7; Loaded += (_, _) => { CompositionTarget.Rendering -= Tick; CompositionTarget.Rendering += Tick; }; Unloaded += (_, _) => CompositionTarget.Rendering -= Tick;
        }
        void Tick(object? s, EventArgs e) { if (!IsVisible || PulseLine.Still || Look.ReduceMotion) return; var t = ((BeatClock.Beats - 0.42) % 1 + 1) % 1 * 60 / Math.Max(35, BeatClock.Bpm); var o = t < 0.3 ? 1 - t / 0.3 * 0.65 : 0.35; if (Math.Abs(o - Opacity) > 0.02) Opacity = o; }
        protected override void OnRender(DrawingContext dc) { var r = ActualWidth / 2; dc.DrawEllipse(b, null, new Point(r, r), r * 0.78, r * 0.78); }
    }

    public override void Moved(string r) { route = r; Tabs(); Little(); Keys(); Beat(); }
    public override void Beat()
    {
        if (bpm != null) bpm.Text = $"{Vitals.Bpm:0}"; if (word != null) word.Text = Vitals.Word; if (up != null) up.Text = $"On for {Vitals.Span(Vitals.Uptime)}"; if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? k.Badge(alerts) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }
}
