using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using static Triage.App.Glass;

namespace Triage.App;

/// The four strengths of the one green, and the dark glass itself.
public enum Lit { Glass, Quarter, Half, Normal, Bold }
/// Some words at one strength.
public readonly record struct Word(string Text, Lit At);

/// The character screen: everything in Phosphor stands on a grid of cells, 10 by 22, and what the font hasn't got (arrows, box lines,
/// bars) is drawn on its dots.
public static class Glass
{
    public static double CW = 10, CH = 22;
    public static double Em => CW * 2.5;
    public static Word Half(string s) => new(s, Lit.Half);
    public static Word Plain(string s) => new(s, Lit.Normal);
    public static Word Bold(string s) => new(s, Lit.Bold);
    /// The skin that's on.
    static PhosphorSkin? last;
    /// This look. A panel still on screen for a moment after someone picks another theme keeps the one it was drawn with.
    public static PhosphorSkin Me => last = Triage.App.Skin.Current as PhosphorSkin ?? last ?? new PhosphorSkin();
    public static SolidColorBrush Ink(Lit l) => Skin.B(Me.Of(l));
    /// Cut to a number of cells.
    public static string Fit(string s, int n) => n <= 0 ? "" : s.Length <= n ? s : n == 1 ? "…" : s[..(n - 1)].TrimEnd() + "…";
    public static int Len(params Word[] w) => w.Sum(x => x.Text.Length);

    /// One line of words. `times`: 1, 2 for a headline, 3 for the heart rate.
    public static TextBlock Line(int times, params Word[] words)
    {
        var t = new TextBlock { FontFamily = Me.Font, FontSize = Em * times, LineHeight = CH * times, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, Height = CH * times, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, IsHitTestVisible = false };
        foreach (var w in words) t.Inlines.Add(new Run(w.Text) { Foreground = Ink(w.At), Tag = w.At });
        return t;
    }

    /// Turns everything in something dark, for reverse video, and back.
    public static void Light(object? o, bool on, bool off = false)
    {
        switch (o)
        {
            case Bracket b: b.Within = on; break;
            case Press: break;
            case Etch m: m.Lit = on; break;
            case TextBlock t:
                if (t.Inlines.OfType<Run>().Any(r => r.Tag is Lit)) { foreach (var r in t.Inlines.OfType<Run>()) if (r.Tag is Lit l) r.Foreground = Ink(on ? Lit.Glass : off ? Lit.Half : l); }
                else if (on) { if (t.Tag is not Brush) { t.Tag = t.Foreground; t.Foreground = Ink(Lit.Glass); } }
                else if (t.Tag is Brush was) { t.Foreground = was; t.Tag = null; }
                break;
            case KitIcon k:
                if (on) { if (k.Tag is not Brush) { k.Tag = k.Foreground; k.Foreground = Ink(Lit.Glass); } } else if (k.Tag is Brush w2) { k.Foreground = w2; k.Tag = null; }
                break;
            case Panel p: foreach (var c in p.Children) Light(c, on, off); break;
            case Decorator d: Light(d.Child, on, off); break;
            case ContentControl c2: Light(c2.Content, on, off); break;
        }
    }
    /// Lights a pressed thing's insides whenever its own state fills it.
    public static T Lamp<T>(this T p) where T : Press { p.Changed += s => Light(p.Content, s.Hover || s.Down || s.Focus, s.Off); return p; }

    // MARK: Pictures on the font's dots (5 across and 11 down a cell, two units each)

    static readonly Dictionary<string, string[]> signs = new()
    {
        ["right"] = new[] { ".....", ".....", ".#...", ".##..", ".###.", ".####", ".###.", ".##..", ".#...", ".....", "....." },
        ["left"] = new[] { ".....", ".....", "...#.", "..##.", ".###.", "####.", ".###.", "..##.", "...#.", ".....", "....." },
        ["down"] = new[] { ".....", ".....", ".....", ".....", "#####", "#####", ".###.", ".###.", "..#..", ".....", "....." },
        ["up"] = new[] { ".....", ".....", ".....", "..#..", ".###.", ".###.", "#####", "#####", ".....", ".....", "....." },
        ["arrowleft"] = new[] { ".....", ".....", ".....", "..#..", ".#...", "#####", ".#...", "..#..", ".....", ".....", "....." },
        ["arrowright"] = new[] { ".....", ".....", ".....", "..#..", "...#.", "#####", "...#.", "..#..", ".....", ".....", "....." },
        ["arrowup"] = new[] { ".....", "..#..", ".###.", "#.#.#", "..#..", "..#..", "..#..", "..#..", "..#..", ".....", "....." },
        ["arrowdown"] = new[] { ".....", "..#..", "..#..", "..#..", "..#..", "..#..", "#.#.#", ".###.", "..#..", ".....", "....." },
        ["dot"] = new[] { ".....", ".....", ".....", ".....", ".###.", ".###.", ".###.", ".....", ".....", ".....", "....." },
    };
    public static void Sign(DrawingContext dc, string name, double x, double y, Color c)
    {
        double px = CW / 5, py = CH / 11; var b = Skin.B(c); var rows = signs[name];
        for (var r = 0; r < rows.Length; r++)
            for (var i = 0; i < 5; i++)
            {
                if (rows[r][i] != '#') continue; var n = i; while (n < 5 && rows[r][n] == '#') n++;
                dc.DrawRectangle(b, null, new Rect(x + i * px, y + r * py, (n - i) * px, py)); i = n;
            }
    }
    public static Etch Sign(string name, Lit l) => new((dc, m) => Sign(dc, name, 0, 0, Me.Of(m.Lit ? Lit.Glass : l))) { Width = CW, Height = CH, IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center };

    /// Letters where there's no room for a control (inside something painted). `y`: the top of the cell.
    public static void Say(DrawingContext dc, string s, double x, double y, Color c)
    {
        var t = new FormattedText(s, System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight, face ??= new Typeface(Kit.Font("VT323"), FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), Em, Skin.B(c), null, TextFormattingMode.Display, 1);
        dc.DrawText(t, new Point(x, y + CH * 17 / 22 - t.Baseline));
    }
    static Typeface? face;

    static ImageBrush? dots; static Color dotColor;
    /// The empty part of a bar: a checkerboard two units a square.
    public static Brush Dots(Color c)
    {
        if (dots != null && dotColor == c) return dots;
        var px = new byte[16]; foreach (var i in new[] { 1, 2 }) { px[i * 4] = c.B; px[i * 4 + 1] = c.G; px[i * 4 + 2] = c.R; px[i * 4 + 3] = 255; }
        var b = BitmapSource.Create(2, 2, 96, 96, PixelFormats.Bgra32, null, px, 8); b.Freeze();
        dots = new ImageBrush(b) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 4, 4), ViewportUnits = BrushMappingMode.Absolute, Stretch = Stretch.Fill }; RenderOptions.SetBitmapScalingMode(dots, BitmapScalingMode.NearestNeighbor); dots.Freeze(); dotColor = c;
        return dots;
    }
    /// A bar 14 tall in its row, filled in steps of five.
    public static void Bar(DrawingContext dc, double x, double y, double w, double f, Color on, Color off, double h = 14)
    {
        var fill = Math.Clamp(Math.Round(w * f / 5) * 5, 0, w); if (f > 0 && fill < 5) fill = 5;
        dc.PushTransform(new TranslateTransform(x + fill, y)); if (w > fill) dc.DrawRectangle(Dots(off), null, new Rect(0, 0, w - fill, h)); dc.Pop();
        if (fill > 0) dc.DrawRectangle(Skin.B(on), null, new Rect(x, y, fill, h));
    }
    /// Box lines, two units wide, the top one open where the title stands (so nothing has to cover it).
    public static void Lines(DrawingContext dc, Rect r, Color c, IEnumerable<(double x, double w)>? gaps = null)
    {
        var b = Skin.B(c); var from = r.X;
        foreach (var (x, w) in (gaps ?? Array.Empty<(double, double)>()).OrderBy(g => g.Item1)) { if (x > from) dc.DrawRectangle(b, null, new Rect(from, r.Y, x - from, 2)); from = Math.Max(from, x + w); }
        if (r.Right > from) dc.DrawRectangle(b, null, new Rect(from, r.Y, r.Right - from, 2));
        dc.DrawRectangle(b, null, new Rect(r.X, r.Bottom - 2, r.Width, 2)); dc.DrawRectangle(b, null, new Rect(r.X, r.Y, 2, r.Height)); dc.DrawRectangle(b, null, new Rect(r.Right - 2, r.Y, 2, r.Height));
    }
}

/// Something drawn, that can also be drawn dark on a lit row.
public sealed class Etch : FrameworkElement
{
    readonly Action<DrawingContext, Etch> draw; bool lit;
    public bool Lit { get => lit; set { if (lit != value) { lit = value; InvalidateVisual(); } } }
    public Etch(Action<DrawingContext, Etch> draw) { this.draw = draw; IsHitTestVisible = false; SnapsToDevicePixels = true; RenderOptions.SetEdgeMode(this, EdgeMode.Aliased); }
    protected override void OnRender(DrawingContext dc) => draw(dc, this);
}

/// "[Q Quit]": the key in bold, the words, and half-bright brackets (which the skin paints).
public sealed class Bracket : Press
{
    public string Key { get; private set; } public readonly string Words; TextBlock line = null!; bool within;
    /// It stands on a lit row, so it's dark until it's pointed at.
    public bool Within { get => within; set { within = value; Partial = value; } }
    public bool Quiet;
    public Bracket(string key, string words, Action? act, string? name = null) : base(Part.Other, null, act, name ?? words)
    {
        Key = key; Words = words; Changed += Paint; Fill();
    }
    void Fill()
    {
        line = Key.Length == 0 ? Line(1, Quiet ? Half(Words) : Plain(Words)) : Words.Length == 0 ? Line(1, Bold(Key)) : Line(1, Bold(Key), Plain(" " + Words));
        Content = line; Padding = new Thickness(CW, 0, CW, 0); Height = CH; Width = (2 + Key.Length + (Key.Length > 0 && Words.Length > 0 ? 1 : 0) + Words.Length) * CW; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Left;
        Paint(State);
    }
    /// In a list, where the letter belongs to the lit row alone.
    public void NoKey(bool quiet = false) { Key = ""; Quiet = quiet; Fill(); }
    void Paint(State s) => Light(line, !s.Off && (s.Hover || s.Down || s.Focus || s.On || within), s.Off);
}

/// A row that lights when it's pointed at or moved to.
public sealed class LitRow : Press
{
    public Rows? In; public Action? Space;
    /// `box`: it's a whole box, whose line and title light instead of all of it.
    public LitRow(FrameworkElement inside, string name, Action act, Frame? box = null) : base(box == null ? Part.Row : Part.Tile, inside, act, name)
    {
        Padding = new Thickness(0); HorizontalContentAlignment = HorizontalAlignment.Left; VerticalContentAlignment = VerticalAlignment.Top; Cursor = Cursors.Arrow;
        MouseEnter += (_, _) => In?.To(this); GotKeyboardFocus += (_, _) => In?.To(this);
        if (box == null) Changed += s => Light(Content, s.On || s.Down);
        else Changed += s => { var on = s.On || s.Down; box.At = on ? Lit.Normal : Lit.Half; if (box.Title is not { } t) return; t.Background = on ? Ink(Lit.Normal) : null; Light(t, on); };
    }
}

/// The rows of a list, one of them lit. It remembers which between readings.
public sealed class Rows
{
    readonly List<LitRow> all = new(); readonly Func<int> get; readonly Action<int> set;
    public Rows(Func<int> get, Action<int> set) { this.get = get; this.set = set; }
    public int Count => all.Count;
    public LitRow? Now => all.Count == 0 ? null : all[Math.Clamp(get(), 0, all.Count - 1)];
    public int Index => Math.Clamp(get(), 0, Math.Max(0, all.Count - 1));
    public void Add(LitRow r) { r.In = this; all.Add(r); r.On = all.Count - 1 == get(); }
    public void To(LitRow r) { var i = all.IndexOf(r); if (i < 0) return; set(i); foreach (var x in all) if (x.On != (x == r)) x.On = x == r; }
    public bool Move(int by) { if (all.Count == 0) return false; var i = Index + by; if (i < 0 || i >= all.Count) return false; To(all[i]); return true; }
}

/// A place on the grid: lines and words by column and row.
public sealed class Sheet : Canvas
{
    public readonly int Cols, Rows;
    public Sheet(int cols, int rows) { Cols = cols; Rows = rows; Width = cols * CW; Height = rows * CH; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Top; SnapsToDevicePixels = true; }

    public T Put<T>(T e, double x, double y, double w = double.NaN, double h = double.NaN) where T : FrameworkElement { SetLeft(e, x); SetTop(e, y); if (!double.IsNaN(w)) e.Width = w; if (!double.IsNaN(h)) e.Height = h; Children.Add(e); return e; }
    public T At<T>(T e, double c, double r) where T : FrameworkElement => Put(e, c * CW, r * CH);
    public TextBlock T(double c, double r, params Word[] w) => At(Line(1, w), c, r);
    public TextBlock T(double c, double r, string s) => T(c, r, Plain(s));
    /// Ends at a column.
    public TextBlock TR(double c, double r, params Word[] w) => At(Line(1, w), c - Len(w), r);
    public TextBlock Big(double c, double r, string s, int times = 2) => At(Line(times, Bold(s)), c, r);
    public void Mark(double x, double y, double w, double h, Action<DrawingContext, Etch> draw) => Put(new Etch(draw), x, y, w, h);
    public void Sign(double c, double r, string name, Lit l, double dx = 0) => Put(Glass.Sign(name, l), c * CW + dx, r * CH);
    public void HLine(double c, double r, double w, Lit l) => Mark(c * CW, r * CH + CH / 2 - 1, w * CW, 2, (dc, m) => dc.DrawRectangle(Ink(m.Lit ? Lit.Glass : l), null, new Rect(0, 0, m.Width, 2)));
    public void Bar(double c, double r, double w, double f, Lit l = Lit.Normal, double? mark = null) => Mark(c * CW, r * CH, w * CW, CH, (dc, m) =>
    {
        var y = Math.Round((CH - 14) / 2); Glass.Bar(dc, 0, y, m.Width, f, Me.Of(m.Lit ? Lit.Glass : l), Me.Of(m.Lit ? Lit.Half : Lit.Quarter));
        if (mark is double k) { var x = Math.Round(Math.Clamp(k, 0, 1) * m.Width / 2) * 2; dc.DrawRectangle(Ink(Lit.Glass), null, new Rect(x - 2, y, 6, 14)); dc.DrawRectangle(Ink(m.Lit ? Lit.Glass : Lit.Bold), null, new Rect(x, y - 2, 2, 18)); }
    });
    /// Columns, each a cell (or more) wide, in steps of two.
    public void Chart(double c, double r, double h, IReadOnlyList<double> v, double lo, double hi, Func<int, bool>? bold = null, int cells = 1, double gap = 2) => Mark(c * CW, r * CH, v.Count * cells * CW, h * CH, (dc, m) =>
    {
        for (var i = 0; i < v.Count; i++)
        {
            var p = Math.Max(2, Math.Round(m.Height * Math.Clamp((v[i] - lo) / (hi - lo), 0, 1) / 2) * 2);
            dc.DrawRectangle(Ink(m.Lit ? Lit.Glass : bold?.Invoke(i) == true ? Lit.Bold : Lit.Normal), null, new Rect(i * cells * CW + gap / 2, m.Height - p, cells * CW - gap, p));
        }
    });

    /// A box: its lines run through the middle of its first and last rows, and stand clear of its neighbors.
    public Frame Box(int c, int r, int w, int h, Word[]? title = null, Word[]? right = null, Lit l = Lit.Half, bool twice = false)
    {
        double x = c * CW + (c == 0 ? 0 : 4), x2 = (c + w) * CW - (c + w >= Cols ? 0 : 4);
        var f = new Frame(this, x, r * CH + CH / 2 - 1, x2 - x, (h - 1) * CH + 2, l, twice);
        Put(f.Lines, f.X, f.Y, f.W, f.H);
        if (title != null) { f.Title = Cut(c + 2, r, title); f.Gaps.Add(((c + 2) * CW - x, (Len(title) + 2) * CW)); }
        if (right != null) { Cut(c + w - 4 - Len(right), r, right); f.Gaps.Add(((c + w - 4 - Len(right)) * CW - x, (Len(right) + 2) * CW)); }
        return f;
    }
    TextBlock Cut(double c, double r, Word[] w) { return At(Line(1, w.Prepend(Plain(" ")).Append(Plain(" ")).ToArray()), c, r); }
    /// A rule across a box, for under its heads.
    public void Rule(Frame f, double r, Lit l = Lit.Quarter) => Put(new Etch((dc, m) => dc.DrawRectangle(Ink(l), null, new Rect(0, 0, m.Width, 2))), f.X + 2, r * CH + CH / 2 - 1, f.W - 4, 2);

    /// A row (or two) in a box. `fill` draws on the same columns as this sheet, from its row 0.
    public LitRow Row(Frame f, double r, int n, Rows? rows, string name, Action act, Action<Sheet> fill, Action? space = null)
    {
        var s = new Sheet(Cols, n) { Margin = new Thickness(-(f.X + 4), 0, 0, 0) }; fill(s);
        var row = new LitRow(s, name, act) { Space = space, ClipToBounds = true }; rows?.Add(row);
        return Put(row, f.X + 4, r * CH, f.W - 8, n * CH);
    }
    /// A whole box you can open. Lit: its line, and its name.
    public LitRow Open(int c, int r, int w, int h, Word[] title, Word[]? right, Rows? rows, string name, Action act, Action<Sheet> fill)
    {
        var inner = new Sheet(Cols, h) { Margin = new Thickness(-c * CW, 0, 0, 0) }; var f = inner.Box(c, 0, w, h, title, right); fill(inner);
        var b = new LitRow(inner, name, act, f) { Width = w * CW, Height = h * CH }; rows?.Add(b);
        return Put(b, c * CW, r * CH);
    }
}

/// A box's place, for what goes in it.
public sealed class Frame
{
    public readonly double X, Y, W, H; public TextBlock? Title; public readonly Etch Lines; public readonly List<(double x, double w)> Gaps = new(); Lit at; readonly bool twice;
    public Lit At { get => at; set { at = value; Lines.InvalidateVisual(); } }
    public Frame(Sheet s, double x, double y, double w, double h, Lit l, bool twice)
    {
        X = x; Y = y; W = w; H = h; at = l; this.twice = twice;
        Lines = new Etch((dc, m) => { Glass.Lines(dc, new Rect(0, 0, m.ActualWidth, m.ActualHeight), Me.Of(at), Gaps); if (this.twice) Glass.Lines(dc, new Rect(4, 4, m.ActualWidth - 8, m.ActualHeight - 8), Me.Of(at), Gaps); });
    }
}

/// A box around ordinary contents, as tall as they are or as the room there is, in whole rows.
public sealed class BoxPanel : Panel
{
    readonly Lit at; readonly bool twice; readonly Thickness pad; readonly UIElement inside; readonly TextBlock? title, right;
    public BoxPanel(UIElement inside, Word[]? title = null, Word[]? right = null, Lit at = Lit.Half, bool twice = false, Thickness? pad = null)
    {
        this.at = at; this.twice = twice; this.inside = inside; this.pad = pad ?? new Thickness(2 * CW, CH, 2 * CW, CH); SnapsToDevicePixels = true;
        Children.Add(inside);
        TextBlock Cut(Word[] w) { var t = Line(1, w.Prepend(Plain(" ")).Append(Plain(" ")).ToArray()); Children.Add(t); return t; }
        if (title is { Length: > 0 }) this.title = Cut(title); if (right is { Length: > 0 }) this.right = Cut(right);
    }
    /// As wide as what's in it, not as the room there is.
    public bool Hug;
    static double Up(double v) => Math.Ceiling((v - 0.5) / CH) * CH;
    protected override Size MeasureOverride(Size a)
    {
        inside.Measure(new Size(Math.Max(0, a.Width - pad.Left - pad.Right), Math.Max(0, a.Height - pad.Top - pad.Bottom))); title?.Measure(a); right?.Measure(a);
        var h = Up(inside.DesiredSize.Height) + pad.Top + pad.Bottom;
        return new Size(Hug || double.IsInfinity(a.Width) ? inside.DesiredSize.Width + pad.Left + pad.Right : a.Width, double.IsInfinity(a.Height) ? h : Math.Min(h, a.Height));
    }
    protected override Size ArrangeOverride(Size f)
    {
        inside.Arrange(new Rect(pad.Left, pad.Top, Math.Max(0, f.Width - pad.Left - pad.Right), Math.Max(0, f.Height - pad.Top - pad.Bottom)));
        title?.Arrange(new Rect(2 * CW, 0, Math.Min(title.DesiredSize.Width, Math.Max(0, f.Width - 4 * CW)), CH));
        right?.Arrange(new Rect(Math.Max(0, f.Width - 2 * CW - right.DesiredSize.Width), 0, right.DesiredSize.Width, CH));
        return f;
    }
    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);
        var y = CH / 2 - 1; var r = new Rect(0, y, ActualWidth, Math.Max(4, Math.Floor(ActualHeight / CH) * CH - CH + 2));
        var gaps = new List<(double, double)>(); if (title != null) gaps.Add((2 * CW, Math.Min(title.DesiredSize.Width, Math.Max(0, ActualWidth - 4 * CW)))); if (right != null) gaps.Add((Math.Max(0, ActualWidth - 2 * CW - right.DesiredSize.Width), right.DesiredSize.Width));
        Glass.Lines(dc, r, Me.Of(at), gaps); if (twice) Glass.Lines(dc, new Rect(4, y + 4, r.Width - 8, r.Height - 8), Me.Of(at), gaps);
    }
}

/// A page drawn on the grid, drawn again when the window has room for more cells, and with every reading.
public sealed class Screen : Decorator
{
    readonly Func<int, int, Sheet> build; readonly bool live; int cols, rows;
    public Screen(Func<int, int, Sheet> build, bool live = true)
    {
        this.build = build; this.live = live;
        Loaded += (_, _) => { if (live) Monitor.Shared.Ticked += Tick; }; Unloaded += (_, _) => { if (live) Monitor.Shared.Ticked -= Tick; };
    }
    void Tick() => Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Background, () => { if (IsLoaded && !IsMouseCaptureWithin && Child != null) Again(); });
    /// The same page with fresh numbers. A field being typed in keeps the keyboard.
    public void Again()
    {
        if (cols == 0) return; var typing = Keyboard.FocusedElement as TextBox; if (typing != null && !typing.IsDescendantOf(this)) typing = null;
        Child = Make(); if (typing == null) return; UpdateLayout(); typing.Focus();
    }
    UIElement Make()
    {
        try { return build(cols, rows); }
        catch (Exception e)
        {
            if (TriageApplication.Current?.ShotsDir is string dir) try { System.IO.File.AppendAllText(System.IO.Path.Combine(dir, "errors.txt"), $"on a phosphor page: {e}\n"); } catch { }
            return Ui.Trouble("Couldn't show this.", e.Message);
        }
    }
    protected override Size MeasureOverride(Size a)
    {
        int c = double.IsInfinity(a.Width) ? 116 : (int)((a.Width + 0.5) / CW), r = double.IsInfinity(a.Height) ? 20 : (int)((a.Height + 0.5) / CH);
        if (c != cols || r != rows || Child == null) { cols = Math.Max(20, c); rows = Math.Max(4, r); Child = Make(); }
        base.MeasureOverride(a); return new Size(double.IsInfinity(a.Width) ? cols * CW : a.Width, double.IsInfinity(a.Height) ? rows * CH : a.Height);
    }
}
