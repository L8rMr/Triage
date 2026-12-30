using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Runtime.Versioning;
using Microsoft.Win32;
using Triage.Cloud;
using Triage.Remote;
using Triage.XRay;

namespace Triage.Exposure;

/// One way in that Windows' firewall has a rule about, from the line it keeps in the registry.
public sealed record Rule(bool Allow, int Proto, IReadOnlyList<string> Profiles, IReadOnlyList<(int from, int to)> Ports, bool Rpc, string App, string Service, bool Near, string Name)
{
    /// "v2.33|Action=Allow|Active=TRUE|Dir=In|Protocol=6|Profile=Private|LPort=3389|App=...|Svc=...|Name=...|". Null: it's off, or about
    /// what goes out, or about something a waiting program isn't (Store apps, pings, one network card).
    public static Rule? Read(string line, Func<string, string>? expand = null)
    {
        if (!line.StartsWith("v")) return null; expand ??= Environment.ExpandEnvironmentVariables;
        bool allow = false, active = false, into = false, rpc = false, near = false, odd = false, ported = false; var proto = 256; string app = "", service = "", name = ""; var profiles = new List<string>(); var ports = new List<(int, int)>();
        foreach (var part in line.Split('|').Skip(1))
        {
            var i = part.IndexOf('='); if (i < 0) continue; var (k, v) = (part[..i], part[(i + 1)..]);
            switch (k)
            {
                case "Action": allow = v == "Allow"; if (v is not ("Allow" or "Block")) return null; break;
                case "Active": active = v == "TRUE"; break; case "Dir": into = v == "In"; break; case "Protocol": int.TryParse(v, out proto); break; case "Profile": profiles.Add(v); break;
                case "App": app = expand(v); break; case "Svc": service = v; break; case "Name": name = v; break;
                case "RA4" or "RA6": near = true; break;
                case "RPort" or "RPort2_10" or "PFN" or "AppPkgId" or "LUOwn" or "LUAuth" or "RUAuth" or "RMauth" or "IF" or "IFType" or "LA4" or "LA6" or "RA42" or "RA62" or "Security" or "Security2_9": odd = true; break;
                default:
                    if (k.StartsWith("TTK")) odd = true;
                    else if (k.StartsWith("LPort"))
                    {
                        ported = true; if (v == "RPC") rpc = true; else if (v == "RPC-EPMap") ports.Add((135, 135));
                        else { var r = v.Split('-'); if (int.TryParse(r[0], out var a)) ports.Add((a, r.Length > 1 && int.TryParse(r[1], out var b) ? b : a)); }
                    }
                    break;
            }
        }
        return !active || !into || odd || ported && ports.Count == 0 && !rpc ? null : new(allow, proto, profiles, ports, rpc, app, service, near, name);
    }

    public bool About(Ear e, string profile)
    {
        if (Proto != 256 && Proto != (e.Udp ? 17 : 6) || Profiles.Count > 0 && !Profiles.Contains(profile)) return false;
        if ((Ports.Count > 0 || Rpc) && !Ports.Any(p => e.Port >= p.from && e.Port <= p.to) && !(Rpc && e.Port >= 49152)) return false;
        if (App.Equals("System", StringComparison.OrdinalIgnoreCase) ? e.Pid != 4 : App.Length > 0 && !App.Equals(e.Path, StringComparison.OrdinalIgnoreCase)) return false;
        return Service.Length == 0 || Service == "*" || (e.Services ?? Array.Empty<string>()).Contains(Service, StringComparer.OrdinalIgnoreCase);
    }
}

/// How one kind of network (Private, Public, or Domain) is set.
public sealed record Wall(string Profile, bool On, bool AllowsByDefault = false, bool Shut = false);

/// Windows' own firewall, asked the way it decides: a rule that blocks wins, then one that allows, then the default.
public static class Firewall
{
    /// This computer can be on more than one network at once: whichever lets the most in counts.
    public static Verdict Ask(Ear e, IReadOnlyList<Rule> rules, IReadOnlyList<Wall> walls)
    {
        var best = new Verdict("none", "Windows' firewall turns everybody else away.");
        foreach (var w in walls)
        {
            Verdict v;
            if (!w.On) v = new("all", "The firewall is off."); else if (w.Shut) v = best;
            else
            {
                var mine = rules.Where(r => r.About(e, w.Profile)).ToList(); var yes = mine.Where(r => r.Allow).ToList();
                v = mine.FirstOrDefault(r => !r.Allow) is { } no ? new("none", no.Name.StartsWith(Mark) ? "You blocked it." : "A firewall rule blocks it.") : yes.Any(r => !r.Near) ? new("all", "A firewall rule lets others in.") : yes.Count > 0 ? new("near", "A firewall rule lets your network in.") : w.AllowsByDefault ? new("all", "The firewall is set to let everything in.") : best;
            }
            if (Rank(v) > Rank(best) || best.Pass == "none" && v.Pass == "none" && v.Why.StartsWith("You")) best = v;
        }
        return best; static int Rank(Verdict v) => v.Pass switch { "all" => 2, "near" => 1, _ => 0 };
    }
    /// The rules Triage adds start with this, so they can be found and taken away again.
    public const string Mark = "Triage: ";
    public static string RuleName(string app) => Mark + new string(app.Where(c => c is not ('"' or '|' or '%') && !char.IsControl(c)).Take(80).ToArray()).Trim();
    /// For netsh, which asks for permission. A path can't have a quote in it, so nothing can break out.
    public static string? BlockWith(string app, string path) => path.Contains('"') || path.Length < 4 ? null : $"advfirewall firewall add rule name=\"{RuleName(app)}\" dir=in action=block program=\"{path}\" enable=yes profile=any";
    public static string? AllowWith(string rule, string path) => path.Contains('"') || rule.Contains('"') || path.Length < 4 || !rule.StartsWith(Mark) ? null : $"advfirewall firewall delete rule name=\"{rule}\" dir=in program=\"{path}\"";
}

/// Reading all of it from Windows. Off the window's thread. No administrator needed.
public static class ExposeReader
{
    static readonly string[] policy = { @"SOFTWARE\Policies\Microsoft\WindowsFirewall", @"SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy" };
    /// What Triage blocked: the rule's name, and the program.
    public static List<(string rule, string path)> Blocked() => OperatingSystem.IsWindows() ? Rules().Where(r => !r.Allow && r.Name.StartsWith(Firewall.Mark) && r.App.Length > 0).Select(r => (r.Name, r.App)).Distinct().ToList() : new();

    [SupportedOSPlatform("windows")]
    static List<Rule> Rules()
    {
        var o = new List<Rule>(); foreach (var p in policy) { using var k = Registry.LocalMachine.OpenSubKey(p + @"\FirewallRules"); if (k != null) foreach (var n in k.GetValueNames()) if (k.GetValue(n) is string s && Rule.Read(s) is { } r) o.Add(r); }
        return o;
    }
    [SupportedOSPlatform("windows")]
    static List<Wall> Walls(IEnumerable<string> on)
    {
        return on.Distinct().Select(profile =>
        {
            int? V(string name) { foreach (var p in policy) foreach (var sub in profile == "Private" ? new[] { "StandardProfile", "PrivateProfile" } : new[] { profile + "Profile" }) { using var k = Registry.LocalMachine.OpenSubKey($@"{p}\{sub}"); if (k?.GetValue(name) is int v) return v; } return null; }
            return new Wall(profile, V("EnableFirewall") != 0, V("DefaultInboundAction") == 0, V("DoNotAllowExceptions") == 1);
        }).ToList();
    }
    /// The networks this computer is on now, with the kind Windows thinks each is.
    [SupportedOSPlatform("windows")]
    static List<(string name, string kind)> Networks()
    {
        var o = new List<(string, string)>();
        try { dynamic m = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("DCB00C01-570F-4A9B-8D69-199FDBA5723B"))!)!; foreach (dynamic n in m.GetNetworks(1)) o.Add(((string)n.GetName(), (int)n.GetCategory() switch { 1 => "Private", 2 => "Domain", _ => "Public" })); }
        catch (Exception e) when (e is System.Runtime.InteropServices.COMException or Microsoft.CSharp.RuntimeBinder.RuntimeBinderException or InvalidCastException) { }
        return o;
    }
    public static Mine Addresses()
    {
        var all = new List<string>(); var fake = new List<string>();
        foreach (var n in NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback))
        {
            var made = n.Name.StartsWith("vEthernet") || new[] { "Hyper-V Virtual", "VirtualBox", "VMware" }.Any(x => n.Description.Contains(x, StringComparison.OrdinalIgnoreCase)); var ip = n.GetIPProperties(); if (made && ip.GatewayAddresses.Count > 0) made = false;     // a switch the PC's own network goes through
            foreach (var a in ip.UnicastAddresses) { var s = a.Address.ToString().Split('%')[0]; all.Add(s); if (made) fake.Add(s); }
        }
        return new(all, fake);
    }
    /// The folders this PC shares, leaving out the hidden ones Windows makes for itself.
    [SupportedOSPlatform("windows")]
    static string Shares()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services\LanmanServer\Shares"); var l = k?.GetValueNames().Where(n => n.Length > 0 && !n.EndsWith('$')).OrderBy(n => n).ToList() ?? new();
        return l.Count == 0 ? "No folder is shared now." : $"Shared: {string.Join(", ", l.Take(4))}{(l.Count > 4 ? $", and {l.Count - 4} more" : "")}.";
    }

    static readonly PortsModel docker = new(); static DateTime dockered;
    /// The router isn't asked here: that can take seconds. See RouterDoors.
    public static Exposed Read(RouterSays router)
    {
        var x = new Exposed { Router = router }; if (!OperatingSystem.IsWindows()) return x;
        if (DateTime.UtcNow - dockered > TimeSpan.FromSeconds(20)) { docker.Refresh(); dockered = DateTime.UtcNow; }
        x.Me = Addresses(); var nets = Networks(); var walls = Walls(nets.Count > 0 ? nets.Select(n => n.kind) : new[] { "Public" }); var rules = Rules(); var services = XRayer.Services(); var shares = Shares(); var self = Environment.ProcessId;
        x.Wall = walls.Any(w => !w.On) ? "off" : walls.All(w => w.Shut) ? "shut" : "on"; x.Network = string.Join(", ", nets.Select(n => $"{n.name} ({n.kind.ToLowerInvariant()})").Distinct());
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows) + "\\"; var boxes = docker.Containers.Where(c => c.Running).ToList();
        IEnumerable<Ear> Ears(List<Tcp.Conn> l, bool udp) => l.GroupBy(c => (c.Pid, c.Local.Port)).Select(g => new Ear(g.Key.Pid, Tcp.ProcessName(g.Key.Pid), g.Key.Pid == 4 ? "System" : XRayer.PathFor(g.Key.Pid), g.Key.Port, g.Select(c => c.Local.Address.ToString()).Distinct().ToList(), udp, services.GetValueOrDefault(g.Key.Pid)));
        var ears = Ears(Tcp.Listeners(), false).Concat(router.Holes.Any(h => h.Udp) ? Ears(Tcp.Udp(), true) : Array.Empty<Ear>());
        x.Doors = ExposeSay.Fold(Judge.Doors(ears, e => Firewall.Ask(e, rules, walls), router, x.Me).Select(d => ExposeSay.Named(d, IsDocker(d.Ear) ? Judge.Container(d.Ear.Port, boxes.Select(c => (c.Name, c.Ports))) : "", d.Ear.Pid == 4 || d.Ear.Path.StartsWith(windows, StringComparison.OrdinalIgnoreCase), d.Ear.Pid == self, shares)));
        x.Tunnels = Judge.Tunnels(XRayer.Everyone().Select(p => (p.Key, p.Value.name, NeedsLine(p.Value.name) ? XRayer.CommandFor(p.Key) : "")), boxes.Select(c => (c.Name, c.Image)));
        if (RemoteServer.Shared.Mode != RemoteMode.Off && Introducer.Shared.Connected) x.Tunnels.Insert(0, new("Triage", "Lets the phones you paired in from anywhere, encrypted from end to end.", self, true));
        x.Shut = Blocked().Select(b => b.path).ToList(); return x;
    }
    static bool IsDocker(Ear e) => e.Path.Contains("docker", StringComparison.OrdinalIgnoreCase) || e.App.Contains("docker", StringComparison.OrdinalIgnoreCase) || e.App.Contains("wslrelay", StringComparison.OrdinalIgnoreCase);
    static bool NeedsLine(string file) => file.StartsWith("ssh.", StringComparison.OrdinalIgnoreCase) || new[] { "cloudflared", "ngrok", "code-tunnel", "devtunnel", "bore", "zrok" }.Any(n => file.StartsWith(n, StringComparison.OrdinalIgnoreCase));

    /// Runs netsh with permission. Null when it worked, else what to say.
    public static string? Netsh(string? arguments)
    {
        if (arguments == null) return "Triage can't do that for this one.";
        try { using var p = Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "netsh.exe"), arguments) { Verb = "runas", UseShellExecute = true, WindowStyle = ProcessWindowStyle.Hidden }); if (p == null || !p.WaitForExit(30_000)) return "Windows didn't finish. Try again."; return p.ExitCode == 0 ? null : "Windows didn't take it. Your workplace may manage this PC's firewall."; }
        catch (System.ComponentModel.Win32Exception) { return "Nothing changed: Windows didn't get a Yes."; }
    }
}

/// What the router sends in from the internet, over UPnP. It stays inside your own network.
public static class RouterDoors
{
    public static async Task<RouterSays> Ask()
    {
        try { return await Upnp.List() is { } l ? new(true, true, l.address, l.holes) : new(true, false, "", Array.Empty<Hole>()); }
        catch (Exception e) when (e is HttpRequestException or System.Net.Sockets.SocketException or TaskCanceledException or UriFormatException) { return new(true, false, "", Array.Empty<Hole>()); }
    }
    /// True once the router no longer lists it.
    public static async Task<bool> Close(Hole h) { try { await Upnp.Unmap(h.Outside, h.Udp ? "UDP" : "TCP"); } catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { } var now = await Ask(); return now.Answered && !now.Holes.Any(x => x.Outside == h.Outside && x.Udp == h.Udp); }
}
