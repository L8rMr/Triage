using Triage.Remote;
using Triage.XRay;

namespace Triage.Exposure;

/// The same map for the phones and the AI apps, as a report. Blocking a program needs a Yes at the PC, so from a phone only the router's ports can be closed.
public static class ExposureReport
{
    static readonly object gate = new(); static (DateTime at, RouterSays says) router = (default, RouterSays.No);
    public static Report Make()
    {
        RouterSays r; lock (gate) { if (DateTime.UtcNow - router.at > TimeSpan.FromSeconds(30)) router = (DateTime.UtcNow, RouterDoors.Ask().GetAwaiter().GetResult()); r = router.says; }
        var x = ExposeReader.Read(r); return Of(x, ExposeSay.Notes(x, "PC", d => XRayer.Made(d.Ear.Path)), "PC");
    }
    public static Report Of(Exposed x, List<string> notes, string pc)
    {
        static RAct Close(Hole h) => new($"close:{(h.Udp ? "udp" : "tcp")}:{h.Outside}", "Close", $"Close port {h.Outside} at your router? Whoever uses it from outside, like a game or a server, loses it.", true);
        var mine = x.Router.Holes.Where(h => h.On && x.Me.All.Contains(h.To)).ToList(); var world = x.In(Zone.World).ToList(); var home = x.In(Zone.Home).ToList(); var strangers = world.Any(d => !d.Ours) || x.Tunnels.Any(t => !t.Ours); Hole? At(Door d) => mine.FirstOrDefault(h => h.Outside == d.Outside && h.Udp == d.Ear.Udp);
        var rows = world.Select((d, i) => new RRow($"w{i}", d.Name, ExposeSay.About(d), Tone: d.Ours ? "plain" : "warn", Act: !d.Ours && At(d) is { } h ? Close(h) : null)).Concat(x.Tunnels.Select((t, i) => new RRow($"t{i}", t.Name, t.What, Tone: t.Ours ? "plain" : "warn")))
            .Concat(mine.Where(h => !world.Any(d => d.Outside == h.Outside && d.Ear.Udp == h.Udp)).Select((h, i) => new RRow($"r{i}", h.About.Length > 0 ? h.About : $"Port {h.Outside}", $"Your router sends port {h.Outside}{(h.Udp ? " (UDP)" : "")} here, and nothing gets it now.", Act: Close(h)))).ToList();
        if (rows.Count == 0) rows.Add(new("none", "Nothing", x.Router.Answered ? "Neither your router nor a program lets anybody in." : "No program lets anybody in, and your router didn't say."));
        var r = new Report { Headline = ExposeSay.Headline(x, pc), Tone = strangers ? "warn" : "ok" };
        if (notes.Count > 0) r.Sections.Add(new("Worth a look", notes.Take(10).Select((n, i) => new RRow($"n{i}", n, Tone: "warn")).ToList(), "Facts, not a verdict. Plenty of these are on purpose."));
        r.Sections.Add(new("From the internet", rows)); r.Sections.Add(new("From your network", home.Count > 0 ? home.Select((d, i) => new RRow($"h{i}", d.Name, ExposeSay.About(d))).ToList() : new() { new("alone", "Nothing", "No program answers other devices.") }, "Anything on the same Wi-Fi or cable: phones, TVs, guests."));
        var names = x.In(Zone.Here).Where(d => !d.Ours).Select(d => d.Name).Distinct().ToList(); if (names.Count > 0) r.Sections.Add(new("Only the computer itself", new() { new("here", $"{names.Count} program{(names.Count == 1 ? "" : "s")}", string.Join(", ", names.Take(6)) + (names.Count > 6 ? ", and more" : "")) }));
        r.Sections.Add(new("What's in between", new() { new("router", "Router", ExposeSay.Router(x, pc)), new("wall", "Firewall", x.Network, x.Wall switch { "off" => "Off", "shut" => "Lets nobody in", "on" => "On", _ => "" }, Tone: x.Wall == "off" ? "warn" : "plain") }, "To block a program, use Exposure Map on the computer."));
        return r;
    }
    /// "close:tcp:25565", and only if the router really sends that port here.
    public static string Act(string id)
    {
        var p = id.Split(':'); var now = RouterDoors.Ask().GetAwaiter().GetResult(); var me = ExposeReader.Addresses();
        if (p.Length != 3 || p[0] != "close" || !int.TryParse(p[2], out var port) || now.Holes.FirstOrDefault(h => h.Outside == port && h.Udp == (p[1] == "udp") && me.All.Contains(h.To)) is not { } hole) throw new RemoteError("That port isn't open any more");
        if (!RouterDoors.Close(hole).GetAwaiter().GetResult()) throw new RemoteError("The router didn't close it. You can do it in the router's own app."); lock (gate) router.at = default; return $"Port {port} is closed";
    }
}
