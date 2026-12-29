using System.Net;
using System.Net.Sockets;
using Triage.Wires;
using Triage.XRay;

/// Live Connections: whose network, the words, what's new, and (on Windows) a real connection. The Mac has the same cases (WiresCheck.swift).
static class WireTests
{
    public static int Run()
    {
        var bad = 0; void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} connections: {what}"); if (!ok) bad++; }
        foreach (var (ip, who) in new[] { ("17.57.144.10", "Apple"), ("142.250.80.46", "Google"), ("20.189.173.1", "Microsoft"), ("52.20.1.1", "Amazon"), ("52.97.1.1", "Microsoft"), ("104.16.24.34", "Cloudflare"), ("104.64.1.1", "Akamai"), ("140.82.112.22", "GitHub"), ("160.79.104.10", "Anthropic"), ("2606:4700::1111", "Cloudflare"), ("::ffff:17.1.1.1", "Apple"), ("203.0.113.9", ""), ("nonsense", "") }) Check(Nets.Who(ip) == who, $"{ip} is {(who.Length > 0 ? who : "nobody Triage knows")}");
        foreach (var ip in new[] { "192.168.1.20", "10.1.2.3", "172.31.0.1", "100.101.1.1", "fe80::1%4", "fd7a:115c:a1e0::1" }) Check(Nets.Near(ip), ip + " is your own network"); Check(!Nets.Near("172.32.0.1") && !Nets.Near("11.0.0.1") && !Nets.Near("2606:4700::1"), "and these aren't");
        Wire W(string app, string to, int port = 443, string path = "", bool into = false, int pid = 5) => new(pid, app, path, to, port, "connected", into);
        Dictionary<string, string> none = new(), names = new() { ["140.82.112.22"] = "api.github.com", ["203.0.113.9"] = "www.shop.co.uk", ["192.168.1.20"] = "nas" };
        Check(WireSay.Headline(new()) == "Nothing is connected right now." && WireSay.Headline(WireSay.Apps(new[] { W("A", "1.1.1.1") })) == "1 app is connected to 1 place." && WireSay.Headline(WireSay.Apps(new[] { W("A", "1.1.1.1"), W("A", "1.1.1.1", 80), W("B", "8.8.8.8") })) == "2 apps are connected to 2 places.", "how much");
        Check(WireSay.About(W("A", "140.82.112.22"), names) == "140.82.112.22, GitHub's network, port 443 (secure web)" && WireSay.About(W("A", "17.1.1.1", 993), none) == "Apple's network, port 993 (mail)" && WireSay.About(W("A", "203.0.113.9", 9999), none) == "Port 9999", "about one: " + WireSay.About(W("A", "17.1.1.1", 993), none));
        List<string> Notes(Wire w, string by = "signed") => WireSay.Notes(WireSay.Apps(new[] { w }, _ => new(by, "Someone")));
        Check(Notes(W("A", "17.1.1.1", path: @"C:\a\a.exe")).Count == 0, "nothing to say about an ordinary one"); Check(Notes(W("A", "203.0.113.9", 3389, into: true)).Single().Contains("outside your network, connected to A"), "somebody outside came in"); Check(Notes(W("A", "192.168.1.9", 445, into: true)).Count == 0, "somebody at home didn't");
        Check(Notes(W("A", "203.0.113.9", path: @"C:\a\a.exe"), "unsigned").Single().StartsWith("Nobody signed A") && Notes(W("A", "192.168.1.9", path: @"C:\a\a.exe"), "unsigned").Count == 0 && Notes(W("A", "203.0.113.9", path: @"C:\a\a.exe"), "broken").Single().Contains("changed after"), "nobody signed it");
        Check(Notes(W("A", "203.0.113.9", path: @"C:\Users\Al\AppData\Local\Temp\a.exe")).Single().Contains("don't usually live"), "from a temporary folder"); Check(Notes(W("A", "203.0.113.9", 23)).Single().Contains("no encryption") && Notes(W("A", "203.0.113.9", 80)).Single().Contains("port 80") && Notes(W("A", "192.168.1.1", 80)).Count == 0, "without encryption");
        var places = WireSay.Places(WireSay.Apps(new[] { W("A", "140.82.112.22"), W("B", "140.82.112.22"), W("A", "203.0.113.9"), W("A", "17.1.1.1"), W("A", "192.168.1.20") }), names); Check(places[0].place == "github.com" && places[0].apps.SequenceEqual(new[] { "A", "B" }) && places.Any(p => p.place == "shop.co.uk") && places.Any(p => p.place == "Apple's network") && places.Any(p => p.place == "nas"), "by place: " + string.Join(", ", places.Select(p => p.place)));
        var watch = new WireWatch(); var one = W("A", "1.1.1.1"); watch.Take(new[] { one }, 100); Check(watch.New.Count == 0 && watch.Since(one) == 0, "what was there already isn't new"); var two = W("A", "8.8.8.8"); watch.Take(new[] { one, two }, 110); Check(watch.New.Single() == new Arrival(110, "A", "8.8.8.8", 443, false) && watch.Since(two) == 110, "a new one is");
        watch.Take(new[] { one }, 120); watch.Take(new[] { one, two }, 130); Check(watch.New.Count == 1 && watch.Since(two) == 130, "one that comes back isn't new again"); Check(WireSay.Text(WireSay.Apps(new[] { one }), none) == "A (5)\tto 1.1.1.1\t1.1.1.1:443\tconnected", "as text");
        if (!OperatingSystem.IsWindows()) { Check(WireReader.Read().Count == 0, "nothing to read here"); Console.WriteLine(bad == 0 ? "connections: all good" : $"connections: {bad} bad"); return bad; }

        using var c = new TcpClient(); c.Connect("github.com", 443); var to = ((IPEndPoint)c.Client.RemoteEndPoint!).Address; to = to.IsIPv4MappedToIPv6 ? to.MapToIPv4() : to; var clock = System.Diagnostics.Stopwatch.StartNew(); var real = WireReader.Read(); Console.WriteLine($"     {real.Count} in {clock.ElapsedMilliseconds} ms; {string.Join(" | ", real.Take(6).Select(w => $"{w.App} {w.To}:{w.Port} {w.State}"))}");
        Check(real.Any(w => w.Pid == Environment.ProcessId && w.To == to.ToString() && w.Port == 443 && !w.In && w.State == "connected" && w.Path.Length > 0), "this test, connected to GitHub"); Check(real.All(w => !IPAddress.IsLoopback(IPAddress.Parse(w.To))), "nothing that stays inside this PC");
        clock.Restart(); var known = WireReader.Names(); Console.WriteLine($"     {known.Count} names in {clock.ElapsedMilliseconds} ms; {string.Join(" | ", known.Take(6).Select(k => k.Key + " " + k.Value))}"); Check(known.TryGetValue(to.ToString(), out var n) && n.EndsWith("github.com", StringComparison.OrdinalIgnoreCase), "and Windows knew the name already: " + n);
        var listen = new TcpListener(IPAddress.Any, 0); listen.Start(); var port = ((IPEndPoint)listen.LocalEndpoint).Port; Check(WireReader.Read().All(w => w.Port != port), "waiting for somebody isn't a connection"); listen.Stop();
        WireReader.Ask(new[] { "8.8.8.8" }).Wait(); Console.WriteLine("     8.8.8.8 is " + WireReader.Names().GetValueOrDefault("8.8.8.8", "?")); Console.WriteLine(bad == 0 ? "connections: all good" : $"connections: {bad} bad"); return bad;
    }
}
