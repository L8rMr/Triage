using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Triage.Remote.Desktop;

// App mode: one window on the phone, edge to edge. The phone picks an open window; the PC brings it forward,
// (with "Fit app to phone") sizes it to the phone's shape at a readable size, and streams just that part of the
// screen at the phone's own resolution. Taps map onto the window. Its old frame comes back when the phone leaves
// App mode or picks another window. Same rules as the Mac (Sources/Triage/AppMode.swift).

public readonly record struct RectD(double X, double Y, double W, double H)
{
    public double MidX => X + W / 2;
    public double MidY => Y + H / 2;
    public double MaxX => X + W;
    public double MaxY => Y + H;
    public bool Contains(double x, double y) => x >= X && y >= Y && x < MaxX && y < MaxY;
    public static RectD From(Rect r) => new(r.X, r.Y, r.W, r.H);
}

/// The pure math. All rects in screen pixels, origin top left. The Smoke test checks it with the Mac's cases.
public static class AppFit
{
    /// How much bigger than the phone's points a fitted window is (times the display's scale on the PC).
    public const double Scale = 1.75;

    static double R(double v) => Math.Round(v, MidpointRounding.AwayFromZero);

    /// The window size that suits the phone: its screen in points × k, the phone's shape, shrunk to fit the visible area.
    public static (double w, double h) Size(double viewW, double viewH, double k, double visW, double visH)
    {
        if (viewW <= 0 || viewH <= 0 || visW <= 0 || visH <= 0) return (visW, visH);
        double w = viewW * k, h = viewH * k;
        var s = Math.Min(1, Math.Min(visW / w, visH / h));
        return (R(w * s), R(h * s));
    }

    /// That size, centred where the window was, kept inside the visible area.
    public static RectD Place(RectD window, double w, double h, RectD visible)
    {
        w = Math.Min(w, visible.W); h = Math.Min(h, visible.H);
        var x = Math.Min(Math.Max(R(window.MidX - w / 2), visible.X), visible.MaxX - w);
        var y = Math.Min(Math.Max(R(window.MidY - h / 2), visible.Y), visible.MaxY - h);
        return new(x, y, w, h);
    }

    /// What to capture: the window grown to the picture's shape (aspect = width / height), kept on its display.
    /// A window too big for that shape gets bars instead of being cut.
    public static RectD Crop(RectD window, RectD display, double aspect)
    {
        double x0 = Math.Max(window.X, display.X), y0 = Math.Max(window.Y, display.Y);
        double x1 = Math.Min(window.MaxX, display.MaxX), y1 = Math.Min(window.MaxY, display.MaxY);
        if (x1 - x0 < 1 || y1 - y0 < 1 || aspect <= 0) return display;
        double x = x0, y = y0, w = x1 - x0, h = y1 - y0;
        if (w / h < aspect) { var nw = h * aspect; x -= (nw - w) / 2; w = nw; }
        else { var nh = w / aspect; y -= (nh - h) / 2; h = nh; }
        w = Math.Min(w, display.W); h = Math.Min(h, display.H);
        x = Math.Min(Math.Max(x, display.X), display.MaxX - w);
        y = Math.Min(Math.Max(y, display.Y), display.MaxY - h);
        return new(x, y, w, h);
    }

    /// Where the crop lands in a picture of outW × outH: centred, its shape kept.
    public static RectD Content(RectD crop, double outW, double outH)
    {
        if (crop.W <= 0 || crop.H <= 0) return new(0, 0, outW, outH);
        var s = Math.Min(outW / crop.W, outH / crop.H);
        double w = crop.W * s, h = crop.H * s;
        return new((outW - w) / 2, (outH - h) / 2, w, h);
    }

    /// A spot on the phone's picture (0…1) → the screen.
    public static (double x, double y) Map(double nx, double ny, RectD crop, double outW, double outH)
    {
        var c = Content(crop, outW, outH);
        var fx = Math.Clamp((nx * outW - c.X) / Math.Max(c.W, 1), 0, 1);
        var fy = Math.Clamp((ny * outH - c.Y) / Math.Max(c.H, 1), 0, 1);
        return (crop.X + fx * crop.W, crop.Y + fy * crop.H);
    }

    /// The screen → the phone's picture (0…1); null outside what's shown.
    public static (double x, double y)? Unmap(double x, double y, RectD crop, double outW, double outH)
    {
        if (!crop.Contains(x, y) || outW <= 0 || outH <= 0) return null;
        var c = Content(crop, outW, outH);
        return ((c.X + (x - crop.X) / crop.W * c.W) / outW, (c.Y + (y - crop.Y) / crop.H * c.H) / outH);
    }

    /// The picture's size: the phone's screen in pixels, the long side capped, even numbers for the encoder.
    public static (int w, int h) Output(double viewW, double viewH, double scale, int maxLong)
    {
        double w = viewW * scale, h = viewH * scale;
        var s = Math.Min(1, maxLong / Math.Max(Math.Max(w, h), 1));
        int Even(double v) => Math.Max(160, (int)R(v * s) & ~1);
        return (Even(w), Even(h));
    }
}

/// The window App mode shows, what's captured around it and the picture's size. Replaced whole, never changed.
public sealed record AppView(long Id, RectD Crop, int OutW, int OutH);

/// Open windows people switch between: visible, titled, not tool windows, not cloaked (other virtual desktops,
/// suspended Store apps), not owned by another window.
public static class AppWindows
{
    public readonly record struct Win(long Id, int Pid, string App, string Title, Rect Bounds);

    public static List<Win> List()
    {
        var r = new List<Win>();
        if (!Platform.Win) return r;
        var names = new Dictionary<uint, string?>();
        EnumWindows((h, _) =>
        {
            if (!IsWindowVisible(h) || GetWindowTextLength(h) == 0 || GetWindow(h, 4) != IntPtr.Zero) return true;   // GW_OWNER
            if ((GetWindowLong(h, -20) & 0x80) != 0 || Cloaked(h)) return true;                                     // WS_EX_TOOLWINDOW
            GetWindowThreadProcessId(h, out var pid);
            if (pid == Environment.ProcessId) return true;
            if (!names.TryGetValue(pid, out var name)) names[pid] = name = AppName(pid);
            if (name == null) return true;
            var b = Bounds(h);
            if (!IsIconic(h) && (b.W < 120 || b.H < 80)) return true;
            var title = Title(h);
            // Store apps live inside ApplicationFrameHost: their title is their name
            r.Add(new Win(h.ToInt64(), (int)pid, name == "ApplicationFrameHost" ? title : name, title, b));
            return true;
        }, IntPtr.Zero);
        return r;
    }

    static string? AppName(uint pid)
    {
        try
        {
            using var p = Process.GetProcessById((int)pid);
            string? d = null;
            try { d = p.MainModule?.FileVersionInfo.FileDescription; } catch { }      // elevated apps don't say
            return string.IsNullOrWhiteSpace(d) ? p.ProcessName : d;
        }
        catch { return null; }
    }

    public static bool Alive(long id) => Platform.Win && IsWindow(new IntPtr(id));

    /// What you see of the window (no invisible resize borders), in physical pixels.
    public static Rect Bounds(IntPtr h)
    {
        if (DwmGetWindowAttribute(h, 9, out RECT r, Marshal.SizeOf<RECT>()) != 0) GetWindowRect(h, out r);   // DWMWA_EXTENDED_FRAME_BOUNDS
        return new Rect(r.left, r.top, r.right - r.left, r.bottom - r.top);
    }

    static bool Cloaked(IntPtr h) => DwmGetWindowAttribute(h, 14, out int c, 4) == 0 && c != 0;              // DWMWA_CLOAKED

    static string Title(IntPtr h)
    {
        var n = GetWindowTextLength(h);
        var sb = new System.Text.StringBuilder(n + 1);
        GetWindowText(h, sb, sb.Capacity);
        var t = sb.ToString();
        return t.Length > 120 ? t[..120] : t;
    }

    static readonly Dictionary<int, string?> icons = new();

    /// The app's icon, 32 px PNG (base64), made once per app.
    static string? Icon(IntPtr h, int pid)
    {
        lock (icons)
        {
            if (icons.TryGetValue(pid, out var c)) return c;
            string? s = null;
            try { s = DrawIcon(h); } catch { }
            if (icons.Count > 200) icons.Clear();
            icons[pid] = s;
            return s;
        }
    }

    static string? DrawIcon(IntPtr h)
    {
        if (Hooks.EncodePng == null) return null;
        SendMessageTimeout(h, 0x7F, new IntPtr(1), IntPtr.Zero, 2, 100, out var icon);       // WM_GETICON, ICON_BIG, SMTO_ABORTIFHUNG
        if (icon == IntPtr.Zero) SendMessageTimeout(h, 0x7F, new IntPtr(2), IntPtr.Zero, 2, 100, out icon);   // ICON_SMALL2
        if (icon == IntPtr.Zero) icon = GetClassLongPtr(h, -14);                                  // GCLP_HICON
        if (icon == IntPtr.Zero) return null;
        const int px = 32;
        var screen = GetDC(IntPtr.Zero);
        var mem = CreateCompatibleDC(screen);
        var bmi = new BITMAPINFO { biSize = 40, biWidth = px, biHeight = -px, biPlanes = 1, biBitCount = 32 };
        var dib = CreateDIBSection(mem, ref bmi, 0, out var bits, IntPtr.Zero, 0);
        var old = SelectObject(mem, dib);
        try
        {
            if (!DrawIconEx(mem, 0, 0, icon, px, px, 0, IntPtr.Zero, 3)) return null;            // DI_NORMAL
            GdiFlush();
            var buf = new byte[px * px * 4];
            Marshal.Copy(bits, buf, 0, buf.Length);
            // old-style icons carry no alpha: then every drawn pixel is solid
            var anyAlpha = false;
            for (var i = 3; i < buf.Length; i += 4) if (buf[i] != 0) { anyAlpha = true; break; }
            if (!anyAlpha) for (var i = 3; i < buf.Length; i += 4) buf[i] = 255;
            return Hooks.EncodePng(buf, px, px, px * 4) is byte[] png ? Convert.ToBase64String(png) : null;
        }
        finally
        {
            SelectObject(mem, old);
            DeleteObject(dib);
            DeleteDC(mem);
            ReleaseDC(IntPtr.Zero, screen);
        }
    }

    /// What the phone gets: the windows (front to back), and each app's icon once.
    public static D Wire(List<Win> wins)
    {
        var fg = Platform.Win ? GetForegroundWindow().ToInt64() : 0;
        var iconsOut = new D();
        var list = wins.Select(w =>
        {
            var key = w.Pid.ToString();
            if (!iconsOut.ContainsKey(key) && Icon(new IntPtr(w.Id), w.Pid) is string i) iconsOut[key] = i;
            return new D { ["id"] = w.Id, ["pid"] = w.Pid, ["app"] = w.App, ["title"] = w.Title, ["front"] = w.Id == fg };
        }).ToList();
        return new D { ["windows"] = list, ["icons"] = iconsOut };
    }

    /// Changes when a window opens, closes or is retitled (not when one moves).
    public static string Signature(List<Win> wins) => string.Join("|", wins.Select(w => $"{w.Id}:{w.Title}"));

    // MARK: Bringing a window forward and fitting it to the phone

    static readonly object gate = new();
    static (IntPtr h, RECT frame)? saved;

    /// Brings the window forward and, when asked, sizes it to the phone (a maximized window stays maximized).
    /// Answers what's visible of it now; null when it closed.
    public static (Rect frame, bool fitted)? Focus(long id, double viewW, double viewH, bool fit)
    {
        var h = new IntPtr(id);
        if (!Platform.Win || !IsWindow(h)) return null;
        lock (gate)
        {
            if (saved is { } s && s.h != h) RestoreLocked();
            if (IsIconic(h)) ShowWindow(h, 9);                                       // SW_RESTORE
            // Windows only lets the foreground app hand the foreground away; a synthetic Alt tap counts as "the user did something"
            keybd_event(0x12, 0, 0, UIntPtr.Zero);
            keybd_event(0x12, 0, 2, UIntPtr.Zero);
            SetForegroundWindow(h);
            var b = Bounds(h);
            if (!fit || IsZoomed(h)) return (b, false);
            var work = WorkArea(h);
            var dpi = GetDpiForWindow(h);
            var (w, hh) = AppFit.Size(viewW, viewH, AppFit.Scale * (dpi > 0 ? dpi : 96) / 96.0, work.W, work.H);
            var target = AppFit.Place(RectD.From(b), w, hh, RectD.From(work));
            GetWindowRect(h, out var wr);
            saved ??= (h, wr);                                                      // a re-fit (the phone turned) keeps the first frame
            // SetWindowPos counts the invisible resize borders; the target is what you see
            int l = b.X - wr.left, t = b.Y - wr.top, r = wr.right - (b.X + b.W), bt = wr.bottom - (b.Y + b.H);
            SetWindowPos(h, IntPtr.Zero, (int)target.X - l, (int)target.Y - t, (int)target.W + l + r, (int)target.H + t + bt, 0x0014);   // NOZORDER | NOACTIVATE
            return (Bounds(h), true);
        }
    }

    /// The window goes back to where it was before the phone fitted it.
    public static void Restore() { lock (gate) RestoreLocked(); }

    static void RestoreLocked()
    {
        if (saved is not { } s) return;
        saved = null;
        if (!Platform.Win || !IsWindow(s.h) || IsZoomed(s.h) || IsIconic(s.h)) return;
        SetWindowPos(s.h, IntPtr.Zero, s.frame.left, s.frame.top, s.frame.right - s.frame.left, s.frame.bottom - s.frame.top, 0x0014);
    }

    /// The monitor's work area (no taskbar) the window is on.
    static Rect WorkArea(IntPtr h)
    {
        var mi = new MONITORINFO { cbSize = Marshal.SizeOf<MONITORINFO>() };
        if (!GetMonitorInfo(MonitorFromWindow(h, 2), ref mi)) return Screen.Displays().First(d => d.main).r;   // MONITOR_DEFAULTTONEAREST
        return new Rect(mi.rcWork.left, mi.rcWork.top, mi.rcWork.right - mi.rcWork.left, mi.rcWork.bottom - mi.rcWork.top);
    }

    /// Which of Screen.Displays() a rect is (mostly) on.
    public static int DisplayIndex(Rect r)
    {
        var ds = Screen.Displays();
        double cx = r.X + r.W / 2.0, cy = r.Y + r.H / 2.0;
        var i = ds.FindIndex(d => cx >= d.r.X && cy >= d.r.Y && cx < d.r.X + d.r.W && cy < d.r.Y + d.r.H);
        return i >= 0 ? i : Math.Max(0, ds.FindIndex(d => d.main));
    }

    // MARK: P/Invoke

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int left, top, right, bottom; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT rcMonitor, rcWork; public uint dwFlags; }
    [StructLayout(LayoutKind.Sequential)] struct BITMAPINFO { public int biSize, biWidth, biHeight; public short biPlanes, biBitCount; public int biCompression, biSizeImage, biXPelsPerMeter, biYPelsPerMeter, biClrUsed, biClrImportant; }
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int idx);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint ms, out IntPtr result);
    [DllImport("user32.dll", EntryPoint = "GetClassLongPtrW")] static extern IntPtr GetClassLongPtr(IntPtr h, int idx);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("user32.dll")] static extern bool DrawIconEx(IntPtr dc, int x, int y, IntPtr icon, int w, int h, int step, IntPtr brush, int flags);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc, ref BITMAPINFO bmi, uint usage, out IntPtr bits, IntPtr section, uint offset);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool GdiFlush();
}
