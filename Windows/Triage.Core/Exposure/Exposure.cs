using System.Net;
using System.Text.RegularExpressions;
using Triage.Wires;
using Triage.XRay;

namespace Triage.Exposure;

// Exposure Map: what on this computer others can reach, from where, and what lets them. The Mac has the same (Exposure.swift): change both together.

public enum Zone { Here, Home, World }

/// A program waiting for a call, before anybody has judged who can make one. On: the addresses it waits at.
public sealed record Ear(int Pid, string App, string Path, int Port, IReadOnlyList<string> On, bool Udp = false, IReadOnlyList<string>? Services = null);
/// What a firewall says about one of them. Pass: "all", "near" (your own network only), or "none".
public sealed record Verdict(string Pass, string Why = "");
/// One port the router sends to a computer at home.
public sealed record Hole(int Outside, int Inside, string To, bool Udp = false, string About = "", bool On = true);
/// Asked: it was looked for. Answered: it said something. Address: what it's called on the internet.
public sealed record RouterSays(bool Asked, bool Answered, string Address, IReadOnlyList<Hole> Holes) { public static readonly RouterSays No = new(false, false, "", Array.Empty<Hole>()); }
/// Something that lets people in through a server of its own, so neither the router nor the firewall has a say.
public sealed record Tunnel(string Name, string What, int Pid = 0, bool Ours = false);
/// The addresses this computer has. Virtual: ones only virtual machines on it can call.
public sealed record Mine(IReadOnlyList<string> All, IReadOnlyList<string> Virtual) { public static readonly Mine None = new(Array.Empty<string>(), Array.Empty<string>()); }

/// A judged one: who can reach it, and why.
public sealed record Door(Ear Ear, Zone From, string Why, int Outside = 0) { public string Name { get; init; } = ""; public string Hint { get; init; } = ""; public bool Ours { get; init; } public bool System { get; init; } /// Its other ports, when the same goes for all of them.
    public IReadOnlyList<int> More { get; init; } = Array.Empty<int>(); }

public sealed class Exposed
{
    public List<Door> Doors = new(); public List<Tunnel> Tunnels = new(); public RouterSays Router = RouterSays.No; public Mine Me = Mine.None;
    /// "on", "off", "shut" (nobody gets in), or "" when it couldn't be read.
    public string Wall = ""; public string Network = ""; public List<string> Shut = new();
    public IEnumerable<Door> In(Zone z) => Doors.Where(d => d.From == z);
}

/// Who can reach what. Pure, so every case is tested.
public static class Judge
{
    static bool Loop(string ip) => IPAddress.TryParse(ip, out var a) && IPAddress.IsLoopback(a);
    static bool Any(string ip) => ip is "0.0.0.0" or "::" or "*" or "";
    public static List<Door> Doors(IEnumerable<Ear> ears, Func<Ear, Verdict> wall, RouterSays router, Mine me)
    {
        var o = new List<Door>();
        foreach (var e in ears)
        {
            var on = e.On.Select(Plain).Distinct().ToList(); var open = on.Where(a => !Loop(a)).ToList();
            if (open.Count == 0) { if (!e.Udp) o.Add(new(e, Zone.Here, "It only answers programs on this computer.")); continue; }
            if (open.All(a => me.Virtual.Contains(a))) { if (!e.Udp) o.Add(new(e, Zone.Here, "It only answers virtual machines on this computer.")); continue; }
            var v = wall(e); var hole = router.Holes.FirstOrDefault(h => h.On && h.Inside == e.Port && h.Udp == e.Udp && me.All.Contains(h.To) && open.Any(a => Any(a) || a == h.To));
            // UDP has no real "waiting", so only what the router sends here counts
            if (e.Udp && hole == null) continue;
            if (v.Pass == "none") { o.Add(new(e, Zone.Here, v.Why)); continue; }
            var own = me.All.FirstOrDefault(a => !a.Contains(':') && !Nets.Near(a) && !Loop(a) && open.Any(x => Any(x) || x == a));
            if (v.Pass == "all" && hole != null) o.Add(new(e, Zone.World, $"Your router sends port {hole.Outside} here.", hole.Outside));
            else if (v.Pass == "all" && own != null) o.Add(new(e, Zone.World, $"This computer is right on the internet, as {own}.", e.Port));
            else if (!open.Any(Any) && open.Where(a => !Loop(a)).ToList() is { Count: > 0 } some && some.All(Vpn)) o.Add(new(e, Zone.Home, "Only devices on your VPN can call it."));
            else o.Add(new(e, Zone.Home, v.Why));
        }
        return o.OrderByDescending(d => d.From).ThenBy(d => d.Ear.Port).ThenBy(d => d.Ear.App, StringComparer.OrdinalIgnoreCase).ToList();
    }
    static string Plain(string ip) => IPAddress.TryParse(ip.Split('%')[0], out var a) ? (a.IsIPv4MappedToIPv6 ? a.MapToIPv4() : a).ToString() : ip;
    /// Tailscale's range, and the long kind it uses.
    static bool Vpn(string ip) => IPAddress.TryParse(ip, out var a) && a.GetAddressBytes() is var b && (b.Length == 4 ? b[0] == 100 && b[1] is >= 64 and < 128 : b[0] == 0xfd && b[1] == 0x7a && b[2] == 0x11 && b[3] == 0x5c);

    /// Programs that let people in through a server of their own. By the program's file name, without its ending.
    static readonly Dictionary<string, (string name, string what)> known = new(StringComparer.OrdinalIgnoreCase)
    {
        ["cloudflared"] = ("Cloudflare Tunnel", "tunnel"), ["ngrok"] = ("ngrok", "tunnel"), ["code-tunnel"] = ("Visual Studio Code tunnel", "tunnel"), ["devtunnel"] = ("Dev Tunnels", "tunnel"), ["frpc"] = ("frp", "tunnel"), ["bore"] = ("bore", "tunnel"), ["localtonet"] = ("Localtonet", "tunnel"), ["playit"] = ("playit.gg", "tunnel"), ["playit-agent"] = ("playit.gg", "tunnel"), ["zrok"] = ("zrok", "tunnel"),
        ["TeamViewer"] = ("TeamViewer", "remote"), ["TeamViewer_Service"] = ("TeamViewer", "remote"), ["TeamViewer_Host"] = ("TeamViewer", "remote"), ["AnyDesk"] = ("AnyDesk", "remote"), ["remoting_host"] = ("Chrome Remote Desktop", "remote"), ["remoting_me2me_host"] = ("Chrome Remote Desktop", "remote"), ["RustDesk"] = ("RustDesk", "remote"), ["parsecd"] = ("Parsec", "remote"), ["SRServer"] = ("Splashtop", "remote"), ["Splashtop Streamer"] = ("Splashtop", "remote"), ["LogMeIn"] = ("LogMeIn", "remote"), ["ScreenConnect.ClientService"] = ("ScreenConnect", "remote"), ["dwagent"] = ("DWService", "remote"), ["dwagsvc"] = ("DWService", "remote"), ["Supremo"] = ("Supremo", "remote"), ["QuickAssist"] = ("Quick Assist", "remote"),
    };
    static readonly (string part, string name)[] images = { ("cloudflare/cloudflared", "Cloudflare Tunnel"), ("ngrok/ngrok", "ngrok"), ("snowdreamtech/frpc", "frp"), ("fatedier/frpc", "frp"), ("playit-cloud/playit", "playit.gg") };
    /// From the running programs (number, file name, and command line when it's known) and the running containers (name and image).
    public static List<Tunnel> Tunnels(IEnumerable<(int pid, string file, string command)> running, IEnumerable<(string name, string image)> containers)
    {
        var o = new List<Tunnel>();
        foreach (var (pid, file, command) in running)
        {
            var n = Regex.Replace(file, @"\.exe$", "", RegexOptions.IgnoreCase);
            if (known.TryGetValue(n, out var k)) { var port = k.what == "tunnel" ? Port(command) : 0; o.Add(new(k.name, k.what == "remote" ? "Lets people see and control this computer, through its own servers." : port > 0 ? $"Carries people from the internet to port {port} here, whatever the router says." : "Carries people from the internet to something here, whatever the router says.", pid)); }
            else if (n.Equals("ssh", StringComparison.OrdinalIgnoreCase) && Regex.Match(command, @"\s-[a-zA-Z]*R\s*(\S+)") is { Success: true } r) { var end = r.Groups[1].Value.Split(':'); o.Add(new("ssh, the other way around", $"Whoever is on the other computer can reach port {(end.Length > 1 ? end[^1] : end[0])} here.", pid)); }
        }
        foreach (var (name, image) in containers) foreach (var (part, said) in images) if (image.Contains(part, StringComparison.OrdinalIgnoreCase)) { o.Add(new(said, $"Runs in Docker as {name}. It carries people from the internet to something here, whatever the router says.")); break; }
        return o.GroupBy(t => (t.Name, t.What)).Select(g => g.First()).OrderBy(t => t.Name, StringComparer.OrdinalIgnoreCase).ToList();
    }
    static int Port(string command) => Regex.Match(command, @"(?:localhost:|127\.0\.0\.1:|0\.0\.0\.0:|\s:?)(\d{2,5})(?=$|[\s/""'])") is { Success: true } m && int.TryParse(m.Groups[1].Value, out var p) && p is > 9 and < 65536 ? p : 0;

    /// Which container a port belongs to, from what Docker prints: "0.0.0.0:8096->8096/tcp, [::]:8096->8096/tcp".
    public static string Container(int port, IEnumerable<(string name, string ports)> containers)
    {
        foreach (var (name, ports) in containers) foreach (Match m in Regex.Matches(ports, @":(\d+)(?:-(\d+))?->")) { var a = int.Parse(m.Groups[1].Value); var b = m.Groups[2].Success ? int.Parse(m.Groups[2].Value) : a; if (port >= a && port <= b) return name; }
        return "";
    }
}

/// Words. Pure.
public static class ExposeSay
{
    static string N(int v, string one, string? many = null) => $"{v:N0} {(v == 1 ? one : many ?? one + "s")}";
    static string And(IReadOnlyList<string> l) => l.Count switch { 0 => "", 1 => l[0], 2 => $"{l[0]} and {l[1]}", _ => string.Join(", ", l.Take(l.Count - 1)) + ", and " + l[^1] };
    static string Ports(IEnumerable<int> p) { var l = p.Distinct().OrderBy(x => x).ToList(); return (l.Count == 1 ? "port " : "ports ") + And(l.Take(4).Select(x => x.ToString()).Concat(l.Count > 4 ? new[] { $"{l.Count - 4} more" } : Array.Empty<string>()).ToList()); }
    static string Big(string s) => s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s[1..];

    /// What waits at a port, when it's the computer itself waiting. "" when nothing is known.
    public static string Service(int port) => port switch
    {
        22 => "SSH", 445 or 139 => "File sharing", 3389 => "Remote Desktop", 135 => "Windows' own services (RPC)", 5985 or 5986 => "Remote management (WinRM)", 5357 or 5358 => "Finding devices and printers", 7680 => "Sharing updates with other PCs", 2179 => "Hyper-V", 5040 => "Shared devices", 80 or 443 => "Web server", 2869 => "Finding media devices", 7000 or 7250 => "Wireless display", 1900 => "Finding devices", 21 => "File transfer (FTP)", 23 => "Telnet", 548 => "File sharing (AFP)", 5900 => "Screen Sharing", 3283 => "Remote Management", 3031 => "Remote Apple Events", 5000 => "AirPlay", 88 => "Sign-in for sharing", 631 => "Printer sharing", _ => "",
    };
    static readonly Dictionary<int, string> stores = new() { [6379] = "Redis", [27017] = "MongoDB", [9200] = "Elasticsearch", [11211] = "Memcached", [5984] = "CouchDB", [3306] = "MySQL", [5432] = "PostgreSQL", [1433] = "SQL Server", [8086] = "InfluxDB" };
    static readonly Regex dev = new(@"^(node|python[\d.]*|pythonw|ruby|php|deno|bun|java|javaw|dotnet|go|vite|flask|uvicorn|gunicorn)(\.exe)?$", RegexOptions.IgnoreCase);
    static bool Dev(Door d) => dev.IsMatch(d.Ear.Path.Length > 0 ? d.Ear.Path.Split('\\', '/')[^1] : d.Ear.App);

    /// People at home, and people on the internet. Triage's own way in is counted apart: only paired phones get through it.
    public static string Headline(Exposed x, string pc)
    {
        var world = x.In(Zone.World).Where(d => !d.Ours).Select(d => d.Name).Distinct().Count() + x.Tunnels.Count(t => !t.Ours); var ours = x.In(Zone.World).Any(d => d.Ours) || x.Tunnels.Any(t => t.Ours); var home = x.In(Zone.Home).Where(d => !d.Ours).Select(d => d.Name).Distinct().Count();
        var near = home == 0 ? "Nothing else answers your network." : $"{N(home, "thing")} can be reached from your network.";
        if (world > 0) return $"{N(world, "thing")} on this {pc} can be reached from the internet{(home > 0 ? $", and {home:N0} more from your network" : "")}.";
        if (ours) return $"From the internet, only your paired phones can reach this {pc}. {near}";
        near = home == 0 ? "Nothing can be reached from your network either." : near;
        return x.Router.Answered || x.Router.Asked == false ? $"Nothing on this {pc} can be reached from the internet. {near}" : $"Nothing on this {pc} looks open to the internet. {near}";
    }

    /// Under a name: the program, its port, and why they get in.
    public static string About(Door d)
    {
        var p = new List<string>(); if (d.Name.Length > 0 && d.Name != d.Ear.App && !d.System) p.Add(d.Ear.App); p.Add(Ports(d.More.Prepend(d.Ear.Port)) + (d.Ear.Udp ? " (UDP)" : "")); if (d.Outside > 0 && d.Outside != d.Ear.Port) p.Add($"port {d.Outside} from outside");
        if (p[0].StartsWith("port")) p[0] = Big(p[0]); var s = string.Join(", ", p) + "."; if (d.Why.Length > 0) s += " " + d.Why; if (d.Hint.Length > 0) s += " " + d.Hint; return s;
    }

    /// Facts worth a second look, the most telling first. Not a verdict.
    public static List<string> Notes(Exposed x, string pc, Func<Door, Maker>? made = null)
    {
        var l = new List<string>(); var world = x.In(Zone.World).Where(d => !d.Ours).ToList(); var home = x.In(Zone.Home).Where(d => !d.Ours).ToList();
        foreach (var d in world) l.Add(d.Ear.Port is 3389 or 22 or 5900 or 445 or 139 or 23 or 5985 or 2375 || stores.ContainsKey(d.Ear.Port) ? $"{d.Name} is open to the whole internet (port {d.Outside}). Break-in programs try that one around the clock." : $"Anybody on the internet can reach {d.Name} (port {d.Outside}).");
        foreach (var t in x.Tunnels.Where(t => !t.Ours && !t.What.StartsWith("Lets people see"))) l.Add($"{t.Name} is running. {t.What}");
        foreach (var t in x.Tunnels.Where(t => !t.Ours && t.What.StartsWith("Lets people see"))) l.Add($"{t.Name} is running, so somebody with its code or password can control this {pc} from anywhere. If you didn't put it there, take it off.");
        // the router sends something here, and nothing is waiting for it
        foreach (var h in x.Router.Holes.Where(h => h.On && x.Me.All.Contains(h.To) && !x.Doors.Any(d => (d.Ear.Port == h.Inside || d.More.Contains(h.Inside)) && d.Ear.Udp == h.Udp))) l.Add($"Your router sends port {h.Outside}{(h.Udp ? " (UDP)" : "")} to this {pc}, and nothing is waiting for it now. Whatever uses port {h.Inside} next will be on the internet.");
        foreach (var d in home.Where(d => d.Ear.Port == 2375)) l.Add($"Docker takes orders from anybody on your network (port 2375). That's as good as full control of this {pc}.");
        foreach (var d in home.Where(d => stores.ContainsKey(d.Ear.Port))) l.Add($"{stores[d.Ear.Port]} answers anybody on your network (port {d.Ear.Port}). Plenty of setups have no password.");
        foreach (var d in home.Where(d => d.Ear.Port is 21 or 23)) l.Add($"{d.Name} answers your network on port {d.Ear.Port}, which has no encryption, so passwords can be read along the way.");
        if (made != null) foreach (var d in home.Concat(world).Where(d => !d.System && d.Ear.Path.Length > 0))
        {
            var by = made(d).Kind; if (XRaySay.Odd(d.Ear.Path)) l.Add($"{d.Ear.App} runs from a folder where programs don't usually live, and others can reach it (port {d.Ear.Port})."); else if (by == "broken") l.Add($"{d.Ear.App} was changed after it was signed, and others can reach it (port {d.Ear.Port}).");
        }
        var devs = home.Where(d => Dev(d) && !stores.ContainsKey(d.Ear.Port)).GroupBy(d => d.Ear.App).ToList();
        foreach (var g in devs) l.Add($"{g.Key} answers everybody on your network ({Ports(g.SelectMany(d => d.More.Prepend(d.Ear.Port)))}). If that's only for you, start it on 127.0.0.1 instead.");
        if (x.Wall == "off") l.Add("The firewall is off, so whatever waits for a call gets it.");
        if (x.Router.Address.Length > 0 && Nets.Near(x.Router.Address)) l.Add($"Your router's own address is {x.Router.Address}, which isn't on the internet. Another router, or your provider, stands in front of it.");
        return l.Distinct().ToList();
    }

    /// The router, in a line or two.
    public static string Router(Exposed x, string pc)
    {
        if (!x.Router.Asked) return "Triage hasn't asked it yet."; if (!x.Router.Answered) return "It didn't answer, so it either opens nothing by itself (UPnP is off) or isn't there. Ports you forwarded by hand are in its own app.";
        var here = x.Router.Holes.Count(h => h.On && x.Me.All.Contains(h.To)); var others = x.Router.Holes.Count(h => h.On) - here;
        return (here + others == 0 ? "It isn't sending anything from the internet to your home." : $"It sends {N(here, "port")} to this {pc}{(others > 0 ? $", and {others:N0} to other things at home" : "")}.") + " Ports you forwarded by hand may only show in its own app.";
    }
    /// This computer has an address of its own on the internet, the long kind.
    public static bool Long(Mine me) => me.All.Any(a => a.Contains(':') && (a[0] == '2' || a[0] == '3'));
    public static string Text(Exposed x)
    {
        string Z(Zone z) => z switch { Zone.World => "internet", Zone.Home => "network", _ => "here" };
        return string.Join("\n", x.Doors.Select(d => $"{Z(d.From)}\t{d.Name}\t{d.Ear.App} ({d.Ear.Pid})\t{(d.Ear.Udp ? "udp" : "tcp")} {string.Join(" ", d.More.Prepend(d.Ear.Port))}\t{string.Join(" ", d.Ear.On)}\t{d.Why}").Concat(x.Tunnels.Select(t => $"internet\t{t.Name}\t{t.What}")).Concat(x.Router.Holes.Select(h => $"router\t{(h.Udp ? "udp" : "tcp")} {h.Outside} to {h.To}:{h.Inside}\t{h.About}")));
    }

    /// One program, one line, however many ports it has. What the router sends here stays apart, since each can be closed.
    public static List<Door> Fold(IEnumerable<Door> doors) => doors.GroupBy(d => (d.Name, d.Ear.Pid, d.Ear.Udp, d.From, d.Why, apart: d.From == Zone.World ? d.Ear.Port : 0)).Select(g => g.First() with { More = g.Skip(1).Select(d => d.Ear.Port).Distinct().ToList() }).ToList();
    /// The name people know it by, and what to do about it. The system's own are called by what they're for.
    public static Door Named(Door d, string container, bool system, bool ours, string shares = "")
    {
        var what = system ? Service(d.Ear.Port) : ""; if (ours) return d with { Name = "Triage", Ours = true, Hint = "It only talks to the phones you paired." };
        if (container.Length > 0) return d with { Name = container, Hint = d.From == Zone.Here ? "" : $"To keep it in, publish it as 127.0.0.1:{d.Ear.Port} in Docker." };
        if (system && what.Length == 0 && (d.Ear.App is "System" or "Windows" || d.Ear.Path.EndsWith(@"\svchost.exe", StringComparison.OrdinalIgnoreCase))) what = d.Ear.Services is { Count: > 0 } l ? $"Windows ({l[0]})" : "Windows";
        return d with { Name = what.Length > 0 ? what : stores.TryGetValue(d.Ear.Port, out var s) && !Dev(d) ? s : d.Ear.App, System = system, Hint = d.Ear.Port == 445 && d.From != Zone.Here ? shares : "" };
    }
}
