using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Triage.App;

/// A color wheel: around is the hue, out from the middle is how strong, and the bar under it is how bright. The Mac and iPhone: ColorWheel.swift.
/// `done` is called when you let go, not while you drag: a new color redraws the whole app.
public sealed class ColorWheel : StackPanel
{
    readonly Disc disc; readonly Bar bar; readonly TextBox code; readonly Action<string> done;
    double hue, strong, bright;

    public ColorWheel(string hex, Action<string> done, double size = 176)
    {
        this.done = done; Width = size; HorizontalAlignment = HorizontalAlignment.Right;
        (hue, strong, bright) = Hsv(Rgb.Of(hex) ?? new(0x2F, 0x8F, 0xC8));
        disc = new Disc(this) { Width = size, Height = size }; bar = new Bar(this) { Width = size, Height = 24, Margin = new Thickness(0, 12, 0, 12) };
        code = Ui.Field(Now.Hex, null, size); code.MaxLength = 7; code.FontFamily = Look.Mono; AutomationProperties.SetName(code, "Color code, six letters or numbers");
        void Typed() { if (Rgb.Of(code.Text) is { } c && code.Text.Trim('#', ' ').Length == 6) { if (c == Now) return; (hue, strong, bright) = Hsv(c); Draw(); done(c.Hex); } else code.Text = Now.Hex; }
        code.KeyDown += (_, e) => { if (e.Key == Key.Enter) { Typed(); e.Handled = true; } };
        Children.Add(disc); Children.Add(bar); Children.Add(code);
    }

    Rgb Now => Of(hue, strong, bright);
    void Draw() { disc.InvalidateVisual(); bar.InvalidateVisual(); code.Text = Now.Hex; }

    public static (double H, double S, double V) Hsv(Rgb c)
    {
        double r = c.R / 255.0, g = c.G / 255.0, b = c.B / 255.0, hi = Math.Max(r, Math.Max(g, b)), d = hi - Math.Min(r, Math.Min(g, b));
        if (d <= 0) return (0, 0, hi);
        var h = hi == r ? (g - b) / d : hi == g ? (b - r) / d + 2 : (r - g) / d + 4;
        return ((h / 6 + 1) % 1, d / hi, hi);
    }
    public static Rgb Of(double h, double s, double v)
    {
        int Part(double n) { var k = (n + h * 6) % 6; return (int)Math.Round((v - v * s * Math.Max(0, Math.Min(k, Math.Min(4 - k, 1)))) * 255); }
        return new(Part(5), Part(3), Part(1));
    }
    static Color C(Rgb c) => Color.FromRgb((byte)c.R, (byte)c.G, (byte)c.B);
    void Dot(DrawingContext dc, Point p) { dc.DrawEllipse(Skin.B(C(Now)), new Pen(Brushes.White, 2.5), p, 9, 9); dc.DrawEllipse(null, new Pen(new SolidColorBrush(Color.FromArgb(140, 0, 0, 0)), 1), p, 10.5, 10.5); }

    abstract class Handle : FrameworkElement
    {
        protected readonly ColorWheel w;
        protected Handle(ColorWheel w, string name) { this.w = w; Focusable = true; Cursor = Cursors.Hand; AutomationProperties.SetName(this, name); }
        protected abstract void To(Point p); protected abstract void Step(int by);
        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e) { Focus(); CaptureMouse(); To(e.GetPosition(this)); w.Draw(); e.Handled = true; }
        protected override void OnMouseMove(MouseEventArgs e) { if (IsMouseCaptured) { To(e.GetPosition(this)); w.Draw(); } }
        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e) { if (!IsMouseCaptured) return; ReleaseMouseCapture(); w.done(w.Now.Hex); e.Handled = true; }
        protected override void OnKeyDown(KeyEventArgs e) { var by = e.Key is Key.Right or Key.Up ? 1 : e.Key is Key.Left or Key.Down ? -1 : 0; if (by == 0) return; Step(by); w.Draw(); e.Handled = true; }
        protected override void OnKeyUp(KeyEventArgs e) { if (e.Key is Key.Right or Key.Up or Key.Left or Key.Down) { w.done(w.Now.Hex); e.Handled = true; } }
        protected override void OnGotKeyboardFocus(KeyboardFocusChangedEventArgs e) => InvalidateVisual();
        protected override void OnLostKeyboardFocus(KeyboardFocusChangedEventArgs e) => InvalidateVisual();
        protected override HitTestResult HitTestCore(PointHitTestParameters p) => new PointHitTestResult(this, p.HitPoint);
    }

    sealed class Disc : Handle
    {
        static WriteableBitmap? wheel;
        public Disc(ColorWheel w) : base(w, "Color wheel") { }
        static BitmapSource Wheel()
        {
            if (wheel != null) return wheel;
            const int n = 440; var px = new byte[n * n * 4];
            for (var y = 0; y < n; y++) for (var x = 0; x < n; x++)
            {
                double dx = (x + 0.5) / n * 2 - 1, dy = (y + 0.5) / n * 2 - 1, r = Math.Sqrt(dx * dx + dy * dy); if (r > 1.01) continue;
                var c = Of((Math.Atan2(dy, dx) / (2 * Math.PI) + 1) % 1, Math.Min(1, r), 1); var a = Math.Clamp((1 - r) * n / 2 + 0.5, 0, 1); var i = (y * n + x) * 4;
                px[i] = (byte)(c.B * a); px[i + 1] = (byte)(c.G * a); px[i + 2] = (byte)(c.R * a); px[i + 3] = (byte)(255 * a);
            }
            wheel = new WriteableBitmap(n, n, 96, 96, PixelFormats.Pbgra32, null); wheel.WritePixels(new Int32Rect(0, 0, n, n), px, n * 4, 0); wheel.Freeze();
            return wheel;
        }
        protected override void OnRender(DrawingContext dc)
        {
            double r = ActualWidth / 2; var mid = new Point(r, r);
            dc.DrawImage(Wheel(), new Rect(RenderSize));
            if (w.bright < 1) dc.DrawEllipse(new SolidColorBrush(Color.FromArgb((byte)((1 - w.bright) * 255), 0, 0, 0)), null, mid, r, r);
            dc.DrawEllipse(null, new Pen(IsKeyboardFocused ? Look.Text : Look.Stroke, IsKeyboardFocused ? 2.5 : 1), mid, r - 0.5, r - 0.5);
            w.Dot(dc, new Point(r + Math.Cos(w.hue * 2 * Math.PI) * w.strong * r, r + Math.Sin(w.hue * 2 * Math.PI) * w.strong * r));
        }
        protected override void To(Point p)
        {
            double x = p.X / ActualWidth * 2 - 1, y = p.Y / ActualHeight * 2 - 1; w.strong = Math.Min(1, Math.Sqrt(x * x + y * y));
            if (w.strong > 0.02) w.hue = (Math.Atan2(y, x) / (2 * Math.PI) + 1) % 1;
            if (w.bright < 0.06) w.bright = 1;                  // from black, every hue would still be black
        }
        protected override void Step(int by) { if (Keyboard.Modifiers.HasFlag(ModifierKeys.Shift)) w.strong = Math.Clamp(w.strong + by * 0.05, 0, 1); else w.hue = (w.hue + by / 72.0 + 1) % 1; }
    }

    sealed class Bar : Handle
    {
        public Bar(ColorWheel w) : base(w, "Brightness") { }
        protected override void OnRender(DrawingContext dc)
        {
            dc.DrawRoundedRectangle(new LinearGradientBrush(Colors.Black, C(Of(w.hue, w.strong, 1)), 0), new Pen(IsKeyboardFocused ? Look.Text : Look.Stroke, IsKeyboardFocused ? 2.5 : 1), new Rect(0.5, 4, ActualWidth - 1, 16), 8, 8);
            w.Dot(dc, new Point(10 + w.bright * (ActualWidth - 20), 12));
        }
        protected override void To(Point p) => w.bright = Math.Clamp((p.X - 10) / (ActualWidth - 20), 0, 1);
        protected override void Step(int by) => w.bright = Math.Clamp(w.bright + by * 0.03, 0, 1);
    }
}
