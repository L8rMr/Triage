using System.Diagnostics;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Text.Json.Nodes;

namespace Triage.Remote;

/// Answering Windows approval and sign-in prompts from the phone.
///
/// Windows only lets the system itself click or see its approval screen. An optional service (the installer's
/// "Let my phone answer…" box) starts a copy of Triage as the system in your session: the helper.
///
/// Who may drive it is the hard part. Anything running as you on this PC can reach the helper, so the helper trusts
/// none of it: every batch of clicks and keys must be sealed by the phone with a key only the phone and the helper
/// know. That key never touches the Triage you run. The helper shows it once, as a QR code on a screen of its own
/// (like the approval screen, nothing else on the PC can see or capture it), and the phone scans it. The Triage you
/// run only passes sealed batches along, and gets the picture of the prompt to show on the phone.
public static class SecureDesk
{
    public const string ServiceName = "TriageDesk";
    static string PipeName(int session) => $"Triage.SecureDesk.{session}";
    static readonly byte[] Aad = Encoding.ASCII.GetBytes("triage-prompt-v1");

    // MARK: The Triage you run (client)

    /// One pipe connection with its own lock and timeouts, so a slow picture never holds up a click.
    sealed class Conn
    {
        NamedPipeClientStream? pipe;
        readonly object gate = new();
        long retryAt;

        NamedPipeClientStream? Connect()
        {
            if (pipe is { IsConnected: true }) return pipe;
            pipe?.Dispose(); pipe = null;
            if (Environment.TickCount64 < retryAt) return null;
            try
            {
                var c = new NamedPipeClientStream(".", PipeName(Process.GetCurrentProcess().SessionId), PipeDirection.InOut);
                c.Connect(100);
                pipe = c;
                return c;
            }
            catch { retryAt = Environment.TickCount64 + 5_000; return null; }
        }

        public byte[]? Ask(JsonObject req, int timeoutMs)
        {
            lock (gate)
            {
                var c = Connect();
                if (c == null) return null;
                var t = Task.Run(() => { Write(c, Encoding.UTF8.GetBytes(req.ToJsonString())); return Read(c); });
                byte[]? r = null;
                try { r = t.Wait(timeoutMs) ? t.Result : null; } catch { }
                // no answer, a short one, or too slow: drop the pipe so the next ask starts clean
                if (r == null) { pipe?.Dispose(); pipe = null; }
                return r;
            }
        }
    }

    static readonly Conn input = new(), picture = new(), control = new();
    static volatile bool available;
    static volatile int phones;
    static Timer? probe;

    /// The helper is running (checked in the background every few seconds; never blocks).
    public static bool Available
    {
        get
        {
            if (!Platform.Win) return false;
            probe ??= new Timer(_ => Probe(), null, 0, 5_000);
            return available;
        }
    }

    /// How many phones can answer prompts on this PC (they scanned the helper's code).
    public static int Phones { get { _ = Available; return phones; } }

    static void Probe()
    {
        var r = control.Ask(new JsonObject { ["op"] = "status" }, 800);
        var o = r == null ? null : JsonNode.Parse(r) as JsonObject;
        available = o?["ok"]?.GetValue<bool>() == true;
        phones = (int)(o?.Dbl("phones") ?? 0);
    }

    /// A batch from the phone, sealed with its prompt key: passed along untouched (this app can't open it).
    public static void Relay(string sealedBatch) =>
        Task.Run(() => input.Ask(new JsonObject { ["op"] = "relay", ["b"] = sealedBatch }, 1_500));

    public static bool Grab(byte[] dst, int w, int h, Desktop.Rect src, Desktop.Rect to, bool cursor)
    {
        var b = picture.Ask(new JsonObject
        {
            ["op"] = "grab", ["w"] = w, ["h"] = h, ["cursor"] = cursor,
            ["src"] = new JsonArray(src.X, src.Y, src.W, src.H), ["to"] = new JsonArray(to.X, to.Y, to.W, to.H),
        }, 1_500);
        if (b == null || b.Length != dst.Length) return false;
        Buffer.BlockCopy(b, 0, dst, 0, b.Length);
        return true;
    }

    /// Settings' Set up button: the helper shows its code on a screen of its own for a phone to scan.
    public static bool Enroll(string pc, string name)
    {
        var r = control.Ask(new JsonObject { ["op"] = "enroll", ["pc"] = pc, ["name"] = name }, 3_000);
        return r != null && (JsonNode.Parse(r) as JsonObject)?["ok"]?.GetValue<bool>() == true;
    }

    // MARK: The helper (runs as the system in your session)

    /// Draws the setup screen (QR code and words) on the helper's own desktop; set by the app, which has the QR library.
    /// Returns when it's closed. The Func given to it reports whether the phone has checked in (then it closes itself).
    public static Action<string, string, Func<bool>>? ShowSetup;

    sealed class Key { public byte[] K = Array.Empty<byte>(); public long Last; }
    static readonly Dictionary<string, Key> keys = new();
    static readonly object keysGate = new();
    static string KeysDir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "TriageDesk");
    static string KeysFile => Path.Combine(KeysDir, "keys.json");
    static long savedAt;
    static volatile string? enrolling;          // key id being shown on the setup screen
    static volatile bool enrolledSeen;
    static long lastEnroll;

    /// `Triage.exe --desktop-helper <service pid>`, started by the service. Serves the pipe until the service ends.
    public static int RunHelper(int servicePid)
    {
        if (!WindowsIdentity.GetCurrent().IsSystem) return 2;              // only ever the system's copy
        // ends with the service, so a stopped or crashed service never leaves a helper behind
        try { var svc = Process.GetProcessById(servicePid); new Thread(() => { svc.WaitForExit(); Environment.Exit(0); }) { IsBackground = true }.Start(); }
        catch { return 3; }
        LoadKeys();
        var sec = new PipeSecurity();
        var system = new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null);
        sec.SetOwner(system);
        sec.AddAccessRule(new PipeAccessRule(system, PipeAccessRights.FullControl, AccessControlType.Allow));
        sec.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.InteractiveSid, null), PipeAccessRights.ReadWrite, AccessControlType.Allow));
        var name = PipeName(Process.GetCurrentProcess().SessionId);
        var first = true;
        while (true)
        {
            NamedPipeServerStream s;
            try
            {
                s = NamedPipeServerStreamAcl.Create(name, PipeDirection.InOut, 8, PipeTransmissionMode.Byte,
                                                    first ? PipeOptions.FirstPipeInstance : PipeOptions.None, 0, 0, sec);
                first = false;
                s.WaitForConnection();
            }
            catch { if (first) return 4; Thread.Sleep(1000); continue; }   // someone else holds the name: give up
            new Thread(() => Serve(s)) { IsBackground = true }.Start();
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
                var d = OpenInputDesktop(0, false, 0x02000000);       // MAXIMUM_ALLOWED: follow the desktop in front
                if (d != IntPtr.Zero)
                {
                    var n = PromptWatch.DeskName(d);
                    if (n != deskName && SetThreadDesktop(d)) { if (desk != IntPtr.Zero) CloseDesktop(desk); desk = d; deskName = n; }
                    else CloseDesktop(d);
                }
                byte[] reply;
                try { reply = Handle(JsonNode.Parse(msg) as JsonObject ?? new JsonObject(), deskName); }
                catch { reply = Encoding.UTF8.GetBytes("{\"ok\":false}"); }
                try { Write(s, reply); } catch { break; }
            }
        if (desk != IntPtr.Zero) CloseDesktop(desk);
    }

    static byte[] Ok(bool ok, string? extra = null) => Encoding.UTF8.GetBytes($"{{\"ok\":{(ok ? "true" : "false")}{extra}}}");

    static byte[] Handle(JsonObject o, string? deskName)
    {
        switch (o.Str("op"))
        {
            case "status":
                lock (keysGate) return Ok(true, $",\"phones\":{keys.Count}");
            case "relay":
                return Ok(Relayed(o.Str("b"), deskName));
            case "grab":
            {
                var w = (int)(o.Dbl("w") ?? 0); var h = (int)(o.Dbl("h") ?? 0);
                if (w <= 0 || h <= 0 || (long)w * h * 4 > 64L << 20) return Array.Empty<byte>();
                Desktop.Rect R(string k) => o[k] is JsonArray a && a.Count == 4
                    ? new Desktop.Rect((int)a[0]!.GetValue<double>(), (int)a[1]!.GetValue<double>(), (int)a[2]!.GetValue<double>(), (int)a[3]!.GetValue<double>())
                    : new Desktop.Rect(0, 0, w, h);
                var buf = new byte[w * h * 4];
                return Desktop.Screen.Gdi(buf, w, h, R("src"), R("to"), o["cursor"]?.GetValue<bool>() == true) ? buf : Array.Empty<byte>();
            }
            case "enroll":
                return Ok(StartEnroll(o.Str("pc") ?? "", o.Str("name") ?? "this PC"));
            default:
                return Ok(false);
        }
    }

    /// Opens a sealed batch and, if it's genuine, fresh, and a prompt is really in front, runs its clicks and keys.
    static bool Relayed(string? b64, string? deskName)
    {
        if (b64 == null) return false;
        byte[] blob;
        try { blob = Convert.FromBase64String(b64); } catch { return false; }
        if (blob.Length < 8 + 12 + 16) return false;
        var kid = Convert.ToHexString(blob, 0, 8);
        Key? key;
        lock (keysGate) keys.TryGetValue(kid, out key);
        if (key == null) return false;
        var plain = new byte[blob.Length - 36];
        try
        {
            using var gcm = new AesGcm(key.K, 16);
            gcm.Decrypt(blob.AsSpan(8, 12), blob.AsSpan(20, plain.Length), blob.AsSpan(20 + plain.Length, 16), plain, Aad);
        }
        catch { return false; }                                            // not sealed with this phone's key
        var p = JsonNode.Parse(plain) as JsonObject;
        var c = (long)(p?.Dbl("c") ?? 0);
        var t = (long)(p?.Dbl("t") ?? 0);
        if (Math.Abs(DateTimeOffset.UtcNow.ToUnixTimeSeconds() - t) > 60) return false;   // too old: a replay
        lock (keysGate)
        {
            if (c <= key.Last) return false;                               // seen before: a replay
            key.Last = c;
            if (Environment.TickCount64 - savedAt > 5_000) SaveKeys();
        }
        if (enrolling == kid) enrolledSeen = true;                         // the phone checked in: close the setup screen
        // only while Windows actually has a prompt in front; never your ordinary desktop
        if (!PromptInFront(deskName)) return true;
        if (p?["ev"] is JsonArray ev && ev.Count > 0) Desktop.Input.HandleHere(ev);
        return true;
    }

    /// The approval screen, or a window running as administrator, is what you see right now.
    static bool PromptInFront(string? deskName)
    {
        if (!string.Equals(deskName, "Default", StringComparison.OrdinalIgnoreCase)) return deskName != null;
        var fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return false;
        GetWindowThreadProcessId(fg, out var pid);
        var h = OpenProcess(0x1000, false, (int)pid);
        if (h == IntPtr.Zero) return false;
        try
        {
            if (!OpenProcessToken(h, 0x0008, out var tok)) return false;
            try { var v = 0; return GetTokenInformation(tok, 20, ref v, 4, out _) && v != 0; }   // TokenElevation
            finally { CloseHandle(tok); }
        }
        finally { CloseHandle(h); }
    }

    /// A new key for one phone, shown once on the helper's own screen. Anyone at the PC can start this; only someone
    /// looking at the PC's screen can read the code.
    static bool StartEnroll(string pc, string name)
    {
        if (ShowSetup == null || enrolling != null) return false;
        if (Environment.TickCount64 - lastEnroll < 5_000) return false;
        lastEnroll = Environment.TickCount64;
        var k = RandomNumberGenerator.GetBytes(32);
        var kidBytes = RandomNumberGenerator.GetBytes(8);
        var kid = Convert.ToHexString(kidBytes);
        lock (keysGate) { keys[kid] = new Key { K = k, Last = 0 }; SaveKeys(); }
        enrolling = kid; enrolledSeen = false;
        var payload = $"triage://pair-prompt?pc={Uri.EscapeDataString(pc)}&kid={B64Url(kidBytes)}&k={B64Url(k)}&name={Uri.EscapeDataString(name)}";
        new Thread(() =>
        {
            try { ShowSetup(payload, name, () => enrolledSeen); }
            catch { }
            finally
            {
                // never scanned: that key goes
                if (!enrolledSeen) lock (keysGate) { keys.Remove(kid); SaveKeys(); }
                enrolling = null;
            }
        }) { IsBackground = true }.Start();
        return true;
    }

    static string B64Url(byte[] b) => Convert.ToBase64String(b).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    static void LoadKeys()
    {
        try
        {
            if (JsonNode.Parse(File.ReadAllText(KeysFile)) is not JsonObject o) return;
            lock (keysGate)
                foreach (var (kid, v) in o)
                    if (v is JsonObject e && e.Str("k") is string ks)
                        keys[kid] = new Key { K = Convert.FromBase64String(ks), Last = (long)(e.Dbl("last") ?? 0) };
        }
        catch { }
    }

    /// In a folder only the system and administrators can open.
    static void SaveKeys()
    {
        try
        {
            if (!Directory.Exists(KeysDir))
            {
                var ds = new DirectorySecurity();
                ds.SetAccessRuleProtection(true, false);
                ds.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), FileSystemRights.FullControl,
                    InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
                ds.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null), FileSystemRights.FullControl,
                    InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
                new DirectoryInfo(KeysDir).Create(ds);
            }
            var o = new JsonObject();
            foreach (var (kid, k) in keys) o[kid] = new JsonObject { ["k"] = Convert.ToBase64String(k.K), ["last"] = k.Last };
            File.WriteAllText(KeysFile, o.ToJsonString());
            savedAt = Environment.TickCount64;
        }
        catch { }
    }

    // MARK: The service

    static IntPtr status;
    static readonly ManualResetEvent stop = new(false);
    static ServiceMainFn? mainFn;
    static HandlerFn? handlerFn;

    /// `Triage.exe --service`: registered by the installer only when its box is ticked. Keeps one helper running in
    /// the signed-in session, and starts a new one when the session changes.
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
            if (ctl == 1 || ctl == 5) { Report(3); stop.Set(); return 0; }   // STOP, SHUTDOWN → STOP_PENDING
            return ctl == 4 ? 0u : 120u;                                     // INTERROGATE; anything else: not implemented
        };
        status = RegisterServiceCtrlHandlerEx(ServiceName, Marshal.GetFunctionPointerForDelegate(handlerFn), IntPtr.Zero);
        Report(4);                                                           // RUNNING
        Process? helper = null;
        uint helperSession = uint.MaxValue;
        while (!stop.WaitOne(2000))
        {
            try
            {
                var session = WTSGetActiveConsoleSessionId();
                if (session == 0xFFFFFFFF) continue;                         // the console is between sessions: wait
                if (helper != null && (helper.HasExited || session != helperSession)) { End(helper); helper = null; }
                if (helper == null) { helper = Launch(session); helperSession = session; }
            }
            catch { }
        }
        if (helper != null) End(helper);
        Report(1);                                                           // STOPPED
    }

    static void End(Process p)
    {
        try { if (!p.HasExited) { p.Kill(); p.WaitForExit(3000); } } catch { }
        p.Dispose();
    }

    /// Starts `Triage.exe --desktop-helper <service pid>` as the system, in the given session. Nobody signed in: nothing.
    static Process? Launch(uint session)
    {
        if (!WTSQueryUserToken(session, out var user)) return null;          // nobody signed in there
        CloseHandle(user);
        if (!OpenProcessToken(GetCurrentProcess(), 0x000F01FF, out var mine)) return null;   // TOKEN_ALL_ACCESS
        try
        {
            if (!DuplicateTokenEx(mine, 0x000F01FF, IntPtr.Zero, 2, 1, out var dup)) return null;   // SecurityImpersonation, TokenPrimary
            try
            {
                var s = session;
                if (!SetTokenInformation(dup, 12, ref s, 4)) return null;   // TokenSessionId
                var exe = Environment.ProcessPath!;
                var cmd = new StringBuilder($"\"{exe}\" --desktop-helper {Environment.ProcessId}");
                var si = new STARTUPINFO { cb = Marshal.SizeOf<STARTUPINFO>(), lpDesktop = @"winsta0\default" };
                if (!CreateProcessAsUser(dup, exe, cmd, IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, Path.GetDirectoryName(exe), ref si, out var pi)) return null;   // CREATE_NO_WINDOW
                try { return Process.GetProcessById(pi.dwProcessId); }
                catch { return null; }
                finally { CloseHandle(pi.hThread); CloseHandle(pi.hProcess); }
            }
            finally { CloseHandle(dup); }
        }
        finally { CloseHandle(mine); }
    }

    static void Report(uint state)
    {
        var st = new SERVICE_STATUS { dwServiceType = 0x10, dwCurrentState = state, dwControlsAccepted = state == 4 ? 0x5u : 0, dwWaitHint = 5000 };   // OWN_PROCESS; STOP | SHUTDOWN
        SetServiceStatus(status, ref st);
    }

    // MARK: Shared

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
        if (n < 0 || n > 64 << 20) return null;
        var b = new byte[n];
        return Fill(s, b) ? b : null;
    }

    static bool Fill(Stream s, byte[] b)
    {
        var got = 0;
        while (got < b.Length) { var r = s.Read(b, got, b.Length - got); if (r <= 0) return false; got += r; }
        return true;
    }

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
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr t, int cls, ref int info, int len, out int ret);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessAsUser(IntPtr token, string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string? dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetThreadDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
}
