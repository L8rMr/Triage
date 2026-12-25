using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace Triage.App;

/// Hardware: what's inside this PC, how hard each part is working, and how old it is.
public sealed class HardwarePage : PageBase
{
    readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(4) };
    Report? sensors; bool busy;

    public HardwarePage(Shell s) : base(s)
    {
        clock.Tick += (_, _) => Load();
        Loaded += (_, _) => { Load(); clock.Start(); };
        Unloaded += (_, _) => clock.Stop();
    }

    async void Load()
    {
        if (busy) return;
        busy = true;
        try { var first = sensors == null; sensors = await Task.Run(() => Reports.Build("sensors")); if (first) RenderKeepingScroll(); } catch { } finally { busy = false; }
    }

    public string Sentence => Lines.Count(l => l.Past) switch { 0 => "Everything inside is working well.", 1 => $"{Lines.First(l => l.Past).Name} needs a look.", _ => "A few parts need a look." };

    /// Graphics from Windows' own counters (null until the first reading, or on a PC that shares none).
    public Reading? Graphics
    {
        get
        {
            if (sensors?.Sections.FirstOrDefault() is not { } g || g.Rows.FirstOrDefault(r => r.Id is "load" or "l") is not { Bar: double f } r) return null;
            return new("gpu", "Graphics", f, null, false, false, r.Value, "", g.Rows.FirstOrDefault(x => x.Id.StartsWith("app") || x.Id == "a") is { } a ? $"{a.Title} is using the most" : "", "", () => Shell.Go("tool:sensors"));
        }
    }
    public List<Reading> Lines => new List<Reading?> { Readings.Processor(() => VitalDetail.Show(Shell, "cpu")), Graphics, Readings.Memory(() => VitalDetail.Show(Shell, "mem")), Readings.Heat(() => Shell.Go("tool:sensors")), Readings.Storage("Storage", () => Shell.Go("tool:diskhealth")), Readings.Battery(() => VitalDetail.Show(Shell, "battery")) }.OfType<Reading>().ToList();

    /// What this PC is: its parts, by name.
    public List<(string name, string value)> Parts
    {
        get
        {
            var s = Vitals.Snap; var o = new List<(string, string)>();
            if (Demo.On) return new() { ("Computer", "Studio PC"), ("Processor", "12 cores, 3.8 GHz"), ("Graphics", "12 GB of its own memory"), ("Memory", "36 GB"), ("Storage", "994 GB"), ("Windows", "Windows 11 Pro 25H2"), ("Set up", "March 14, 2024, 2½ years ago") };
            o.Add(("Computer", Platform.Model)); o.Add(("Processor", $"{Platform.Chip}, {Environment.ProcessorCount} threads"));
            if (sensors?.Sections.FirstOrDefault() is { Title: not "Graphics" } g) o.Add(("Graphics", g.Title));
            o.Add(("Memory", Fmt.Ram(s.MemTotal))); o.Add(("Storage", $"{Fmt.Gb(s.DiskTotal)} on {System.IO.Path.GetPathRoot(Places.Home)?.TrimEnd('\\')}")); o.Add(("Windows", Platform.OSName));
            if (Platform.SetupDate is double d) { var set = DateTimeOffset.FromUnixTimeSeconds((long)d).LocalDateTime; o.Add(("Set up", $"{set:MMMM d, yyyy}, {Age(set)} ago")); }
            return o;
        }
    }
    static string Age(DateTime since)
    {
        var months = (DateTime.Now.Year - since.Year) * 12 + DateTime.Now.Month - since.Month;
        if (months < 1) return $"{Math.Max(1, (DateTime.Now - since).Days)} days";
        if (months < 24) return $"{months} month{(months == 1 ? "" : "s")}";
        return months % 12 >= 6 ? $"{months / 12}½ years" : $"{months / 12} years";
    }

    /// How it has held up: how long it's been on, and the battery's age.
    public List<(string name, string value)> Wear
    {
        get
        {
            var up = Vitals.Uptime; var o = new List<(string, string)> { ("On for", $"{Vitals.Span(up)}{(up > 7 * 86_400 ? ". A restart would clear out what's stuck." : "")}"), ("Heartbeats since then", $"about {(long)(up / 60 * Math.Max(Vitals.Bpm, 40)):N0}") };
            if (Vitals.Snap.Battery is { } b) { if (b.Health is double h) o.Add(("Battery holds", $"{h:0}% of what it did when new")); if (b.Cycles is int c) o.Add(("Battery charged", $"{c} of about 1,000 times")); }
            return o;
        }
    }

    protected override UIElement Build() => Ui.Page("Hardware", Sentence, null, Ui.Btn("Drive Health", () => Shell.Go("tool:diskhealth")), new UIElement?[]
    {
        new Live(() => Ui.Rows(Lines.Select(l => (UIElement)Ui.Line(l)).Append(
            Ui.Line(new Reading("net", "Network", Math.Min(1, (Vitals.Snap.NetIn + Vitals.Snap.NetOut) / 12_500_000), null, false, false, Fmt.Rate(Vitals.Snap.NetIn), "coming in", $"{Fmt.Rate(Vitals.Snap.NetOut)} going out", "The bar is full at 100 Mbps.", () => NetDetail.Show(Shell)))))),
        new Adapt(narrow =>
        {
            UIElement a = Ui.Section("What's inside", null, Parts.Select(p => (UIElement?)Ui.Fact(p.name, p.value)).ToArray()), b = Ui.Section("How it's held up", null, Wear.Select(p => (UIElement?)Ui.Fact(p.name, p.value)).ToArray());
            if (narrow) return Ui.V(0, a, b);
            var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(28) }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.Children.Add(a); Grid.SetColumn(b, 2); g.Children.Add(b); return g;
        }),
    });
}
