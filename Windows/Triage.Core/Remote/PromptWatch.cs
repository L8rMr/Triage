using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace Triage.Remote;

/// What's in front that Windows won't let an ordinary app touch: the approval screen (UAC, which Windows draws on a
/// separate, protected desktop), or a window running as administrator (Windows drops input sent to it from below).
public static class PromptWatch
{
    /// kind: "secure" (approval or sign-in screen) or "admin" (a window running as administrator).
    public sealed record Prompt(string Kind, string App);

    static Prompt? cached;
    static long checkedAt;

    /// Checked at most every quarter second; cheap calls.
    public static Prompt? Current
    {
        get
        {
            if (!Platform.Win) return null;
            var now = Environment.TickCount64;
            if (now - checkedAt < 250) return cached;
            checkedAt = now;
            try { cached = Check(); } catch { cached = null; }
            return cached;
        }
    }

    public static bool Secure => Current?.Kind == "secure";
    public static bool Blocked => Current != null;

    static Prompt? Check()
    {
        // the approval screen lives on its own desktop: this app can't even open it
        var d = OpenInputDesktop(0, false, 0x0001);         // DESKTOP_READOBJECTS
        if (d == IntPtr.Zero) { InputDeskError = Marshal.GetLastWin32Error(); InputDesk = null; return new Prompt("secure", "Windows"); }
        InputDeskError = 0;
        try
        {
            var name = DeskName(d);
            InputDesk = name;
            // the screen saver runs on a desktop of its own that nothing can see or type into: close it (an unlocked
            // PC's saver closes like any window), and the picture is back on the next check
            if (string.Equals(name, "Screen-saver", StringComparison.OrdinalIgnoreCase))
            {
                if (CloseSaver()) { SaverClosedAt = Environment.TickCount64; return null; }
                return new Prompt("secure", "Windows");
            }
            if (!string.Equals(name, "Default", StringComparison.OrdinalIgnoreCase)) return new Prompt("secure", "Windows");
        }
        finally { CloseDesktop(d); }
        if (Elevated(Environment.ProcessId)) return null;    // running as administrator: nothing is above it
        var fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return null;
        GetWindowThreadProcessId(fg, out var pid);
        if (pid == 0 || !Elevated((int)pid)) return null;
        string app;
        try { using var p = Process.GetProcessById((int)pid); app = p.ProcessName; } catch { app = "An app"; }
        return new Prompt("admin", app);
    }

    /// The desktop Windows shows right now ("Default", "Winlogon", "Screen-saver"); null when it can't even be opened.
    public static string? InputDesk { get; private set; }
    /// Why Windows wouldn't open its current desktop (Win32 error), for the Connection Log.
    public static int InputDeskError { get; private set; }
    /// When Triage last closed the screen saver (TickCount64), for the Connection Log.
    public static long SaverClosedAt;

    /// Closes a running screen saver the way Microsoft documents it: post WM_CLOSE to its windows on its desktop.
    static bool CloseSaver()
    {
        var sd = OpenDesktop("Screen-saver", 0, false, 0x0001 | 0x0040 | 0x0080);   // READOBJECTS | ENUMERATE | WRITEOBJECTS
        if (sd == IntPtr.Zero) return false;
        var any = false;
        try
        {
            EnumDesktopWindows(sd, (h, _) => { if (IsWindowVisible(h)) { PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero); any = true; } return true; }, IntPtr.Zero);   // WM_CLOSE
        }
        finally { CloseDesktop(sd); }
        return any;
    }

    /// The desktop's name, from the Unicode (W) call: the plain import bound the ANSI one, so "Default" came back
    /// as "敄慦汵" and Triage thought every unlocked screen was a protected one (a black remote screen).
    public static string? DeskName(IntPtr desk)
    {
        var buf = new byte[512];
        return GetUserObjectInformation(desk, 2, buf, buf.Length, out var n) ? Encoding.Unicode.GetString(buf, 0, Math.Max(0, (int)n - 2)) : null;   // UOI_NAME
    }

    /// Runs as administrator, or can't even be looked at from here (which only happens to elevated processes).
    static bool Elevated(int pid)
    {
        var h = OpenProcess(0x1000, false, pid);              // PROCESS_QUERY_LIMITED_INFORMATION
        if (h == IntPtr.Zero) return true;
        try
        {
            if (!OpenProcessToken(h, 0x0008, out var t)) return true;   // TOKEN_QUERY
            try
            {
                var v = 0;
                return GetTokenInformation(t, 20, ref v, 4, out _) && v != 0;   // TokenElevation
            }
            finally { CloseHandle(t); }
        }
        finally { CloseHandle(h); }
    }

    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr OpenDesktop(string name, uint flags, bool inherit, uint access);
    delegate bool EnumWin(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desk, EnumWin f, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", EntryPoint = "GetUserObjectInformationW", SetLastError = true)] static extern bool GetUserObjectInformation(IntPtr h, int index, byte[] info, int len, out uint needed);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr p, uint access, out IntPtr t);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr t, int cls, ref int info, int len, out int ret);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
}
