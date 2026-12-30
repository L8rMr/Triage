using System.Net;
using System.Net.NetworkInformation;
using System.Net.Quic;
using System.Net.Security;
using System.Net.Sockets;
using System.Runtime.Versioning;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using Triage.Remote;

namespace Triage.Cloud;

public static class Ports
{
    public const int Quic = 52385;
}

/// Asking the home router to forward a port (UPnP IGD, then NAT-PMP), so a phone on cellular gets straight in.
public sealed class PortMap
{
    public static readonly PortMap Udp = new(false), Tcp = new(true);
    public readonly bool IsTCP;
    public (string host, int port)? Mapped { get; private set; }
    public event Action<(string host, int port)>? Changed;
    Timer? renew;
    int port;

    PortMap(bool tcp) { IsTCP = tcp; }

    public void Start(int port)
    {
        if (!NetOptions.Router) return;      // Settings › Advanced › Ask the router to open ports
        if (renew != null && this.port == port) return;
        renew?.Dispose();
        this.port = port;
        renew = new Timer(async _ => await Map(), null, 0, (int)TimeSpan.FromMinutes(50).TotalMilliseconds);
    }

    /// Close the door: tell the router to drop the forwarding.
    public void Stop()
    {
        renew?.Dispose(); renew = null;
        if (Mapped == null) return;
        var p = port; var tcp = IsTCP; var ext = Mapped?.port ?? port;
        Mapped = null;
        _ = Task.Run(async () => { try { await Upnp.Unmap(ext, tcp ? "TCP" : "UDP"); await NatPmp.Unmap(p, tcp); } catch { } });
        RemoteServer.Shared.Record("Internet", $"Router {(tcp ? "TCP" : "UDP")} forwarding closed");
    }

    /// The network changed: the old router's forwarding is unreachable now, so drop it without asking that router.
    /// Start() maps again on whatever network this is.
    public void Forget()
    {
        renew?.Dispose(); renew = null;
        Mapped = null;
        renewCount = 0;
    }

    async Task Map()
    {
        var proto = IsTCP ? "TCP" : "UDP";
        try
        {
            var r = await Upnp.Map(port, proto) ?? await NatPmp.Map(port, IsTCP);
            if (r is (string h, int p))
            {
                var changed = Mapped is not var (oh, op) || oh != h || op != p;
                Mapped = (h, p);
                if (changed)
                {
                    RemoteServer.Shared.Record("Internet", $"Router forwards {h}:{p} → this PC's {proto} {port}");
                    Changed?.Invoke((h, p));
                }
            }
            else
            {
                if (Mapped != null || renewCount == 0) RemoteServer.Shared.Record("Internet", $"Router {proto} forwarding unavailable (UPnP and NAT-PMP didn't answer)");
                Mapped = null;
            }
        }
        catch { }
        renewCount++;
    }

    int renewCount;
}

static class Hearing
{
    /// The next packet, or an exception when none comes in time. It takes the wait back too: one left behind fails later, when nobody's there to catch it.
    public static async Task<UdpReceiveResult> Hear(this UdpClient udp, TimeSpan wait) { using var end = new CancellationTokenSource(wait); return await udp.ReceiveAsync(end.Token); }
}

static class Upnp
{
    static string? control, serviceType;
    static readonly HttpClient http = new() { Timeout = TimeSpan.FromSeconds(4) };

    static IPAddress? LocalFor(IPAddress gateway)
    {
        try
        {
            using var s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
            s.Connect(gateway, 1900);
            return (s.LocalEndPoint as IPEndPoint)?.Address;
        }
        catch { return null; }
    }

    static async Task<bool> Discover()
    {
        if (control != null) return true;
        using var udp = new UdpClient(AddressFamily.InterNetwork);
        udp.Client.ReceiveTimeout = 2500;
        foreach (var st in new[] { "urn:schemas-upnp-org:service:WANIPConnection:2", "urn:schemas-upnp-org:service:WANIPConnection:1", "urn:schemas-upnp-org:service:WANPPPConnection:1", "urn:schemas-upnp-org:device:InternetGatewayDevice:1" })
        {
            var msg = Encoding.ASCII.GetBytes($"M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\nST: {st}\r\n\r\n");
            await udp.SendAsync(msg, msg.Length, new IPEndPoint(IPAddress.Parse("239.255.255.250"), 1900));
        }
        var deadline = DateTime.UtcNow.AddSeconds(3);
        while (DateTime.UtcNow < deadline)
        {
            UdpReceiveResult r;
            try { r = await udp.Hear(TimeSpan.FromSeconds(1)); } catch { continue; }
            var text = Encoding.ASCII.GetString(r.Buffer);
            var loc = Regex.Match(text, @"(?im)^location:\s*(\S+)").Groups[1].Value;
            if (loc.Length == 0) continue;
            try
            {
                var xml = await http.GetStringAsync(loc);
                foreach (var t in new[] { "urn:schemas-upnp-org:service:WANIPConnection:2", "urn:schemas-upnp-org:service:WANIPConnection:1", "urn:schemas-upnp-org:service:WANPPPConnection:1" })
                {
                    var i = xml.IndexOf(t, StringComparison.Ordinal);
                    if (i < 0) continue;
                    var tail = xml[i..];
                    var c = Regex.Match(tail, @"<controlURL>\s*([^<]+)\s*</controlURL>").Groups[1].Value;
                    if (c.Length == 0) continue;
                    control = new Uri(new Uri(loc), c).ToString();
                    serviceType = t;
                    return true;
                }
            }
            catch { }
        }
        return false;
    }

    static async Task<string?> Soap(string action, string body)
    {
        var env = "<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\">" +
                  $"<s:Body><u:{action} xmlns:u=\"{serviceType}\">{body}</u:{action}></s:Body></s:Envelope>";
        var req = new HttpRequestMessage(HttpMethod.Post, control) { Content = new StringContent(env, Encoding.UTF8, "text/xml") };
        req.Headers.Add("SOAPAction", $"\"{serviceType}#{action}\"");
        var res = await http.SendAsync(req);
        var text = await res.Content.ReadAsStringAsync();
        return res.IsSuccessStatusCode ? text : null;
    }

    /// Every port the router sends in from the internet, and what it's called there. Null: no router answered.
    public static async Task<(string address, List<Triage.Exposure.Hole> holes)?> List()
    {
        // whatever answered before may be a router on another network
        if (control != null && await Soap("GetExternalIPAddress", "") == null) control = null;
        if (!await Discover() || !Triage.Wires.Nets.Near(new Uri(control!).Host)) return null;
        var o = new List<Triage.Exposure.Hole>(); static string V(string x, string tag) => WebUtility.HtmlDecode(Regex.Match(x, $@"<{tag}>([^<]*)<").Groups[1].Value.Trim());
        for (var i = 0; i < 200; i++)
        {
            var x = await Soap("GetGenericPortMappingEntry", $"<NewPortMappingIndex>{i}</NewPortMappingIndex>"); if (x == null) break;
            if (int.TryParse(V(x, "NewExternalPort"), out var ext) && int.TryParse(V(x, "NewInternalPort"), out var to)) o.Add(new(ext, to, V(x, "NewInternalClient"), V(x, "NewProtocol").Equals("UDP", StringComparison.OrdinalIgnoreCase), V(x, "NewPortMappingDescription"), V(x, "NewEnabled") != "0"));
        }
        var a = await Soap("GetExternalIPAddress", ""); return (a == null ? "" : V(a, "NewExternalIPAddress"), o.Distinct().ToList());
    }

    public static async Task Unmap(int port, string proto)
    {
        if (!await Discover()) return;
        await Soap("DeletePortMapping", $"<NewRemoteHost></NewRemoteHost><NewExternalPort>{port}</NewExternalPort><NewProtocol>{proto}</NewProtocol>");
    }

    public static async Task<(string, int)?> Map(int port, string proto)
    {
        if (!await Discover()) return null;
        var gw = new Uri(control!).Host;
        var local = LocalFor(IPAddress.Parse(gw))?.ToString();
        if (local == null) return null;
        string Add(int ext, int lease) => $"<NewRemoteHost></NewRemoteHost><NewExternalPort>{ext}</NewExternalPort><NewProtocol>{proto}</NewProtocol>" +
                                 $"<NewInternalPort>{port}</NewInternalPort><NewInternalClient>{local}</NewInternalClient><NewEnabled>1</NewEnabled>" +
                                 $"<NewPortMappingDescription>Triage</NewPortMappingDescription><NewLeaseDuration>{lease}</NewLeaseDuration>";
        // Another computer at home (a Mac running Triage) may already own the usual outside port: then take the
        // next free one. The phone learns whichever port it is from this PC's card.
        int? got = null;
        // TCP tries outside port 443 first: it's the HTTPS port, the one work VPNs and phone-network filters always let
        // through (they cut connections to unusual ports). The door speaks TLS there, so it even looks like HTTPS.
        var tries = (proto == "TCP" ? new[] { 443 } : Array.Empty<int>()).Concat(new[] { port, port + 10, port + 20, port + 30, port + 40, port + 50 });
        foreach (var ext in tries)
        {
            // never take over a door the router already gives anything else (another computer, or this PC's own web server)
            var have = await Soap("GetSpecificPortMappingEntry", $"<NewRemoteHost></NewRemoteHost><NewExternalPort>{ext}</NewExternalPort><NewProtocol>{proto}</NewProtocol>");
            var owner = have == null ? null : Regex.Match(have, @"<NewInternalClient>\s*([^<]+)\s*<").Groups[1].Value;
            var ownerPort = have == null ? null : Regex.Match(have, @"<NewInternalPort>\s*(\d+)\s*<").Groups[1].Value;
            if (!string.IsNullOrEmpty(owner) && (owner != local || (ownerPort?.Length > 0 && ownerPort != port.ToString()))) continue;
            if (await Soap("AddPortMapping", Add(ext, 7200)) != null || await Soap("AddPortMapping", Add(ext, 0)) != null) { got = ext; break; }
        }
        if (got is not int extPort) return null;
        var ipx = await Soap("GetExternalIPAddress", "");
        var ip = ipx == null ? null : Regex.Match(ipx, @"<NewExternalIPAddress>\s*([^<]+)\s*<").Groups[1].Value;
        if (string.IsNullOrEmpty(ip) || ip.StartsWith("10.") || ip.StartsWith("192.168.") || ip.StartsWith("100.")) return null;   // double NAT: not reachable
        return (ip, extPort);
    }
}

static class NatPmp
{
    static IPAddress? Gateway()
    {
        try
        {
            return NetworkInterface.GetAllNetworkInterfaces()
                .Where(n => n.OperationalStatus == OperationalStatus.Up)
                .SelectMany(n => n.GetIPProperties().GatewayAddresses)
                .Select(g => g.Address).FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork && !a.Equals(IPAddress.Any));
        }
        catch { return null; }
    }

    public static async Task Unmap(int port, bool tcp)
    {
        var gw = Gateway();
        if (gw == null) return;
        using var udp = new UdpClient();
        udp.Connect(gw, 5351);
        var req = new byte[12];
        req[1] = (byte)(tcp ? 2 : 1);
        req[4] = (byte)(port >> 8); req[5] = (byte)port;                                  // lifetime 0 = delete
        try { await udp.SendAsync(req, 12); await udp.Hear(TimeSpan.FromSeconds(1)); } catch { }
    }

    public static async Task<(string, int)?> Map(int port, bool tcp)
    {
        var gw = Gateway();
        if (gw == null) return null;
        using var udp = new UdpClient();
        udp.Connect(gw, 5351);
        try
        {
            await udp.SendAsync(new byte[] { 0, 0 }, 2);                                    // external address
            var a = await udp.Hear(TimeSpan.FromSeconds(2));
            if (a.Buffer.Length < 12 || a.Buffer[3] != 0) return null;
            var ip = new IPAddress(a.Buffer[8..12]).ToString();
            var req = new byte[12];
            req[1] = (byte)(tcp ? 2 : 1);
            req[4] = (byte)(port >> 8); req[5] = (byte)port; req[6] = (byte)(port >> 8); req[7] = (byte)port;
            req[8] = 0; req[9] = 0; req[10] = 0x1C; req[11] = 0x20;                         // 7200 s
            await udp.SendAsync(req, 12);
            var m = await udp.Hear(TimeSpan.FromSeconds(2));
            if (m.Buffer.Length < 16 || m.Buffer[3] != 0) return null;
            var ext = (m.Buffer[10] << 8) | m.Buffer[11];
            return (ip, ext);
        }
        catch { return null; }
    }
}

/// Settings › Advanced › Remote access network: each way in can be turned off (for troubleshooting). Read at start.
public static class NetOptions
{
    public static bool Introducer => Store.Bool("net.introducer", true);
    public static bool Gate => Store.Bool("net.gate", true);
    public static bool IPv6 => Store.Bool("net.ipv6", true);
    public static bool Router => Store.Bool("net.router", true);
}

/// "What does the internet see me as?"
public static class Stun
{
    public static readonly (string, int)[] Servers = { ("stun.l.google.com", 19302), ("stun.cloudflare.com", 3478), ("stun1.l.google.com", 19302) };

    public static async Task<(string host, int port)?> Query(int localPort)
    {
        // The QUIC door's port belongs to Windows' QUIC listener: ask about its front gate, which is where phones come in
        if (localPort == Ports.Quic && Gate.Shared.Up) return await Gate.Shared.Stun4();
        foreach (var (h, p) in Servers)
        {
            try
            {
                var addr = (await Dns.GetHostAddressesAsync(h)).FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork);
                if (addr == null) continue;
                using var udp = new UdpClient();
                udp.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
                try { udp.Client.Bind(new IPEndPoint(IPAddress.Any, localPort)); } catch { udp.Client.Bind(new IPEndPoint(IPAddress.Any, 0)); }
                var req = new byte[20];
                req[1] = 1; req[4] = 0x21; req[5] = 0x12; req[6] = 0xA4; req[7] = 0x42;
                RandomNumberGenerator.Fill(req.AsSpan(8, 12));
                await udp.SendAsync(req, 20, new IPEndPoint(addr, p));
                var r = await udp.Hear(TimeSpan.FromSeconds(1.5));
                if (Parse(r.Buffer) is var (host, port)) return (host, port);
            }
            catch { }
        }
        return null;
    }

    public static (string, int)? Parse(byte[] b)
    {
        if (b.Length < 20) return null;
        var i = 20;
        while (i + 4 <= b.Length)
        {
            int t = (b[i] << 8) | b[i + 1], l = (b[i + 2] << 8) | b[i + 3], v = i + 4;
            if ((t == 0x0020 || t == 0x0001) && l >= 8 && v + 8 <= b.Length && b[v + 1] == 0x01)
            {
                var port = (b[v + 2] << 8) | b[v + 3];
                var ip = new[] { b[v + 4], b[v + 5], b[v + 6], b[v + 7] };
                if (t == 0x0020) { port ^= 0x2112; ip = new[] { (byte)(ip[0] ^ 0x21), (byte)(ip[1] ^ 0x12), (byte)(ip[2] ^ 0xA4), (byte)(ip[3] ^ 0x42) }; }
                return (string.Join('.', ip), port);
            }
            i = v + ((l + 3) & ~3);
        }
        return null;
    }
}

/// A few small UDP packets toward the phone's public address: our router then lets its QUIC handshake in. They leave
/// from the QUIC door's front gate (Windows' QUIC listener won't share its own port; see Gate).
public static class Punch
{
    public static void Knock(int localPort, string host, int port) => Gate.Shared.Punch(host, port);
}

/// The internet-facing door: QUIC on UDP 52385, length-prefixed messages on one stream (same as the Mac).
public sealed class QuicDoor
{
    public static readonly QuicDoor Shared = new();
    object? listener;
    public bool Open => listener != null;
    public string? Why { get; private set; }

    public void Start()
    {
        if (listener != null || !Platform.Win) return;
        if (OperatingSystem.IsWindows()) _ = Run();
    }

    /// "Reach from anywhere" or iPhone access went off: close the internet door.
    public void Stop()
    {
        var l = listener;
        listener = null;
        if (l != null && OperatingSystem.IsWindows()) Dispose(l);
    }

    [SupportedOSPlatform("windows")]
    static void Dispose(object l) { if (l is QuicListener q) _ = q.DisposeAsync(); }

    [SupportedOSPlatform("windows")]
    async Task Run()
    {
        object? mine = null;
        try
        {
            if (!QuicListener.IsSupported)
            {
                var dll = Path.Combine(AppContext.BaseDirectory, "msquic.dll");
                Why = $"not supported (Windows {Environment.OSVersion.Version}, msquic.dll {(File.Exists(dll) ? "present" : "missing")})";
                RemoteServer.Shared.Record("Internet", $"QUIC isn't available: {Why}; the TCP door is used instead");
                return;
            }
            var cert = Certificate();
            var alpn = new List<SslApplicationProtocol> { new("triage") };
            var l = await QuicListener.ListenAsync(new QuicListenerOptions
            {
                ListenEndPoint = new IPEndPoint(IPAddress.IPv6Any, Ports.Quic),
                ApplicationProtocols = alpn,
                ConnectionOptionsCallback = (_, _, _) => ValueTask.FromResult(new QuicServerConnectionOptions
                {
                    DefaultStreamErrorCode = 0, DefaultCloseErrorCode = 0, IdleTimeout = TimeSpan.FromSeconds(180),   // a phone frozen in the background for a quick app switch keeps its connection
                    ServerAuthenticationOptions = new SslServerAuthenticationOptions { ApplicationProtocols = alpn, ServerCertificate = cert },
                }),
            });
            listener = mine = l;
            RemoteServer.Shared.Record("Internet", $"QUIC door listening on UDP {Ports.Quic}");
            Gate.Shared.Start();
            while (true)
            {
                // One phone's (or a stranger's) handshake failing or timing out is reported here, but the door stays
                // usable: note it and keep listening. Only the listener itself going away ends the loop.
                QuicConnection c;
                try { c = await l.AcceptConnectionAsync(); }
                catch (ObjectDisposedException) { throw; }
                catch (Exception e) when (e is QuicException or System.Security.Authentication.AuthenticationException or OperationCanceledException or TimeoutException)
                {
                    RemoteServer.Shared.Record("Internet", "A QUIC knock didn't finish (" + e.Message + "); the door stays open");
                    continue;
                }
                _ = Task.Run(async () =>
                {
                    try
                    {
                        RemoteServer.Shared.Record("Internet", $"QUIC connection from {c.RemoteEndPoint}");
                        var stream = await c.AcceptInboundStreamAsync().AsTask().WaitAsync(TimeSpan.FromSeconds(15));
                        var link = new FramedLink(stream, c.RemoteEndPoint, () => _ = c.DisposeAsync());
                        RemoteServer.Shared.AcceptFramed(link);
                    }
                    catch (Exception e)
                    {
                        RemoteServer.Shared.Record("Internet", $"QUIC from {c.RemoteEndPoint} failed: {e.Message}");
                        try { await c.DisposeAsync(); } catch { }
                    }
                });
            }
        }
        catch (Exception e)
        {
            if (mine != null && !ReferenceEquals(listener, mine)) return;     // closed on purpose (and maybe reopened since)
            listener = null;
            Why = e.Message;
            if (!RemoteServer.Shared.Exposed) return;
            RemoteServer.Shared.Record("Internet", "QUIC door closed: " + e.Message + "; reopening it in 5 s");
            await Task.Delay(5000);
            if (RemoteServer.Shared.Exposed) Start();  // never stay closed: the phone's fast way in from anywhere depends on it
        }
    }

    /// A self-signed certificate made once (the phone checks who we are with the pairing keys, not with this).
    static X509Certificate2? cert;
    public static X509Certificate2 Certificate() => cert ??= MakeCertificate();

    static X509Certificate2 MakeCertificate()
    {
        // ECDSA P-256, not RSA: TLS 1.3 signs an RSA handshake with RSA-PSS, which Android's QUIC library (kwik) can't
        // verify on many phones ("Missing RSASSA-PSS support"), so Android never connected over the internet. ECDSA works
        // everywhere. Nothing pins the old certificate (phones prove who the PC is with the pairing secret).
        var path = Store.PathOf("remote-quic-ec.pfx");
        if (File.Exists(path))
        {
            try { return new X509Certificate2(File.ReadAllBytes(path), "triage", X509KeyStorageFlags.Exportable); } catch { }
        }
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var req = new CertificateRequest("CN=Triage", key, HashAlgorithmName.SHA256);
        req.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension(new OidCollection { new("1.3.6.1.5.5.7.3.1") }, false));
        using var made = req.CreateSelfSigned(DateTimeOffset.UtcNow.AddDays(-1), DateTimeOffset.UtcNow.AddYears(10));
        var pfx = made.Export(X509ContentType.Pfx, "triage");
        File.WriteAllBytes(path, pfx);
        // Schannel can't use an ephemeral key: load it back from the PFX
        return new X509Certificate2(pfx, "triage", X509KeyStorageFlags.Exportable);
    }
}

/// Everything a paired phone needs to find this PC again from anywhere, handed over on every connection
/// (no iCloud, no server of ours): home addresses, the router's forwarded doors, and public IPv6 addresses.
public static class Reach
{
    public static D Card()
    {
        var d = new D
        {
            ["id"] = RemoteServer.MacID, ["name"] = RemoteServer.ComputerName, ["os"] = "windows",
            ["port"] = RemoteServer.Shared.Port > 0 ? RemoteServer.Shared.Port : RemoteServer.PreferredPort,
            ["lan"] = Bonjour.LanAddresses().Select(a => a.ToString()).ToList(),
            ["v6"] = NetOptions.IPv6 ? PublicV6() : new List<string>(),   // Settings › Advanced › Use IPv6
        };
        // what this PC knows about its own doors, so the phone can explain a failure away from home
        d["doors"] = $"QUIC {(QuicDoor.Shared.Open ? "listening" : "off" + (QuicDoor.Shared.Why is string w ? $" ({w})" : ""))} · " +
                     $"router UDP {(PortMap.Udp.Mapped is var (a, b) ? $"{b}" : "none")} · router TCP {(PortMap.Tcp.Mapped is var (c, e) ? $"{e}" : "none")}";
        if (PortMap.Tcp.Mapped is var (th, tp)) { d["publicHost"] = th; d["tcp"] = tp; d["tls"] = true; }
        if (QuicDoor.Shared.Open && PortMap.Udp.Mapped is var (uh, up)) { d["publicHost"] = uh; d["publicPort"] = up; }   // QUIC only when it's really listening
        d["rv"] = Introducer.Token;          // lets this phone ask Triage's introducer to knock for it
        d["wol"] = Wake.Mine();              // lets the phone wake this PC when it's asleep (from the same network)
        return d;
    }

    /// Global IPv6 addresses (not temporary privacy ones, which change daily; not link-local or ULA).
    public static List<string> PublicV6()
    {
        var l = new List<string>();
        try
        {
            foreach (var n in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (n.OperationalStatus != OperationalStatus.Up || n.NetworkInterfaceType is NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel) continue;
                foreach (var u in n.GetIPProperties().UnicastAddresses)
                {
                    var a = u.Address;
                    if (a.AddressFamily != AddressFamily.InterNetworkV6 || a.IsIPv6LinkLocal || a.IsIPv6SiteLocal || a.IsIPv6Teredo) continue;
                    var b = a.GetAddressBytes();
                    if ((b[0] & 0xE0) != 0x20) continue;                                    // global unicast is 2000::/3
                    if (OperatingSystem.IsWindows() && u.SuffixOrigin == SuffixOrigin.Random) continue;
                    l.Add(a.ToString());
                }
            }
        }
        catch { }
        return l.Distinct().Take(3).ToList();
    }
}
