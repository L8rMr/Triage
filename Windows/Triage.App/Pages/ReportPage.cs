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
        try { report = await Task.Run(() => Reports.Build(id)); }
        catch (Exception e) { report = new Report { Tone = "warn", Headline = "Couldn't read it: " + e.Message }; }
        finally { busy = false; at = DateTime.UtcNow; }
        RenderKeepingScroll();
    }

    static Brush Tone(string t) => t switch { "bad" => Look.Warn, "warn" => Look.Heat, "ok" => Look.Good, _ => Look.Text };

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(report is { Live: 0 } ? Ui.Row(ToolPages.Title(id), Ui.Btn("Check Again", () => { report = null; Render(); Load(); }, small: true)) : ToolPages.Title(id));
        if (report is not { } r) { col.Children.Add(Ui.T("Checking…", 13, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 20, 0, 0))); return Ui.Scroll(col); }
        col.Children.Add(Ui.H(10, new System.Windows.Shapes.Ellipse { Width = 9, Height = 9, Fill = Tone(r.Tone), VerticalAlignment = VerticalAlignment.Center }, Ui.T(r.Headline, 15, FontWeights.SemiBold, wrap: true)).Also(h => h.Margin = new Thickness(0, 16, 0, 4)));
        foreach (var s in r.Sections)
        {
            col.Children.Add(Ui.Caps(s.Title).Also(t => t.Margin = new Thickness(0, 18, 0, 8)));
            if (s.Rows.Count > 0)
            {
                var rows = new StackPanel();
                foreach (var row in s.Rows)
                {
                    if (rows.Children.Count > 0) rows.Children.Add(new Border { Height = 1, Background = Look.Faint, Margin = new Thickness(0, 9, 0, 9) });
                    rows.Children.Add(Row(row));
                }
                col.Children.Add(Ui.Card(rows, 14));
            }
            if (s.Note.Length > 0) col.Children.Add(Ui.T(s.Note, 11, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(2, 7, 0, 0)));
        }
        return Ui.Scroll(col);
    }

    UIElement Row(RRow r)
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var left = Ui.V(2, Ui.T(r.Title, 13, FontWeights.Medium, wrap: true));
        if (r.Sub.Length > 0) left.Children.Add(Ui.T(r.Sub, 11, color: r.Tone == "warn" && r.Value.Length == 0 ? Look.Heat : Look.Secondary, wrap: true));
        g.Children.Add(left);
        var right = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(14, 0, 0, 0) };
        if (r.Value.Length > 0) right.Children.Add(Ui.T(r.Value, 13, FontWeights.SemiBold, Tone(r.Tone)));
        if (r.On is bool on) right.Children.Add(Ui.Toggle("", on, _ => Do(new RAct(r.Flip, "", ""))).Also(t => System.Windows.Automation.AutomationProperties.SetName(t, r.Title)));
        if (r.Act is { } a) right.Children.Add(Ui.Btn(a.Label, () => Do(a), small: true).Also(b => b.Margin = new Thickness(10, 0, 0, 0)));
        Grid.SetColumn(right, 1);
        g.Children.Add(right);
        if (r.Picks is { Count: > 0 } picks)
        {
            var line = new WrapPanel { Margin = new Thickness(0, 6, 0, 0) };
            foreach (var p in picks) line.Children.Add(Pick(r, p));
            left.Children.Add(line);
        }
        if (r.Bar is not double f) return g;
        return Ui.V(6, g, Ui.Bar(Math.Clamp(f, 0, 1), r.Tone == "plain" ? Look.Accent : Tone(r.Tone), 5));
    }

    /// "Over 90%": a button that opens its choices. The menu is its own window, so a fresh reading underneath doesn't close it.
    UIElement Pick(RRow r, RPick p)
    {
        var b = Ui.Btn($"{p.Label} {p.Value} ▾", () => { }, small: true);
        b.Margin = new Thickness(0, 0, 8, 0);
        System.Windows.Automation.AutomationProperties.SetName(b, $"{r.Title}, {p.Label} {p.Value}");
        b.Click += (_, _) =>
        {
            var m = new ContextMenu { PlacementTarget = b, Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom };
            foreach (var o in p.Options)
            {
                var i = new MenuItem { Header = o.Label, IsCheckable = true, IsChecked = o.Label == p.Value };
                i.Click += (_, _) => Do(new RAct(o.Id, "", ""));
                m.Items.Add(i);
            }
            m.IsOpen = true;
        };
        return b;
    }

    void Do(RAct a)
    {
        if (a.Ask.Length > 0 && MessageBox.Show(Window.GetWindow(this)!, a.Ask, "Triage", MessageBoxButton.OKCancel, a.Danger ? MessageBoxImage.Warning : MessageBoxImage.Question) != MessageBoxResult.OK) return;
        Task.Run(() => { try { return Reports.Act(id, a.Id); } catch (Exception e) { return e.Message; } })
            .ContinueWith(t => { Shell.Toast(t.Result); Load(); }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    /// Made-up rows for the build's pictures.
    public static Report Sample(string id) => id switch
    {
        "alerts" => new() { Headline = "Watching 3 things", Live = 5, Sections = { new("Tell me when", WatchKind.All.Select(k => { var on = k.Id is "cpu" or "disk" or "net"; return new RRow(k.Id, k.Title, k.Id switch { "cpu" => "12% right now", "mem" => "58% right now", "hot" => "Cool right now", "heart" => "64 bpm right now", "disk" => "412 GB free right now", "battery" => "Only when it isn't plugged in", _ => "It's up right now" }, On: on, Picks: on ? new List<RPick>().Also(l => { if (k.Limits.Length > 0) l.Add(new(k.What, k.LimitText(k.Limit), new())); if (k.Minutes.Length > 0) l.Add(new("For", WatchKind.ForText(k.For), new())); }) : null); }).ToList(), "You hear about it once, then not again until it has calmed down, and never twice in half an hour."),
            new("Where they go", new() { new("phones", "Send to my phones too", "iPhone, iPad, and Android, even with Triage closed.", On: true), new("test", "Try it", "Shows an alert here and on every phone.", Act: new("test", "Send a Test", "")) }, "Quiet hours in Settings › AI alerts hold these for your phones too. If the internet is down, your phones hear about it once it's back."),
            new("Lately", new() { new("p", "Processor over 90% for 5 minutes", "Video Exporter is using the most, 88%. Dec 21, 9:14 PM") }) } },
        "sensors" => new() { Headline = "Running fine. Graphics is at 61 °C", Live = 2, Sections = { new("NVIDIA GeForce RTX 4070", new() { new("l", "Usage", "The busiest part of the graphics chip", "46%", 0.46), new("m", "Graphics memory", "of 12 GB", "5.4 GB", 0.45), new("a", "Hades II", "Graphics use", "41%", 0.41), new("b", "Discord", "Graphics use", "2.1%", 0.02) }, "Driver 32.0.15.9159"),
            new("Fans", new() { new("f", "Graphics fan", "NVIDIA GeForce RTX 4070", "38%", 0.38) }, "Read only. Case and processor fans need a special driver on Windows, so they aren't here."), new("Temperatures", new() { new("g", "Graphics", "NVIDIA GeForce RTX 4070", "61 °C", 0.55) }, "Drive temperatures are in Drive Health.") } },
        "privacy" => CameraMic.Make(new() { new("camera", "Zoom", DateTime.Today.AddHours(9.7), null), new("mic", "Zoom", DateTime.Today.AddHours(9.7), null), new("mic", "Discord", DateTime.Today.AddHours(-3), DateTime.Today.AddHours(-2.2)) }),
        "crashes" => Crashes.Make(new() { new("Photoshop", DateTime.Now.AddDays(-2), "Crashed", Crashes.Why("c0000005", "")), new("Spotify", DateTime.Now.AddDays(-5), "Froze", "It stopped answering and was closed.") }),
        _ => new() { Headline = "1.9 GB of cache. 1 extension can read every site", Sections = { new("Google Chrome", new() { new("1", "Cache", "Saved copies of pages and pictures. Sites load a little slower the first time after clearing.", "1.9 GB", Act: new("", "Clear", "")), new("2", "Cookies", "What keeps you signed in to sites.", "4.2 MB", Act: new("", "Clear", "")), new("3", "Coupon Helper", "Extension · can read every site you visit", Tone: "warn"), new("4", "Dark Reader", "Extension") }, "Remove an extension from Google Chrome's own Extensions page.") } },
    };
}
