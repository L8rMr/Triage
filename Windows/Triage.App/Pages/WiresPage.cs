using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using Triage.Wires;
using Triage.XRay;

namespace Triage.App;

/// Live Connections: who every app is connected to, as it happens.
public sealed class WiresPage : PageBase
{
    readonly WireWatch watch = new(); readonly HashSet<string> open = new(); readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(2) };
    List<WireApp>? apps; IReadOnlyDictionary<string, string> names = new Dictionary<string, string>(); string view = "app", find = ""; bool reading, asking, held; Live? list; string shown = "";
    public WiresPage(Shell s) : base(s)
    {
        clock.Tick += (_, _) => Read(); Loaded += (_, _) => { if (Demo.On) { (apps, names) = WiresDemo.Now(watch); open.Add(apps[0].Path); Render(); } else { clock.Start(); Read(); } }; Unloaded += (_, _) => clock.Stop();
    }
    static double Now => Demo.On ? new DateTimeOffset(Demo.Now).ToUnixTimeSeconds() : Time.Now;
    void Read()
    {
        if (reading || held || !Shell.IsVisible || Shell.WindowState == WindowState.Minimized) return; reading = true;
        Task.Run(() => { var w = WireReader.Read(); return (w, a: WireSay.Apps(w, XRayer.Made), n: WireReader.Names()); }).ContinueWith(t =>
        {
            reading = false; if (!t.IsCompletedSuccessfully || held) return; var first = apps == null; watch.Take(t.Result.w, Now); apps = t.Result.a; names = t.Result.n; if (first) { Render(); return; }
            // nothing changed: leave the page alone, so a click or a selection isn't lost
            if (Sign() != shown) list?.Refresh();
        }, TaskScheduler.FromCurrentSynchronizationContext());
    }
    string Sign() => string.Join("\n", (apps ?? new()).SelectMany(a => a.Wires).Select(w => w.Key + w.State + names.GetValueOrDefault(w.To))) + find + view + string.Join(",", open) + (long)(Now / 20);
    void Ask()
    {
        if (Demo.On || asking || apps == null) return; asking = true; Render(); var ips = apps.SelectMany(a => a.Wires).Select(w => w.To).Where(ip => !names.ContainsKey(ip)).Distinct().ToList(); var had = names.Count;
        WireReader.Ask(ips).ContinueWith(_ => { asking = false; names = WireReader.Names(); Render(); var n = names.Count - had; Shell.Toast(n > 0 ? $"Found {n:N0} more name{(n == 1 ? "" : "s")}." : "No more names to find."); }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    protected override UIElement Build()
    {
        if (apps == null) return ToolPages.Page("live", "Looking at who's connected.", null, null, new UIElement?[] { Ui.Waiting("Reading what Windows knows") });
        var field = Ui.Field(find, "App, name, or address", 180); Aid.SetSign(field, "filter"); field.TextChanged += (_, _) => { find = field.Text; list?.Refresh(); };
        var pick = Ui.Segments(new List<(string, string)> { ("app", "By app"), ("place", "By place") }, view, v => { view = v; Render(); });
        list = new Live(() => { shown = Sign(); return Body(); }, 0, false);
        return ToolPages.Page("live", WireSay.Headline(apps), null, Ui.H(8, field, pick), new UIElement?[] { list });
    }

    /// A whole sentence, on as many lines as it needs.
    internal static UIElement Warning(string text)
    {
        var d = new DockPanel { Margin = new Thickness(0, 7 * Look.Density, 0, 7 * Look.Density) }; var i = Ui.Icon("warning", 16, Look.Warn); i.Margin = new Thickness(0, 1, 12, 0); i.VerticalAlignment = VerticalAlignment.Top; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        d.Children.Add(Ui.T(text, 13).Also(t => { t.TextWrapping = TextWrapping.Wrap; t.TextTrimming = TextTrimming.None; })); return d;
    }

    UIElement Body()
    {
        var v = new StackPanel(); var all = apps ?? new(); var q = find.Trim(); bool Has(string s) => s.Contains(q, StringComparison.OrdinalIgnoreCase);
        var hit = q.Length == 0 ? all : all.Select(a => Has(a.Name) ? a : new WireApp { Name = a.Name, Path = a.Path, By = a.By, Wires = a.Wires.Where(w => Has(w.To) || Has(WireSay.Place(w, names)) || Has(WireSay.Whose(w.To)) || w.Port.ToString() == q).ToList() }).Where(a => a.Wires.Count > 0).ToList();
        var notes = WireSay.Notes(all); if (notes.Count > 0 && q.Length == 0) v.Children.Add(Ui.Section("Worth a look", "Facts, not a verdict. Plenty of good software does one of these.", Ui.Rows(notes.Take(8).Select(n => (UIElement?)Warning(n)))));
        if (watch.New.Count > 0 && q.Length == 0) v.Children.Add(Ui.Section("New since you opened this", null, Ui.Rows(watch.New.Take(6).Select(n => (UIElement?)Ui.Setting(n.App, $"{(n.In ? "From" : "To")} {(names.TryGetValue(n.To, out var nm) ? nm : n.To)}, port {n.Port}", Ui.T(XRaySay.Ago(Now - n.At), 12, color: Look.Secondary))))));
        if (view == "place") v.Children.Add(Ui.Section("Connected now", "Grouped by name, or by whose network it is.", Ui.Rows(WireSay.Places(hit, names).Take(200).Select(p => (UIElement?)Ui.Setting(p.place, string.Join(", ", p.apps.Take(6)) + (p.apps.Count > 6 ? $", and {p.apps.Count - 6} more" : ""), Ui.T(p.count.ToString("N0"), 13, color: Look.Secondary))))));
        else
        {
            var rows = new List<UIElement?>();
            foreach (var a in hit)
            {
                var app = a; var key = a.Path.Length > 0 ? a.Path : a.Name; var on = open.Contains(key) || q.Length > 0; var to = a.Wires.Select(w => w.To).Distinct().Count();
                rows.Add(Ui.Item(Ui.AppIcon(a.Path.Length > 0 ? a.Path : null, a.Name, 20), a.Name, a.Wires.Count == 1 ? WireSay.Place(a.Wires[0], names) : $"{a.Wires.Count:N0} connections to {to:N0} place{(to == 1 ? "" : "s")}", Ui.Icon(on ? "down" : "forward", 12, Look.Secondary), () => { if (!open.Remove(key)) open.Add(key); list?.Refresh(); }));
                if (!on) continue;
                foreach (var w in a.Wires.Take(80)) { var since = watch.Since(w); rows.Add(Ui.Setting(WireSay.Place(w, names), WireSay.About(w, names) + (since > 0 ? $", started {XRaySay.Ago(Now - since)}" : ""), Ui.T(w.State, 12, color: Look.Secondary)).Also(r => ((FrameworkElement)r).Margin = new Thickness(32, 0, 0, 0))); }
                if (a.Pid > 4) rows.Add(Ui.Setting("See all the way through it", $"Process {a.Pid}", Ui.Btn("X-Ray", () => { if (!Demo.On) XRayPage.Open(Shell, app.Pid); })).Also(r => ((FrameworkElement)r).Margin = new Thickness(32, 0, 0, 0)));
            }
            v.Children.Add(rows.Count > 0 ? Ui.Section("Connected now", null, Ui.Rows(rows)) : Ui.Note(q.Length > 0 ? "Nothing connected matches that." : "No app is connected to anything outside this PC."));
        }
        var end = Ui.H(8, Ui.Btn(held ? "Carry On" : "Hold Still", () => { held = !held; Render(); if (!held) Read(); }), Ui.Btn(asking ? "Asking" : "Find More Names", Ask).Also(b => b.ToolTip = "Asks your own DNS server for the names of these addresses."), Ui.Btn("Copy All", () => { ClipboardStore.Shared.CopyText(WireSay.Text(all, names)); Shell.Toast("Copied."); }));
        v.Children.Add(Ui.Section("About this list", "Names come from what Windows already looked up, and whose network it is from a list inside Triage, so nothing goes out unless you press Find More Names. Windows doesn't say who UDP goes to, so some video calls, games, and browser pages aren't here.", end.Also(e => e.HorizontalAlignment = HorizontalAlignment.Left)));
        return v;
    }
}

/// The made-up story in the pictures.
static class WiresDemo
{
    public static (List<WireApp>, IReadOnlyDictionary<string, string>) Now(WireWatch watch)
    {
        const string P = @"C:\Program Files\"; var now = new DateTimeOffset(Demo.Now).ToUnixTimeSeconds();
        var l = new List<Wire>
        {
            new(7120, "Google Chrome", P + @"Google\Chrome\Application\chrome.exe", "140.82.112.22", 443, "connected"), new(7120, "Google Chrome", P + @"Google\Chrome\Application\chrome.exe", "142.250.80.46", 443, "connected"), new(7120, "Google Chrome", P + @"Google\Chrome\Application\chrome.exe", "104.16.24.34", 443, "connected"),
            new(9310, "Slack", P + @"Slack\slack.exe", "3.68.12.40", 443, "connected"), new(9310, "Slack", P + @"Slack\slack.exe", "52.20.88.7", 443, "connected"), new(18432, "Node.js JavaScript Runtime", P + @"nodejs\node.exe", "192.168.1.24", 3000, "connected", true), new(4410, "Microsoft OneDrive", P + @"Microsoft OneDrive\OneDrive.exe", "20.189.173.1", 443, "connected"),
        };
        var late = new Wire(12040, "helper", @"C:\Users\Alex\AppData\Local\Temp\helper.exe", "203.0.113.9", 8080, "connected"); watch.Take(l, now - 600); watch.Take(l.Append(late).ToList(), now - 130); l.Add(late);
        return (WireSay.Apps(l, _ => new("signed", "Someone")), new Dictionary<string, string> { ["140.82.112.22"] = "github.com", ["142.250.80.46"] = "mail.google.com", ["104.16.24.34"] = "registry.npmjs.org", ["3.68.12.40"] = "wss-primary.slack.com", ["52.20.88.7"] = "files.slack.com", ["20.189.173.1"] = "skyapi.live.net", ["192.168.1.24"] = "alex-phone" });
    }
}
