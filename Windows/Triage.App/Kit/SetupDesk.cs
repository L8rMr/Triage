using System;
using System.Runtime.InteropServices;
using System.Threading;

namespace Triage.App;

/// The prompt helper's one-time setup screen. Like Windows' own approval screen it's a desktop of its own, which the
/// helper (running as the system) switches to: nothing else on the PC can see, capture, or click it. It shows the QR
/// code that carries the phone's prompt key, and goes back to your desktop when the phone checks in, when you press
/// Esc or click, or after two minutes.
static class SetupDesk
{
    static string title = "", line1 = "", line2 = "", line3 = "";
    static Action? removeOthers;
    static bool[,]? modules;
    static readonly WndProc proc = Proc;   // one for the life of the helper: the window class keeps pointing at it
    static bool registered;

    public static void Show(string payload, string pcName, Func<bool> phoneCheckedIn, Action forgetOthers)
    {
        using (var gen = new QRCoder.QRCodeGenerator())
        using (var data = gen.CreateQrCode(payload, QRCoder.QRCodeGenerator.ECCLevel.M))
        {
            var m = data.ModuleMatrix;
            modules = new bool[m.Count, m.Count];
            for (var y = 0; y < m.Count; y++) for (var x = 0; x < m.Count; x++) modules[x, y] = m[y][x];
        }
        removeOthers = forgetOthers;
        title = "Let your phone answer Windows prompts";
        line1 = $"On your phone, open Triage, start the remote screen of {pcName}, open the screen menu, tap Answer Windows prompts from this phone, and scan this code.";
        line2 = "This code lets that phone approve Windows prompts on this PC. Only scan it with your own phone. This screen closes by itself once your phone has it. Esc or a click closes it now.";
        line3 = "";

        // a desktop with a fresh random name that only the system can open: nothing else on the PC can draw on it,
        // look at it, or make one with the same name first
        var name = "TriageSetup-" + Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(16));
        if (!ConvertStringSecurityDescriptorToSecurityDescriptor("O:SYD:P(A;;GA;;;SY)", 1, out var sd, out _)) return;
        var sa = new SECURITY_ATTRIBUTES { nLength = Marshal.SizeOf<SECURITY_ATTRIBUTES>(), lpSecurityDescriptor = sd };
        var desk = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, ref sa);   // GENERIC_ALL
        LocalFree(sd);
        if (desk == IntPtr.Zero) return;
        var original = GetThreadDesktop(GetCurrentThreadId());
        try
        {
            if (!SetThreadDesktop(desk)) return;
            var hwnd = MakeWindow();
            if (hwnd == IntPtr.Zero) return;
            if (!SwitchDesktop(desk)) { DestroyWindow(hwnd); return; }
            SetTimer(hwnd, (IntPtr)1, 500, IntPtr.Zero);
            var until = Environment.TickCount64 + 120_000;
            while (GetMessage(out var msg, IntPtr.Zero, 0, 0) > 0)
            {
                // WM_TIMER: done when the phone checks in, after two minutes, or the moment anything switches away from
                // this screen (something could be trying to put a look-alike in its place)
                if (msg.message == 0x0113 && (phoneCheckedIn() || Environment.TickCount64 > until || !InFront(name))) { DestroyWindow(hwnd); continue; }
                TranslateMessage(ref msg);
                DispatchMessage(ref msg);
            }
        }
        finally
        {
            // back to your desktop, but only if this screen is still the one in front (never over Windows' own)
            var front = OpenInputDesktop(0, false, 0x0001);
            var ours = front != IntPtr.Zero && DeskName(front) == name;
            if (front != IntPtr.Zero) CloseDesktop(front);
            if (ours) { var d = OpenDesktop("Default", 0, false, 0x0100); if (d != IntPtr.Zero) { SwitchDesktop(d); CloseDesktop(d); } }
            SetThreadDesktop(original);          // a desktop can't close while a thread still sits on it
            CloseDesktop(desk);
        }
    }

    static bool InFront(string name)
    {
        var front = OpenInputDesktop(0, false, 0x0001);
        if (front == IntPtr.Zero) return false;
        try { return DeskName(front) == name; } finally { CloseDesktop(front); }
    }

    static IntPtr MakeWindow()
    {
        var wc = new WNDCLASSEX
        {
            cbSize = Marshal.SizeOf<WNDCLASSEX>(), lpfnWndProc = Marshal.GetFunctionPointerForDelegate(proc),
            hInstance = GetModuleHandle(null), lpszClassName = "TriageSetupDesk", hCursor = LoadCursor(IntPtr.Zero, 32512),
        };
        if (!registered) registered = RegisterClassEx(ref wc) != 0;
        var w = GetSystemMetrics(0); var h = GetSystemMetrics(1);
        var hwnd = CreateWindowEx(0x00000008, "TriageSetupDesk", "Triage", 0x90000000, 0, 0, w, h, IntPtr.Zero, IntPtr.Zero, wc.hInstance, IntPtr.Zero);   // TOPMOST; POPUP | VISIBLE
        if (hwnd != IntPtr.Zero) { SetForegroundWindow(hwnd); SetFocus(hwnd); }
        return hwnd;
    }

    static IntPtr Proc(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp)
    {
        switch (msg)
        {
            case 0x000F: Paint(hwnd); return IntPtr.Zero;                                   // WM_PAINT
            case 0x0100:                                                                    // WM_KEYDOWN
                if ((int)wp == 0x1B || (int)wp == 0x0D) DestroyWindow(hwnd);                // Esc, Enter
                else if ((int)wp == 0x2E && removeOthers != null)                           // Delete: forget every phone set up before
                {
                    removeOthers(); removeOthers = null;
                    line3 = "Done: every phone set up before this one can no longer answer prompts on this PC.";
                    InvalidateRect(hwnd, IntPtr.Zero, true);
                }
                return IntPtr.Zero;
            case 0x0201: DestroyWindow(hwnd); return IntPtr.Zero;                          // WM_LBUTTONDOWN
            case 0x0002: PostQuitMessage(0); return IntPtr.Zero;                            // WM_DESTROY
        }
        return DefWindowProc(hwnd, msg, wp, lp);
    }

    static void Paint(IntPtr hwnd)
    {
        var dc = BeginPaint(hwnd, out var ps);
        try
        {
            GetClientRect(hwnd, out var rc);
            var bg = CreateSolidBrush(0x0012100E);
            FillRect(dc, ref rc, bg); DeleteObject(bg);
            SetBkMode(dc, 1);
            var width = rc.right - rc.left; var height = rc.bottom - rc.top;
            var big = CreateFont(-Math.Max(28, height / 28), 0, 0, 0, 700, 0, 0, 0, 1, 0, 0, 5, 0, "Segoe UI");
            var small = CreateFont(-Math.Max(16, height / 52), 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, "Segoe UI");
            var margin = width / 10;
            var y = height / 12;
            var old = SelectObject(dc, big);
            SetTextColor(dc, 0x00FFFFFF);
            var r = new RECT { left = margin, top = y, right = width - margin, bottom = y + height / 10 };
            DrawText(dc, title, -1, ref r, 0x0001 | 0x0010);                                // CENTER | WORDBREAK
            SelectObject(dc, small);
            SetTextColor(dc, 0x00C8C8C8);
            r = new RECT { left = margin, top = y + height / 10, right = width - margin, bottom = y + height / 10 + height / 8 };
            DrawText(dc, line1, -1, ref r, 0x0001 | 0x0010);
            if (modules != null)
            {
                var n = modules.GetLength(0) + 8;                                           // four modules of quiet zone around
                var size = Math.Min(width, height) / 2;
                var cell = Math.Max(2, size / n);
                var qx = (width - cell * n) / 2; var qy = y + height / 4;
                var white = CreateSolidBrush(0x00FFFFFF); var black = CreateSolidBrush(0x00000000);
                var all = new RECT { left = qx, top = qy, right = qx + cell * n, bottom = qy + cell * n };
                FillRect(dc, ref all, white);
                for (var my = 0; my < n - 8; my++)
                    for (var mx = 0; mx < n - 8; mx++)
                        if (modules[mx, my])
                        {
                            var c = new RECT { left = qx + (mx + 4) * cell, top = qy + (my + 4) * cell, right = qx + (mx + 5) * cell, bottom = qy + (my + 5) * cell };
                            FillRect(dc, ref c, black);
                        }
                DeleteObject(white); DeleteObject(black);
                r = new RECT { left = margin, top = qy + cell * n + height / 30, right = width - margin, bottom = height };
                DrawText(dc, line2 + "\n\nPress Delete to stop every phone set up before from answering prompts here." + (line3.Length > 0 ? "\n\n" + line3 : ""), -1, ref r, 0x0001 | 0x0010);
            }
            SelectObject(dc, old);
            DeleteObject(big); DeleteObject(small);
        }
        finally { EndPaint(hwnd, ref ps); }
    }

    delegate IntPtr WndProc(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct WNDCLASSEX
    {
        public int cbSize; public uint style; public IntPtr lpfnWndProc; public int cbClsExtra, cbWndExtra;
        public IntPtr hInstance, hIcon, hCursor, hbrBackground; public string? lpszMenuName, lpszClassName; public IntPtr hIconSm;
    }
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam, lParam; public uint time; public POINT pt; }
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int left, top, right, bottom; }
    [StructLayout(LayoutKind.Sequential)]
    struct PAINTSTRUCT { public IntPtr hdc; public bool fErase; public RECT rcPaint; public bool fRestore, fIncUpdate; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 32)] public byte[] rgbReserved; }

    [StructLayout(LayoutKind.Sequential)] struct SECURITY_ATTRIBUTES { public int nLength; public IntPtr lpSecurityDescriptor; public bool bInheritHandle; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string name, IntPtr dev, IntPtr mode, uint flags, uint access, ref SECURITY_ATTRIBUTES sa);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool ConvertStringSecurityDescriptorToSecurityDescriptor(string sddl, uint rev, out IntPtr sd, out uint size);
    [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr p);
    [DllImport("user32.dll")] static extern IntPtr GetThreadDesktop(uint thread);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] static extern bool InvalidateRect(IntPtr h, IntPtr r, bool erase);
    [DllImport("user32.dll", EntryPoint = "GetUserObjectInformationW", SetLastError = true)] static extern bool GetUserObjectInformation(IntPtr h, int index, byte[] info, int len, out uint needed);
    static string? DeskName(IntPtr d)
    {
        var buf = new byte[512];
        return GetUserObjectInformation(d, 2, buf, buf.Length, out var n) ? System.Text.Encoding.Unicode.GetString(buf, 0, Math.Max(0, (int)n - 2)) : null;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr OpenDesktop(string name, uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool SwitchDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern bool SetThreadDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern ushort RegisterClassEx(ref WNDCLASSEX wc);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateWindowEx(uint exStyle, string cls, string title, uint style, int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr inst, IntPtr param);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr h);
    [DllImport("user32.dll")] static extern int GetMessage(out MSG m, IntPtr h, uint min, uint max);
    [DllImport("user32.dll")] static extern bool TranslateMessage(ref MSG m);
    [DllImport("user32.dll")] static extern IntPtr DispatchMessage(ref MSG m);
    [DllImport("user32.dll")] static extern IntPtr DefWindowProc(IntPtr h, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] static extern void PostQuitMessage(int code);
    [DllImport("user32.dll")] static extern IntPtr SetTimer(IntPtr h, IntPtr id, uint ms, IntPtr fn);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern IntPtr LoadCursor(IntPtr inst, int id);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr SetFocus(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr BeginPaint(IntPtr h, out PAINTSTRUCT ps);
    [DllImport("user32.dll")] static extern bool EndPaint(IntPtr h, ref PAINTSTRUCT ps);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int FillRect(IntPtr dc, ref RECT r, IntPtr brush);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int DrawText(IntPtr dc, string s, int n, ref RECT r, uint fmt);
    [DllImport("gdi32.dll")] static extern IntPtr CreateSolidBrush(uint color);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("gdi32.dll")] static extern int SetBkMode(IntPtr dc, int mode);
    [DllImport("gdi32.dll")] static extern uint SetTextColor(IntPtr dc, uint c);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr CreateFont(int h, int w, int esc, int orient, int weight, uint italic, uint underline, uint strike, uint charset, uint outPrec, uint clipPrec, uint quality, uint pitch, string face);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string? name);
}
