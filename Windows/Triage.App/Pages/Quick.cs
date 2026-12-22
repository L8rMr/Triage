using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Runtime.InteropServices.WindowsRuntime;

namespace Triage.App;

/// System-wide shortcuts, the same three the Mac has:
/// Alt+Space search from anywhere (⌥Space) · Ctrl+Shift+2 grab text off the screen (⌘⇧2) · Alt+Shift+V clipboard history (⌥⇧V).
public static class Hotkeys
{
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    const uint ALT = 1, CTRL = 2, SHIFT = 4, NOREPEAT = 0x4000;

    static HwndSource? sink;
    static readonly Dictionary<int, Action> actions = new();
    public static readonly List<string> Failed = new();

    public static readonly (int id, string keys, string what, uint mods, uint vk)[] All =
    {
        (1, "Alt+Space", "Search from anywhere", ALT, 0x20),
        (2, "Ctrl+Shift+2", "Grab text from the screen", CTRL | SHIFT, 0x32),
        (3, "Alt+Shift+V", "Clipboard history", ALT | SHIFT, 0x56),
    };

    /// The game overlay's: off until you use it, and the keys are yours to pick. (Not Ctrl+Shift+O: browsers and code editors use it.)
    public static readonly (int id, string keys, string what)[] Own = { (4, "Ctrl+Alt+O", "Show or hide the overlay"), (5, "Ctrl+Alt+P", "Move it to the next spot") };
    public static string KeysOf(int id) => Store.Str("hotkey.keys." + id) is { Length: > 0 } s && Parse(s) != null ? s : Own.First(o => o.id == id).keys;
    public static bool IsOn(int id) => Store.Bool("hotkey." + id, id < 4);

    public static (uint mods, uint vk)? Parse(string keys)
    {
        uint m = 0, vk = 0;
        foreach (var p in keys.Split('+'))
            switch (p)
            {
                case "Ctrl": m |= CTRL; break;
                case "Alt": m |= ALT; break;
                case "Shift": m |= SHIFT; break;
                default:
                    if (p.Length == 1 && char.IsAsciiLetterOrDigit(p[0])) vk = char.ToUpperInvariant(p[0]);
                    else if (p.StartsWith('F') && int.TryParse(p[1..], out var f) && f is >= 1 and <= 24) vk = (uint)(0x70 + f - 1);
                    else return null;
                    break;
            }
        return m == 0 || vk == 0 ? null : (m, vk);
    }

    /// What was pressed, as "Ctrl+Alt+O"; null when it can't be a shortcut.
    public static string? Describe(ModifierKeys m, Key k)
    {
        var name = k is >= Key.A and <= Key.Z ? k.ToString() : k is >= Key.D0 and <= Key.D9 ? k.ToString()[1..] : k is >= Key.F1 and <= Key.F24 ? k.ToString() : null;
        if (name == null || (m & (ModifierKeys.Control | ModifierKeys.Alt | ModifierKeys.Shift)) == 0) return null;
        // Shift and a letter is just a capital letter: it would stop you typing it
        if (m == ModifierKeys.Shift && !name.StartsWith('F')) return null;
        if (m == ModifierKeys.Shift && name == "F") return null;
        return (m.HasFlag(ModifierKeys.Control) ? "Ctrl+" : "") + (m.HasFlag(ModifierKeys.Alt) ? "Alt+" : "") + (m.HasFlag(ModifierKeys.Shift) ? "Shift+" : "") + name;
    }

    /// New keys for one of the overlay's. False (and the old ones stay) when another app has them.
    public static bool Change(int id, string keys)
    {
        var old = KeysOf(id);
        if (sink != null && IsOn(id)) UnregisterHotKey(sink.Handle, id);
        Failed.Remove(old);
        Store.Set("hotkey.keys." + id, keys);
        Store.Set("hotkey." + id, true);
        if (Register(id)) return true;
        Failed.Remove(keys);
        Store.Set("hotkey.keys." + id, old);
        Register(id);
        return false;
    }
    static bool Register(int id)
    {
        if (sink == null || !IsOn(id) || Parse(KeysOf(id)) is not { } k) return true;
        if (RegisterHotKey(sink.Handle, id, k.mods | NOREPEAT, k.vk)) return true;
        if (!Failed.Contains(KeysOf(id))) Failed.Add(KeysOf(id));
        return false;
    }

    public static void Install()
    {
        if (sink != null) return;
        sink = new HwndSource(new HwndSourceParameters("Triage hotkeys") { Width = 0, Height = 0, WindowStyle = 0, ParentWindow = new IntPtr(-3) });   // message-only window
        sink.AddHook((IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled) =>
        {
            if (msg == 0x0312 && actions.TryGetValue(w.ToInt32(), out var a)) { handled = true; a(); }
            return IntPtr.Zero;
        });
        actions[1] = QuickSearch.Toggle;
        actions[2] = () => { if (Pro.Allow("Grab text from the screen")) TextGrab.Start(); };
        actions[3] = () => { if (Pro.Allow("Clipboard history")) ClipPopup.Toggle(); };
        actions[4] = GameOverlay.Toggle;
        actions[5] = GameOverlay.NextSpot;
        foreach (var o in Own) Register(o.id);
        foreach (var (id, keys, _, mods, vk) in All)
            if (Store.Bool("hotkey." + id, true) && !RegisterHotKey(sink.Handle, id, mods | NOREPEAT, vk)) Failed.Add(keys);
    }

    public static void Set(int id, bool on)
    {
        Store.Set("hotkey." + id, on);
        if (sink == null) return;
        if (id >= 4) { UnregisterHotKey(sink.Handle, id); Failed.Remove(KeysOf(id)); Register(id); return; }
        var h = All.First(x => x.id == id);
        UnregisterHotKey(sink.Handle, id);
        Failed.Remove(h.keys);
        if (on && !RegisterHotKey(sink.Handle, id, h.mods | NOREPEAT, h.vk)) Failed.Add(h.keys);
    }
}

/// A floating panel that answers from any app: files, math, money, Triage actions (like the Mac's ⌥Space panel).
public sealed class QuickSearch : Window
{
    static QuickSearch? open;
    readonly TextBox box;
    readonly StackPanel list = new();
    int selected;
    List<(string title, string sub, ImageSource? icon, string symbol, Action run)> rows = new();

    public static void Toggle()
    {
        if (open != null) { open.Close(); return; }
        open = new QuickSearch();
        open.Show();
        open.Activate();
        open.box.Focus();
    }

    QuickSearch()
    {
        WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ResizeMode = ResizeMode.NoResize;
        Topmost = true; ShowInTaskbar = false; Width = 680; SizeToContent = SizeToContent.Height;
        WindowStartupLocation = WindowStartupLocation.Manual;
        var wa = SystemParameters.WorkArea;
        Left = wa.Left + (wa.Width - Width) / 2; Top = wa.Top + wa.Height * 0.22;
        box = new TextBox
        {
            BorderThickness = new Thickness(0), Background = Brushes.Transparent, Foreground = Look.Text, FontSize = 22, FontFamily = Look.Font,
            CaretBrush = Look.Accent, VerticalContentAlignment = VerticalAlignment.Center,
        };
        var hint = Ui.T("Search files, or type “100 usd to eur”, “quit chrome”, “wifi off”…", 22, color: Look.Tertiary).Also(t => { t.IsHitTestVisible = false; t.Margin = new Thickness(3, 0, 0, 0); t.VerticalAlignment = VerticalAlignment.Center; });
        box.TextChanged += (_, _) => { hint.Visibility = box.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed; Engine.Set(box.Text, Shell()); };
        box.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) { Close(); e.Handled = true; }
            else if (e.Key == Key.Down) { Move(1); e.Handled = true; }
            else if (e.Key == Key.Up) { Move(-1); e.Handled = true; }
            else if (e.Key == Key.Enter) { Run(); e.Handled = true; }
        };
        var field = new Grid { Height = 52 };
        field.Children.Add(hint); field.Children.Add(box);
        var top = new DockPanel { Margin = new Thickness(18, 4, 18, 4) };
        var icon = Ui.Icon("magnifyingglass", 20, Look.Accent).Also(i => i.Margin = new Thickness(0, 0, 12, 0));
        DockPanel.SetDock(icon, Dock.Left);
        top.Children.Add(icon); top.Children.Add(field);
        var v = new StackPanel();
        v.Children.Add(top);
        v.Children.Add(new ScrollViewer { Content = list, MaxHeight = 430, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        Content = new Border
        {
            Child = v, Background = Look.Card, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(Math.Max(8, Math.Min(16, Look.Radius + 4))),
            Margin = new Thickness(18), Padding = new Thickness(0, 4, 0, 8),
            Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 30, ShadowDepth = 6, Opacity = 0.45 },
        };
        Engine.Changed += Fill;
        Deactivated += (_, _) => { if (IsLoaded) Close(); };
        Closed += (_, _) => { Engine.Changed -= Fill; open = null; };
        Engine.Set("", Shell());
    }

    static readonly SearchEngine Engine = SearchEngine.Shared;

    static Shell Shell()
    {
        var app = TriageApplication.Current;
        if (app.Main == null) { app.Main = new Shell(); app.Main.Closed += (_, _) => { app.Main = null; Monitor.Showing = false; }; }
        return app.Main;
    }

    static readonly HashSet<string> StaysHidden = new() { "idle", "wifi-on", "wifi-off", "mute", "recycle", "sleep", "vol", "hidden" };

    void Fill()
    {
        rows.Clear();
        if (Engine.Answer != null)
        {
            var a = Engine.Answer;
            rows.Add(("= " + a, Engine.AnswerCaption ?? "Enter copies it", null, "function", () => { Clipboard.SetText(a); }));
        }
        foreach (var c in Engine.Commands)
        {
            var cmd = c;
            rows.Add((c.Title, c.Subtitle.Length > 0 ? c.Subtitle : "Triage action", null, c.Symbol, () =>
            {
                cmd.Run();
                if (!StaysHidden.Contains(cmd.Id) && !cmd.Id.StartsWith("quit-") && !cmd.Id.StartsWith("theme-")) TriageApplication.Current.ShowMain();
            }));
        }
        foreach (var h in Engine.Hits.Take(40))
        {
            var hit = h;
            rows.Add((h.Name, Platform.Tilde(System.IO.Path.GetDirectoryName(h.Path) ?? ""), Thumbs.Icon(h.Path, 32), "doc", () => Platform.Open(hit.Path)));
        }
        selected = Math.Clamp(selected, 0, Math.Max(0, rows.Count - 1));
        Draw();
    }

    void Draw()
    {
        list.Children.Clear();
        if (rows.Count == 0 && box.Text.Length > 0)
            list.Children.Add(Ui.T(Engine.Searching ? "Searching…" : "Nothing found", 13, color: Look.Secondary).Also(t => t.Margin = new Thickness(56, 8, 0, 8)));
        for (var i = 0; i < rows.Count; i++)
        {
            var (title, sub, icon, symbol, _) = rows[i];
            var idx = i;
            UIElement lead = icon != null ? new Image { Source = icon, Width = 26, Height = 26 } : new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(7), Background = Look.Accent, Child = Ui.Icon(symbol, 13, Brushes.White) };
            var r = new Border
            {
                Child = Ui.H(12, lead, Ui.V(1, Ui.T(title, 14, FontWeights.Medium), Ui.T(sub, 11, color: Look.Secondary))),
                Padding = new Thickness(14, 6, 14, 6), Margin = new Thickness(8, 1, 8, 1), CornerRadius = new CornerRadius(9), Cursor = Cursors.Hand,
                Background = i == selected ? Look.B(Look.AccentRGB, 60) : Brushes.Transparent,
            };
            r.MouseLeftButtonUp += (_, _) => { selected = idx; Run(); };
            list.Children.Add(r);
        }
    }

    void Move(int d) { if (rows.Count == 0) return; selected = Math.Clamp(selected + d, 0, rows.Count - 1); Draw(); }

    void Run()
    {
        if (rows.Count == 0) return;
        var run = rows[selected].run;
        Engine.Remember(box.Text);
        Close();
        try { run(); } catch (Exception e) { TriageApplication.Current.Main?.Toast(e.Message); }
    }
}

/// Clipboard history in a little list by the pointer: pick one and it's pasted into the app you were in.
public sealed class ClipPopup : Window
{
    static ClipPopup? open;
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern uint GetDpiForSystem();
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }

    readonly IntPtr previous;
    readonly TextBox filter;
    readonly StackPanel list = new();
    List<Clip> shown = new();
    int selected;

    public static void Toggle()
    {
        if (open != null) { open.Close(); return; }
        open = new ClipPopup();
        open.Show();
        open.Activate();
        open.filter.Focus();
    }

    ClipPopup()
    {
        previous = GetForegroundWindow();
        WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ResizeMode = ResizeMode.NoResize;
        Topmost = true; ShowInTaskbar = false; Width = 420; SizeToContent = SizeToContent.Height;
        WindowStartupLocation = WindowStartupLocation.Manual;
        GetCursorPos(out var p);
        var dpi = GetDpiForSystem() / 96.0;
        var wa = SystemParameters.WorkArea;
        Left = Math.Min(p.X / dpi, wa.Right - Width - 10); Top = Math.Min(p.Y / dpi + 12, wa.Bottom - 480);
        filter = Ui.Field("", "Type to filter · Enter pastes");
        filter.TextChanged += (_, _) => { selected = 0; Fill(); };
        filter.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) { Close(); e.Handled = true; }
            else if (e.Key == Key.Down) { selected = Math.Min(selected + 1, Math.Max(0, shown.Count - 1)); Draw(); e.Handled = true; }
            else if (e.Key == Key.Up) { selected = Math.Max(0, selected - 1); Draw(); e.Handled = true; }
            else if (e.Key == Key.Enter) { Paste(); e.Handled = true; }
            else if (e.Key >= Key.D1 && e.Key <= Key.D9 && (Keyboard.Modifiers & ModifierKeys.Control) != 0) { selected = e.Key - Key.D1; Paste(); e.Handled = true; }
        };
        var v = Ui.V(8, Ui.Row(Ui.T("Clipboard", 13, FontWeights.SemiBold), Ui.T("Alt+Shift+V", 10, color: Look.Tertiary, mono: true)), filter,
            new ScrollViewer { Content = list, MaxHeight = 380, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        Content = new Border
        {
            Child = v, Background = Look.Card, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(Math.Max(8, Math.Min(14, Look.Radius + 2))),
            Padding = new Thickness(12), Margin = new Thickness(14),
            Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 24, ShadowDepth = 4, Opacity = 0.4 },
        };
        Deactivated += (_, _) => { if (IsLoaded) Close(); };
        Closed += (_, _) => open = null;
        Fill();
    }

    void Fill()
    {
        var q = filter.Text;
        shown = ClipboardStore.Shared.Clips.Where(c => q.Length == 0 || c.Text.Contains(q, StringComparison.OrdinalIgnoreCase)).Take(30).ToList();
        Draw();
    }

    void Draw()
    {
        list.Children.Clear();
        if (shown.Count == 0) list.Children.Add(Ui.T("Nothing copied yet", 12, color: Look.Secondary).Also(t => t.Margin = new Thickness(4, 6, 0, 6)));
        for (var i = 0; i < shown.Count; i++)
        {
            var c = shown[i]; var idx = i;
            var text = c.Text.Replace("\r", " ").Replace("\n", " ⏎ ");
            if (text.Length > 140) text = text[..140] + "…";
            var r = new Border
            {
                Child = Ui.Row(Ui.H(8, Ui.T(i < 9 ? $"{i + 1}" : " ", 10, color: Look.Tertiary, mono: true).Also(t => t.Width = 12), Ui.T(text, 12, mono: c.Kind == "code").Also(t => t.MaxWidth = 300)),
                    c.Pinned ? Ui.Icon("pin", 10, Look.Accent) : Ui.T(SearchPage.Ago(c.Date), 9, color: Look.Tertiary)),
                Padding = new Thickness(8, 5, 8, 5), CornerRadius = new CornerRadius(7), Cursor = Cursors.Hand,
                Background = i == selected ? Look.B(Look.AccentRGB, 60) : Brushes.Transparent, ToolTip = c.Text.Length > 140 ? c.Text[..Math.Min(1500, c.Text.Length)] : null,
            };
            r.MouseLeftButtonUp += (_, _) => { selected = idx; Paste(); };
            list.Children.Add(r);
        }
    }

    /// Put it on the clipboard, go back to the app you were in, and press Ctrl+V there.
    void Paste()
    {
        if (selected >= shown.Count) return;
        var text = shown[selected].Text;
        ClipboardStore.Shared.CopyText(text);
        var back = previous;
        Close();
        Task.Run(async () =>
        {
            await Task.Delay(120);
            if (back != IntPtr.Zero) SetForegroundWindow(back);
            await Task.Delay(120);
            Triage.Remote.Desktop.Input.Handle(new JsonArray(new JsonObject { ["k"] = "key", ["key"] = "v", ["mods"] = new JsonArray("ctrl") }));
        });
    }
}

/// Drag a box over anything on screen; the words in it (read on this PC by Windows' own text recognition) land on the clipboard.
public sealed class TextGrab : Window
{
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(POINT p, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hgt, uint flags);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleBitmap(IntPtr dc, int w, int h);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
    [DllImport("gdi32.dll")] static extern bool BitBlt(IntPtr dst, int x, int y, int w, int h, IntPtr src, int sx, int sy, uint rop);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT rcMonitor, rcWork; public int dwFlags; }

    static TextGrab? open;
    readonly BitmapSource shot;
    readonly RECT mon;
    readonly Canvas canvas = new();
    readonly Rectangle box = new() { Stroke = Brushes.White, StrokeThickness = 1.5, StrokeDashArray = new DoubleCollection { 4, 3 }, Fill = new SolidColorBrush(Color.FromArgb(30, 255, 255, 255)) };
    Point? start;

    public static void Start()
    {
        if (open != null) return;
        try { open = new TextGrab(); open.Show(); open.Activate(); }
        catch (Exception e) { open = null; TriageApplication.Current.Main?.Toast("Couldn't grab the screen: " + e.Message); }
    }

    TextGrab()
    {
        GetCursorPos(out var p);
        var mi = new MONITORINFO { cbSize = Marshal.SizeOf<MONITORINFO>() };
        GetMonitorInfo(MonitorFromPoint(p, 2), ref mi);
        mon = mi.rcMonitor;
        shot = Capture(mon.L, mon.T, mon.R - mon.L, mon.B - mon.T);
        WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; Topmost = true; ShowInTaskbar = false; Cursor = Cursors.Cross;
        Background = Brushes.Black;
        var g = new Grid();
        g.Children.Add(new Image { Source = shot, Stretch = Stretch.Fill });
        g.Children.Add(new Border { Background = new SolidColorBrush(Color.FromArgb(90, 0, 0, 0)) });
        g.Children.Add(canvas);
        g.Children.Add(new Border
        {
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 24, 0, 0),
            Background = new SolidColorBrush(Color.FromArgb(200, 20, 20, 20)), CornerRadius = new CornerRadius(14), Padding = new Thickness(14, 6, 14, 7), IsHitTestVisible = false,
            Child = Ui.T("Drag over the text to copy it · Esc to cancel", 13, FontWeights.Medium, Brushes.White),
        });
        Content = g;
        SourceInitialized += (_, _) =>
        {
            var h = new WindowInteropHelper(this).Handle;
            SetWindowPos(h, new IntPtr(-1), mon.L, mon.T, mon.R - mon.L, mon.B - mon.T, 0x0040);   // exactly over that monitor, in pixels
        };
        KeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); };
        MouseLeftButtonDown += (_, e) => { start = e.GetPosition(canvas); canvas.Children.Clear(); canvas.Children.Add(box); box.Width = box.Height = 0; CaptureMouse(); };
        MouseMove += (_, e) =>
        {
            if (start == null) return;
            var r = new Rect(start.Value, e.GetPosition(canvas));
            Canvas.SetLeft(box, r.X); Canvas.SetTop(box, r.Y); box.Width = r.Width; box.Height = r.Height;
        };
        MouseLeftButtonUp += async (_, e) =>
        {
            ReleaseMouseCapture();
            if (start == null) return;
            var r = new Rect(start.Value, e.GetPosition(canvas));
            start = null;
            if (r.Width < 6 || r.Height < 6) return;
            var sx = shot.PixelWidth / canvas.ActualWidth; var sy = shot.PixelHeight / canvas.ActualHeight;
            var crop = new CroppedBitmap(shot, new Int32Rect((int)(r.X * sx), (int)(r.Y * sy), Math.Max(1, (int)(r.Width * sx)), Math.Max(1, (int)(r.Height * sy))));
            Close();
            await Recognize(crop);
        };
        Closed += (_, _) => open = null;
    }

    static BitmapSource Capture(int x, int y, int w, int h)
    {
        var screen = GetDC(IntPtr.Zero);
        var mem = CreateCompatibleDC(screen);
        var bmp = CreateCompatibleBitmap(screen, w, h);
        var old = SelectObject(mem, bmp);
        try
        {
            BitBlt(mem, 0, 0, w, h, screen, x, y, 0x00CC0020 | 0x40000000);
            SelectObject(mem, old);
            var src = Imaging.CreateBitmapSourceFromHBitmap(bmp, IntPtr.Zero, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            src.Freeze();
            return src;
        }
        finally { DeleteObject(bmp); DeleteDC(mem); ReleaseDC(IntPtr.Zero, screen); }
    }

    /// Windows' built-in OCR (the languages you have installed, Russian included if it's one of them).
    static async Task Recognize(BitmapSource img)
    {
        var main = TriageApplication.Current.Main;
        try
        {
            // OCR reads small text better a little bigger
            BitmapSource src = img.PixelHeight < 60 ? new TransformedBitmap(img, new ScaleTransform(2, 2)) : img;
            var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(src));
            using var ms = new MemoryStream(); enc.Save(ms);
            using var ras = new Windows.Storage.Streams.InMemoryRandomAccessStream();
            await ras.WriteAsync(ms.ToArray().AsBuffer());
            ras.Seek(0);
            var dec = await Windows.Graphics.Imaging.BitmapDecoder.CreateAsync(ras);
            using var sb = await dec.GetSoftwareBitmapAsync(Windows.Graphics.Imaging.BitmapPixelFormat.Bgra8, Windows.Graphics.Imaging.BitmapAlphaMode.Premultiplied);
            var engine = Windows.Media.Ocr.OcrEngine.TryCreateFromUserProfileLanguages() ?? throw new Exception("Windows has no text-recognition language installed");
            var result = await engine.RecognizeAsync(sb);
            var text = string.Join(Environment.NewLine, result.Lines.Select(l => l.Text)).Trim();
            if (text.Length == 0) { Note("No text found there"); return; }
            ClipboardStore.Shared.CopyText(text);
            Note($"Copied {text.Split(Environment.NewLine).Length} line{(text.Contains(Environment.NewLine) ? "s" : "")}: “{(text.Length > 60 ? text[..60] + "…" : text)}”");
        }
        catch (Exception e) { Note("Couldn't read text: " + e.Message); }

        void Note(string s)
        {
            if (main != null && main.IsVisible) main.Toast(s);
            else Tray.Balloon("Triage", s);
        }
    }
}
