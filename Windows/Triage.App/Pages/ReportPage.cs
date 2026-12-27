using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

/// GPU, fans, and sensors; the camera and mic; crashes; and browsers: a headline, then sections of rows (Core/Tools/Reports.cs).
public sealed class ReportPage : PageBase
{
    readonly string id;
    readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(2) };
    Report? report;
    bool busy;
    DateTime at;

    public ReportPage(Shell s, string id) : base(s)
    {
        this.id = id;
        clock.Tick += (_, _) => { if (report is { Live: > 0 } r && (DateTime.UtcNow - at).TotalSeconds >= r.Live - 0.1) Load(); };
        Loaded += (_, _) => { Load(); clock.Start(); };
        Unloaded += (_, _) => clock.Stop();
    }

    async void Load()
    {
        if (busy) return;
        busy = true;
        try { report = Demo.On ? Sample(id) : await Task.Run(() => Reports.Build(id)); }
        catch (Exception e) { report = new Report { Tone = "warn", Headline = "Couldn't read it: " + e.Message }; }
        finally { busy = false; at = DateTime.UtcNow; }
        RenderKeepingScroll();
    }

    static Brush? Tone(string t) => t switch { "bad" => Look.Warn, "warn" => Look.Heat, _ => null };

    protected override UIElement Build()
    {
        if (Demo.On && report == null) report = Sample(id);
        if (report is not { } r) return ToolPages.Page(id, "Looking.", null, null, Array.Empty<UIElement?>());
        // every page's headline is a sentence, whoever wrote it
        var say = r.Headline.TrimEnd().TrimEnd('.') + (r.Headline.TrimEnd().EndsWith('?') ? "" : ".");
        return ToolPages.Page(id, say, null, r.Live == 0 ? Ui.Btn("Look Again", () => { report = null; Render(); Load(); }) : null,
            r.Sections.Select(s => (UIElement?)Ui.Section(s.Title, null, s.Rows.Count > 0 ? Ui.Rows(s.Rows.Select(x => (UIElement?)Row(x))) : null, s.Note.Length > 0 ? Ui.Note(s.Note) : null)));
    }

    UIElement Row(RRow r)
    {
        var right = Ui.H(12);
        if (r.Bar is double f) right.Children.Add(Ui.Bar(Math.Clamp(f, 0, 1), past: r.Tone is "warn" or "bad", warn: r.Tone == "bad").Also(b => b.Width = 160));
        if (r.Value.Length > 0) right.Children.Add(Ui.T(r.Value, 13, FontWeights.SemiBold, Tone(r.Tone)).Also(t => t.MinWidth = r.Bar != null ? 56 : 0));
        foreach (var p in r.Picks ?? new()) right.Children.Add(Pick(r, p));
        if (r.On is bool on) right.Children.Add(Ui.Toggle("", on, _ => Do(new RAct(r.Flip, "", "")), r.Title));
        if (r.Act is { } a) right.Children.Add(Ui.Btn(a.Label, () => Do(a), small: true));
        return Ui.Item(null, r.Title, r.Sub, right, tone: r.Tone == "warn" && r.Value.Length == 0 ? "warm" : "plain");
    }

    /// "Over 90%": a drop-down of its choices. Its own window, so a fresh reading underneath doesn't close it.
    UIElement Pick(RRow r, RPick p)
    {
        var b = new Press(Part.Other, Ui.H(6, Ui.Lbl($"{p.Label} {p.Value}".Trim()), Ui.Icon("down", 9, null!)), null, $"{r.Title}, {p.Label} {p.Value}") { Height = Skin.Current.HeightOf(Part.Other, true) };
        b.Click += (_, _) =>
        {
            var m = new ContextMenu();
            foreach (var o in p.Options)
            {
                var i = new MenuItem { Header = o.Label, IsCheckable = true, IsChecked = o.Label == p.Value };
                i.Click += (_, _) => Do(new RAct(o.Id, "", ""));
                m.Items.Add(i);
            }
            Nav.Open(b, m);
        };
        return b;
    }

    void Do(RAct a)
    {
        if (a.Ask.Length > 0)
        {
            // the question itself, then what happens
            var cut = a.Ask.IndexOf('?'); var (q, then) = cut > 0 ? (a.Ask[..(cut + 1)], a.Ask[(cut + 1)..].Trim()) : (a.Label + "?", a.Ask);
            if (!Ui.Confirm(q, then, a.Label, Tools.Find(id)!.Title, danger: a.Danger)) return;
        }
        Task.Run(() => { try { return Reports.Act(id, a.Id); } catch (Exception e) { return e.Message; } })
            .ContinueWith(t => { Shell.Toast(t.Result); Load(); }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    /// Made-up rows for the build's pictures.
    public static Report Sample(string id) => id switch
    {
        "alerts" => new() { Headline = "Watching 3 things", Live = 5, Sections = { new("Tell me when", WatchKind.All.Select(k => { var on = k.Id is "cpu" or "disk" or "net"; return new RRow(k.Id, k.Title, k.Id switch { "cpu" => "12% right now", "mem" => "58% right now", "hot" => "Cool right now", "heart" => "64 bpm right now", "disk" => "412 GB free right now", "battery" => "Only when it isn't plugged in", _ => "It's up right now" }, On: on, Picks: on ? new List<RPick>().Also(l => { if (k.Limits.Length > 0) l.Add(new(k.What, k.LimitText(k.Limit), new())); if (k.Minutes.Length > 0) l.Add(new("For", WatchKind.ForText(k.For), new())); }) : null); }).ToList(), "You hear about it once, then not again until it has calmed down, and never twice in half an hour."),
            new("Where they go", new() { new("phones", "Send to my phones too", "iPhone, iPad, and Android, even with Triage closed.", On: true), new("test", "Try it", "Shows an alert here and on every phone.", Act: new("test", "Send a Test", "")) }, "Quiet hours in Settings, AI, hold these for your phones too. If the internet is down, your phones hear about it once it's back."),
            new("Lately", new() { new("p", "Processor over 90% for 5 minutes", "Video Exporter is using the most, 88%. Dec 21, 9:14 PM") }) } },
        "sensors" => new() { Headline = "Running fine. Graphics is at 61 °C", Live = 2, Sections = { new("NVIDIA GeForce RTX 4070", new() { new("l", "Usage", "The busiest part of the graphics chip", "46%", 0.46), new("m", "Graphics memory", "of 12 GB", "5.4 GB", 0.45), new("a", "Hades II", "Graphics use", "41%", 0.41), new("b", "Discord", "Graphics use", "2.1%", 0.02) }, "Driver 32.0.15.9159"),
            new("Fans", new() { new("f", "Graphics fan", "NVIDIA GeForce RTX 4070", "38%", 0.38) }, "Read only. Case and processor fans need a special driver on Windows, so they aren't here."), new("Temperatures", new() { new("g", "Graphics", "NVIDIA GeForce RTX 4070", "61 °C", 0.55) }, "Drive temperatures are in Drive Health.") } },
        "privacy" => CameraMic.Make(new() { new("camera", "Zoom", DateTime.Today.AddHours(9.7), null), new("mic", "Zoom", DateTime.Today.AddHours(9.7), null), new("mic", "Discord", DateTime.Today.AddHours(-3), DateTime.Today.AddHours(-2.2)) }),
        "crashes" => Crashes.Make(new() { new("Photoshop", DateTime.Now.AddDays(-2), "Crashed", Crashes.Why("c0000005", "")), new("Spotify", DateTime.Now.AddDays(-5), "Froze", "It stopped answering and was closed.") }),
        _ => new() { Headline = "1.9 GB of cache. 1 extension can read every site", Sections = { new("Google Chrome", new() { new("1", "Cache", "Saved copies of pages and pictures. Sites load a little slower the first time after clearing.", "1.9 GB", Act: new("", "Clear", "")), new("2", "Cookies", "What keeps you signed in to sites.", "4.2 MB", Act: new("", "Clear", "")), new("3", "Coupon Helper", "Extension · can read every site you visit", Tone: "warn"), new("4", "Dark Reader", "Extension") }, "Remove an extension from Google Chrome's own Extensions page.") } },
    };
}
