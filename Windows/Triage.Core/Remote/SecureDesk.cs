using System.Collections.Concurrent;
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
/// Windows only lets the system itself see and click its approval screen (UAC's secure desktop). An optional service
/// (the installer's "Let my phone answer…" box) starts a copy of Triage as the system in your session: the helper.
///
/// The helper trusts nothing else on the PC, not even the Triage you run, because anything running as you could be
/// hijacked. Instead it shares a key with each phone you set up, shown once as a QR code on a screen of its own that
/// nothing else on the PC can see. Every click and key for a prompt arrives sealed with that key; every picture of the
/// prompt leaves sealed with it, so the phone only shows what the helper really saw. The Triage you run passes both
/// along without being able to read or change them. The helper only acts while Windows' approval screen is up.
public static class SecureDesk
{
    public const string ServiceName = "TriageDesk";
    static string PipeName(int session) => $"Triage.SecureDesk.{session}";
    static readonly byte[] InputAad = Encoding.ASCII.GetBytes("triage-prompt-v1");
    static readonly byte[] FrameAad = Encoding.ASCII.GetBytes("triage-frame-v1");
    const string PromptDesk = "Winlogon";            // where Windows draws its approval and credential prompts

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
                var c = new NamedPipeClientStream(".", PipeName(Process.GetCurrentProcess().SessionId), PipeDirection.InOut, PipeOptions.Asynchronous);
                c.Connect(100);
                // only the system's helper: a pipe anyone else made first doesn't get the setup request or anything else
                var owner = c.GetAccessControl().GetOwner(typeof(SecurityIdentifier)) as SecurityIdentifier;
                if (owner == null || !owner.IsWellKnown(WellKnownSidType.LocalSystemSid)) { c.Dispose(); retryAt = Environment.TickCount64 + 10_000; return null; }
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
                using var cts = new CancellationTokenSource(timeoutMs);
                byte[]? r = null;
                try
                {
                    WriteAsync(c, Encoding.UTF8.GetBytes(req.ToJsonString()), cts.Token).GetAwaiter().GetResult();
                    r = ReadAsync(c, cts.Token).GetAwaiter().GetResult();
                }
                catch { }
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

    /// How many phones can answer prompts on this PC.
    public static int Phones { get { _ = Available; return phones; } }

    static void Probe()
    {
        try
        {
            var r = control.Ask(new JsonObject { ["op"] = "status" }, 800);
            var o = r == null ? null : JsonNode.Parse(r) as JsonObject;
            available = o?["ok"]?.GetValue<bool>() == true;
            phones = (int)(o?.Dbl("phones") ?? 0);
        }
        catch { available = false; }
    }

    /// The key id at the start of the last sealed batch: which phone the pictures get sealed for.
    public static volatile string? LastKid;

    // one worker, in order: a key-up that overtook its key-down would be turned away as a replay and leave a key stuck
    static readonly BlockingCollection<string> relayQueue = new(256);
    static Thread? relayThread;

    /// A batch from the phone, sealed with its prompt key: passed along untouched (this app can't open it).
    public static void Relay(string sealedBatch)
    {
        try { var b = Convert.FromBase64String(sealedBatch); if (b.Length >= 8) LastKid = Convert.ToHexString(b, 0, 8); } catch { return; }
        if (relayThread == null)
        {
            lock (relayQueue)
                if (relayThread == null)
                {
                    relayThread = new Thread(() => { foreach (var b in relayQueue.GetConsumingEnumerable()) input.Ask(new JsonObject { ["op"] = "relay", ["b"] = b }, 1_500); }) { IsBackground = true };
                    relayThread.Start();
                }
        }
        relayQueue.TryAdd(sealedBatch);
    }

    /// The prompt, as the helper sees it, sealed for the phone (base64), or null.
    public static string? SealedFrame(int w, int h, int quality)
    {
        if (LastKid is not { } kid) return null;
        var r = picture.Ask(new JsonObject { ["op"] = "frame", ["kid"] = kid, ["w"] = w, ["h"] = h, ["q"] = quality }, 1_500);
        return r is { Length: > 0 } ? Encoding.ASCII.GetString(r) : null;
    }

    /// Settings' Set up button: the helper shows its code on a screen of its own for a phone to scan.
    public static bool Enroll(string pc)
    {
        var r = control.Ask(new JsonObject { ["op"] = "enroll", ["pc"] = pc }, 3_000);
        return r != null && (JsonNode.Parse(r) as JsonObject)?["ok"]?.GetValue<bool>() == true;
    }

    // MARK: The helper (runs as the system in your session)

    /// Draws the setup screen on a desktop of its own; set by the app, which has the QR library. Arguments: the code,
    /// this PC's name, "has the phone checked in?", and "remove every other phone". Returns when it's closed.
    public static Action<string, string, Func<bool>, Action>? ShowSetup;

    sealed class Key { public byte[] K = Array.Empty<byte>(); public long Last; public bool Pending; }

    // the pictures sent lately (when each was taken, and of which prompt): a click only counts if the phone was looking
    // at a recent picture of the very prompt in front now
    static readonly LinkedList<(long at, long prompt)> sentFrames = new();
    static readonly object framesGate = new();
    // which prompt is in front: bumped whenever Windows' approval screen comes or goes, or shows a different window
    static long promptEpoch;
    static bool gapSeen;

    /// Watches the desktop in front, on a thread of its own (no windows, so it can follow any desktop).
    static void WatchPrompts()
    {
        string? lastName = null;
        var lastFg = IntPtr.Zero;
        IntPtr desk = IntPtr.Zero;
        while (true)
        {
            Thread.Sleep(50);
            var d = OpenInputDesktop(0, false, 0x02000000);
            if (d == IntPtr.Zero) continue;
            var name = PromptWatch.DeskName(d);
            if (name != lastName && SetThreadDesktop(d)) { if (desk != IntPtr.Zero) CloseDesktop(desk); desk = d; }
            else CloseDesktop(d);
            var fg = name == PromptDesk ? GetForegroundWindow() : IntPtr.Zero;
            if (name != lastName || fg != lastFg)
            {
                lastName = name; lastFg = fg;
                lock (framesGate) { promptEpoch++; sentFrames.Clear(); }
            }
        }
    }
    static readonly Dictionary<string, Key> keys = new();
    static readonly object keysGate = new();
    /// In the system's own profile (C:\Windows\System32\config\systemprofile\AppData\Local): only the system and
    /// administrators can even open it, so nobody can create, swap, or read it first.
    static string KeysDir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "TriageDesk");
    static string KeysFile => Path.Combine(KeysDir, "keys.json");
    static string helperId = "";                   // this helper's identity, in every code: the phone won't swap keys for another
    static string? enrolling;                      // key id on the setup screen (set atomically)
    static readonly Queue<long> enrollTimes = new();
    static int session;

    /// `Triage.exe --desktop-helper <service pid>`, started by the service. Serves the pipe until the service ends.
    public static int RunHelper(int servicePid)
    {
        if (!WindowsIdentity.GetCurrent().IsSystem) return 2;              // only ever the system's copy
        // ends with the service, so a stopped or crashed service never leaves a helper behind
        try { var svc = Process.GetProcessById(servicePid); new Thread(() => { svc.WaitForExit(); lock (keysGate) SaveKeys(); Environment.Exit(0); }) { IsBackground = true }.Start(); }
        catch { return 3; }
        session = Process.GetCurrentProcess().SessionId;
        if (!LoadKeys()) return 5;
        new Thread(WatchPrompts) { IsBackground = true }.Start();
        var sec = new PipeSecurity();
        var system = new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null);
        sec.SetOwner(system);
        sec.AddAccessRule(new PipeAccessRule(system, PipeAccessRights.FullControl, AccessControlType.Allow));
        sec.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.InteractiveSid, null), PipeAccessRights.ReadWrite, AccessControlType.Allow));
        var name = PipeName(session);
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
            // only callers in this session (an RDP or other signed-in user can't reach this one)
            if (!GetNamedPipeClientSessionId(s.SafePipeHandle.DangerousGetHandle(), out var cs) || cs != session) { s.Dispose(); continue; }
            var t = new Thread(() => Serve(s)) { IsBackground = true };
            t.SetApartmentState(ApartmentState.STA);                       // the picture encoder likes STA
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
                var d = OpenInputDesktop(0, false, 0x02000000);       // MAXIMUM_ALLOWED: follow the desktop in front
                string? now = null;
                if (d != IntPtr.Zero)
                {
                    now = PromptWatch.DeskName(d);
                    if (now != deskName && SetThreadDesktop(d)) { if (desk != IntPtr.Zero) CloseDesktop(desk); desk = d; deskName = now; }
                    else CloseDesktop(d);
                }
                byte[] reply;
                try { reply = Handle(JsonNode.Parse(msg) as JsonObject ?? new JsonObject(), now == deskName ? deskName : null); }
                catch { reply = Encoding.UTF8.GetBytes("{\"ok\":false}"); }
                try { Write(s, reply); } catch { break; }
            }
        if (desk != IntPtr.Zero) CloseDesktop(desk);
    }

    static byte[] Ok(bool ok, string? extra = null) => Encoding.UTF8.GetBytes($"{{\"ok\":{(ok ? "true" : "false")}{extra}}}");

    /// The approval screen is in front (and the setup screen isn't).
    static bool AtPrompt(string? deskName) => deskName == PromptDesk && Volatile.Read(ref enrolling) == null;

    static byte[] Handle(JsonObject o, string? deskName)
    {
        switch (o.Str("op"))
        {
            case "status":
                lock (keysGate) return Ok(true, $",\"phones\":{keys.Values.Count(k => !k.Pending)}");
            case "relay":
                return Ok(Relayed(o.Str("b"), deskName));
            case "frame":
                return AtPrompt(deskName) ? Frame(o.Str("kid"), (int)(o.Dbl("w") ?? 0), (int)(o.Dbl("h") ?? 0), (int)(o.Dbl("q") ?? 70)) : Array.Empty<byte>();
            case "enroll":
                return Ok(deskName == "Default" && StartEnroll(o.Str("pc") ?? ""));
            default:
                return Ok(false);
        }
    }

    /// Opens a sealed batch and, if it's genuine, fresh, and Windows' approval screen is up, runs its clicks and keys.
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
            gcm.Decrypt(blob.AsSpan(8, 12), blob.AsSpan(20, plain.Length), blob.AsSpan(20 + plain.Length, 16), plain, InputAad);
        }
        catch { return false; }                                            // not sealed with this phone's key
        var p = JsonNode.Parse(plain) as JsonObject;
        var c = (long)(p?.Dbl("c") ?? 0);
        var prev = (long)(p?.Dbl("p") ?? -1);
        var t = (long)(p?.Dbl("t") ?? 0);
        var seen = (long)(p?.Dbl("f") ?? 0);
        var ev = p?["ev"] as JsonArray;
        var acts = ev is { Count: > 0 };
        if (Math.Abs(DateTimeOffset.UtcNow.ToUnixTimeSeconds() - t) > 15) return false;   // stale: held back or replayed
        lock (keysGate)
        {
            if (c <= key.Last) return false;                               // seen before: a replay
            // clicks and keys come as an unbroken chain: if one was held back, the rest wait for the phone's next
            // check-in (an empty batch) rather than landing somewhere you didn't mean
            if (acts && prev != key.Last) { gapSeen = true; return false; }
            key.Last = c;
            if (key.Pending) key.Pending = false;                          // the phone checked in: this key is real now
            SaveKeys();                                                     // before acting: a restart can never replay it
        }
        if (!acts)
        {
            // the chain broke and picks up again here: let go of any key or button left held down mid-gap
            if (gapSeen && AtPrompt(deskName)) Desktop.Input.ReleaseAllHere();
            gapSeen = false;
            return true;
        }
        if (!AtPrompt(deskName)) return false;                             // only ever on the approval screen
        // only from a phone looking at a picture this helper sent in the last two seconds, of the prompt in front now
        lock (framesGate)
        {
            var cutoff = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() - 2_000;
            while (sentFrames.First is { } f && f.Value.at < cutoff) sentFrames.RemoveFirst();
            if (!sentFrames.Any(f => f.at == seen && f.prompt == promptEpoch)) { gapSeen = true; return false; }
        }
        Desktop.Input.HandleHere(ev!);
        return true;
    }

    /// The approval screen (the main display, where Windows puts it), as a JPEG sealed for the phone with the given key.
    static byte[] Frame(string? kid, int w, int h, int q)
    {
        if (kid == null || w <= 0 || h <= 0 || w > 1920 || h > 1920) return Array.Empty<byte>();
        Key? key;
        lock (keysGate) keys.TryGetValue(kid, out key);
        if (key == null || key.Pending) return Array.Empty<byte>();
        long epoch;
        lock (framesGate) epoch = promptEpoch;                             // which prompt this picture shows: read first
        var main = Desktop.Screen.Displays().FirstOrDefault(d => d.main).r;
        if (main.W <= 0) return Array.Empty<byte>();
        var buf = new byte[w * h * 4];
        if (!Desktop.Screen.Gdi(buf, w, h, main, new Desktop.Rect(0, 0, w, h), true)) return Array.Empty<byte>();
        if (Hooks.EncodeJpeg?.Invoke(buf, w, h, w * 4, Math.Clamp(q, 30, 90)) is not byte[] jpg) return Array.Empty<byte>();
        // when it was taken (ms) · the same "F" picture frame the phone already shows
        var plain = new byte[8 + 5 + jpg.Length];
        long taken;
        lock (framesGate)
        {
            taken = Math.Max(DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(), (sentFrames.Last?.Value.at ?? 0) + 1);
            if (epoch != promptEpoch) return Array.Empty<byte>();          // the prompt changed while it was taken
            sentFrames.AddLast((taken, epoch));
            while (sentFrames.Count > 64) sentFrames.RemoveFirst();
        }
        BitConverter.TryWriteBytes(plain.AsSpan(0, 8), taken);
        if (BitConverter.IsLittleEndian) Array.Reverse(plain, 0, 8);
        plain[8] = 0x46; plain[9] = (byte)(w >> 8); plain[10] = (byte)w; plain[11] = (byte)(h >> 8); plain[12] = (byte)h;
        jpg.CopyTo(plain, 13);
        var nonce = RandomNumberGenerator.GetBytes(12);
        var sealedFrame = new byte[8 + 12 + plain.Length + 16];
        Convert.FromHexString(kid).CopyTo(sealedFrame, 0);
        nonce.CopyTo(sealedFrame, 8);
        using (var gcm = new AesGcm(key.K, 16))
            gcm.Encrypt(nonce, plain, sealedFrame.AsSpan(20, plain.Length), sealedFrame.AsSpan(20 + plain.Length, 16), FrameAad);
        return Encoding.ASCII.GetBytes(Convert.ToBase64String(sealedFrame));
    }

    /// A new key for one phone, shown once on the helper's own screen. Only someone looking at the PC can read it.
    static bool StartEnroll(string pc)
    {
        if (ShowSetup == null) return false;
        var k = RandomNumberGenerator.GetBytes(32);
        var kidBytes = RandomNumberGenerator.GetBytes(8);
        var kid = Convert.ToHexString(kidBytes);
        if (Interlocked.CompareExchange(ref enrolling, kid, null) != null) return false;   // one at a time
        lock (enrollTimes)
        {
            // a few a quarter hour, so nothing on the PC can keep throwing the setup screen up
            while (enrollTimes.Count > 0 && Environment.TickCount64 - enrollTimes.Peek() > 15 * 60_000) enrollTimes.Dequeue();
            if (enrollTimes.Count >= 3) { Volatile.Write(ref enrolling, null); return false; }
            enrollTimes.Enqueue(Environment.TickCount64);
        }
        var key = new Key { K = k, Pending = true };                       // kept in memory only until the phone checks in
        lock (keysGate) keys[kid] = key;
        var name = Environment.MachineName;
        var payload = $"triage://pair-prompt?pc={Uri.EscapeDataString(pc)}&hid={helperId}&kid={B64Url(kidBytes)}&k={B64Url(k)}&name={Uri.EscapeDataString(name)}";
        var t = new Thread(() =>
        {
            try
            {
                ShowSetup(payload, name, () => { lock (keysGate) return !key.Pending; },
                          () => { lock (keysGate) { foreach (var id in keys.Keys.Where(id => id != kid).ToList()) keys.Remove(id); SaveKeys(); } });
            }
            catch { }
            finally
            {
                lock (keysGate) if (key.Pending) keys.Remove(kid);         // never scanned: that key goes
                Volatile.Write(ref enrolling, null);
            }
        }) { IsBackground = true };
        t.SetApartmentState(ApartmentState.STA);
        t.Start();
        return true;
    }

    static string B64Url(byte[] b) => Convert.ToBase64String(b).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    /// The key folder, in the system's own profile. Anything odd about it (a link, someone else owning it) and the
    /// helper refuses to use it rather than trying to repair it.
    static bool SecureDir()
    {
        try
        {
            var di = new DirectoryInfo(KeysDir);
            if (!di.Exists)
            {
                var ds = new DirectorySecurity();
                ds.SetOwner(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null));
                ds.SetAccessRuleProtection(true, false);
                ds.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), FileSystemRights.FullControl,
                    InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
                // administrators too, so the installer can delete it when the box is unticked or Triage is removed
                ds.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null), FileSystemRights.FullControl,
                    InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
                di.Create(ds);
                di.Refresh();
            }
            if ((di.Attributes & FileAttributes.ReparsePoint) != 0) return false;
            var owner = di.GetAccessControl().GetOwner(typeof(SecurityIdentifier)) as SecurityIdentifier;
            return owner != null && (owner.IsWellKnown(WellKnownSidType.LocalSystemSid) || owner.IsWellKnown(WellKnownSidType.BuiltinAdministratorsSid));
        }
        catch { return false; }
    }

    static bool LoadKeys()
    {
        if (!SecureDir()) return false;
        try
        {
            if (File.Exists(KeysFile) && JsonNode.Parse(File.ReadAllText(KeysFile)) is JsonObject o)
                lock (keysGate)
                {
                    helperId = o.Str("hid") ?? "";
                    if (o["keys"] is JsonObject ks)
                        foreach (var (kid, v) in ks)
                            if (v is JsonObject e && e.Str("k") is string kb)
                                keys[kid] = new Key { K = Convert.FromBase64String(kb), Last = (long)(e.Dbl("last") ?? 0) };
                }
        }
        catch { }
        if (helperId.Length == 0) { helperId = B64Url(RandomNumberGenerator.GetBytes(16)); lock (keysGate) SaveKeys(); }
        return true;
    }

    /// Only keys a phone has checked in with; written whole, then swapped in.
    static void SaveKeys()
    {
        try
        {
            if (!SecureDir()) return;
            var ks = new JsonObject();
            foreach (var (kid, k) in keys) if (!k.Pending) ks[kid] = new JsonObject { ["k"] = Convert.ToBase64String(k.K), ["last"] = k.Last };
            var tmp = KeysFile + ".new";
            File.WriteAllText(tmp, new JsonObject { ["hid"] = helperId, ["keys"] = ks }.ToJsonString());
            File.Move(tmp, KeysFile, true);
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
                var s = WTSGetActiveConsoleSessionId();
                if (s == 0xFFFFFFFF) continue;                               // the console is between sessions: wait
                if (helper != null && (helper.HasExited || s != helperSession)) { End(helper); helper = null; }
                if (helper == null) { helper = Launch(s); helperSession = s; }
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
    static Process? Launch(uint s)
    {
        if (!WTSQueryUserToken(s, out var user)) return null;                // nobody signed in there
        CloseHandle(user);
        if (!OpenProcessToken(GetCurrentProcess(), 0x000F01FF, out var mine)) return null;   // TOKEN_ALL_ACCESS
        try
        {
            if (!DuplicateTokenEx(mine, 0x000F01FF, IntPtr.Zero, 2, 1, out var dup)) return null;   // SecurityImpersonation, TokenPrimary
            try
            {
                var sid = s;
                if (!SetTokenInformation(dup, 12, ref sid, 4)) return null; // TokenSessionId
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
        if (n < 0 || n > 16 << 20) return null;
        var b = new byte[n];
        return Fill(s, b) ? b : null;
    }

    static bool Fill(Stream s, byte[] b)
    {
        var got = 0;
        while (got < b.Length) { var r = s.Read(b, got, b.Length - got); if (r <= 0) return false; got += r; }
        return true;
    }

    static async Task WriteAsync(Stream s, byte[] b, CancellationToken ct)
    {
        await s.WriteAsync(BitConverter.GetBytes(b.Length), ct);
        await s.WriteAsync(b, ct);
        await s.FlushAsync(ct);
    }

    static async Task<byte[]?> ReadAsync(Stream s, CancellationToken ct)
    {
        var len = new byte[4];
        if (!await FillAsync(s, len, ct)) return null;
        var n = BitConverter.ToInt32(len);
        if (n < 0 || n > 16 << 20) return null;
        var b = new byte[n];
        return await FillAsync(s, b, ct) ? b : null;
    }

    static async Task<bool> FillAsync(Stream s, byte[] b, CancellationToken ct)
    {
        var got = 0;
        while (got < b.Length) { var r = await s.ReadAsync(b.AsMemory(got), ct); if (r <= 0) return false; got += r; }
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
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessAsUser(IntPtr token, string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string? dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern bool GetNamedPipeClientSessionId(IntPtr pipe, out uint session);
    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetThreadDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
}
