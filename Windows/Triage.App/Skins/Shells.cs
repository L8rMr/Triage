using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shell;

namespace Triage.App;

/// Everything around the page: the window's frame, navigation, search, alerts, and the small heart line. A skin makes one
/// (Skin.MakeShell); Shell keeps the pages, the history, questions, and messages.
public abstract class ShellView : Grid
{
    protected readonly Shell Shell;
    protected Skin Skin => Skin.Current;
    /// Where the page goes. Put it somewhere in your layout.
    public readonly Border Host = new() { ClipToBounds = false };
    /// The search box, if there's one on every page (Ctrl+K goes to it).
    public SearchBox? Search;

    protected ShellView(Shell shell) { Shell = shell; }

    /// Another page: move the highlight, light the arrows. Also called once right after the shell is built.
    public virtual void Moved(string route) { }
    /// Every second and a half: the bpm and its word, counts, the clock.
    public virtual void Beat() { }
    /// A key anywhere in the window, before the window's own keys (Ctrl+K, F1). True: it was used. Not asked while a question is up.
    public virtual bool Typed(KeyEventArgs e) => false;
    /// Ctrl+B: hide or show the sidebar, in a shell that has one.
    public virtual void Sidebar() { }
    /// The window got or lost focus.
    public virtual void Active(bool on) { }
    /// A message with an Undo ("In the Recycle Bin. Undo"). Return true if this shell shows it itself (a status bar).
    public virtual bool Message(string text, string? action, Action? act) => false;
    /// It was undone another way (Ctrl+Z, a menu): a message that still offers it goes.
    public virtual void Undone() { }
}

/// What the window itself is like.
/// Corners: for a window with its own outline (Windows XP's round top). Leave it 0 and Round true for Windows' own corners.
public sealed record WindowShape(bool Round = true, bool Shadow = true, CornerRadius Corners = default, double MinWidth = 900, double MinHeight = 600);

public abstract partial class Skin
{
    public virtual WindowShape Shape => new();
    /// The folders show in the shell's own navigation while Files is open, so the Files page doesn't draw its list of places.
    public virtual bool FolderNav => false;

    // MARK: Pages. Home is every skin's own; any other page can be taken over whole.

    /// Return something to replace a page's own layout, using the page's public data and actions; null to keep it.
    /// Example: `page is CleanPage c ? DriveMap(c) : base.Takeover(page)`.
    public virtual UIElement? Takeover(PageBase page) => page is HomePage h ? Home(h) : null;
    /// What goes around a page's own layout, when nobody took it over (a window inside the window, say).
    public virtual UIElement Around(PageBase page, UIElement layout) => layout;
}

public sealed record NavItem(string Id, string Title, string Icon, string Route);
/// A folder, a drive, or a phone in Files. Section: "" for your folders, then "Cloud", "This PC", "Phones", "Network".
public sealed record PlaceItem(string Name, string Route, string Icon, string Note, string Section, bool Pinned);

/// Where everything is: the same names and the same order in every theme.
public static class Nav
{
    static readonly NavItem[] all =
    {
        new("home", "Home", "home", "home"), new("files", "Files", "files", "files"), new("space", "Free Up Space", "space", "clean"),
        new("apps", "Apps", "apps", "apps"), new("hardware", "Hardware", "hardware", "hardware"), new("tools", "Tools", "tools", "utilities"),
    };
    /// Home, Files, Free Up Space, Apps, Hardware, Tools, without the ones hidden in Settings.
    public static List<NavItem> Main => all.Where(i => i.Id == "home" || HomePage.Shown("rail." + i.Id)).ToList();
    public static NavItem[] All => all;
    /// Tidy Downloads, Clipboard, PDF Editor, or what the person pinned.
    public static List<NavItem> Pinned => Tools.Favorites.Where(f => f != "clean").Select(Tools.Find).OfType<ToolDef>().Select(t => new NavItem(t.Id, t.Title, t.Id, Tools.Route(t))).ToList();
    /// Heart isn't in the sidebar: Home's pulse opens it.
    public static readonly NavItem Heart = new("heart", "Heart", "heart", "heart"), Settings = new("settings", "Settings", "settings", "settings"), Alerts = new("alerts", "Alerts", "alerts", "tool:alerts");

    public static bool IsOn(string item, string route) => item switch
    {
        "files" => IsFiles(route),
        "utilities" => route == "utilities" || route.StartsWith("tool:") && route != "tool:alerts" && Pinned.All(p => p.Route != route) || route.StartsWith("pro:"),
        "home" => route is "home" or "heart" or "slow",      // Heart opens from Home's pulse
        "settings" => route.StartsWith("settings"),
        _ => route == item,
    };
    public static bool IsFiles(string route) => route == "files" || route.StartsWith("place:") || route.StartsWith("phone:");

    /// What a page is called, for a title bar or a tree.
    public static string TitleOf(string route) => all.Append(Heart).Append(Settings).FirstOrDefault(i => i.Route == route)?.Title ?? (route.StartsWith("tool:") ? Tools.Find(route[5..])?.Title : route.StartsWith("settings") ? "Settings" : route.StartsWith("place:") ? Folders.Name(route[6..]) : route == "search" ? "Search" : route == "slow" ? "That Felt Slow" : null) ?? "Files";

    /// The folders under Files.
    public static List<PlaceItem> Places()
    {
        if (Demo.On) return Demo.Places();
        var o = new List<PlaceItem>();
        foreach (var (n, p, s) in Folders.Favorites) o.Add(new(n == "Home" ? Folders.Name(p) : n, "place:" + p, s, "", "", false));
        foreach (var (n, p, s) in Folders.Pinned) o.Add(new(n, "place:" + p, s, "", "", true));
        foreach (var p in Folders.Suggestions.Where(p => p.Length > 3)) o.Add(new(Folders.Name(p), "place:" + p, "folder", "", "Cloud", false));
        o.Add(new("This PC", "place:::drives", "computer", "", "This PC", false));
        foreach (var d in DriveInfo.GetDrives())
        {
            var free = ""; try { if (d.IsReady) free = Fmt.Bytes(d.AvailableFreeSpace) + " free"; } catch { }
            o.Add(new(Folders.Name(d.Name), "place:" + d.Name, "storage", free, "This PC", false));
        }
        foreach (var p in Triage.Remote.PhoneFiles.Shared.Phones) o.Add(new(p.Name, "phone:" + p.Id, "phone", p.Sharing == "off" ? "off" : "", "Phones", false));
        o.Add(new("Network", @"place:\\", "network", "", "Network", false));
        o.Add(new("Recycle Bin", "place:::trash", "trash", "", "Network", false));
        return o;
    }

    /// This PC and the phones paired with it, for the menu under the computer's name.
    public static ContextMenu Computers(Shell shell)
    {
        var m = new ContextMenu();
        m.Items.Add(new MenuItem { Header = $"{Vitals.Computer} (this PC)", IsCheckable = true, IsChecked = true });
        foreach (var p in Triage.Remote.PhoneFiles.Shared.Phones) { var id = p.Id; m.Items.Add(Shell.Menu(p.Name, () => shell.Go("phone:" + id))); }
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Phones and Pairing", () => shell.Go("settings:iphone")));
        m.Items.Add(Shell.Menu("About This PC", () => shell.Go("hardware")));
        return m;
    }

    public static void Open(FrameworkElement by, ContextMenu m) { m.PlacementTarget = by; m.Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom; m.IsOpen = true; }
}

/// Moving, resizing, snapping, and closing a window whose title bar the skin draws itself.
public static class Caption
{
    public enum Do { Minimize, Maximize, Close }

    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int size);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT rcMonitor, rcWork; public int dwFlags; }

    /// Makes anything a handle for the window: drag moves it (and Snap works, because Windows does the moving), a double click
    /// makes it full size, a right click opens the window's own menu.
    public static void Drag(FrameworkElement e, Window w)
    {
        e.MouseLeftButtonDown += (_, a) =>
        {
            if (a.ClickCount == 2) { if (w.ResizeMode != ResizeMode.NoResize) Toggle(w); a.Handled = true; return; }
            // Hand the drag to Windows as if it started on a real title bar: dragging a full-screen window pulls it back to
            // its normal size under the pointer, and Snap (edges, corners, shake) works. DragMove does neither when maximized.
            var h = new WindowInteropHelper(w).Handle;
            if (h != IntPtr.Zero) { ReleaseCapture(); SendMessage(h, 0x00A1, (IntPtr)2, IntPtr.Zero); }     // WM_NCLBUTTONDOWN, HTCAPTION
            else try { w.DragMove(); } catch { }
        };
        e.MouseRightButtonUp += (_, a) => { try { SystemCommands.ShowSystemMenu(w, w.PointToScreen(a.GetPosition(w))); } catch { } a.Handled = true; };
    }

    /// A corner to pull a window by, when it's so round that the few pixels Windows gives a corner lie outside it.
    public static FrameworkElement Grip(Window w, bool left, bool top, double size)
    {
        var g = new System.Windows.Controls.Border
        {
            Background = Brushes.Transparent, Width = size, Height = size, Cursor = left == top ? Cursors.SizeNWSE : Cursors.SizeNESW,
            HorizontalAlignment = left ? HorizontalAlignment.Left : HorizontalAlignment.Right, VerticalAlignment = top ? VerticalAlignment.Top : VerticalAlignment.Bottom,
        };
        g.MouseLeftButtonDown += (_, e) =>
        {
            var h = new WindowInteropHelper(w).Handle; if (h == IntPtr.Zero || w.WindowState != WindowState.Normal) return;
            e.Handled = true; ReleaseCapture(); SendMessage(h, 0x00A1, (IntPtr)(top ? left ? 13 : 14 : left ? 16 : 17), IntPtr.Zero);      // WM_NCLBUTTONDOWN on that corner
        };
        return g;
    }

    public static void Toggle(Window w) { if (w.WindowState == WindowState.Maximized) SystemCommands.RestoreWindow(w); else SystemCommands.MaximizeWindow(w); }
    public static void Run(Window w, Do what) { if (what == Do.Close) w.Close(); else if (what == Do.Maximize) Toggle(w); else SystemCommands.MinimizeWindow(w); }
    public static string Name(Window w, Do what) => what switch { Do.Close => "Close", Do.Minimize => "Minimize", _ => w.WindowState == WindowState.Maximized ? "Restore" : "Maximize" };

    /// Windows' own-looking button. For one of your own, make any Press and give it to Wire.
    public static Press Button(Window w, Do what, Size size)
    {
        var glyph = what switch { Do.Close => "\uE8BB", Do.Minimize => "\uE921", _ => w.WindowState == WindowState.Maximized ? "\uE923" : "\uE922" };
        var b = new Press(what == Do.Close ? Part.CaptionClose : Part.Caption, new TextBlock { Text = glyph, FontFamily = Look.Icons, FontSize = 10 }) { Width = size.Width, Height = size.Height, Focusable = false, Cursor = Cursors.Arrow };
        Wire(b, w, what);
        return b;
    }

    /// Makes your own button minimize, maximize, or close; the maximize one also opens Windows 11's snap layouts when pointed at.
    public static void Wire(Press b, Window w, Do what)
    {
        System.Windows.Automation.AutomationProperties.SetName(b, Name(w, what));
        b.ToolTip = what == Do.Maximize && Environment.OSVersion.Version.Build >= 22000 ? null : Name(w, what);      // the snap menu shows there instead
        b.Click += (_, _) => Run(w, what);
        if (what == Do.Maximize) snap.AddOrUpdate(w, b);
    }

    static readonly System.Runtime.CompilerServices.ConditionalWeakTable<Window, Press> snap = new();

    /// Listens for Windows asking what's under the pointer. The last one to listen is asked first, and WindowChrome answers everything, so
    /// this waits until the window is up and WindowChrome is already listening.
    public static void Listen(Window w) { var on = false; w.Loaded += (_, _) =>
    {
        if (on) return; on = true;
        if (Environment.OSVersion.Version.Build < 22000 || PresentationSource.FromVisual(w) is not HwndSource src) return;
        src.AddHook((IntPtr h, int msg, IntPtr wp, IntPtr lp, ref bool handled) =>
        {
            if (msg is not (0x0084 or 0x00A0 or 0x00A1 or 0x00A2 or 0x02A2) || !snap.TryGetValue(w, out var b)) return IntPtr.Zero;
            const int max = 9;      // HTMAXBUTTON
            if (msg == 0x0084)
            {
                if (!b.IsVisible) return IntPtr.Zero;
                try
                {
                    var p = b.PointFromScreen(new Point((short)(lp.ToInt64() & 0xFFFF), (short)(lp.ToInt64() >> 16 & 0xFFFF)));
                    if (p.X >= 0 && p.Y >= 0 && p.X < b.ActualWidth && p.Y < b.ActualHeight) { handled = true; return (IntPtr)max; }
                }
                catch { }
                b.Hot = false;
            }
            else if (msg == 0x02A2) b.Hot = false;
            else if (wp.ToInt64() == max)
            {
                if (msg == 0x00A0) b.Hot = true;
                else { handled = true; if (msg == 0x00A2) { b.Hot = false; Toggle(w); } }
            }
            else b.Hot = false;
            return IntPtr.Zero;
        });
    }; }

    /// Windows' frame around a window the skin draws: resizing from the edges, its shadow, and its corners.
    public static void Frame(Window w, WindowShape shape, bool resize)
    {
        var glass = shape.Shadow && shape.Corners == default;
        WindowChrome.SetWindowChrome(w, new WindowChrome
        {
            CaptionHeight = 0, ResizeBorderThickness = new Thickness(resize ? 6 : 0), GlassFrameThickness = new Thickness(0, 0, 0, glass ? 1 : 0), CornerRadius = shape.Corners, UseAeroCaptionButtons = false,
        });
        void Corners() { var h = new WindowInteropHelper(w).Handle; if (h == IntPtr.Zero || Environment.OSVersion.Version.Build < 22000) return; var v = shape.Round ? 2 : 1; try { DwmSetWindowAttribute(h, 33, ref v, 4); } catch { } }
        if (new WindowInteropHelper(w).Handle != IntPtr.Zero) Corners(); else w.SourceInitialized += (_, _) => Corners();
    }

    /// A full-size window hangs a few pixels off every edge of the screen: how many, at this screen's scaling.
    public static Thickness Overhang(Window w)
    {
        if (w.WindowState != WindowState.Maximized) return default;
        var h = new WindowInteropHelper(w).Handle; var mi = new MONITORINFO { cbSize = Marshal.SizeOf<MONITORINFO>() };
        if (h == IntPtr.Zero || !GetWindowRect(h, out var r) || !GetMonitorInfo(MonitorFromWindow(h, 2), ref mi)) return new Thickness(7);
        var k = VisualTreeHelper.GetDpi(w).DpiScaleX; double D(int v) => Math.Clamp(v / k, 0, 20);
        return new Thickness(D(mi.rcWork.L - r.L), D(mi.rcWork.T - r.T), D(r.R - mi.rcWork.R), D(r.B - mi.rcWork.B));
    }
}
