using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

namespace Triage.Remote;

// MARK: - Pocket Terminal: this PC's command line, on your phone (PocketTerminal.swift on the Mac)
//
// Off until it's switched on here, for each phone by name, and only with Full control. The phone keeps a key it can't use
// without its fingerprint, face, or passcode, and this PC checks a fresh signature from it every time the terminal is
// opened: a paired phone alone isn't enough. What's typed is never written down; that one was opened is.
//
// A terminal keeps running when the phone goes away, and the phone picks up where it left off.

/// Which phones may, and the key each one signs with.
public static class TermAccess
{
    public sealed record Phone(string? Key, double Since);
    static readonly object gate = new();

    public static Dictionary<string, Phone> All
    {
        get { try { return Store.Str("terminal.phones") is { } s ? JsonSerializer.Deserialize<Dictionary<string, Phone>>(s) ?? new() : new(); } catch { return new(); } }
        set => Store.Set("terminal.phones", JsonSerializer.Serialize(value));
    }
    public static bool On(string? id) { lock (gate) return id != null && All.ContainsKey(id); }
    public static bool Waiting(string id) { lock (gate) return All.TryGetValue(id, out var p) && p.Key == null; }
    public static void Set(string id, bool on)
    {
        lock (gate) { var a = All; if (on) a[id] = new(null, DateTimeOffset.UtcNow.ToUnixTimeSeconds()); else if (!a.Remove(id)) return; All = a; }
        if (!on) PocketTerminal.Shared.End(id);
    }
    /// The first key after it was switched on here is the phone's; after that only that one counts.
    public static bool Enroll(string id, string key)
    {
        lock (gate)
        {
            var a = All;
            if (!a.TryGetValue(id, out var p)) return false;
            if (p.Key != null) return p.Key == key;
            using var k = Read(key); if (k == null) return false;
            a[id] = p with { Key = key }; All = a; return true;
        }
    }
    static ECDsa? Read(string key)
    {
        try
        {
            var b = Convert.FromBase64String(key); if (b.Length != 65 || b[0] != 4) return null;
            return ECDsa.Create(new ECParameters { Curve = ECCurve.NamedCurves.nistP256, Q = new ECPoint { X = b[1..33], Y = b[33..] } });
        }
        catch { return null; }
    }
    public static byte[] Says(string phone, string nonce) => Encoding.UTF8.GetBytes($"triage-terminal-v1|{phone}|{nonce}");
    public static bool Check(string id, string nonce, string sig)
    {
        string? key; lock (gate) key = All.TryGetValue(id, out var p) ? p.Key : null;
        if (key == null) return false;
        using var k = Read(key);
        try { return k != null && k.VerifyData(Says(id, nonce), Convert.FromBase64String(sig), HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence); } catch { return false; }
    }
}

/// One connection's pass: a question to sign, and how long the last right answer lasts.
public sealed class TermGate
{
    public string? Nonce; public DateTime Good = DateTime.MinValue;
    public static readonly TimeSpan Lasts = TimeSpan.FromMinutes(10);
    public bool Open => DateTime.UtcNow - Good < Lasts;
}

/// A program with a terminal of its own (Windows' pseudoconsole).
public sealed class TermSession
{
    public readonly string Id = Guid.NewGuid().ToString("N")[..8], Name, Kind, Phone; public readonly DateTimeOffset Began = DateTimeOffset.UtcNow;
    public int Pid { get; private set; }
    public int? Code { get { lock (gate) return code; } }
    public const int Most = 1 << 20;
    readonly object gate = new();
    int? code; bool closed;
    byte[] held = new byte[65536]; int count; long before;           // what it said lately, and how much came before that
    long read; DateTime readAt = DateTime.MinValue;
    TaskCompletionSource news = new(TaskCreationOptions.RunContinuationsAsynchronously);
    IntPtr console, job; SafeProcessHandle? process; FileStream? input, output;

    public TermSession(string name, string kind, string phone, string command, string cwd, int cols, int rows)
    {
        Name = name; Kind = kind; Phone = phone;
        if (!CreatePipe(out var inRead, out var inWrite, IntPtr.Zero, 0) || !CreatePipe(out var outRead, out var outWrite, IntPtr.Zero, 0)) throw new Win32Exception();
        var hr = CreatePseudoConsole(new Coord((short)cols, (short)rows), inRead, outWrite, 0, out console);
        inRead.Dispose(); outWrite.Dispose();
        if (hr != 0) { inWrite.Dispose(); outRead.Dispose(); throw new Win32Exception(hr); }
        nint size = 0; InitializeProcThreadAttributeList(IntPtr.Zero, 1, 0, ref size);
        var list = Marshal.AllocHGlobal(size); var pi = new ProcessInfo();
        try
        {
            if (!InitializeProcThreadAttributeList(list, 1, 0, ref size) || !UpdateProcThreadAttribute(list, 0, 0x00020016, console, IntPtr.Size, IntPtr.Zero, IntPtr.Zero)) throw new Win32Exception();
            // told to use no handles of ours: with ours handed down, what it says would go to Triage's own output instead of the console
            var si = new StartupInfoEx { Info = { cb = Marshal.SizeOf<StartupInfoEx>(), dwFlags = 0x100 }, List = list };
            job = CreateJobObject(IntPtr.Zero, null); var limit = new JobLimits { Basic = { Flags = 0x2000 } };      // whatever it starts goes when it does
            SetInformationJobObject(job, 9, ref limit, Marshal.SizeOf<JobLimits>());
            var env = Environment.GetEnvironmentVariables().Cast<System.Collections.DictionaryEntry>().ToDictionary(e => (string)e.Key, e => (string?)e.Value ?? "", StringComparer.OrdinalIgnoreCase);
            foreach (var k in env.Keys.Where(k => k.StartsWith("TRIAGE_", StringComparison.OrdinalIgnoreCase)).ToList()) env.Remove(k);
            env["TERM_PROGRAM"] = "Triage"; env["COLORTERM"] = "truecolor";
            var block = string.Concat(env.OrderBy(e => e.Key, StringComparer.OrdinalIgnoreCase).Select(e => $"{e.Key}={e.Value}\0")) + "\0";
            var line = new StringBuilder(command);
            // started asleep, so it's in its job before it can start anything itself
            if (!CreateProcess(null, line, IntPtr.Zero, IntPtr.Zero, false, 0x00080000 | 0x00000400 | 0x00000004, block, cwd, ref si, out pi)) throw new Win32Exception();
            AssignProcessToJobObject(job, pi.hProcess); ResumeThread(pi.hThread); CloseHandle(pi.hThread);
        }
        catch { ClosePseudoConsole(console); inWrite.Dispose(); outRead.Dispose(); if (job != IntPtr.Zero) CloseHandle(job); throw; }
        finally { DeleteProcThreadAttributeList(list); Marshal.FreeHGlobal(list); }
        Pid = pi.pid; process = new SafeProcessHandle(pi.hProcess, true);
        input = new FileStream(inWrite, FileAccess.Write, 1); output = new FileStream(outRead, FileAccess.Read, 1);
        new Thread(Listen) { IsBackground = true, Name = "terminal" }.Start();
        new Thread(Wait) { IsBackground = true, Name = "terminal end" }.Start();
    }

    void Listen()
    {
        var b = new byte[65536];
        try { for (int n; (n = output!.Read(b, 0, b.Length)) > 0;) Said(b.AsSpan(0, n)); } catch { }
        lock (gate) { closed = true; Tell(); }
    }
    void Said(ReadOnlySpan<byte> d)
    {
        lock (gate)
        {
            // someone is reading and can't keep up: let the program wait, like a slow screen would. Nobody reading: keep the end of it.
            while (before + count - read > Most && (DateTime.UtcNow - readAt).TotalSeconds < 15 && code == null) System.Threading.Monitor.Wait(gate, 1000);
            if (count + d.Length > held.Length) Array.Resize(ref held, Math.Max(held.Length * 2, count + d.Length));
            d.CopyTo(held.AsSpan(count)); count += d.Length;
            if (count > Most + 65536) { var k = count - Most; Buffer.BlockCopy(held, k, held, 0, Most); count = Most; before += k; }
            Tell();
        }
    }
    void Tell() { var t = news; news = new(TaskCreationOptions.RunContinuationsAsynchronously); t.TrySetResult(); System.Threading.Monitor.PulseAll(gate); }
    void Wait()
    {
        WaitForSingleObject(process!, uint.MaxValue); GetExitCodeProcess(process!, out var c);
        // closing the console lets out the last it had to say, then ends the listening
        ClosePseudoConsole(Interlocked.Exchange(ref console, IntPtr.Zero));
        lock (gate) { for (var i = 0; i < 20 && !closed; i++) System.Threading.Monitor.Wait(gate, 100); code = unchecked((int)c); Tell(); }
        try { input!.Dispose(); output!.Dispose(); } catch { }
        CloseHandle(Interlocked.Exchange(ref job, IntPtr.Zero)); process!.Dispose();
        PocketTerminal.Shared.Tell();
    }

    D Piece(long from)
    {
        var at = Math.Max(from, before); var end = before + count; at = Math.Min(at, end); var to = Math.Min(end, at + 49152);
        read = Math.Max(read, to); readAt = DateTime.UtcNow; System.Threading.Monitor.PulseAll(gate);
        var o = new D { ["from"] = at, ["to"] = to, ["end"] = end, ["data"] = Convert.ToBase64String(held, (int)(at - before), (int)(to - at)) };
        if (code is { } c && to >= end) o["code"] = c;
        return o;
    }
    /// What came after `from`. With nothing new, the answer waits for something, or for `wait` seconds.
    public async Task<D> After(long from, double wait)
    {
        var until = DateTime.UtcNow.AddSeconds(Math.Min(wait, 20));
        while (true)
        {
            Task t;
            lock (gate) { readAt = DateTime.UtcNow; if (before + count > from || code != null || DateTime.UtcNow >= until) return Piece(from); t = news.Task; }
            await Task.WhenAny(t, Task.Delay(TimeSpan.FromMilliseconds(Math.Max(1, (until - DateTime.UtcNow).TotalMilliseconds))));
        }
    }
    public bool Write(byte[] d) { try { lock (input!) { input.Write(d); input.Flush(); } return true; } catch { return false; } }
    public void Size(int cols, int rows) { var c = console; if (c != IntPtr.Zero && Code == null) ResizePseudoConsole(c, new Coord((short)cols, (short)rows)); }
    /// Closing the window, and all that runs in it.
    public void End() { if (Code == null && process is { IsClosed: false } p) try { TerminateJobObject(job, 1); TerminateProcess(p, 1); } catch (ObjectDisposedException) { } }

    public D Wire { get { var d = new D { ["id"] = Id, ["name"] = Name, ["kind"] = Kind, ["began"] = Began.ToUnixTimeSeconds() }; if (Code is { } c) d["code"] = c; return d; } }

    [StructLayout(LayoutKind.Sequential)] readonly record struct Coord(short X, short Y);
    [StructLayout(LayoutKind.Sequential)] struct StartupInfo { public int cb; public IntPtr r1, desktop, title; public int x, y, w, h, cw, ch, fill, dwFlags; public short show, cbR2; public IntPtr r2, hIn, hOut, hErr; }
    [StructLayout(LayoutKind.Sequential)] struct StartupInfoEx { public StartupInfo Info; public IntPtr List; }
    [StructLayout(LayoutKind.Sequential)] struct ProcessInfo { public IntPtr hProcess, hThread; public int pid, tid; }
    [StructLayout(LayoutKind.Sequential)] struct JobBasic { public long A, B; public uint Flags; public nuint Min, Max; public uint Active; public nuint Affinity; public uint Priority, Scheduling; }
    [StructLayout(LayoutKind.Sequential)] struct JobLimits { public JobBasic Basic; public ulong I1, I2, I3, I4, I5, I6; public nuint P, J, PeakP, PeakJ; }
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CreatePipe(out SafeFileHandle read, out SafeFileHandle write, IntPtr attributes, int size);
    [DllImport("kernel32.dll")] static extern int CreatePseudoConsole(Coord size, SafeFileHandle input, SafeFileHandle output, uint flags, out IntPtr console);
    [DllImport("kernel32.dll")] static extern int ResizePseudoConsole(IntPtr console, Coord size);
    [DllImport("kernel32.dll")] static extern void ClosePseudoConsole(IntPtr console);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool InitializeProcThreadAttributeList(IntPtr list, int count, int flags, ref nint size);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool UpdateProcThreadAttribute(IntPtr list, uint flags, IntPtr attribute, IntPtr value, nint size, IntPtr previous, IntPtr returned);
    [DllImport("kernel32.dll")] static extern void DeleteProcThreadAttributeList(IntPtr list);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, EntryPoint = "CreateProcessW")] static extern bool CreateProcess(string? app, StringBuilder line, IntPtr pa, IntPtr ta, bool inherit, uint flags, string env, string cwd, ref StartupInfoEx si, out ProcessInfo pi);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr attributes, string? name);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int what, ref JobLimits limits, int size);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll")] static extern bool TerminateJobObject(IntPtr job, uint code);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(SafeProcessHandle process, uint code);
    [DllImport("kernel32.dll")] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(SafeProcessHandle handle, uint ms);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(SafeProcessHandle process, out uint code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
}

public sealed class PocketTerminal
{
    public static readonly PocketTerminal Shared = new();
    public event Action? Changed;
    readonly object gate = new();
    readonly List<TermSession> open = new();
    public const int Most = 8;

    public int Running { get { lock (gate) return open.Count(t => t.Code == null); } }
    public void Tell() => Changed?.Invoke();
    public void End(string? phone = null)
    {
        List<TermSession> gone; lock (gate) { gone = open.Where(t => phone == null || t.Phone == phone).ToList(); open.RemoveAll(gone.Contains); }
        foreach (var t in gone) t.End();
        if (gone.Count > 0) Tell();
    }

    /// Everything the phone's Terminal page asks, behind one op, so there's one door to guard. The caller has checked Full control.
    public async Task<D> Handle(JsonObject a, Session s)
    {
        static RemoteError No(string m) => new(m);
        var me = s.DeviceID ?? throw No("Pair this phone first"); var what = a.Str("do") ?? "state";
        if (!TermAccess.On(me)) return what == "state" ? new D { ["on"] = false, ["open"] = false } : throw No("Terminal is off for this phone. Turn it on in Triage on this PC: Settings › Phone.");
        TermSession? Mine() { lock (gate) return open.FirstOrDefault(t => t.Id == a.Str("id") && t.Phone == me); }
        switch (what)
        {
            case "state": lock (gate) return new D { ["on"] = true, ["open"] = s.Term.Open, ["running"] = open.Count(t => t.Phone == me && t.Code == null) };
            case "ask":        // the phone's key, and a question to sign
                if (a.Str("key") is not { } key || !TermAccess.Enroll(me, key)) throw No("This phone's key has changed. Turn Terminal off and on again for it on this PC: Settings › Phone.");
                return new D { ["nonce"] = s.Term.Nonce = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)), ["phone"] = me };
            case "unlock":
                var n = Interlocked.Exchange(ref s.Term.Nonce, null);      // one question, one try
                if (n == null || a.Str("sig") is not { } sig) throw No("Try again");
                if (!TermAccess.Check(me, n, sig)) { RemoteServer.Shared.Record(s.DeviceName, "Terminal: the phone's signature was wrong"); throw No("That didn't match this phone's key. Try again."); }
                s.Term.Good = DateTime.UtcNow; return Home(me);
            case "lock": s.Term.Good = DateTime.MinValue; s.Term.Nonce = null; return new D();
        }
        if (!s.Term.Open) throw No("Terminal is locked");
        s.Term.Good = DateTime.UtcNow;
        int cols = Math.Clamp((int)(a.Long("cols") ?? 80), 2, 500), rows = Math.Clamp((int)(a.Long("rows") ?? 24), 1, 300);
        switch (what)
        {
            case "home": return Home(me);
            case "docker": return await Task.Run(Containers);
            case "open":
                if (Running >= Most) throw No($"{Most} terminals are already open. Close one first.");
                var p = await Task.Run(() => Make(a)); TermSession t;
                try { t = new TermSession(p.Name, p.Kind, me, p.Command, p.Cwd, cols, rows); } catch (Win32Exception e) { throw No($"Windows didn't let Triage start it: {e.Message}"); } catch (EntryPointNotFoundException) { throw No("This needs a newer Windows (10, version 1809, or later)."); }
                lock (gate) open.Add(t); Tell();
                RemoteServer.Shared.Record(s.DeviceName, p.Kind == "shell" ? "Opened a terminal" : $"Terminal: {p.Name}");
                return t.Wire;
            case "read": return await (Mine() ?? throw No("That terminal has closed")).After(a.Long("from") ?? 0, a.Dbl("wait") ?? 0);
            case "write":
                byte[] d; try { d = Convert.FromBase64String(a.Str("data") ?? ""); } catch { throw No("It isn't taking what you type"); }
                if (d.Length > 1 << 20 || !(Mine() ?? throw No("That terminal has closed")).Write(d)) throw No("It isn't taking what you type");
                return new D();
            case "size": Mine()?.Size(cols, rows); return new D();
            case "close": if (Mine() is { } gone) { gone.End(); lock (gate) open.Remove(gone); Tell(); } return new D();
            default: throw No("This PC doesn't know that yet. Update Triage on it.");
        }
    }

    D Home(string me) { lock (gate) return new D { ["terminals"] = open.Where(t => t.Phone == me).Select(t => t.Wire).ToList(), ["shells"] = Shells().Select(x => new D { ["id"] = x.Id, ["name"] = x.Name }).ToList(), ["docker"] = Docker != null }; }

    // MARK: What to run

    public sealed record Shell(string Id, string Name, string Command);
    public static List<Shell> Shells()
    {
        var l = new List<Shell>(); string F(Environment.SpecialFolder f, string rest) => Path.Combine(Environment.GetFolderPath(f), rest);
        var seven = new[] { F(Environment.SpecialFolder.ProgramFiles, @"PowerShell\7\pwsh.exe"), F(Environment.SpecialFolder.LocalApplicationData, @"Microsoft\WindowsApps\pwsh.exe") }.FirstOrDefault(x => File.Exists(x) || Link(x));
        if (seven != null) l.Add(new("pwsh", "PowerShell 7", $"\"{seven}\" -NoLogo"));
        l.Add(new("powershell", "Windows PowerShell", $"\"{F(Environment.SpecialFolder.System, @"WindowsPowerShell\v1.0\powershell.exe")}\" -NoLogo"));
        l.Add(new("cmd", "Command Prompt", $"\"{F(Environment.SpecialFolder.System, "cmd.exe")}\""));
        if (Linux() is { } d) l.Add(new("wsl", $"Linux ({d})", $"\"{F(Environment.SpecialFolder.System, "wsl.exe")}\" ~"));
        if (F(Environment.SpecialFolder.ProgramFiles, @"Git\bin\bash.exe") is var g && File.Exists(g)) l.Add(new("git", "Git Bash", $"\"{g}\" -i -l"));
        return l;
    }
    /// A Store app's stand-in is a link with nothing in it, and File.Exists says no.
    static bool Link(string p) { try { return new FileInfo(p).Attributes is var a && (int)a != -1; } catch { return false; } }
    /// The Linux that `wsl` opens, if there is one.
    static string? Linux()
    {
        if (!OperatingSystem.IsWindows()) return null;
        try { using var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Lxss"); if (k?.GetValue("DefaultDistribution") is not string id) return null; using var d = k.OpenSubKey(id); return d?.GetValue("DistributionName") as string is { } n && !n.StartsWith("docker-desktop") ? n : null; } catch { return null; }
    }
    static string? docker;
    public static string? Docker => docker ??= PortsModel.FindDocker();

    public sealed record Plan(string Name, string Kind, string Command, string Cwd);
    static string Quote(string x) => x.Length > 0 && x.All(c => char.IsLetterOrDigit(c) || "-_./:\\".Contains(c)) ? x : "\"" + x.Replace("\"", "") + "\"";

    /// Docker runs by name with its own words, never through a shell, so a container's name can't be a command.
    public static Plan Make(JsonObject a)
    {
        var kind = a.Str("kind") ?? "shell"; var home = Platform.Home;
        if (kind == "shell") { var l = Shells(); var x = l.FirstOrDefault(y => y.Id == a.Str("shell")) ?? l[0]; return new(x.Name, kind, x.Command, home); }
        var d = Docker ?? throw new RemoteError("Docker isn't on this PC, or Triage can't find it.");
        string Line(params string[] w) => $"\"{d}\" " + string.Join(" ", w.Select(Quote));
        switch (kind)
        {
            case "logs" or "exec":
                var c = List(d).FirstOrDefault(x => (string)x["id"]! == a.Str("container")) ?? throw new RemoteError("That container is gone"); string id = (string)c["id"]!, name = (string)c["name"]!;
                return kind == "logs" ? new($"{name} logs", kind, Line("logs", "--follow", "--tail", "500", id), home)
                    : new(name, kind, Line("exec", "-it", id, "sh", "-c") + " \"command -v bash >/dev/null 2>&1 && exec bash || exec sh\"", home);      // the nicest shell it has
            case "compose":
                var p = Projects(d).FirstOrDefault(x => (string)x["name"]! == a.Str("project")); if (p == null || !Verbs.TryGetValue(a.Str("verb") ?? "", out var v)) throw new RemoteError("That project is gone");
                var files = (List<string>)p["files"]!; var cwd = files.Count > 0 && Path.GetDirectoryName(files[0]) is { } w && Directory.Exists(w) ? w : home;
                return new($"{p["name"]} {a.Str("verb")}", kind, Line(new[] { "compose", "-p", (string)p["name"]! }.Concat(files.SelectMany(f => new[] { "-f", f })).Concat(v).ToArray()), cwd);
            default: throw new RemoteError("This PC doesn't know that yet. Update Triage on it.");
        }
    }
    static readonly Dictionary<string, string[]> Verbs = new() { ["up"] = new[] { "up", "-d" }, ["down"] = new[] { "down" }, ["restart"] = new[] { "restart" }, ["pull"] = new[] { "pull" }, ["stop"] = new[] { "stop" }, ["logs"] = new[] { "logs", "--follow", "--tail", "300" } };

    static D Containers()
    {
        var none = new D { ["docker"] = Docker != null, ["running"] = false, ["containers"] = new List<D>(), ["projects"] = new List<D>() };
        if (Docker is not { } d || !char.IsDigit(Platform.Run(d, "version --format \"{{.Server.Version}}\"", 6000).Trim().FirstOrDefault())) return none;
        return new D { ["docker"] = true, ["running"] = true, ["containers"] = List(d), ["projects"] = Projects(d) };
    }
    static List<D> List(string d) => ContainersFrom(Platform.Run(d, "ps -a --format \"{{.ID}}\\t{{.Names}}\\t{{.Image}}\\t{{.Status}}\\t{{.Label \\\"com.docker.compose.project\\\"}}\"", 8000));
    public static List<D> ContainersFrom(string o) => o.Split('\n').Select(l => l.TrimEnd('\r').Split('\t')).Where(f => f.Length >= 4)
        .Select(f => new D { ["id"] = f[0], ["name"] = f[1], ["image"] = f[2], ["status"] = f[3], ["running"] = f[3].StartsWith("Up"), ["project"] = f.Length > 4 ? f[4] : "" }).ToList();
    static List<D> Projects(string d) => ProjectsFrom(Platform.Run(d, "compose ls -a --format json", 8000));
    public static List<D> ProjectsFrom(string o)
    {
        try
        {
            return o.IndexOf('[') is var i and >= 0 && JsonNode.Parse(o[i..]) is JsonArray l ? l.OfType<JsonObject>().Where(p => p.Str("Name") != null)
                .Select(p => new D { ["name"] = p.Str("Name"), ["status"] = p.Str("Status") ?? "", ["files"] = (p.Str("ConfigFiles") ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries).ToList() }).ToList() : new();
        }
        catch { return new(); }
    }
}
