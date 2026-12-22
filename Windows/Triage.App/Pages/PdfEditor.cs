using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using PdfSharp.Drawing;
using PdfSharp.Pdf.IO;
using SharpDoc = PdfSharp.Pdf.PdfDocument;
using WinPdf = Windows.Data.Pdf;

namespace Triage.App;

/// Something drawn on a page. Positions are fractions of the page (0–1), so they survive any zoom.
public abstract class Mark { public int Page; public Rect R; }
public sealed class TextMark : Mark { public string Text = ""; public string Font = "Arial"; public double Size = 12; public Color Color = Colors.Black; public bool Bold, Italic; public Color? Cover; public double? Baseline; }
public sealed class BoxMark : Mark { public string Kind = "highlight"; public Color Color = Color.FromRgb(255, 230, 0); }
public sealed class ImageMark : Mark { public byte[] Png = Array.Empty<byte>(); }
public sealed class InkMark : Mark { public List<List<Point>> Strokes = new(); public Color Color = Colors.Black; public double Width = 2; }

/// The real text on a PDF page, as lines with their font, size, color and baseline, so a click can edit a line in place.
public static class PdfText
{
    public sealed record Line(Rect Box, Rect Cover, string Text, string Font, bool Bold, bool Italic, double Size, Color Color, double Baseline);
    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, List<Line>> cache = new();
    public static void Clear() => cache.Clear();

    public static Line? At(PageRef p, Point n)
    {
        if (p.File.Length == 0) return null;
        var key = p.File + "#" + p.Source;
        if (!cache.TryGetValue(key, out var lines)) cache[key] = lines = Read(p.File, p.Source);
        return lines.Where(l => l.Cover.Contains(n)).OrderBy(l => l.Cover.Width * l.Cover.Height).FirstOrDefault();
    }

    static List<Line> Read(string file, int index)
    {
        var list = new List<Line>();
        try
        {
            using var doc = UglyToad.PdfPig.PdfDocument.Open(file);
            var page = doc.GetPage(index + 1);
            double W = page.Width, H = page.Height;
            var words = page.GetWords().Where(w => w.Letters.Count > 0).ToList();
            var rows = new List<List<UglyToad.PdfPig.Content.Word>>();
            foreach (var w in words.OrderByDescending(w => w.Letters[0].StartBaseLine.Y).ThenBy(w => w.BoundingBox.Left))
            {
                var bl = w.Letters[0].StartBaseLine.Y; var sz = Math.Max(1, w.Letters[0].PointSize);
                // same baseline, same style, and close enough to be one phrase (columns stay apart)
                var row = rows.LastOrDefault(r => Math.Abs(r[0].Letters[0].StartBaseLine.Y - bl) < sz * 0.25 && r[^1].FontName == w.FontName
                    && Math.Abs(r[^1].Letters[0].PointSize - w.Letters[0].PointSize) < 0.6 && w.BoundingBox.Left - r[^1].BoundingBox.Right < sz * 1.2 && w.BoundingBox.Left >= r[^1].BoundingBox.Left);
                if (row == null) rows.Add(new() { w }); else row.Add(w);
            }
            foreach (var r in rows)
            {
                var first = r[0].Letters[0];
                var size = first.PointSize > 0 ? first.PointSize : Math.Max(4, r[0].BoundingBox.Height * 1.4);
                double left = r.Min(w => w.BoundingBox.Left), right = r.Max(w => w.BoundingBox.Right), top = r.Max(w => w.BoundingBox.Top), bottom = r.Min(w => w.BoundingBox.Bottom);
                var baseline = first.StartBaseLine.Y;
                // cover a little past the glyphs: ascenders, descenders, anti-aliasing
                double cTop = Math.Max(top, baseline + size * 0.78) + size * 0.06, cBottom = Math.Min(bottom, baseline - size * 0.24) - size * 0.04;
                var box = new Rect(left / W, 1 - top / H, (right - left) / W, (top - bottom) / H);
                var cover = new Rect((left - size * 0.08) / W, 1 - cTop / H, (right - left + size * 0.16) / W, (cTop - cBottom) / H);
                var (fam, bold, italic) = Family(r[0].FontName ?? "");
                var color = Colors.Black;
                try { var (cr, cg, cb) = first.Color.ToRGBValues(); color = Color.FromRgb((byte)(cr * 255), (byte)(cg * 255), (byte)(cb * 255)); } catch { }
                list.Add(new Line(box, cover, string.Join(" ", r.Select(w => w.Text)), fam, bold, italic, Math.Round(size * 2) / 2, color, 1 - baseline / H));
            }
        }
        catch { }
        return list;
    }

    static readonly string[] Installed = System.Windows.Media.Fonts.SystemFontFamilies.Select(f => f.Source).ToArray();

    /// "ABCDEF+TimesNewRomanPS-BoldItalicMT" → ("Times New Roman", bold, italic)
    public static (string family, bool bold, bool italic) Family(string pdfName)
    {
        var n = System.Text.RegularExpressions.Regex.Replace(pdfName, @"^[A-Z]{6}\+", "");
        var bold = System.Text.RegularExpressions.Regex.IsMatch(n, "(?i)bold|black|heavy|semibold|demi");
        var italic = System.Text.RegularExpressions.Regex.IsMatch(n, "(?i)italic|oblique");
        var root = n.Split('-', ',')[0];
        root = System.Text.RegularExpressions.Regex.Replace(root, "(PSMT|PS|MT|Std|LT|Pro)$", "");
        var known = root.ToLowerInvariant() switch
        {
            "helvetica" or "arial" or "helveticaneue" => "Arial",
            "times" or "timesnewroman" or "timesroman" => "Times New Roman",
            "courier" or "couriernew" => "Courier New",
            "segoeui" => "Segoe UI", "calibri" => "Calibri", "cambria" => "Cambria", "georgia" => "Georgia", "verdana" => "Verdana",
            "tahoma" => "Tahoma", "garamond" => "Garamond", "consolas" => "Consolas", "trebuchetms" => "Trebuchet MS", "bookantiqua" => "Book Antiqua",
            _ => null,
        };
        if (known != null) return (known, bold, italic);
        var spaced = System.Text.RegularExpressions.Regex.Replace(root, "(?<=[a-z])(?=[A-Z])", " ");
        var hit = Installed.FirstOrDefault(f => string.Equals(f, spaced, StringComparison.OrdinalIgnoreCase) || string.Equals(f.Replace(" ", ""), root, StringComparison.OrdinalIgnoreCase));
        return (hit ?? (System.Text.RegularExpressions.Regex.IsMatch(root, "(?i)serif|roman|times|book") && !root.Contains("Sans") ? "Times New Roman" : "Arial"), bold, italic);
    }
}

/// One page in the working document: which source page, rotation, and its picture.
public sealed class PageRef { public int Source; public int Rotate; public BitmapSource? Image; public Size SizePt; public string File = ""; }

/// The PDF editor: view, add and replace text, highlight, redact (for real), sign, add images, draw, and organize pages.
public sealed class PdfEditorPage : PageBase
{
    public static string? Pending;
    string? path;
    readonly List<PageRef> pages = new();
    readonly List<Mark> marks = new();
    readonly Stack<List<Mark>> undo = new();
    string tool = "select";
    Mark? selected;
    double zoom = 1;
    string font = Store.Str("pdf.font") ?? "Arial";
    double size = Store.Dbl("pdf.size", 12);
    Color color = Colors.Black;
    bool dirty;
    string status = "";
    ScrollViewer? scroller;

    public PdfEditorPage(Shell s) : base(s)
    {
        AllowDrop = true;
        Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f && f.FirstOrDefault(x => x.EndsWith(".pdf", StringComparison.OrdinalIgnoreCase)) is string p) Open(p); };
        WinFonts.Install();
    }

    public override void Reopen(string route)
    {
        if (Pending != null) { var p = Pending; Pending = null; Open(p); }
    }

    // MARK: Loading and rendering

    async void Open(string file)
    {
        PdfText.Clear();
        if (dirty && MessageBox.Show("Discard your changes to the open PDF?", "PDF Editor", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
        path = file; pages.Clear(); marks.Clear(); undo.Clear(); selected = null; dirty = false;
        status = "Opening…"; Render();
        try
        {
            var refs = await Load(file);
            pages.AddRange(refs);
            status = "";
        }
        catch (Exception e) { status = "Couldn't open it: " + e.Message; path = null; }
        Render();
    }

    static async Task<List<PageRef>> Load(string file)
    {
        var sf = await Windows.Storage.StorageFile.GetFileFromPathAsync(file);
        var doc = await WinPdf.PdfDocument.LoadFromFileAsync(sf);
        var list = new List<PageRef>();
        for (uint i = 0; i < doc.PageCount; i++)
        {
            using var p = doc.GetPage(i);
            list.Add(new PageRef { Source = (int)i, File = file, SizePt = new Size(p.Size.Width * 72 / 96, p.Size.Height * 72 / 96), Image = await RenderPage(p, 1400) });
        }
        return list;
    }

    static async Task<BitmapSource> RenderPage(WinPdf.PdfPage p, uint width)
    {
        using var ms = new Windows.Storage.Streams.InMemoryRandomAccessStream();
        await p.RenderToStreamAsync(ms, new WinPdf.PdfPageRenderOptions { DestinationWidth = width, BackgroundColor = Windows.UI.Color.FromArgb(255, 255, 255, 255) });
        ms.Seek(0);
        var bmp = new BitmapImage();
        bmp.BeginInit();
        bmp.CacheOption = BitmapCacheOption.OnLoad;
        bmp.StreamSource = ms.AsStreamForRead();
        bmp.EndInit();
        bmp.Freeze();
        return bmp;
    }

    void Snapshot()
    {
        undo.Push(marks.Select(Clone).ToList());
        dirty = true;
    }

    static Mark Clone(Mark m) => m switch
    {
        TextMark t => new TextMark { Page = t.Page, R = t.R, Text = t.Text, Font = t.Font, Size = t.Size, Color = t.Color, Bold = t.Bold, Cover = t.Cover },
        BoxMark b => new BoxMark { Page = b.Page, R = b.R, Kind = b.Kind, Color = b.Color },
        ImageMark i => new ImageMark { Page = i.Page, R = i.R, Png = i.Png },
        InkMark k => new InkMark { Page = k.Page, R = k.R, Strokes = k.Strokes.Select(s => s.ToList()).ToList(), Color = k.Color, Width = k.Width },
        _ => m,
    };

    void Undo()
    {
        if (undo.Count == 0) return;
        marks.Clear(); marks.AddRange(undo.Pop());
        selected = null; Render();
    }

    // MARK: Page

    protected override UIElement Build()
    {
        if (path == null)
        {
            var col = new StackPanel();
            col.Children.Add(ToolPages.Title("pdf"));
            var drop = Ui.Card(Ui.V(10, Ui.Icon("doc.richtext", 36, Look.Accent),
                Ui.T("Drop a PDF here", 16, FontWeights.SemiBold), Ui.T("or", 12, color: Look.Secondary),
                Ui.Btn("Open a PDF…", Choose, primary: true),
                status.Length > 0 ? (UIElement)Ui.T(status, 12, color: Look.Warn, wrap: true) : new Border()).Also(s => s.HorizontalAlignment = HorizontalAlignment.Center), 40);
            drop.Margin = new Thickness(0, 20, 0, 0);
            col.Children.Add(drop);
            var recent = Store.Load<List<string>>("pdf-recent.json")?.Where(File.Exists).Take(8).ToList() ?? new();
            if (recent.Count > 0)
            {
                col.Children.Add(Ui.Caps("Recent").Also(t => t.Margin = new Thickness(0, 22, 0, 8)));
                foreach (var r in recent)
                {
                    var f = r;
                    col.Children.Add(Table.Row(new[] { new Col("", 0) }, new UIElement?[] { Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(f, 32), Width = 18, Height = 18 }, Ui.T(System.IO.Path.GetFileName(f), 13), Ui.T(Platform.Tilde(System.IO.Path.GetDirectoryName(f) ?? ""), 11, color: Look.Tertiary)) }, click: () => Open(f)));
                }
            }
            return Ui.Scroll(col);
        }

        var dock = new DockPanel();
        var bar = Toolbar();
        DockPanel.SetDock(bar, Dock.Top);
        dock.Children.Add(bar);
        var thumbs = Thumbnails();
        DockPanel.SetDock(thumbs, Dock.Left);
        dock.Children.Add(thumbs);
        var offset = scroller?.VerticalOffset ?? 0;
        var stack = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 16, 0, 40) };
        for (var i = 0; i < pages.Count; i++) stack.Children.Add(PageView(i));
        scroller = new ScrollViewer { Content = stack, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Background = Look.Faint, Focusable = true };
        var sc = scroller;
        sc.Loaded += (_, _) => sc.ScrollToVerticalOffset(offset);          // keep your place when the page redraws
        sc.PreviewMouseWheel += (_, e) =>
        {
            if ((Keyboard.Modifiers & ModifierKeys.Control) == 0) return;
            zoom = Math.Clamp(zoom * (e.Delta > 0 ? 1.1 : 1 / 1.1), 0.4, 3); e.Handled = true; Render();
        };
        sc.KeyDown += (_, e) =>
        {
            if (e.Key == Key.Delete && selected != null) { Snapshot(); marks.Remove(selected); selected = null; Render(); e.Handled = true; }
            if (e.Key == Key.Z && (Keyboard.Modifiers & ModifierKeys.Control) != 0) { Undo(); e.Handled = true; }
            if (e.Key == Key.S && (Keyboard.Modifiers & ModifierKeys.Control) != 0) { Save(path!); e.Handled = true; }
            if (e.Key == Key.Escape) { tool = "select"; selected = null; Render(); }
        };
        dock.Children.Add(sc);
        return dock;
    }

    void Choose()
    {
        var d = new Microsoft.Win32.OpenFileDialog { Filter = "PDF files|*.pdf" };
        if (d.ShowDialog() == true) Open(d.FileName);
    }

    UIElement Toolbar()
    {
        Border ToolBtn(string id, string symbol, string tip)
        {
            var on = tool == id;
            var b = new Border
            {
                Width = 34, Height = 30, CornerRadius = new CornerRadius(7), Cursor = Cursors.Hand, ToolTip = tip,
                Background = on ? Look.Accent : Brushes.Transparent, Child = Ui.Icon(symbol, 14, on ? Brushes.White : Look.Text),
            };
            b.MouseLeftButtonUp += (_, _) =>
            {
                if (id == "image") { AddImage(); return; }
                if (id == "sign") { Sign(); return; }
                tool = id; selected = null; Render();
            };
            return b;
        }
        var tools = Ui.H(2,
            ToolBtn("select", "text.cursor", "Select and move (Esc)"),
            ToolBtn("text", "character.cursor.ibeam", "Add text: click where it goes"),
            ToolBtn("replace", "pencil", "Edit text: click any line to change it in its own font, size, and color. Or drag to cover an area and type over it"),
            ToolBtn("highlight", "highlighter", "Highlight: drag across"),
            ToolBtn("redact", "eye.slash", "Redact: drag across. The text underneath is really removed when you save"),
            ToolBtn("ink", "signature", "Draw"),
            ToolBtn("sign", "signature", "Sign: draw or reuse your signature"),
            ToolBtn("image", "photo", "Add an image"));
        var fonts = new ComboBox { Width = 140, ItemsSource = new[] { "Arial", "Times New Roman", "Calibri", "Segoe UI", "Georgia", "Courier New", "Verdana", "Helvetica" }, SelectedItem = font, IsEditable = true, Text = font };
        fonts.SelectionChanged += (_, _) => { if (fonts.SelectedItem is string f) { font = f; Store.Set("pdf.font", f); ApplyStyle(); } };
        var sizes = new ComboBox { Width = 60, ItemsSource = new[] { 8, 9, 10, 11, 12, 14, 16, 18, 24, 32, 48 }, IsEditable = true, Text = size.ToString("0.#") };
        sizes.LostFocus += (_, _) => { if (double.TryParse(sizes.Text, out var v) && v is > 3 and < 200) { size = v; Store.Set("pdf.size", v); ApplyStyle(); } };
        sizes.SelectionChanged += (_, _) => { if (sizes.SelectedItem is int v) { size = v; Store.Set("pdf.size", (double)v); ApplyStyle(); } };
        var swatches = Ui.H(4, new[] { Colors.Black, Color.FromRgb(0x1F, 0x4E, 0xD8), Color.FromRgb(0xD0, 0x21, 0x21), Color.FromRgb(0x1E, 0x8E, 0x3E) }.Select(c =>
        {
            var e = new Ellipse { Width = 18, Height = 18, Fill = new SolidColorBrush(c), Stroke = c == color ? Look.Accent : Look.Stroke, StrokeThickness = c == color ? 2.5 : 1, Cursor = Cursors.Hand };
            e.MouseLeftButtonUp += (_, _) => { color = c; ApplyStyle(); Render(); };
            return (UIElement)e;
        }).ToArray());
        var right = Ui.H(6,
            Ui.IconBtn("arrow.uturn.backward", Undo, "Undo (Ctrl+Z)").Also(b => b.IsEnabled = undo.Count > 0),
            Ui.T($"{Math.Round(zoom * 100)}%", 11, color: Look.Secondary).Also(t => { t.Cursor = Cursors.Hand; t.MouseLeftButtonUp += (_, _) => { zoom = 1; Render(); }; t.ToolTip = "Ctrl + scroll to zoom; click for 100%"; }),
            Ui.Btn("Save", () => Save(path!), primary: dirty, small: true),
            Ui.Btn("Save As…", () => { var d = new Microsoft.Win32.SaveFileDialog { Filter = "PDF|*.pdf", FileName = System.IO.Path.GetFileNameWithoutExtension(path) + " edited.pdf" }; if (d.ShowDialog() == true) Save(d.FileName); }, small: true),
            Ui.Btn("Close", () => { if (dirty && MessageBox.Show("Close without saving?", "PDF Editor", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return; path = null; pages.Clear(); marks.Clear(); dirty = false; Render(); }, small: true));
        var title = Ui.V(0, Ui.T(System.IO.Path.GetFileName(path) + (dirty ? " •" : ""), 13, FontWeights.SemiBold), Ui.T(status.Length > 0 ? status : $"{pages.Count} page{(pages.Count == 1 ? "" : "s")}", 10, color: Look.Secondary));
        var strip = new DockPanel { Margin = new Thickness(14, 8, 14, 8) };
        DockPanel.SetDock(title, Dock.Left); strip.Children.Add(title);
        DockPanel.SetDock(right, Dock.Right); strip.Children.Add(right);
        strip.Children.Add(Ui.H(12, tools, fonts, sizes, swatches).Also(h => h.HorizontalAlignment = HorizontalAlignment.Center));
        return new Border { Child = strip, BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 0, 1) };
    }

    void ApplyStyle()
    {
        if (selected is TextMark t) { Snapshot(); t.Font = font; t.Size = size; t.Color = color; Render(); }
        else if (selected is InkMark k) { Snapshot(); k.Color = color; Render(); }
    }

    // MARK: Thumbnails (organize pages)

    UIElement Thumbnails()
    {
        var v = new StackPanel { Margin = new Thickness(10) };
        for (var i = 0; i < pages.Count; i++)
        {
            var idx = i;
            var p = pages[i];
            var img = new System.Windows.Controls.Image { Source = p.Image, Width = 96, LayoutTransform = new RotateTransform(p.Rotate) };
            var cell = Ui.V(4, new Border { Child = img, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), Background = Brushes.White }, Ui.T($"{i + 1}", 10, color: Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center));
            var b = new Border { Child = cell, Padding = new Thickness(6), CornerRadius = new CornerRadius(8), Cursor = Cursors.Hand, Background = Brushes.Transparent };
            b.MouseLeftButtonUp += (_, _) => ScrollTo(idx);
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu("Rotate right", () => { p.Rotate = (p.Rotate + 90) % 360; dirty = true; Render(); }));
            m.Items.Add(Shell.Menu("Rotate left", () => { p.Rotate = (p.Rotate + 270) % 360; dirty = true; Render(); }));
            if (idx > 0) m.Items.Add(Shell.Menu("Move up", () => MovePage(idx, idx - 1)));
            if (idx < pages.Count - 1) m.Items.Add(Shell.Menu("Move down", () => MovePage(idx, idx + 1)));
            m.Items.Add(Shell.Menu("Duplicate page", () => { pages.Insert(idx + 1, new PageRef { Source = p.Source, Rotate = p.Rotate, Image = p.Image, SizePt = p.SizePt, File = p.File }); ShiftMarks(idx + 1, 1); dirty = true; Render(); }));
            m.Items.Add(Shell.Menu("Insert pages from another PDF after this…", () => InsertFrom(idx + 1)));
            m.Items.Add(new Separator());
            if (pages.Count > 1) m.Items.Add(Shell.Menu("Delete page", () => { Snapshot(); marks.RemoveAll(x => x.Page == idx); pages.RemoveAt(idx); ShiftMarks(idx + 1, -1); Render(); }));
            b.ContextMenu = m;
            v.Children.Add(b);
        }
        return new Border
        {
            Child = new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Width = 132 },
            BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0), Background = Look.Sidebar,
        };
    }

    void ScrollTo(int idx)
    {
        if (scroller?.Content is not StackPanel s || idx >= s.Children.Count) return;
        var el = (FrameworkElement)s.Children[idx];
        var pt = el.TransformToAncestor(s).Transform(new Point(0, 0));
        scroller.ScrollToVerticalOffset(pt.Y);
    }

    void ShiftMarks(int from, int by) { foreach (var m in marks.Where(m => m.Page >= from)) m.Page += by; }

    void MovePage(int a, int b)
    {
        (pages[a], pages[b]) = (pages[b], pages[a]);
        foreach (var m in marks) m.Page = m.Page == a ? b : m.Page == b ? a : m.Page;
        dirty = true; Render();
    }

    async void InsertFrom(int at)
    {
        var d = new Microsoft.Win32.OpenFileDialog { Filter = "PDF files|*.pdf" };
        if (d.ShowDialog() != true) return;
        try
        {
            var refs = await Load(d.FileName);
            ShiftMarks(at, refs.Count);
            pages.InsertRange(at, refs);
            dirty = true; Render();
        }
        catch (Exception e) { Shell.Toast("Couldn't read that PDF: " + e.Message); }
    }

    // MARK: One page with its marks

    double PageWidth(PageRef p) => p.SizePt.Width * 96 / 72 * zoom;

    UIElement PageView(int index)
    {
        var p = pages[index];
        var w = PageWidth(p); var h = w * p.SizePt.Height / p.SizePt.Width;
        var canvas = new Canvas { Width = w, Height = h, Background = Brushes.White, ClipToBounds = true, Cursor = tool == "select" ? Cursors.Arrow : tool == "text" ? Cursors.IBeam : Cursors.Cross };
        canvas.Children.Add(new System.Windows.Controls.Image { Source = p.Image, Width = w, Height = h, Stretch = Stretch.Fill });
        foreach (var m in marks.Where(m => m.Page == index)) canvas.Children.Add(Draw(m, w, h));
        Point? start = null;
        Rectangle? rubber = null;
        InkMark? ink = null;
        Polyline? line = null;
        canvas.MouseLeftButtonDown += (_, e) =>
        {
            scroller?.Focus();
            var pt = e.GetPosition(canvas);
            var n = new Point(pt.X / w, pt.Y / h);
            if (tool == "select")
            {
                var hit = marks.LastOrDefault(m => m.Page == index && m.R.Contains(n));
                selected = hit;
                if (hit != null && e.ClickCount == 2 && hit is TextMark tm) { EditText(tm); return; }
                if (hit != null) { Snapshot(); start = pt; canvas.CaptureMouse(); }
                Render();
                return;
            }
            if (tool == "replace" && e.ClickCount == 1 && PdfText.At(p, n) is { } hitLine)
            {
                Snapshot();
                var (bg0, _) = Sample(p.Image!, hitLine.Cover);
                var t = new TextMark
                {
                    Page = index, R = hitLine.Cover, Cover = bg0, Color = hitLine.Color, Font = hitLine.Font, Bold = hitLine.Bold, Italic = hitLine.Italic,
                    Size = hitLine.Size, Baseline = hitLine.Baseline, Text = hitLine.Text,
                };
                marks.Add(t); selected = t;
                EditText(t, isNew: true);
                return;
            }
            if (tool == "text")
            {
                Snapshot();
                var t = new TextMark { Page = index, R = new Rect(n.X, n.Y - size * 1.3 / 72 * 96 * zoom / h / 2, 0.3, size * 1.4 / 72 * 96 * zoom / h), Font = font, Size = size, Color = color };
                marks.Add(t); selected = t; tool = "select";
                EditText(t, isNew: true);
                return;
            }
            start = pt;
            canvas.CaptureMouse();
            if (tool == "ink")
            {
                ink = new InkMark { Page = index, Color = color, Width = Math.Max(1.5, size / 6) };
                ink.Strokes.Add(new List<Point> { n });
                line = new Polyline { Stroke = new SolidColorBrush(color), StrokeThickness = ink.Width * zoom, StrokeLineJoin = PenLineJoin.Round, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round };
                line.Points.Add(pt);
                canvas.Children.Add(line);
            }
            else
            {
                rubber = new Rectangle
                {
                    Stroke = Look.Accent, StrokeDashArray = new DoubleCollection { 3, 2 },
                    Fill = tool == "redact" ? Brushes.Black : tool == "highlight" ? new SolidColorBrush(Color.FromArgb(90, 255, 230, 0)) : new SolidColorBrush(Color.FromArgb(40, 0, 120, 255)),
                };
                Canvas.SetLeft(rubber, pt.X); Canvas.SetTop(rubber, pt.Y);
                canvas.Children.Add(rubber);
            }
        };
        Rectangle? hover = null;
        canvas.MouseMove += (_, e) =>
        {
            if (start == null && tool == "replace")
            {
                var q = e.GetPosition(canvas);
                var l = PdfText.At(p, new Point(q.X / w, q.Y / h));
                if (l == null) { if (hover != null) hover.Visibility = Visibility.Collapsed; canvas.Cursor = Cursors.Cross; return; }
                if (hover == null) { hover = new Rectangle { Stroke = Look.Accent, StrokeThickness = 1.2, StrokeDashArray = new DoubleCollection { 3, 2 }, Fill = new SolidColorBrush(Color.FromArgb(28, 0, 120, 255)), IsHitTestVisible = false, RadiusX = 2, RadiusY = 2 }; canvas.Children.Add(hover); }
                hover.Visibility = Visibility.Visible;
                Canvas.SetLeft(hover, l.Cover.X * w); Canvas.SetTop(hover, l.Cover.Y * h); hover.Width = l.Cover.Width * w; hover.Height = l.Cover.Height * h;
                hover.ToolTip = $"{l.Font}{(l.Bold ? " Bold" : "")}{(l.Italic ? " Italic" : "")} · {l.Size:0.#} pt";
                canvas.Cursor = Cursors.IBeam;
                return;
            }
            if (start == null) return;
            var pt = e.GetPosition(canvas);
            if (tool == "select" && selected != null)
            {
                var dx = (pt.X - start.Value.X) / w; var dy = (pt.Y - start.Value.Y) / h;
                if (selected is InkMark km) foreach (var s in km.Strokes) for (var i = 0; i < s.Count; i++) s[i] = new Point(s[i].X + dx, s[i].Y + dy);
                selected.R = new Rect(selected.R.X + dx, selected.R.Y + dy, selected.R.Width, selected.R.Height);
                if (selected is TextMark { Baseline: double b0 } tmv) tmv.Baseline = b0 + dy;
                start = pt;
                Render();
                return;
            }
            if (ink != null && line != null)
            {
                line.Points.Add(pt);
                ink.Strokes[0].Add(new Point(pt.X / w, pt.Y / h));
                return;
            }
            if (rubber != null)
            {
                var r = new Rect(start.Value, pt);
                Canvas.SetLeft(rubber, r.X); Canvas.SetTop(rubber, r.Y); rubber.Width = r.Width; rubber.Height = r.Height;
            }
        };
        canvas.MouseLeftButtonUp += (_, e) =>
        {
            canvas.ReleaseMouseCapture();
            if (start == null) return;
            var pt = e.GetPosition(canvas);
            var r = new Rect(new Point(start.Value.X / w, start.Value.Y / h), new Point(pt.X / w, pt.Y / h));
            start = null;
            if (tool == "select") return;
            if (ink != null)
            {
                Snapshot();
                var all = ink.Strokes.SelectMany(s => s).ToList();
                ink.R = new Rect(new Point(all.Min(q => q.X), all.Min(q => q.Y)), new Point(all.Max(q => q.X), all.Max(q => q.Y)));
                marks.Add(ink); ink = null; line = null;
                Render();
                return;
            }
            if (r.Width < 0.005 || r.Height < 0.003) { Render(); return; }
            Snapshot();
            if (tool == "highlight") marks.Add(new BoxMark { Page = index, R = r, Kind = "highlight" });
            else if (tool == "redact") marks.Add(new BoxMark { Page = index, R = r, Kind = "redact", Color = Colors.Black });
            else if (tool == "replace")
            {
                var (bg, ink2) = Sample(p.Image!, r);
                var t = new TextMark
                {
                    Page = index, R = r, Cover = bg, Color = ink2, Font = font,
                    Size = Math.Round(r.Height * p.SizePt.Height * 0.78 * 2) / 2,           // the box height is roughly the line height
                };
                marks.Add(t); selected = t; tool = "select";
                EditText(t, isNew: true);
                return;
            }
            Render();
        };
        var frame = new Border { Child = canvas, Margin = new Thickness(0, 0, 0, 18), BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 10, ShadowDepth = 1, Opacity = 0.18 } };
        if (p.Rotate != 0) frame.LayoutTransform = new RotateTransform(p.Rotate);
        return frame;
    }

    /// Guess the paper color around a box and the ink color inside it, so replaced text blends in.
    static (Color bg, Color ink) Sample(BitmapSource img, Rect r)
    {
        try
        {
            var src = img.Format == PixelFormats.Bgra32 ? img : new FormatConvertedBitmap(img, PixelFormats.Bgra32, null, 0);
            int W = src.PixelWidth, H = src.PixelHeight;
            var x0 = (int)Math.Clamp(r.X * W, 0, W - 1); var y0 = (int)Math.Clamp(r.Y * H, 0, H - 1);
            var x1 = (int)Math.Clamp(r.Right * W, x0 + 1, W); var y1 = (int)Math.Clamp(r.Bottom * H, y0 + 1, H);
            var px = new byte[(x1 - x0) * (y1 - y0) * 4];
            src.CopyPixels(new Int32Rect(x0, y0, x1 - x0, y1 - y0), px, (x1 - x0) * 4, 0);
            var counts = new Dictionary<int, int>();
            Color dark = Colors.Black; var darkest = 999.0;
            for (var i = 0; i < px.Length; i += 4)
            {
                var key = (px[i + 2] >> 3 << 10) | (px[i + 1] >> 3 << 5) | (px[i] >> 3);
                counts[key] = counts.GetValueOrDefault(key) + 1;
                var lum = 0.299 * px[i + 2] + 0.587 * px[i + 1] + 0.114 * px[i];
                if (lum < darkest) { darkest = lum; dark = Color.FromRgb(px[i + 2], px[i + 1], px[i]); }
            }
            var top = counts.OrderByDescending(k => k.Value).First().Key;
            var bg = Color.FromRgb((byte)((top >> 10 & 31) << 3 | 4), (byte)((top >> 5 & 31) << 3 | 4), (byte)((top & 31) << 3 | 4));
            if (bg.R > 240 && bg.G > 240 && bg.B > 240) bg = Colors.White;
            return (bg, darkest > 200 ? Colors.Black : dark);
        }
        catch { return (Colors.White, Colors.Black); }
    }

    UIElement Draw(Mark m, double w, double h)
    {
        var r = new Rect(m.R.X * w, m.R.Y * h, Math.Max(2, m.R.Width * w), Math.Max(2, m.R.Height * h));
        FrameworkElement e;
        switch (m)
        {
            case TextMark t:
                var tb = new TextBlock
                {
                    Text = t.Text.Length == 0 ? " " : t.Text, FontFamily = new FontFamily(t.Font), FontSize = t.Size * 96 / 72 * zoom,
                    Foreground = new SolidColorBrush(t.Color), FontWeight = t.Bold ? FontWeights.Bold : FontWeights.Normal, TextWrapping = TextWrapping.NoWrap,
                    FontStyle = t.Italic ? FontStyles.Italic : FontStyles.Normal,
                };
                if (t.Baseline is double bl)
                {
                    // sits on the original line's baseline, like the text it replaces
                    var cover = new Rectangle { Width = r.Width, Height = r.Height, Fill = t.Cover is Color cc ? new SolidColorBrush(cc) : Brushes.Transparent };
                    var gridT = new Canvas { Width = r.Width, Height = r.Height, ClipToBounds = false };
                    gridT.Children.Add(cover);
                    Canvas.SetLeft(tb, t.Size * 0.08 * 96 / 72 * zoom); Canvas.SetTop(tb, bl * h - r.Y - tb.FontFamily.Baseline * tb.FontSize);
                    gridT.Children.Add(tb);
                    e = gridT;
                    break;
                }
                tb.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
                if (t.Cover is null) { r.Width = Math.Max(r.Width, tb.DesiredSize.Width + 2); r.Height = Math.Max(r.Height, tb.DesiredSize.Height); t.R = new Rect(t.R.X, t.R.Y, r.Width / w, r.Height / h); }
                e = new Border { Child = tb, Background = t.Cover is Color c ? new SolidColorBrush(c) : Brushes.Transparent, Width = r.Width, Height = r.Height, VerticalAlignment = VerticalAlignment.Center, Padding = new Thickness(0) };
                tb.VerticalAlignment = VerticalAlignment.Center;
                break;
            case BoxMark b:
                e = new Rectangle { Width = r.Width, Height = r.Height, Fill = b.Kind == "redact" ? Brushes.Black : new SolidColorBrush(Color.FromArgb(100, b.Color.R, b.Color.G, b.Color.B)) };
                if (b.Kind == "redact") e.ToolTip = "Redacted. When you save, this page is flattened so the text underneath is gone for good.";
                break;
            case ImageMark i:
                var bi = new BitmapImage(); bi.BeginInit(); bi.StreamSource = new MemoryStream(i.Png); bi.CacheOption = BitmapCacheOption.OnLoad; bi.EndInit();
                e = new System.Windows.Controls.Image { Source = bi, Width = r.Width, Height = r.Height, Stretch = Stretch.Fill };
                break;
            case InkMark k:
                var cv = new Canvas { Width = w, Height = h, IsHitTestVisible = false };
                foreach (var s in k.Strokes)
                {
                    var pl = new Polyline { Stroke = new SolidColorBrush(k.Color), StrokeThickness = k.Width * zoom, StrokeLineJoin = PenLineJoin.Round, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round };
                    foreach (var q in s) pl.Points.Add(new Point(q.X * w, q.Y * h));
                    cv.Children.Add(pl);
                }
                if (m == selected) { var sel = new Rectangle { Width = r.Width + 6, Height = r.Height + 6, Stroke = Look.Accent, StrokeDashArray = new DoubleCollection { 3, 2 } }; Canvas.SetLeft(sel, r.X - 3); Canvas.SetTop(sel, r.Y - 3); cv.Children.Add(sel); }
                return cv;
            default: return new Border();
        }
        Canvas.SetLeft(e, r.X); Canvas.SetTop(e, r.Y);
        if (m == selected)
        {
            var g = new Grid();
            var wrap = new Border { Child = e, BorderBrush = Look.Accent, BorderThickness = new Thickness(1.5), Margin = new Thickness(-2) };
            Canvas.SetLeft(e, 0); Canvas.SetTop(e, 0);
            g.Children.Add(wrap);
            Canvas.SetLeft(g, r.X); Canvas.SetTop(g, r.Y);
            g.IsHitTestVisible = false;
            return g;
        }
        e.IsHitTestVisible = false;
        return e;
    }

    void EditText(TextMark t, bool isNew = false)
    {
        var s = Ask.Text(isNew ? (t.Cover != null ? "Replace text" : "Add text") : "Edit text", t.Baseline != null ? $"Change it ({t.Font}{(t.Bold ? " Bold" : "")}{(t.Italic ? " Italic" : "")}, {t.Size:0.#} pt, matched from the page):" : t.Cover != null ? $"New text (colors matched; {t.Size:0.#} pt):" : "Text:", t.Text);
        if (s == null) { if (isNew) { marks.Remove(t); if (undo.Count > 0) undo.Pop(); selected = null; } Render(); return; }
        if (!isNew) Snapshot();
        t.Text = s;
        Render();
    }

    void AddImage()
    {
        var d = new Microsoft.Win32.OpenFileDialog { Filter = "Images|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.tif;*.tiff" };
        if (d.ShowDialog() != true || pages.Count == 0) return;
        var dec = BitmapDecoder.Create(new Uri(d.FileName), BitmapCreateOptions.None, BitmapCacheOption.OnLoad).Frames[0];
        var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(dec));
        using var ms = new MemoryStream(); enc.Save(ms);
        Place(new ImageMark { Png = ms.ToArray() }, dec.PixelWidth, dec.PixelHeight, 0.4);
    }

    /// Put a picture in the middle of the page you're looking at.
    void Place(Mark m, double pw, double ph, double widthFraction)
    {
        var idx = VisiblePage();
        var p = pages[idx];
        var wf = widthFraction; var hf = wf * ph / pw * p.SizePt.Width / p.SizePt.Height;
        m.Page = idx; m.R = new Rect(0.5 - wf / 2, 0.45 - hf / 2, wf, hf);
        Snapshot(); marks.Add(m); selected = m; tool = "select";
        Render();
    }

    int VisiblePage()
    {
        if (scroller?.Content is not StackPanel s || s.Children.Count == 0) return 0;
        var mid = scroller.VerticalOffset + scroller.ViewportHeight / 2;
        for (var i = 0; i < s.Children.Count; i++)
        {
            var el = (FrameworkElement)s.Children[i];
            var y = el.TransformToAncestor(s).Transform(new Point(0, 0)).Y;
            if (y + el.ActualHeight >= mid) return i;
        }
        return s.Children.Count - 1;
    }

    void Sign()
    {
        if (pages.Count == 0) return;
        var png = SignaturePad.Get(Shell);
        if (png == null) return;
        var bi = new BitmapImage(); bi.BeginInit(); bi.StreamSource = new MemoryStream(png); bi.EndInit();
        Place(new ImageMark { Png = png }, bi.PixelWidth, bi.PixelHeight, 0.28);
    }

    // MARK: Saving

    async void Save(string dest)
    {
        status = "Saving…"; Render();
        try
        {
            // redacted pages are flattened to pictures first, so the words under the black boxes are really gone
            var flat = new Dictionary<int, byte[]>();
            foreach (var idx in marks.OfType<BoxMark>().Where(b => b.Kind == "redact").Select(b => b.Page).Distinct())
                flat[idx] = await Flatten(idx);
            var list = pages.ToList(); var ms = marks.ToList();
            await Task.Run(() => Write(dest, list, ms, flat));
            
            {
                var keep = Store.Load<List<string>>("pdf-recent.json") ?? new();
                keep.RemoveAll(x => string.Equals(x, dest, StringComparison.OrdinalIgnoreCase)); keep.Insert(0, dest);
                Store.Save("pdf-recent.json", keep.Take(12).ToList());
            }
            dirty = false; status = "";
            Shell.Toast($"Saved {System.IO.Path.GetFileName(dest)}");
            if (!string.Equals(dest, path, StringComparison.OrdinalIgnoreCase)) Platform.Reveal(dest);
            else { path = null; Open(dest); }
        }
        catch (Exception e) { status = "Couldn't save: " + e.Message; Render(); }
    }

    async Task<byte[]> Flatten(int idx)
    {
        var p = pages[idx];
        var sf = await Windows.Storage.StorageFile.GetFileFromPathAsync(p.File);
        var doc = await WinPdf.PdfDocument.LoadFromFileAsync(sf);
        using var page = doc.GetPage((uint)p.Source);
        var img = await RenderPage(page, (uint)Math.Round(p.SizePt.Width / 72 * 200));      // 200 dpi
        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen())
        {
            dc.DrawImage(img, new Rect(0, 0, img.PixelWidth, img.PixelHeight));
            foreach (var b in marks.OfType<BoxMark>().Where(b => b.Page == idx && b.Kind == "redact"))
                dc.DrawRectangle(Brushes.Black, null, new Rect(b.R.X * img.PixelWidth, b.R.Y * img.PixelHeight, b.R.Width * img.PixelWidth, b.R.Height * img.PixelHeight));
        }
        var rtb = new RenderTargetBitmap(img.PixelWidth, img.PixelHeight, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(dv);
        var enc = new JpegBitmapEncoder { QualityLevel = 90 };
        enc.Frames.Add(BitmapFrame.Create(rtb));
        using var ms = new MemoryStream(); enc.Save(ms);
        return ms.ToArray();
    }

    static void Write(string dest, List<PageRef> pages, List<Mark> marks, Dictionary<int, byte[]> flat)
    {
        var sources = new Dictionary<string, SharpDoc>(StringComparer.OrdinalIgnoreCase);
        SharpDoc Src(string f) => sources.TryGetValue(f, out var d) ? d : sources[f] = PdfReader.Open(f, PdfDocumentOpenMode.Import);
        var outDoc = new SharpDoc();
        for (var i = 0; i < pages.Count; i++)
        {
            var p = pages[i];
            PdfSharp.Pdf.PdfPage page;
            if (flat.TryGetValue(i, out var jpg))
            {
                page = outDoc.AddPage();
                page.Width = XUnit.FromPoint(p.SizePt.Width); page.Height = XUnit.FromPoint(p.SizePt.Height);
                using var g0 = XGraphics.FromPdfPage(page);
                using var img = XImage.FromStream(new MemoryStream(jpg));
                g0.DrawImage(img, 0, 0, p.SizePt.Width, p.SizePt.Height);
            }
            else page = outDoc.AddPage(Src(p.File).Pages[p.Source]);
            if (p.Rotate != 0) page.Rotate = ((page.Rotate + p.Rotate) % 360 + 360) % 360;
            var mine = marks.Where(m => m.Page == i && !(m is BoxMark { Kind: "redact" })).ToList();
            if (mine.Count == 0) continue;
            using var g = XGraphics.FromPdfPage(page, XGraphicsPdfPageOptions.Append);
            double W = page.Width.Point, H = page.Height.Point;
            if (page.Orientation == PdfSharp.PageOrientation.Landscape && Math.Abs(W - p.SizePt.Width) > 1) (W, H) = (H, W);
            XRect R(Rect r) => new(r.X * W, r.Y * H, r.Width * W, r.Height * H);
            foreach (var m in mine)
            {
                switch (m)
                {
                    case BoxMark b:
                        g.DrawRectangle(new XSolidBrush(XColor.FromArgb(100, b.Color.R, b.Color.G, b.Color.B)), R(b.R));
                        break;
                    case TextMark t:
                        var rr = R(t.R);
                        if (t.Cover is Color c) g.DrawRectangle(new XSolidBrush(XColor.FromArgb(255, c.R, c.G, c.B)), new XRect(rr.X - 0.5, rr.Y - 0.5, rr.Width + 1, rr.Height + 1));
                        var xf = new XFont(t.Font == "Helvetica" ? "Arial" : t.Font, t.Size, (t.Bold ? XFontStyleEx.Bold : XFontStyleEx.Regular) | (t.Italic ? XFontStyleEx.Italic : XFontStyleEx.Regular));
                        var brush = new XSolidBrush(XColor.FromArgb(255, t.Color.R, t.Color.G, t.Color.B));
                        if (t.Baseline is double bl) g.DrawString(t.Text, xf, brush, rr.X + t.Size * 0.08, bl * H, XStringFormats.BaseLineLeft);
                        else g.DrawString(t.Text, xf, brush, rr, XStringFormats.CenterLeft);
                        break;
                    case ImageMark im:
                        using (var x = XImage.FromStream(new MemoryStream(im.Png))) g.DrawImage(x, R(im.R));
                        break;
                    case InkMark k:
                        var pen = new XPen(XColor.FromArgb(255, k.Color.R, k.Color.G, k.Color.B), k.Width) { LineCap = XLineCap.Round, LineJoin = XLineJoin.Round };
                        foreach (var s in k.Strokes.Where(s => s.Count > 1))
                            g.DrawLines(pen, s.Select(q => new XPoint(q.X * W, q.Y * H)).ToArray());
                        break;
                }
            }
        }
        var tmp = dest + ".triage-tmp";
        outDoc.Save(tmp);
        foreach (var d in sources.Values) d.Dispose();
        if (File.Exists(dest)) File.Replace(tmp, dest, null); else File.Move(tmp, dest);
    }
}

/// Draw a signature once; Triage keeps it for next time.
public static class SignaturePad
{
    public static byte[]? Get(Window owner)
    {
        var saved = Store.PathOf("signature.png");
        var w = new Window { Owner = owner, Title = "Your signature", Width = 560, Height = 330, WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg, ResizeMode = ResizeMode.NoResize };
        var ink = new InkCanvas { Background = Brushes.White, Height = 180 };
        ink.DefaultDrawingAttributes.Color = Colors.Black;
        ink.DefaultDrawingAttributes.Width = ink.DefaultDrawingAttributes.Height = 2.6;
        ink.DefaultDrawingAttributes.FitToCurve = true;
        byte[]? result = null;
        byte[] Png()
        {
            var b = ink.Strokes.GetBounds();
            var pad = 8;
            var rtb = new RenderTargetBitmap((int)(b.Width + pad * 2) * 2, (int)(b.Height + pad * 2) * 2, 192, 192, PixelFormats.Pbgra32);
            var dv = new DrawingVisual();
            using (var dc = dv.RenderOpen())
            {
                dc.PushTransform(new TranslateTransform(-b.X + pad, -b.Y + pad));
                ink.Strokes.Draw(dc);
            }
            rtb.Render(dv);
            var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
            using var ms = new MemoryStream(); enc.Save(ms); return ms.ToArray();
        }
        var buttons = Ui.H(8,
            Ui.Btn("Use this", () => { if (ink.Strokes.Count == 0) return; result = Png(); try { File.WriteAllBytes(saved, result); } catch { } w.Close(); }, primary: true),
            Ui.Btn("Clear", () => ink.Strokes.Clear()),
            Ui.Btn("Cancel", w.Close));
        var v = Ui.V(12, Ui.T("Sign with your mouse, pen, or finger.", 13, color: Look.Secondary), new Border { Child = ink, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(8) }, buttons);
        if (File.Exists(saved))
            buttons.Children.Insert(0, Ui.Btn("Use my saved one", () => { result = File.ReadAllBytes(saved); w.Close(); }, primary: true));
        w.Content = new Border { Padding = new Thickness(18), Child = v };
        w.ShowDialog();
        return result;
    }
}

/// PDFsharp needs to be told where fonts live: Windows' own Fonts folder.
public sealed class WinFonts : PdfSharp.Fonts.IFontResolver
{
    static bool installed;
    public static void Install()
    {
        if (installed) return;
        installed = true;
        try { PdfSharp.Fonts.GlobalFontSettings.FontResolver = new WinFonts(); } catch { }
    }

    static readonly Dictionary<string, string[]> Files = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Arial"] = new[] { "arial", "arialbd", "ariali", "arialbi" }, ["Helvetica"] = new[] { "arial", "arialbd", "ariali", "arialbi" },
        ["Times New Roman"] = new[] { "times", "timesbd", "timesi", "timesbi" }, ["Calibri"] = new[] { "calibri", "calibrib", "calibrii", "calibriz" },
        ["Segoe UI"] = new[] { "segoeui", "segoeuib", "segoeuii", "segoeuiz" }, ["Georgia"] = new[] { "georgia", "georgiab", "georgiai", "georgiaz" },
        ["Courier New"] = new[] { "cour", "courbd", "couri", "courbi" }, ["Verdana"] = new[] { "verdana", "verdanab", "verdanai", "verdanaz" },
        ["Tahoma"] = new[] { "tahoma", "tahomabd", "tahoma", "tahomabd" }, ["Cambria"] = new[] { "cambria", "cambriab", "cambriai", "cambriaz" },
    };

    static string Dir => Environment.GetFolderPath(Environment.SpecialFolder.Fonts);

    public PdfSharp.Fonts.FontResolverInfo? ResolveTypeface(string familyName, bool bold, bool italic)
    {
        var i = (bold ? 1 : 0) + (italic ? 2 : 0);
        string? file = null;
        if (Files.TryGetValue(familyName, out var names)) file = names[i];
        else
        {
            var squashed = familyName.Replace(" ", "").ToLowerInvariant();
            var hit = Directory.EnumerateFiles(Dir, "*.ttf").FirstOrDefault(f => System.IO.Path.GetFileNameWithoutExtension(f).ToLowerInvariant().StartsWith(squashed));
            if (hit != null) file = System.IO.Path.GetFileNameWithoutExtension(hit);
        }
        file ??= Files["Arial"][i];
        if (!File.Exists(System.IO.Path.Combine(Dir, file + ".ttf"))) file = "arial";
        return new PdfSharp.Fonts.FontResolverInfo(file);
    }

    public byte[]? GetFont(string faceName) => File.ReadAllBytes(System.IO.Path.Combine(Dir, faceName + ".ttf"));
}
