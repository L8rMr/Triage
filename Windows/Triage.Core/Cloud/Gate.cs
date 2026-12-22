using System.Collections.Concurrent;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using Triage.Remote;

namespace Triage.Cloud;

/// The QUIC door's own front gate, on UDP 52386.
///
/// Windows' QUIC listener (msquic) holds port 52385 exclusively, so nothing else can send from it: our STUN asked about a
/// random port instead, and the punch toward a phone ("An attempt was made to access a socket in a way forbidden by its
/// access permissions") never left. So every phone found the router closed. The gate owns its own port: STUN, punches, and
/// the phone's QUIC all use it, and it passes each phone's packets to the real door on this PC and the answers back.
/// QUIC doesn't mind the extra hop (it's all encrypted end to end; the gate only moves sealed packets).
public sealed class Gate
{
    public static readonly Gate Shared = new();
    public const int Port = 52386;
    /// The biggest QUIC packet the gate passes toward a phone: msquic's base size (1280-byte IPv6 MTU less headers is
    /// 1232; 1252 over IPv4), which fits any internet path, a phone carrier's included.
    const int MaxPayload = 1252;

    Socket? v4;
    readonly List<(Socket s, string addr)> v6 = new();      // one per stable IPv6 address: the router's firewall keys on it
    readonly ConcurrentDictionary<string, Flow> flows = new();
    readonly ConcurrentDictionary<string, TaskCompletionSource<(string, int)?>> stunWaits = new();
    readonly object gate = new();
    public bool Up { get; private set; }
    bool complained;
    volatile bool retrying;

    sealed class Flow
    {
        public required Socket Out;            // toward the PC's own QUIC door
        public required Socket From;           // the gate socket the phone came in on (answers leave from it)
        public required EndPoint Phone;
        public DateTime Last = DateTime.UtcNow;
        /// The PC's QUIC door has answered: a real phone, not just a stray or spoofed packet.
        public volatile bool Answered;
        public int LocalPort;
    }

    /// Limits, so a flood of packets from made-up addresses can't use up the PC's sockets and memory.
    const int MaxFlows = 64, MaxPerAddress = 8;

    /// loopback port the PC's door sees → the phone's real address, so the door can throttle the phone itself
    readonly System.Collections.Concurrent.ConcurrentDictionary<int, IPEndPoint> phones = new();
    public IPEndPoint? PhoneFor(int loopbackPort) => phones.TryGetValue(loopbackPort, out var e) ? e : null;

    public void Start()
    {
        lock (gate)
        {
            if (Up || !NetOptions.Gate) return;     // Settings › Advanced › Front gate
            try
            {
                v4 = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
                Quiet(v4);
                v4.Bind(new IPEndPoint(IPAddress.Any, Port));
                _ = Task.Run(() => Receive(v4));
            }
            catch (Exception e) { v4?.Dispose(); v4 = null; if (!complained) RemoteServer.Shared.Record("Internet", $"Front gate couldn't open UDP {Port} ({e.Message})"); }
            foreach (var a in NetOptions.IPv6 ? Reach.PublicV6() : new List<string>())
            {
                try
                {
                    var s = new Socket(AddressFamily.InterNetworkV6, SocketType.Dgram, ProtocolType.Udp);
                    Quiet(s);
                    s.Bind(new IPEndPoint(IPAddress.Parse(a), Port));
                    v6.Add((s, a));
                    _ = Task.Run(() => Receive(s));
                }
                catch (Exception e) { if (!complained) RemoteServer.Shared.Record("Internet", $"Front gate couldn't open [{a}]:{Port} ({e.Message})"); }
            }
            Up = v4 != null || v6.Count > 0;
            if (!Up)
            {
                // Windows hands this port out to any app now and then. It used to stay shut until Triage restarted, and
                // phones away from home couldn't get in: keep trying until it's free. (Said once in the log.)
                complained = true;
                if (!retrying) { retrying = true; _ = Task.Run(async () => { while (!Up && NetOptions.Gate) { await Task.Delay(TimeSpan.FromSeconds(30)); Start(); } retrying = false; }); }
                return;
            }
            complained = false;
            if (Up) RemoteServer.Shared.Record("Internet", $"Front gate open on UDP {Port}" + (v6.Count > 0 ? $" (IPv4 and {v6.Count} IPv6)" : ""));
            _ = Task.Run(Sweep);
        }
    }

    /// Windows reports a "port unreachable" from a far side as an error on the next receive; ignore those.
    static void Quiet(Socket s)
    {
        try { const int SIO_UDP_CONNRESET = -1744830452; s.IOControl(SIO_UDP_CONNRESET, new byte[] { 0 }, null); } catch { }
    }

    /// The first stable IPv6 address the gate listens on (what an IPv6 phone should aim for), if any.
    public string? V6 => v6.Count > 0 ? v6[0].addr : null;

    async Task Receive(Socket s)
    {
        var buf = new byte[65536];
        EndPoint any = s.AddressFamily == AddressFamily.InterNetwork ? new IPEndPoint(IPAddress.Any, 0) : new IPEndPoint(IPAddress.IPv6Any, 0);
        while (true)
        {
            SocketReceiveFromResult r;
            try { r = await s.ReceiveFromAsync(buf, SocketFlags.None, any); }
            catch (ObjectDisposedException) { return; }
            catch { await Task.Delay(50); continue; }
            var n = r.ReceivedBytes;
            if (n <= 0) continue;
            // a STUN answer (magic cookie 0x2112A442 at byte 4) to one of our questions
            if (n >= 20 && buf[0] == 0x01 && buf[1] == 0x01 && buf[4] == 0x21 && buf[5] == 0x12 && buf[6] == 0xA4 && buf[7] == 0x42)
            {
                var id = Convert.ToHexString(buf, 8, 12);
                if (stunWaits.TryRemove(id, out var w)) w.TrySetResult(Stun.Parse(buf.AsSpan(0, n).ToArray()));
                continue;
            }
            if (n == 12 && Encoding.ASCII.GetString(buf, 0, n) == "triage-knock") continue;     // the other side's punch
            var key = r.RemoteEndPoint.ToString()!;
            if (!flows.TryGetValue(key, out var f))
            {
                // only a QUIC Initial (long header, type 0, padded to at least 1200 bytes) may start a flow, and only
                // while there's room: everything else is dropped without a socket being spent on it
                var initial = n >= 1200 && (buf[0] & 0xC0) == 0xC0 && (buf[0] & 0x30) == 0x00;
                if (!initial || flows.Count >= MaxFlows) continue;
                var ip = (r.RemoteEndPoint as IPEndPoint)?.Address;
                if (ip != null && flows.Values.Count(x => (x.Phone as IPEndPoint)?.Address.Equals(ip) == true) >= MaxPerAddress) continue;
                f = flows.GetOrAdd(key, _ => Open(s, r.RemoteEndPoint));
            }
            f.Last = DateTime.UtcNow;
            try { await f.Out.SendAsync(buf.AsMemory(0, n), SocketFlags.None); } catch { }
        }
    }

    Flow Open(Socket from, EndPoint phone)
    {
        // to the door over loopback, from a socket of our own per phone, so each phone keeps its own QUIC path
        var o = new Socket(AddressFamily.InterNetworkV6, SocketType.Dgram, ProtocolType.Udp) { DualMode = true };
        Quiet(o);
        o.Connect(new IPEndPoint(IPAddress.IPv6Loopback, Ports.Quic));
        var f = new Flow { Out = o, From = from, Phone = phone, LocalPort = (o.LocalEndPoint as IPEndPoint)?.Port ?? 0 };
        if (phone is IPEndPoint pe && f.LocalPort != 0) phones[f.LocalPort] = pe;
        _ = Task.Run(async () =>
        {
            var b = new byte[65536];
            while (true)
            {
                int n;
                try { n = await o.ReceiveAsync(b, SocketFlags.None); }
                catch { return; }
                f.Last = DateTime.UtcNow;
                f.Answered = true;
                // msquic tests how big its packets can be against the path it sees, which is loopback, where anything
                // fits. It then sends full-size packets that the internet (a carrier's smaller MTU) drops: the
                // connection and vitals still work, but screen frames never arrive (a black remote screen). Dropping
                // anything over QUIC's safe size here makes its size probes fail, so it stays at a size that gets through.
                if (n > MaxPayload) continue;
                try { await from.SendToAsync(b.AsMemory(0, n), SocketFlags.None, phone); } catch { }
            }
        });
        return f;
    }

    async Task Sweep()
    {
        while (true)
        {
            await Task.Delay(TimeSpan.FromSeconds(5));
            foreach (var (k, f) in flows)
                // a real phone's flow lives 3 idle minutes; one the door never answered goes after 15 seconds
                if (DateTime.UtcNow - f.Last > (f.Answered ? TimeSpan.FromMinutes(3) : TimeSpan.FromSeconds(15)) && flows.TryRemove(k, out _))
                {
                    phones.TryRemove(f.LocalPort, out _);
                    try { f.Out.Dispose(); } catch { }
                }
        }
    }

    /// "What does the internet see the gate as?" (IPv4: our router's address and the port it gave the gate.)
    public async Task<(string host, int port)?> Stun4()
    {
        if (v4 == null) return null;
        foreach (var (h, p) in Stun.Servers)
        {
            try
            {
                var addr = (await Dns.GetHostAddressesAsync(h)).FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork);
                if (addr == null) continue;
                var req = new byte[20];
                req[1] = 1; req[4] = 0x21; req[5] = 0x12; req[6] = 0xA4; req[7] = 0x42;
                RandomNumberGenerator.Fill(req.AsSpan(8, 12));
                var w = new TaskCompletionSource<(string, int)?>(TaskCreationOptions.RunContinuationsAsynchronously);
                var id = Convert.ToHexString(req, 8, 12);
                stunWaits[id] = w;
                await v4.SendToAsync(req, SocketFlags.None, new IPEndPoint(addr, p));
                var got = await Task.WhenAny(w.Task, Task.Delay(1500));
                stunWaits.TryRemove(id, out _);
                if (got == w.Task && w.Task.Result is var (host, port)) return (host, port);
            }
            catch { }
        }
        return null;
    }

    /// A few packets toward the phone from the gate, for about 3 seconds, so our router lets the phone's QUIC in.
    public void Punch(string host, int port)
    {
        _ = Task.Run(async () =>
        {
            try
            {
                if (!IPAddress.TryParse(host, out var ip)) ip = (await Dns.GetHostAddressesAsync(host)).FirstOrDefault();
                if (ip == null) return;
                var to = new IPEndPoint(ip, port);
                var socks = ip.AddressFamily == AddressFamily.InterNetworkV6 ? v6.Select(x => x.s).ToList() : (v4 != null ? new List<Socket> { v4 } : new());
                if (socks.Count == 0)
                {
                    RemoteServer.Shared.Record("Internet", ip.AddressFamily == AddressFamily.InterNetworkV6 ? "No IPv6 front gate to answer the phone from" : "No front gate to answer the phone from");
                    return;
                }
                var msg = Encoding.ASCII.GetBytes("triage-knock");
                for (var i = 0; i < 12; i++)
                {
                    foreach (var s in socks) { try { await s.SendToAsync(msg, SocketFlags.None, to); } catch { } }
                    await Task.Delay(250);
                }
            }
            catch { }
        });
    }
}
