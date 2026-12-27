using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class SavePointSkin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), ToolsHub t => Hub(t), _ => base.Takeover(page) };

    /// The buttons at the right of the message window, for the page that's open.
    internal UIElement? Beside(PageBase? page) => page switch
    {
        HomePage h => Ui.H(6, h.Actions.Where(a => a.Id != "space").Select(a => (UIElement)Act(a, true)).ToArray()), HeartPage h => Plate("Health History", () => h.Shell.Go("tool:history"), icon: "history"), CleanPage c => null, _ => null,
    };
    static ScrollViewer Roll(params (FrameworkElement e, double grow)[] parts) { var f = new Fill(0); foreach (var (e, grow) in parts) f.Add(e, grow); return f.Scroller(default); }

    /// The heart in its well with the bar that fills between beats; the line itself goes above the window's shadow.
    static (FrameworkElement well, FrameworkElement line) Trace(PulseSize size, double tall, Func<double> left, double top)
    {
        var bar = new BeatBar { Height = 6, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(2) }; var well = new Grid { Height = tall, Children = { new Box { Part = Part.Well }, bar } };
        var line = new Border { Child = Ui.Pulse(size), ClipToBounds = true, Height = tall - 12, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(2 + left(), top + 2, 0, 0) }; well.SizeChanged += (_, e) => line.Width = Math.Max(0, e.NewSize.Width - 4); return (well, line);
    }
    sealed class BeatBar : FrameworkElement
    {
        double last = -1; public BeatBar() { Loaded += (_, _) => { CompositionTarget.Rendering -= Tick; CompositionTarget.Rendering += Tick; }; Unloaded += (_, _) => CompositionTarget.Rendering -= Tick; }
        void Tick(object? s, EventArgs e) { if (!IsVisible) return; var f = PulseLine.Still || Look.ReduceMotion ? 0.54 : BeatClock.Beats % 1; var x = Math.Round(ActualWidth * f / 2) * 2; if (x == last) return; last = x; InvalidateVisual(); }
        // full at the spike, which sits at 0.42 of a beat
        protected override void OnRender(DrawingContext dc) { Px(dc, Pit, 0, 0, ActualWidth, 6); if (last < 0) return; var f = (last / Math.Max(1, ActualWidth) + 0.58) % 1; if (PulseLine.Still || Look.ReduceMotion) f = 0.54; var x = Math.Round(ActualWidth * f / 2) * 2; if (f < 0.06 && !PulseLine.Still) { Px(dc, Ivory, 0, 0, ActualWidth, 6); return; } Px(dc, Teal, 0, 0, x, 3); Px(dc, C(0x29A584), 0, 3, x, 3); }
    }

    // MARK: Home: the party screen

    public override UIElement Home(HomePage h) => new Adapt(narrow => Party(h, narrow), Wide);

    UIElement Party(HomePage h, bool narrow)
    {
        var parts = new List<(FrameworkElement, double)>(); var need = h.Waiting.FirstOrDefault(); FrameworkElement top;
        var lead = narrow ? Ui.V(-2, Say(HomePage.Greeting + ".", Gold), Name(h.Sentence, null, true)) : (FrameworkElement)new WrapPanel { Children = { Name(HomePage.Greeting + ".", Gold, true).Also(t => t.Margin = new Thickness(0, 0, 16, 0)), Name(h.Sentence, null, true) } };
        if (need != null)
        {
            var go = Plate(need.Button, need.Act, true, big: true, h: narrow ? 42 : 52); if (go.Content is Words) go.Width = Math.Max(narrow ? 124 : 168, need.Button.Length * 16 + 36); go.Uid = "hand"; go.VerticalAlignment = VerticalAlignment.Center; var say = Ui.V(narrow ? 0 : 4, lead, Say(need.Title.TrimEnd('.') + ".", null, true)); var later = need.Later != null ? Plate("Not Now", need.Later) : null; if (later != null) { later.Margin = new Thickness(8, 0, 0, 0); later.VerticalAlignment = VerticalAlignment.Center; }
            if (narrow) { var keys = Ui.H(0, go); if (later != null) keys.Children.Add(later); top = Ui.V(8, say, keys); }      // beside them the words would have no room
            else { var d = new DockPanel(); go.Margin = new Thickness(48, 0, 0, 0); if (later != null) { DockPanel.SetDock(later, Dock.Right); d.Children.Add(later); } DockPanel.SetDock(go, Dock.Right); d.Children.Add(go); d.Children.Add(say); top = d; }
        }
        else top = Ui.V(4, lead, Say("Nothing needs you right now.", Blue));
        AutomationProperties.SetHeadingLevel(top, AutomationHeadingLevel.Level1); parts.Add((new Pane16(top).Also(p => p.MinHeight = narrow ? 112 : 96), 0));
        foreach (var n in h.Waiting.Skip(1)) parts.Add((new Pane16(NeedRow(n)), 0)); if (Needs.Count > h.Waiting.Count) parts.Add((new Pane16(Link("See All in Alerts", () => h.Shell.Go("tool:alerts"))), 0)); if (h.Notices() is { Count: > 0 } notes) parts.Add((new Pane16(Rows(notes)), 0));

        var (well, line) = Trace(PulseSize.Big, 92, () => 0, 0); var a = new Grid(); foreach (var r in new[] { 92.0, 12, 112, 4 }) a.RowDefinitions.Add(new RowDefinition { Height = new GridLength(r) }); a.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var beat = Cols(-1, 160); At(beat, new Press(Part.Act, well, () => h.Shell.Go("heart"), "Heart. One heartbeat for the whole computer.") { HorizontalContentAlignment = HorizontalAlignment.Stretch }, 0); var digits = new Digits($"{Vitals.Bpm:0}"); var word = Name(Vitals.Word, Beat(Vitals.Bpm));
        At(beat, new Live(() => Ui.V(4, Say("Heart", Gold), Ui.H(10, new Digits($"{Vitals.Bpm:0}"), Ui.V(-8, Name("bpm", Blue), Vitals.Word.Length > 5 ? Say(Vitals.Word, Beat(Vitals.Bpm)).Also(t => t.Margin = new Thickness(0, 6, 0, 0)) : Name(Vitals.Word, Beat(Vitals.Bpm))))).Also(v => v.Margin = new Thickness(14, 0, 0, 0))), 1); a.Children.Add(beat);
        var me = new Live(() =>
        {
            var g = Cols(120, -1); At(g, Leader().Also(l => { l.HorizontalAlignment = HorizontalAlignment.Left; l.VerticalAlignment = VerticalAlignment.Top; }), 0); var v = new StackPanel(); v.Children.Add(Ui.Row(Name(Vitals.Computer, Gold), Say($"Health {HeartPage.Health} of 100", Blue).Also(t => t.VerticalAlignment = VerticalAlignment.Center)).Also(r => r.Height = 28));
            foreach (var r in h.Lines.Take(3)) v.Children.Add(PartyLine(r)); At(g, v, 1); return g;
        }); Grid.SetRow(me, 2); a.Children.Add(me); var cut = Line2(0, 0); Grid.SetRow(cut, 3); a.Children.Add(cut);
        var apps = new Live(() =>
        {
            var all = Vitals.RealApps.OrderByDescending(x => x.Memory).Take(narrow ? 2 : 4).ToList(); var most = Math.Max(1.0, all.Select(x => (double)x.Memory).DefaultIfEmpty(1).Max()); var v = new StackPanel(); v.Children.Add(Ui.Row(Say("Busiest apps", Gold), Say("by memory", Blue)).Also(r => r.Margin = new Thickness(0, 6, 0, 0))); var u = new System.Windows.Controls.Primitives.UniformGrid { Columns = 2, Margin = new Thickness(-6, 0, -6, 0) }; var style = Style(all.Select(x => x.Name), narrow ? 170 : 146);
            foreach (var x in all) { var g = Cols(84, -1); g.Height = 80; At(g, Portrait(x).Also(p => p.HorizontalAlignment = HorizontalAlignment.Left), 0); At(g, Ui.V(0, Ui.Lbl(x.Name, style).Also(t => t.Height = style == 13 ? 28 * K : 32), new Bar16("mem", x.Memory / most), Say($"{Fmt.Ram(x.Memory)} memory", Blue)).Also(s => s.VerticalAlignment = VerticalAlignment.Center), 1); u.Children.Add(new Press(Part.Act, g, () => { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); }, $"{x.Name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0}% of the processor.") { Padding = new Thickness(6, 2, 8, 2), HorizontalContentAlignment = HorizontalAlignment.Stretch }); } v.Children.Add(u); return v;
        }); Grid.SetRow(apps, 4); a.Children.Add(apps);
        FrameworkElement one = new Pane16(a).Also(p => p.Over.Children.Add(line)), two = new Pane16(Day16(h)); if (Slot("home", h) is FrameworkElement extra) parts.Add((new Pane16(extra), 0));
        if (narrow) { parts.Add((one, 0)); parts.Add((two, 0)); parts.Add((new Pane16(Beside(h)!), 0)); return Roll(parts.ToArray()); }
        var both = Cols(-1.52, -1); At(both, one, 0); At(both, two, 1); parts.Add((both, 1)); return Roll(parts.ToArray());
    }
    FrameworkElement PartyLine(Reading r)
    {
        var g = Cols(36, 80 * K, -1, 116 * K); g.Height = 26; At(g, PicFor(r.Id).Also(i => i.HorizontalAlignment = HorizontalAlignment.Left), 0); void Mid(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; At(g, e, c); } Mid(Ui.Lbl(r.Name, 13), 1); Mid(new Bar16(r.Id, r.Fraction, r.Mark, r.Past), 2);
        var say = r.Id == "disk" ? $"{r.Value} free" : r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]} {r.Of[5..]}" : r.Value; Mid(Say(say, r.Past ? Rose : Ivory).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 3); return new Press(Part.Line, g, r.Open, $"{r.Name}, {say}") { ToolTip = $"{(r.Who.Length > 0 ? r.Who + ". " : "")}{r.Tip}", Padding = new Thickness(4, 0, 4, 0), Margin = new Thickness(-4, 0, -4, 0) };
    }
    FrameworkElement Day16(HomePage h)
    {
        var v = new StackPanel(); void Cut() { if (v.Children.Count > 0) v.Children.Add(Line2(6, 6)); }
        if (HomePage.Shown("home.screentime"))
        {
            var d = HomePage.Day(); var most = Math.Max(1, d.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); v.Children.Add(Ui.Row(Say("Screen time, last 24 hours", Gold), Say(Fmt.Span(d.Screen)))); v.Children.Add(new Border { Height = 4 });
            foreach (var a in d.Apps.Take(4)) { var g = Cols(108 * K, -1, 66 * K); At(g, Say(a.Name), 0); At(g, new Bar16("hot", a.Secs / most, tall: 12), 1); At(g, Say(Fmt.Span(a.Secs)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); v.Children.Add(g); }
            Cut(); v.Children.Add(Say("Heart, last 24 hours", Gold)); v.Children.Add(Say($"Average {d.Average:0}, highest {d.High:0}{(d.HighAt is DateTime t2 ? $" at {t2:h:mm tt}" : "")}")); v.Children.Add(new Press(Part.Act, new Land(d.Heart.Select(p => p.bpm).ToList(), 50, Math.Max(118, d.High + 4)) { Height = 40 }, () => h.Shell.Go("tool:history"), "Heart, last 24 hours. Opens Health History.") { HorizontalContentAlignment = HorizontalAlignment.Stretch, Margin = new Thickness(0, 2, 0, 0) });
        }
        if (HomePage.Shown("home.recent"))
        {
            Cut(); v.Children.Add(Say("Recent files", Gold)); foreach (var f in HomePage.Recent.Take(4)) v.Children.Add(new Press(Part.Line, Ui.Row(Ui.H(8, Ui.FileIcon(f.Path, false, 18), Ui.Lbl(f.Name, 13)), Say(f.When, Blue).Also(t => t.VerticalAlignment = VerticalAlignment.Center)), () => h.OpenRecent(f), $"{f.Name}. Changed {f.When}.") { Height = 28, Padding = new Thickness(4, 0, 4, 0), Margin = new Thickness(-4, 0, -4, 0) });
            if (HomePage.Recent.Count == 0) v.Children.Add(Say("Files you open show up here.", Blue, true));
        }
        if (HomePage.OldDownloads is var (n, bytes) && n > 0) { Cut(); v.Children.Add(new Press(Part.Line, Ui.H(8, Icon("tidy", 14, null), Ui.V(-3, Say("Downloads", Gold), Say($"{Fmt.Gb(bytes)} not opened in 90 days"))), () => h.Shell.Go("tool:tidy"), "Tidy Downloads. Sorts them into folders, and you can undo it.") { Padding = new Thickness(4, 0, 4, 0), Margin = new Thickness(-4, -4, -4, 0) }); }
        return v;
    }

    // MARK: Heart

    UIElement Heart(HeartPage h)
    {
        var (well, line) = Trace(PulseSize.Heart, K > 1 ? 204 : 156, () => 0, 26); var top = new Grid(); top.RowDefinitions.Add(new RowDefinition { Height = new GridLength(26) }); top.RowDefinitions.Add(new RowDefinition { Height = new GridLength(K > 1 ? 206 : 158) });
        top.Children.Add(new Live(() => Ui.H(14, Say("Heart", Gold), Say(HeartPage.Sentence, Blue)))); var g = Cols(-1, K > 1 ? 270 : 188); At(g, well, 0); g.ToolTip = null;
        At(g, new Live(() =>
        {
            var d = HomePage.Day(); var v = new StackPanel { Margin = new Thickness(18, 0, 0, 0) }; v.Children.Add(Ui.H(10, new Digits($"{Vitals.Bpm:0}"), Ui.V(-8, Name("bpm", Blue), Vitals.Word.Length > 5 ? Say(Vitals.Word, Beat(Vitals.Bpm)) : Name(Vitals.Word, Beat(Vitals.Bpm))))); v.Children.Add(Line2(6, 4)); void F(string a, string b) => v.Children.Add(Ui.Row(Say(a, Gold), Say(b)));
            F("Health", $"{HeartPage.Health} of 100"); F("Average", $"{d.Average:0}"); F("Highest", $"{d.High:0}"); if (d.HighAt is DateTime t) v.Children.Add(Say($"{(t.Date == Vitals.Now.Date ? "today" : "yesterday")}, {t:h:mm tt}", Blue)); var (lo, hi) = HeartPage.Lately90; v.ToolTip = $"{lo} to {hi} bpm in the last 90 seconds. {HeartPage.OnFor}, {char.ToLowerInvariant(HeartPage.Since[0])}{HeartPage.Since[1..]}."; return v;
        }), 1); Grid.SetRow(g, 1); top.Children.Add(g); var pane = new Pane16(top); pane.Over.Children.Add(line); pane.MinHeight = K > 1 ? 268 : 220;
        var drive = new Live(() => { var v = new StackPanel(); v.Children.Add(Say("What's driving it", Gold)); foreach (var (r, i) in h.Lines.Select((r, i) => (r, i))) v.Children.Add(Line(r).Also(e => { if (i == 0) e.Uid = "hand"; })); v.Children.Add(Say("The white mark is where Triage speaks up.", Blue).Also(t => t.Margin = new Thickness(0, 6, 0, 0))); if (h.Tips is { Count: > 0 } tips) v.Children.Add(Section("Try this", null, Rows(tips.Select(t => (UIElement?)Item(Icon(t.Symbol, 14, null), t.Title, t.Detail, t.ActionLabel != null ? Plate(t.ActionLabel, () => t.Action?.Invoke()) : null, null, "plain"))))); return v; });
        var who = new Live(() =>
        {
            var v = new StackPanel(); v.Children.Add(Say("Processor: apps using the most", Gold).Also(t => t.Margin = new Thickness(0, 0, 0, 4))); var apps = Vitals.RealApps.OrderByDescending(a => a.Cpu).Take(3).ToList(); var most = Math.Max(1, apps.Select(a => a.Cpu).DefaultIfEmpty(1).Max());
            var style = Style(apps.Select(a => a.Name), 160); foreach (var a in apps) { var app = a; var row = Cols(84, -1, 0); row.Height = 73; At(row, Portrait(a).Also(p => p.HorizontalAlignment = HorizontalAlignment.Left), 0); At(row, Ui.V(0, style == 13 ? Say(a.Name) : Name(a.Name), new Bar16("cpu", a.Cpu / most), Say($"{a.Cpu:0.#}% processor", Blue)).Also(s => { s.VerticalAlignment = VerticalAlignment.Center; s.Margin = new Thickness(0, 0, 12, 0); }), 1); At(row, Plate("Quit", () => { if (!Demo.On) { Monitor.Shared.Quit(app); h.Shell.Toast($"Asked {app.Name} to quit"); } }, big: true, h: 38, tip: $"Asks {a.Name} to close the normal way, so it can offer to save."), 2); v.Children.Add(row); }
            v.Children.Add(Line2(6, 6)); var b = Cols(-1, 8, -1.15); At(b, Plate("Apps", () => h.Shell.Go("apps"), icon: "apps", big: true).Also(p => p.HorizontalAlignment = HorizontalAlignment.Stretch), 0); At(b, Plate("Hardware", () => h.Shell.Go("hardware"), icon: "hardware", big: true).Also(p => p.HorizontalAlignment = HorizontalAlignment.Stretch), 2); v.Children.Add(b); if (Slot("heart.foot", h) is FrameworkElement x) v.Children.Add(x); return v;
        });
        return new Adapt(narrow => { foreach (var e in new FrameworkElement[] { pane, drive, who }) Loose(e); if (narrow) return Roll((pane, 0), (new Pane16(drive), 0), (new Pane16(who), 1)); var both = Cols(-1.2, -1); At(both, new Pane16(drive), 0); At(both, new Pane16(who), 1); return Roll((pane, 0), (both, 1)); }, Wide);
    }
    static void Loose(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; }

    // MARK: Free Up Space

    readonly HashSet<string> shown = new();
    UIElement Space(CleanPage c) => new Adapt(narrow =>
    {
        var v = new StackPanel(); v.Children.Add(Say(c.Working ?? (c.AllMeasured ? c.Total > 0 ? $"Tick what can go. {Fmt.Gb(c.Total)} in all." : "There's nothing to clear." : "Looking for things that could go."), Gold)); if (c.Done() is FrameworkElement done) v.Children.Add(done.Also(d => d.Margin = new Thickness(0, 4, 0, 6))); var most = Math.Max(1.0, c.Groups.Select(t => (double)t.Size).DefaultIfEmpty(1).Max());
        foreach (var t in c.Groups)
        {
            var on = c.IsTicked(t); var g = Cols(36, 40, -1, 0); var tick = Tick(on, c.IsPartly(t), 26, () => c.Toggle(t), t.Title); tick.VerticalAlignment = VerticalAlignment.Top; tick.Margin = new Thickness(0, 5, 0, 0); tick.HorizontalAlignment = HorizontalAlignment.Left; At(g, tick, 0); var pic = Icon(t.Symbol, 14, null); pic.VerticalAlignment = VerticalAlignment.Top; pic.HorizontalAlignment = HorizontalAlignment.Left; At(g, pic, 1);
            var s = new StackPanel(); s.Children.Add(Ui.Row(Ui.Lbl(t.Title, 16), Name(!c.Measured(t) ? "Counting" : Fmt.Gb(t.Size)))); s.Children.Add(new Bar16(on ? "hot" : "disk", t.Size / most, tall: 12)); s.Children.Add(Say(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail, Blue).Also(x => x.ToolTip = t.Detail)); At(g, s, 2);
            void Open() { if (!shown.Remove(t.Id)) shown.Add(t.Id); c.RenderKeepingScroll(); }
            if (t.Parts.Count > 0) At(g, IconButton(shown.Contains(t.Id) ? "up" : "down", Open, shown.Contains(t.Id) ? "Hide what's in it" : "See what's in it", 11, false).Also(b => b.Margin = new Thickness(10, 0, 0, 0)), 3);
            var row = new Press(Part.Line, g, () => c.Toggle(t), $"{t.Title}. {t.Detail}") { Padding = new Thickness(6, 2, 6, 6), Margin = new Thickness(-6, 0, -6, 0), Uid = on ? "hand" : "" }; row.ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } }; v.Children.Add(row); if (!shown.Contains(t.Id)) continue;
            var list = new StackPanel { Margin = new Thickness(36, 0, 0, 8) }; list.Children.Add(Ui.Row(Say($"{ToolPages.Plural(t.Parts.Count, "thing")}, biggest first", Blue), Ui.H(4, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))));
            foreach (var part in t.Parts.Take(300)) { var p = part; var r = Cols(34, 38, -1, 0, 40); r.MinHeight = 32; void M(FrameworkElement e, int col) { e.VerticalAlignment = VerticalAlignment.Center; At(r, e, col); } M(Tick(c.PartPicked(t, p), false, 26, () => c.TogglePart(t, p), p.Name), 0); M(Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 20), 1); M(Say(p.Name).Also(x => x.ToolTip = p.Path), 2); M(Say(Fmt.Gb(p.Size)), 3); M(IconButton("send", () => Platform.Reveal(p.Path), "Show in File Explorer", 11, false).Also(b => b.HorizontalAlignment = HorizontalAlignment.Right), 4); list.Children.Add(r); }
            if (t.Parts.Count > 300) list.Children.Add(Say($"And {t.Parts.Count - 300:N0} smaller things, {Fmt.Gb(t.Parts.Skip(300).Sum(x => x.Size))}.", Blue)); v.Children.Add(list);
        }
        if (Slot("clean.done", c) is FrameworkElement extra) v.Children.Add(extra); var go = Plate(c.ButtonText, c.ClearPicked, true, big: c.ButtonText.Length < 16, h: 44); go.IsEnabled = c.CanClear; go.MinWidth = 264;
        var foot = Ui.V(4, Line2(4, 4), Ui.Row(Ui.H(16, Name("Ticked"), Name(Fmt.Gb(c.PickedBytes), Gold)).Also(x => x.VerticalAlignment = VerticalAlignment.Center), go), Say("Your own files go to the Recycle Bin first, and you can undo that. The space comes back when the bin is emptied. Caches are deleted now, and your apps make new ones.", Blue, true).Also(t => t.Margin = new Thickness(0, 6, 0, 0)));
        var main = new DockPanel(); DockPanel.SetDock(foot, Dock.Bottom); main.Children.Add(foot); main.Children.Add(Ui.Scroller(v)); if (narrow) return new Pane16(main); var both = Cols(-1, 320 * (K > 1 ? 1.15 : 1)); At(both, new Pane16(main), 0); At(both, new Pane16(Drive(c)), 1); return both;
    }, Wide);
    static FrameworkElement Drive(CleanPage c)
    {
        var s = Vitals.Snap; var total = Math.Max(1, s.DiskTotal); var v = new StackPanel(); v.Children.Add(Ui.Row(Say("This PC's drive", Gold), Say(Fmt.Gb(s.DiskTotal), Blue))); v.Children.Add(new Squares(s.DiskUsedFraction, c.Total / (double)total) { Height = 200, Width = 280, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 6) }); v.Children.Add(Say($"Each square is about {total / 1e11:0} GB.", Blue)); v.Children.Add(new Border { Height = 8 });
        void Key(int k, string t, string n) => v.Children.Add(Ui.Row(Ui.H(10, Sprite($"art/key{k}.png", 18, 18), Say(t)), Say(n)).Also(r => r.Margin = new Thickness(0, 2, 0, 2))); Key(0, "In use", Fmt.Gb(s.DiskTotal - s.DiskFree)); Key(1, "Of that, could go", Fmt.Gb(c.Total)); Key(2, "Free now", Fmt.Gb(s.DiskFree));
        v.Children.Add(Line2(6, 6)); v.Children.Add(Say("Free after the bin is emptied", Gold)); v.Children.Add(Name(Fmt.Gb(s.DiskFree + c.PickedBytes))); v.Children.Add(Line2(4, 8)); if (Current is SavePointSkin k) foreach (var (t, i, to) in new[] { ("Disk Map", "diskmap", "tool:diskmap"), ("Forgotten Files", "forgotten", "tool:forgotten") }) v.Children.Add(k.Plate(t, () => c.Shell.Go(to), icon: i).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Stretch; b.Margin = new Thickness(0, 0, 0, 6); })); return Ui.Scroller(v);
    }
    sealed class Squares : FrameworkElement
    {
        readonly double used, could; public Squares(double used, double could) { this.used = used; this.could = could; }
        protected override void OnRender(DrawingContext dc)
        {
            int full = (int)Math.Round(used * 100), go = could > 0 ? Math.Max(1, (int)Math.Round(could * 100)) : 0;
            for (var i = 0; i < 100; i++) { double x = i % 10 * 28, y = i / 10 * 20; var c = i < full - go ? new uint[] { 0x94D6FF, 0x4A84EF } : i < full ? new uint[] { 0xFFF79C, 0xFFB531 } : new uint[] { 0x1C4A5C, 0x103848 }; Px(dc, Black, x, y, 26, 18); Px(dc, C(c[1]), x + 2, y + 2, 22, 14); Px(dc, C(c[0]), x + 2, y + 2, 22, 2); }
        }
    }

    // MARK: Apps

    UIElement Apps(AppsPage a)
    {
        Live list = null!; list = new Live(() => new Adapt(n => Crew(a, n), 760)); a.Redraw = () => list.Refresh(); var field = Ui.Field(a.Words, "Find an app", 180); field.TextChanged += (_, _) => a.Words = field.Text;
        Press more = null!; more = Plate("More", () => Nav.Open(more, a.More()), icon: "more"); var d = new DockPanel(); var foot = Ui.V(4, Line2(4, 4), Ui.Row(new Live(() => Say($"{ToolPages.Plural(Vitals.RealApps.Count, "app")} open. {a.Sentence}", Blue)), Ui.H(8, field, more))); DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); d.Children.Add(Ui.Scroller(list)); return new Pane16(d);
    }
    UIElement Crew(AppsPage a, bool narrow)
    {
        narrow |= K > 1;
        double[] w = narrow || K > 1 ? new[] { 84, -1, 130 * K, 120 * K, 0.001, 108.0 } : new[] { 84, -1, 210, 144, 108, 108.0 }; var v = new StackPanel(); var all = a.Shown; var most = Math.Max(1.0, all.Where(x => !x.IsSystem).Select(x => (double)x.Memory).DefaultIfEmpty(1).Max());
        FrameworkElement Head(string t, string key) { var row = Ui.H(0, Ui.Lbl(t, 13)); if (a.SortedBy == key) row.Children.Add(Icon("down", 9, null)); return new Press(Part.Head, row, () => a.Sort(key), $"Sort by {t}") { HorizontalAlignment = HorizontalAlignment.Left, Height = 22 * K }; }
        var h = Cols(w); At(h, Head("App", "name"), 1); At(h, Head("Memory", "memory"), 2); At(h, Head("Processor", "cpu"), 3); if (!narrow) At(h, Say("90 seconds", Gold), 4); v.Children.Add(h); v.Children.Add(Line2(0, 2)); var first = true; var style = Style(all.Select(x => x.IsSystem ? "Windows" : x.Name), narrow ? 130 : 224);
        foreach (var x in all)
        {
            var app = x; var g = Cols(w); g.Height = 78; void Mid(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; At(g, e, c); } Mid((x.IsSystem ? Framed(Sprite("icons/computer.png", 64, 64), 64) : Portrait(x)).Also(p => p.HorizontalAlignment = HorizontalAlignment.Left), 0); var name = x.IsSystem ? "Windows" : x.Name; Mid(Ui.V(2, Ui.Lbl(name, style), Say(x.IsSystem ? "Keeps the lights on" : KindOf(x.Name), Blue)), 1);
            Mid(Ui.V(2, Say(Fmt.Ram(x.Memory)), new Bar16("mem", x.Memory / most) { Margin = new Thickness(0, 0, 18, 0) }), 2); Mid(Ui.V(2, Say($"{x.Cpu:0.#}%"), new Bar16("cpu", x.Cpu / 25, past: x.Cpu > 50) { Margin = new Thickness(0, 0, 18, 0) }), 3); if (!narrow) Mid(new Land(x.History, 0, Math.Max(20, x.History.DefaultIfEmpty(0).Max() * 1.1)) { Width = 92, Height = 60, HorizontalAlignment = HorizontalAlignment.Left }, 4);
            if (!x.IsSystem) Mid(Plate("Quit", () => a.Quit(app), big: true, h: 40, tip: $"Asks {x.Name} to close the normal way, so it can offer to save your work.").Also(b => b.HorizontalAlignment = HorizontalAlignment.Right), 5);
            var row = new Press(Part.Line, g, () => a.Open(app), $"{name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0.#}% of the processor.") { Padding = new Thickness(6, 2, 6, 2), Margin = new Thickness(-6, 0, -6, 2), Uid = first ? "hand" : "", ContextMenu = a.MenuFor(x) }; first = false; v.Children.Add(row); if (!a.IsOpen(x)) continue;
            foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var proc = p; var r = Cols(w); r.MinHeight = 28; At(r, Say($"{p.Name}, {p.Pid}", Blue).Also(t => t.ToolTip = p.Path), 1); At(r, Say(Fmt.Ram(p.Memory), Blue), 2); At(r, Say(Fmt.Pct(p.Cpu), Blue), 3); if (!x.IsSystem) At(r, Link("End", () => a.End(app, proc)).Also(l => l.HorizontalAlignment = HorizontalAlignment.Right), 5); v.Children.Add(r); }
        }
        return v;
    }

    // MARK: Tools: four windows

    UIElement Hub(ToolsHub t)
    {
        FrameworkElement Group((string group, List<ToolDef> tools) g)
        {
            var note = g.group switch { "Make room" => Leftovers.Total is double b and > 5e8 ? $"{Fmt.Gb(b)} could go" : "", "Speed up" => $"{ToolPages.Plural(Vitals.RealApps.Count, "app")} open", "Files and PDFs" => HomePage.OldDownloads is var (n, _) && n > 0 ? ToolPages.Plural(n, "old download") : "", _ => $"Health {HeartPage.Health} of 100" };
            var v = new StackPanel(); v.Children.Add(Ui.Row(Name(g.group, Gold), Say(note, Blue).Also(x => x.VerticalAlignment = VerticalAlignment.Center))); v.Children.Add(Line2(-2, 4)); var rows = (g.tools.Count + 1) / 2; var u = Cols(g.tools.Count > 8 ? -1.6 : -1, -1); u.Margin = new Thickness(-6, 0, -6, 0); for (var i = 0; i < rows; i++) u.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            for (var i = 0; i < g.tools.Count; i++) { var d = g.tools[i]; var tile = Tile(d.Symbol, d.Title, d.Blurb, () => t.Open(d)); tile.Height = g.tools.Count > 8 ? 35 : 38; tile.ContextMenu = t.MenuFor(d); if (d.Id == "clean") tile.Uid = "hand"; At(u, tile, i / rows, i % rows); } v.Children.Add(u); return new Pane16(v);
        }
        Live grid = null!; var find = Ui.Field(t.Query, "Find a tool", 200); find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        grid = new Live(() => new Adapt(n =>
        {
            var groups = t.Groups; if (groups.Count == 0) return new Pane16(Empty("tools", "No tool by that name.", "Try what you want done: rename, space, internet.", null)); var g = n ? Cols(-1) : Cols(-1, -1.06); for (var i = 0; i < groups.Count; i++) { var across = n ? 1 : 2; if (i % across == 0) g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(80 + 36 * Math.Max(3, groups.Skip(i).Take(across).Max(x => (x.tools.Count + 1) / 2)), GridUnitType.Star), MinHeight = 0 }); At(g, Group(groups[i]), i % across, i / across); } return g;
        }, 680), onTick: false);
        return Roll((grid, 1), (new Pane16(Ui.Row(Say("Every tool is also in Find, at the top.", Blue).Also(x => x.VerticalAlignment = VerticalAlignment.Center), find)), 0));
    }

    // MARK: Settings

    FrameworkElement? settings;
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var list = new StackPanel { Margin = new Thickness(-6, 0, -6, 0) }; foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(6, Icon(i.Icon, 14, null), on ? new Words(i.Title, true) : Ui.Lbl(i.Title, 16)), () => pick(i.Id), i.Title) { On = on, Height = 40 }); } KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        var g = Cols(256, -1); At(g, new Pane16(Ui.Scroller(list)), 0); At(g, new Pane16(Ui.Scroller(new Border { Child = body, Padding = new Thickness(0, 0, 26, 8) })), 1); settings = g; return g;
    }
    public override UIElement? Slot(string where, PageBase? page)
    {
        if (where != "appearance") return base.Slot(where, page); var top = Sky.Top; var c = new[] { top.r, top.g, top.b }; FrameworkElement One(string name, int i) => Setting(name, null, Ui.Slide(0, 31, c[i], v => $"{v:0}", v => c[i] = (int)Math.Round(v), 240, name, v => { c[i] = (int)Math.Round(v); if (c[0] == top.r && c[1] == top.g && c[2] == top.b) return; Store.Set("rpg.sky", string.Join(",", c)); Look.Reload(); }, 1));
        return Section("Window color", "0 to 31, as consoles counted. Text always stays easy to read.", One("Red", 0), One("Green", 1), One("Blue", 2), top == (9, 7, 20) ? null : Plate("Back to the first blue", () => { Store.Set("rpg.sky", (string?)null); Look.Reload(); }).Also(p => p.HorizontalAlignment = HorizontalAlignment.Left));
    }

    // MARK: Files

    public override bool OwnsFiles => true;
    public override bool FilesSays => false;
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        var t = Name(title, two && !active ? Blue : Ivory); t.VerticalAlignment = VerticalAlignment.Center; t.ToolTip = title; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); if (two && tools is Panel all) foreach (var w in all.Children.OfType<Panel>().SelectMany(p => p.Children.OfType<Press>())) if (w.Content is Panel { Children.Count: 2 } pair) { pair.Children[1].Visibility = Visibility.Collapsed; w.Padding = new Thickness(4, 0, 4, 0); w.ToolTip = AutomationProperties.GetName(w); }
        if (two) return Ui.V(4, Ui.H(8, nav, t), tools).Also(v => v.Margin = new Thickness(0, 0, 0, 6));
        var d = new DockPanel(); ((FrameworkElement)tools).VerticalAlignment = VerticalAlignment.Center; ((FrameworkElement)tools).Margin = new Thickness(10, 0, 0, 0); DockPanel.SetDock(tools, Dock.Right); d.Children.Add(tools); DockPanel.SetDock(nav, Dock.Left); d.Children.Add(nav); t.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t); ((FrameworkElement)path).Margin = new Thickness(14, 0, 0, 0); ((FrameworkElement)path).VerticalAlignment = VerticalAlignment.Center; d.Children.Add(path); d.SizeChanged += (_, e) => ((FrameworkElement)path).Visibility = e.NewSize.Width < 1000 ? Visibility.Collapsed : Visibility.Visible; return d;
    }
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var two = f.Panes.Count > 1; var g = new Grid(); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition()); if (!two) g.Children.Add(new Pane16(f.Panes[0].head, new Thickness(6, -2, 6, -2)));
        var wide = K > 1 ? 1.25 : 1; var row = Cols(192 * wide, -1, 0); Grid.SetRow(row, 1); g.Children.Add(row); if (f.Places is ScrollViewer { Content: StackPanel list } places) { list.Margin = new Thickness(0, 0, 0, 0); for (var i = 0; i < list.Children.Count; i++) if (list.Children[i] is TextBlock) { list.Children.RemoveAt(i); list.Children.Insert(i, Line2(6, 6).Also(l => l.Margin = new Thickness(6))); } else if (list.Children[i] is Press p) { p.Padding = new Thickness(4, 0, 2, 0); if (p.Content is DockPanel { Children.Count: > 1 } d && d.Children[0] is TextBlock n) { p.ToolTip = n.Text; n.Visibility = Visibility.Collapsed; } } places.VerticalScrollBarVisibility = ScrollBarVisibility.Hidden; At(row, new Pane16(places, new Thickness(0, 2, 0, 0)), 0); }
        var mid = new Grid(); foreach (var (head, body) in f.Panes) { mid.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel(); if (two) { DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); } d.Children.Add(body); At(mid, new Pane16(d), mid.ColumnDefinitions.Count - 1); } At(row, mid, 1);
        if (f.Preview is { } look) { var side = new Pane16(look) { Width = 240 * wide }; At(row, side, 2); void Fit() { var crowded = two && row.ActualWidth < 1200 * wide; var narrow = row.ActualWidth > 0 && row.ActualWidth < 850 * wide; Grid.SetColumn(side, narrow ? 1 : 2); side.HorizontalAlignment = HorizontalAlignment.Right; side.Visibility = crowded || narrow && !f.Picked() ? Visibility.Collapsed : Visibility.Visible; row.ColumnDefinitions[0].Width = new GridLength(crowded ? 0 : 192 * wide); } f.Refit = Fit; row.SizeChanged += (_, _) => Fit(); }
        return g;
    }
    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        var v = new StackPanel(); v.Children.Add(new Box(Part.Well, p.Picture) { Height = 116, Margin = new Thickness(0, 0, 0, 8) }); v.Children.Add(Say(p.Item.Name, Gold, true)); v.Children.Add(Say(p.Item.Size > 0 ? $"{Kinds.Say(p.Item.Kind)}, {Fmt.Bytes(p.Item.Size)}" : Kinds.Say(p.Item.Kind))); v.Children.Add(Say($"Changed {FilesPage.Short(p.Item.Modified)}", Blue)); v.Children.Add(Line2(6, 6));
        v.Children.Add(Say("Can I delete this?", Gold)); v.Children.Add(Say(p.Verdict, null, true).Also(t => t.Margin = new Thickness(0, 4, 0, 0)));
        var b = new StackPanel { Margin = new Thickness(0, 8, 0, 0) }; void Add(string t, Action act, bool main, string? icon) => b.Children.Add(Plate(t, act, main, icon, h: 36).Also(x => { x.HorizontalAlignment = HorizontalAlignment.Stretch; x.Margin = new Thickness(0, 0, 0, 6); x.Padding = new Thickness(4, 0, 4, 0); })); if (p.Level != "Don't touch") Add("Move to Recycle Bin", p.Trash, p.Level is "Safe to delete" or "Probably safe", null); Add("Open", p.Open, false, null); FrameworkElement more = null!; more = Plate("More", () => Nav.Open(more, p.Menu()), h: 36).Also(x => x.HorizontalAlignment = HorizontalAlignment.Stretch); b.Children.Add(more);
        var d = new DockPanel(); DockPanel.SetDock(b, Dock.Bottom); d.Children.Add(b); d.Children.Add(Ui.Scroller(v)); return d;
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) => base.TableRow(Fit(cols), cells, on, false).Also(r => Table.NamesFirst((Grid)r.Child, Fit(cols), K > 1 ? 122 : 172));
    /// Dots are narrow: a column takes what its name and its values need, and the names get the rest.
    static Col[] Fit(Col[] cols) => cols.Select(c => c.Width <= 0 || c.Title.Length == 0 ? c : c with { Width = c.SortKey == "date" ? K > 1 ? 96 : 104 : c.SortKey == "size" && c.Width < 96 ? K > 1 ? 86 : 78 : Math.Max(c.Width, c.Title.Length * 9 + 22) }).ToArray();
}
