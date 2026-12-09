using System.Diagnostics;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.Json.Nodes;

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
        if (d == IntPtr.Zero) return new Prompt("secure", "Windows");
        try
        {
            var name = DeskName(d);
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
    [DllImport("user32.dll", SetLastError = true)] static extern bool GetUserObjectInformation(IntPtr h, int index, byte[] info, int len, out uint needed);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr p, uint access, out IntPtr t);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr t, int cls, ref int info, int len, out int ret);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
}

/// Triage's helper for Windows prompts. Windows only lets the system itself click or see its approval screen, so an
/// optional service (installed by ticking a box in the installer) starts a copy of Triage as the system in your session.
/// The Triage you run asks it, over a pipe only that Triage can open, to move the pointer, press keys, and take the
/// picture while a prompt is in front. Nothing else goes through it.
public static class SecureDesk
{
    public const string ServiceName = "TriageDesk";
    static string PipeName(int session) => $"Triage.SecureDesk.{session}";

    // MARK: The Triage you run (client)

    static NamedPipeClientStream? pipe;
    static readonly object gate = new();
    static long retryAt;

    /// The helper is running and is really Triage (same program file as this one).
    public static bool Available
    {
        get
        {
            if (!Platform.Win) return false;
            lock (gate) return Connect() != null;
        }
    }

    static NamedPipeClientStream? Connect()
    {
        if (pipe is { IsConnected: true }) return pipe;
        pipe?.Dispose(); pipe = null;
        if (Environment.TickCount64 < retryAt) return null;
        try
        {
            var c = new NamedPipeClientStream(".", PipeName(Process.GetCurrentProcess().SessionId), PipeDirection.InOut);
            c.Connect(150);
            if (!GetNamedPipeServerProcessId(c.SafePipeHandle.DangerousGetHandle(), out var spid) || !SameProgram((int)spid)) { c.Dispose(); retryAt = Environment.TickCount64 + 10_000; return null; }
            pipe = c;
            return c;
        }
        catch { retryAt = Environment.TickCount64 + 5_000; return null; }
    }

    static byte[]? Ask(JsonObject req)
    {
        lock (gate)
        {
            var c = Connect();
            if (c == null) return null;
            try
            {
                Write(c, Encoding.UTF8.GetBytes(req.ToJsonString()));
                return Read(c);
            }
            catch { pipe?.Dispose(); pipe = null; return null; }
        }
    }

    public static void Do(JsonArray ops) => Ask(new JsonObject { ["op"] = "input", ["ops"] = ops.DeepClone() });

    public static (int x, int y)? Cursor()
    {
        if (Ask(new JsonObject { ["op"] = "cursor" }) is not { } b) return null;
        try { var o = JsonNode.Parse(b) as JsonObject; return ((int)(o?.Dbl("x") ?? 0), (int)(o?.Dbl("y") ?? 0)); } catch { return null; }
    }

    public static bool Grab(byte[] dst, int w, int h, Desktop.Rect src, Desktop.Rect to, bool cursor)
    {
        var b = Ask(new JsonObject
        {
            ["op"] = "grab", ["w"] = w, ["h"] = h, ["cursor"] = cursor,
            ["src"] = new JsonArray(src.X, src.Y, src.W, src.H), ["to"] = new JsonArray(to.X, to.Y, to.W, to.H),
        });
        if (b == null || b.Length != dst.Length) return false;
        Buffer.BlockCopy(b, 0, dst, 0, b.Length);
        return true;
    }

    // MARK: The helper (runs as the system in your session)

    /// `Triage.exe --desktop-helper <your user SID>`, started by the service. Serves the pipe until the service stops it.
    public static int RunHelper(string userSid)
    {
        var sec = new PipeSecurity();
        sec.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), PipeAccessRights.FullControl, AccessControlType.Allow));
        sec.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(userSid), PipeAccessRights.ReadWrite, AccessControlType.Allow));
        var name = PipeName(Process.GetCurrentProcess().SessionId);
        while (true)
        {
            NamedPipeServerStream s;
            try
            {
                s = NamedPipeServerStreamAcl.Create(name, PipeDirection.InOut, 4, PipeTransmissionMode.Byte, PipeOptions.None, 0, 0, sec);
                s.WaitForConnection();
            }
            catch { Thread.Sleep(1000); continue; }
            // only the Triage installed next to this helper may use it
            if (!GetNamedPipeClientProcessId(s.SafePipeHandle.DangerousGetHandle(), out var cpid) || !SameProgram((int)cpid)) { s.Dispose(); continue; }
            var t = new Thread(() => Serve(s)) { IsBackground = true };
            t.Start();
        }
    }

    /// One connection, on its own thread: a thread without windows can move to whichever desktop is in front.
    static void Serve(NamedPipeServerStream s)
    {
        IntPtr desk = IntPtr.Zero;
        string? deskName = null;
        using (s)
            while (s.IsConnected)
            {
                byte[]? msg;
                try { msg = Read(s); } catch { break; }
                if (msg == null) break;
                // follow the desktop in front (the approval screen, or your own)
                var d = OpenInputDesktop(0, false, 0x02000000);       // MAXIMUM_ALLOWED
                if (d != IntPtr.Zero)
                {
                    var n = PromptWatch.DeskName(d);
                    if (n != deskName && SetThreadDesktop(d)) { if (desk != IntPtr.Zero) CloseDesktop(desk); desk = d; deskName = n; }
                    else CloseDesktop(d);
                }
                byte[] reply;
                try
                {
                    var o = JsonNode.Parse(msg) as JsonObject ?? new JsonObject();
                    switch (o.Str("op"))
                    {
                        case "input":
                            if (o["ops"] is JsonArray ops) Desktop.Input.Replay(ops);
                            reply = Encoding.UTF8.GetBytes("{\"ok\":true}");
                            break;
                        case "cursor":
                            GetCursorPos(out var p);
                            reply = Encoding.UTF8.GetBytes($"{{\"x\":{p.x},\"y\":{p.y}}}");
                            break;
                        case "grab":
                            var w = (int)(o.Dbl("w") ?? 0); var h = (int)(o.Dbl("h") ?? 0);
                            Desktop.Rect R(string k) => o[k] is JsonArray a && a.Count == 4
                                ? new Desktop.Rect((int)a[0]!.GetValue<double>(), (int)a[1]!.GetValue<double>(), (int)a[2]!.GetValue<double>(), (int)a[3]!.GetValue<double>())
                                : new Desktop.Rect(0, 0, w, h);
                            if (w <= 0 || h <= 0 || w > 8192 || h > 8192) { reply = Array.Empty<byte>(); break; }
                            var buf = new byte[w * h * 4];
                            reply = Desktop.Screen.Gdi(buf, w, h, R("src"), R("to"), o["cursor"]?.GetValue<bool>() == true) ? buf : Array.Empty<byte>();
                            break;
                        default:
                            reply = Encoding.UTF8.GetBytes("{\"ok\":false}");
                            break;
                    }
                }
                catch { reply = Array.Empty<byte>(); }
                try { Write(s, reply); } catch { break; }
            }
        if (desk != IntPtr.Zero) CloseDesktop(desk);
    }

    // MARK: The service

    static IntPtr status;
    static readonly ManualResetEvent stop = new(false);
    static ServiceMainFn? mainFn;
    static HandlerFn? handlerFn;

    /// `Triage.exe --service`: registered by the installer (only when its box is ticked). Keeps one helper running in
    /// the signed-in session, and a new one when the session changes.
    public static int RunService()
    {
        mainFn = (_, _) => ServiceMain();
        var table = new[] { new SERVICE_TABLE_ENTRY { name = ServiceName, proc = Marshal.GetFunctionPointerForDelegate(mainFn) }, default };
        return StartServiceCtrlDispatcher(table) ? 0 : 1;
    }

    static void ServiceMain()
    {
        handlerFn = (ctl, _, _, _) =>
        {
            if (ctl == 1 || ctl == 5) { Report(3); stop.Set(); }          // STOP, SHUTDOWN → STOP_PENDING
            return 0;
        };
        status = RegisterServiceCtrlHandlerEx(ServiceName, Marshal.GetFunctionPointerForDelegate(handlerFn), IntPtr.Zero);
        Report(4);                                                         // RUNNING
        Process? helper = null;
        uint helperSession = uint.MaxValue;
        while (!stop.WaitOne(2000))
        {
            try
            {
                var session = WTSGetActiveConsoleSessionId();
                if (helper != null && (helper.HasExited || session != helperSession)) { try { if (!helper.HasExited) helper.Kill(); } catch { } helper.Dispose(); helper = null; }
                if (helper == null && session != 0xFFFFFFFF)
                {
                    helper = Launch(session);
                    helperSession = session;
                }
            }
            catch { }
        }
        try { if (helper is { HasExited: false }) helper.Kill(); } catch { }
        Report(1);                                                         // STOPPED
    }

    /// Starts `Triage.exe --desktop-helper <SID>` as the system, in the given session. Nobody signed in: nothing.
    static Process? Launch(uint session)
    {
        if (!WTSQueryUserToken(session, out var user)) return null;
        string sid;
        try { sid = UserSid(user); } finally { CloseHandle(user); }
        if (!OpenProcessToken(GetCurrentProcess(), 0x000F01FF, out var mine)) return null;   // TOKEN_ALL_ACCESS
        try
        {
            if (!DuplicateTokenEx(mine, 0x000F01FF, IntPtr.Zero, 2, 1, out var dup)) return null;   // SecurityImpersonation, TokenPrimary
            try
            {
                var s = session;
                if (!SetTokenInformation(dup, 12, ref s, 4)) return null;   // TokenSessionId
                var exe = Environment.ProcessPath!;
                var si = new STARTUPINFO { cb = Marshal.SizeOf<STARTUPINFO>(), lpDesktop = @"winsta0\default" };
                if (!CreateProcessAsUser(dup, exe, $"\"{exe}\" --desktop-helper {sid}", IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, Path.GetDirectoryName(exe), ref si, out var pi)) return null;   // CREATE_NO_WINDOW
                CloseHandle(pi.hThread);
                var p = Process.GetProcessById(pi.dwProcessId);
                CloseHandle(pi.hProcess);
                return p;
            }
            finally { CloseHandle(dup); }
        }
        finally { CloseHandle(mine); }
    }

    static string UserSid(IntPtr token)
    {
        GetTokenInformation(token, 1, IntPtr.Zero, 0, out var len);       // TokenUser
        var buf = Marshal.AllocHGlobal(len);
        try
        {
            if (!GetTokenInformation(token, 1, buf, len, out _)) throw new InvalidOperationException();
            return new SecurityIdentifier(Marshal.ReadIntPtr(buf)).Value;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }

    static void Report(uint state)
    {
        var st = new SERVICE_STATUS { dwServiceType = 0x10, dwCurrentState = state, dwControlsAccepted = state == 4 ? 0x5u : 0, dwWaitHint = 5000 };   // OWN_PROCESS; STOP | SHUTDOWN
        SetServiceStatus(status, ref st);
    }

    // MARK: Shared

    /// The process on the other end runs this very program file (Program Files, which only an administrator can change).
    static bool SameProgram(int pid)
    {
        var h = OpenProcess(0x1000, false, pid);
        if (h == IntPtr.Zero) return false;
        try
        {
            var sb = new StringBuilder(1024); var n = sb.Capacity;
            return QueryFullProcessImageName(h, 0, sb, ref n) && string.Equals(sb.ToString(), Environment.ProcessPath, StringComparison.OrdinalIgnoreCase);
        }
        finally { CloseHandle(h); }
    }

    static void Write(Stream s, byte[] b)
    {
        s.Write(BitConverter.GetBytes(b.Length));
        s.Write(b);
        s.Flush();
    }

    static byte[]? Read(Stream s)
    {
        var len = new byte[4];
        if (!Fill(s, len)) return null;
        var n = BitConverter.ToInt32(len);
        if (n < 0 || n > 128 << 20) return null;
        var b = new byte[n];
        return Fill(s, b) ? b : null;
    }

    static bool Fill(Stream s, byte[] b)
    {
        var got = 0;
        while (got < b.Length) { var r = s.Read(b, got, b.Length - got); if (r <= 0) return false; got += r; }
        return true;
    }

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SERVICE_TABLE_ENTRY { public string? name; public IntPtr proc; }
    [StructLayout(LayoutKind.Sequential)] struct SERVICE_STATUS { public uint dwServiceType, dwCurrentState, dwControlsAccepted, dwWin32ExitCode, dwServiceSpecificExitCode, dwCheckPoint, dwWaitHint; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO
    {
        public int cb; public string? lpReserved, lpDesktop, lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags; public short wShowWindow, cbReserved2;
        public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
    delegate void ServiceMainFn(int argc, IntPtr argv);
    delegate uint HandlerFn(uint control, uint type, IntPtr data, IntPtr ctx);

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool StartServiceCtrlDispatcher(SERVICE_TABLE_ENTRY[] table);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr RegisterServiceCtrlHandlerEx(string name, IntPtr handler, IntPtr ctx);
    [DllImport("advapi32.dll")] static extern bool SetServiceStatus(IntPtr h, ref SERVICE_STATUS st);
    [DllImport("kernel32.dll")] static extern uint WTSGetActiveConsoleSessionId();
    [DllImport("wtsapi32.dll", SetLastError = true)] static extern bool WTSQueryUserToken(uint session, out IntPtr token);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, uint access, out IntPtr t);
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool DuplicateTokenEx(IntPtr t, uint access, IntPtr attrs, int level, int type, out IntPtr dup);
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetTokenInformation(IntPtr t, int cls, ref uint info, int len);
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool GetTokenInformation(IntPtr t, int cls, IntPtr info, int len, out int ret);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessAsUser(IntPtr token, string app, string cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string? dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr p, int flags, StringBuilder name, ref int size);
    [DllImport("kernel32.dll")] static extern bool GetNamedPipeServerProcessId(IntPtr pipe, out uint pid);
    [DllImport("kernel32.dll")] static extern bool GetNamedPipeClientProcessId(IntPtr pipe, out uint pid);
    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetThreadDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
}
