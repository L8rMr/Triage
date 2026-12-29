using System.Net;
using System.Net.Sockets;
using Triage.XRay;

namespace Triage.Wires;

/// One open connection. In: the other side called this computer. Down and Up: bytes so far (only the Mac says).
public sealed record Wire(int Pid, string App, string Path, string To, int Port, string State, bool In = false, bool Udp = false, long Down = -1, long Up = -1)
{
    public string Key => $"{Pid} {To} {Port} {In} {Udp}";
}
/// The connections of one app, however many processes it has.
public sealed class WireApp { public string Name = "", Path = ""; public Maker By = new("unknown"); public List<Wire> Wires = new(); public int Pid => Wires.Count > 0 ? Wires.GroupBy(w => w.Pid).OrderByDescending(g => g.Count()).First().Key : 0; }
public sealed record Arrival(double At, string App, string To, int Port, bool In);

/// Whose network an address is in, from a list inside Triage: nothing is looked up. The Mac has the same list (Wires.swift): change both.
public static class Nets
{
    const string List = """
        Apple 17.0.0.0/8 2620:149::/32 2403:300::/32
        Google 8.8.8.0/24 8.8.4.0/24 34.64.0.0/10 34.128.0.0/10 35.184.0.0/13 35.192.0.0/12 35.208.0.0/12 35.224.0.0/12 35.240.0.0/13 64.233.160.0/19 66.102.0.0/20 72.14.192.0/18 74.125.0.0/16 108.177.0.0/17 142.250.0.0/15 172.217.0.0/16 172.253.0.0/16 173.194.0.0/16 192.178.0.0/15 209.85.128.0/17 216.58.192.0/19 216.239.32.0/19 2607:f8b0::/32 2a00:1450::/32 2001:4860::/32 2404:6800::/32
        Microsoft 13.64.0.0/11 13.104.0.0/14 20.33.0.0/16 20.34.0.0/15 20.36.0.0/14 20.40.0.0/13 20.48.0.0/12 20.64.0.0/10 20.160.0.0/12 20.180.0.0/14 20.184.0.0/13 20.192.0.0/10 40.74.0.0/15 40.76.0.0/14 40.80.0.0/12 40.96.0.0/12 40.112.0.0/13 40.120.0.0/14 40.124.0.0/16 51.104.0.0/15 52.96.0.0/12 52.112.0.0/14 52.120.0.0/14 52.136.0.0/13 52.146.0.0/15 52.148.0.0/14 52.152.0.0/13 52.160.0.0/11 52.224.0.0/11 104.40.0.0/13 104.208.0.0/13 150.171.0.0/16 204.79.197.0/24 2603:1000::/24 2620:1ec::/36
        Amazon 3.0.0.0/8 13.32.0.0/12 13.224.0.0/14 13.249.0.0/16 18.128.0.0/9 34.192.0.0/10 35.160.0.0/12 44.192.0.0/10 52.0.0.0/11 52.32.0.0/11 54.144.0.0/12 54.160.0.0/12 54.192.0.0/12 54.208.0.0/12 54.224.0.0/11 99.84.0.0/16 108.156.0.0/14 143.204.0.0/16 2600:1f00::/24 2600:9000::/28
        Cloudflare 1.1.1.0/24 1.0.0.0/24 104.16.0.0/13 104.24.0.0/14 172.64.0.0/13 162.158.0.0/15 188.114.96.0/20 190.93.240.0/20 198.41.128.0/17 141.101.64.0/18 108.162.192.0/18 173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 197.234.240.0/22 131.0.72.0/22 2606:4700::/32 2400:cb00::/32 2803:f800::/32 2a06:98c0::/29
        GitHub 140.82.112.0/20 192.30.252.0/22 185.199.108.0/22 143.55.64.0/20 2606:50c0::/32
        Fastly 151.101.0.0/16 199.232.0.0/16 146.75.0.0/17 2a04:4e40::/32
        Akamai 2.16.0.0/13 23.32.0.0/11 23.192.0.0/11 95.100.0.0/15 96.6.0.0/15 96.16.0.0/15 104.64.0.0/10 184.24.0.0/13 184.50.0.0/15 184.84.0.0/14 2600:1400::/24
        Meta 31.13.24.0/21 31.13.64.0/18 66.220.144.0/20 69.63.176.0/20 69.171.224.0/19 129.134.0.0/16 157.240.0.0/16 163.70.128.0/17 173.252.64.0/18 179.60.192.0/22 2a03:2880::/32
        Anthropic 160.79.104.0/21 2607:6bc0::/48
        Netflix 23.246.0.0/18 45.57.0.0/17 108.175.32.0/20 198.38.96.0/19 198.45.48.0/20
        Valve 146.66.152.0/21 155.133.224.0/19 162.254.192.0/21 185.25.180.0/22 208.64.200.0/22
        Telegram 91.108.4.0/22 91.108.8.0/21 91.108.16.0/21 91.108.56.0/22 149.154.160.0/20
        """;
    const string Home = "10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16 100.64.0.0/10 fc00::/7 fe80::/10";
    static readonly List<(string who, byte[] net, int bits)> all = List.Split('\n', StringSplitOptions.RemoveEmptyEntries).SelectMany(l => { var p = l.Trim().Split(' '); return p.Skip(1).Select(c => Cut(p[0], c)); }).ToList();
    static readonly List<(string who, byte[] net, int bits)> home = Home.Split(' ').Select(c => Cut("", c)).ToList();
    static (string, byte[], int) Cut(string who, string cidr) { var i = cidr.IndexOf('/'); return (who, IPAddress.Parse(cidr[..i]).GetAddressBytes(), int.Parse(cidr[(i + 1)..])); }
    static bool In(byte[] a, byte[] net, int bits)
    {
        if (a.Length != net.Length) return false; var i = 0;
        for (; bits >= 8; bits -= 8, i++) if (a[i] != net[i]) return false;
        return bits == 0 || (a[i] ^ net[i]) >> (8 - bits) == 0;
    }
    static byte[]? Bytes(string ip) { var z = ip.IndexOf('%'); if (!IPAddress.TryParse(z > 0 ? ip[..z] : ip, out var a)) return null; return (a.IsIPv4MappedToIPv6 ? a.MapToIPv4() : a).GetAddressBytes(); }
    /// "" when it isn't a network Triage knows.
    public static string Who(string ip) => Bytes(ip) is { } b ? all.Where(n => In(b, n.net, n.bits)).OrderByDescending(n => n.bits).Select(n => n.who).FirstOrDefault() ?? "" : "";
    /// Your own network at home or work, a VPN's included.
    public static bool Near(string ip) => Bytes(ip) is { } b && home.Any(n => In(b, n.net, n.bits));
}

/// Words for what's connected. Pure, so every case is tested. The Mac has the same (Wires.swift): change both together.
public static class WireSay
{
    static string N(int n, string one, string? many = null) => $"{n:N0} {(n == 1 ? one : many ?? one + "s")}";
    public static List<WireApp> Apps(IEnumerable<Wire> all, Func<string, Maker>? made = null) => all.GroupBy(w => w.Path.Length > 0 ? w.Path.ToLowerInvariant() : w.App)
        .Select(g => new WireApp { Name = g.First().App, Path = g.First().Path, By = made != null && g.First().Path.Length > 0 ? made(g.First().Path) : new("unknown"), Wires = g.OrderBy(w => w.To, StringComparer.Ordinal).ThenBy(w => w.Port).ToList() })
        .OrderByDescending(a => a.Wires.Count).ThenBy(a => a.Name, StringComparer.OrdinalIgnoreCase).ToList();
    public static string Headline(List<WireApp> apps)
    {
        if (apps.Count == 0) return "Nothing is connected right now.";
        return $"{N(apps.Count, "app is", "apps are")} connected to {N(apps.SelectMany(a => a.Wires).Select(w => w.To).Distinct().Count(), "place")}.";
    }
    /// Its name when this computer knows it, else the address.
    public static string Place(Wire w, IReadOnlyDictionary<string, string> names) => names.TryGetValue(w.To, out var n) && n.Length > 0 ? n : w.To;
    public static string Whose(string ip) => Nets.Near(ip) ? "your network" : Nets.Who(ip) is { Length: > 0 } who ? $"{who}'s network" : "";
    /// Under the place: the address (when the place is a name), whose it is, and what the port is for.
    public static string About(Wire w, IReadOnlyDictionary<string, string> names)
    {
        var p = new List<string>(); if (Place(w, names) != w.To) p.Add(w.To); if (Whose(w.To) is { Length: > 0 } o) p.Add(p.Count == 0 ? char.ToUpperInvariant(o[0]) + o[1..] : o);
        var what = XRaySay.Port(w.Port); p.Add((p.Count == 0 ? "Port " : "port ") + w.Port + (what.Length > 0 ? $" ({what})" : "") + (w.Udp ? ", UDP" : "")); if (w.In) p.Add("they connected to this computer"); return string.Join(", ", p);
    }
    /// Facts worth a second look, the most telling first. Not a verdict.
    public static List<string> Notes(List<WireApp> apps)
    {
        var l = new List<string>(); string Some(IEnumerable<string> x) { var d = x.Distinct().ToList(); return string.Join(", ", d.Take(3)) + (d.Count > 3 ? $", and {d.Count - 3} more" : ""); }
        foreach (var a in apps) { var c = a.Wires.Where(w => w.In && !Nets.Near(w.To)).ToList(); if (c.Count > 0) l.Add($"{Some(c.Select(w => w.To))}, outside your network, connected to {a.Name} on this computer (port {string.Join(", ", c.Select(w => w.Port).Distinct().Order().Take(4))})."); }
        foreach (var a in apps)
        {
            var far = a.Wires.Where(w => !Nets.Near(w.To)).Select(w => w.To).Distinct().Count(); if (far == 0) continue;
            if (a.By.Kind == "broken") l.Add($"{a.Name} was changed after it was signed, and it's connected to {N(far, "place")} outside your network.");
            else if (XRaySay.Odd(a.Path)) l.Add($"{a.Name} runs from a folder where programs don't usually live, and it's connected to {N(far, "place")} outside your network.");
            else if (a.By.Kind == "unsigned") l.Add($"Nobody signed {a.Name}, and it's connected to {N(far, "place")} outside your network.");
        }
        foreach (var a in apps) { var c = a.Wires.Where(w => !w.In && !Nets.Near(w.To) && w.Port is 21 or 23 or 110 or 143 or 1883 or 5900 && !Nets.Near(w.To)).ToList(); if (c.Count > 0) l.Add($"{a.Name} is talking to {Some(c.Select(w => w.To))} on port {c[0].Port}, which usually has no encryption."); }
        var web = apps.Where(a => a.Wires.Any(w => !w.In && w.Port == 80 && !Nets.Near(w.To))).Select(a => a.Name).ToList();
        if (web.Count > 0) l.Add($"{Some(web)} {(web.Distinct().Count() == 1 ? "is" : "are")} using the web without encryption (port 80). Some of that is normal, like checking certificates."); return l;
    }
    /// By place: every address grouped under its name's last two parts, or whose network it's in, or itself.
    public static List<(string place, List<string> apps, int count)> Places(List<WireApp> apps, IReadOnlyDictionary<string, string> names) => apps.SelectMany(a => a.Wires.Select(w => (a.Name, spot: Spot(w, names)))).GroupBy(x => x.spot, StringComparer.OrdinalIgnoreCase)
        .Select(g => (g.Key, g.Select(x => x.Name).Distinct().Order(StringComparer.OrdinalIgnoreCase).ToList(), g.Count())).OrderByDescending(x => x.Item3).ThenBy(x => x.Key, StringComparer.OrdinalIgnoreCase).ToList();
    static readonly HashSet<string> Pairs = new(StringComparer.OrdinalIgnoreCase) { "co", "com", "net", "org", "gov", "ac", "edu" };
    static string Spot(Wire w, IReadOnlyDictionary<string, string> names)
    {
        if (Nets.Near(w.To)) return names.TryGetValue(w.To, out var h) && h.Length > 0 ? h : w.To;
        if (names.TryGetValue(w.To, out var n) && n.Contains('.')) { var p = n.TrimEnd('.').Split('.'); return string.Join(".", p.TakeLast(p.Length > 2 && p[^1].Length == 2 && Pairs.Contains(p[^2]) ? 3 : 2)); }
        return Nets.Who(w.To) is { Length: > 0 } who ? $"{who}'s network" : w.To;
    }
    public static string Text(List<WireApp> apps, IReadOnlyDictionary<string, string> names) => string.Join("\n", apps.SelectMany(a => a.Wires.Select(w => $"{a.Name} ({w.Pid})\t{(w.In ? "from" : "to")} {Place(w, names)}\t{w.To}:{w.Port}\t{w.State}")));
}

/// What turned up since the page was opened, and how long each has been there. Pure.
public sealed class WireWatch
{
    readonly Dictionary<string, double> since = new(); readonly HashSet<string> known = new(); bool begun;
    /// New meetings: an app and a place that weren't together before. The newest first.
    public List<Arrival> New { get; } = new();
    public void Take(IReadOnlyCollection<Wire> now, double t)
    {
        var here = now.Select(w => w.Key).ToHashSet(); foreach (var gone in since.Keys.Where(k => !here.Contains(k)).ToList()) since.Remove(gone);
        foreach (var w in now) { since.TryAdd(w.Key, begun ? t : 0); if (known.Add($"{w.App} {w.To} {w.In}") && begun) New.Insert(0, new(t, w.App, w.To, w.Port, w.In)); }
        if (New.Count > 50) New.RemoveRange(50, New.Count - 50); if (known.Count > 20000) known.Clear(); begun = true;
    }
    /// 0: it was there before the page was opened.
    public double Since(Wire w) => since.GetValueOrDefault(w.Key);
}

public static class WireReader
{
    static readonly Dictionary<string, string> names = new(); static DateTime named; static readonly object gate = new();
    /// Off the window's thread. Windows doesn't say where UDP goes, so only TCP.
    public static List<Wire> Read()
    {
        if (!OperatingSystem.IsWindows()) return new();
        var open = Tcp.Listeners().Select(c => c.Local.Port).ToHashSet(); var o = new List<Wire>();
        foreach (var c in Tcp.Connections())
        {
            if (c.State is not (3 or 4 or 5 or 6 or 7 or 8 or 9 or 10) || c.Pid <= 0) continue;
            var r = c.Remote.IsIPv4MappedToIPv6 ? c.Remote.MapToIPv4() : c.Remote; if (IPAddress.IsLoopback(r) || r.Equals(IPAddress.Any) || r.Equals(IPAddress.IPv6Any) || r.Equals(c.Local.Address)) continue;
            var into = open.Contains(c.Local.Port); o.Add(new(c.Pid, Tcp.ProcessName(c.Pid), Tcp.ProcessPath(c.Pid) ?? "", r.ToString(), into ? c.Local.Port : c.RemotePort, c.State == 5 ? "connected" : c.State < 5 ? "connecting" : "closing", into));
        }
        return o;
    }

    /// Names this computer already looked up, from Windows' own list. Nothing goes out.
    public static IReadOnlyDictionary<string, string> Names()
    {
        lock (gate)
        {
            if (OperatingSystem.IsWindows() && DateTime.UtcNow - named > TimeSpan.FromSeconds(10)) { named = DateTime.UtcNow; try { foreach (var (ip, name) in Cache()) names[ip] = name; } catch (Exception e) when (e is System.ComponentModel.Win32Exception or IOException or AggregateException) { } if (names.Count > 20000) names.Clear(); }
            return new Dictionary<string, string>(names);
        }
    }
    /// Asks this computer's own DNS server for the names of these addresses. Only when somebody presses the button.
    public static async Task Ask(IEnumerable<string> ips)
    {
        using var slots = new SemaphoreSlim(16);
        await Task.WhenAll(ips.Distinct().Take(300).Select(async ip =>
        {
            await slots.WaitAsync(); try { var n = (await Dns.GetHostEntryAsync(ip).WaitAsync(TimeSpan.FromSeconds(4))).HostName.TrimEnd('.'); if (n.Length > 0 && n != ip) lock (gate) names.TryAdd(ip, n); } catch (Exception e) when (e is SocketException or TimeoutException or ArgumentException) { } finally { slots.Release(); }
        }));
    }

    /// Windows' own list of names it looked up lately. ipconfig prints all of it; asking for them one by one, or through WMI, leaves most out.
    static List<(string ip, string name)> Cache()
    {
        using var p = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "ipconfig.exe"), "/displaydns") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true });
        if (p == null) return new(); var read = p.StandardOutput.ReadToEndAsync(); if (!read.Wait(5000)) { try { p.Kill(); } catch (InvalidOperationException) { } return new(); }
        return Cached(read.Result);
    }
    /// Each name is a line with a line of dashes under it, then its records, "words . . . : value". Only the addresses are read, so the words
    /// can be in any language.
    public static List<(string ip, string name)> Cached(string text)
    {
        var o = new List<(string, string)>(); string name = "", last = "";
        foreach (var raw in text.Split('\n'))
        {
            var l = raw.Trim(); if (l.Length > 5 && l.All(c => c == '-')) { name = last; continue; } last = l;
            var i = l.IndexOf(" : ", StringComparison.Ordinal); if (i < 0 || !name.Contains('.')) continue; var v = l[(i + 3)..].Trim();
            if ((v.Count(c => c == '.') == 3 || v.Contains(':')) && IPAddress.TryParse(v, out var a)) o.Add((a.ToString(), name));
        }
        return o;
    }
}
