using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;

namespace Triage.Remote;

/// Makes this PC show up on the iPhone like a Mac does: Bonjour `_triage._tcp` on the local network.
/// Windows 10 (1809+) and 11 speak mDNS themselves (DnsServiceRegister); if that's unavailable we answer mDNS ourselves.
public sealed class Bonjour
{
    public static readonly Bonjour Shared = new();
    string? name, type;
    int port;
    Dictionary<string, string> txt = new();
    IntPtr nativeRequest = IntPtr.Zero, nativeInstance = IntPtr.Zero;
    Responder? responder;
    // One callback for the life of the app: Windows may call it after a register or deregister has "finished" on our
    // side, so it must never be collected.
    static readonly RegisterComplete Done = (status, ctx, inst) => { };
    static readonly IntPtr DonePtr = Marshal.GetFunctionPointerForDelegate(Done);
    string? advertisedIp;

    public static List<IPAddress> LanAddresses()
    {
        var r = new List<IPAddress>();
        try
        {
            foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus != OperationalStatus.Up || ni.NetworkInterfaceType is NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel) continue;
                var desc = (ni.Description + ni.Name).ToLowerInvariant();
                if (desc.Contains("virtual") || desc.Contains("hyper-v") || desc.Contains("vmware") || desc.Contains("vethernet") || desc.Contains("wsl")) continue;
                foreach (var a in ni.GetIPProperties().UnicastAddresses)
                    if (a.Address.AddressFamily == AddressFamily.InterNetwork && !IPAddress.IsLoopback(a.Address) && !a.Address.ToString().StartsWith("169.254."))
                        r.Add(a.Address);
            }
        }
        catch { }
        return r;
    }

    public void Advertise(string name, string type, int port, Dictionary<string, string> txt)
    {
        Stop();
        this.name = name.Replace(".", " "); this.type = type; this.port = port; this.txt = txt;
        if (!Platform.Win) return;
        if (!RegisterNative())
        {
            responder = new Responder(this.name, type, port, txt);
            responder.Start();
        }
    }

    public void Stop()
    {
        if (nativeRequest != IntPtr.Zero)
        {
            // Deregistering finishes later, on Windows' own thread, and still reads the request and its instance.
            // Freeing them here corrupted the heap and closed Triage (0xc0000374), so they are left to Windows: a few
            // hundred bytes each time the network changes.
            try { DnsServiceDeRegister(nativeRequest, IntPtr.Zero); } catch { }
            nativeRequest = IntPtr.Zero;
            nativeInstance = IntPtr.Zero;
        }
        else if (nativeInstance != IntPtr.Zero) { try { DnsServiceFreeInstance(nativeInstance); } catch { } nativeInstance = IntPtr.Zero; }
        responder?.Stop();
        responder = null;
    }

    /// Network changed (new Wi-Fi, new address): say it again.
    public void Refresh()
    {
        // same address as already advertised: nothing to say again
        if (nativeRequest != IntPtr.Zero && LanAddresses().FirstOrDefault()?.ToString() == advertisedIp) return;
        if (name != null && type != null) Advertise(name, type, port, txt);
    }

    // MARK: Windows' own mDNS (dnsapi.dll)

    bool RegisterNative()
    {
        try
        {
            var host = Platform.ComputerName.Replace(" ", "-") + ".local";
            var ip = LanAddresses().FirstOrDefault();
            advertisedIp = ip?.ToString();
            var keys = txt.Keys.ToArray();
            var vals = txt.Values.ToArray();
            IntPtr ip4 = IntPtr.Zero;
            if (ip != null)
            {
                ip4 = Marshal.AllocHGlobal(4);
                Marshal.WriteInt32(ip4, BitConverter.ToInt32(ip.GetAddressBytes(), 0));
            }
            nativeInstance = DnsServiceConstructInstance($"{name}.{type}.local", host, ip4, IntPtr.Zero, (ushort)port, 0, 0, (uint)keys.Length, keys, vals);
            if (ip4 != IntPtr.Zero) Marshal.FreeHGlobal(ip4);
            if (nativeInstance == IntPtr.Zero) return false;
            var req = new DNS_SERVICE_REGISTER_REQUEST
            {
                Version = 1, InterfaceIndex = 0, pServiceInstance = nativeInstance,
                pRegisterCompletionCallback = DonePtr, pQueryContext = IntPtr.Zero,
                hCredentials = IntPtr.Zero, unicastEnabled = false,
            };
            nativeRequest = Marshal.AllocHGlobal(Marshal.SizeOf<DNS_SERVICE_REGISTER_REQUEST>());
            Marshal.StructureToPtr(req, nativeRequest, false);
            var st = DnsServiceRegister(nativeRequest, IntPtr.Zero);
            if (st != 9506 && st != 0)            // DNS_REQUEST_PENDING
            {
                Marshal.FreeHGlobal(nativeRequest); nativeRequest = IntPtr.Zero;
                DnsServiceFreeInstance(nativeInstance); nativeInstance = IntPtr.Zero;
                return false;
            }
            return true;
        }
        catch { return false; }
    }

    [UnmanagedFunctionPointer(CallingConvention.Winapi)]
    delegate void RegisterComplete(uint status, IntPtr context, IntPtr instance);

    [StructLayout(LayoutKind.Sequential)]
    struct DNS_SERVICE_REGISTER_REQUEST
    {
        public uint Version, InterfaceIndex;
        public IntPtr pServiceInstance, pRegisterCompletionCallback, pQueryContext, hCredentials;
        [MarshalAs(UnmanagedType.Bool)] public bool unicastEnabled;
    }

    [DllImport("dnsapi.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr DnsServiceConstructInstance(string service, string host, IntPtr ip4, IntPtr ip6, ushort port, ushort priority, ushort weight,
                                                     uint count, string[] keys, string[] values);
    [DllImport("dnsapi.dll")] static extern void DnsServiceFreeInstance(IntPtr inst);
    [DllImport("dnsapi.dll")] static extern uint DnsServiceRegister(IntPtr request, IntPtr cancel);
    [DllImport("dnsapi.dll")] static extern uint DnsServiceDeRegister(IntPtr request, IntPtr cancel);

    // MARK: Our own little mDNS responder (fallback)

    sealed class Responder
    {
        readonly string instance, service, host;
        readonly int port;
        readonly Dictionary<string, string> txt;
        UdpClient? udp;
        volatile bool running;
        static readonly IPEndPoint Group = new(IPAddress.Parse("224.0.0.251"), 5353);

        public Responder(string name, string type, int port, Dictionary<string, string> txt)
        {
            service = type + ".local";
            instance = name + "." + service;
            host = Platform.ComputerName.Replace(" ", "-") + ".local";
            this.port = port; this.txt = txt;
        }

        public void Start()
        {
            try
            {
                udp = new UdpClient { ExclusiveAddressUse = false };
                udp.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
                udp.Client.Bind(new IPEndPoint(IPAddress.Any, 5353));
                foreach (var a in LanAddresses()) try { udp.JoinMulticastGroup(Group.Address, a); } catch { }
                udp.MulticastLoopback = false;
                running = true;
                new Thread(Loop) { IsBackground = true, Name = "Triage mDNS" }.Start();
                Announce(120);
                Task.Delay(1000).ContinueWith(_ => Announce(120));
            }
            catch { }
        }

        public void Stop()
        {
            if (!running) return;
            Announce(0);
            running = false;
            try { udp?.Close(); } catch { }
        }

        void Announce(uint ttl)
        {
            try { var p = Answer(0, ttl, true); udp?.Send(p, p.Length, Group); } catch { }
        }

        void Loop()
        {
            while (running)
            {
                try
                {
                    IPEndPoint? from = null;
                    var d = udp!.Receive(ref from);
                    if (d.Length < 12 || (d[2] & 0x80) != 0) continue;     // responses: ignore
                    var qd = (d[4] << 8) | d[5];
                    var i = 12;
                    var asked = false;
                    for (var q = 0; q < qd && i < d.Length; q++)
                    {
                        var n = ReadName(d, ref i);
                        if (i + 4 > d.Length) break;
                        i += 4;
                        if (n.Equals(service, StringComparison.OrdinalIgnoreCase) || n.Equals(instance, StringComparison.OrdinalIgnoreCase)
                            || n.Equals(host, StringComparison.OrdinalIgnoreCase) || n.Equals("_services._dns-sd._udp.local", StringComparison.OrdinalIgnoreCase))
                            asked = true;
                    }
                    if (!asked) continue;
                    var p = Answer(0, 120, false);
                    udp.Send(p, p.Length, Group);
                    if (from != null && from.Port != 5353) udp.Send(p, p.Length, from);      // legacy unicast question
                }
                catch { if (!running) return; }
            }
        }

        byte[] Answer(ushort id, uint ttl, bool all)
        {
            var ms = new MemoryStream();
            var addrs = LanAddresses();
            void U16(int v) { ms.WriteByte((byte)(v >> 8)); ms.WriteByte((byte)v); }
            void U32(uint v) { ms.WriteByte((byte)(v >> 24)); ms.WriteByte((byte)(v >> 16)); ms.WriteByte((byte)(v >> 8)); ms.WriteByte((byte)v); }
            void Name(string n) { foreach (var l in n.Split('.')) { var b = Encoding.UTF8.GetBytes(l); ms.WriteByte((byte)b.Length); ms.Write(b); } ms.WriteByte(0); }
            void Rec(string n, int type, bool flush, uint t, Action rdata)
            {
                Name(n); U16(type); U16(flush ? 0x8001 : 0x0001); U32(t);
                var lenAt = ms.Position; U16(0);
                var start = ms.Position; rdata();
                var end = ms.Position; ms.Position = lenAt; U16((int)(end - start)); ms.Position = end;
            }
            U16(id); U16(0x8400); U16(0); U16(4 + addrs.Count + 1); U16(0); U16(0);
            Rec(service, 12, false, ttl, () => Name(instance));
            Rec(instance, 33, true, ttl, () => { U16(0); U16(0); U16(port); Name(host); });
            Rec(instance, 16, true, ttl, () =>
            {
                foreach (var (k, v) in txt) { var b = Encoding.UTF8.GetBytes($"{k}={v}"); ms.WriteByte((byte)b.Length); ms.Write(b); }
                if (txt.Count == 0) ms.WriteByte(0);
            });
            Rec("_services._dns-sd._udp.local", 12, false, ttl, () => Name(service));
            foreach (var a in addrs) Rec(host, 1, true, ttl, () => ms.Write(a.GetAddressBytes()));
            Rec(host, 47, true, ttl, () => { Name(host); ms.WriteByte(0); ms.WriteByte(1); ms.WriteByte(0x40); });   // NSEC: only an A record
            return ms.ToArray();
        }

        static string ReadName(byte[] d, ref int i)
        {
            var parts = new List<string>();
            var jumped = false; var end = i; var guard = 0;
            while (i < d.Length && guard++ < 64)
            {
                var len = d[i];
                if (len == 0) { i++; break; }
                if ((len & 0xC0) == 0xC0)
                {
                    if (i + 1 >= d.Length) break;
                    var ptr = ((len & 0x3F) << 8) | d[i + 1];
                    if (!jumped) end = i + 2;
                    jumped = true; i = ptr; continue;
                }
                i++;
                if (i + len > d.Length) break;
                parts.Add(Encoding.UTF8.GetString(d, i, len));
                i += len;
            }
            if (jumped) i = end;
            return string.Join('.', parts);
        }
    }
}
