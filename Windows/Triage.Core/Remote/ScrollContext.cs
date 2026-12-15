using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Triage.Remote;

/// Tells a watching phone whether the pointer is over something that scrolls (a web page, a list), so Finger mode
/// can scroll with one finger there. Checked when the foreground window changes and at most 5 times a second while
/// the pointer moves; sent only when the answer changes. If UI Automation can't say, it goes by the app alone.
public sealed class ScrollContext
{
    public readonly record struct Ctx(bool Scrollable, string App, bool Browser);

    readonly object gate = new();
    Ctx? last;
    IntPtr lastFg;
    DateTime lastCheck = DateTime.MinValue;
    int busy;

    /// Process names of browsers, and the short name the phone shows.
    static readonly Dictionary<string, string> Browsers = new(StringComparer.OrdinalIgnoreCase)
    {
        ["chrome"] = "Chrome", ["msedge"] = "Edge", ["firefox"] = "Firefox", ["brave"] = "Brave", ["opera"] = "Opera",
        ["opera_gx"] = "Opera GX", ["vivaldi"] = "Vivaldi", ["arc"] = "Arc", ["chromium"] = "Chromium", ["waterfox"] = "Waterfox",
        ["librewolf"] = "LibreWolf", ["zen"] = "Zen", ["iexplore"] = "Internet Explorer", ["comet"] = "Comet",
    };

    /// (shown name, browser?) for a process name: pure, so the smoke test checks it.
    public static (string app, bool browser) Classify(string process, string? title = null)
    {
        var p = Path.GetFileNameWithoutExtension(process ?? "");
        if (Browsers.TryGetValue(p, out var b)) return (b, true);
        var shown = string.IsNullOrWhiteSpace(title) ? p : title!;
        return (shown.Length > 40 ? shown[..40] : shown, false);
    }

    /// Forget what was sent, so a phone that starts watching gets the answer.
    public void Reset() { lock (gate) { last = null; lastFg = IntPtr.Zero; lastCheck = DateTime.MinValue; } }

    /// Called from the pointer timer; `send` gets the body to push when the answer changes.
    public void Tick(bool moved, int x, int y, Action<Ctx> send)
    {
        if (!Platform.Win) return;
        var fg = GetForegroundWindow();
        lock (gate)
        {
            var now = DateTime.UtcNow;
            if (fg == lastFg && !(moved && (now - lastCheck).TotalMilliseconds >= 200)) return;
            if (Interlocked.CompareExchange(ref busy, 1, 0) != 0) return;
            lastFg = fg; lastCheck = now;
        }
        Task.Run(() =>
        {
            try
            {
                var c = Detect(fg, x, y);
                lock (gate) { if (last == c) return; last = c; }
                send(c);
            }
            catch { }
            finally { Volatile.Write(ref busy, 0); }
        });
    }

    static Ctx Detect(IntPtr fg, int x, int y)
    {
        var name = "";
        try
        {
            GetWindowThreadProcessId(fg, out var pid);
            using var proc = Process.GetProcessById((int)pid);
            name = proc.ProcessName;
            try { var d = proc.MainModule?.FileVersionInfo.FileDescription; if (!string.IsNullOrWhiteSpace(d)) name = d!; } catch { }
            var (app, browser) = Classify(proc.ProcessName, name);
            var over = UnderPointer(x, y);
            return new Ctx(over ?? browser, app, browser);
        }
        catch { return new Ctx(false, name, false); }
    }

    // UI Automation over COM (Triage.Core isn't a WPF project, so no managed UIA). Vtable order as in UIAutomationClient.h.
    static IUIAutomation? uia;
    static bool uiaFailed;
    const int IsScrollPatternAvailable = 30034;

    /// Whether the element under the pointer, or one it sits in, can scroll; null when UI Automation can't say.
    public static bool? UnderPointer(int x, int y)
    {
        if (!Platform.Win || uiaFailed) return null;
        try
        {
            uia ??= (IUIAutomation)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("ff48dba4-60ef-4201-aa87-54103eef594e"), true)!)!;
            var el = uia.ElementFromPoint(new POINT { x = x, y = y });
            var walker = uia.ControlViewWalker;
            for (var i = 0; i < 25 && el != null; i++)
            {
                if (el.GetCurrentPropertyValue(IsScrollPatternAvailable) is bool b && b) return true;
                el = walker.GetParentElement(el);
            }
            return false;
        }
        catch (COMException) { return null; }
        catch (InvalidCastException) { uiaFailed = true; return null; }
        catch (TypeLoadException) { uiaFailed = true; return null; }
    }

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }

    [ComImport, Guid("30cbe57d-d9d0-452a-ab13-7ac5ac4825ee"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUIAutomation
    {
        void _CompareElements(); void _CompareRuntimeIds(); void _GetRootElement(); void _ElementFromHandle();
        IUIAutomationElement ElementFromPoint(POINT pt);
        void _GetFocusedElement(); void _GetRootElementBuildCache(); void _ElementFromHandleBuildCache();
        void _ElementFromPointBuildCache(); void _GetFocusedElementBuildCache(); void _CreateTreeWalker();
        IUIAutomationTreeWalker ControlViewWalker { get; }
    }

    [ComImport, Guid("d22108aa-8ac5-49a5-837b-37bbb3d7591e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUIAutomationElement
    {
        void _SetFocus(); void _GetRuntimeId(); void _FindFirst(); void _FindAll(); void _FindFirstBuildCache();
        void _FindAllBuildCache(); void _BuildUpdatedCache();
        [return: MarshalAs(UnmanagedType.Struct)] object GetCurrentPropertyValue(int propertyId);
    }

    [ComImport, Guid("4042c624-389c-4afc-a630-9df854a541fc"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUIAutomationTreeWalker
    {
        IUIAutomationElement? GetParentElement(IUIAutomationElement element);
    }

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
}
