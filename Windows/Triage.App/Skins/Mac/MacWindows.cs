using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// A window inside the window: striped title bar, close box, zoom box, and a scroll bar down its side.
public sealed class MacWin : Grid
{
    /// The window in front has stripes, boxes, and a working scroll bar. The ones behind it have none, and are still black.
    public static readonly DependencyProperty FrontProperty = DependencyProperty.RegisterAttached("Front", typeof(bool), typeof(MacWin), new FrameworkPropertyMetadata(true, FrameworkPropertyMetadataOptions.Inherits | FrameworkPropertyMetadataOptions.AffectsRender));
    public static bool GetFront(DependencyObject o) => (bool)o.GetValue(FrontProperty);
    public static void SetFront(DependencyObject o, bool v) => o.SetValue(FrontProperty, v);

    string title = ""; readonly TextBlock words = Ui.T("", 13, FontWeights.Bold); readonly bool palette; readonly Press close, zoom; readonly Border bar = new() { Background = Brushes.Transparent };
    readonly Border body = new(), foot = new(), strip = new(); readonly TranslateTransform moved = new();
    public Action? Close, Zoom;
    /// How far each window was dragged from its post, by name, until Clean Up Windows.
    static readonly Dictionary<string, Vector> moves = new();
    string key;

    /// `scroll`: the body scrolls in the window's own bar. `palette`: a small window that's always in front.
    public MacWin(string title, UIElement? content, bool scroll = false, bool palette = false, string? key = null)
    {
        this.palette = palette; this.key = key ?? title; SnapsToDevicePixels = true; UseLayoutRounding = true; Margin = new Thickness(0);
        var inner = new Grid { Margin = new Thickness(1) };
        foreach (var h in new[] { new GridLength(19), new GridLength(1, GridUnitType.Star), GridLength.Auto, GridLength.Auto }) inner.RowDefinitions.Add(new RowDefinition { Height = h });
        close = Box(false, () => Close?.Invoke(), "Put this window away"); zoom = Box(true, () => Zoom?.Invoke(), "Make this window as wide as it goes, or put it back");
        close.HorizontalAlignment = HorizontalAlignment.Left; zoom.HorizontalAlignment = HorizontalAlignment.Right;
        words.HorizontalAlignment = HorizontalAlignment.Center; words.IsHitTestVisible = false; words.Margin = new Thickness(26, 1, 26, 0); words.Background = Brushes.White; words.Padding = new Thickness(8, 0, 8, 0); words.VerticalAlignment = VerticalAlignment.Top;
        inner.Children.Add(bar); inner.Children.Add(words); inner.Children.Add(close); inner.Children.Add(zoom);
        body.Child = scroll && content != null ? new MacScroll { Content = content, SizeBox = true } : content; SetRow(body, 1); inner.Children.Add(body);
        SetRow(foot, 2); inner.Children.Add(foot); SetRow(strip, 3); inner.Children.Add(strip);
        Children.Add(inner); Title = title; RenderTransform = moved;
        if (moves.TryGetValue(this.key, out var m)) { moved.X = m.X; moved.Y = m.Y; }
        PreviewMouseDown += (_, _) => (Parent as Posts)?.Raise(this);
        bar.MouseLeftButtonDown += Grab; bar.MouseMove += Drag; bar.MouseLeftButtonUp += (_, _) => Drop(); bar.LostMouseCapture += (_, _) => Drop();
        Loaded += (_, _) => Look_(); AutomationProperties.SetHeadingLevel(words, AutomationHeadingLevel.Level1);
    }
    static Press Box(bool zoom, Action act, string name) => new(Part.Caption, null, act, name) { On = zoom, Width = 13, Height = 18, Focusable = false, Cursor = Cursors.Arrow, Margin = new Thickness(8, 0, 8, 1), Visibility = Visibility.Collapsed };

    public string Title { get => title; set { title = value; words.Text = value; AutomationProperties.SetName(this, value); } }
    public bool Front { get => GetFront(this); set { if (GetFront(this) == value) return; SetFront(this, value); Look_(); InvalidateVisual(); } }
    bool Lit => palette || Front;
    void Look_() { close.Visibility = Close != null && Lit ? Visibility.Visible : Visibility.Collapsed; zoom.Visibility = Zoom != null && Front ? Visibility.Visible : Visibility.Collapsed; }
    public UIElement? Body { get => body.Child; set => body.Child = value; }
    /// What stays at the bottom while the body scrolls: a count and the action.
    public UIElement? Foot { get => foot.Child; set => foot.Child = value; }
    /// The Undo strip.
    public UIElement? Strip { get => strip.Child; set => strip.Child = value; }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight; if (w < 10 || h < 24) return;
        Ink.Frame(dc, new Rect(0, 0, w, h), Brushes.White); Ink.Shadow(dc, new Rect(0, 0, w, h));
        if (palette) Ink.Box(dc, 1, 1, w - 2, 18, Ink.Light);
        else if (Front) for (var i = 0; i < 6; i++) Ink.Box(dc, 2, 4 + i * 2, w - 4, 1, Brushes.Black);
        Ink.Box(dc, 0, 19, w, 1, Brushes.Black);
    }

    // MARK: Dragging: a dotted outline moves, and the window follows when it's let go

    Point? from; Vector by;
    void Grab(object s, MouseButtonEventArgs e)
    {
        if (Parent is not Posts p) return;
        if (e.ClickCount == 2) { Zoom?.Invoke(); return; }
        from = e.GetPosition(p); by = default; bar.CaptureMouse(); e.Handled = true;
    }
    void Drag(object s, MouseEventArgs e)
    {
        if (from is not { } f || Parent is not Posts p) return;
        var at = p.Place(this); var d = e.GetPosition(p) - f;
        // the title bar always stays where it can be reached
        by = new Vector(Math.Round(Math.Clamp(d.X, 40 - at.Right - moved.X, p.ActualWidth - 40 - at.X - moved.X)), Math.Round(Math.Clamp(d.Y, -at.Y - moved.Y, Math.Max(0, p.ActualHeight - 22 - at.Y - moved.Y))));
        p.Ghost(Math.Abs(by.X) + Math.Abs(by.Y) < 3 ? null : new Rect(at.X + moved.X + by.X, at.Y + moved.Y + by.Y, at.Width, at.Height));
    }
    void Drop()
    {
        if (from == null) return; from = null; (Parent as Posts)?.Ghost(null); bar.ReleaseMouseCapture();
        if (Math.Abs(by.X) + Math.Abs(by.Y) < 3) return;
        moved.X += by.X; moved.Y += by.Y; moves[key] = new Vector(moved.X, moved.Y);
    }
    public static bool AnyMoved => moves.Count > 0;
    public static void CleanUp(DependencyObject root) { moves.Clear(); foreach (var w in All(root)) w.moved.X = w.moved.Y = 0; }
    public static IEnumerable<MacWin> All(DependencyObject root)
    {
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(root); i++) { var c = VisualTreeHelper.GetChild(root, i); if (c is MacWin w) yield return w; else foreach (var x in All(c)) yield return x; }
    }
}

/// A scroll area whose bar is always there, as wide as the window's edge. SizeBox: room at the bottom for the window's size box.
public sealed class MacScroll : ScrollViewer
{
    public bool SizeBox;
    public MacScroll() { VerticalScrollBarVisibility = ScrollBarVisibility.Visible; HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled; Focusable = false; WholeRows.On(this); }
    public override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        if (!SizeBox || GetTemplateChild("PART_VerticalScrollBar") is not FrameworkElement bar || bar.Parent is not Grid g) return;
        bar.Margin = new Thickness(0, 0, 0, 15);
        if (g.Children.OfType<SizeBox>().Any()) return;
        var b = new SizeBox { Width = 15, Height = 15, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom }; Grid.SetColumn(b, Grid.GetColumn(bar)); Grid.SetRow(b, Grid.GetRow(bar)); g.Children.Add(b);
    }
}

/// The corner that makes the whole of Triage bigger or smaller.
public sealed class SizeBox : FrameworkElement
{
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ReleaseCapture();
    public SizeBox()
    {
        SnapsToDevicePixels = true; Cursor = Cursors.SizeNWSE; ToolTip = "Make Triage bigger or smaller";
        MouseLeftButtonDown += (_, e) => { if (Window.GetWindow(this) is not { WindowState: WindowState.Normal } w) return; e.Handled = true; ReleaseCapture(); SendMessage(new System.Windows.Interop.WindowInteropHelper(w).Handle, 0x00A1, (IntPtr)17, IntPtr.Zero); };
    }
    protected override void OnRender(DrawingContext dc)
    {
        Ink.Box(dc, 0, 0, 15, 15, Brushes.White); Ink.Box(dc, 0, 0, 1, 15, Brushes.Black); Ink.Box(dc, 0, 0, 15, 1, Brushes.Black);
        if (MacWin.GetFront(this)) Ink.Art(dc, "size", 3, 3);
    }
    protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e) { base.OnPropertyChanged(e); if (e.Property == MacWin.FrontProperty) InvalidateVisual(); }
}

/// Where a page's windows stand: folders at the left, the main window, and what explains it at the right, ten dots apart. In a small
/// window only the main one shows; the others come to the front when they're asked for.
public sealed class Posts : Panel
{
    readonly MacWin main; readonly MacWin? left; readonly MacWin[] right; readonly Border ghost = new() { IsHitTestVisible = false, Visibility = Visibility.Collapsed };
    /// How wide the main window likes to be, and at most; and the least the one beside it needs.
    public double Main = 780, Max = 980, Side = 300, Least = 540;
    /// The first window at the right is this tall when it isn't alone; NaN: they share.
    public double First = double.NaN;
    static readonly HashSet<string> wide = new();
    MacWin front; readonly string name; bool raised; Rect at;
    public MacWin MainWindow => main;

    public Posts(string name, MacWin main, MacWin? left = null, params MacWin[] right)
    {
        this.name = name; this.main = main; this.left = left; this.right = right; front = main; ClipToBounds = false;
        if (left != null) Children.Add(left); foreach (var r in Enumerable.Reverse(right)) Children.Add(r); Children.Add(main); ghost.Child = new Outline(); Children.Add(ghost); SetZIndex(ghost, 50);
        main.Close ??= () => (TriageApplication.Current?.Main?.View as MacShell)?.PutAway();
        if (right.Length > 0) main.Zoom ??= () => { if (!wide.Remove(name)) wide.Add(name); raised = false; InvalidateMeasure(); };
        foreach (var r in right) { r.Front = false; r.Close ??= () => { if (Together) { wide.Add(name); } raised = false; Raise(main); InvalidateMeasure(); }; }
    }
    sealed class Outline : FrameworkElement { protected override void OnRender(DrawingContext dc) => Ink.DottedFrame(dc, new Rect(RenderSize)); }

    /// The windows at the right are beside the main one, not behind it.
    public bool Together { get; private set; }
    public event Action? Fitted;
    /// Bring a window forward. In a small window that's how the ones at the right are seen at all.
    public void Raise(MacWin w)
    {
        if (w == left || w == front && !raised) return;
        front = w; foreach (var x in right.Append(main)) { x.Front = x == w; SetZIndex(x, x == w ? 10 : 0); }
    }
    /// Get Info: show what's at the right, wherever it is now.
    public void Show(MacWin w) { if (Together) return; if (wide.Remove(name)) { InvalidateMeasure(); UpdateLayout(); if (Together) return; } raised = true; Raise(w); InvalidateMeasure(); }
    public void Dim(bool on) { foreach (var x in right.Append(main)) x.Front = !on && x == front; }

    readonly Dictionary<MacWin, Rect> places = new();
    public Rect Place(MacWin w) => places.GetValueOrDefault(w);
    void Plan(Size s)
    {
        places.Clear(); double w = Math.Max(200, Math.Floor(s.Width)), h = Math.Max(120, Math.Floor(s.Height)), x = 0;
        if (left != null && w - 186 >= Least) { places[left] = new Rect(0, 0, 176, h); x = 186; }
        var rest = w - x; var was = Together; Together = right.Length > 0 && !wide.Contains(name) && rest >= Least + 10 + Side;
        if (Together)
        {
            var side = Math.Clamp(rest - 10 - Main, Side, 480); var m = Math.Min(Max, rest - 10 - side); places[main] = new Rect(x, 0, m, h);
            double rx = x + m + 10, y = 0; for (var i = 0; i < right.Length; i++) { var last = i == right.Length - 1; var tall = last ? h - y : Math.Min(double.IsNaN(First) ? Math.Floor((h - 11 * (right.Length - 1)) / right.Length) : First, h - 11 - 60); places[right[i]] = new Rect(rx, y, side, tall); y += tall + 11; }
        }
        else
        {
            places[main] = new Rect(x, 0, wide.Contains(name) ? rest : Math.Min(Max, rest), h);
            if (raised) { var side = Math.Min(Math.Max(Side, 340), rest - 40); foreach (var r in right.Where(r => r == front)) places[r] = new Rect(x + rest - side - 14, 26, side, h - 52); }
        }
        if (was != Together) Dispatcher.BeginInvoke(() => Fitted?.Invoke());
    }
    protected override Size MeasureOverride(Size a)
    {
        var s = new Size(double.IsInfinity(a.Width) ? 1090 : a.Width, double.IsInfinity(a.Height) ? 690 : a.Height); Plan(s);
        foreach (UIElement c in Children) c.Measure(c is MacWin w && places.TryGetValue(w, out var r) ? r.Size : c == ghost ? at.Size : new Size(0, 0));
        return s;
    }
    protected override Size ArrangeOverride(Size f)
    {
        foreach (UIElement c in Children)
        {
            if (c == ghost) { c.Arrange(at); continue; }
            var on = places.TryGetValue((MacWin)c, out var r); c.Visibility = on ? Visibility.Visible : Visibility.Hidden; c.Arrange(on ? r : new Rect(0, 0, 0, 0));
        }
        return f;
    }
    public void Ghost(Rect? r) { ghost.Visibility = r == null ? Visibility.Collapsed : Visibility.Visible; if (r is { } x) at = x; InvalidateMeasure(); }
}

/// One under another, as many as there's room for; the rest wait.
public sealed class AsFit : Panel
{
    protected override Size MeasureOverride(Size a)
    {
        double y = 0, w = 0; foreach (UIElement c in Children) { c.Measure(new Size(a.Width, double.PositiveInfinity)); y += c.DesiredSize.Height; w = Math.Max(w, c.DesiredSize.Width); }
        return new Size(double.IsInfinity(a.Width) ? w : a.Width, Math.Min(y, a.Height));
    }
    protected override Size ArrangeOverride(Size f)
    {
        double y = 0; var full = false;
        foreach (UIElement c in Children) { var h = c.DesiredSize.Height; full |= y + h > f.Height + 0.5; c.Opacity = full ? 0 : 1; c.IsEnabled = !full; c.Arrange(new Rect(0, full ? 0 : y, f.Width, h)); if (!full) y += h; }
        return f;
    }
}
