using System.Reflection;
using System.Text;
using Triage.Cloud;
using Triage.Remote;

namespace Triage;

/// Settings › Advanced › Export diagnostics: one text file with what's needed to see why something isn't working —
/// versions, how remote access is set up, which ways in are open, paired phones, and the Connection Log.
/// No license key, pairing secrets, or files; the paired phones' names and this PC's addresses are in it.
public static class Diagnostics
{
    public static string Build()
    {
        var sb = new StringBuilder();
        void L(string s = "") => sb.AppendLine(s);
        string T(double t) => DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime.ToString("yyyy-MM-dd HH:mm:ss");
        var r = RemoteServer.Shared;
        L($"Triage diagnostics · {DateTime.Now:yyyy-MM-dd HH:mm:ss zzz}");
        L($"Triage {Assembly.GetEntryAssembly()?.GetName().Version?.ToString(3)} for Windows · {Platform.OSName} · {Environment.ProcessorCount} cores");
        L();
        L("License");
        var lic = License.Shared;
        L($"  {lic.State}{(lic.Info is { } i ? $" · {i.PlanName} · id {i.Id}" : "")}");
        L();
        L("Remote access");
        L($"  Mode {r.Mode} · reach from anywhere {(r.ReachAnywhere ? "on" : "off")} · {(r.Listening ? $"listening on {r.Port}" : "not listening")}");
        L($"  Status: {r.Status}");
        L($"  Full control turns off after {(RemoteServer.FullControlIdleMinutes > 0 ? $"{RemoteServer.FullControlIdleMinutes} min" : "never")}");
        L($"  QUIC door {(QuicDoor.Shared.Open ? "open" : "closed")} on UDP {Ports.Quic} · front gate {(Gate.Shared.Up ? $"open on UDP {Gate.Port}" : "closed")}");
        L($"  Router: UDP {(PortMap.Udp.Mapped is var (uh, up) ? $"{uh}:{up}" : "not forwarded")} · TCP {(PortMap.Tcp.Mapped is var (th, tp) ? $"{th}:{tp}" : "not forwarded")}");
        L($"  Introducer {(Introducer.Shared.Connected ? "connected" : "not connected")}");
        var v6 = string.Join(", ", Reach.PublicV6());
        L($"  IPv6: {(v6.Length > 0 ? v6 : "none")}");
        L($"  Options: introducer {On(NetOptions.Introducer)} · front gate {On(NetOptions.Gate)} · IPv6 {On(NetOptions.IPv6)} · router ports {On(NetOptions.Router)}");
        L();
        L("Paired phones");
        foreach (var d in r.DevicesSnapshot()) L($"  {d.Name} · {d.Os ?? "?"} {d.Model ?? ""} · paired {T(d.Paired)}{(d.LastSeen is double ls ? $" · last seen {T(ls)}" : "")}");
        L();
        L("Connection Log (newest first)");
        foreach (var e in r.LogSnapshot().OrderByDescending(e => e.T)) L($"  {T(e.T)}  {e.Device}  {e.Action}");
        return sb.ToString();
    }

    static string On(bool b) => b ? "on" : "off";
}
