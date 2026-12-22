using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Principal;

namespace Triage;

// How fast a game is drawing, read from Windows' own event tracing (what PresentMon and most benchmarks use). Windows
// notes every finished frame anyway; this only listens. Nothing is put inside the game, so there's nothing for an
// anti-cheat to object to and nothing for the game to slow down for.

/// The numbers from a list of frame times. Pure, so the build can check it.
public sealed class FrameStats
{
    readonly Queue<long> times = new();      // when each frame was handed over, in 100 ns, oldest first
    public long Last { get; private set; }
    const long Second = 10_000_000, Keep = 30 * Second;

    public void Add(long t)
    {
        if (t < Last) return;                // the buffers of two processors can arrive out of order by a hair
        Last = t; times.Enqueue(t);
        while (times.Count > 0 && t - times.Peek() > Keep || times.Count > 20_000) times.Dequeue();
    }

    public readonly record struct Reading(double Fps, double Low1, double FrameMs);

    /// Frames per second over the last second, the average of the slowest 1% over the last 30 seconds, and the time per frame.
    public Reading? Read(long now)
    {
        if (times.Count < 3 || now - Last > 3 * Second) return null;      // it stopped drawing (or paused)
        var a = times.ToArray();
        var i = a.Length - 1;
        while (i > 0 && Last - a[i - 1] <= Second) i--;
        var span = Last - a[i]; var n = a.Length - 1 - i;
        if (n < 1 || span <= 0) return null;
        var fps = n * (double)Second / span;
        var gaps = new long[a.Length - 1];
        for (var k = 1; k < a.Length; k++) gaps[k - 1] = a[k] - a[k - 1];
        Array.Sort(gaps);
        var worst = Math.Max(1, gaps.Length / 100);
        var avg = gaps[^worst..].Average();
        return new(fps, avg > 0 ? Math.Min(fps, Second / avg) : fps, 1000.0 / fps);
    }
}

public sealed class FrameWatch : IDisposable
{
    public static readonly FrameWatch Shared = new();
    const string Session = "Triage frames";
    static readonly Guid Dxgi = new("CA11C036-0102-4A2D-A6AD-F03CFED5D3C9"), D3D9 = new("783ACA0A-790E-4D7F-8451-AA850511C6B9"), Kernel = new("802EC45A-1E99-4B83-9920-87C98277BA9D");

    readonly object gate = new();
    // each window a game draws to is counted apart, or a launcher drawn on top would add to the game's number
    readonly Dictionary<(int pid, ulong chain), FrameStats> seen = new();
    ulong trace;
    Callback? keep;                      // the callback must outlive the trace
    Thread? thread;
    volatile bool running;
    public string? Problem { get; private set; }
    public bool Running => running;
    public long Events;

    /// Windows lets administrators and the "Performance Log Users" group read frame timing.
    public static bool Allowed()
    {
        if (!OperatingSystem.IsWindows()) return false;
        using var me = WindowsIdentity.GetCurrent();
        return new WindowsPrincipal(me).IsInRole(WindowsBuiltInRole.Administrator) || (me.Groups?.Any(g => g.Value == "S-1-5-32-559") ?? false);
    }

    /// Windows keeps a trace going after the app that asked for it is gone, so ours ends with Triage however it's closed.
    FrameWatch() => AppDomain.CurrentDomain.ProcessExit += (_, _) => { if (running) Stop(Session); };

    public bool Start()
    {
        lock (gate)
        {
            if (running) return true;
            if (!OperatingSystem.IsWindows()) { Problem = "Only on Windows"; return false; }
            Stop(Session);               // one left behind by a Triage that was ended
            var p = Props();
            var r = StartTrace(out var session, Session, p);
            if (r != 0) { Problem = r == 5 ? "Windows hasn't given Triage permission to read frame timing yet" : $"Windows said no (error {r})"; return false; }
            Enable(session, Dxgi, 0, 42, 55);           // DirectX 10, 11, and 12
            Enable(session, D3D9, 0, 1);                // older games
            Enable(session, Kernel, 0x8000001, 184);    // everything else (Vulkan, OpenGL), counted only when the two above are silent
            var log = new byte[448];
            var name = Marshal.StringToHGlobalUni(Session);
            keep = OnEvent;
            BitConverter.GetBytes((long)name).CopyTo(log, 8);
            BitConverter.GetBytes(0x100u | 0x10000000u).CopyTo(log, 28);      // real time, event records
            BitConverter.GetBytes((long)Marshal.GetFunctionPointerForDelegate(keep)).CopyTo(log, 424);
            trace = OpenTrace(log);
            Marshal.FreeHGlobal(name);
            if (trace == ulong.MaxValue) { Problem = $"Couldn't listen (error {Marshal.GetLastWin32Error()})"; Stop(Session); return false; }
            Problem = null; running = true; lock (seen) seen.Clear();
            var h = trace;
            thread = new Thread(() => { try { ProcessTrace(new[] { h }, 1, 0, 0); } catch { } running = false; }) { IsBackground = true, Name = "Triage frames", Priority = ThreadPriority.BelowNormal };
            thread.Start();
            return true;
        }
    }

    public void Stop()
    {
        lock (gate)
        {
            if (!running) return;
            Stop(Session);
            CloseTrace(trace);
            running = false;
            lock (seen) seen.Clear();
        }
    }
    public void Dispose() => Stop();

    static readonly ulong KernelChain = ulong.MaxValue;

    unsafe void OnEvent(IntPtr rec)
    {
        var e = (byte*)rec;
        var pid = *(int*)(e + 12); var at = *(long*)(e + 16); var id = *(ushort*)(e + 40); var len = *(ushort*)(e + 86); var data = *(byte**)(e + 96);
        var who = *(Guid*)(e + 24);
        ulong chain;
        if (who == Kernel) { if (id != 184) return; chain = KernelChain; }
        else
        {
            if (who == Dxgi ? id is not (42 or 55) : id != 1) return;
            if (len < 8) return;
            chain = *(ulong*)data;
            if (who == Dxgi && len >= 12 && (*(uint*)(data + 8) & 1) != 0) return;      // a test, not a frame
        }
        lock (seen)
        {
            Events++;
            if (!seen.TryGetValue((pid, chain), out var s))
            {
                if (seen.Count > 200) foreach (var old in seen.Where(x => at - x.Value.Last > 100_000_000).Select(x => x.Key).ToList()) seen.Remove(old);
                seen[(pid, chain)] = s = new();
            }
            s.Add(at);
        }
    }

    /// The app's fastest window. Null when it isn't drawing.
    public FrameStats.Reading? Read(int pid)
    {
        var now = DateTime.UtcNow.ToFileTimeUtc();
        lock (seen)
        {
            FrameStats.Reading? best = null, kernel = null;
            foreach (var (k, s) in seen)
            {
                if (k.pid != pid || s.Read(now) is not { } r) continue;
                if (k.chain == KernelChain) kernel = r;
                else if (best == null || r.Fps > best.Value.Fps) best = r;
            }
            return best ?? kernel;
        }
    }

    // MARK: Windows' tracing, by hand: EVENT_TRACE_PROPERTIES is 120 bytes, then room for the names

    static byte[] Props()
    {
        var p = new byte[120 + 2 * 256];
        void U(int at, uint v) => BitConverter.GetBytes(v).CopyTo(p, at);
        U(0, (uint)p.Length); U(40, 1); U(44, 0x20000);      // the precise clock; a traced session
        U(48, 64); U(52, 4); U(56, 16);                      // small buffers: this is a handful of events per frame
        U(64, 0x100); U(68, 1);                              // real time, handed over every second
        U(116, 120);
        return p;
    }
    static void Stop(string name) => ControlTrace(0, name, Props(), 1);

    /// Only the event that marks a finished frame: Windows drops the rest before they cost anything.
    static unsafe void Enable(ulong session, Guid provider, ulong keyword, params ushort[] ids)
    {
        var f = stackalloc byte[4 + 2 * ids.Length];
        f[0] = 1; f[1] = 0; *(ushort*)(f + 2) = (ushort)ids.Length;
        for (var i = 0; i < ids.Length; i++) *(ushort*)(f + 4 + 2 * i) = ids[i];
        var d = stackalloc byte[16];                          // EVENT_FILTER_DESCRIPTOR
        *(ulong*)d = (ulong)f; *(uint*)(d + 8) = (uint)(4 + 2 * ids.Length); *(uint*)(d + 12) = 0x80000200;
        var p = stackalloc byte[48];                          // ENABLE_TRACE_PARAMETERS
        new Span<byte>(p, 48).Clear();
        *(uint*)p = 2; *(byte**)(p + 32) = d; *(uint*)(p + 40) = 1;
        EnableTraceEx2(session, provider, 1, 5, keyword, 0, 0, p);
    }

    delegate void Callback(IntPtr record);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, EntryPoint = "StartTraceW")] static extern uint StartTrace(out ulong handle, string name, [In, Out] byte[] props);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, EntryPoint = "ControlTraceW")] static extern uint ControlTrace(ulong handle, string name, [In, Out] byte[] props, uint code);
    [DllImport("advapi32.dll")] static extern unsafe uint EnableTraceEx2(ulong handle, in Guid provider, uint code, byte level, ulong any, ulong all, uint timeout, byte* parameters);
    [DllImport("advapi32.dll", EntryPoint = "OpenTraceW", SetLastError = true)] static extern ulong OpenTrace([In, Out] byte[] log);
    [DllImport("advapi32.dll")] static extern uint ProcessTrace(ulong[] handles, uint count, IntPtr start, IntPtr end);
    [DllImport("advapi32.dll")] static extern uint CloseTrace(ulong handle);
}
