using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Heart: a bedside monitor for the whole PC, what's raising it, a diagnosis, fixes, five channels, then the hardware.
public sealed class HeartPage : PageBase
{
    readonly PulseLine trace = new(60, Colors.LimeGreen, grid: true) { Height = 130 };

    public HeartPage(Shell s) : base(s)
    {
        Loaded += (_, _) => Monitor.LiveApps = true;
        Unloaded += (_, _) => Monitor.LiveApps = false;
    }

    static bool DarkInk(Color c) => (Math.Max(c.R, Math.Max(c.G, c.B)) / 255.0) < 0.35;

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(Ui.PageTitle("Heart", "One heartbeat for your whole PC: processor, memory, heat, disk, and battery, read every 1.5 seconds."));
        col.Children.Add(new Live(() =>
        {
            var h = Vitals.Heart;
            if (h == null) return Ui.T("Finding a pulse…", 14, color: Look.Secondary).Also(t => t.Margin = new Thickness(40));
            return Bedside(h).Also(x => x.Margin = new Thickness(0, 18, 0, 0));
        }));
        // the numbers people come for, right under the heartbeat; what to do about them comes after
        col.Children.Add(Ui.Caps("Your PC").Also(t => t.Margin = new Thickness(0, 22, 0, 4)));
        col.Children.Add(Ui.T("Click a card to see what's behind it.", 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(0, 0, 0, 10)));
        col.Children.Add(new Live(Hardware));
        col.Children.Add(new Live(() =>
        {
            var h = Vitals.Heart;
            var s = new StackPanel();
            if (h == null) return s;
            s.Children.Add(Raising().Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            s.Children.Add(Diagnosis(h).Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            var tips = Coach.Suggestions(h, Vitals.Snap, Vitals.Apps, Shell);
            if (tips.Count > 0) s.Children.Add(SuggestionsCard(tips).Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            return s;
        }));
        return Ui.Scroll(col);
    }

    FrameworkElement Bedside(HeartReading h)
    {
        var c = Vitals.HeartColor;
        var dark = DarkInk(c);
        trace.Bpm = Vitals.Bpm; trace.Color = c;
        if (trace.Parent is Panel p) p.Children.Remove(trace);
        var hist = Vitals.BpmHistory;
        var sec = dark ? Look.Secondary : Look.B(0x9AA3AB);
        var left = Ui.V(8,
            Ui.Row(Ui.T("ECG  II", 11, FontWeights.Medium, Look.B(c), mono: true), Ui.T("×1  25 mm/s", 11, color: sec, mono: true)),
            trace,
            Ui.Row(Ui.T("HR, last 90 s", 10, color: sec, mono: true), Ui.T($"{(hist.Count > 0 ? (int)hist.Min() : 0)}–{(hist.Count > 0 ? (int)hist.Max() : 0)}", 10, color: sec, mono: true)),
            new Sparkline(hist, 180, c) { Height = 36 });
        left.Margin = new Thickness(18);
        var right = Ui.V(2,
            Ui.T("HR", 13, FontWeights.Bold, Look.B(c), mono: true),
            Ui.T($"{Math.Round(Vitals.Bpm)}", 76, FontWeights.SemiBold, Look.B(c), mono: true),
            Ui.T("bpm", 12, color: sec, mono: true),
            new Border { Height = 10 },
            Ui.T(h.Status.ToUpperInvariant(), 14, FontWeights.Bold, Look.B(c), mono: true),
            Ui.T($"HEALTH {h.Health}/100", 12, color: sec, mono: true));
        foreach (FrameworkElement x in right.Children) x.HorizontalAlignment = HorizontalAlignment.Right;
        right.Margin = new Thickness(18);
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(220) });
        g.Children.Add(left);
        var div = new Border { Width = 1, Background = dark ? Look.Faint : Look.B(0xFFFFFF, 20) };
        Grid.SetColumn(div, 1); g.Children.Add(div);
        Grid.SetColumn(right, 2); g.Children.Add(right);
        return new Border
        {
            Child = g, CornerRadius = new CornerRadius(16), Background = dark ? Look.Card : Brushes.Black,
            BorderBrush = h.Stress >= 0.85 ? Look.Warn : Look.Stroke, BorderThickness = new Thickness(h.Stress >= 0.85 ? 2 : 1),
        };
    }

    FrameworkElement Raising()
    {
        var total = Math.Max(Vitals.Snap.MemTotal, 1);
        var top = Vitals.Apps.Where(a => !a.IsSystem && !Vitals.IsMe(a)).OrderByDescending(a => a.Cpu / 100 + (double)a.Memory / total).Take(3).ToList();
        var v = Ui.V(8, Ui.Caps("What's raising it"));
        foreach (var app in top)
        {
            var a = app;
            var row = Ui.Card(Ui.Row(
                Ui.H(12, new System.Windows.Controls.Image { Source = Thumbs.Icon(a.ExePath, 48), Width = 28, Height = 28 },
                    Ui.V(2, Ui.T(a.Name, 14, FontWeights.SemiBold),
                        Ui.T($"{Fmt.Pct(a.Cpu)} processor · {Fmt.Mem(a.Memory)} memory · {a.Processes.Count} process{(a.Processes.Count == 1 ? "" : "es")}", 11, color: Look.Secondary))),
                Ui.Btn("Quit", () => { Monitor.Shared.Quit(a); Shell.Toast($"Quit {a.Name} · {Fmt.Mem(a.Memory)} of memory back"); }, small: true)), 12);
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu($"Quit {a.Name}", () => Monitor.Shared.Quit(a)));
            m.Items.Add(Shell.Menu("Show in Apps", () => Shell.Go("apps")));
            row.ContextMenu = m;
            v.Children.Add(row);
        }
        var swap = Vitals.Snap.SwapUsed;
        if (swap > 2_000_000_000)
            v.Children.Add(Ui.Card(Ui.Row(Ui.H(12, Ui.Icon("arrow.triangle.2.circlepath", 18, Look.Heat).Also(i => i.Width = 28),
                Ui.V(2, Ui.T($"Page file is {Fmt.Mem(swap)}", 14, FontWeights.SemiBold), Ui.T("Memory that spilled onto the disk. Only a restart clears it.", 11, color: Look.Secondary))),
                Ui.Btn("Restart settings", () => Platform.Open("ms-settings:windowsupdate-options"), small: true)), 12));
        return v;
    }

    FrameworkElement Diagnosis(HeartReading h)
    {
        var right = h.Driver?.Id switch
        {
            "cpu" or "mem" => Ui.Btn("See apps", () => Shell.Go("apps"), small: true),
            "disk" => Ui.Btn("Free Up Space", () => Shell.Go("clean"), small: true),
            _ => null,
        };
        return Ui.Card(Ui.Row(Ui.H(12, Ui.Icon(h.Driver == null ? "checkmark.seal.fill" : "stethoscope", 20, Vitals.HeartBrush), Ui.T(h.Diagnosis, 14, wrap: true)), right), 14);
    }

    FrameworkElement SuggestionsCard(List<Suggestion> tips)
    {
        var v = Ui.V(10, Ui.Caps("Try this"));
        foreach (var t in tips)
            v.Children.Add(Ui.Row(Ui.H(10, Ui.Icon(t.Symbol, 14, Look.Accent).Also(i => i.Width = 20), Ui.V(2, Ui.T(t.Title, 13, FontWeights.SemiBold), Ui.T(t.Detail, 11, color: Look.Secondary, wrap: true).Also(x => x.MaxWidth = 700))),
                t.ActionLabel != null ? Ui.Btn(t.ActionLabel, () => t.Action?.Invoke(), small: true) : null));
        return Ui.Card(v, 14);
    }

    UIElement Hardware()
    {
        var s = Vitals.Snap;
        var cards = new List<UIElement>
        {
            Clickable(Stat("PROCESSOR", Fmt.Pct(s.Cpu), Platform.Chip + Cause("cpu"), Vitals.Cpu, 100, Look.C(Look.Theme.Cpu)), "cpu"),
            Clickable(Stat("MEMORY", Fmt.Mem(s.MemUsed), $"of {Fmt.Mem(s.MemTotal)} · page file {Fmt.Mem(s.SwapUsed)}" + Cause("mem"), Vitals.Mem, 100, Look.C(Look.Theme.Mem)), "mem"),
            Ui.Card(Ui.V(8, Ui.Caps("Network"),
                Ui.H(18, Ui.T($"↓ {Fmt.Rate(s.NetIn)}", 18, FontWeights.SemiBold), Ui.T($"↑ {Fmt.Rate(s.NetOut)}", 18, FontWeights.SemiBold)),
                new Sparkline(Vitals.NetIn, 0, Look.C(Look.Theme.Net)) { Height = 30 },
                Ui.T(WiFi.Shared.Ssid != null ? $"Wi-Fi: {WiFi.Shared.Ssid}" : "Wired or offline", 11, color: Look.Secondary),
                Ui.Row(Ui.T(NetDetail.Summary, 10, color: Look.B(0x5E666E)), Ui.Icon("chevron.right", 10, Look.B(0x5E666E)))), 16)
                .Also(c => c.Hand(() => NetDetail.Show(Shell))),
        };
        if (s.Battery is { } b)
            cards.Add(Ui.Card(Ui.V(8, Ui.Caps("Battery"), Ui.T($"{(int)b.Percent}%", 28, FontWeights.Bold), Ui.Bar(b.Percent / 100, b.Percent < 20 ? Look.Warn : Look.Good, 8),
                Ui.T($"{(b.Charging ? "Charging" : b.OnAC ? "Plugged in" : "On battery")}{(b.MinutesLeft is int m ? $" · {m / 60}h {m % 60}m left" : "")}", 12, color: Look.Secondary),
                Ui.T($"{(b.Health is double hl ? $"Health {(int)hl}%" : "")}{(b.Cycles is int c ? $" · {c} cycles" : "")}", 11, color: Look.Secondary)), 16).Also(x => x.Hand(() => VitalDetail.Show(Shell, "battery"))));
        var word = s.Thermal switch { 1 => "Warm", 2 => "Hot", 3 => "Critical", _ => "Cool" };
        cards.Add(Ui.Card(Ui.V(8, Ui.Caps("Thermals"), Ui.T(word, 28, FontWeights.Bold, s.Thermal >= 2 ? Look.Warn : s.Thermal == 1 ? Look.Heat : Look.Good),
            Ui.T("Windows' thermal zone reading", 11, color: Look.Secondary), Ui.T($"Up {Fmt.Span(Platform.Uptime)} since last restart", 11, color: Look.Secondary)), 16).Also(x => x.Hand(() => VitalDetail.Show(Shell, "thermal"))));
        cards.Add(Ui.Card(Ui.V(8, Ui.Caps("Disk"), Ui.T($"{Fmt.Bytes(s.DiskFree)} free", 22, FontWeights.Bold), Ui.Bar(s.DiskUsedFraction, s.DiskUsedFraction > 0.88 ? Look.Heat : Look.Accent, 8),
            Ui.T($"of {Fmt.Bytes(s.DiskTotal)} on {System.IO.Path.GetPathRoot(Places.Home)}", 11, color: Look.Secondary),
            Ui.H(8, Ui.Btn("Drive Health", () => Shell.Go("tool:diskhealth"), small: true), Ui.Btn("Free Up Space", () => Shell.Go("clean"), small: true))), 16).Also(x => x.Hand(() => VitalDetail.Show(Shell, "disk"))));
        return Ui.Grid(260, 14, cards);
    }

    UIElement Clickable(Border card, string id) { card.Hand(() => VitalDetail.Show(Shell, id)); return card; }

    /// "· mostly Chrome" when one app is behind a busy channel: what the channel cards used to say.
    static string Cause(string id) =>
        Vitals.Heart?.Factors.FirstOrDefault(f => f.Id == id) is { Cause: string c } f && f.Stress > 0.3 ? $" · mostly {c}" : "";

    internal static Border Stat(string title, string value, string note, List<double> hist, double max, Color c) =>
        Ui.Card(Ui.V(8, Ui.Caps(title), Ui.T(value, 28, FontWeights.Bold, Look.B(c)), new Sparkline(hist, max, c) { Height = 34 }, Ui.T(note, 11, color: Look.Secondary)), 16);
}

/// What's behind one channel: its history, and the apps or files driving it.
public static class VitalDetail
{
    public static void Show(Shell shell, string id)
    {
        var w = new Window
        {
            Owner = shell, Width = 560, Height = 560, WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg,
            Title = id switch { "cpu" => "Processor", "mem" => "Memory", "thermal" => "Heat", "disk" => "Disk space", _ => "Battery" },
            ResizeMode = ResizeMode.CanResize, FontFamily = Look.Font,
        };
        // the apps keep their places between refreshes (re-ranked every 10 seconds), so a row doesn't move away just as
        // you reach for its Quit button
        var order = new List<string>();
        var rankedAt = DateTime.MinValue;
        List<(AppUsage, string)> Steady(IEnumerable<AppUsage> apps, Func<AppUsage, double> key, Func<AppUsage, string> show)
        {
            var all = apps.ToList();
            if (order.Count == 0 || (DateTime.Now - rankedAt).TotalSeconds >= 10)
            {
                order = all.OrderByDescending(key).Take(8).Select(a => a.Id).ToList();
                rankedAt = DateTime.Now;
            }
            var byId = all.GroupBy(a => a.Id).ToDictionary(g => g.Key, g => g.First());
            var kept = order.Where(byId.ContainsKey).Select(i => byId[i]).ToList();
            kept.AddRange(all.Where(a => !order.Contains(a.Id)).OrderByDescending(key).Take(8 - kept.Count));
            return kept.Select(a => (a, show(a))).ToList();
        }
        w.Content = Ui.Scroll(new Live(() =>
        {
            var f = Vitals.Heart?.Factors.FirstOrDefault(x => x.Id == id);
            if (f == null) return new Border();
            var c = Look.C(Look.RGBOf(f.Color));
            var v = Ui.V(12,
                Ui.H(10, Ui.T(f.Channel, 16, FontWeights.Bold, Look.B(c), mono: true), Ui.T(f.Label, 22, FontWeights.Bold)),
                Ui.T(f.Reading, 13, color: Look.Secondary),
                new Sparkline(Vitals.Factor(id), 1, c) { Height = 80 },
                Ui.T(Explain(id), 12, color: Look.Secondary, wrap: true));
            var apps = Vitals.Apps.Where(a => !a.IsSystem);
            var list = id switch
            {
                "cpu" or "thermal" => Steady(apps, a => a.Cpu, a => Fmt.Pct(a.Cpu)),
                "mem" => Steady(apps, a => a.Memory, a => Fmt.Mem(a.Memory)),
                _ => new List<(AppUsage, string)>(),
            };
            if (list.Count > 0) v.Children.Add(Ui.Caps(id == "mem" ? "Biggest memory users" : "Busiest apps"));
            foreach (var (a, val) in list)
            {
                var app = a;
                var vm = a.Id == Monitor.VmId;
                v.Children.Add(Ui.Row(Ui.H(10, new System.Windows.Controls.Image { Source = Thumbs.Icon(a.ExePath, 32), Width = 20, Height = 20 }, Ui.T(a.Name, 13), Ui.T(val, 12, color: Look.Secondary, mono: true)),
                    Ui.Btn(vm ? "Shut down" : "Quit", () => { Monitor.Shared.Quit(app); shell.Toast(vm ? "Shutting down WSL. Docker starts it again when it needs it." : $"Quit {app.Name}"); }, small: true)));
            }
            if (id == "cpu")
            {
                double inApps = Vitals.Apps.Where(a => !a.IsSystem).Sum(a => a.Cpu), windows = Vitals.Apps.Where(a => a.IsSystem).Sum(a => a.Cpu);
                v.Children.Add(Ui.Caps("Where it all goes"));
                v.Children.Add(Ui.Row(Ui.T("Apps (all of them)", 13), Ui.T(Fmt.Pct(inApps), 12, color: Look.Secondary, mono: true)));
                v.Children.Add(Ui.Row(Ui.T("Windows itself (services, drivers, and short jobs)", 13), Ui.T(Fmt.Pct(windows), 12, color: Look.Secondary, mono: true)));
                v.Children.Add(Ui.Row(Ui.T("Total", 13, FontWeights.SemiBold), Ui.T(Fmt.Pct(inApps + windows), 12, FontWeights.SemiBold, mono: true)));
            }
            if (id == "mem")
            {
                // where the rest goes, so the list adds up to the number at the top
                var snap = Vitals.Snap;
                var inApps = (double)Vitals.Apps.Where(a => !a.IsSystem).Sum(a => (double)a.Memory);
                var windows = (double)Vitals.Apps.Where(a => a.IsSystem).Sum(a => (double)a.Memory);
                var rest = Math.Max(0, (double)snap.MemUsed - inApps - windows);
                v.Children.Add(Ui.Caps("Where it all goes"));
                v.Children.Add(Ui.Row(Ui.T("Apps (all of them)", 13), Ui.T(Fmt.Bytes(inApps), 12, color: Look.Secondary, mono: true)));
                v.Children.Add(Ui.Row(Ui.T("Windows itself (services and background parts)", 13), Ui.T(Fmt.Bytes(windows), 12, color: Look.Secondary, mono: true)));
                v.Children.Add(Ui.Row(Ui.T("Not in any app: drivers, the kernel, and graphics memory", 13), Ui.T(Fmt.Mem(rest), 12, color: Look.Secondary, mono: true)));
                v.Children.Add(Ui.Row(Ui.T("Total in use", 13, FontWeights.SemiBold), Ui.T(Fmt.Mem(snap.MemUsed), 12, FontWeights.SemiBold, mono: true)));
            }
            if (id == "disk") v.Children.Add(Ui.H(8, Ui.Btn("Free Up Space", () => { w.Close(); shell.Go("clean"); }, primary: true), Ui.Btn("Disk Map", () => { w.Close(); shell.Go("tool:diskmap"); })));
            if (id == "battery") v.Children.Add(Ui.Btn("Battery settings", () => Platform.Open("ms-settings:batterysaver")));
            return v;
        }));      // the scroll lives outside the refresh, so it stays where you put it
        w.Show();
    }

    static string Explain(string id) => id switch
    {
        "cpu" => "How busy the processor is across all cores. Short spikes are normal; staying high for minutes means one app is stuck or doing heavy work.",
        "mem" => "How full memory is, and how much has spilled into the page file on disk. When memory is tight Windows shuffles data to disk and everything slows down.",
        "thermal" => "How hot the processor is running. When it gets hot, it slows itself down to cool off, and so does everything you're doing.",
        "disk" => "Free space on the system drive. Windows needs room for updates, the page file, and caches; below about 10% free things start to fail.",
        _ => "Charge, whether it's plugged in, and how much of its original capacity the battery still holds.",
    };
}

/// More about the network than two numbers: the connection itself, how quick the router and the internet answer,
/// the busiest moment lately, and how much has moved since Windows started.
public static class NetDetail
{
    static long? routerMs, netMs;
    static System.Windows.Threading.DispatcherTimer? pinger;
    static bool pinging;

    /// One line for the Heart card ("Router 2 ms · Internet 14 ms").
    public static string Summary
    {
        get
        {
            Start();
            if (routerMs == null && netMs == null) return "Click for details";
            return $"Router {Ms(routerMs)} · Internet {Ms(netMs)}";
        }
    }

    static string Ms(long? v) => v is long m ? $"{m} ms" : "no answer";

    static void Start()
    {
        if (pinger != null) return;
        pinger = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(5) };
        pinger.Tick += (_, _) => Ping();
        pinger.Start();
        Ping();
    }

    static async void Ping()
    {
        if (pinging) return;
        pinging = true;
        try
        {
            var gw = Active()?.GetIPProperties().GatewayAddresses.Select(g => g.Address)
                .FirstOrDefault(a => a.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork);
            routerMs = gw == null ? null : await Rtt(gw.ToString());
            netMs = await Rtt("1.1.1.1");
        }
        catch { }
        finally { pinging = false; }
    }

    static async System.Threading.Tasks.Task<long?> Rtt(string host)
    {
        try
        {
            using var p = new System.Net.NetworkInformation.Ping();
            var r = await p.SendPingAsync(host, 1500);
            return r.Status == System.Net.NetworkInformation.IPStatus.Success ? r.RoundtripTime : null;
        }
        catch { return null; }
    }

    /// The adapter carrying traffic: up, not loopback or virtual, with a default gateway.
    static System.Net.NetworkInformation.NetworkInterface? Active()
    {
        try
        {
            return System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces()
                .Where(n => n.OperationalStatus == System.Net.NetworkInformation.OperationalStatus.Up
                         && n.NetworkInterfaceType != System.Net.NetworkInformation.NetworkInterfaceType.Loopback
                         && n.GetIPProperties().GatewayAddresses.Any(g => g.Address.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork))
                .OrderByDescending(n => n.Speed).FirstOrDefault();
        }
        catch { return null; }
    }

    static string Speed(long bps) => bps >= 1_000_000_000 ? $"{bps / 1_000_000_000.0:0.#} Gbps" : $"{bps / 1_000_000} Mbps";

    static string Signal(int dbm) => dbm == 0 ? "" : dbm >= -55 ? "excellent" : dbm >= -67 ? "good" : dbm >= -75 ? "fair" : "weak";

    static string Verdict()
    {
        if (netMs == null && routerMs != null) return "Your router answers but the internet doesn't. The problem is past your router: your provider, or the modem.";
        if (routerMs == null && netMs == null) return "Nothing answers right now, not even your router. Check the cable or Wi-Fi.";
        if (routerMs is long r && r > 30) return "Your router is slow to answer. On Wi-Fi that usually means a weak signal or a crowded channel.";
        if (netMs is long n && n > 120) return "The internet is slow to answer right now. Something may be using all the bandwidth, or your provider is busy.";
        return "The connection looks healthy.";
    }

    public static void Show(Shell shell)
    {
        Start();
        System.Threading.Tasks.Task.Run(() => WiFi.Shared.Refresh(false));
        var w = new Window
        {
            Owner = shell, Width = 600, Height = 640, WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg,
            Title = "Network", ResizeMode = ResizeMode.CanResize, FontFamily = Look.Font,
        };
        w.Content = Ui.Scroll(new Live(() =>
        {
            var s = Vitals.Snap;
            var inH = Vitals.NetIn; var outH = Vitals.NetOut;
            var net = Look.C(Look.Theme.Net);
            var v = Ui.V(12,
                Ui.T("Network", 22, FontWeights.Bold),
                Ui.T(Verdict(), 13, color: Look.Secondary, wrap: true),
                Ui.Grid(160, 12, new UIElement[]
                {
                    Ui.Card(Ui.V(4, Ui.Caps("Download"), Ui.T(Fmt.Rate(s.NetIn), 20, FontWeights.SemiBold),
                        Ui.T($"peak {Fmt.Rate(inH.DefaultIfEmpty(0).Max())} · avg {Fmt.Rate(inH.DefaultIfEmpty(0).Average())}", 11, color: Look.Secondary)), 12),
                    Ui.Card(Ui.V(4, Ui.Caps("Upload"), Ui.T(Fmt.Rate(s.NetOut), 20, FontWeights.SemiBold),
                        Ui.T($"peak {Fmt.Rate(outH.DefaultIfEmpty(0).Max())} · avg {Fmt.Rate(outH.DefaultIfEmpty(0).Average())}", 11, color: Look.Secondary)), 12),
                    Ui.Card(Ui.V(4, Ui.Caps("Router"), Ui.T(Ms(routerMs), 20, FontWeights.SemiBold), Ui.T("time to answer", 11, color: Look.Secondary)), 12),
                    Ui.Card(Ui.V(4, Ui.Caps("Internet"), Ui.T(Ms(netMs), 20, FontWeights.SemiBold), Ui.T("time to answer (1.1.1.1)", 11, color: Look.Secondary)), 12),
                }),
                Ui.Caps("Download, last 90 s"), new Sparkline(inH, 0, net) { Height = 50 },
                Ui.Caps("Upload, last 90 s"), new Sparkline(outH, 0, Look.C(Look.Theme.Mem)) { Height = 50 });

            var a = Active();
            var rows = new List<(string, string)>();
            var wifi = WiFi.Shared;
            if (wifi.Ssid != null)
            {
                rows.Add(("Wi-Fi", wifi.Ssid));
                if (wifi.Rssi != 0) rows.Add(("Signal", $"{wifi.Rssi} dBm, {Signal(wifi.Rssi)}"));
                if (wifi.TxRate > 0) rows.Add(("Link speed", $"{wifi.TxRate:0} Mbps"));
            }
            if (a != null)
            {
                var ip = a.GetIPProperties();
                rows.Add(("Adapter", a.Description));
                if (wifi.Ssid == null && a.Speed > 0) rows.Add(("Link speed", Speed(a.Speed)));
                var v4 = ip.UnicastAddresses.FirstOrDefault(u => u.Address.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork);
                if (v4 != null) rows.Add(("This PC", v4.Address.ToString()));
                var gw = ip.GatewayAddresses.FirstOrDefault(g => g.Address.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork);
                if (gw != null) rows.Add(("Router", gw.Address.ToString()));
                var dns = ip.DnsAddresses.Where(d => d.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork).Select(d => d.ToString()).ToList();
                if (dns.Count > 0) rows.Add(("DNS", string.Join(", ", dns.Take(3))));
                try
                {
                    var st = a.GetIPStatistics();
                    rows.Add(("Since Windows started", $"↓ {Fmt.Bytes(st.BytesReceived)} · ↑ {Fmt.Bytes(st.BytesSent)}"));
                }
                catch { }
            }
            else rows.Add(("Connection", "No adapter with a route to the internet"));
            var info = Ui.V(8, Ui.Caps("Connection"));
            foreach (var (k, val) in rows)
                info.Children.Add(Ui.Row(Ui.T(k, 12, color: Look.Secondary), Ui.T(val, 12, FontWeights.SemiBold, mono: true)));
            v.Children.Add(Ui.Card(info, 14));
            v.Children.Add(Ui.H(8, Ui.Btn("Network settings", () => Platform.Open("ms-settings:network-status")),
                                   Ui.Btn("Wi-Fi networks", () => { w.Close(); shell.Go("tool:wifi"); })));
            v.Margin = new Thickness(20);
            return v;
        }));      // the scroll stays put through refreshes
        w.Show();
    }
}
