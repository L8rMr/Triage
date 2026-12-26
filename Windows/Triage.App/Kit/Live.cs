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
    readonly bool onTick; bool on; long builtAt;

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
        // Windows can say Loaded again when what's inside is swapped while it's being laid out: count it once, and don't build again
        // what was built a moment ago
        Loaded += (_, _) =>
        {
            if (on) return; on = true;
            if (Environment.TickCount64 - builtAt > 400) Refresh();
            if (this.onTick) Monitor.Shared.Ticked += Tick;
            clock?.Start();
        };
        Unloaded += (_, _) =>
        {
            if (!on) return; on = false;
            if (this.onTick) Monitor.Shared.Ticked -= Tick;
            clock?.Stop();
        };
        Content = SafeBuild();
    }

    void Tick() => Dispatcher.BeginInvoke(() => { if (!InUse) Refresh(); }, DispatcherPriority.Background);

    /// A button in here is being pressed, or someone is going through it with the keys: new ones in its place would lose the click or the
    /// focus. The numbers catch up on the next tick.
    bool InUse => IsMouseOver && System.Windows.Input.Mouse.LeftButton == System.Windows.Input.MouseButtonState.Pressed || IsKeyboardFocusWithin && System.Windows.Input.InputManager.Current.MostRecentInputDevice is System.Windows.Input.KeyboardDevice;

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
        builtAt = Environment.TickCount64;
        try { return build(); }
        catch (Exception e)
        {
            // in the build's picture run this fails the build (windows.yml)
            if (TriageApplication.Current?.ShotsDir is string dir) try { System.IO.File.AppendAllText(System.IO.Path.Combine(dir, "errors.txt"), $"on a page: {e}\n"); } catch { }
            return Ui.Trouble("Couldn't show this.", e.Message);
        }
    }
}

/// Snapshots of the monitor taken under its lock (its lists change on another thread). In the build's pictures: the sample story.
public static class Vitals
{
    static T Or<T>(Func<T> demo, Func<T> real) => Demo.On ? demo() : real();
    public static SystemSnapshot Snap => Or(() => Demo.Snap, () => Monitor.Shared.Snap);
    public static HeartReading? Heart => Or(() => Demo.Heart, () => Monitor.Shared.Heart);
    public static double Bpm => Demo.On ? Demo.Bpm : Monitor.Shared.Bpm;
    /// "Calm", "Busy", "Working hard".
    public static string Word => BpmWord.Of(Bpm);
    public static List<double> Cpu => Or(() => Demo.Wave(18, 6), () => Monitor.Shared.Read(m => m.CpuHistory.ToList()));
    public static List<double> Mem => Or(() => Demo.Wave(64, 1), () => Monitor.Shared.Read(m => m.MemHistory.ToList()));
    public static List<double> NetIn => Or(() => Demo.Wave(1_800_000, 700_000), () => Monitor.Shared.Read(m => m.NetInHistory.ToList()));
    public static List<double> NetOut => Or(() => Demo.Wave(240_000, 90_000), () => Monitor.Shared.Read(m => m.NetOutHistory.ToList()));
    public static List<double> BpmHistory => Or(() => Demo.Wave(77.5, 3.5), () => Monitor.Shared.Read(m => m.BpmHistory.ToList()));
    public static List<double> Factor(string id) => Or(() => Demo.Wave(0.3, 0.05), () => Monitor.Shared.Read(m => m.FactorHistory.TryGetValue(id, out var h) ? h.ToList() : new List<double>()));
    public static List<AppUsage> Apps => Or(() => Demo.Apps, () => Monitor.Shared.Read(m => m.Apps.ToList()));
    /// Apps a person would recognize and can quit, without Windows itself, background services, or Triage.
    public static List<AppUsage> RealApps => Apps.Where(a => a.CanQuit && !IsMe(a)).ToList();
    public static double? Degrees => Demo.On ? 47 : Sensors.Degrees;
    public static string Computer => Demo.On ? "Studio PC" : Platform.ComputerName;
    public static double Uptime => Demo.On ? 3 * 86_400 + 2 * 3600 : Platform.Uptime;
    public static DateTime Now => Demo.On ? Demo.Now : DateTime.Now;
    static readonly int me = Environment.ProcessId;
    /// Triage itself: never suggested as the thing to quit.
    public static bool IsMe(AppUsage a) => a.Processes.Any(p => p.Pid == me);

    /// "3 days, 2 hours".
    public static string Span(double seconds)
    {
        int d = (int)(seconds / 86_400), h = (int)(seconds % 86_400 / 3600), m = (int)(seconds % 3600 / 60);
        string N(int n, string w) => $"{n} {w}{(n == 1 ? "" : "s")}";
        return d > 0 ? h > 0 ? $"{N(d, "day")}, {N(h, "hour")}" : N(d, "day") : h > 0 ? m > 0 ? $"{N(h, "hour")}, {N(m, "minute")}" : N(h, "hour") : N(Math.Max(1, m), "minute");
    }
}

/// The readings as lines, each with its mark: the number set in Alerts, where Triage speaks up. Home, Heart, Hardware, and the tray
/// all draw these.
public static class Readings
{
    static double Limit(string id) => Watch.Limit(WatchKind.Of(id)!);
    static string Speaks(string id, string where) => Watch.On(id) || Demo.On ? $"The small mark is where Triage speaks up: {where}. Change it in Alerts." : $"The small mark is at {where}. Turn on this alert to hear about it.";
    static string By(AppUsage? a, string tail = "") => a == null ? "" : $"{a.Name} is using the most{tail}";

    public static Reading Storage(string name, Action? open)
    {
        var s = Vitals.Snap; var total = Math.Max(s.DiskTotal, 1); var gb = Limit("disk"); var past = s.DiskTotal > 0 && s.DiskFree < gb * 1e9;
        var could = Leftovers.Biggest is { } b ? $"{Fmt.Gb(b.size)} of {b.name.ToLowerInvariant().Replace("iphone", "iPhone")} could go" : "";
        return new("disk", name, s.DiskUsedFraction, 1 - gb * 1e9 / total, past, true, Fmt.Gb(s.DiskFree), $"free of {Fmt.Gb(total)}", could, Speaks("disk", $"{gb:0} GB free"), open);
    }
    public static Reading Memory(Action? open)
    {
        var s = Vitals.Snap; var top = Vitals.RealApps.MaxBy(a => a.Memory); var at = Limit("mem");
        return new("mem", "Memory", s.MemFraction, at / 100, s.MemFraction * 100 > at, true, Fmt.Ram(s.MemUsed), $"used of {Fmt.Ram(s.MemTotal)}", By(top, top == null ? "" : $", {Fmt.Ram(top.Memory)}"), Speaks("mem", $"{at:0}%"), open);
    }
    public static Reading Processor(Action? open)
    {
        var c = Vitals.Snap.Cpu; var at = Limit("cpu"); var top = Vitals.RealApps.MaxBy(a => a.Cpu);
        return new("cpu", "Processor", c / 100, at / 100, c > at, true, $"{c:0}%", c > at ? "busy" : "", top is { Cpu: >= 1 } ? By(top) : "Nothing is using much", Speaks("cpu", $"{at:0}%"), open);
    }
    public static Reading Heat(Action? open)
    {
        const double hot = 85;
        if (Vitals.Degrees is not double d) return new("hot", "Heat", 0, null, false, false, "Not shared", "", "This PC keeps its temperature to itself", "", open);
        return new("hot", "Heat", d / 100, hot / 100, d >= hot, d >= 95, $"{d:0} °C", d >= hot ? "hot" : "", d >= hot ? By(Vitals.RealApps.MaxBy(a => a.Cpu)) : d >= 70 ? "Warm, and that's fine" : "Comfortably cool", Speaks("hot", $"{hot:0} °C"), open);
    }
    public static Reading? Battery(Action? open)
    {
        if (Vitals.Snap.Battery is not { } b) return null;
        var at = Limit("battery"); var low = !b.OnAC && b.Percent < at;
        return new("battery", "Battery", b.Percent / 100, at / 100, low, true, $"{b.Percent:0}%", low ? "low" : "", b.Charging ? "Charging" : b.OnAC ? "Plugged in" : "Not plugged in", Speaks("battery", $"{at:0}%"), open);
    }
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
        var real = apps.Where(a => a.CanQuit && !Vitals.IsMe(a)).ToList();
        var upDays = Platform.Uptime / 86_400;

        if (F("cpu") > 0.4 || F("thermal") > 0.3)
        {
            var top = real.OrderByDescending(a => a.Cpu).FirstOrDefault();
            if (top != null && top.Cpu > 8)
            {
                if (Browsers.Contains(top.Name))
                    o.Add(new("cpu-browser", "processor", $"Close heavy tabs in {top.Name}",
                        $"{top.Name} is using {Fmt.Pct(top.Cpu)} CPU across {top.Processes.Count} processes. Video, maps, and web apps are the usual culprits.",
                        "See its processes", () => shell.Go("apps")));
                else
                    o.Add(new("cpu-top", "processor", $"Quit {top.Name}", $"It's using {Fmt.Pct(top.Cpu)} CPU right now, more than anything else.",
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
            o.Add(new("heat", "sensors", "Let it cool down",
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
                o.Add(new("plug", "battery.100", "Plug in soon", $"The battery is at {(int)b.Percent}%. Battery saver also buys time.",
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
