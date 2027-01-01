using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Triage.App;

/// What pages are made of. A page says what a thing is (a section, a row, a reading, the main button); the skin decides how it
/// looks (Skins/Skin.Pieces.cs). Nothing here knows which theme is on.
public static class Ui
{
    static Skin S => Skin.Current;

    // MARK: Words and pictures

    /// Text in one of the old scale's sizes (9 to 30); the theme picks its nearest. `color` null: ink.
    public static TextBlock T(string text, double size = 13, FontWeight? weight = null, Brush? color = null, bool mono = false, bool wrap = false) => S.Text(text, size, weight ?? FontWeights.Normal, color, mono, wrap);
    /// Text inside something you press: it takes that thing's color.
    public static TextBlock Lbl(string text, double size = 13, FontWeight? weight = null) => T(text, size, weight).Also(t => { t.ClearValue(TextBlock.ForegroundProperty); t.VerticalAlignment = VerticalAlignment.Center; });
    public static FrameworkElement Caps(string text) => S.Label(text);
    public static FrameworkElement Head(string text) => S.Heading(text);
    public static FrameworkElement Icon(string symbol, double size = 14, Brush? color = null, bool on = false) => S.Icon(symbol, size, color ?? Look.Text, on);
    public static FrameworkElement FileIcon(string path, bool dir = false, double size = 20) => S.FileIcon(path, Pane.KindOf(path), dir, size);
    public static FrameworkElement AppIcon(string? path, string name, double size = 24) => S.AppIcon(path, name, size);

    // MARK: Putting things together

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
        if (left is FrameworkElement fl && fl.HorizontalAlignment == HorizontalAlignment.Stretch && left is not (TextBlock or Panel)) fl.HorizontalAlignment = HorizontalAlignment.Left;
        if (right is FrameworkElement fr && fr.VerticalAlignment == VerticalAlignment.Stretch) fr.VerticalAlignment = VerticalAlignment.Center;
        d.Children.Add(left);
        return d;
    }
    public static ScrollViewer Scroller(UIElement content) => new ScrollViewer { Content = content, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }.Also(s => { if (S.WholeRows) WholeRows.On(s); });
    public static ScrollViewer Scroll(UIElement content) => Scroller(content).Also(s => s.Padding = new Thickness(24, 16, 24, 24));
    /// Tiles of equal width, as many across as fit.
    public static UniformGridAuto Grid(double minWidth, double spacing, IEnumerable<UIElement> items) => new(minWidth, spacing, items);
    public static void Hand(this FrameworkElement e, Action onClick) { e.Cursor = Cursors.Hand; e.MouseLeftButtonUp += (_, ev) => { ev.Handled = true; onClick(); }; }

    // MARK: A page and its parts

    /// A page. `sentence`: what was found ("You could get 23.5 GB back."). Without one the page is a place and `name` is its title.
    public static UIElement Page(string name, string? sentence, string? note, UIElement? actions, IEnumerable<UIElement?> body, UIElement? foot = null, bool fill = false) =>
        S.Page(new PageSpec { Name = name, Sentence = sentence, Note = note, Actions = actions, Body = body.OfType<UIElement>().ToList(), Foot = foot, Fill = fill });
    public static UIElement Foot(string title, string note, UIElement? button) => S.Foot(title, note, button);
    public static UIElement Section(string title, string? note, params UIElement?[] kids) => S.Section(title, note, kids).Also(e => { if (e.Uid.Length == 0) e.Uid = title; });       // so a link can find it (SettingsPage.Find)
    public static UIElement Rows(params UIElement?[] rows) => S.Rows(rows);
    public static UIElement Rows(IEnumerable<UIElement?> rows) => S.Rows(rows);
    public static FrameworkElement Setting(string title, string? hint, UIElement? control) => S.Setting(title, hint, control);
    public static FrameworkElement Item(UIElement? icon, string title, string? sub = null, UIElement? right = null, Action? click = null, string tone = "plain") => S.Item(icon, title, sub, right, click, tone);
    public static FrameworkElement Fact(string name, string value) => S.Fact(name, value);
    public static FrameworkElement Line(Reading r) => S.Line(r);
    public static FrameworkElement Strip(IReadOnlyList<Share> parts) => S.Strip(parts);
    public static FrameworkElement Tile(string icon, string title, string note, Action open) => S.Tile(icon, title, note, open);
    public static FrameworkElement Card(UIElement child, double pad = 16) => S.Card(child, pad);
    public static FrameworkElement Empty(string icon, string title, string text, UIElement? button = null) => S.Empty(icon, title, text, button);
    public static FrameworkElement Trouble(string what, string then = "", UIElement? button = null) => S.Trouble(what, then, button);
    public static FrameworkElement Waiting(string text) => S.Waiting(text);
    public static FrameworkElement Note(string text) => T(text, 11, color: Look.Secondary, wrap: true).Also(t => { t.MaxWidth = 760; t.Margin = new Thickness(0, 10, 0, 0); });
    public static FrameworkElement Tag(string text, string tone = "plain") => S.Tag(text, tone);

    // MARK: Controls

    public static FrameworkElement Btn(string text, Action onClick, bool primary = false, string? icon = null, bool small = false) => S.Button(text, onClick, primary, icon, small);
    public static FrameworkElement Link(string text, Action onClick) => S.Link(text, onClick);
    public static FrameworkElement IconBtn(string icon, Action onClick, string? tip = null, double size = 14, bool on = false) => S.IconButton(icon, onClick, tip, size, on);
    public static FrameworkElement Segments<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false) => S.Choice(items, current, pick, wide);
    public static FrameworkElement Tick(bool on, bool partial = false, double size = 18, Action? act = null, string? name = null) => S.Tick(on, partial, size, act, name);
    public static FrameworkElement Radio(bool on, Action act, string name) => S.Radio(on, act, name);
    /// A switch, with its label beside it unless that's empty.
    public static FrameworkElement Toggle(string label, bool on, Action<bool> changed, string? name = null)
    {
        var s = S.Switch(on, changed, label.Length > 0 ? label : name ?? "");
        return label.Length == 0 ? s : H(10, s, T(label, 13).Also(t => t.VerticalAlignment = VerticalAlignment.Center));
    }
    /// A tick box with its label.
    public static FrameworkElement Check(string label, bool on, Action<bool> changed)
    {
        var state = on; FrameworkElement b = null!;
        b = S.Tick(on, false, 18, () => { state = !state; if (b is Press p) p.On = state; changed(state); }, label);
        return H(10, b, T(label, 13).Also(t => { t.VerticalAlignment = VerticalAlignment.Center; t.Cursor = Cursors.Hand; t.MouseLeftButtonUp += (_, _) => { state = !state; if (b is Press p) p.On = state; changed(state); }; }));
    }
    public static TextBox Field(string text = "", string? placeholder = null, double width = double.NaN)
    {
        var t = new TextBox { Text = text, Width = width, VerticalAlignment = VerticalAlignment.Center };
        if (placeholder != null) { Aid.SetHint(t, placeholder); AutomationProperties.SetName(t, placeholder); }
        return t;
    }
    public static ComboBox Combo<V>(IEnumerable<(V value, string label)> items, V current, Action<V> pick, double width = double.NaN, string? name = null)
    {
        var c = new ComboBox { Width = width, MinWidth = 90 };
        foreach (var (v, label) in items) c.Items.Add(new ComboBoxItem { Content = label, Tag = v, IsSelected = Equals(v, current) });
        c.SelectionChanged += (_, _) => { if (c.SelectedItem is ComboBoxItem { Tag: V v }) pick(v); };
        if (name != null) AutomationProperties.SetName(c, name);
        return c;
    }
    /// A slider with its value written beside it.
    public static FrameworkElement Slide(double min, double max, double value, Func<double, string> say, Action<double> moved, double width = 220, string? name = null, Action<double>? let = null, double step = 0)
    {
        var words = T(say(value), 13, color: Look.Secondary).Also(t => { t.MinWidth = 48; t.VerticalAlignment = VerticalAlignment.Center; });
        var s = new Slider { Minimum = min, Maximum = max, Value = value, Width = width, SmallChange = step > 0 ? step : (max - min) / 100, LargeChange = step > 0 ? step : (max - min) / 10 };
        if (step > 0) { s.TickFrequency = step; s.IsSnapToTickEnabled = true; }
        s.ValueChanged += (_, e) => { words.Text = say(e.NewValue); moved(e.NewValue); };
        if (let != null) { s.PreviewMouseLeftButtonUp += (_, _) => s.Dispatcher.BeginInvoke(() => let(s.Value)); s.KeyUp += (_, e) => { if (e.Key is Key.Left or Key.Right or Key.Up or Key.Down or Key.PageUp or Key.PageDown) let(s.Value); }; }
        if (name != null) AutomationProperties.SetName(s, name);
        return H(12, s, words);
    }
    /// How much of something. `live`: something underway, in the accent; otherwise a plain reading.
    public static Meter Bar(double fraction, bool live = false, double? mark = null, bool past = false, bool warn = false) => new() { Fraction = fraction, Live = live, MarkAt = mark, Past = past, Warn = warn };

    // MARK: Charts and the heart

    public static PulseLine Pulse(PulseSize size) => new(size);
    public static FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height = 34) => S.Spark(values, max, key, height);
    public static FrameworkElement Area(IReadOnlyList<(double t, double v)> pts, string key, double? min = null, double? max = null, double height = 120, string[]? labels = null) => S.AreaChart(pts, key, min, max, height, labels);
    public static FrameworkElement Bars(IReadOnlyList<(string label, double value)> data, string key, double height = 90) => S.BarChart(data, key, height);

    // MARK: Asking

    /// A yes-or-no question with a button that says the result. False for Cancel and Escape.
    public static bool Confirm(string title, string text, string yes, string from = "Triage", IEnumerable<QRow>? rows = null, bool danger = false) =>
        Answer(new Question { Title = title, Text = text, From = from, Rows = rows?.ToList() ?? new(), Danger = danger, Icon = danger ? "warning" : "help", Buttons = { ("no", "Cancel", false), ("yes", yes, true) } }) == "yes";
    /// Something to know, with one button.
    public static void Tell(string title, string text, string from = "Triage") => Answer(new Question { Title = title, Text = text, From = from, Icon = "info", Buttons = { ("ok", "OK", true) } });
    /// The question in the main window when it's there to ask, else in a window of its own.
    public static string? Answer(Question q)
    {
        var main = TriageApplication.Current?.Main;
        if (main is { IsLoaded: true, IsVisible: true, Asking: false } && main.WindowState != WindowState.Minimized && main.OwnedWindows.Cast<Window>().All(w => !w.IsActive)) { main.Activate(); return main.Ask(q); }
        string? answer = null; Window? w = null;
        var owner = main?.OwnedWindows.Cast<Window>().FirstOrDefault(x => x.IsActive) ?? main;
        w = Win.Make(owner, q.From, q.Width + 60, double.NaN, new Border { Padding = new Thickness(6), Child = S.Dialog(q, a => { answer = a; w!.Close(); }) });
        w.PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) w.Close(); };
        w.ShowDialog();
        return answer;
    }

    // MARK: Looking around in what's drawn

    public static T? Find<T>(DependencyObject root, Func<T, bool>? ok = null) where T : DependencyObject
    {
        if (root is T me && (ok == null || ok(me))) return me;
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(root); i++) if (Find(VisualTreeHelper.GetChild(root, i), ok) is { } hit) return hit;
        return null;
    }
    /// The words inside something, for a screen reader.
    public static string WordsIn(object? o) => o switch
    {
        string s => s, TextBlock t => t.Text.Length > 0 ? t.Text : string.Concat(t.Inlines.OfType<System.Windows.Documents.Run>().Select(r => r.Text)),
        Panel p => string.Join(" ", p.Children.Cast<object>().Select(WordsIn).Where(x => x.Length > 0)), Decorator d => WordsIn(d.Child), ContentControl c => WordsIn(c.Content), _ => "",
    };
}

/// A second window (Help, what's behind a reading), in the theme's own frame.
public static class Win
{
    public static Window Make(Window? owner, string title, double width, double height, UIElement body, bool resize = false)
    {
        var w = new Window
        {
            Title = title, Width = width, ShowInTaskbar = owner == null, ResizeMode = resize ? ResizeMode.CanResize : ResizeMode.NoResize, WindowStyle = WindowStyle.SingleBorderWindow,
            FontFamily = Look.Font, Foreground = Look.Text, Background = Look.Bg, WindowStartupLocation = owner is { IsVisible: true } ? WindowStartupLocation.CenterOwner : WindowStartupLocation.CenterScreen,
        };
        if (double.IsNaN(height)) w.SizeToContent = SizeToContent.Height; else w.Height = height;
        if (owner is { IsLoaded: true }) w.Owner = owner;
        w.MaxHeight = SystemParameters.WorkArea.Height;
        Caption.Listen(w);
        Caption.Frame(w, Skin.Current.Shape, resize);
        Set(w, body);
        void Again() => w.Close();      // another theme: these are quick to open again
        Look.Changed += Again; w.Closed += (_, _) => Look.Changed -= Again;
        w.KeyDown += (_, e) => { if (e.Key == Key.Escape) w.Close(); };
        return w;
    }
    /// Other contents in the same window.
    public static void Set(Window w, UIElement body)
    {
        TextOptions.SetTextFormattingMode(w, Skin.Current.Formatting(VisualTreeHelper.GetDpi(w).DpiScaleX));
        TextOptions.SetTextRenderingMode(w, Skin.Current.Smooth ? TextRenderingMode.Auto : TextRenderingMode.Aliased);
        w.Content = Skin.Current.WindowFrame(w, w.Title, body);
        if (Skin.Current.ZoomNow is var z && Math.Abs(z - 1) > 0.001 && w.Content is FrameworkElement f) f.LayoutTransform = new ScaleTransform(z, z);
    }
}

/// A stack that keeps a gap between its children, however they're added (children added later get it too).
public sealed class Spaced : StackPanel
{
    public double Spacing;
    /// Across: the last thing gets the room that's left, so its words end in "…" instead of being cut.
    public bool Trim;
    protected override Size MeasureOverride(Size a)
    {
        if (!Trim || Orientation != Orientation.Horizontal || double.IsInfinity(a.Width)) return base.MeasureOverride(a);
        double x = 0, h = 0;
        for (var i = 0; i < Children.Count; i++) { var c = Children[i]; c.Measure(new Size(i == Children.Count - 1 ? Math.Max(0, a.Width - x) : double.PositiveInfinity, a.Height)); x += c.DesiredSize.Width; h = Math.Max(h, c.DesiredSize.Height); }
        return new Size(x, h);
    }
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

/// A line of recent values, drawn with the skin's pen.
public sealed class Sparkline : FrameworkElement
{
    readonly IReadOnlyList<double> values; readonly double max; readonly Skin.ChartPen pen;
    public Sparkline(IReadOnlyList<double> values, double max, Skin.ChartPen pen) { this.values = values; this.max = max; this.pen = pen; }

    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth - (pen.Dot ? 4 : 0); var h = ActualHeight;
        if (values.Count < 2 || w <= 0 || h <= 0) return;
        var top = max > 0 ? max : Math.Max(1, values.Max() * 1.1);
        Point P(int i) => new(i * w / (values.Count - 1), h - 1.5 - Math.Clamp(values[i] / top, 0, 1) * (h - 4));
        var line = new StreamGeometry();
        using (var g = line.Open()) for (var i = 0; i < values.Count; i++) if (i == 0) g.BeginFigure(P(i), false, false); else g.LineTo(P(i), true, true);
        line.Freeze();
        if (pen.Filled)
        {
            var fill = new StreamGeometry();
            using (var g = fill.Open()) { g.BeginFigure(new Point(0, h), true, true); for (var i = 0; i < values.Count; i++) g.LineTo(P(i), false, false); g.LineTo(new Point(w, h), false, false); }
            dc.DrawGeometry(Skin.B(pen.Color, 0.22), null, fill);
        }
        var p = new Pen(Skin.B(pen.Color), pen.Width) { LineJoin = pen.Rounded ? PenLineJoin.Round : PenLineJoin.Miter }; p.Freeze();
        dc.DrawGeometry(null, p, line);
        if (pen.Dot) dc.DrawEllipse(Look.Text, null, P(values.Count - 1), 2.75, 2.75);
    }
}
