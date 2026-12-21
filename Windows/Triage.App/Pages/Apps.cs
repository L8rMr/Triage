using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// Apps: what's running now (with quit buttons), or what's installed (uninstall). Same two tabs as the Mac.
public sealed class AppsPage : PageBase
{
    string tab = Store.Str("apps.tab") ?? "running";
    string sortKey = "cpu"; bool asc;
    string filter = "";
    string load = "all";
    readonly HashSet<string> open = new();
    UninstallerPage? installed;

    public AppsPage(Shell s) : base(s)
    {
        Loaded += (_, _) => Monitor.LiveApps = tab == "running";
        Unloaded += (_, _) => Monitor.LiveApps = false;
    }

    static readonly Col[] Cols =
    {
        new("App", 0, "name"), new("Last 90 seconds", 130), new("CPU", 70, "cpu", true), new("Memory", 90, "memory", true), new("", 150, null, true),
    };

    protected override UIElement Build()
    {
        var seg = Ui.Segments(new List<(string, string)> { ("running", "Running now"), ("installed", "Installed · uninstall") }, tab, v =>
        {
            tab = v; Store.Set("apps.tab", v); Monitor.LiveApps = v == "running"; Render();
        });
        seg.HorizontalAlignment = HorizontalAlignment.Center;
        seg.Margin = new Thickness(0, 16, 0, 0);
        var dock = new DockPanel();
        DockPanel.SetDock(seg, Dock.Top);
        dock.Children.Add(seg);
        if (tab == "installed")
        {
            installed ??= new UninstallerPage(Shell);
            if (installed.Parent is Decorator d) d.Child = null;
            installed.Render();
            dock.Children.Add(new Border { Child = installed });
            return dock;
        }

        var head = new StackPanel { Margin = new Thickness(28, 18, 28, 0) };
        head.Children.Add(Ui.PageTitle("Apps", "Everything running, grouped by app. Click a row for its processes; quitting asks the app nicely first."));
        var field = Ui.Field(filter, "Filter apps", 240);
        field.TextChanged += (_, _) => { filter = field.Text; list.Refresh(); };
        var loads = Ui.Segments(new List<(string, string)> { ("all", "All"), ("busy", "Busy"), ("heavy", "Using lots of memory") }, load, v => { load = v; Render(); });
        head.Children.Add(Ui.H(12, field, loads).Also(x => x.Margin = new Thickness(0, 14, 0, 10)));
        head.Children.Add(Table.Header(Cols, sortKey, asc, k => { Table.Toggle(ref sortKey, ref asc, k, k != "name"); Render(); }));
        DockPanel.SetDock(head, Dock.Top);
        dock.Children.Add(head);
        list = new Live(Rows);
        dock.Children.Add(new ScrollViewer { Content = list, Padding = new Thickness(28, 0, 28, 20), VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        return dock;
    }

    Live list = null!;

    UIElement Rows()
    {
        var apps = Vitals.Apps;
        var total = Math.Max(Vitals.Snap.MemTotal, 1);
        IEnumerable<AppUsage> l = apps;
        if (filter.Length > 0) l = l.Where(a => a.Name.Contains(filter, StringComparison.OrdinalIgnoreCase) || a.Processes.Any(p => p.Name.Contains(filter, StringComparison.OrdinalIgnoreCase)));
        if (load == "busy") l = l.Where(a => a.Cpu >= 5);
        if (load == "heavy") l = l.Where(a => a.Memory >= 500_000_000);
        l = sortKey switch
        {
            "name" => l.OrderBy(a => a.Name, StringComparer.CurrentCultureIgnoreCase),
            "memory" => l.OrderBy(a => a.Memory),
            _ => l.OrderBy(a => a.Cpu).ThenBy(a => a.Memory),
        };
        var sorted = (sortKey == "name" ? asc : asc) ? l.ToList() : l.Reverse().ToList();
        var v = new StackPanel();
        // why the list doesn't add up to "in use": Windows' own kernel memory belongs to no app, and the page file is on disk
        var s = Vitals.Snap;
        var listed = apps.Aggregate(0UL, (n, a) => n + a.Memory);
        v.Children.Add(Ui.T($"In use {Fmt.Bytes(s.MemUsed)} = apps and caches {Fmt.Bytes(s.MemApp)} + Windows kernel {Fmt.Bytes(s.MemWired)}" +
            $" · the apps listed hold {Fmt.Bytes(listed)}" + (s.SwapUsed > 0 ? $" · page file {Fmt.Bytes(s.SwapUsed)} (on disk, not counted)" : ""),
            11, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(0, 2, 0, 8)));
        foreach (var a in sorted)
        {
            var app = a;
            var isOpen = open.Contains(a.Id);
            var name = Ui.H(10,
                Ui.T(isOpen ? "▾" : "▸", 10, color: Look.Tertiary),
                a.IsSystem ? (UIElement)Ui.Icon("pc", 18, Look.Accent).Also(i => i.Width = 24) : new System.Windows.Controls.Image { Source = Thumbs.Icon(a.ExePath, 32), Width = 24, Height = 24 },
                Ui.V(0, Ui.T(a.IsSystem ? "Windows" : a.Name, 13, FontWeights.Medium), Ui.T($"{a.Processes.Count} process{(a.Processes.Count == 1 ? "" : "es")}", 10, color: Look.Secondary)));
            var actions = a.IsSystem ? (UIElement)Ui.T("system", 10, color: Look.Tertiary) : Ui.H(6,
                Ui.Btn("Quit", () => { Monitor.Shared.Quit(app); Shell.Toast($"Quit {app.Name} · {Fmt.Bytes(app.Memory)} of memory back"); }, small: true),
                Ui.Btn("Force", () => { Monitor.Shared.Quit(app, true); Shell.Toast($"Force quit {app.Name}"); }, small: true));
            var row = Table.Row(Cols, new UIElement?[]
            {
                name,
                new Sparkline(a.History, 100, Look.C(a.Cpu > 50 ? Look.Theme.Warn : Look.Theme.Cpu)) { Height = 22, Width = 120 },
                Ui.T(Fmt.Pct(a.Cpu), 12, a.Cpu > 50 ? FontWeights.Bold : FontWeights.Normal, a.Cpu > 50 ? Look.Warn : Look.Text, mono: true),
                Ui.T(Fmt.Bytes(a.Memory), 12, color: (double)a.Memory / total > 0.2 ? Look.Heat : Look.Text, mono: true),
                actions,
            }, click: () => { if (!open.Add(app.Id)) open.Remove(app.Id); list.Refresh(); });
            var m = new ContextMenu();
            if (!a.IsSystem)
            {
                m.Items.Add(Shell.Menu($"Quit {a.Name}", () => Monitor.Shared.Quit(app)));
                m.Items.Add(Shell.Menu($"Force quit {a.Name}", () => Monitor.Shared.Quit(app, true)));
            }
            if (a.ExePath != null)
            {
                m.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Reveal(app.ExePath!)));
                m.Items.Add(Shell.Menu("Search the web for it", () => Platform.Open("https://www.bing.com/search?q=" + Uri.EscapeDataString(app.Name + " " + System.IO.Path.GetFileName(app.ExePath)))));
            }
            row.ContextMenu = m;
            v.Children.Add(row);
            if (isOpen)
                foreach (var p in a.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60))
                {
                    var proc = p;
                    v.Children.Add(Table.Row(Cols, new UIElement?[]
                    {
                        Ui.T($"{p.Name}  ·  {p.Pid}", 11, color: Look.Secondary).Also(t => { t.Margin = new Thickness(44, 0, 0, 0); t.ToolTip = p.Path; }),
                        null,
                        Ui.T(Fmt.Pct(p.Cpu), 11, color: Look.Secondary, mono: true),
                        Ui.T(Fmt.Bytes(p.Memory), 11, color: Look.Secondary, mono: true),
                        a.IsSystem ? null : Ui.Btn("End", () => { try { System.Diagnostics.Process.GetProcessById(proc.Pid).Kill(); } catch { } }, small: true),
                    }));
                }
        }
        var shown = sorted.Count;
        v.Children.Add(Ui.T($"{shown} of {apps.Count} apps · {Vitals.Apps.Sum(a => a.Processes.Count)} processes", 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(8, 10, 0, 0)));
        return v;
    }
}
