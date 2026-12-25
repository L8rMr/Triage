using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

/// That Felt Slow: the last 90 seconds are always at hand, in memory only. Press, and Triage keeps them with the 90 that follow, and
/// says in one sentence who was behind it.
public static class FeltSlow
{
    public sealed class App { public string Name { get; set; } = ""; public double Cpu { get; set; } public double Gb { get; set; } }
    public sealed class Glance { public double T { get; set; } public double Bpm { get; set; } public double Cpu { get; set; } public double Mem { get; set; } public bool Hot { get; set; } public List<App> Apps { get; set; } = new(); }
    public sealed class Moment { public double At { get; set; } public bool Done { get; set; } public List<Glance> Seen { get; set; } = new(); }

    const double Around = 90; const string File = "felt-slow.json";
    static readonly List<Glance> lately = new(); static List<Moment>? kept; static Moment? open; static bool running;
    public static event Action? Changed;
    public static List<Moment> All => Demo.On ? Sample : kept ??= Store.Load<List<Moment>>(File) ?? new();
    public static bool Watching => open != null;
    public static int Left => open == null ? 0 : (int)Math.Max(0, open.At + Around - Time.Now);

    public static void Start() { if (running || Demo.On) return; running = true; Monitor.Shared.Ticked += Tick; }
    public static void Stop() { if (!running) return; running = false; Monitor.Shared.Ticked -= Tick; lock (lately) lately.Clear(); open = null; }

    static void Tick()
    {
        var s = Monitor.Shared.Snap; var t = Time.Now;
        var top = Monitor.Shared.Read(m => m.Apps.Where(a => !a.IsSystem).OrderByDescending(a => a.Cpu).Take(5).Concat(m.Apps.Where(a => !a.IsSystem).OrderByDescending(a => a.Memory).Take(2)).Distinct().Select(a => new App { Name = a.Name, Cpu = Math.Round(a.Cpu, 1), Gb = Math.Round(a.Memory / 1073741824.0, 2) }).ToList());
        var look = new Glance { T = t, Bpm = Math.Round(Monitor.Shared.Bpm, 1), Cpu = Math.Round(s.Cpu, 1), Mem = s.MemFraction, Hot = Monitor.Shared.Heart?.Factors.FirstOrDefault(f => f.Id == "thermal")?.Stress > 0.4, Apps = top };
        lock (lately)
        {
            lately.Add(look); lately.RemoveAll(l => l.T < t - Around);
            if (open is not { } m) return;
            m.Seen.Add(look); if (t < m.At + Around) return;
            m.Done = true; open = null;
        }
        Application.Current?.Dispatcher.BeginInvoke(() =>
        {
            Save(); Changed?.Invoke();
            var main = TriageApplication.Current.Main;
            if (main is not { IsVisible: true, IsActive: true }) Tray.Balloon(Judge(All[0]).sentence, "Open Heart in Triage to see it.");
        });
    }

    static void Save() => Store.Save(File, All.Take(40).ToList());

    /// The button, or Ctrl+Alt+S in any app.
    public static void Mark(Shell? shell)
    {
        if (!Demo.On && open == null)
        {
            Moment m; lock (lately) { m = new Moment { At = Time.Now, Seen = lately.ToList() }; open = m; }
            All.Insert(0, m); Save();
        }
        Changed?.Invoke();
        if (shell != null) { SlowPage.Pick = null; shell.Go("slow"); }
        else Tray.Balloon("Got it", "Triage is watching for another minute and a half, then it will say what it was.");
    }

    public static void Forget(Moment m) { All.Remove(m); if (open == m) open = null; Save(); Changed?.Invoke(); }

    // MARK: Who was behind it

    static double Near(Moment m, Func<Glance, double> f, double secs = 25) { var l = m.Seen.Where(s => Math.Abs(s.T - m.At) <= secs).Select(f).ToList(); return l.Count == 0 ? 0 : l.Average(); }
    static double Of(Glance s, string app) => s.Apps.FirstOrDefault(a => a.Name == app)?.Cpu ?? 0;
    /// The apps that were busy around it, busiest first, with their peak.
    public static List<(string name, double near, double peak)> Busy(Moment m) => m.Seen.SelectMany(s => s.Apps.Select(a => a.Name)).Distinct().Select(n => (n, Near(m, s => Of(s, n)), m.Seen.Max(s => Of(s, n)))).OrderByDescending(x => x.Item2).ToList();

    public static (string sentence, string detail, string? app) Judge(Moment m)
    {
        if (m.Seen.Count < 3) return ("Triage had only just started looking.", "Press it again the next time something drags.", null);
        var busy = Busy(m); var top = busy.FirstOrDefault(); var second = busy.Skip(1).FirstOrDefault(); var mem = Near(m, s => s.Mem); var end = m.Seen.TakeLast(6).Average(s => Of(s, top.name ?? ""));
        if (top.name != null && top.near >= 22 && top.near >= 1.4 * second.near)
        {
            var secs = m.Seen.Where(s => Of(s, top.name) >= top.peak / 2).Select(s => s.T).ToList(); var span = secs.Count > 1 ? secs[^1] - secs[0] : 0;
            var how = span >= 160 ? "The whole time" : span >= 60 ? "For just over a minute" : $"For {Math.Max(5, Math.Round(span / 5) * 5):0} seconds";
            return ($"{top.name} was slowing this PC down.", $"{how} it took as much as {top.peak:0}% of the processor{(second.near >= 12 ? $", while {second.name} was busy too" : "")}. {(!m.Done ? "" : end < top.peak * 0.3 ? "It has stopped since." : "It's still at it.")}".Trim(), top.name);
        }
        if (mem >= 0.88)
        {
            var big = m.Seen.SelectMany(s => s.Apps).GroupBy(a => a.Name).Select(g => (g.Key, g.Max(a => a.Gb))).OrderByDescending(x => x.Item2).Take(2).ToList();
            return ("Memory was nearly full.", big.Count == 2 ? $"{big[0].Key} and {big[1].Key} had most of it. Quitting one gives it back." : "Quitting an app you aren't using gives some back.", big.FirstOrDefault().Key);
        }
        if (m.Seen.Any(s => s.Hot && Math.Abs(s.T - m.At) < 30)) return ("This PC was running hot.", "Windows slows the processor to cool it. Keep the vents clear, and close heavy apps.", null);
        if (Near(m, s => s.Cpu) < 45) return ("Nothing on this PC was working hard.", "It may have been the internet, or the app itself.", null);
        return ("Triage isn't sure.", "The processor was busy with many things at once, and none of them stands out.", null);
    }

    public static string When(Moment m, bool full = true)
    {
        var t = DateTimeOffset.FromUnixTimeSeconds((long)m.At).LocalDateTime; var now = Vitals.Now; if (Demo.On) t = Demo.Now.Date.AddDays(-1).AddHours(16).AddMinutes(10).AddSeconds(m.At - Sample[0].At);
        return t.Date == now.Date ? $"today at {t:h:mm tt}" : t.Date == now.Date.AddDays(-1) && full ? $"yesterday at {t:h:mm tt}" : full ? $"{t:MMMM d, h:mm tt}" : $"{t:MMM d, h:mm tt}";
    }

    /// In Health History.
    public static UIElement? Past(Shell shell) => All.Count == 0 ? null : Ui.Section("When it felt slow", null, Ui.Rows(All.Take(5).Select(m => (UIElement?)Row(shell, m))));
    internal static UIElement Row(Shell shell, Moment m)
    {
        var (s, d, _) = Judge(m); var w = When(m, false); w = char.ToUpperInvariant(w[0]) + w[1..];
        return Ui.Item(null, w, $"{s} {d}", Ui.Icon("forward", 10, Look.Tertiary), () => { SlowPage.Pick = m; shell.Go("slow"); shell.Page?.Render(); });
    }

    static readonly List<Moment> Sample = new() { Make(0, true), Make(-2 * 86_400 - 6900, false), Make(-6 * 86_400 - 18_480, null) };
    static Moment Make(double at, bool? photos)
    {
        var t0 = new DateTimeOffset(2026, 12, 24, 16, 10, 0, TimeSpan.Zero).ToUnixTimeSeconds() + at; var m = new Moment { At = t0, Done = true };
        for (var i = -60; i <= 60; i++)
        {
            var s = i * 1.5; double up = 1 / (1 + Math.Exp(-(s + 38) / 5)) - 1 / (1 + Math.Exp(-(s - 44) / 5)), wob = Math.Sin(i * 0.7) * 1.5 + Math.Sin(i * 0.23);
            m.Seen.Add(new Glance { T = t0 + s, Bpm = photos == true ? 78 + 33 * up + wob * 0.4 : 76, Cpu = photos == true ? 26 + 58 * up : 18, Mem = photos == null ? 0.93 : 0.64,
                Apps = { new() { Name = "Photos", Cpu = photos == true ? Math.Max(0.5, 59 * up + wob) : 2, Gb = 1.1 }, new() { Name = "Visual Studio", Cpu = 20 + wob, Gb = 4.2 }, new() { Name = "Firefox", Cpu = 4 + wob * 0.3, Gb = 1.9 }, new() { Name = "Slack", Cpu = 1, Gb = 2.4 } } });
        }
        if (photos != true) foreach (var s in m.Seen) foreach (var a in s.Apps) a.Cpu = Math.Min(a.Cpu, 8);
        return m;
    }
}

public sealed class SlowPage : PageBase
{
    /// The one to show; null for the latest.
    public static FeltSlow.Moment? Pick;
    readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(1.5) };
    public SlowPage(Shell s) : base(s)
    {
        void Again() { if (IsLoaded) RenderKeepingScroll(); }
        Loaded += (_, _) => { FeltSlow.Changed += Again; clock.Start(); }; Unloaded += (_, _) => { FeltSlow.Changed -= Again; clock.Stop(); };
        clock.Tick += (_, _) => { if (FeltSlow.Watching) RenderKeepingScroll(); };
    }

    UIElement Foot() => Ui.H(14, Ui.Btn("That Felt Slow", () => FeltSlow.Mark(Shell), primary: true, icon: "forgotten").Also(b => b.IsEnabled = !FeltSlow.Watching), Ui.T("Press it whenever something drags, or press Ctrl+Alt+S in any app.", 11, color: Look.Secondary, wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center)).Also(h => h.Margin = new Thickness(0, 18, 0, 0));

    protected override UIElement Build()
    {
        var all = FeltSlow.All; var m = Pick != null && all.Contains(Pick) ? Pick : all.FirstOrDefault();
        if (m == null) return Ui.Page("That Felt Slow", null, "When something drags, press the button. Triage keeps the 90 seconds before and the 90 seconds after, and says who was behind it.", null, new[] { Foot() });
        var (say, detail, app) = FeltSlow.Judge(m);
        if (!m.Done && FeltSlow.Watching) detail = $"That's how it looks so far. Triage is watching for another {ToolPages.Plural(FeltSlow.Left, "second")}. {detail}";
        var actions = Ui.H(8, app != null ? Ui.Btn($"See {app} in Apps", () => { Store.Set("apps.sort", "cpu"); Shell.Go("apps"); }) : null!, Ui.Btn("Copy", () => { try { Clipboard.SetText($"{say} {detail} ({FeltSlow.When(m)})"); Shell.Toast("Copied."); } catch { } }), Demo.On ? null! : Ui.IconBtn("trash", () => { Pick = null; FeltSlow.Forget(m); }, "Forget this one"));
        var others = all.Where(x => x != m).Take(8).ToList();
        return Ui.Page($"That Felt Slow, {FeltSlow.When(m)}", say, detail, actions, new UIElement?[]
        {
            new Border { Height = 1, Background = Look.Stroke, Margin = new Thickness(0, 0, 0, 10) }, m.Seen.Count >= 3 ? new SlowChart(m) : null,
            others.Count > 0 ? Ui.Section("Other times it felt slow", null, Ui.Rows(others.Select(o => (UIElement?)FeltSlow.Row(Shell, o)))) : null, Foot(),
        });
    }
}

/// The heart and the busiest apps on one clock, with a line where you pressed.
sealed class SlowChart : FrameworkElement
{
    readonly FeltSlow.Moment m; readonly List<(string name, double near, double peak)> apps; const double Names = 190, Heart = 96;
    public SlowChart(FeltSlow.Moment m)
    {
        this.m = m; apps = FeltSlow.Busy(m).Where(a => a.peak >= 2).Take(3).ToList(); Height = Heart + 24 + apps.Select((_, i) => i == 0 ? 60.0 : 42).Sum() + 26;
        System.Windows.Automation.AutomationProperties.SetName(this, $"The heart went up to {m.Seen.Max(s => s.Bpm):0} beats per minute. " + string.Join(" ", apps.Select(a => $"{a.name}, up to {a.peak:0} percent.")));
    }

    protected override void OnRender(DrawingContext dc)
    {
        var s = Skin.Current; double x0 = Names, w = ActualWidth - x0; if (w < 120) return; double t0 = m.At - 90, span = 180;
        double X(double t) => x0 + Math.Clamp((t - t0) / span, 0, 1) * w;
        double lo = 60, hi = Math.Max(118, m.Seen.Max(q => q.Bpm) + 5);
        double At(double b) => 8 + (Heart - 8) * (1 - (Math.Clamp(b, lo, hi) - lo) / (hi - lo));
        // where the culprit was busy
        var bottom = ActualHeight - 24;
        if (apps.Count > 0 && apps[0].near >= 22) { var on = m.Seen.Where(q => (q.Apps.FirstOrDefault(a => a.Name == apps[0].name)?.Cpu ?? 0) >= apps[0].peak * 0.3).ToList(); if (on.Count > 1) dc.DrawRectangle(Look.Faint, null, new Rect(X(on[0].T), 0, Math.Max(2, X(on[^1].T) - X(on[0].T)), bottom)); }
        foreach (var g in new[] { 100.0, 80 }) { var y = Math.Round(At(g)) + 0.5; dc.DrawLine(new Pen(Look.Stroke, 1), new Point(x0, y), new Point(x0 + w, y)); ChartWords.Draw(dc, $"{g:0}", x0 - 10, y - ChartWords.Height / 2, 1); }
        void Name(string a, string b, double y) { ChartWords.Draw(dc, a, 0, y, 0, Look.Text, true); ChartWords.Draw(dc, b, 0, y + ChartWords.Height + 1); }
        var most = m.Seen.Max(q => q.Bpm); Name("Heart", $"Up to {most:0} bpm, {BpmWord.Of(most)}", 30);
        for (var i = 1; i < m.Seen.Count; i++) dc.DrawLine(new Pen(Skin.B(s.Beat(Math.Max(m.Seen[i - 1].Bpm, m.Seen[i].Bpm))), 2) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, new Point(X(m.Seen[i - 1].T), At(m.Seen[i - 1].Bpm)), new Point(X(m.Seen[i].T), At(m.Seen[i].Bpm)));
        var top = Heart + 24.0; var scale = Math.Max(40, apps.Count > 0 ? apps.Max(a => a.peak) : 40);
        foreach (var (a, i) in apps.Select((a, i) => (a, i)))
        {
            double tall = i == 0 ? 40 : 28, foot = top + tall;
            var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(X(m.Seen[0].T), foot), true, true); foreach (var q in m.Seen) c.LineTo(new Point(X(q.T), foot - Math.Max(1, (q.Apps.FirstOrDefault(k => k.Name == a.name)?.Cpu ?? 0) / scale * tall)), false, false); c.LineTo(new Point(X(m.Seen[^1].T), foot), false, false); }
            dc.DrawGeometry(i == 0 && a.near >= 22 ? Look.Heat : Look.Secondary, null, g);
            Name(a.name, i == 0 && a.near >= 22 ? $"Up to {a.peak:0}% of the processor" : $"About {a.near:0}%", foot - 2 * ChartWords.Height - 2); top = foot + (i == 0 ? 20 : 14);
        }
        var px = Math.Round(X(m.At)) + 0.5; dc.DrawLine(new Pen(Look.Text, 1.5), new Point(px, 0), new Point(px, bottom)); dc.DrawEllipse(Look.Text, null, new Point(px, 0), 4, 4);
        var words = ActualHeight - ChartWords.Height; DateTime Clock(double t) => (Demo.On ? new DateTime(2026, 12, 24, 16, 10, 0).AddSeconds(t - m.At) : DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime);
        ChartWords.Draw(dc, $"{Clock(t0):h:mm:ss}", x0, words); ChartWords.Draw(dc, $"{Clock(t0 + span):h:mm:ss tt}", x0 + w, words, 1); ChartWords.Draw(dc, $"You pressed here, {Clock(m.At):h:mm tt}", px, words, 0.5, Look.Text, true);
    }
}
