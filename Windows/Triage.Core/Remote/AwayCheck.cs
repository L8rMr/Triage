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
        var door = PortMap.Tcp.Mapped != null || PortMap.Udp.Mapped != null;
        var (ok, why) = mode == RemoteMode.Off ? (false, "iPhone access is off, so nothing can reach this PC.")
            : AnywhereSetting == false ? (false, "Reach this PC from anywhere is off, so your iPhone only connects on your home Wi-Fi.")
            : door ? (true, "")
            : (false, "Your router blocks outside connections. Turn on UPnP (or NAT-PMP) in its settings, then check again.");
        var fw = FirewallOk != false && PublicNetwork != true;
        var fwWhy = PublicNetwork == true ? "Windows has this network marked Public, which blocks your iPhone."
            : "Windows' firewall is blocking Triage, so your iPhone can't get in.";
        return new AwayCheck(ok, why, fw, fw ? "" : fwWhy);
    }

    /// For the phone. Older phones ignore it. Windows has no screen or control permissions, so those are always true.
    public D Wire() => new()
    {
        ["ready"] = Ready, ["reachable"] = Reachable, ["screen"] = true, ["control"] = true, ["firewall"] = Firewall,
    };
}
