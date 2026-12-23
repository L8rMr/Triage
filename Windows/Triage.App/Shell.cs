using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Shell;
using System.Windows.Threading;

namespace Triage.App;

/// Every tool, same ids, names and order as the Mac.
public sealed record ToolDef(string Id, string Title, string Symbol, string Blurb, string Category);

public static class Tools
{
    public static readonly ToolDef[] All =
    {
        new("clean", "Free Up Space", "externaldrive.badge.minus", "Ten cleanup suggestions, safe ones in one click, all undoable.", "Make room"),
        new("tidy", "Tidy Downloads", "tray.and.arrow.down", "Sort loose downloads into folders by kind, with column filters.", "Make room"),
        new("clipboard", "Clipboard", "doc.on.clipboard", $"Clipboard history, pinned clips, and anything you copy on your {Phone.Word}.", "Everyday"),
        new("pdf", "PDF Editor", "doc.richtext", "Edit text in place, add text and images, sign, redact, highlight, and reorder pages.", "Everyday"),
        new("converter", "Converter", "arrow.triangle.2.circlepath", "Images, audio, and video, converted in bulk.", "Everyday"),
        new("rename", "Batch Rename", "character.cursor.ibeam", "Rename hundreds of files with patterns, numbering, and find & replace.", "Everyday"),
        new("autopilot", "Folder Autopilot", "wand.and.stars", "Rules that tidy folders on their own, like Hazel.", "Everyday"),
        new("diskmap", "Disk Map", "square.grid.3x3.square", "See what's eating your disk as a map you can click into.", "Make room"),
        new("diskhealth", "Drive Health", "stethoscope", "Health status, SSD wear, hours in use, temperature, errors, and a disk check.", "Fix a slow PC"),
        new("duplicates", "Duplicate Finder", "doc.on.doc", "Find files that are truly identical and keep just one.", "Make room"),
        new("forgotten", "Forgotten Files", "clock.badge.questionmark", "Big files you haven't opened in a long time.", "Make room"),
        new("uninstaller", "App Uninstaller", "trash.square", "Remove apps along with the files they leave behind.", "Make room"),
        new("startup", "Startup Items", "power", "Everything that launches at sign-in or runs hidden in the background.", "Fix a slow PC"),
        new("network", "Network by App", "network", "Which apps are uploading and downloading right now.", "Fix a slow PC"),
        new("ports", "Dev Servers & Ports", "server.rack", "Local servers, open ports, and Docker containers, with one-click stop.", "Fix a slow PC"),
        new("history", "Health History", "chart.xyaxis.line", "Your PC's heart rate over days, spikes, report card, and alerts.", "Fix a slow PC"),
        new("sensors", "GPU, Fans, and Sensors", "cpu", "How hard the graphics chip is working and for which app, fan speeds, and temperatures.", "Fix a slow PC"),
        new("alerts", "Alerts", "bell", "Pick what to watch, like heat or a busy processor, and hear about it here and on every phone.", "Fix a slow PC"),
        new("crashes", "Crash History", "exclamationmark.triangle", "What crashed or froze, when, and why, in plain words.", "Fix a slow PC"),
        new("browsers", "Browser Cleanup", "globe", "Clear cache and cookies browser by browser, and see which extensions can read every site.", "Make room"),
        new("overlay", "Game Overlay", "gamecontroller", "FPS, temperatures, and more over your game. Pick what it shows, where it sits, and the shortcut.", "Everyday"),
        new("privacy", "Camera and Mic", "video", "Which app has your camera or mic on right now, and which ones had it before.", "Everyday"),
        new("wifi", "Wi-Fi", "wifi", "Your current network, signal, and speed. Switch networks in a tap.", "Everyday"),
        new("sound", "Sound Mixer", "slider.vertical.3", "A volume slider for every app playing sound, plus output device.", "Everyday"),
    };

    public static readonly string[] Categories = { "Fix a slow PC", "Make room", "Everyday" };

    public static ToolDef? Find(string id) => All.FirstOrDefault(t => t.Id == id);

    public static string Route(ToolDef t) => t.Id == "clean" ? "clean" : "tool:" + t.Id;

    /// Favorites (pinned tools): the same setting and default as the Mac.
    public static List<string> Favorites
    {
        get => (Store.Str("utilities.pinned") ?? "clean,tidy,clipboard,pdf").Split(',', StringSplitOptions.RemoveEmptyEntries).Where(x => Find(x) != null).ToList();
        set => Store.Set("utilities.pinned", string.Join(",", value.Distinct()));
    }

    public static void Pin(string id, bool on)
    {
        var f = Favorites;
        if (on && !f.Contains(id)) f.Add(id);
        if (!on) f.Remove(id);
        Favorites = f;
    }
}

/// The main window: theme title bar, header (back/forward, search, heart pill), rail, page.
public sealed class Shell : Window
{
    string route = "home";
    readonly List<string> back = new(), forward = new();
    readonly Dictionary<string, PageBase> pages = new();
    readonly Grid toastLayer = new() { IsHitTestVisible = true };
    Border host = new();
    public SearchBox? HeaderSearch;

    public string Route => route;

    public Shell()
    {
        Title = "Triage";
        Width = Store.Dbl("window.w", 1280); Height = Store.Dbl("window.h", 820);
        MinWidth = 900; MinHeight = 600;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Icon = new System.Windows.Media.Imaging.BitmapImage(new Uri("pack://application:,,,/Assets/Triage.ico"));
        WindowChrome.SetWindowChrome(this, new WindowChrome
        {
            CaptionHeight = 0, ResizeBorderThickness = new Thickness(6), GlassFrameThickness = new Thickness(0),
            CornerRadius = new CornerRadius(0), UseAeroCaptionButtons = false,
        });
        SizeChanged += (_, e) => { if (WindowState == WindowState.Normal) { Store.Set("window.w", e.NewSize.Width); Store.Set("window.h", e.NewSize.Height); } };
        Look.Changed += Rebuild;
        Closed += (_, _) => Look.Changed -= Rebuild;
        PreviewMouseDown += (_, e) =>
        {
            if (e.ChangedButton == MouseButton.XButton1) { GoBack(); e.Handled = true; }
            if (e.ChangedButton == MouseButton.XButton2) { GoForward(); e.Handled = true; }
        };
        PreviewKeyDown += Keys;
        StateChanged += (_, _) => Rebuild();
        Activated += (_, _) => Monitor.Showing = true;
        route = Store.Str("pending.route") ?? "home";
        Rebuild();
        beat = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
        beat.Tick += (_, _) => { UpdatePill(); RailBadges(); };
        beat.Start();
        Closed += (_, _) => beat.Stop();
        if (!Store.Bool("tour.seen")) Dispatcher.BeginInvoke(() => Tour.Start(this), DispatcherPriority.ApplicationIdle);
    }

    void Keys(object s, KeyEventArgs e)
    {
        var ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0;
        var alt = (Keyboard.Modifiers & ModifierKeys.Alt) != 0;
        if (ctrl && e.Key == Key.F || ctrl && e.Key == Key.K) { HeaderSearch?.FocusBox(); e.Handled = true; }
        else if (alt && e.SystemKey == Key.Left || ctrl && e.Key == Key.OemOpenBrackets) { GoBack(); e.Handled = true; }
        else if (alt && e.SystemKey == Key.Right || ctrl && e.Key == Key.OemCloseBrackets) { GoForward(); e.Handled = true; }
        else if (ctrl && e.Key == Key.OemComma) { Go("settings"); e.Handled = true; }
        else if (e.Key == Key.F1) { Help.Show(this); e.Handled = true; }
        else if (ctrl && e.Key >= Key.D1 && e.Key <= Key.D6)
        {
            var r = new[] { "home", "heart", "files", "clean", "apps", "utilities" }[e.Key - Key.D1];
            Go(r); e.Handled = true;
        }
    }

    // MARK: Navigation

    public bool CanGoBack => back.Count > 0;
    public bool CanGoForward => forward.Count > 0;

    public void Go(string r)
    {
        if (r == route) { pages.GetValueOrDefault(PageKey(r))?.Reopen(r); return; }
        back.Add(route);
        if (back.Count > 50) back.RemoveAt(0);
        forward.Clear();
        Show(r);
    }

    public void GoBack() { if (back.Count == 0) return; forward.Add(route); var r = back[^1]; back.RemoveAt(back.Count - 1); Show(r); }
    public void GoForward() { if (forward.Count == 0) return; back.Add(route); var r = forward[^1]; forward.RemoveAt(forward.Count - 1); Show(r); }

    static string PageKey(string r) => r.StartsWith("place:") || r.StartsWith("phone:") ? "files" : r.StartsWith("settings") ? "settings" : r;

    void Show(string r)
    {
        route = r;
        Store.Set("pending.route", r.StartsWith("tool:") || r is "home" or "heart" or "apps" or "files" or "clean" or "utilities" ? r : "home");
        SwapPage();
    }

    readonly Border railHost = new();
    Button? backBtn, fwdBtn;

    /// Navigation: only the rail highlight, the arrows and the page change; the header (and what you typed) stays.
    void SwapPage()
    {
        railHost.Child = Rail();
        if (backBtn != null) backBtn.IsEnabled = CanGoBack;
        if (fwdBtn != null) fwdBtn.IsEnabled = CanGoForward;
        var page = PageFor(route);
        foreach (var p in pages.Values) if (p.Parent is Decorator d && d != host) d.Child = null;
        if (page.Parent is Decorator old && old != host) old.Child = null;
        host.Child = page;
    }

    PageBase PageFor(string r)
    {
        var k = PageKey(r);
        if (k.StartsWith("pro:")) return new LockedPage(this, k[4..]);
        if (k.StartsWith("tool:") && Pro.Locks(k[5..]) is { } locked) return new LockedPage(this, locked);
        if (!pages.TryGetValue(k, out var p))
        {
            p = k switch
            {
                "home" => new HomePage(this),
                "heart" => new HeartPage(this),
                "apps" => new AppsPage(this),
                "files" => new FilesPage(this),
                "clean" => new CleanPage(this),
                "utilities" => new ToolsHub(this),
                "search" => new SearchPage(this),
                "settings" => new SettingsPage(this),
                _ when k.StartsWith("tool:") => ToolPages.Make(k[5..], this),
                _ => new HomePage(this),
            };
            pages[k] = p;
        }
        p.Reopen(r);
        return p;
    }

    /// Rebuild everything (theme changes, navigation). Pages keep their own state.
    public void Rebuild()
    {
        Scrollbars.Apply();
        Background = Look.Bg;
        FontFamily = Look.Font;
        Foreground = Look.Text;
        TextOptions.SetTextFormattingMode(this, Look.Theme.Id is "phosphor" or "mac1bit" ? TextFormattingMode.Display : TextFormattingMode.Ideal);
        var root = new DockPanel { Background = Look.Bg };
        var bar = TitleBar.Make(this);
        DockPanel.SetDock(bar, Dock.Top);
        root.Children.Add(bar);
        DockPanel.SetDock(railHost, Dock.Left);
        if (railHost.Parent is Panel rp) rp.Children.Remove(railHost);
        root.Children.Add(railHost);
        var header = Header();
        DockPanel.SetDock(header, Dock.Top);
        root.Children.Add(header);

        host.Child = null;
        host = new Border { Background = Backdrop() };
        root.Children.Add(host);
        SwapPage();

        var outer = new Grid();
        outer.Children.Add(root);
        if (toastLayer.Parent is Panel tp) tp.Children.Remove(toastLayer);
        outer.Children.Add(toastLayer);
        if (Look.Theme.Backdrop == Triage.Backdrop.Scanlines)
            outer.Children.Add(new Rectangle { Fill = Scanlines(), IsHitTestVisible = false, Opacity = 0.35 });
        var frame = new Border
        {
            Child = outer,
            BorderBrush = Look.Theme.Chrome switch { Chrome.Win95 => Look.B(0xDFDFDF), Chrome.Mac1Bit => Brushes.Black, Chrome.XP => Look.B(0x0831D9), _ => Look.Stroke },
            BorderThickness = new Thickness(WindowState == WindowState.Maximized ? 0 : Look.Theme.Chrome is Chrome.Win95 or Chrome.XP ? 3 : 1),
            Margin = WindowState == WindowState.Maximized ? new Thickness(7) : new Thickness(0),
        };
        Content = frame;
    }

    static Brush Scanlines()
    {
        var g = new DrawingGroup();
        g.Children.Add(new GeometryDrawing(Brushes.Transparent, null, new RectangleGeometry(new Rect(0, 0, 1, 3))));
        g.Children.Add(new GeometryDrawing(Look.B(0x000000, 160), null, new RectangleGeometry(new Rect(0, 2, 1, 1))));
        return new DrawingBrush(g) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 4, 3), ViewportUnits = BrushMappingMode.Absolute, Stretch = Stretch.None };
    }

    static Brush Backdrop()
    {
        if (Look.Theme.Backdrop != Triage.Backdrop.Pinstripe) return Look.Bg;
        var g = new DrawingGroup();
        g.Children.Add(new GeometryDrawing(Look.B(0xECECEC), null, new RectangleGeometry(new Rect(0, 0, 1, 4))));
        g.Children.Add(new GeometryDrawing(Look.B(0xE2E2E2), null, new RectangleGeometry(new Rect(0, 0, 1, 2))));
        return new DrawingBrush(g) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 4, 4), ViewportUnits = BrushMappingMode.Absolute };
    }

    // MARK: Header (same as the Mac's WorkbenchHeader)

    UIElement Header()
    {
        var bar = new DockPanel { Height = 52 * Look.Density, Margin = new Thickness(14, 0, 16, 0), LastChildFill = true };
        var nav = new Border
        {
            Background = Look.Faint, CornerRadius = new CornerRadius(20), Padding = new Thickness(2), VerticalAlignment = VerticalAlignment.Center,
            Child = Ui.H(2,
                backBtn = Ui.IconBtn("chevron.left", GoBack, "Back (Alt+←)", 11).Also(b => b.IsEnabled = CanGoBack),
                fwdBtn = Ui.IconBtn("chevron.right", GoForward, "Forward (Alt+→)", 11).Also(b => b.IsEnabled = CanGoForward)),
        };
        DockPanel.SetDock(nav, Dock.Left);
        bar.Children.Add(nav);

        var help = Ui.IconBtn("questionmark.circle", () => Help.Show(this), "Help (F1)", 15);
        help.VerticalAlignment = VerticalAlignment.Center;
        help.Margin = new Thickness(10, 0, 0, 0);
        DockPanel.SetDock(help, Dock.Right);
        bar.Children.Add(help);

        pulse = new PulseLine(Vitals.Bpm, Vitals.HeartColor) { Width = 56, Height = 18 };
        pillText = Ui.T("", 13, FontWeights.SemiBold, mono: true);
        pillStatus = Ui.T("", 11);
        pill = new Border
        {
            BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(17), Padding = new Thickness(12, 0, 12, 0), Height = 34,
            Cursor = Cursors.Hand, ToolTip = "Your PC's heart rate. Click for the full monitor.", VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(8, 0, 0, 0), Child = Ui.H(8, pulse, pillText, pillStatus),
        };
        pill.MouseLeftButtonUp += (_, _) => Go("heart");
        UpdatePill();
        DockPanel.SetDock(pill, Dock.Right);
        bar.Children.Add(pill);

        HeaderSearch = new SearchBox(this, "Search for files or tasks", 14) { Width = 620, Height = 36 * Look.Density, Margin = new Thickness(12, 0, 8, 0) };
        // the ? beside it shows what you can type (and runs an example when you click it)
        bar.Children.Add(new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Left,
            Children = { HeaderSearch, SearchHelp.Button(this, HeaderSearch) } });

        return new Border { Child = bar, BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 0, 1) };
    }

    PulseLine? pulse;
    TextBlock? pillText, pillStatus;
    Border? pill;
    DispatcherTimer? beat;

    void UpdatePill()
    {
        if (pill == null) return;
        var c = Vitals.HeartColor;
        pill.Background = Look.B(Color.FromArgb(30, c.R, c.G, c.B));
        pill.BorderBrush = Look.B(Color.FromArgb(76, c.R, c.G, c.B));
        pulse!.Bpm = Vitals.Bpm; pulse.Color = c;
        pillText!.Text = $"{Math.Round(Vitals.Bpm)} bpm"; pillText.Foreground = Look.B(c);
        pillStatus!.Text = Vitals.Heart?.Status ?? ""; pillStatus.Foreground = Look.B(Color.FromArgb(217, c.R, c.G, c.B));
    }

    // MARK: Rail (same items as the Mac's WorkbenchRail)

    static readonly (string id, string label, string symbol, string route)[] RailItems =
    {
        ("home", "Home", "house.fill", "home"), ("heart", "Heart", "heart.fill", "heart"), ("files", "Files", "folder.fill", "files"),
        ("space", "Free Up Space", "internaldrive.fill", "clean"), ("apps", "Apps", "square.grid.2x2.fill", "apps"), ("tools", "Tools", "wrench.and.screwdriver", "utilities"),
    };

    bool IsOn(string r)
    {
        var cur = route;
        if (r == "files") return cur == "files" || cur.StartsWith("place:") || cur.StartsWith("phone:");
        if (r == "clean") return cur == "clean" || cur == "tool:tidy" && !Tools.Favorites.Contains("tidy");
        if (r == "utilities") return cur == "utilities" || cur.StartsWith("tool:") && !Tools.Favorites.Contains(cur[5..]);
        return cur == r;
    }

    /// The left bar grows with Text size (never shrinks below 100%), so its labels stay as big as the rest of the app
    /// instead of being squeezed to fit a fixed width.
    static double RailScale => Math.Max(1, Look.Scale);

    UIElement RailButton(string label, string symbol, bool on, Action click, string? tip = null, UIElement? badge = null)
    {
        var k = Look.Density * RailScale;
        var g = new Grid { Width = 64 * k, Height = 56 * k };
        g.Children.Add(new Border
        {
            Background = on ? Look.Selection : Brushes.Transparent, CornerRadius = new CornerRadius(Math.Min(14, Look.Radius + 4)),
        });
        var fg = on ? Look.SelectionText : Look.Secondary;
        var name = new Viewbox { StretchDirection = StretchDirection.DownOnly, MaxWidth = 60 * k, Child = Ui.T(label, 10, FontWeights.Medium, fg).Also(t => t.TextTrimming = TextTrimming.None) };
        g.Children.Add(Ui.V(4, Ui.Icon(symbol, 18 * RailScale, fg), name.Also(t => t.HorizontalAlignment = HorizontalAlignment.Center))
            .Also(s => { s.VerticalAlignment = VerticalAlignment.Center; s.HorizontalAlignment = HorizontalAlignment.Center; }));
        if (badge != null) g.Children.Add(badge);
        var b = new Border { Child = g, Background = Brushes.Transparent, ToolTip = tip ?? label, Cursor = Cursors.Hand };
        b.MouseLeftButtonUp += (_, _) => click();
        b.MouseEnter += (_, _) => { if (!on) ((Border)g.Children[0]).Background = Look.Faint; };
        b.MouseLeave += (_, _) => { if (!on) ((Border)g.Children[0]).Background = Brushes.Transparent; };
        return b;
    }

    UIElement Rail()
    {
        var stack = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center };
        foreach (var (id, label, symbol, r) in RailItems.Where(x => x.id == "home" || HomePage.Shown("rail." + x.id)))
        {
            UIElement? badge = null;
            var snap = Vitals.Snap;
            if (id == "heart" && (Vitals.Heart?.Stress ?? 0) >= 0.65 || id == "space" && snap.DiskTotal > 0 && (double)snap.DiskFree / snap.DiskTotal < 0.12)
                badge = new Ellipse { Width = 9, Height = 9, Fill = id == "heart" ? Look.Warn : Look.Heat, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 8, 10, 0) };
            var item = RailButton(label, symbol, IsOn(r), () => Go(r), badge: badge);
            var menu = new ContextMenu();
            menu.Items.Add(Menu($"Open {label}", () => Go(r)));
            ((FrameworkElement)item).ContextMenu = menu;
            ((FrameworkElement)item).Margin = new Thickness(0, 0, 0, 4);
            stack.Children.Add(item);
        }
        var favs = Tools.Favorites.Where(f => f != "clean").Select(Tools.Find).Where(t => t != null).ToList();
        if (favs.Count > 0) stack.Children.Add(new Rectangle { Width = 36 * RailScale, Height = 1, Fill = Look.Stroke, Margin = new Thickness(0, 6, 0, 10) });
        foreach (var t in favs)
        {
            var r = Tools.Route(t!);
            var item = (FrameworkElement)RailButton(t!.Title, t.Symbol, route == r, () => Go(r), $"{t.Title} · right-click to remove");
            var menu = new ContextMenu();
            menu.Items.Add(Menu($"Open {t.Title}", () => Go(r)));
            menu.Items.Add(Menu("Remove from Favorites", () => { Tools.Pin(t.Id, false); Rebuild(); }));
            item.ContextMenu = menu;
            item.Margin = new Thickness(0, 0, 0, 4);
            stack.Children.Add(item);
        }
        var scroll = new ScrollViewer { Content = stack, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden };
        var dock = new DockPanel { Width = 84 * Look.Density * RailScale, Margin = new Thickness(0, 12, 0, 12) };
        var gear = RailButton("", "gearshape", route.StartsWith("settings"), () => Go("settings"), "Settings (Ctrl+,)");
        ((FrameworkElement)gear).Height = 44 * RailScale;
        DockPanel.SetDock(gear, Dock.Bottom);
        dock.Children.Add(gear);
        dock.Children.Add(scroll);
        return new Border { Child = dock, Background = Look.Sidebar, BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0) };
    }

    string badgeKey = "";
    void RailBadges()
    {
        var s = Vitals.Snap;
        var k = $"{(Vitals.Heart?.Stress ?? 0) >= 0.65}{s.DiskTotal > 0 && (double)s.DiskFree / s.DiskTotal < 0.12}";
        if (k == badgeKey) return;
        badgeKey = k;
        railHost.Child = Rail();
    }

    public static MenuItem Menu(string title, Action a) { var m = new MenuItem { Header = title }; m.Click += (_, _) => a(); return m; }

    // MARK: Toasts (undo)

    public void Toast(string message, Action? undo = null, double seconds = 6)
    {
        var bar = new Border
        {
            Background = Look.Dark ? Look.B(0x22272E) : Look.B(0x1D1D1F), CornerRadius = new CornerRadius(12), Padding = new Thickness(16, 10, 10, 10),
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 22),
            Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 18, ShadowDepth = 3, Opacity = 0.35 },
        };
        var row = Ui.H(14, Ui.T(message, 13, FontWeights.Medium, Brushes.White));
        if (undo != null)
            row.Children.Add(Ui.Btn("Undo", () => { try { undo(); } catch { } toastLayer.Children.Remove(bar); }, primary: true, small: true));
        row.Children.Add(Ui.IconBtn("xmark", () => toastLayer.Children.Remove(bar), "Dismiss", 10));
        bar.Child = row;
        toastLayer.Children.Clear();
        toastLayer.Children.Add(bar);
        bar.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(180)));
        var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) };
        t.Tick += (_, _) => { t.Stop(); toastLayer.Children.Remove(bar); };
        t.Start();
    }
}

/// Every page: built in code, kept alive between visits so scroll position and choices stay put.
public abstract class PageBase : Border
{
    protected readonly Shell Shell;
    // A look change (theme, mode, accent, text size) rebuilds every page: keep each where it was scrolled to, so picking
    // themes in Settings doesn't jump back to the top after every click.
    protected PageBase(Shell shell) { Shell = shell; Look.Changed += RenderKeepingScroll; Loaded += (_, _) => { if (Child == null) Render(); }; }

    /// Redraw in place: live updates (a phone connecting, the log growing) shouldn't throw you back to the top.
    protected void RenderKeepingScroll()
    {
        var before = Scrollers(this).Select(v => v.VerticalOffset).ToList();
        Render();
        if (before.All(o => o <= 0)) return;
        // after layout, or the new scroll area has no height yet to scroll into
        Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, () =>
        {
            var now = Scrollers(this).ToList();
            for (var i = 0; i < Math.Min(now.Count, before.Count); i++) now[i].ScrollToVerticalOffset(before[i]);
        });
    }

    static IEnumerable<ScrollViewer> Scrollers(DependencyObject root)
    {
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(root); i++)
        {
            var c = VisualTreeHelper.GetChild(root, i);
            if (c is ScrollViewer sv) { yield return sv; continue; }
            foreach (var x in Scrollers(c)) yield return x;
        }
    }

    /// Called whenever the page is shown (with the full route, e.g. "settings:iphone").
    public virtual void Reopen(string route) { }

    protected abstract UIElement Build();

    public void Render()
    {
        try { Child = Build(); }
        catch (Exception e) { Child = Ui.Scroll(Ui.T("Something went wrong drawing this page: " + e.Message, 13, color: Look.Warn, wrap: true)); }
    }

    /// Run work off the UI thread, then come back with the result.
    protected void Work<T>(Func<T> job, Action<T> done)
    {
        System.Threading.Tasks.Task.Run(() =>
        {
            T r;
            try { r = job(); }
            catch (Exception e) { Dispatcher.BeginInvoke(() => Shell.Toast(e.Message)); return; }
            Dispatcher.BeginInvoke(() => done(r));
        });
    }

    protected void Work(Action job, Action? done = null) => Work(() => { job(); return 0; }, _ => done?.Invoke());
}

/// Title bars in each theme's own style (the Mac app draws these too). Native-looking themes get Windows caption buttons.
public static class TitleBar
{
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool ReleaseCapture();

    public static UIElement Make(Shell w)
    {
        var th = Look.Theme;
        var chrome = th.Chrome;
        double h = chrome switch { Chrome.Win95 => 26, Chrome.XP => 30, Chrome.Mac1Bit => 22, Chrome.Gnome => 38, _ => 32 };
        Brush bg = chrome switch
        {
            Chrome.Win95 => new LinearGradientBrush(Look.C(0x000080), Look.C(0x1084D0), 0),
            Chrome.XP => new LinearGradientBrush(new GradientStopCollection { new(Look.C(0x0A246A), 0), new(Look.C(0x3D95FF), 0.12), new(Look.C(0x0058EE), 0.5), new(Look.C(0x0A3FBF), 1) }, 90),
            Chrome.Aqua => new LinearGradientBrush(Look.C(0xEDEDED), Look.C(0xC9C9C9), 90),
            Chrome.Mac1Bit => Stripes(),
            Chrome.Gnome => Look.B(0xEBEBEB),
            Chrome.Terminal => Look.B(0x041004),
            Chrome.Braun => Look.B(0xE3DFD5),
            _ => Look.Sidebar,
        };
        var titleColor = chrome is Chrome.Win95 or Chrome.XP ? Brushes.White : chrome == Chrome.Terminal ? Look.Accent : Look.Secondary;
        var title = Ui.T(chrome == Chrome.Terminal ? "> TRIAGE_" : "Triage", chrome == Chrome.XP ? 13 : 12, chrome is Chrome.Win95 or Chrome.XP or Chrome.Mac1Bit ? FontWeights.Bold : FontWeights.SemiBold, titleColor);
        var grid = new Grid { Height = h, Background = bg };
        var macStyle = chrome is Chrome.Aqua or Chrome.Mac1Bit or Chrome.Braun or Chrome.Terminal;
        if (chrome == Chrome.Mac1Bit)
            title = Ui.T("TRIAGE", 11, FontWeights.Normal, Brushes.Black).Also(t => { t.Background = Brushes.White; t.Padding = new Thickness(8, 0, 8, 0); t.FontFamily = new FontFamily(new Uri("pack://application:,,,/"), "./Assets/Fonts/#Silkscreen"); });
        title.HorizontalAlignment = macStyle || chrome == Chrome.Gnome ? HorizontalAlignment.Center : HorizontalAlignment.Left;
        title.VerticalAlignment = VerticalAlignment.Center;
        title.Margin = new Thickness(macStyle || chrome == Chrome.Gnome ? 0 : 12, 0, 0, 0);
        var drag = new Border { Background = Brushes.Transparent };
        drag.MouseLeftButtonDown += (_, e) =>
        {
            if (e.ClickCount == 2) { w.WindowState = w.WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized; return; }
            // Hand the drag to Windows as if it started on a real title bar: dragging a full-screen window pulls it back to
            // its normal size under the pointer, and Snap (edges, corners, shake) works. DragMove does neither when maximized.
            var hwnd = new System.Windows.Interop.WindowInteropHelper(w).Handle;
            if (hwnd != IntPtr.Zero) { ReleaseCapture(); SendMessage(hwnd, 0x00A1, (IntPtr)2, IntPtr.Zero); }     // WM_NCLBUTTONDOWN, HTCAPTION
            else try { w.DragMove(); } catch { }
        };
        grid.Children.Add(drag);
        if (chrome is not (Chrome.Triage or Chrome.Apple or Chrome.Win11))
        {
            title.IsHitTestVisible = false;
            grid.Children.Add(title);
        }
        else
        {
            var row = Ui.H(8, new System.Windows.Controls.Image { Source = new System.Windows.Media.Imaging.BitmapImage(new Uri("pack://application:,,,/Assets/Triage.ico")), Width = 16, Height = 16 }, title);
            row.IsHitTestVisible = false;
            row.Margin = new Thickness(12, 0, 0, 0);
            grid.Children.Add(row);
        }
        var buttons = macStyle ? MacButtons(w, chrome) : WinButtons(w, chrome, h);
        grid.Children.Add(buttons);
        return new Border
        {
            Child = grid,
            BorderBrush = chrome == Chrome.Mac1Bit ? Brushes.Black : chrome == Chrome.Terminal ? Look.Accent : Look.Stroke,
            BorderThickness = new Thickness(0, 0, 0, chrome is Chrome.Win95 or Chrome.XP ? 0 : 1),
        };
    }

    static Brush Stripes()
    {
        var g = new DrawingGroup();
        g.Children.Add(new GeometryDrawing(Brushes.White, null, new RectangleGeometry(new Rect(0, 0, 1, 2))));
        g.Children.Add(new GeometryDrawing(Brushes.Black, null, new RectangleGeometry(new Rect(0, 0, 1, 1))));
        return new DrawingBrush(g) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 2, 2), ViewportUnits = BrushMappingMode.Absolute };
    }

    static UIElement MacButtons(Shell w, Chrome chrome)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(12, 0, 0, 0) };
        if (chrome == Chrome.Mac1Bit)
        {
            var box = new Border { Width = 13, Height = 13, Background = Brushes.White, BorderBrush = Brushes.Black, BorderThickness = new Thickness(1.5), Cursor = Cursors.Hand, ToolTip = "Close" };
            box.MouseLeftButtonUp += (_, _) => w.Close();
            p.Children.Add(box);
            return p;
        }
        if (chrome == Chrome.Terminal)
        {
            foreach (var (t, a) in new (string, Action)[] { ("[x]", w.Close), ("[_]", () => w.WindowState = WindowState.Minimized), ("[+]", () => Toggle(w)) })
            {
                var b = Ui.T(t, 15, color: Look.Accent, mono: true).Also(x => { x.Cursor = Cursors.Hand; x.Margin = new Thickness(0, 0, 8, 0); });
                b.MouseLeftButtonUp += (_, _) => a();
                p.Children.Add(b);
            }
            return p;
        }
        var colors = chrome == Chrome.Braun ? new uint[] { 0xF25C05, 0x2B2B2B, 0x8A8A8A } : new uint[] { 0xFF5F57, 0xFEBC2E, 0x28C840 };
        var acts = new Action[] { w.Close, () => w.WindowState = WindowState.Minimized, () => Toggle(w) };
        var tips = new[] { "Close", "Minimize", "Zoom" };
        for (var i = 0; i < 3; i++)
        {
            var c = Look.C(colors[i]);
            var e = new Ellipse
            {
                Width = 12, Height = 12, Margin = new Thickness(0, 0, 8, 0), Cursor = Cursors.Hand, ToolTip = tips[i],
                Fill = chrome == Chrome.Aqua
                    ? new RadialGradientBrush(Color.FromArgb(255, (byte)Math.Min(255, c.R + 70), (byte)Math.Min(255, c.G + 70), (byte)Math.Min(255, c.B + 70)), c) { GradientOrigin = new Point(0.5, 0.2) }
                    : new SolidColorBrush(c),
                Stroke = Look.B(Color.FromArgb(90, 0, 0, 0)), StrokeThickness = 0.5,
            };
            var a = acts[i];
            e.MouseLeftButtonUp += (_, _) => a();
            p.Children.Add(e);
        }
        return p;
    }

    static void Toggle(Shell w) => w.WindowState = w.WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;

    static UIElement WinButtons(Shell w, Chrome chrome, double h)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var max = w.WindowState == WindowState.Maximized;
        var defs = new (string glyph, string tip, Action a, bool close)[]
        {
            ("", "Minimize", () => w.WindowState = WindowState.Minimized, false),
            (max ? "" : "", max ? "Restore" : "Maximize", () => Toggle(w), false),
            ("", "Close", w.Close, true),
        };
        foreach (var (glyph, tip, a, close) in defs)
        {
            FrameworkElement face;
            if (chrome == Chrome.Win95)
                face = new Border
                {
                    Width = 18, Height = 16, Margin = new Thickness(0, 0, close ? 4 : 0, 0), Background = Look.B(0xC0C0C0),
                    BorderBrush = new LinearGradientBrush(Colors.White, Colors.Black, 45), BorderThickness = new Thickness(1.5), VerticalAlignment = VerticalAlignment.Center,
                    Child = new TextBlock { Text = glyph, FontFamily = Look.Icons, FontSize = 8, Foreground = Brushes.Black, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center },
                };
            else if (chrome == Chrome.XP)
                face = new Border
                {
                    Width = 22, Height = 22, Margin = new Thickness(0, 0, 3, 0), CornerRadius = new CornerRadius(3), VerticalAlignment = VerticalAlignment.Center,
                    Background = close ? new LinearGradientBrush(Look.C(0xE89A7F), Look.C(0xC7411E), 90) : new LinearGradientBrush(Look.C(0x6FA0FF), Look.C(0x2C64E0), 90),
                    BorderBrush = Brushes.White, BorderThickness = new Thickness(1),
                    Child = new TextBlock { Text = glyph, FontFamily = Look.Icons, FontSize = 9, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center },
                };
            else if (chrome == Chrome.Gnome)
                face = new Border
                {
                    Width = 24, Height = 24, Margin = new Thickness(0, 0, 8, 0), CornerRadius = new CornerRadius(12), VerticalAlignment = VerticalAlignment.Center,
                    Background = Look.B(0xDADADA),
                    Child = new TextBlock { Text = glyph, FontFamily = Look.Icons, FontSize = 9, Foreground = Look.B(0x2E3436), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center },
                };
            else
            {
                var b = new Border
                {
                    Width = 46, Height = h, Background = Brushes.Transparent,
                    Child = new TextBlock { Text = glyph, FontFamily = Look.Icons, FontSize = 10, Foreground = Look.Text, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center },
                };
                b.MouseEnter += (_, _) => { b.Background = close ? Look.B(0xC42B1C) : Look.Faint; if (close) ((TextBlock)b.Child).Foreground = Brushes.White; };
                b.MouseLeave += (_, _) => { b.Background = Brushes.Transparent; ((TextBlock)b.Child).Foreground = Look.Text; };
                face = b;
            }
            face.ToolTip = tip;
            face.Cursor = Cursors.Hand;
            var act = a;
            face.MouseLeftButtonUp += (_, _) => act();
            p.Children.Add(face);
        }
        return p;
    }
}
