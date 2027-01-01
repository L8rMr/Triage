using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;

namespace Triage.App;

/// Apps: what's running, what each one takes, and a way to quit it.
public sealed class AppsPage : PageBase
{
    string sortKey = "memory"; bool asc;
    string filter = "", load = "all";
    readonly HashSet<string> open = new();
    Live? list;

    public AppsPage(Shell s) : base(s)
    {
        Loaded += (_, _) => Monitor.LiveApps = true;
        Unloaded += (_, _) => Monitor.LiveApps = false;
    }

    /// Home's Memory line and Speed Up open this sorted by what they're about.
    public override void Reopen(string route)
    {
        if (Store.Str("apps.sort") is not { } k) return;
        Store.Set("apps.sort", (string?)null); sortKey = k; asc = false; if (IsLoaded) Render(); else Child = null;
    }

    public string SortedBy => sortKey;
    public void SortBy(string key) { sortKey = key; asc = false; Render(); }
    public void Sort(string key) { Table.Toggle(ref sortKey, ref asc, key, key != "name"); Render(); }

    /// The apps in the order asked for, filtered.
    public List<AppUsage> Shown
    {
        get
        {
            IEnumerable<AppUsage> l = Vitals.Apps;
            if (filter.Length > 0) l = l.Where(a => a.Name.Contains(filter, StringComparison.OrdinalIgnoreCase) || a.Processes.Any(p => p.Name.Contains(filter, StringComparison.OrdinalIgnoreCase)));
            if (load == "busy") l = l.Where(a => a.Cpu >= 5);
            if (load == "heavy") l = l.Where(a => a.Memory >= 500_000_000);
            l = sortKey switch { "name" => l.OrderBy(a => a.Name, StringComparer.CurrentCultureIgnoreCase), "memory" => l.OrderBy(a => a.Memory), _ => l.OrderBy(a => a.Cpu).ThenBy(a => a.Memory) };
            return (asc ? l : l.Reverse()).OrderBy(a => a.IsSystem).ToList();      // Windows itself last: there's nothing to quit
        }
    }

    /// "Visual Studio is the busiest, and that's fine."
    public string Sentence
    {
        get
        {
            var top = Vitals.Apps.Where(a => !a.IsSystem && !Vitals.IsMe(a)).MaxBy(a => a.Cpu);
            if (top == null) return "Nothing is running.";
            if (top.Cpu < 2) return "Nothing is working hard.";
            return top.Cpu > 50 ? $"{top.Name} is taking {top.Cpu:0}% of the processor." : $"{top.Name} is the busiest, and that's fine.";
        }
    }

    public void Quit(AppUsage a, bool force = false)
    {
        if (Demo.On) return;
        if (a.Service) { Shell.Toast($"{a.Name} is a background service. Stop it in Windows' own Services."); return; }
        Monitor.Shared.Quit(a, force);
        Shell.Toast(force ? $"Closed {a.Name} without asking" : $"Asked {a.Name} to quit");
    }

    public ContextMenu MenuFor(AppUsage a)
    {
        var m = new ContextMenu();
        if (!a.IsSystem)
        {
            m.Items.Add(Shell.Menu("Quit", () => Quit(a)));
            m.Items.Add(Shell.Menu("Force Quit…", () => { if (Ui.Confirm($"Force {a.Name} to quit?", "It closes at once, and anything not saved in it is lost.", "Force Quit", "Apps", danger: true)) Quit(a, true); }));
            m.Items.Add(new Separator());
        }
        m.Items.Add(Shell.Menu(open.Contains(a.Id) ? "Hide Its Processes" : "Show Its Processes", () => Flip(a)));
        if (a.Processes.Count > 0) m.Items.Add(Shell.Menu("X-Ray", () => XRayPage.Open(Shell, a.Processes.OrderByDescending(p => string.Equals(p.Path, a.ExePath, StringComparison.OrdinalIgnoreCase)).ThenBy(p => p.Pid).First().Pid)));
        if (a.ExePath is { } path)
        {
            m.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Reveal(path)));
            m.Items.Add(Shell.Menu("Search the Web for It", () => Platform.Open("https://www.bing.com/search?q=" + Uri.EscapeDataString(a.Name + " " + System.IO.Path.GetFileName(path)))));
        }
        if (!a.IsSystem) m.Items.Add(Shell.Menu("Uninstall…", () => Shell.Go("tool:uninstaller")));
        return m;
    }
    void Flip(AppUsage a) => Open(a);
    void Again() { if (Redraw != null) Redraw(); else list?.Refresh(); }

    // for a skin that lays the page out itself
    public Action? Redraw;
    public bool IsOpen(AppUsage a) => open.Contains(a.Id);
    /// Show or hide its processes.
    public void Open(AppUsage a) { if (!open.Add(a.Id)) open.Remove(a.Id); Again(); }
    public string Load => load;
    public string Words { get => filter; set { filter = value; Again(); } }
    public bool Ascending => asc;
    /// Which apps to show, and where the processor and memory go.
    public ContextMenu More()
    {
        var m = new ContextMenu();
        foreach (var (id, label) in new[] { ("all", "All Apps"), ("busy", "Busy Ones Only"), ("heavy", "Only Ones Using Lots of Memory") }) { var i = Shell.Menu(label, () => { load = id; Again(); }); i.IsCheckable = true; i.IsChecked = load == id; m.Items.Add(i); }
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Where the Processor Goes", () => VitalDetail.Show(Shell, "cpu"))); m.Items.Add(Shell.Menu("Where the Memory Goes", () => VitalDetail.Show(Shell, "mem"))); m.Items.Add(Shell.Menu("App Uninstaller", () => Shell.Go("tool:uninstaller")));
        return m;
    }
    public void End(AppUsage a, ProcUsage p) { if (!Ui.Confirm($"End {p.Name}?", $"It's part of {a.Name}, which may close or misbehave without it.", "End It", "Apps", danger: true)) return; try { System.Diagnostics.Process.GetProcessById(p.Pid).Kill(); } catch { } }

    static Col[] Cols(bool narrow) => narrow ? new Col[] { new("", 40), new("App", 0, "name"), new("Processor", 84, "cpu", true), new("Memory", 84, "memory", true), new("", 84, null, true) }
        : new Col[] { new("", 40), new("App", 0, "name"), new("Processor", 110, "cpu", true), new("Memory", 110, "memory", true), new("Last 90 seconds, to 20%", 190), new("", 84, null, true) };

    protected override UIElement Build()
    {
        Redraw = null;
        var field = Ui.Field(filter, "Filter", 128); Aid.SetSign(field, "filter");
        field.TextChanged += (_, _) => { filter = field.Text; list!.Refresh(); };
        FrameworkElement more = null!;
        more = Ui.IconBtn("more", () => Nav.Open(more, More()), "More");
        var pick = Ui.Segments(new List<(string, string)> { ("cpu", "Processor"), ("memory", "Memory") }, sortKey, k => { sortKey = k; asc = false; Render(); });
        list = new Live(() => new Adapt(Rows));
        return Ui.Page("Apps", Sentence, null, Ui.H(8, field, pick, more), new UIElement?[]
        {
            new Adapt(n => Ui.V(0, Table.Header(Cols(n), sortKey, asc, Sort))), list,
            Ui.Note("Quit asks an app to close the normal way, so you can save first."),
        });
    }

    UIElement Rows(bool narrow)
    {
        var cols = Cols(narrow); var v = new StackPanel(); var total = Math.Max(Vitals.Snap.MemTotal, 1);
        foreach (var a in Shown)
        {
            var app = a; var name = a.IsSystem ? "Windows" : a.Name;
            var cells = new List<UIElement?>
            {
                a.IsSystem ? Ui.Icon("computer", 20, Look.Secondary) : Ui.AppIcon(a.ExePath, a.Name, 26), Ui.T(name, 14, FontWeights.SemiBold).Also(t => t.ToolTip = $"{a.Processes.Count} process{(a.Processes.Count == 1 ? "" : "es")}. Click to see {(a.Processes.Count == 1 ? "it" : "them")}."),
                Ui.T($"{a.Cpu:0}%", 14, a.Cpu > 50 ? FontWeights.SemiBold : FontWeights.Normal, a.Cpu > 50 ? Look.Warn : null), Ui.T(Fmt.Ram(a.Memory), 14, color: (double)a.Memory / total > 0.4 ? Look.Warn : null),
            };
            if (!narrow) cells.Add(Ui.Spark(a.History, 20, "app", 26).Also(x => x.HorizontalAlignment = HorizontalAlignment.Stretch));
            cells.Add(a.IsSystem ? null : Ui.Btn("Quit", () => Quit(app)));
            var row = Table.Row(cols, cells, click: () => Flip(app));
            row.MinHeight = 41 * Look.Density; row.ContextMenu = MenuFor(a);
            v.Children.Add(new Border { Child = row, BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 0, 1) });
            if (!open.Contains(a.Id)) continue;
            foreach (var p in a.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60))
            {
                var proc = p; var sub = new List<UIElement?> { null, Ui.T($"{p.Name}, {p.Pid}", 12, color: Look.Secondary).Also(t => t.ToolTip = p.Path), Ui.T(Fmt.Pct(p.Cpu), 12, color: Look.Secondary), Ui.T(Fmt.Ram(p.Memory), 12, color: Look.Secondary) };
                if (!narrow) sub.Add(null);
                sub.Add(a.IsSystem ? null : Ui.Link("End", () => End(app, proc)));
                v.Children.Add(Table.Row(cols, sub, click: () => XRayPage.Open(Shell, proc.Pid)));
            }
        }
        return v;
    }
}
