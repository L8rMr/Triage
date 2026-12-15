using Triage.Cloud;

namespace Triage.Remote;

/// "Ready for away?": once your iPhone leaves home Wi-Fi, can it reach this PC? Settings › iPhone shows it before you
/// leave, and the phone gets the same verdict in the hello (the Mac sends the same keys).
public sealed record AwayCheck(bool Reachable, string ReachWhy, bool Firewall, string FirewallWhy)
{
    public bool Ready => Reachable && Firewall;

    /// What the app's firewall check last found: true allowed in, false blocked, null not checked yet (counted as fine).
    public static bool? FirewallOk { get; set; }
    /// Windows has this network marked Public, which blocks the iPhone. Set by Settings when it checks.
    public static bool? PublicNetwork { get; set; }

    /// The "Reach this PC from anywhere" setting, where this build has one. Read loosely (any of its likely keys) so
    /// this works with or without it; null when there's no such setting.
    public static bool? AnywhereSetting
    {
        get
        {
            foreach (var k in new[] { "remote.anywhere", "remote.reachAnywhere", "remote.internet" })
            {
                // a missing key gives back whichever default we pass in, so ask twice
                var a = Store.Bool(k, true); var b = Store.Bool(k, false);
                if (a == b) return a;
            }
            return null;
        }
    }

    public static AwayCheck Now()
    {
        var mode = RemoteServer.Shared.Mode;
        // a router door, or Triage's introducer line (it knocks through any router, no UPnP needed)
        var door = PortMap.Tcp.Mapped != null || PortMap.Udp.Mapped != null || Introducer.Shared.Connected;
        var (ok, why) = mode == RemoteMode.Off ? (false, "Phone access is off, so nothing can reach this PC.")
            : AnywhereSetting == false ? (false, "Reach this PC from anywhere is off, so your phone only connects on your home Wi-Fi.")
            : door ? (true, "")
            : (false, "Can't reach Triage's introducer or open a door in your router. Check this PC is online; if it stays red, turn on UPnP (or NAT-PMP) in your router's settings.");
        var fw = FirewallOk != false && PublicNetwork != true;
        var fwWhy = PublicNetwork == true ? "Windows has this network marked Public, which blocks your phone."
            : "Windows' firewall is blocking Triage, so your phone can't get in.";
        return new AwayCheck(ok, why, fw, fw ? "" : fwWhy);
    }

    /// For the phone. Older phones ignore it. Windows has no screen or control permissions, so those are always true.
    public D Wire() => new()
    {
        ["ready"] = Ready, ["reachable"] = Reachable, ["screen"] = true, ["control"] = true, ["firewall"] = Firewall,
    };
}
