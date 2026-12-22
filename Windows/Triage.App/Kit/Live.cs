using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

/// A region that rebuilds itself from fresh data every vitals tick (or on its own clock) while it's on screen.
public sealed class Live : ContentControl
{
    readonly Func<UIElement> build;
    readonly DispatcherTimer? clock;
    readonly bool onTick;

    public Live(Func<UIElement> build, double seconds = 0, bool onTick = true)
    {
        this.build = build;
        this.onTick = onTick && seconds <= 0;
        Focusable = false;
        if (seconds > 0)
        {
            clock = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) };
            clock.Tick += (_, _) => Refresh();
        }
        Loaded += (_, _) =>
        {
            Refresh();
            if (this.onTick) Monitor.Shared.Ticked += Tick;
            clock?.Start();
        };
        Unloaded += (_, _) =>
        {
            if (this.onTick) Monitor.Shared.Ticked -= Tick;
            clock?.Stop();
        };
        Content = SafeBuild();
    }

    void Tick() => Dispatcher.BeginInvoke(Refresh, DispatcherPriority.Background);

    /// Rebuilds every tick, so keep each scroll area where you left it: a new one starts at the top, and a once-a-second
    /// rebuild yanked the Processor window back up while you scrolled its apps. Restored in the same frame (no flash).
    public void Refresh()
    {
        var before = Content is DependencyObject old ? Scrollers(old).Select(v => v.VerticalOffset).ToList() : new List<double>();
        Content = SafeBuild();
        if (before.All(o => o <= 0) || !IsLoaded) return;
        UpdateLayout();
        var now = Scrollers(this).ToList();
        for (var i = 0; i < Math.Min(now.Count, before.Count); i++) now[i].ScrollToVerticalOffset(before[i]);
        UpdateLayout();
    }

    static IEnumerable<ScrollViewer> Scrollers(DependencyObject root)
    {
        if (root is ScrollViewer self) { yield return self; yield break; }
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(root); i++)
            foreach (var x in Scrollers(VisualTreeHelper.GetChild(root, i))) yield return x;
    }

    UIElement SafeBuild()
    {
        try { return build(); }
        catch (Exception e)
        {
            // in the build's picture run this fails the build (windows.yml)
            if (TriageApplication.Current?.ShotsDir is string dir) try { System.IO.File.AppendAllText(System.IO.Path.Combine(dir, "errors.txt"), $"on a page: {e}\n"); } catch { }
            return Ui.T("Couldn't show this: " + e.Message, 12, color: Look.Warn, wrap: true);
        }
    }
}

/// Snapshots of the monitor taken under its lock (its lists change on another thread).
public static class Vitals
{
    public static SystemSnapshot Snap => Monitor.Shared.Snap;
    public static HeartReading? Heart => Monitor.Shared.Heart;
    public static double Bpm => Monitor.Shared.Bpm;
    public static List<double> Cpu => Monitor.Shared.Read(m => m.CpuHistory.ToList());
    public static List<double> Mem => Monitor.Shared.Read(m => m.MemHistory.ToList());
    public static List<double> NetIn => Monitor.Shared.Read(m => m.NetInHistory.ToList());
    public static List<double> NetOut => Monitor.Shared.Read(m => m.NetOutHistory.ToList());
    public static List<double> BpmHistory => Monitor.Shared.Read(m => m.BpmHistory.ToList());
    public static List<double> Factor(string id) => Monitor.Shared.Read(m => m.FactorHistory.TryGetValue(id, out var h) ? h.ToList() : new List<double>());
    public static List<AppUsage> Apps => Monitor.Shared.Read(m => m.Apps.ToList());
    public static Color HeartColor => Look.C(Heart == null ? Look.AccentRGB : Look.RGBOf(Heart.ColorKey));
    public static Brush HeartBrush => Look.B(HeartColor);
    static readonly int me = Environment.ProcessId;
    /// Triage itself: never suggested as the thing to quit.
    public static bool IsMe(AppUsage a) => a.Processes.Any(p => p.Pid == me);
}

/// One line of advice (same rules as the Mac's Coach).
public sealed record Suggestion(string Id, string Symbol, string Title, string Detail, string? ActionLabel, Action? Action);

public static class Coach
{
    static readonly string[] Browsers = { "Google Chrome", "Chrome", "Microsoft Edge", "Edge", "Firefox", "Brave", "Brave Browser", "Opera", "Arc", "Vivaldi" };

    public static List<Suggestion> Suggestions(HeartReading h, SystemSnapshot s, List<AppUsage> apps, Shell shell)
    {
        var o = new List<Suggestion>();
        var f = h.Factors.ToDictionary(x => x.Id, x => x.Stress);
        double F(string k) => f.TryGetValue(k, out var v) ? v : 0;
        var real = apps.Where(a => !a.IsSystem && !Vitals.IsMe(a)).ToList();
        var upDays = Platform.Uptime / 86_400;

        if (F("cpu") > 0.4 || F("thermal") > 0.3)
        {
            var top = real.OrderByDescending(a => a.Cpu).FirstOrDefault();
            if (top != null && top.Cpu > 8)
            {
                if (Browsers.Contains(top.Name))
                    o.Add(new("cpu-browser", "flame", $"Close heavy tabs in {top.Name}",
                        $"{top.Name} is using {Fmt.Pct(top.Cpu)} CPU across {top.Processes.Count} processes. Video, maps, and web apps are the usual culprits.",
                        "See its processes", () => shell.Go("apps")));
                else
                    o.Add(new("cpu-top", "flame", $"Quit {top.Name}", $"It's using {Fmt.Pct(top.Cpu)} CPU right now, more than anything else.",
                        "Quit", () => Monitor.Shared.Quit(top)));
            }
        }
        if (F("mem") > 0.35)
        {
            var hog = real.OrderByDescending(a => a.Memory).FirstOrDefault();
            if (hog != null)
                o.Add(new("mem-top", "memorychip", $"Free memory from {hog.Name}",
                    $"It's holding {Fmt.Mem(hog.Memory)}. Quitting and reopening it hands that back to Windows.", "Quit", () => Monitor.Shared.Quit(hog)));
        }
        if (s.SwapUsed > 2_000_000_000 || (F("mem") > 0.5 && upDays > 3))
            o.Add(new("restart", "arrow.clockwise", "Restart when you get a chance",
                $"Your PC has been up {(int)upDays} days with {Fmt.Mem(s.SwapUsed)} in the page file. A restart clears both.", null, null));
        if (F("thermal") >= 0.4)
            o.Add(new("heat", "flame", "Let it cool down",
                "Windows is slowing the processor to protect it. Close heavy apps, keep vents clear and off soft surfaces like a bed or couch.",
                "Heaviest apps", () => shell.Go("apps")));
        if (F("disk") > 0.2)
        {
            o.Add(new("disk", "externaldrive.badge.minus", "Clear some disk space",
                $"Only {Fmt.Bytes(s.DiskFree)} free. Windows needs room for the page file, caches, and updates; aim for 15% free.",
                "Free Up Space", () => shell.Go("clean")));
            o.Add(new("tidy", "tray.and.arrow.down", "Sweep old downloads", "Installers and duplicates in Downloads add up fast.",
                "Tidy Downloads", () => shell.Go("tool:tidy")));
        }
        if (s.Battery is { } b)
        {
            if (!b.OnAC && b.Percent < 25)
                o.Add(new("plug", "battery.100", "Plug in soon", $"Battery is at {(int)b.Percent}%. Battery saver also buys time.",
                    "Battery settings", () => Platform.Open("ms-settings:batterysaver")));
            if (b.Health is double hl && hl < 80)
                o.Add(new("service", "battery.100", "Battery is wearing out",
                    $"It holds {(int)hl}% of its original charge after {b.Cycles ?? 0} cycles. Most makers replace batteries under 80%.", null, null));
        }
        if (Triage.Remote.RemoteServer.Shared.Mode == Triage.Remote.RemoteMode.Off && !Store.Bool("tips.iphoneDismissed"))
            o.Add(new("iphone", "iphone", $"Your {Phone.Word} can't see this PC yet", $"{Phone.Cap} access is off. Turn it on to check this PC from Triage on your {Phone.Word}.",
                "Turn on", () => shell.Go("settings:iphone")));
        if (o.Count == 0 && h.Stress >= 0.45)
            o.Add(new("general", "sparkles", "Close what you're not using", "Nothing single is to blame. Several things are busy at once.",
                "See apps", () => shell.Go("apps")));
        return o;
    }
}
