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
        col.Children.Add(Ui.PageTitle("Heart", "One heartbeat for your whole PC: processor, memory, heat, disk, and battery, read every 1.5 seconds. Your PC's hardware is at the bottom."));
        col.Children.Add(new Live(() =>
        {
            var h = Vitals.Heart;
            if (h == null) return Ui.T("Finding a pulse…", 14, color: Look.Secondary).Also(t => t.Margin = new Thickness(40));
            var s = new StackPanel();
            s.Children.Add(Bedside(h).Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            s.Children.Add(Raising().Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            s.Children.Add(Diagnosis(h).Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            var tips = Coach.Suggestions(h, Vitals.Snap, Vitals.Apps, Shell);
            if (tips.Count > 0) s.Children.Add(SuggestionsCard(tips).Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
            s.Children.Add(Ui.T("Click a channel to see what's behind it.", 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(0, 18, 0, 8)));
            s.Children.Add(Ui.Grid(260, 14, h.Factors.Select(Channel)));
            return s;
        }));
        col.Children.Add(Ui.Caps("Your PC").Also(t => t.Margin = new Thickness(0, 26, 0, 10)));
        col.Children.Add(new Live(Hardware));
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
                        Ui.T($"{Fmt.Pct(a.Cpu)} processor · {Fmt.Bytes(a.Memory)} memory · {a.Processes.Count} process{(a.Processes.Count == 1 ? "" : "es")}", 11, color: Look.Secondary))),
                Ui.Btn("Quit", () => { Monitor.Shared.Quit(a); Shell.Toast($"Quit {a.Name} · {Fmt.Bytes(a.Memory)} of memory back"); }, small: true)), 12);
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu($"Quit {a.Name}", () => Monitor.Shared.Quit(a)));
            m.Items.Add(Shell.Menu("Show in Apps", () => Shell.Go("apps")));
            row.ContextMenu = m;
            v.Children.Add(row);
        }
        var swap = Vitals.Snap.SwapUsed;
        if (swap > 2_000_000_000)
            v.Children.Add(Ui.Card(Ui.Row(Ui.H(12, Ui.Icon("arrow.triangle.2.circlepath", 18, Look.Heat).Also(i => i.Width = 28),
                Ui.V(2, Ui.T($"Page file is {Fmt.Bytes(swap)}", 14, FontWeights.SemiBold), Ui.T("Memory that spilled onto the disk. Only a restart clears it.", 11, color: Look.Secondary))),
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

    UIElement Channel(Factor f)
    {
        var c = Look.C(Look.RGBOf(f.Color));
        var v = Ui.V(8,
            Ui.Row(Ui.H(8, Ui.T(f.Channel, 13, FontWeights.Bold, Look.B(c), mono: true), Ui.T(f.Label.ToUpperInvariant(), 10, FontWeights.SemiBold, Look.B(0x9AA3AB))),
                Ui.T($"{Math.Round(f.Stress * 100)}", 22, FontWeights.SemiBold, f.Stress > 0.65 ? Look.Warn : Look.B(c), mono: true)),
            Ui.T(f.Reading, 12, color: Look.B(0x9AA3AB)),
            new Sparkline(Vitals.Factor(f.Id), 1, c) { Height = 34 },
            Ui.Bar(Math.Max(0.02, f.Stress), Look.B(c), 5),
            Ui.Row(Ui.T(f.Cause != null ? $"Biggest user: {f.Cause}" : " ", 10, color: Look.B(0x5E666E)), Ui.Icon("chevron.right", 10, Look.B(0x5E666E))));
        var b = new Border
        {
            Child = v, Padding = new Thickness(14), CornerRadius = new CornerRadius(14), Background = Look.B(0x000000, 140),
            BorderBrush = Look.B(Color.FromArgb(64, c.R, c.G, c.B)), BorderThickness = new Thickness(1),
        };
        b.Hand(() => VitalDetail.Show(Shell, f.Id));
        return b;
    }

    UIElement Hardware()
    {
        var s = Vitals.Snap;
        var cards = new List<UIElement>
        {
            Stat("PROCESSOR", Fmt.Pct(s.Cpu), Platform.Chip, Vitals.Cpu, 100, Look.C(Look.Theme.Cpu)),
            Stat("MEMORY", Fmt.Bytes(s.MemUsed), $"of {Fmt.Bytes(s.MemTotal)} · page file {Fmt.Bytes(s.SwapUsed)}", Vitals.Mem, 100, Look.C(Look.Theme.Mem)),
            Ui.Card(Ui.V(8, Ui.Caps("Network"),
                Ui.H(18, Ui.T($"↓ {Fmt.Rate(s.NetIn)}", 18, FontWeights.SemiBold), Ui.T($"↑ {Fmt.Rate(s.NetOut)}", 18, FontWeights.SemiBold)),
                new Sparkline(Vitals.NetIn, 0, Look.C(Look.Theme.Net)) { Height = 30 },
                Ui.T(WiFi.Shared.Ssid != null ? $"Wi-Fi: {WiFi.Shared.Ssid}" : "Wired or offline", 11, color: Look.Secondary)), 16),
        };
        if (s.Battery is { } b)
            cards.Add(Ui.Card(Ui.V(8, Ui.Caps("Battery"), Ui.T($"{(int)b.Percent}%", 28, FontWeights.Bold), Ui.Bar(b.Percent / 100, b.Percent < 20 ? Look.Warn : Look.Good, 8),
                Ui.T($"{(b.Charging ? "Charging" : b.OnAC ? "Plugged in" : "On battery")}{(b.MinutesLeft is int m ? $" · {m / 60}h {m % 60}m left" : "")}", 12, color: Look.Secondary),
                Ui.T($"{(b.Health is double hl ? $"Health {(int)hl}%" : "")}{(b.Cycles is int c ? $" · {c} cycles" : "")}", 11, color: Look.Secondary)), 16));
        var word = s.Thermal switch { 1 => "Warm", 2 => "Hot", 3 => "Critical", _ => "Cool" };
        cards.Add(Ui.Card(Ui.V(8, Ui.Caps("Thermals"), Ui.T(word, 28, FontWeights.Bold, s.Thermal >= 2 ? Look.Warn : s.Thermal == 1 ? Look.Heat : Look.Good),
            Ui.T("Windows' thermal zone reading", 11, color: Look.Secondary), Ui.T($"Up {Fmt.Span(Platform.Uptime)} since last restart", 11, color: Look.Secondary)), 16));
        cards.Add(Ui.Card(Ui.V(8, Ui.Caps("Disk"), Ui.T($"{Fmt.Bytes(s.DiskFree)} free", 22, FontWeights.Bold), Ui.Bar(s.DiskUsedFraction, s.DiskUsedFraction > 0.88 ? Look.Heat : Look.Accent, 8),
            Ui.T($"of {Fmt.Bytes(s.DiskTotal)} on {System.IO.Path.GetPathRoot(Places.Home)}", 11, color: Look.Secondary),
            Ui.H(8, Ui.Btn("Drive Health", () => Shell.Go("tool:diskhealth"), small: true), Ui.Btn("Free Up Space", () => Shell.Go("clean"), small: true))), 16));
        return Ui.Grid(260, 14, cards);
    }

    static UIElement Stat(string title, string value, string note, List<double> hist, double max, Color c) =>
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
        w.Content = new Live(() =>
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
                "cpu" or "thermal" => apps.OrderByDescending(a => a.Cpu).Take(8).Select(a => (a, Fmt.Pct(a.Cpu))).ToList(),
                "mem" => apps.OrderByDescending(a => a.Memory).Take(8).Select(a => (a, Fmt.Bytes(a.Memory))).ToList(),
                _ => new List<(AppUsage, string)>(),
            };
            if (list.Count > 0) v.Children.Add(Ui.Caps(id == "mem" ? "Biggest memory users" : "Busiest apps"));
            foreach (var (a, val) in list)
            {
                var app = a;
                v.Children.Add(Ui.Row(Ui.H(10, new System.Windows.Controls.Image { Source = Thumbs.Icon(a.ExePath, 32), Width = 20, Height = 20 }, Ui.T(a.Name, 13), Ui.T(val, 12, color: Look.Secondary, mono: true)),
                    Ui.Btn("Quit", () => { Monitor.Shared.Quit(app); shell.Toast($"Quit {app.Name}"); }, small: true)));
            }
            if (id == "disk") v.Children.Add(Ui.H(8, Ui.Btn("Free Up Space", () => { w.Close(); shell.Go("clean"); }, primary: true), Ui.Btn("Disk Map", () => { w.Close(); shell.Go("tool:diskmap"); })));
            if (id == "battery") v.Children.Add(Ui.Btn("Battery settings", () => Platform.Open("ms-settings:batterysaver")));
            return Ui.Scroll(v);
        });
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
