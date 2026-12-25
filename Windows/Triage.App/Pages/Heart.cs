using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Heart: the pulse, what's driving it, and what to do about it. A skin that lays it out its own way uses what's public here.
public sealed class HeartPage : PageBase
{
    public HeartPage(Shell s) : base(s)
    {
        Loaded += (_, _) => Monitor.LiveApps = true;
        Unloaded += (_, _) => Monitor.LiveApps = false;
    }

    /// "Nothing is working hard." or who is.
    public static string Sentence => Vitals.Heart?.Diagnosis ?? "Finding a pulse.";
    public const string About = "One square is a fifth of a second. Read every 1.5 seconds from the processor, memory, heat, disk, and battery.";
    public static int Health => Vitals.Heart?.Health ?? 100;
    public static (int low, int high) Lately90 => Vitals.BpmHistory is { Count: > 0 } h ? ((int)Math.Round(h.Min()), (int)Math.Round(h.Max())) : (0, 0);
    public static string OnFor => $"On for {Vitals.Span(Vitals.Uptime)}";
    public static string Since => $"Since {Vitals.Now.AddSeconds(-Vitals.Uptime):dddd, h:mm tt}";

    /// Processor, Memory, Heat, Disk, Battery. Each opens what's behind it.
    public List<Reading> Lines => new List<Reading?>
    {
        Readings.Processor(() => VitalDetail.Show(Shell, "cpu")), Readings.Memory(() => VitalDetail.Show(Shell, "mem")), Readings.Heat(() => VitalDetail.Show(Shell, "thermal")),
        Readings.Storage("Disk", () => VitalDetail.Show(Shell, "disk")), Readings.Battery(() => VitalDetail.Show(Shell, "battery")),
    }.OfType<Reading>().ToList();

    /// Advice, when there's any.
    public List<Suggestion> Tips => Demo.On || Vitals.Heart is not { } h ? new() : Coach.Suggestions(h, Vitals.Snap, Vitals.Apps, Shell);

    /// The buttons at the foot: the theme's own extra first, when it has one.
    public UIElement Buttons() => Ui.Row(Skin.Current.Slot("heart.foot", this) ?? new Border(), Ui.H(8, Ui.Btn("Health History", () => Shell.Go("tool:history")), Ui.Btn("Temperatures and Fans", () => Shell.Go("tool:sensors"))));

    readonly PulseLine trace = Ui.Pulse(PulseSize.Heart);

    protected override UIElement Build()
    {
        if (trace.Parent is Decorator was) was.Child = null; else if (trace.Parent is Panel wasIn) wasIn.Children.Remove(trace);
        trace.Height = 160;
        var pad = Skin.Current.T.Pad * Look.Density;
        FrameworkElement In(UIElement e, double top) => new LeftColumn { Child = new Border { Child = e, Margin = new Thickness(pad, top, pad, 0), MaxWidth = Skin.Current.PageWidth } };
        var col = new StackPanel { Margin = new Thickness(0, 0, 0, 14) };
        col.Children.Add(In(new Live(() => Ui.Row(Ui.V(0, Ui.T("Heart", 14, color: Look.Secondary), Ui.T(Sentence, 30, FontWeights.SemiBold, wrap: true)).Also(v => v.VerticalAlignment = VerticalAlignment.Bottom),
            Skin.Current.Number($"{Vitals.Bpm:0}", "bpm", Vitals.Word))), 14));
        col.Children.Add(new Border { Child = trace, Margin = new Thickness(0, 8, 0, 0), BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 1, 0, 1) });
        col.Children.Add(In(Ui.T(About, 11, color: Look.Secondary, wrap: true), 7));
        col.Children.Add(In(new Live(() =>
        {
            var (low, high) = Lately90;
            var g = new Grid(); foreach (var w in new[] { 1.9, 0.75, 0.8 }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(w, GridUnitType.Star) });
            void Put(UIElement e, int c) { ((FrameworkElement)e).Margin = new Thickness(c == 0 ? 0 : 20, 0, 0, 0); System.Windows.Controls.Grid.SetColumn(e, c); g.Children.Add(e); }
            Put(Ui.V(4, Ui.Row(Ui.T("Last 90 seconds", 14, FontWeights.SemiBold), Ui.T($"{low} to {high} bpm", 11, color: Look.Secondary)), Ui.Spark(Vitals.BpmHistory.Select(b => b - low + 3).ToList(), Math.Max(14, high - low + 6), "heart", 32)), 0);
            Put(Ui.V(8, Ui.T($"Health {Health} of 100", 14, FontWeights.SemiBold), Ui.Bar(Health / 100.0)), 1);
            Put(Ui.V(2, Ui.T(OnFor, 14, FontWeights.SemiBold), Ui.T(Since, 11, color: Look.Secondary)), 2);
            return g;
        }), 14));
        col.Children.Add(In(Ui.Head("What's driving it"), 18));
        col.Children.Add(In(new Live(() => Ui.Rows(Lines.Select(l => (UIElement)Ui.Line(l)))), 6));
        col.Children.Add(In(new Live(() =>
        {
            var v = new StackPanel(); var tips = Tips; if (tips.Count == 0) return v;
            v.Children.Add(Ui.Section("Try this", null, Ui.Rows(tips.Select(t => (UIElement)Ui.Item(Ui.Icon(t.Symbol, 16, Look.Secondary), t.Title, t.Detail, t.ActionLabel != null ? Ui.Btn(t.ActionLabel, () => t.Action?.Invoke()) : null)))));
            return v;
        }, seconds: 6), 0));
        col.Children.Add(In(Buttons(), 16));
        return Ui.Scroller(col);
    }
}

/// What's behind one reading: its last 90 seconds, where it all goes, and the apps or files behind it.
public static class VitalDetail
{
    public static void Show(Shell shell, string id)
    {
        // the apps keep their places between refreshes (re-ranked every 10 seconds), so a row doesn't move away just as
        // you reach for its Quit button
        var order = new List<string>(); var rankedAt = DateTime.MinValue; Window? w = null;
        List<AppUsage> Steady(Func<AppUsage, double> key)
        {
            var all = Vitals.Apps.Where(a => !a.IsSystem).ToList();
            if (order.Count == 0 || (DateTime.Now - rankedAt).TotalSeconds >= 10) { order = all.OrderByDescending(key).Take(8).Select(a => a.Id).ToList(); rankedAt = DateTime.Now; }
            var byId = all.GroupBy(a => a.Id).ToDictionary(g => g.Key, g => g.First());
            var kept = order.Where(byId.ContainsKey).Select(i => byId[i]).ToList();
            kept.AddRange(all.Where(a => !order.Contains(a.Id)).OrderByDescending(key).Take(8 - kept.Count));
            return kept;
        }
        UIElement AppRow(AppUsage a, string amount)
        {
            var vm = a.Id == Monitor.VmId;
            return Ui.Item(Ui.AppIcon(a.ExePath, a.Name), a.Name, amount, Ui.Btn(vm ? "Shut Down" : "Quit", () => { Monitor.Shared.Quit(a); shell.Toast(vm ? "Shutting down WSL. Docker starts it again when it needs it." : $"Asked {a.Name} to quit"); }, small: true));
        }
        var title = id switch { "cpu" => "Processor", "mem" => "Memory", "thermal" => "Heat", "disk" => "Disk", _ => "Battery" };
        var body = new Live(() =>
        {
            var r = id switch { "cpu" => Readings.Processor(null), "mem" => Readings.Memory(null), "thermal" => Readings.Heat(null), "disk" => Readings.Storage("Disk", null), _ => Readings.Battery(null) };
            var v = new StackPanel(); if (r == null) return v;
            v.Children.Add(Ui.T($"{r.Value} {r.Of}".Trim(), 24, FontWeights.SemiBold));
            v.Children.Add(Ui.Bar(r.Fraction, mark: r.Mark, past: r.Past, warn: r.Warn).Also(b => { b.Margin = new Thickness(0, 10, 0, 10); b.ToolTip = r.Tip; }));
            v.Children.Add(Ui.T(Explain(id), 12, color: Look.Secondary, wrap: true));
            if (id is "cpu" or "mem") v.Children.Add(Ui.Section("Last 90 seconds", null, Ui.Spark(id == "cpu" ? Vitals.Cpu : Vitals.Mem, 100, id, 56)));
            var apps = id switch { "cpu" or "thermal" => Steady(a => a.Cpu).Select(a => AppRow(a, Fmt.Pct(a.Cpu))), "mem" => Steady(a => a.Memory).Select(a => AppRow(a, Fmt.Mem(a.Memory))), _ => Enumerable.Empty<UIElement>() };
            if (apps.Any()) v.Children.Add(Ui.Section(id == "mem" ? "Apps using it" : "Busiest apps", null, Ui.Rows(apps)));
            if (id == "cpu")
            {
                double inApps = Vitals.Apps.Where(a => !a.IsSystem).Sum(a => a.Cpu), windows = Vitals.Apps.Where(a => a.IsSystem).Sum(a => a.Cpu);
                v.Children.Add(Ui.Section("Where it all goes", null, Ui.Fact("Apps, all of them", Fmt.Pct(inApps)), Ui.Fact("Windows itself", Fmt.Pct(windows)), Ui.Fact("In all", Fmt.Pct(inApps + windows)), Ui.Note("Windows is its services, drivers, and short jobs.")));
            }
            if (id == "mem")
            {
                // where the rest goes, so the list adds up to the number at the top
                var snap = Vitals.Snap; var inApps = Vitals.Apps.Where(a => !a.IsSystem).Sum(a => (double)a.Memory); var windows = Vitals.Apps.Where(a => a.IsSystem).Sum(a => (double)a.Memory);
                v.Children.Add(Ui.Section("Where it all goes", null, Ui.Fact("Apps, all of them", Fmt.Mem(inApps)), Ui.Fact("Windows itself", Fmt.Mem(windows)), Ui.Fact("Drivers, the kernel, and graphics", Fmt.Mem(Math.Max(0, snap.MemUsed - inApps - windows))), Ui.Fact("In all", Fmt.Mem(snap.MemUsed)),
                    snap.SwapUsed > 0 ? Ui.Fact("On disk, in the page file", Fmt.Mem(snap.SwapUsed)) : null, snap.SwapUsed > 2_000_000_000 ? Ui.Btn("Restart Settings", () => Platform.Open("ms-settings:windowsupdate-options"), small: true).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 10, 0, 0); b.ToolTip = "Memory that spilled onto the disk. Only a restart clears it."; }) : null));
            }
            UIElement? buttons = id switch
            {
                "disk" => Ui.H(8, Ui.Btn("Free Up Space", () => { w!.Close(); shell.Go("clean"); }, primary: true), Ui.Btn("Disk Map", () => { w!.Close(); shell.Go("tool:diskmap"); }), Ui.Btn("Drive Health", () => { w!.Close(); shell.Go("tool:diskhealth"); })),
                "battery" => Ui.Btn("Battery Settings", () => Platform.Open("ms-settings:batterysaver")).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left),
                "thermal" => Ui.Btn("Temperatures and Fans", () => { w!.Close(); shell.Go("tool:sensors"); }).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left), _ => null,
            };
            if (id == "battery" && Vitals.Snap.Battery is { } bt) v.Children.Add(Ui.Section("", null, bt.Health is double hl ? Ui.Fact("Holds", $"{hl:0}% of what it did when new") : null, bt.Cycles is int c ? Ui.Fact("Charged", $"{c} times") : null));
            if (buttons is FrameworkElement f) { f.Margin = new Thickness(0, 18, 0, 0); v.Children.Add(f); }
            return v;
        });
        w = Win.Make(shell, title, 520, id is "disk" or "battery" ? 380 : 620, Ui.Scroll(body), resize: true);      // the scroll lives outside the refresh, so it stays where you put it
        w.Show();
    }

    static string Explain(string id) => id switch
    {
        "cpu" => "How busy the processor is across all its cores. Short bursts are normal. Staying high for minutes means one app is stuck or doing heavy work.",
        "mem" => "How full memory is. When it runs out, Windows moves data to the disk and everything slows down.",
        "thermal" => "How hot the PC is running. When it gets hot, it slows itself down to cool off, and so does everything you're doing.",
        "disk" => "How full the main drive is. Windows needs room for updates, the page file, and caches. Below about 10% free, things start to fail.",
        _ => "How much charge is left, and how much of its original charge the battery still holds.",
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
            if (routerMs == null && netMs == null) return "See the connection";
            return $"Router {Ms(routerMs)}, internet {Ms(netMs)}";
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

    /// The connection, as name and value.
    static List<(string, string)> Facts()
    {
        var a = Active(); var rows = new List<(string, string)>(); var wifi = WiFi.Shared;
        if (wifi.Ssid != null)
        {
            rows.Add(("Wi-Fi", wifi.Ssid));
            if (wifi.Rssi != 0) rows.Add(("Signal", wifi.Rssi < 0 ? $"{wifi.Rssi} dBm, {Signal(wifi.Rssi)}" : $"{wifi.Rssi}%"));
            if (wifi.TxRate > 0) rows.Add(("Link speed", $"{wifi.TxRate:0} Mbps"));
        }
        if (a == null) { rows.Add(("Connection", "Nothing leads to the internet right now")); return rows; }
        var ip = a.GetIPProperties(); rows.Add(("Adapter", a.Description));
        if (wifi.Ssid == null && a.Speed > 0) rows.Add(("Link speed", Speed(a.Speed)));
        static bool V4(System.Net.IPAddress x) => x.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork;
        if (ip.UnicastAddresses.FirstOrDefault(u => V4(u.Address)) is { } me) rows.Add(("This PC", me.Address.ToString()));
        if (ip.GatewayAddresses.FirstOrDefault(g => V4(g.Address)) is { } gw) rows.Add(("Router", gw.Address.ToString()));
        var dns = ip.DnsAddresses.Where(V4).Select(d => d.ToString()).ToList(); if (dns.Count > 0) rows.Add(("DNS", string.Join(", ", dns.Take(3))));
        try { var st = a.GetIPStatistics(); rows.Add(("Since Windows started", $"{Fmt.Bytes(st.BytesReceived)} down, {Fmt.Bytes(st.BytesSent)} up")); } catch { }
        return rows;
    }

    public static void Show(Shell shell)
    {
        Start();
        System.Threading.Tasks.Task.Run(() => WiFi.Shared.Refresh(false));
        Window? w = null;
        w = Win.Make(shell, "Network", 560, 640, Ui.Scroll(new Live(() =>
        {
            var s = Vitals.Snap; var down = Vitals.NetIn; var up = Vitals.NetOut;
            string Of(List<double> l) => $"highest {Fmt.Rate(l.DefaultIfEmpty(0).Max())}, average {Fmt.Rate(l.DefaultIfEmpty(0).Average())}";
            var v = new StackPanel();
            v.Children.Add(Ui.T(Verdict(), 20, FontWeights.SemiBold, wrap: true));
            v.Children.Add(Ui.Section("Coming in", null, Ui.Row(Ui.T(Fmt.Rate(s.NetIn), 14, FontWeights.SemiBold), Ui.T(Of(down), 12, color: Look.Secondary)), Ui.Spark(down, 0, "net", 44)));
            v.Children.Add(Ui.Section("Going out", null, Ui.Row(Ui.T(Fmt.Rate(s.NetOut), 14, FontWeights.SemiBold), Ui.T(Of(up), 12, color: Look.Secondary)), Ui.Spark(up, 0, "net", 44)));
            v.Children.Add(Ui.Section("How quickly it answers", null, Ui.Fact("Router", Ms(routerMs)), Ui.Fact("Internet (1.1.1.1)", Ms(netMs))));
            v.Children.Add(Ui.Section("Connection", null, Facts().Select(f => (UIElement?)Ui.Fact(f.Item1, f.Item2)).ToArray()));
            v.Children.Add(Ui.H(8, Ui.Btn("Network Settings", () => Platform.Open("ms-settings:network-status")), Ui.Btn("Wi-Fi", () => { w!.Close(); shell.Go("tool:wifi"); })).Also(h => h.Margin = new Thickness(0, 18, 0, 0)));
            return v;
        })), resize: true);      // the scroll stays put through refreshes
        w.Show();
    }
}
