using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace Triage.Cloud;

/// Wake-on-LAN: this PC's own network card address for phones to keep (so they can wake it when it sleeps), and
/// sending the "magic packet" for a phone that asks this PC to wake another computer on the same network.
public static class Wake
{
    /// The wired or Wi-Fi card that carries the home network (has a gateway): its hardware address and the network's
    /// broadcast address. Windows wakes on the wired card more reliably; the phone shows that in its hint.
    public static List<Dictionary<string, object?>> Mine()
    {
        var l = new List<Dictionary<string, object?>>();
        try
        {
            foreach (var n in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (n.OperationalStatus != OperationalStatus.Up) continue;
                if (n.NetworkInterfaceType is not (NetworkInterfaceType.Ethernet or NetworkInterfaceType.Wireless80211 or NetworkInterfaceType.GigabitEthernet)) continue;
                var p = n.GetIPProperties();
                if (!p.GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork && !g.Address.Equals(IPAddress.Any))) continue;
                var mac = n.GetPhysicalAddress().GetAddressBytes();
                if (mac.Length != 6) continue;
                var u = p.UnicastAddresses.FirstOrDefault(a => a.Address.AddressFamily == AddressFamily.InterNetwork);
                if (u == null) continue;
                var ip = u.Address.GetAddressBytes(); var mask = u.IPv4Mask.GetAddressBytes();
                var b = new byte[4]; for (var i = 0; i < 4; i++) b[i] = (byte)(ip[i] | ~mask[i]);
                l.Add(new() { ["mac"] = string.Join(":", mac.Select(x => x.ToString("x2"))), ["bcast"] = new IPAddress(b).ToString(),
                              ["wired"] = n.NetworkInterfaceType != NetworkInterfaceType.Wireless80211 });
            }
        }
        catch { }
        return l;
    }

    /// The magic packet: six 0xFF, then the target's address sixteen times, to the network broadcast and the
    /// all-ones broadcast, on ports 9 and 7, a few times over.
    public static bool Send(string mac, string? bcast)
    {
        var hex = mac.Replace(":", "").Replace("-", "");
        if (hex.Length != 12 || !ulong.TryParse(hex, System.Globalization.NumberStyles.HexNumber, null, out _)) return false;
        var m = Convert.FromHexString(hex);
        var pkt = new byte[102];
        for (var i = 0; i < 6; i++) pkt[i] = 0xFF;
        for (var r = 0; r < 16; r++) Buffer.BlockCopy(m, 0, pkt, 6 + r * 6, 6);
        try
        {
            using var u = new UdpClient { EnableBroadcast = true };
            var to = new List<IPAddress> { IPAddress.Broadcast };
            if (bcast != null && IPAddress.TryParse(bcast, out var bc)) to.Insert(0, bc);
            for (var k = 0; k < 3; k++)
                foreach (var a in to) foreach (var port in new[] { 9, 7 }) u.Send(pkt, pkt.Length, new IPEndPoint(a, port));
            return true;
        }
        catch { return false; }
    }
}
