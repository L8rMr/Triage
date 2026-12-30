using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
using Triage.Exposure;
using Triage.XRay;

namespace Triage.App;

/// Exposure Map: what on this PC others can reach, from where, and the two walls in between.
public sealed class ExposurePage : PageBase
{
    readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(4) };
    Exposed? now; RouterSays router = RouterSays.No; List<string> notes = new(); List<(string rule, string path)> blocked = new(); bool reading, asking, all; string shown = ""; Live? list;
    public ExposurePage(Shell s) : base(s)
    {
        clock.Tick += (_, _) => Read(); Loaded += (_, _) => { if (Demo.On) { now = ExposureDemo.Now; router = now.Router; notes = ExposeSay.Notes(now, "PC"); blocked = new() { ("Triage: Old Game", @"C:\Games\Old\old.exe") }; Render(); } else { clock.Start(); Read(); Ask(); } }; Unloaded += (_, _) => clock.Stop();
    }
    void Read()
    {
        if (reading || !Shell.IsVisible || Shell.WindowState == WindowState.Minimized) return; reading = true; var r = router;
        Task.Run(() => { var x = ExposeReader.Read(r); return (x, n: ExposeSay.Notes(x, "PC", d => XRayer.Made(d.Ear.Path)), b: ExposeReader.Blocked()); }).ContinueWith(t =>
        {
            reading = false; if (!t.IsCompletedSuccessfully) return; var first = now == null; (now, notes, blocked) = t.Result; if (r != router) { Read(); return; }
            // nothing changed: leave the page alone, so a click or a selection isn't lost
            if (first) Render(); else if (Sign() != shown) RenderKeepingScroll();
        }, TaskScheduler.FromCurrentSynchronizationContext());
    }
    /// The router is on your own network, and it can take a few seconds.
    void Ask() { if (Demo.On || asking) return; asking = true; if (now != null) RenderKeepingScroll(); RouterDoors.Ask().ContinueWith(t => { asking = false; if (t.IsCompletedSuccessfully) router = t.Result; if (now != null) RenderKeepingScroll(); Read(); }, TaskScheduler.FromCurrentSynchronizationContext()); }
    string Sign() => now == null ? "" : ExposeSay.Text(now) + string.Join("\n", notes) + string.Join("\n", blocked) + now.Wall + now.Network + asking + all;
    void Do(string arguments, string done) => Task.Run(() => ExposeReader.Netsh(arguments)).ContinueWith(t => { Shell.Toast(t.IsCompletedSuccessfully ? t.Result ?? done : "That didn't work. Try again."); Read(); }, TaskScheduler.FromCurrentSynchronizationContext());

    protected override UIElement Build()
    {
        if (now is not { } x) return ToolPages.Page("exposure", "Looking at what others can reach.", null, null, new UIElement?[] { Ui.Waiting("Reading what's waiting for a call, and the firewall") });
        shown = Sign(); list = new Live(() => Body(x), 0, false); return ToolPages.Page("exposure", ExposeSay.Headline(x, "PC"), null, Ui.Btn(asking ? "Asking Your Router" : "Check Again", () => { Ask(); Read(); }), new UIElement?[] { list });
    }

    UIElement Body(Exposed x)
    {
        var v = new StackPanel(); v.Children.Add(Map(x));
        if (notes.Count > 0) v.Children.Add(Ui.Section("Worth a look", "Facts, not a verdict. Plenty of these are on purpose.", Ui.Rows(notes.Take(10).Select(n => (UIElement?)WiresPage.Warning(n)))));
        var world = x.In(Zone.World).Select(d => (UIElement?)Row(x, d)).Concat(x.Tunnels.Select(t => (UIElement?)Ui.Setting(t.Name, t.What, t.Pid > 4 && !t.Ours ? Look_(t.Pid) : null))).Concat(x.Router.Holes.Where(h => h.On && x.Me.All.Contains(h.To) && !x.Doors.Any(d => d.From == Zone.World && d.Outside == h.Outside && d.Ear.Udp == h.Udp)).Select(h => (UIElement?)Ui.Setting(h.About.Length > 0 ? h.About : $"Port {h.Outside}", $"Your router sends port {h.Outside}{(h.Udp ? " (UDP)" : "")} to port {h.Inside} here, and nothing gets it now.", Close(h)))).ToList();
        v.Children.Add(world.Count > 0 ? Ui.Section("From the internet", "Anybody, anywhere, who finds the address.", Ui.Rows(world)) : Ui.Section("From the internet", null, Ui.Rows(Ui.Setting("Nothing", x.Router.Answered ? "Neither your router nor a program on this PC lets anybody in." : "Nothing on this PC lets anybody in, and your router didn't say.", null))));
        var home = x.In(Zone.Home).ToList(); v.Children.Add(Ui.Section("From your network", "Anything on the same Wi-Fi or cable: phones, TVs, guests.", Ui.Rows(home.Count > 0 ? home.Select(d => (UIElement?)Row(x, d)) : new UIElement?[] { Ui.Setting("Nothing", "No program answers other devices.", null) })));
        var here = x.In(Zone.Here).ToList(); if (here.Count > 0) v.Children.Add(Ui.Section("Only this PC", "Waiting for a call, but nobody else gets through.", all ? Ui.Rows(here.Select(d => (UIElement?)Row(x, d))) : Ui.Rows(Ui.Setting($"{here.Count:N0} program{(here.Count == 1 ? "" : "s")}", string.Join(", ", here.Select(d => d.Name).Distinct().Take(5)) + (here.Select(d => d.Name).Distinct().Count() > 5 ? ", and more" : ""), Ui.Btn("Show", () => { all = true; RenderKeepingScroll(); })))));
        var walls = new List<UIElement?>
        {
            Ui.Setting("Your router", asking && !x.Router.Asked ? "Asking it now." : ExposeSay.Router(x, "PC") + (x.Router.Address.Length > 0 ? $" Its address on the outside is {x.Router.Address}." : ""), null),
            Ui.Setting("Windows' firewall", (x.Wall switch { "off" => "Off.", "shut" => "On, and set to turn everybody away.", _ => "On." }) + (x.Network.Length > 0 ? $" This network: {x.Network}." : ""), Ui.Btn("Open", () => Open("windowsdefender://network"))),
        };
        if (ExposeSay.Long(x.Me)) walls.Add(Ui.Setting("An address of its own", "This PC also has a long internet address (IPv6). Most routers keep strangers off it, and Triage can't tell from in here whether yours does.", null));
        foreach (var (rule, path) in blocked) walls.Add(Ui.Setting(rule[Firewall.Mark.Length..], $"You blocked it. {path}", Ui.Btn("Unblock", () => { if (Firewall.AllowWith(rule, path) is { } a && !Demo.On) Do(a, "Unblocked."); })));
        v.Children.Add(Ui.Section("What's in between", null, Ui.Rows(walls)));
        v.Children.Add(Ui.Section("About this map", "It comes from Windows, its firewall, and your own router, so nothing leaves your network. It can't see another company's firewall, or ports you forwarded by hand if the router keeps them to itself.", Ui.H(8, Ui.Btn("Copy All", () => { ClipboardStore.Shared.CopyText(ExposeSay.Text(x)); Shell.Toast("Copied."); }), Ui.Btn("Servers and Ports", () => Shell.Go("tool:ports"))).Also(e => e.HorizontalAlignment = HorizontalAlignment.Left)));
        return v;
    }

    FrameworkElement Look_(int pid) => Ui.Btn("X-Ray", () => { if (!Demo.On) XRayPage.Open(Shell, pid); });
    UIElement Close(Hole h) => Ui.Btn("Close", () =>
    {
        if (!Ui.Confirm($"Close port {h.Outside} at your router?", $"Your router stops sending it {(h.About.Length > 0 ? $"to {h.About} " : "")}here. Whoever uses it from outside, like a game or a server, loses it. The program that opened it can ask for it again.", "Close It", "Exposure Map") || Demo.On) return;
        RouterDoors.Close(h).ContinueWith(t => { Shell.Toast(t.IsCompletedSuccessfully && t.Result ? $"Port {h.Outside} is closed." : "The router didn't close it. You can do it in the router's own app."); Ask(); }, TaskScheduler.FromCurrentSynchronizationContext());
    });
    static void Open(string what) { if (!Demo.On) Platform.Open(what); }

    UIElement Row(Exposed x, Door d)
    {
        var b = new List<UIElement>(); var settings = d.Ear.Port switch { 3389 => "ms-settings:remotedesktop", 445 or 139 or 5357 or 5358 => "ms-settings:network-advancedsettings", _ => "" };
        if (d.From == Zone.World && !d.Ours && x.Router.Holes.FirstOrDefault(h => h.On && h.Outside == d.Outside && h.Udp == d.Ear.Udp && x.Me.All.Contains(h.To)) is { } hole) b.Add(Close(hole));
        if (d.From != Zone.Here && d.System && settings.Length > 0) b.Add(Ui.Btn("Settings", () => Open(settings)));
        else if (d.From != Zone.Here && !d.Ours && !d.System && d.Hint.Length == 0 && x.Wall != "off" && Firewall.BlockWith(d.Ear.App, d.Ear.Path) is { } a) b.Add(Ui.Btn("Block", () => { if (Ui.Confirm($"Keep other devices away from {d.Name}?", "It keeps working on this PC. Nothing else on your network, or outside, gets through to it, on any port. You can unblock it here. Windows asks for permission.", "Block It", "Exposure Map") && !Demo.On) Do(a, $"{d.Name} only answers this PC now."); }));
        if (d.Ear.Pid > 4 && !d.Ours) b.Add(Look_(d.Ear.Pid));
        return Ui.Setting(d.Name, ExposeSay.About(d), b.Count == 0 ? null : Ui.H(8, b.ToArray()));
    }

    // MARK: The map

    /// The internet, your network, and this PC, left to right, with the two walls between them. Each program stands where it can be reached from.
    static UIElement Map(Exposed x)
    {
        var g = new Grid(); foreach (var w in new[] { new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(1, GridUnitType.Star) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(UIElement e, int c) { Grid.SetColumn(e, c); g.Children.Add(e); }
        var world = x.In(Zone.World).Where(d => !d.Ours).Select(d => d.Name).Concat(x.Tunnels.Where(t => !t.Ours).Select(t => t.Name)).Distinct().ToList(); var phones = x.In(Zone.World).Any(d => d.Ours) || x.Tunnels.Any(t => t.Ours);
        Put(Place("The internet", world, world.Count > 0 ? Look.Warn : Look.Text, phones ? "Your phones, with Triage" : ""), 0); var holes = x.Router.Holes.Where(h => h.On && x.Me.All.Contains(h.To)).ToList();
        // a port Triage opened for your phones is no reason to worry
        Put(Between("Router", x.Router.Answered ? holes.Count > 0 ? "open" : "closed" : "didn't say", x.Router.Answered, holes.Count > 0, holes.Any(h => !x.In(Zone.World).Any(d => d.Ours && d.Outside == h.Outside && d.Ear.Udp == h.Udp))), 1);
        Put(Place("Your network", x.In(Zone.Home).Where(d => !d.Ours).Select(d => d.Name).Distinct().ToList(), Look.Text), 2); Put(Between("Firewall", x.Wall == "off" ? "off" : "on", x.Wall != "off", x.Wall == "off", x.Wall == "off"), 3);
        Put(Place("Only this PC", x.In(Zone.Here).Select(d => d.Name).Distinct().ToList(), Look.Secondary), 4);
        return Ui.Card(g, 18).Also(c => c.Margin = new Thickness(0, 0, 0, 4));
    }
    static UIElement Place(string title, List<string> names, Brush ink, string also = "")
    {
        var v = new StackPanel { Margin = new Thickness(6, 0, 6, 0) }; v.Children.Add(Ui.T(title, 13, color: Look.Secondary)); v.Children.Add(Ui.T(names.Count.ToString("N0"), 30, FontWeights.SemiBold, ink).Also(t => t.Margin = new Thickness(0, 2, 0, 6)));
        foreach (var n in names.Take(names.Count > 5 ? 4 : 5)) v.Children.Add(Ui.T(n, 12)); if (names.Count > 5) v.Children.Add(Ui.T($"and {names.Count - 4:N0} more", 12, color: Look.Secondary));
        if (also.Length > 0) v.Children.Add(Ui.T(also, 12, color: Look.Secondary, wrap: true));
        System.Windows.Automation.AutomationProperties.SetName(v, $"{title}: {(names.Count == 0 ? "nothing" : string.Join(", ", names))}{(also.Length > 0 ? ". " + also : "")}"); return v;
    }
    /// A wall. A gap in it when it lets something through.
    static UIElement Between(string name, string state, bool sure, bool gap, bool warn)
    {
        var ink = warn ? Look.Warn : sure ? Look.Good : Look.Secondary; var v = new DockPanel { Width = 84, MinHeight = 118, Margin = new Thickness(4, 0, 14, 0) }; var words = new StackPanel(); DockPanel.SetDock(words, Dock.Bottom);
        words.Children.Add(Ui.T(name, 12, FontWeights.SemiBold).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)); words.Children.Add(Ui.T(state, 11, color: Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)); v.Children.Add(words);
        var line = new Grid { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 6) }; line.RowDefinitions.Add(new()); line.RowDefinitions.Add(new RowDefinition { Height = new GridLength(gap ? 22 : 0) }); line.RowDefinitions.Add(new());
        foreach (var r in new[] { 0, 2 }) { var bar = new Rectangle { Width = 4, Fill = ink, Opacity = sure ? 1 : 0.45 }; Grid.SetRow(bar, r); line.Children.Add(bar); } v.Children.Add(line); return v;
    }
}

/// The made-up story in the pictures.
static class ExposureDemo
{
    public static Exposed Now
    {
        get
        {
            const string P = @"C:\Program Files\"; var me = new Mine(new[] { "192.168.1.20" }, Array.Empty<string>()); var mc = new Hole(25565, 25565, "192.168.1.20", false, "Minecraft"); var old = new Hole(32400, 32400, "192.168.1.20", false, "Media server");
            Door D(int port, Zone z, string app, string path, string why, string box = "", bool system = false, int outside = 0, int pid = 4410) => ExposeSay.Named(new(new(pid, app, path, port, new[] { "0.0.0.0" }), z, why, outside), box, system, false, "Shared: Family Photos.");
            return new Exposed
            {
                Me = me, Wall = "on", Network = "Home (private)", Router = new(true, true, "203.0.113.24", new[] { mc, old }), Tunnels = new() { new("Triage", "Lets the phones you paired in from anywhere, encrypted from end to end.", 1, true) },
                Doors = new()
                {
                    D(25565, Zone.World, "java", P + @"Java\bin\java.exe", "Your router sends port 25565 here.", outside: 25565), D(445, Zone.Home, "Windows", "System", "A firewall rule lets your network in.", system: true, pid: 4), D(3000, Zone.Home, "node", P + @"nodejs\node.exe", "A firewall rule lets others in."), D(6379, Zone.Home, "com.docker.backend", P + @"Docker\Docker\resources\com.docker.backend.exe", "A firewall rule lets others in.", "redis"), D(8096, Zone.Home, "Jellyfin", P + @"Jellyfin\Server\jellyfin.exe", "A firewall rule lets others in."),
                    D(135, Zone.Here, "Host Process for Windows Services", @"C:\Windows\System32\svchost.exe", "Windows' firewall turns everybody else away.", system: true), D(5432, Zone.Here, "PostgreSQL Server", P + @"PostgreSQL\bin\postgres.exe", "It only answers programs on this computer."), D(27060, Zone.Here, "Steam", P + @"Steam\steam.exe", "It only answers programs on this computer."),
                },
            };
        }
    }
}
