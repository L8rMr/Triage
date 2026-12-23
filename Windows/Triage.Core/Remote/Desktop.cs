using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json.Nodes;

namespace Triage.Remote.Desktop;

public readonly record struct Rect(int X, int Y, int W, int H);

/// Remote desktop: the PC's screen out (JPEG or H.264 frames, same wire format as the Mac), the mouse and keyboard in.
public sealed class Screen
{
    public static readonly Screen Shared = new();
    public Action<byte[]>? OnFrame;
    public Rect Bounds { get; private set; }
    public int DisplayIndex { get; private set; }
    public string Codec { get; private set; } = "jpeg";
    volatile bool running;
    Thread? thread;
    int fps = 30, maxWidth = 1600, quality = 60, bitrate = 6_000_000, askedQuality = 60;
    volatile bool forceKey, keyWanted;
    H264Encoder? encoder;
    bool rebuild;
    /// Bitrate and frame rate that follow the link: down when it backs up (the PC downloading), back up when it clears.
    public RateControl Rate { get; private set; } = new(6_000_000, 30);
    /// App mode: the window shown and what's captured around it; null for the whole display.
    volatile AppView? app;
    public AppView? App => app;
    /// The App mode window closed.
    public Action<long>? OnAppGone;
    /// A Windows approval or sign-in prompt came up (or went away) while the phone watches: the phone says so.
    public Action<PromptWatch.Prompt?>? OnPrompt;
    /// While Windows' approval screen is up: the prompt helper's picture of it, sealed for the phone.
    public Action<string>? OnSealedFrame;
    double sealedAt = double.NegativeInfinity;
    PromptWatch.Prompt? lastPrompt;

    // What the remote screen is doing, in the Connection Log, so a black screen on the phone says why
    static void Note(string what) { try { RemoteServer.Shared.Record("Screen", what); } catch { } }
    /// The phone shows this over the black picture (null: the picture's back).
    public Action<string?>? OnTrouble;

    /// Why nothing can be captured, in words: the session's off the PC's screen (Microsoft Remote Desktop), Windows'
    /// sign-in screen, or the display itself.
    string Why()
    {
        try
        {
            var mine = (uint)Process.GetCurrentProcess().SessionId;
            var console = WTSGetActiveConsoleSessionId();
            if (console != 0xFFFFFFFF && console != mine)
                return "Windows moved this session off the PC's own screen, which Microsoft Remote Desktop does when it connects. Nothing can see the screen until someone signs in at the PC (or the Remote Desktop session is connected back to it).";
            if (WTSQuerySessionInformation(IntPtr.Zero, unchecked((uint)-1), 8, out var buf, out _))      // WTSConnectState
            {
                var state = Marshal.ReadInt32(buf); WTSFreeMemory(buf);
                if (state != 0) return "This Windows session isn't connected to the PC's screen right now (it was disconnected). Sign in at the PC to bring it back.";
            }
        }
        catch { }
        if (PromptWatch.Secure)
            return PromptWatch.InputDesk switch
            {
                var d when string.Equals(d, "Screen-saver", StringComparison.OrdinalIgnoreCase)
                    => "The screen saver is on, and Windows wouldn't let Triage close it (it may ask for a sign-in). Move the mouse at the PC, or turn the screen saver off.",
                null => $"Windows wouldn't let Triage open the screen it's showing (Windows error {PromptWatch.InputDeskError}; session {Process.GetCurrentProcess().SessionId}, console {WTSGetActiveConsoleSessionId()}). Usually that's the lock screen, sign-in, or an approval prompt.",
                var d => $"Windows is showing its protected \"{d}\" screen (the lock screen, sign-in, or an approval prompt), which apps can't see. Answer it at the PC, or turn on the prompt helper in Settings.",
            };
        var err = LastGdiError != 0 ? $" (Windows error {LastGdiError})" : "";
        return $"Windows won't hand over the picture of display {DisplayIndex + 1}{err}. It may be asleep or turned off: wake it, or pick another display.";
    }
    bool notedNoGrab, notedBlack, notedFirst;
    long saverNoted;
    double grabFailSince = -1, blackSince = -1;

    public static List<(Rect r, string name, bool main)> Displays()
    {
        var list = new List<(Rect, string, bool)>();
        if (!Platform.Win) { list.Add((new Rect(0, 0, 1920, 1080), "Display", true)); return list; }
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (IntPtr h, IntPtr dc, ref RECT rc, IntPtr d) =>
        {
            var mi = new MONITORINFOEX { cbSize = Marshal.SizeOf<MONITORINFOEX>() };
            GetMonitorInfo(h, ref mi);
            var name = mi.szDevice.Replace(@"\\.\", "").Replace("DISPLAY", "Display ");
            list.Add((new Rect(mi.rcMonitor.left, mi.rcMonitor.top, mi.rcMonitor.right - mi.rcMonitor.left, mi.rcMonitor.bottom - mi.rcMonitor.top), name, (mi.dwFlags & 1) != 0));
            return true;
        }, IntPtr.Zero);
        return list;
    }

    /// Off when the phone draws the pointer itself (from the 60 Hz pointer pushes): then the pointer moves
    /// as fast as the network, not as fast as capture + video.
    public bool DrawCursor = true;

    /// `appWindow`: App mode, just this window (what's visible of it now) in a picture of w × h, the phone's own size.
    public void Start(int? display, int fps, int maxWidth, double quality, string codec, int bitrate, bool drawCursor = true,
                      (long id, Rect frame, int w, int h)? appWindow = null)
    {
        Stop();
        DrawCursor = drawCursor;
        var ds = Displays();
        var idx = display is int i && i >= 0 && i < ds.Count ? i : Math.Max(0, ds.FindIndex(d => d.main));
        // App mode: the window's own display, whatever display the phone was on, so the picture and every touch
        // land on the screen the window is really on (they could disagree: the picture showed the app while
        // touches went to the display the phone had been watching)
        if (appWindow is { } w0)
        {
            int cx = w0.frame.X + w0.frame.W / 2, cy = w0.frame.Y + w0.frame.H / 2;
            var on = ds.FindIndex(d => cx >= d.r.X && cx < d.r.X + d.r.W && cy >= d.r.Y && cy < d.r.Y + d.r.H);
            if (on >= 0) idx = on;
        }
        DisplayIndex = idx;
        Bounds = ds[idx].r;
        app = appWindow is { } aw
            ? new AppView(aw.id, AppFit.Crop(RectD.From(aw.frame), RectD.From(Bounds), (double)aw.w / Math.Max(aw.h, 1)), aw.w, aw.h)
            : null;
        this.fps = Math.Clamp(fps, 5, 60);
        this.maxWidth = Math.Max(320, maxWidth);
        this.quality = askedQuality = (int)Math.Clamp(quality * 100, 20, 90);
        this.bitrate = bitrate;
        Rate = new RateControl(bitrate, this.fps);
        encoder = null;
        rebuild = false;
        keyWanted = false;
        Codec = "jpeg";
        if (codec != "jpeg" && Platform.Win)
        {
            var (w, h) = Scaled();
            try { encoder = new H264Encoder(w, h, this.fps, bitrate); Codec = "h264"; }
            catch (Exception e) { encoder = null; Note($"Video encoder didn't start ({e.Message}); sending pictures instead"); }
        }
        notedNoGrab = notedBlack = notedFirst = false; grabFailSince = blackSince = -1;
        {
            var (sw, sh) = Scaled();
            Note($"Started: {(app != null ? "one app window" : $"display {idx + 1}")}, {Codec.ToUpperInvariant()} {sw}×{sh} at {this.fps} fps, {bitrate / 1_000_000.0:0.#} Mbps");
        }
        if (Platform.Win) try { timeBeginPeriod(1); } catch { }      // 1 ms sleeps: frames go out on time instead of on Windows' 15.6 ms tick
        running = true;
        forceKey = true;
        var g = Interlocked.Increment(ref generation);
        thread = new Thread(() => Loop(g)) { IsBackground = true, Name = "Triage screen", Priority = ThreadPriority.AboveNormal };
        thread.Start();
    }

    public void Stop()
    {
        if (running && Platform.Win) try { timeEndPeriod(1); } catch { }
        running = false;
        Interlocked.Increment(ref generation);     // an old loop that hasn't noticed yet stops at its next check
        // wait for the loop to finish the frame it's on: disposing the encoder under it crashed the app
        var done = thread == null || thread.Join(3000);
        thread = null;
        if (done) encoder?.Dispose();              // (a loop stuck past 3 s keeps its encoder; dropping it is safer than a crash)
        encoder = null;
        Input.ReleaseHeld();                       // a drag the stream ended mid-way doesn't leave the button down
        DropFast();
    }

    /// A frame went missing on the way (or the phone asked): a fresh full picture soon. At most one per quarter second,
    /// like the Mac: on a busy link every drop asking for a big keyframe at once only makes more drops.
    public void RequestKeyframe() => keyWanted = true;

    /// The link's report on each frame, for the bitrate to follow.
    public void FrameSent(double ms) => Rate.Sent(ms);
    public void FrameDropped() => Rate.Dropped();

    /// The rate control moved: tell the encoder (or make a new one at the next keyframe if it won't change live),
    /// and scale the JPEG quality the same way.
    void Adapt(RateControl rate)
    {
        quality = (int)Math.Clamp(Math.Round(20 + (askedQuality - 20) * rate.Level), 20, askedQuality);
        if (encoder != null && !encoder.SetBitrate(rate.Bitrate)) { rebuild = true; keyWanted = true; }
    }

    (int w, int h) Scaled()
    {
        if (app is { } a) return (a.OutW, a.OutH);       // App mode: the phone's own size
        var scale = Math.Min(1.0, (double)maxWidth / Bounds.W);
        var w = Math.Max(320, (int)(Bounds.W * scale)) & ~1;
        var h = Math.Max(200, (int)(Bounds.H * scale)) & ~1;
        return (w, h);
    }

    int generation;

    /// The capture loop for one Start. Anything it throws ends this stream with a note, never the app.
    void Loop(int g)
    {
        try { LoopCore(g); }
        catch (Exception e) { if (g == generation) Note($"Screen capture stopped ({e.Message})"); }
    }

    void LoopCore(int g)
    {
        var (w, h) = Scaled();
        var stride = w * 4;
        var buf = new byte[stride * h];
        ulong lastSum = 0;
        var idleFrames = 0;
        var drain = 0;
        var sw = Stopwatch.StartNew();
        var rate = Rate;
        var interval = 1000.0 / rate.Fps;
        var next = 0.0;
        var lastKeyAt = double.NegativeInfinity;
        while (running && g == generation)
        {
            var now = sw.Elapsed.TotalMilliseconds;
            if (now < next) { Thread.Sleep(Math.Max(1, (int)(next - now))); continue; }
            if (rate.Tick(now / 1000)) { interval = 1000.0 / rate.Fps; Adapt(rate); }
            next = now + interval;
            TrackApp();
            var pr = PromptWatch.Current;
            if (PromptWatch.SaverClosedAt > saverNoted) { saverNoted = PromptWatch.SaverClosedAt; Note("Closed the screen saver so your phone can see the screen"); }
            if (pr != lastPrompt) { lastPrompt = pr; OnPrompt?.Invoke(pr); if (pr == null) keyWanted = true; }
            if (pr?.Kind == "secure" && SecureDesk.Available)
            {
                // a few pictures a second is plenty for a prompt; the phone only shows these while it's up
                if (now - sealedAt >= 300)
                {
                    sealedAt = now;
                    var (sw2, sh2) = (Math.Min(w, 1280) & ~1, (int)((double)h * Math.Min(w, 1280) / w) & ~1);
                    if (SecureDesk.SealedFrame(sw2, sh2, 70) is { } sf) OnSealedFrame?.Invoke(sf);
                }
                Thread.Sleep(50);
                continue;
            }
            bool grabbed; lock (grabLock) grabbed = Grab(buf, w, h);
            if (!grabbed)
            {
                if (grabFailSince < 0) grabFailSince = now;
                else if (!notedNoGrab && now - grabFailSince > 3000)
                {
                    notedNoGrab = true;
                    var why = Why();
                    Note("Can't capture the screen. " + why);
                    if (!PromptWatch.Secure) OnTrouble?.Invoke(why);     // a sign-in screen already has its own banner
                }
                Thread.Sleep(200); continue;
            }
            if (notedNoGrab) { notedNoGrab = false; Note("Screen capture is working again"); OnTrouble?.Invoke(null); }
            grabFailSince = -1;
            if (app == null && AllBlack(buf))
            {
                if (blackSince < 0) blackSince = now;
                else if (!notedBlack && now - blackSince > 3000) { notedBlack = true; Note("The picture is all black on the PC itself: is the display asleep or turned off?"); }
            }
            else { if (notedBlack) Note("The picture has content again"); notedBlack = false; blackSince = -1; }
            // only send a frame when the picture changed (or a fresh one was asked for); an idle desktop costs nothing
            var sum = Checksum(buf);
            // a wanted keyframe waits out the quarter second; the loop keeps grabbing, so a still screen re-sends its last picture
            var key = forceKey || (keyWanted && now - lastKeyAt >= 250);
            if (sum == lastSum && !key)
            {
                // the video encoder holds a few frames back: keep feeding the still picture until it's all out
                if (encoder != null && drain > 0) drain--;
                else if (++idleFrames < fps * 2) continue;
                else idleFrames = 0;
            }
            else drain = 8;
            lastSum = sum;
            forceKey = false;
            if (key) { keyWanted = false; lastKeyAt = now; }
            try
            {
                if (key && rebuild && encoder != null)
                {
                    // this encoder won't change its bitrate live: a new one at the new rate, starting on this keyframe
                    rebuild = false;
                    try { var fresh = new H264Encoder(w, h, rate.Fps, rate.Bitrate); encoder.Dispose(); encoder = fresh; } catch { }
                }
                if (encoder != null)
                {
                    try { foreach (var f in encoder.Encode(buf, stride, key)) { OnFrame?.Invoke(f); First(f.Length); } }
                    catch (Exception e) { encoder.Dispose(); encoder = null; Codec = "jpeg"; forceKey = true; Note($"Video encoder failed ({e.Message}); switched to pictures"); }     // video failed: carry on with pictures
                }
                else if (Hooks.EncodeJpeg?.Invoke(buf, w, h, stride, quality) is byte[] jpg)
                {
                    var frame = new byte[5 + jpg.Length];
                    frame[0] = 0x46;
                    frame[1] = (byte)(w >> 8); frame[2] = (byte)w; frame[3] = (byte)(h >> 8); frame[4] = (byte)h;
                    jpg.CopyTo(frame, 5);
                    OnFrame?.Invoke(frame);
                    First(frame.Length);
                }
            }
            catch (Exception e) { Note($"A frame failed ({e.Message})"); }
        }
    }

    void First(int bytes)
    {
        if (notedFirst) return;
        notedFirst = true;
        Note($"First frame sent ({bytes / 1024.0:0} KB)");
    }

    bool appGoneSent;

    /// App mode, every frame: follow the window as it moves or resizes (a cheap DWM call); say so once when it closes.
    void TrackApp()
    {
        if (app is not { } a) { appGoneSent = false; return; }
        if (!AppWindows.Alive(a.Id))
        {
            if (!appGoneSent) { appGoneSent = true; OnAppGone?.Invoke(a.Id); }
            return;
        }
        appGoneSent = false;
        var crop = AppFit.Crop(RectD.From(AppWindows.Bounds(new IntPtr(a.Id))), RectD.From(Bounds), (double)a.OutW / Math.Max(a.OutH, 1));
        if (crop != a.Crop) app = a with { Crop = crop };
    }

    /// The App mode crop in this display's pixels, and where it lands in the w × h picture.
    (Rect src, Rect dst)? Region(int w, int h)
    {
        if (app is not { } a) return null;
        var b = Bounds;
        var sx = (int)Math.Round(a.Crop.X) - b.X; var sy = (int)Math.Round(a.Crop.Y) - b.Y;
        var sw = Math.Clamp((int)Math.Round(a.Crop.W), 2, b.W); var sh = Math.Clamp((int)Math.Round(a.Crop.H), 2, b.H);
        sx = Math.Clamp(sx, 0, b.W - sw); sy = Math.Clamp(sy, 0, b.H - sh);
        var c = AppFit.Content(a.Crop, w, h);
        var dw = Math.Clamp((int)Math.Round(c.W), 2, w); var dh = Math.Clamp((int)Math.Round(c.H), 2, h);
        var dx = Math.Clamp((int)Math.Round(c.X), 0, w - dw); var dy = Math.Clamp((int)Math.Round(c.Y), 0, h - dh);
        return (new Rect(sx, sy, sw, sh), new Rect(dx, dy, dw, dh));
    }

    static unsafe ulong Checksum(byte[] b)
    {
        ulong s = 1469598103934665603;
        fixed (byte* p = b)
        {
            var q = (ulong*)p;
            var n = b.Length / 8;
            for (var i = 0; i < n; i += 61) s = (s ^ q[i]) * 1099511628211;
        }
        return s;
    }

    Duplication? dupl;
    bool duplFilled;
    long duplRetryAt;

    /// The fast path: the GPU's copy of the desktop (DXGI duplication). Only when the phone draws the pointer itself,
    /// since duplication leaves the pointer out. Falls back to GDI on the lock screen, UAC prompts and odd setups,
    /// and tries the GPU again a couple of seconds later.
    bool GrabFast(byte[] dst, int w, int h)
    {
        if (DrawCursor || PromptWatch.Secure) return false;
        if (dupl == null)
        {
            if (Environment.TickCount64 < duplRetryAt) return false;
            dupl = Duplication.Create(Bounds);
            duplFilled = false;
            if (dupl == null) { duplRetryAt = Environment.TickCount64 + 5000; return false; }
        }
        var reg = Region(w, h);
        if (dupl.Grab(dst, w, h, 0, reg?.src, reg?.dst))
        {
            // An all-black GPU copy while the screen shows something (laptops with two graphics chips, some drivers): the
            // phone saw only its own pointer on black. GDI reads what's actually shown; try the GPU again in a minute.
            if (reg == null && AllBlack(dst) && Gdi(dst, w, h, Bounds, new Rect(0, 0, w, h), false) && !AllBlack(dst)) { DropFast(); duplRetryAt = Environment.TickCount64 + 60000; return true; }
            duplFilled = true; return true;
        }
        if (dupl.Broken) { dupl.Dispose(); dupl = null; duplRetryAt = Environment.TickCount64 + 2000; return false; }
        return duplFilled;          // nothing new on screen: the last picture still stands
    }

    static unsafe bool AllBlack(byte[] b)
    {
        fixed (byte* p = b)
        {
            var px = (uint*)p; var n = b.Length / 4;
            for (var i = 0; i < n; i += 997) if ((px[i] & 0x00F0F0F0) != 0) return false;
        }
        return true;
    }

    void DropFast() { dupl?.Dispose(); dupl = null; duplFilled = false; duplRetryAt = 0; }

    /// GDI capture of the shown display, scaled down, with the mouse pointer drawn in.
    readonly object grabLock = new();

    bool Grab(byte[] dst, int w, int h)
    {
        if (!Platform.Win) return false;
        if (GrabFast(dst, w, h)) return true;
        var b = Bounds;
        // App mode: the window's part of the display, into its spot in the picture (bars stay black)
        var reg = Region(w, h);
        var src = reg is { } rg ? new Rect(b.X + rg.src.X, b.Y + rg.src.Y, rg.src.W, rg.src.H) : b;
        var to = reg?.dst ?? new Rect(0, 0, w, h);
        // Windows' approval screen: this app sees nothing of it (the prompt helper sends its own sealed pictures)
        if (PromptWatch.Secure) return false;
        return Gdi(dst, w, h, src, to, DrawCursor);
    }

    /// GDI capture of src into the w × h picture at to, with the pointer drawn in when asked. Also run by the helper.
    /// Why GDI last refused (Win32 error), for the Connection Log.
    public static int LastGdiError;

    public static bool Gdi(byte[] dst, int w, int h, Rect src, Rect to, bool drawCursor)
    {
        var screen = GetDC(IntPtr.Zero);
        if (screen == IntPtr.Zero) return false;
        var mem = CreateCompatibleDC(screen);
        var bmi = new BITMAPINFO { biSize = 40, biWidth = w, biHeight = -h, biPlanes = 1, biBitCount = 32 };
        var dib = CreateDIBSection(mem, ref bmi, 0, out var bits, IntPtr.Zero, 0);
        var old = SelectObject(mem, dib);
        try
        {
            SetStretchBltMode(mem, 4);              // HALFTONE: smooth downscale
            SetBrushOrgEx(mem, 0, 0, IntPtr.Zero);
            if (to.W != w || to.H != h) PatBlt(mem, 0, 0, w, h, 0x00000042);                                       // BLACKNESS
            if (!StretchBlt(mem, to.X, to.Y, to.W, to.H, screen, src.X, src.Y, src.W, src.H, 0x00CC0020 | 0x40000000)) { LastGdiError = Marshal.GetLastWin32Error(); return false; }   // SRCCOPY | CAPTUREBLT
            var ci = new CURSORINFO { cbSize = Marshal.SizeOf<CURSORINFO>() };
            if (drawCursor && GetCursorInfo(ref ci) && (ci.flags & 1) != 0 && GetIconInfo(ci.hCursor, out var ii))
            {
                var sx = (double)to.W / src.W; var sy = (double)to.H / src.H;
                var x = to.X + (int)((ci.ptScreenPos.x - src.X - ii.xHotspot) * sx);
                var y = to.Y + (int)((ci.ptScreenPos.y - src.Y - ii.yHotspot) * sy);
                DrawIconEx(mem, x, y, ci.hCursor, (int)(32 * sx * 1.4), (int)(32 * sy * 1.4), 0, IntPtr.Zero, 3);
                if (ii.hbmMask != IntPtr.Zero) DeleteObject(ii.hbmMask);
                if (ii.hbmColor != IntPtr.Zero) DeleteObject(ii.hbmColor);
            }
            GdiFlush();
            Marshal.Copy(bits, dst, 0, w * h * 4);
            return true;
        }
        finally
        {
            SelectObject(mem, old);
            DeleteObject(dib);
            DeleteDC(mem);
            ReleaseDC(IntPtr.Zero, screen);
        }
    }

    public byte[]? Screenshot()
    {
        var b = Bounds.W > 0 ? Bounds : Displays().First(d => d.main).r;
        var buf = new byte[b.W * b.H * 4];
        bool ok;
        // the stream's frames and this one take turns: the stream never sees the screenshot's area for a frame
        lock (grabLock)
        {
            var keep = Bounds; Bounds = b;
            var keepCursor = DrawCursor; DrawCursor = true;     // GDI, with the pointer
            var keepApp = app; app = null;                       // the whole display, App mode or not
            ok = Grab(buf, b.W, b.H);
            app = keepApp;
            DrawCursor = keepCursor;
            Bounds = keep;
        }
        return ok ? Hooks.EncodePng?.Invoke(buf, b.W, b.H, b.W * 4) : null;
    }

    // MARK: P/Invoke

    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int left, top, right, bottom; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct MONITORINFOEX { public int cbSize; public RECT rcMonitor, rcWork; public uint dwFlags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    delegate bool MonitorEnum(IntPtr h, IntPtr dc, ref RECT rc, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonitorEnum cb, IntPtr data);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);
    [StructLayout(LayoutKind.Sequential)] struct BITMAPINFO { public int biSize, biWidth, biHeight; public short biPlanes, biBitCount; public int biCompression, biSizeImage, biXPelsPerMeter, biYPelsPerMeter, biClrUsed, biClrImportant; }
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] struct CURSORINFO { public int cbSize, flags; public IntPtr hCursor; public POINT ptScreenPos; }
    [StructLayout(LayoutKind.Sequential)] struct ICONINFO { public bool fIcon; public int xHotspot, yHotspot; public IntPtr hbmMask, hbmColor; }
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc, ref BITMAPINFO bmi, uint usage, out IntPtr bits, IntPtr section, uint offset);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool PatBlt(IntPtr dc, int x, int y, int w, int h, uint rop);
    [DllImport("kernel32.dll")] static extern uint WTSGetActiveConsoleSessionId();
    [DllImport("wtsapi32.dll", SetLastError = true)] static extern bool WTSQuerySessionInformation(IntPtr server, uint session, int cls, out IntPtr buf, out uint bytes);
    [DllImport("wtsapi32.dll")] static extern void WTSFreeMemory(IntPtr p);
    [DllImport("gdi32.dll", SetLastError = true)] static extern bool StretchBlt(IntPtr dst, int x, int y, int w, int h, IntPtr src, int sx, int sy, int sw, int sh, uint rop);
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
    [DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
    [DllImport("gdi32.dll")] static extern int SetStretchBltMode(IntPtr dc, int mode);
    [DllImport("gdi32.dll")] static extern bool SetBrushOrgEx(IntPtr dc, int x, int y, IntPtr old);
    [DllImport("gdi32.dll")] static extern bool GdiFlush();
    [DllImport("user32.dll")] static extern bool GetCursorInfo(ref CURSORINFO ci);
    [DllImport("user32.dll")] static extern bool GetIconInfo(IntPtr h, out ICONINFO ii);
    [DllImport("user32.dll")] static extern bool DrawIconEx(IntPtr dc, int x, int y, IntPtr icon, int w, int h, int step, IntPtr brush, int flags);
}

/// Mouse and keyboard from the phone. The phone speaks Mac (⌘ for shortcuts): ⌘ becomes Ctrl here, ⌥ Alt.
/// The phone's pixel scrolls as wheel units (120 = one notch), carrying fractions so slow scrolls aren't lost.
public sealed class WheelCarry
{
    public const double PerPixel = 2.4;
    double rx, ry;

    /// Returns the (horizontal, vertical) wheel amounts to send now. Horizontal is flipped: HWHEEL's positive is right.
    public (int x, int y) Add(double dx, double dy, bool fresh = false)
    {
        if (fresh) rx = ry = 0;
        if (!double.IsFinite(dx)) dx = 0;
        if (!double.IsFinite(dy)) dy = 0;
        ry += dy * PerPixel; rx += -dx * PerPixel;
        var y = Math.Clamp(Math.Truncate(ry), -120_000, 120_000); var x = Math.Clamp(Math.Truncate(rx), -120_000, 120_000);
        ry -= y; rx -= x;
        return ((int)x, (int)y);
    }
}

public static class Input
{
    static readonly object gate = new();
    static bool leftDown, rightDown;
    static DateTime lastClick = DateTime.MinValue;
    static readonly WheelCarry wheel = new();

    public static (int x, int y) Cursor()
    {
        if (!Platform.Win) return (0, 0);
        GetCursorPos(out var p);
        return (p.x, p.y);
    }

    /// One worker applies every batch in the order it came (on the thread pool, two batches could swap: a button
    /// up before its down left it held, or Ctrl stuck on).
    static readonly System.Threading.Channels.Channel<Action> work =
        System.Threading.Channels.Channel.CreateUnbounded<Action>(new System.Threading.Channels.UnboundedChannelOptions { SingleReader = true });

    static Input()
    {
        _ = Task.Run(async () =>
        {
            await foreach (var a in work.Reader.ReadAllAsync())
                try { lock (gate) a(); } catch { }
        });
    }

    public static void Handle(JsonArray events)
    {
        if (!Platform.Win) return;
        work.Writer.TryWrite(() =>
        {
            foreach (var e in events)
                if (e is JsonObject o) try { One(o); } catch { }
        });
    }

    /// The phone went away (or the screen stopped) mid-drag: let go of any mouse button it was holding.
    public static void ReleaseHeld()
    {
        if (!Platform.Win) return;
        work.Writer.TryWrite(() =>
        {
            if (leftDown) { Mouse(0x0004, 0); leftDown = false; }
            if (rightDown) { Mouse(0x0010, 0); rightDown = false; }
        });
    }

    /// The prompt helper, after a break in the phone's batches: let go of modifiers and mouse buttons.
    public static void ReleaseAllHere()
    {
        lock (gate)
        {
            foreach (var vk in new ushort[] { 0x10, 0x11, 0x12, 0x5B }) Key(vk, false);
            Mouse(0x0004, 0); Mouse(0x0010, 0);                  // left up, right up
        }
    }

    /// The prompt helper: the phone's events, right here on this thread (which sits on the prompt's desktop).
    public static void HandleHere(JsonArray events)
    {
        lock (gate)
            foreach (var e in events)
                if (e is JsonObject o) try { One(o); } catch { }
    }

    static Rect Display => Screen.Shared.Bounds.W > 0 ? Screen.Shared.Bounds : Screen.Displays().First(d => d.main).r;

    static (int, int) Clamp(int x, int y)
    {
        var d = Display;
        return (Math.Clamp(x, d.X, d.X + d.W - 1), Math.Clamp(y, d.Y, d.Y + d.H - 1));
    }

    public static void BringPointerHome()
    {
        if (!Platform.Win) return;
        var d = Display;
        var (x, y) = Cursor();
        if (x < d.X || y < d.Y || x >= d.X + d.W || y >= d.Y + d.H) SetCursorPos(d.X + d.W / 2, d.Y + d.H / 2);
    }

    static List<ushort> Mods(JsonObject e)
    {
        var r = new List<ushort>();
        foreach (var m in e.Strs("mods"))
            switch (m)
            {
                case "cmd": case "ctrl": if (!r.Contains(0x11)) r.Add(0x11); break;   // VK_CONTROL
                case "opt": case "alt": r.Add(0x12); break;                           // VK_MENU
                case "shift": r.Add(0x10); break;
                case "win": r.Add(0x5B); break;                                       // VK_LWIN
            }
        return r;
    }

    static void One(JsonObject e)
    {
        var k = e.Str("k") ?? "";
        switch (k)
        {
            case "move":
            {
                if (Screen.Shared.App is { } a)     // App mode: 0…1 across the window's picture
                {
                    var (ax, ay) = AppFit.Map(e.Dbl("x") ?? 0, e.Dbl("y") ?? 0, a.Crop, a.OutW, a.OutH);
                    var (cx2, cy2) = Clamp((int)Math.Round(ax), (int)Math.Round(ay));
                    SetCursorPos(cx2, cy2);
                    break;
                }
                var d = Display;
                var (x, y) = Clamp(d.X + (int)(d.W * (e.Dbl("x") ?? 0)), d.Y + (int)(d.H * (e.Dbl("y") ?? 0)));
                SetCursorPos(x, y);
                break;
            }
            case "moveBy":
            {
                var (cx, cy) = Cursor();
                // the phone sends Mac points; a Windows display is usually denser, so scale by its DPI
                var scale = Dpi() / 96.0;
                var (x, y) = Clamp(cx + (int)Math.Round((e.Dbl("dx") ?? 0) * scale), cy + (int)Math.Round((e.Dbl("dy") ?? 0) * scale));
                // App mode with the cursor: the pointer stays inside the window you're looking at, never off on a
                // screen the phone can't see
                if (Screen.Shared.App is { } ap)
                {
                    var c0 = ap.Crop;
                    if (!c0.Contains(cx, cy)) { x = (int)Math.Round(c0.X + c0.W / 2); y = (int)Math.Round(c0.Y + c0.H / 2); }
                    x = (int)Math.Clamp(x, Math.Ceiling(c0.X), Math.Floor(c0.X + c0.W - 1));
                    y = (int)Math.Clamp(y, Math.Ceiling(c0.Y), Math.Floor(c0.Y + c0.H - 1));
                }
                SetCursorPos(x, y);
                break;
            }
            case "down":
            case "up":
            {
                var right = e.Str("b") == "right";
                var mods = Mods(e);
                if (k == "down") { foreach (var m in mods) Key(m, true); }
                if (k == "down")
                {
                    if ((DateTime.Now - lastClick).TotalMilliseconds > GetDoubleClickTime()) lastClick = DateTime.Now;
                    if (right) rightDown = true; else leftDown = true;
                }
                else { if (right) rightDown = false; else leftDown = false; }
                uint flag = right ? (k == "down" ? 0x0008u : 0x0010u) : (k == "down" ? 0x0002u : 0x0004u);
                Mouse(flag, 0);
                if (k == "up") { foreach (var m in Enumerable.Reverse(mods)) Key(m, false); }
                break;
            }
            case "click":
            {
                var b = e.Str("b") == "right" ? "right" : "left";
                var mods = e["mods"]?.DeepClone();
                One(new JsonObject { ["k"] = "down", ["b"] = b, ["mods"] = mods });
                One(new JsonObject { ["k"] = "up", ["b"] = b, ["mods"] = mods?.DeepClone() });
                break;
            }
            case "scroll":
            {
                // small wheel steps every frame (not 120s), fractions carried: Chrome and Edge scroll by the pixel
                var (wx, wy) = wheel.Add(e.Dbl("dx") ?? 0, e.Dbl("dy") ?? 0, e.Str("ph") == "began" || e.Str("mph") == "begin");
                if (wy != 0) Mouse(0x0800, wy);          // MOUSEEVENTF_WHEEL
                if (wx != 0) Mouse(0x01000, wx);         // MOUSEEVENTF_HWHEEL
                break;
            }
            case "key":
            {
                var name = (e.Str("key") ?? "").ToLowerInvariant();
                if (!Vk.TryGetValue(name, out var vk)) return;
                var mods = Mods(e);
                // ⌘← / ⌘→ mean Home / End on a Mac; ⌘⌫ deletes the line: translate the common ones
                if (e.Strs("mods").Contains("cmd") && !e.Strs("mods").Contains("ctrl"))
                {
                    if (name == "left") { mods.Remove(0x11); vk = 0x24; }
                    else if (name == "right") { mods.Remove(0x11); vk = 0x23; }
                    else if (name == "q") { mods.Remove(0x11); mods.Add(0x12); vk = 0x73; }            // ⌘Q → Alt+F4
                    else if (name == "space") { mods.Remove(0x11); vk = 0x5B; }                       // ⌘Space → Start
                    else if (name == "tab") { mods.Remove(0x11); mods.Add(0x12); }                    // ⌘Tab → Alt+Tab
                }
                foreach (var m in mods) Key(m, true);
                Key(vk, true); Key(vk, false);
                foreach (var m in Enumerable.Reverse(mods)) Key(m, false);
                break;
            }
            case "media":
                Media(e.Str("key") ?? "");
                break;
            case "text":
                foreach (var ch in e.Str("s") ?? "")
                {
                    if (ch == '\n') { Key(0x0D, true); Key(0x0D, false); continue; }
                    Unicode(ch);
                }
                break;
        }
    }

    static void Media(string key)
    {
        ushort? vk = key switch
        {
            "f7" => 0xB1, "f8" => 0xB3, "f9" => 0xB0, "f10" => 0xAD, "f11" => 0xAE, "f12" => 0xAF,
            "f4" => 0x5B, "f3" => null, _ => null,
        };
        if (key == "f3") { Key(0x5B, true); Key(0x09, true); Key(0x09, false); Key(0x5B, false); return; }   // Task View
        if (vk is ushort v) { Key(v, true); Key(v, false); }
    }

    static double Dpi()
    {
        try { return GetDpiForSystem(); } catch { return 96; }
    }

    static readonly Dictionary<string, ushort> Vk = Build();

    static Dictionary<string, ushort> Build()
    {
        var m = new Dictionary<string, ushort>
        {
            ["return"] = 0x0D, ["enter"] = 0x0D, ["tab"] = 0x09, ["space"] = 0x20, ["delete"] = 0x08, ["backspace"] = 0x08,
            ["escape"] = 0x1B, ["esc"] = 0x1B, ["forwarddelete"] = 0x2E, ["home"] = 0x24, ["end"] = 0x23, ["pageup"] = 0x21, ["pagedown"] = 0x22,
            ["left"] = 0x25, ["up"] = 0x26, ["right"] = 0x27, ["down"] = 0x28, ["insert"] = 0x2D, ["printscreen"] = 0x2C,
            ["volumeup"] = 0xAF, ["volumedown"] = 0xAE, ["mute"] = 0xAD, ["win"] = 0x5B, ["menu"] = 0x5D,
            ["-"] = 0xBD, ["="] = 0xBB, ["["] = 0xDB, ["]"] = 0xDD, ["\\"] = 0xDC, [";"] = 0xBA, ["'"] = 0xDE, [","] = 0xBC,
            ["."] = 0xBE, ["/"] = 0xBF, ["`"] = 0xC0,
        };
        for (var c = 'a'; c <= 'z'; c++) m[c.ToString()] = (ushort)char.ToUpper(c);
        for (var c = '0'; c <= '9'; c++) m[c.ToString()] = c;
        for (var i = 1; i <= 12; i++) m["f" + i] = (ushort)(0x70 + i - 1);
        return m;
    }

    static readonly HashSet<ushort> Extended = new() { 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x2D, 0x2E, 0x5B, 0x5D, 0xA3, 0xA5 };

    static void Key(ushort vk, bool down)
    {
        var ki = new Platform.KEYBDINPUT { wVk = vk, wScan = (ushort)MapVirtualKey(vk, 0), dwFlags = (down ? 0u : 2u) | (Extended.Contains(vk) ? 1u : 0u) };
        Platform.SendInput(1, new[] { new Platform.INPUT { type = 1, ki = ki } }, Marshal.SizeOf<Platform.INPUT>());
    }

    static void Unicode(char c)
    {
        var a = new Platform.INPUT { type = 1, ki = new Platform.KEYBDINPUT { wScan = c, dwFlags = 0x0004 } };
        var b = new Platform.INPUT { type = 1, ki = new Platform.KEYBDINPUT { wScan = c, dwFlags = 0x0004 | 0x0002 } };
        Platform.SendInput(2, new[] { a, b }, Marshal.SizeOf<Platform.INPUT>());
    }

    static void Mouse(uint flags, int data)
    {
        var i = new Platform.INPUT { type = 0, mi = new Platform.MOUSEINPUT { dwFlags = flags, mouseData = unchecked((uint)data) } };
        Platform.SendInput(1, new[] { i }, Marshal.SizeOf<Platform.INPUT>());
    }

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern uint GetDoubleClickTime();
    [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
    [DllImport("user32.dll")] static extern uint GetDpiForSystem();
}

/// The desktop requests: screenStart/Stop, keyframe, displays, screenshot, running apps, launching, clipboard.
public static class Ops
{
    public static readonly HashSet<string> Names = new() { "screenStart", "screenStop", "keyframe", "displays", "screenshot", "runningApps", "activate", "launchables", "launch", "clipSync", "pasteOnMac", "appWindows", "screenSound" };

    public static async Task<D?> Handle(string op, JsonObject a, Session s)
    {
        if (!Names.Contains(op)) return null;
        if (RemoteServer.Shared.Access(s.DeviceID) != RemoteMode.Full && RemoteServer.Shared.Mode == RemoteMode.Full)
            throw new RemoteError("This phone is set to View only. Change it in Triage › Settings › Phone on the PC, under Paired phones.");
        if (RemoteServer.Shared.Mode != RemoteMode.Full)
            throw new RemoteError("Remote desktop needs Full control. Turn it on in Triage › Settings › iPhone on the PC.");
        switch (op)
        {
            case "displays":
                return new D { ["displays"] = Screen.Displays().Select((d, i) => new D { ["id"] = i, ["name"] = d.name, ["w"] = d.r.W, ["h"] = d.r.H, ["main"] = d.main }).ToList(), ["current"] = Screen.Shared.DisplayIndex };
            case "screenStart":
            {
                if (RemoteServer.Shared.ScreenBusy(s) is string other)
                    throw new RemoteError($"Another phone ({other}) is using the screen. Stop it there, or in Triage › Settings on the PC.");
                // App mode: one window, brought forward (and fitted to the phone), streamed at the phone's size
                var display = a.Int("display");
                (long id, Rect frame, int w, int h)? appWindow = null;
                var fitted = false;
                if (a.Long("app") is long wid)
                {
                    double vw = a.Dbl("viewW") ?? 390, vh = a.Dbl("viewH") ?? 844;
                    var f = AppWindows.Focus(wid, vw, vh, a.Bool("fit") ?? true) ?? throw new RemoteError("That window closed");
                    fitted = f.fitted;
                    display = AppWindows.DisplayIndex(f.frame);
                    var (ow, oh) = AppFit.Output(vw, vh, a.Dbl("viewScale") ?? 3, a.Int("maxWidth") ?? 1600);
                    appWindow = (wid, f.frame, ow, oh);
                }
                else AppWindows.Restore();
                Screen.Shared.Start(display, a.Int("fps") ?? 30, a.Int("maxWidth") ?? 1600, a.Dbl("quality") ?? 0.55, a.Str("codec") ?? "jpeg", a.Int("bitrate") ?? 6_000_000, !(a.Bool("localCursor") ?? false), appWindow);
                RemoteServer.Shared.StartWatching(s);
                if (appWindow == null) Input.BringPointerHome();
                var b = Screen.Shared.Bounds;
                var reply = new D { ["display"] = Screen.Shared.DisplayIndex, ["w"] = b.W, ["h"] = b.H, ["codec"] = Screen.Shared.Codec, ["input"] = true, ["localCursor"] = !Screen.Shared.DrawCursor, ["sound"] = true };
                if (appWindow is { } aw) { reply["app"] = aw.id; reply["fitted"] = fitted; }
                return reply;
            }
            case "keyframe": Screen.Shared.RequestKeyframe(); return new D();
            case "appWindows":      // App mode's switcher; "watch" pushes "windows" when one opens or closes
            {
                s.AppWatch = a.Bool("watch") ?? false;
                var wins = await Task.Run(AppWindows.List);
                RemoteServer.Shared.AppWatchChanged(AppWindows.Signature(wins));
                return AppWindows.Wire(wins);
            }
            case "screenSound":      // the PC's sound, for the phone that has the screen; "quiet" turns the PC's own speakers off meanwhile
                if (a.Bool("on") == true)
                {
                    if (!RemoteServer.Shared.IsWatching(s)) throw new RemoteError("Start the remote screen first");
                    var why = SoundShare.Shared.Owner == s.Id ? SoundShare.Shared.Problem : await Task.Run(() => SoundShare.Shared.Start(s.Id, p => s.PushSound(p)));
                    if (!RemoteServer.Shared.IsWatching(s)) SoundShare.Shared.Stop(s.Id);      // the screen closed meanwhile
                    var quiet = why == null && SoundShare.Shared.Quiet(a.Bool("quiet") == true) && a.Bool("quiet") == true;
                    return new D { ["on"] = why == null, ["quiet"] = quiet, ["why"] = why ?? "" };
                }
                SoundShare.Shared.Stop(s.Id);
                return new D { ["on"] = false };
            case "screenStop": RemoteServer.Shared.StopWatching(s); return new D();
            case "screenshot":
            {
                var png = await Task.Run(Screen.Shared.Screenshot) ?? throw new RemoteError("Couldn't take a screenshot");
                return new D { ["png"] = Convert.ToBase64String(png) };
            }
            case "runningApps": return new D { ["apps"] = Windows.Running() };
            case "activate":
                if (a.Int("pid") is int pid && Windows.Activate(pid)) return new D();
                throw new RemoteError("That app quit");
            case "launchables": return new D { ["apps"] = await Task.Run(Windows.Launchables) };
            case "launch":
            {
                var p = a.Str("path");
                if (p == null || !(p.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase) || p.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) || p.StartsWith("shell:"))) throw new RemoteError("Not an app");
                Platform.Open(p);
                RemoteServer.Shared.Record(s.DeviceName, "Opened " + Path.GetFileNameWithoutExtension(p));
                return new D();
            }
            case "clipSync":
                s.ClipSync = a.Bool("on") ?? true;
                RemoteServer.Shared.ClipboardWatchChanged();
                return new D { ["text"] = Platform.ClipboardText() ?? "" };
            case "pasteOnMac":
            {
                var t = a.Str("text");
                if (string.IsNullOrEmpty(t)) throw new RemoteError("Nothing to paste");
                ClipboardStore.Shared.CopyText(t);
                await Task.Delay(80);
                Input.Handle(new JsonArray(new JsonObject { ["k"] = "key", ["key"] = "v", ["mods"] = new JsonArray("cmd") }));
                return new D();
            }
        }
        return null;
    }
}

/// Top-level windows people switch between, and the Start menu's apps.
public static class Windows
{
    public static List<D> Running()
    {
        var r = new Dictionary<int, D>();
        if (!Platform.Win) return new();
        var fg = GetForegroundWindow();
        GetWindowThreadProcessId(fg, out var fgPid);
        EnumWindows((h, _) =>
        {
            if (!IsWindowVisible(h) || GetWindowTextLength(h) == 0 || GetWindow(h, 4) != IntPtr.Zero) return true;    // GW_OWNER
            if ((GetWindowLong(h, -20) & 0x80) != 0) return true;                                                     // tool windows
            GetWindowThreadProcessId(h, out var pid);
            if (r.ContainsKey((int)pid) || pid == Environment.ProcessId) return true;
            try
            {
                using var p = Process.GetProcessById((int)pid);
                var name = p.MainModule?.FileVersionInfo.FileDescription;
                if (string.IsNullOrWhiteSpace(name)) name = p.ProcessName;
                if (p.ProcessName.Equals("ApplicationFrameHost", StringComparison.OrdinalIgnoreCase)) return true;
                r[(int)pid] = new D { ["name"] = name, ["bundle"] = p.MainModule?.FileName ?? p.ProcessName, ["active"] = pid == fgPid, ["pid"] = (int)pid };
            }
            catch { }
            return true;
        }, IntPtr.Zero);
        return r.Values.OrderBy(d => (string)d["name"]!).ToList();
    }

    public static bool Activate(int pid)
    {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, _) =>
        {
            GetWindowThreadProcessId(h, out var p);
            if (p == pid && IsWindowVisible(h) && GetWindowTextLength(h) > 0 && GetWindow(h, 4) == IntPtr.Zero) { found = h; return false; }
            return true;
        }, IntPtr.Zero);
        if (found == IntPtr.Zero) return false;
        if (IsIconic(found)) ShowWindow(found, 9);
        // Windows only lets the foreground app hand the foreground away; a synthetic Alt tap counts as "the user did something"
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        return SetForegroundWindow(found);
    }

    public static List<D> Launchables()
    {
        var dirs = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu),
            Environment.GetFolderPath(Environment.SpecialFolder.StartMenu),
        };
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var o = new List<D>();
        foreach (var d in dirs.Where(Directory.Exists))
        {
            foreach (var f in Directory.EnumerateFiles(d, "*.lnk", new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true }))
            {
                var n = Path.GetFileNameWithoutExtension(f);
                var low = n.ToLowerInvariant();
                if (low.Contains("uninstall") || low.Contains("readme") || low.Contains("help") || low.Contains("website") || !seen.Add(n)) continue;
                o.Add(new D { ["name"] = n, ["path"] = f });
            }
        }
        return o.OrderBy(x => (string)x["name"]!, StringComparer.OrdinalIgnoreCase).ToList();
    }

    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int idx);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
}
