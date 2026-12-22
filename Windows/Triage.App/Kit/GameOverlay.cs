using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

/// The bar itself: labels and numbers. The page's preview and the real thing over a game are the same one.
public sealed class OverlayBar : Border
{
    readonly List<(string id, TextBlock value)> cells = new();
    static readonly FontFamily Face = new("Segoe UI"), Digits = new("Cascadia Mono, Consolas");
    static Brush B(byte r, byte g, byte b) { var x = new SolidColorBrush(Color.FromRgb(r, g, b)); x.Freeze(); return x; }
    static readonly Brush Label = B(0xA6, 0xAD, 0xB4), Plain = B(0xFF, 0xFF, 0xFF), Ok = B(0x5F, 0xE3, 0xA1), Warm = B(0xFF, 0xD1, 0x4A), Hot = B(0xFF, 0x7A, 0x6B);

    public OverlayBar(OverlayLayout l)
    {
        Background = new SolidColorBrush(Color.FromArgb((byte)(l.Back * 255), 8, 10, 14));
        CornerRadius = new CornerRadius(l.Size * 0.4);
        Padding = new Thickness(l.Size * 0.7, l.Size * 0.35, l.Size * 0.7, l.Size * 0.4);
        HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Top;
        var p = new StackPanel { Orientation = l.Stacked ? Orientation.Vertical : Orientation.Horizontal };
        foreach (var id in l.Stats)
        {
            var name = OverlayLayout.All.First(a => a.Id == id).Label;
            var v = new TextBlock { Text = "–", FontFamily = Digits, FontSize = l.Size, FontWeight = FontWeights.SemiBold, Foreground = Plain, VerticalAlignment = VerticalAlignment.Center,
                // room for the widest number, so the bar doesn't twitch as they change
                MinWidth = l.Size * (id switch { "vram" or "ram" => 5.8, "ms" => 4.2, "down" or "up" => 5.4, "cpu" or "gpu" or "fan" or "gputemp" => 2.4, _ => 1.9 }), TextAlignment = l.Stacked ? TextAlignment.Right : TextAlignment.Left };
            var n = new TextBlock { Text = name, FontFamily = Face, FontSize = l.Size * 0.68, FontWeight = FontWeights.SemiBold, Foreground = Label, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, l.Size * 0.12, l.Size * 0.45, 0) };
            var d = new DockPanel { Margin = l.Stacked ? new Thickness(0, 1, 0, 1) : new Thickness(p.Children.Count > 0 ? l.Size * 0.8 : 0, 0, 0, 0) };
            DockPanel.SetDock(n, Dock.Left);
            d.Children.Add(n); d.Children.Add(v);
            p.Children.Add(d);
            cells.Add((id, v));
        }
        if (cells.Count == 0) p.Children.Add(new TextBlock { Text = "No stats picked", FontFamily = Face, FontSize = l.Size, Foreground = Label });
        Child = p;
    }

    public void Show(GameStats.Now now)
    {
        foreach (var (id, v) in cells)
        {
            var (text, tone) = now.Show(id);
            var c = tone switch { "ok" => Ok, "warn" => Warm, "bad" => Hot, _ => Plain };
            if (v.Text != text) v.Text = text;               // untouched numbers cost nothing to draw
            if (!ReferenceEquals(v.Foreground, c)) v.Foreground = c;
        }
    }
}

/// The bar over a game: on top of everything, never in the way of the mouse or keyboard, and off unless it's wanted.
public sealed class GameOverlay : Window
{
    static GameOverlay? open;
    public static bool On => open != null;
    public static FrameworkElement? Picture => open?.bar;
    public static event Action? Changed;
    public static bool Placing { get; private set; }

    public static void Install()
    {
        GameStats.OverlayOn = () => On;
        GameStats.Overlay = what => Application.Current?.Dispatcher.Invoke(() => { if (what == "spot") NextSpot(); else Toggle(); });
    }

    public static void Toggle()
    {
        if (open != null) { open.Close(); return; }
        if (!Pro.Allow("Game Overlay")) return;
        // the first time turns the shortcuts on: nobody who never opens this loses the keys
        if (!Store.Bool("overlay.used")) { Store.Set("overlay.used", true); foreach (var h in Hotkeys.Own) Hotkeys.Set(h.id, true); }
        open = new GameOverlay();
        open.Show();
        Changed?.Invoke();
    }

    /// To the next corner. In a full-screen game it's remembered for that game; otherwise for all of them.
    public static void NextSpot()
    {
        if (open == null) { Toggle(); return; }
        OverlayLayout.For(open.game).NextSpot().Save(open.game);
        Refresh();
    }

    /// The layout changed (the page, the shortcut).
    public static void Refresh() { open?.Rebuild(); Changed?.Invoke(); }

    /// Lets the mouse pick the bar up. Off again, it's a picture the mouse goes straight through.
    public static void Place(bool on)
    {
        if (on && open == null) Toggle();
        if (open == null) return;
        Placing = on;
        open.Through(!on);
        open.Rebuild();
        Changed?.Invoke();
    }

    readonly DispatcherTimer clock = new(DispatcherPriority.Background) { Interval = TimeSpan.FromMilliseconds(500) };
    OverlayBar bar = null!;
    string? game;
    bool reading;

    GameOverlay()
    {
        Title = "Triage overlay";
        WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ResizeMode = ResizeMode.NoResize;
        Topmost = true; ShowInTaskbar = false; ShowActivated = false; Focusable = false; SizeToContent = SizeToContent.WidthAndHeight;
        Left = -10_000; Top = -10_000;
        Rebuild();
        SourceInitialized += (_, _) => Through(true);
        Loaded += (_, _) => { Tick(); clock.Start(); };
        clock.Tick += (_, _) => Tick();
        SizeChanged += (_, _) => Put();
        MouseLeftButtonDown += (_, _) => { if (!Placing) return; try { DragMove(); } catch { } Dropped(); };
        Closed += (_, _) => { clock.Stop(); open = null; Placing = false; FrameWatch.Shared.Stop(); Changed?.Invoke(); };
    }

    void Rebuild()
    {
        var b = new OverlayBar(OverlayLayout.For(game));
        if (Placing) { b.BorderBrush = Brushes.White; b.BorderThickness = new Thickness(1); b.Cursor = Cursors.SizeAll; }
        if (last != null) b.Show(last);
        Content = bar = b;
        if (IsLoaded) { UpdateLayout(); Put(); }
    }

    GameStats.Now? last;
    async void Tick()
    {
        if (reading) return;
        reading = true;
        try
        {
            GameStats.Shared.Want();
            var now = await Task.Run(GameStats.Shared.Read);
            if (open != this) return;
            last = now;
            // a full-screen app that's drawing is a game: it can have its own layout
            var g = now.Frames != null && Fills(GetForegroundWindow()) ? now.Game : null;
            if (g != null) OverlayLayout.Played(g);
            if (g != game && !Placing) { game = g; Rebuild(); }
            bar.Show(now);
            Put();
        }
        catch { }      // one missed reading: the next is half a second away
        finally { reading = false; }
    }

    // MARK: Where it goes

    static bool Fills(IntPtr w)
    {
        if (w == IntPtr.Zero || !GetWindowRect(w, out var r)) return false;
        var m = Screen(w);
        return r.L <= m.L && r.T <= m.T && r.R >= m.R && r.B >= m.B;
    }

    static RECT Screen(IntPtr w)
    {
        var i = new MONITORINFO { Size = Marshal.SizeOf<MONITORINFO>() };
        GetMonitorInfo(MonitorFromWindow(w, 1), ref i);
        return i.All;
    }

    void Put()
    {
        if (Placing || !IsLoaded || PresentationSource.FromVisual(this) is not HwndSource s) return;
        var k = s.CompositionTarget.TransformToDevice;
        var m = Screen(GetForegroundWindow());
        var (x, y) = OverlayLayout.For(game).Place(m.L, m.T, m.R - m.L, m.B - m.T, ActualWidth * k.M11, ActualHeight * k.M22, 12 * k.M11);
        // asked for again each time: games like to put themselves on top
        SetWindowPos(s.Handle, new IntPtr(-1), (int)x, (int)y, 0, 0, 0x0001 | 0x0010);
    }

    void Dropped()
    {
        if (PresentationSource.FromVisual(this) is not HwndSource s || !GetWindowRect(s.Handle, out var r)) return;
        var m = Screen(s.Handle);
        (OverlayLayout.For(game) with { Spot = "free", X = Math.Clamp((double)(r.L - m.L) / Math.Max(1, m.R - m.L), 0, 1), Y = Math.Clamp((double)(r.T - m.T) / Math.Max(1, m.B - m.T), 0, 1) }).Save(game);
        Changed?.Invoke();
    }

    void Through(bool on)
    {
        if (PresentationSource.FromVisual(this) is not HwndSource s) return;
        const long Transparent = 0x20, ToolWindow = 0x80, NoActivate = 0x08000000, Layered = 0x80000;
        var x = GetWindowLongPtr(s.Handle, -20).ToInt64() | ToolWindow | NoActivate | Layered;
        SetWindowLongPtr(s.Handle, -20, new IntPtr(on ? x | Transparent : x & ~Transparent));
    }

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int Size; public RECT All, Work; public uint Flags; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll", EntryPoint = "GetMonitorInfoW")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO i);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint f);
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] static extern IntPtr GetWindowLongPtr(IntPtr h, int i);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] static extern IntPtr SetWindowLongPtr(IntPtr h, int i, IntPtr v);
}
