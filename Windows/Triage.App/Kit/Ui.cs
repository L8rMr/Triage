using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;

namespace Triage.App;

/// Small building blocks so every page is written the same way (and looks like the Mac's).
public static class Ui
{
    /// A drawn tick box, the same size in every font. (The ☑ character falls back to the emoji font on Windows, which
    /// draws it bigger than ☐ and gets it clipped in its row.) `partial`: some of the items inside are picked.
    public static FrameworkElement Tick(bool on, bool partial = false, double size = 16)
    {
        var b = new Border
        {
            Width = size, Height = size, CornerRadius = new CornerRadius(Math.Round(size * 0.24)), SnapsToDevicePixels = true,
            BorderThickness = new Thickness(on ? 0 : 1.5), BorderBrush = Look.Secondary, Background = on ? Look.ButtonBrush : Brushes.Transparent,
            VerticalAlignment = VerticalAlignment.Center,
        };
        if (on && partial)
            b.Child = new Border { Height = 2, CornerRadius = new CornerRadius(1), Background = Brushes.White, Margin = new Thickness(size * 0.26, 0, size * 0.26, 0), VerticalAlignment = VerticalAlignment.Center };
        else if (on)
            b.Child = new Path
            {
                Data = Geometry.Parse("M 2,6.5 L 5.2,9.6 L 12,2.6"), Stroke = Brushes.White, StrokeThickness = 1.9, Stretch = Stretch.Uniform,
                StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round,
                Margin = new Thickness(size * 0.22, size * 0.26, size * 0.22, size * 0.24),
            };
        return b;
    }

    public static TextBlock T(string text, double size = 13, FontWeight? weight = null, Brush? color = null, bool mono = false, bool wrap = false)
    {
        var t = new TextBlock
        {
            Text = text, FontSize = size * Look.Scale, FontWeight = weight ?? FontWeights.Normal, Foreground = color ?? Look.Text,
            FontFamily = mono ? Look.Mono : Look.Font, TextTrimming = TextTrimming.CharacterEllipsis, HorizontalAlignment = HorizontalAlignment.Left,
            TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap,
        };
        if (Look.Theme.Glow is uint g && Store.Bool("theme.glow", true)) t.Effect = new DropShadowEffect { Color = Look.C(g), BlurRadius = 6, ShadowDepth = 0, Opacity = 0.55 };
        return t;
    }

    public static TextBlock Caps(string text) =>
        T(text.ToUpperInvariant(), 11, FontWeights.SemiBold, Look.Secondary).Also(t => t.Margin = new Thickness(0, 0, 0, 2));

    public static TextBlock Icon(string sf, double size = 14, Brush? color = null) => new()
    {
        Text = Glyph.Of(sf), FontFamily = Look.Icons, FontSize = size, Foreground = color ?? Look.Text,
        VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center,
    };

    public static T Also<T>(this T x, Action<T> f) { f(x); return x; }

    public static StackPanel V(double spacing, params UIElement[] kids) => Stack(Orientation.Vertical, spacing, kids);
    public static StackPanel H(double spacing, params UIElement[] kids) => Stack(Orientation.Horizontal, spacing, kids);

    static StackPanel Stack(Orientation o, double spacing, UIElement[] kids)
    {
        var s = new Spaced { Orientation = o, Spacing = spacing };
        foreach (var k in kids) if (k != null) s.Children.Add(k);
        return s;
    }

    /// A row: left content, flexible space, right content.
    public static DockPanel Row(UIElement left, UIElement? right = null)
    {
        var d = new DockPanel { LastChildFill = true };
        if (right != null) { DockPanel.SetDock(right, Dock.Right); d.Children.Add(right); }
        if (left is FrameworkElement fl && fl.HorizontalAlignment == HorizontalAlignment.Stretch && left is not TextBlock) fl.HorizontalAlignment = HorizontalAlignment.Left;
        if (right is FrameworkElement fr && fr.VerticalAlignment == VerticalAlignment.Stretch) fr.VerticalAlignment = VerticalAlignment.Center;
        d.Children.Add(left);
        return d;
    }

    /// A card in the theme's style (flat, glass, Windows 95 bevel, one-bit, Aqua, XP, dashed CRT).
    public static Border Card(UIElement child, double pad = 16, Brush? tint = null)
    {
        var th = Look.Theme;
        var b = new Border
        {
            Child = child, Padding = new Thickness(pad * Look.Density), CornerRadius = new CornerRadius(th.Radius),
            Background = tint ?? Look.Card, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1),
        };
        switch (th.CardStyle)
        {
            case CardStyle.Bevel:
                b.BorderBrush = Bevel(true);
                b.BorderThickness = new Thickness(2);
                break;
            case CardStyle.OneBit:
                b.BorderThickness = new Thickness(1.5);
                b.Effect = new DropShadowEffect { Color = Colors.Black, ShadowDepth = 3, Direction = 315, BlurRadius = 0, Opacity = 1 };
                break;
            case CardStyle.Glass:
                b.Background = tint ?? (Look.Dark ? Look.B(0xFFFFFF, 12) : Look.B(0xFFFFFF, 190));
                b.BorderBrush = Look.Dark ? Look.B(0xFFFFFF, 22) : Look.B(0x000000, 18);
                break;
            case CardStyle.Aqua:
                b.Effect = new DropShadowEffect { BlurRadius = 8, ShadowDepth = 1, Opacity = 0.25 };
                break;
            case CardStyle.XP:
                b.BorderBrush = Look.B(0x7A96DF);
                break;
            case CardStyle.Dashed:
                b.BorderBrush = Dashes();
                b.Background = tint ?? Look.Card;
                break;
        }
        return b;
    }

    /// Windows 95 bevel: light on the top and left edges, dark on the bottom and right (raised), or the other way (sunken).
    public static Brush Bevel(bool raised)
    {
        var light = raised ? Colors.White : Look.C(0x404040);
        var dark = raised ? Look.C(0x404040) : Colors.White;
        var g = new DrawingGroup();
        g.Children.Add(new GeometryDrawing(new SolidColorBrush(dark), null, new RectangleGeometry(new Rect(0, 0, 100, 100))));
        g.Children.Add(new GeometryDrawing(new SolidColorBrush(light), null, new PathGeometry(new[] { new PathFigure(new Point(0, 0), new PathSegment[] { new LineSegment(new Point(100, 0), false), new LineSegment(new Point(98, 2), false), new LineSegment(new Point(2, 2), false), new LineSegment(new Point(2, 98), false), new LineSegment(new Point(0, 100), false) }, true) })));
        return new DrawingBrush(g) { Stretch = Stretch.Fill };
    }

    /// A dashed edge (the CRT theme's cards), drawn as a tiled brush so any Border can use it.
    static Brush Dashes()
    {
        var c = Look.Accent;
        var g = new DrawingGroup();
        g.Children.Add(new GeometryDrawing(Brushes.Transparent, null, new RectangleGeometry(new Rect(0, 0, 8, 8))));
        g.Children.Add(new GeometryDrawing(c, null, new RectangleGeometry(new Rect(0, 0, 4, 4))));
        g.Children.Add(new GeometryDrawing(c, null, new RectangleGeometry(new Rect(4, 4, 4, 4))));
        return new DrawingBrush(g) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 7, 7), ViewportUnits = BrushMappingMode.Absolute, Stretch = Stretch.None };
    }

    public static Border Pill(string text, Brush? bg = null, Brush? fg = null) => new()
    {
        Child = T(text, 11, FontWeights.SemiBold, fg ?? Look.Text), Background = bg ?? Look.Faint,
        CornerRadius = new CornerRadius(20), Padding = new Thickness(8, 2, 8, 3), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left,
    };

    // MARK: Buttons (template built in code: a rounded border around the content, with hover and press states)

    public static Button Btn(string text, Action onClick, bool primary = false, string? icon = null, bool small = false)
    {
        var content = icon == null ? (UIElement)T(text, small ? 12 : 13, FontWeights.SemiBold, primary ? OnAccent : Look.Text)
                                   : H(6, Icon(icon, small ? 11 : 13, primary ? OnAccent : Look.Text), T(text, small ? 12 : 13, FontWeights.SemiBold, primary ? OnAccent : Look.Text));
        var b = new Button { Content = content, Cursor = Cursors.Hand, Padding = small ? new Thickness(10, 3, 10, 4) : new Thickness(14, 6, 14, 7) };
        b.Template = ButtonTemplate(primary ? Look.ButtonBrush : Look.Faint, primary);
        b.Click += (_, _) => onClick();
        return b;
    }

    public static Button IconBtn(string sf, Action onClick, string? tip = null, double size = 14)
    {
        var b = new Button { Content = Icon(sf, size, Look.Secondary), Cursor = Cursors.Hand, Padding = new Thickness(6), ToolTip = tip };
        AutomationProperties.SetName(b, tip ?? sf);   // Narrator reads this, not the icon font's private-use glyph
        b.Template = ButtonTemplate(Brushes.Transparent, false);
        b.Click += (_, _) => onClick();
        return b;
    }

    /// Text on the accent color: dark on a light accent (a pale custom accent made white-on-white pills), white on a dark one.
    static Brush OnAccent => OnColor(Look.ButtonRGB);
    static Brush OnColor(uint c)
    {
        {
            double L(uint v) { var x = v / 255.0; return x <= 0.03928 ? x / 12.92 : Math.Pow((x + 0.055) / 1.055, 2.4); }
            var lum = 0.2126 * L((c >> 16) & 0xFF) + 0.7152 * L((c >> 8) & 0xFF) + 0.0722 * L(c & 0xFF);
            return lum > 0.35 ? Look.B(0x06140E) : Brushes.White;
        }
    }

    static ControlTemplate ButtonTemplate(Brush bg, bool primary)
    {
        var t = new ControlTemplate(typeof(Button));
        var border = new FrameworkElementFactory(typeof(Border), "bd");
        border.SetValue(Border.BackgroundProperty, bg);
        var win95 = Look.Theme.CardStyle == CardStyle.Bevel;
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(win95 ? 0 : Look.Theme.Id == "mac1bit" ? 4 : 8));
        border.SetValue(Border.PaddingProperty, new TemplateBindingExtension(Control.PaddingProperty));
        if (win95)
        {
            border.SetValue(Border.BorderBrushProperty, new LinearGradientBrush(Colors.White, Colors.Black, 45));
            border.SetValue(Border.BorderThicknessProperty, new Thickness(2));
            border.SetValue(Border.BackgroundProperty, Look.B(0xC0C0C0));
        }
        else if (Look.Theme.Id == "mac1bit")
        {
            border.SetValue(Border.BorderBrushProperty, Brushes.Black);
            border.SetValue(Border.BorderThicknessProperty, new Thickness(1.5));
        }
        var cp = new FrameworkElementFactory(typeof(ContentPresenter));
        cp.SetValue(ContentPresenter.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        cp.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
        border.AppendChild(cp);
        t.VisualTree = border;
        var hover = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
        hover.Setters.Add(new Setter(UIElement.OpacityProperty, 0.85, "bd"));
        if (!primary && bg == Brushes.Transparent) hover.Setters.Add(new Setter(Border.BackgroundProperty, Look.Faint, "bd"));
        t.Triggers.Add(hover);
        var press = new Trigger { Property = ButtonBase.IsPressedProperty, Value = true };
        press.Setters.Add(new Setter(UIElement.OpacityProperty, 0.65, "bd"));
        t.Triggers.Add(press);
        var off = new Trigger { Property = UIElement.IsEnabledProperty, Value = false };
        off.Setters.Add(new Setter(UIElement.OpacityProperty, 0.4, "bd"));
        t.Triggers.Add(off);
        return t;
    }

    /// A segmented control (View only / Full control, theme mode…).
    public static Border Segments<TVal>(IList<(TVal value, string label)> items, TVal current, Action<TVal> pick)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (v, label) in items)
        {
            var on = Equals(v, current);
            var b = new Border
            {
                Child = T(label, 12, FontWeights.SemiBold, on ? OnColor(Look.ChoiceRGB) : Look.Text), Padding = new Thickness(14, 5, 14, 6),
                Background = on ? Look.ChoiceBrush : Brushes.Transparent, CornerRadius = new CornerRadius(7), Cursor = Cursors.Hand,
            };
            var val = v;
            b.MouseLeftButtonUp += (_, _) => pick(val);
            p.Children.Add(b);
        }
        return new Border { Child = p, Background = Look.Faint, CornerRadius = new CornerRadius(9), Padding = new Thickness(2) };
    }

    public static CheckBox Toggle(string label, bool on, Action<bool> changed)
    {
        var c = new CheckBox { Content = T(label, 13), IsChecked = on, VerticalContentAlignment = VerticalAlignment.Center, Foreground = Look.Text };
        c.Checked += (_, _) => changed(true);
        c.Unchecked += (_, _) => changed(false);
        return c;
    }

    public static TextBox Field(string text = "", string? placeholder = null, double width = double.NaN)
    {
        var t = new TextBox
        {
            Text = text, Width = width, FontSize = 13 * Look.Scale, FontFamily = Look.Font, Padding = new Thickness(8, 5, 8, 5),
            Background = Look.Faint, Foreground = Look.Text, BorderBrush = Look.Stroke, CaretBrush = Look.Accent,
            VerticalContentAlignment = VerticalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
        };
        if (placeholder != null) Placeholder(t, placeholder);
        return t;
    }

    /// A gray hint inside an empty text box (drawn as its background, sized to the box).
    public static void Placeholder(TextBox t, string hint)
    {
        var bg = t.Background;
        void Upd()
        {
            if (t.Text.Length > 0 || t.ActualWidth <= 0) { t.Background = bg; return; }
            var face = new Border
            {
                Width = t.ActualWidth, Height = t.ActualHeight, Background = bg,
                Child = T(hint, 13, color: Look.Tertiary).Also(x => { x.VerticalAlignment = VerticalAlignment.Center; x.Margin = new Thickness(t.Padding.Left + 3, 0, 0, 0); }),
            };
            t.Background = new VisualBrush(face) { Stretch = Stretch.None, AlignmentX = AlignmentX.Left, AlignmentY = AlignmentY.Top };
        }
        t.TextChanged += (_, _) => Upd();
        t.SizeChanged += (_, _) => Upd();
    }

    /// A thin capsule progress bar.
    public static Grid Bar(double fraction, Brush color, double height = 6)
    {
        var g = new Grid { Height = height };
        g.Children.Add(new Border { Background = Look.Faint, CornerRadius = new CornerRadius(height / 2) });
        var fill = new Border { Background = color, CornerRadius = new CornerRadius(height / 2), HorizontalAlignment = HorizontalAlignment.Left };
        g.Children.Add(fill);
        g.SizeChanged += (_, e) => fill.Width = Math.Max(height, e.NewSize.Width * Math.Clamp(fraction, 0, 1));
        return g;
    }

    public static ScrollViewer Scroll(UIElement content) => new()
    {
        Content = content, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
        Padding = new Thickness(28 * Look.Density, 22 * Look.Density, 28 * Look.Density, 28 * Look.Density),
    };

    /// Wrap panel with equal-width tiles (like a LazyVGrid with adaptive columns).
    public static UniformGridAuto Grid(double minWidth, double spacing, IEnumerable<UIElement> items) => new UniformGridAuto(minWidth, spacing, items);

    public static UIElement PageTitle(string title, string subtitle) =>
        V(4, T(title, 28, FontWeights.Bold), T(subtitle, 13, color: Look.Secondary, wrap: true));

    public static void Hand(this FrameworkElement e, Action onClick)
    {
        e.Cursor = Cursors.Hand;
        e.MouseLeftButtonUp += (_, ev) => { ev.Handled = true; onClick(); };
    }
}

/// A stack that keeps a gap between its children, however they're added (children added later get it too).
public sealed class Spaced : StackPanel
{
    public double Spacing;
    static readonly System.Runtime.CompilerServices.ConditionalWeakTable<FrameworkElement, object> spaced = new();

    protected override void OnVisualChildrenChanged(DependencyObject added, DependencyObject removed)
    {
        base.OnVisualChildrenChanged(added, removed);
        if (removed is FrameworkElement r && spaced.TryGetValue(r, out _))
        {
            r.Margin = Orientation == Orientation.Vertical ? new Thickness(r.Margin.Left, r.Margin.Top - Spacing, r.Margin.Right, r.Margin.Bottom)
                                                            : new Thickness(r.Margin.Left - Spacing, r.Margin.Top, r.Margin.Right, r.Margin.Bottom);
            spaced.Remove(r);
        }
        if (added is FrameworkElement fe)
        {
            if (Orientation == Orientation.Horizontal && fe.VerticalAlignment == VerticalAlignment.Stretch) fe.VerticalAlignment = VerticalAlignment.Center;
            if (Children.IndexOf(fe) > 0 && Spacing != 0 && !spaced.TryGetValue(fe, out _))
            {
                fe.Margin = Orientation == Orientation.Vertical ? new Thickness(fe.Margin.Left, fe.Margin.Top + Spacing, fe.Margin.Right, fe.Margin.Bottom)
                                                                : new Thickness(fe.Margin.Left + Spacing, fe.Margin.Top, fe.Margin.Right, fe.Margin.Bottom);
                spaced.Add(fe, true);
            }
        }
    }
}

/// Columns that fit the width (each at least `minWidth`), items laid out left to right.
public sealed class UniformGridAuto : Panel
{
    readonly double min, gap;
    readonly bool fill;      // never more columns than items: two wide charts instead of two and a hole

    public UniformGridAuto(double minWidth, double spacing, IEnumerable<UIElement> items, bool fill = false)
    {
        this.fill = fill; min = minWidth; gap = spacing;
        foreach (var i in items) Children.Add(i);
    }

    int Cols(double w)
    {
        var n = Math.Max(1, (int)((w + gap) / (min + gap)));
        return fill ? Math.Clamp(Children.Count, 1, n) : n;
    }

    protected override Size MeasureOverride(Size avail)
    {
        var w = double.IsInfinity(avail.Width) ? min * 3 : avail.Width;
        var cols = Cols(w);
        var cw = (w - gap * (cols - 1)) / cols;
        double h = 0, rowH = 0;
        for (var i = 0; i < Children.Count; i++)
        {
            Children[i].Measure(new Size(cw, double.PositiveInfinity));
            rowH = Math.Max(rowH, Children[i].DesiredSize.Height);
            if (i % cols == cols - 1 || i == Children.Count - 1) { h += rowH + (i == Children.Count - 1 ? 0 : gap); rowH = 0; }
        }
        return new Size(w, h);
    }

    protected override Size ArrangeOverride(Size final)
    {
        var cols = Cols(final.Width);
        var cw = (final.Width - gap * (cols - 1)) / cols;
        double y = 0;
        for (var r = 0; r * cols < Children.Count; r++)
        {
            var row = Enumerable.Range(r * cols, Math.Min(cols, Children.Count - r * cols)).ToList();
            var rowH = row.Max(i => Children[i].DesiredSize.Height);
            foreach (var i in row) Children[i].Arrange(new Rect((i % cols) * (cw + gap), y, cw, rowH));
            y += rowH + gap;
        }
        return final;
    }
}

/// A line chart of recent values with a soft fill underneath.
public sealed class Sparkline : FrameworkElement
{
    public IReadOnlyList<double> Values = Array.Empty<double>();
    public double Max = 100;
    public Color Color = Colors.LimeGreen;

    public Sparkline(IReadOnlyList<double> values, double max, Color color) { Values = values; Max = max; Color = color; }

    public void Set(IReadOnlyList<double> v) { Values = v; InvalidateVisual(); }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; var h = ActualHeight;
        if (Values.Count < 2 || w <= 0 || h <= 0) return;
        var max = Max > 0 ? Max : Math.Max(1, Values.Max());
        var step = w / (Values.Count - 1);          // stretched across the width, like the Mac's
        var x0 = 0.0;
        var line = new StreamGeometry();
        var fill = new StreamGeometry();
        using (var g = line.Open())
        using (var f = fill.Open())
        {
            for (var i = 0; i < Values.Count; i++)
            {
                var p = new Point(x0 + i * step, h - Math.Clamp(Values[i] / max, 0, 1) * (h - 2) - 1);
                if (i == 0) { g.BeginFigure(p, false, false); f.BeginFigure(new Point(p.X, h), true, true); f.LineTo(p, false, false); }
                else { g.LineTo(p, true, true); f.LineTo(p, false, false); }
            }
            f.LineTo(new Point(w, h), false, false);
        }
        dc.DrawGeometry(new LinearGradientBrush(Color.FromArgb(70, Color.R, Color.G, Color.B), Color.FromArgb(0, Color.R, Color.G, Color.B), 90), null, fill);
        dc.DrawGeometry(null, new Pen(new SolidColorBrush(Color), 1.6) { LineJoin = PenLineJoin.Round }, line);
    }
}

/// The heart trace, the same way the Mac draws it: a bedside-monitor sweep. Each 3-second pass of trace is built once
/// (lead II, beats spaced by the heart rate with a little breathing sway); a write head reveals it left to right while the
/// previous pass is erased just ahead of it. Every display frame only moves the head, so it's as smooth as the screen.
public sealed class PulseLine : FrameworkElement
{
    public double Bpm = 60;
    public Color Color = Colors.LimeGreen;
    public bool Grid;
    const double Span = 3.0;
    readonly List<(double t, double rr)> beats = new();
    StreamGeometry? fresh, old;
    double passStart = -1, breath, drawnBpm, w0, h0;
    Point[] headPath = Array.Empty<Point>();
    readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
    double Now => clock.Elapsed.TotalSeconds;

    public PulseLine(double bpm, Color color, bool grid = false)
    {
        Bpm = bpm; Color = color; Grid = grid;
        IsHitTestVisible = false;
        Loaded += (_, _) => CompositionTarget.Rendering += Tick;
        Unloaded += (_, _) => CompositionTarget.Rendering -= Tick;
    }

    double NextRR()
    {
        var rr = 60 / Math.Clamp(Bpm, 35, 200);
        breath += rr;
        var sway = Math.Sin(breath * 2 * Math.PI / 4.5) * 0.02;
        return rr * (1 + sway);          // breathing, and no more than that: the beats you can count are the number
    }

    void Fill(double end)
    {
        if (beats.Count > 0 && beats[^1].t < passStart - 2) beats.Clear();
        if (beats.Count == 0) beats.Add((passStart + 0.3, 60 / Math.Clamp(Bpm, 35, 200)));
        while (beats[^1].t < end) { var rr = NextRR(); beats.Add((beats[^1].t + rr, rr)); }
        beats.RemoveAll(b => b.t < passStart - Span - 1);
    }

    /// Lead II from smooth bumps around each R peak; QT follows Bazett so fast beats tuck the T wave in.
    double Signal(double t)
    {
        static double G(double x, double mu, double s, double a) { var z = (x - mu) / s; return a * Math.Exp(-0.5 * z * z); }
        var v = 0.015 * Math.Sin(t * 2 * Math.PI / 6.5);
        foreach (var b in beats)
        {
            if (b.t <= t - 0.75 || b.t >= t + 0.3) continue;
            var d = t - b.t;
            var qt = 0.40 * Math.Sqrt(b.rr);
            var pr = 0.12 + 0.05 * Math.Min(b.rr, 1.2) / 1.2;
            v += G(d, -pr, 0.024, 0.12) + G(d, -0.030, 0.008, -0.12) + G(d, 0, 0.010, 1.0) + G(d, 0.030, 0.010, -0.26) + G(d, qt * 0.66, qt * 0.12, 0.30);
        }
        return v;
    }

    /// The whole pass, sampled every 2 ms so the narrow QRS is never skipped.
    StreamGeometry Trace(out Point[] head)
    {
        double w = ActualWidth, h = ActualHeight, mid = h * 0.62, scale = h * 0.55;
        var g = new StreamGeometry();
        var pts = new List<Point>();
        double lastX = -10;
        using (var c = g.Open())
        {
            for (var t = 0.0; t <= Span; t += 0.002)
            {
                var p = new Point(t / Span * w, mid - Signal(passStart + t) * scale);
                if (t == 0) c.BeginFigure(p, false, false); else c.LineTo(p, true, true);
                if (p.X - lastX >= 1.5) { pts.Add(p); lastX = p.X; }
            }
        }
        g.Freeze();
        head = pts.ToArray();
        return g;
    }

    void Pass()
    {
        passStart = Now;
        Fill(passStart + Span + 0.5);
        drawnBpm = Bpm;
        old = fresh;
        fresh = Trace(out headPath);
        w0 = ActualWidth; h0 = ActualHeight;
    }

    void Replan()
    {
        var n = Now;
        beats.RemoveAll(b => b.t > n + 0.3);
        Fill(passStart + Span + 0.5);
        fresh = Trace(out headPath);
        drawnBpm = Bpm;
    }

    void Tick(object? s, EventArgs e)
    {
        if (ActualWidth < 4 || ActualHeight < 4) return;
        if (passStart < 0 || Now - passStart >= Span || Math.Abs(ActualWidth - w0) > 0.5 || Math.Abs(ActualHeight - h0) > 0.5) Pass();
        else if (Math.Abs(Bpm - drawnBpm) >= 1) Replan();
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; var h = ActualHeight;
        if (w <= 0 || h <= 0) return;
        if (Grid)
        {
            var gp = new Pen(new SolidColorBrush(Color.FromArgb(22, Color.R, Color.G, Color.B)), 1);
            for (double x = 0; x < w; x += 24) dc.DrawLine(gp, new Point(x, 0), new Point(x, h));
            for (double y = 0; y < h; y += 24) dc.DrawLine(gp, new Point(0, y), new Point(w, y));
        }
        if (fresh == null) return;
        var still = Look.ReduceMotion;
        var frac = still ? 1 : Math.Clamp((Now - passStart) / Span, 0, 1);
        var head = frac * w;
        var gap = w * 0.06;
        var pen = new Pen(new SolidColorBrush(Color), 1.6) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        var glow = new Pen(new SolidColorBrush(Color.FromArgb(55, Color.R, Color.G, Color.B)), 5) { LineJoin = PenLineJoin.Round };
        if (old != null && !still && head + gap < w)
        {
            dc.PushClip(new RectangleGeometry(new Rect(head + gap, 0, w - head - gap, h)));
            dc.DrawGeometry(null, glow, old); dc.DrawGeometry(null, pen, old);
            dc.Pop();
        }
        dc.PushClip(new RectangleGeometry(new Rect(0, 0, head, h)));
        dc.DrawGeometry(null, glow, fresh); dc.DrawGeometry(null, pen, fresh);
        dc.Pop();
        if (still || headPath.Length == 0) return;
        // the write head rides the trace
        var i = Math.Clamp((int)(frac * (headPath.Length - 1)), 0, headPath.Length - 1);
        var j = Math.Min(i + 1, headPath.Length - 1);
        var k = frac * (headPath.Length - 1) - i;
        var p = new Point(headPath[i].X + (headPath[j].X - headPath[i].X) * k, headPath[i].Y + (headPath[j].Y - headPath[i].Y) * k);
        dc.DrawEllipse(new SolidColorBrush(Color.FromArgb(64, Color.R, Color.G, Color.B)), null, p, 4, 4);
        dc.DrawEllipse(new SolidColorBrush(Color), null, p, 2, 2);
    }
}

/// Thin, rounded scrollbars in the theme's colors (instead of Windows' grey classic bars), for every scroll view.
public static class Scrollbars
{
    public static void Apply()
    {
        var thumb = Look.Dark ? "#55FFFFFF" : "#44000000";
        var hot = Look.Dark ? "#88FFFFFF" : "#77000000";
        if (Look.Theme.Id is "win95" or "xp") { Application.Current.Resources.Remove(typeof(System.Windows.Controls.Primitives.ScrollBar)); return; }   // the retro themes keep the classic bars
        var xaml = $@"
<Style xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' TargetType='ScrollBar'>
  <Setter Property='Background' Value='Transparent'/>
  <Setter Property='Width' Value='10'/>
  <Setter Property='MinWidth' Value='10'/>
  <Setter Property='Template'>
    <Setter.Value>
      <ControlTemplate TargetType='ScrollBar'>
        <Grid Background='Transparent'>
          <Track x:Name='PART_Track' IsDirectionReversed='True'>
            <Track.Thumb>
              <Thumb>
                <Thumb.Template>
                  <ControlTemplate TargetType='Thumb'>
                    <Border x:Name='b' CornerRadius='3' Background='{thumb}' Margin='2,2,2,2'/>
                    <ControlTemplate.Triggers>
                      <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='{hot}'/></Trigger>
                      <Trigger Property='IsDragging' Value='True'><Setter TargetName='b' Property='Background' Value='{hot}'/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Thumb.Template>
              </Thumb>
            </Track.Thumb>
          </Track>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property='Orientation' Value='Horizontal'>
      <Setter Property='Width' Value='Auto'/>
      <Setter Property='MinWidth' Value='0'/>
      <Setter Property='Height' Value='10'/>
      <Setter Property='MinHeight' Value='10'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='ScrollBar'>
            <Grid Background='Transparent'>
              <Track x:Name='PART_Track' IsDirectionReversed='False'>
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType='Thumb'>
                        <Border x:Name='b' CornerRadius='3' Background='{thumb}' Margin='2,2,2,2'/>
                        <ControlTemplate.Triggers>
                          <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='{hot}'/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Trigger>
  </Style.Triggers>
</Style>";
        try { Application.Current.Resources[typeof(System.Windows.Controls.Primitives.ScrollBar)] = (Style)System.Windows.Markup.XamlReader.Parse(xaml); } catch { }
    }
}
