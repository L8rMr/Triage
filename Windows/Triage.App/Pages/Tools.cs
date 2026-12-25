using System.Diagnostics;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using Triage.Remote;

namespace Triage.App;

/// Tools: every tool, grouped by what you're trying to do. Right-click to pin.
public sealed class ToolsHub : PageBase
{
    string query = "";
    public ToolsHub(Shell s) : base(s) { }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        var find = Ui.Field(query, "Find a tool", 220);
        find.TextChanged += (_, _) => { query = find.Text; grid.Refresh(); };
        col.Children.Add(Ui.Row(Ui.PageTitle("Tools", $"{Tools.All.Length} tools, grouped by what you're trying to do. Right-click one to pin it to the bar on the left and to Home."), find));
        grid = new Live(Cards, onTick: false);
        col.Children.Add(grid);
        return Ui.Scroll(col);
    }

    Live grid = null!;

    UIElement Cards()
    {
        var v = new StackPanel();
        var favs = Tools.Favorites;
        foreach (var cat in Tools.Categories)
        {
            var list = Tools.All.Where(t => t.Category == cat && (query.Length == 0 || (t.Title + " " + t.Blurb).Contains(query, StringComparison.OrdinalIgnoreCase))).ToList();
            if (list.Count == 0) continue;
            v.Children.Add(Ui.Caps(cat).Also(t => t.Margin = new Thickness(0, 20, 0, 10)));
            v.Children.Add(Ui.Grid(250, 14, list.Select(t =>
            {
                var pinned = favs.Contains(t.Id);
                var card = Ui.Card(Ui.V(8,
                    Ui.Row(new Border { Width = 34, Height = 34, CornerRadius = new CornerRadius(9), Background = Look.B(Look.AccentRGB, 36), Child = Ui.Icon(t.Symbol, 16, Look.Accent) },
                        pinned ? Ui.Icon("pin", 11, Look.Accent) : null),
                    Ui.T(t.Title, 14, FontWeights.SemiBold),
                    Ui.T(t.Blurb, 12, color: Look.Secondary, wrap: true)), 16);
                card.MinHeight = 150;   // grows with text size and density; the grid evens out each row
                card.Hand(() => Shell.Go(Tools.Route(t)));
                var m = new ContextMenu();
                m.Items.Add(Shell.Menu($"Open {t.Title}", () => Shell.Go(Tools.Route(t))));
                m.Items.Add(Shell.Menu(pinned ? "Remove from Favorites" : "Add to Favorites", () => { Tools.Pin(t.Id, !pinned); grid.Refresh(); Shell.Rebuild(); }));
                card.ContextMenu = m;
                return (UIElement)card;
            })));
        }
        return v;
    }
}

public static class ToolPages
{
    public static PageBase Make(string id, Shell s) => id switch
    {
        "tidy" => new TidyPage(s),
        "clipboard" => new ClipboardPage(s),
        "pdf" => new PdfEditorPage(s),
        "converter" => new ConverterPage(s),
        "rename" => new RenamePage(s),
        "autopilot" => new AutopilotPage(s),
        "diskmap" => new DiskMapPage(s),
        "diskhealth" => new DriveHealthPage(s),
        "duplicates" => new DuplicatesPage(s),
        "forgotten" => new ForgottenPage(s),
        "uninstaller" => new UninstallerPage(s),
        "startup" => new StartupPage(s),
        "network" => new NetworkPage(s),
        "ports" => new PortsPage(s),
        "history" => new HistoryPage(s),
        "wifi" => new WifiPage(s),
        "sound" => new SoundPage(s),
        "overlay" => new OverlayPage(s),
        "sensors" or "privacy" or "crashes" or "browsers" or "alerts" => new ReportPage(s, id),
        _ => new ToolsHub(s),
    };

    public static UIElement Title(string id, string? subtitle = null)
    {
        var t = Tools.Find(id)!;
        return Ui.PageTitle(t.Title, subtitle ?? t.Blurb);
    }

    public static string Plural(int n, string w) => $"{n:N0} {w}{(n == 1 ? "" : "s")}";
}

// MARK: - Tidy Downloads

public sealed class TidyPage : PageBase
{
    List<TidyItem> items = new();
    HashSet<string> skip = new();
    string kindFilter = "all";
    public TidyPage(Shell s) : base(s) { Loaded += (_, _) => Load(); }

    void Load() => Work(Tidier.Plan, l => { items = l; Render(); });

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("tidy", $"Loose files in {Platform.Tilde(Places.Downloads)} sorted into folders by kind. Untick anything you want left where it is."));
        var kinds = items.GroupBy(i => i.Kind).OrderByDescending(g => g.Count()).Select(g => (g.Key, $"{g.Key} · {g.Count()}")).ToList();
        kinds.Insert(0, ("all", $"All · {items.Count}"));
        var picked = items.Where(i => !skip.Contains(i.Path)).ToList();
        var go = Ui.Btn(picked.Count > 0 ? $"Tidy {ToolPages.Plural(picked.Count, "file")}" : "Nothing to tidy", () =>
        {
            Work(() => Tidier.Apply(picked), moved => { Shell.Toast($"Tidied {ToolPages.Plural(moved.Count, "file")}", () => { FileOps.MoveBack(moved); Load(); }); Load(); });
        }, primary: true).Also(b => b.IsEnabled = picked.Count > 0);
        col.Children.Add(Ui.Row(Ui.Segments(kinds, kindFilter, k => { kindFilter = k; Render(); }), go).Also(r => r.Margin = new Thickness(0, 16, 0, 12)));
        var cols = new[] { new Col("", 30), new Col("Name", 0), new Col("Goes to", 130), new Col("From", 150), new Col("Size", 90, null, true), new Col("Added", 110, null, true) };
        col.Children.Add(Table.Header(cols, "", true, _ => { }));
        foreach (var i in items.Where(i => kindFilter == "all" || i.Kind == kindFilter))
        {
            var it = i;
            var on = !skip.Contains(i.Path);
            col.Children.Add(Table.Row(cols, new UIElement?[]
            {
                Ui.Tick(on, size: 15),
                Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(i.Path, 32), Width = 18, Height = 18 }, Ui.T(i.Name, 12),
                    i.Flags.Length > 0 ? Ui.Pill(i.Flags, Look.B(Look.C(Look.Theme.Heat), 38), Look.Heat) : new Border()),
                Ui.T(i.Kind, 12, color: Look.Secondary),
                Ui.T(i.Source ?? "", 11, color: Look.Tertiary),
                Ui.T(Fmt.Bytes(i.Size), 12, color: Look.Secondary, mono: true),
                Ui.T(SearchPage.Ago(i.Added), 11, color: Look.Secondary),
            }, click: () => { if (!skip.Remove(it.Path)) skip.Add(it.Path); Render(); }, doubleClick: () => Platform.Open(it.Path)));
        }
        if (items.Count == 0) col.Children.Add(Ui.T("Downloads is already tidy.", 14, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 20, 0, 0)));
        return Ui.Scroll(col);
    }
}

// MARK: - Clipboard

public sealed class ClipboardPage : PageBase
{
    string filter = "";
    public ClipboardPage(Shell s) : base(s) { ClipboardStore.Shared.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded) RenderKeepingScroll(); }); }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        var f = Ui.Field(filter, "Search clips", 220);
        f.TextChanged += (_, _) => { filter = f.Text; list.Refresh(); };
        col.Children.Add(Ui.Row(ToolPages.Title("clipboard", $"Everything you copy, newest first. Pin what you reuse. Text you copy on a paired {Phone.Word} shows up here too."),
            Ui.H(8, f, Ui.Btn("Clear unpinned", () => ClipboardStore.Shared.Clear(), small: true))));
        list = new Live(Clips, onTick: false);
        col.Children.Add(list.Also(l => l.Margin = new Thickness(0, 16, 0, 0)));
        return Ui.Scroll(col);
    }

    Live list = null!;

    UIElement Clips()
    {
        var v = new StackPanel();
        var clips = ClipboardStore.Shared.Clips.Where(c => filter.Length == 0 || c.Text.Contains(filter, StringComparison.OrdinalIgnoreCase)).Take(300).ToList();
        if (clips.Count == 0) v.Children.Add(Ui.T("Copy something and it appears here.", 14, color: Look.Secondary));
        foreach (var c in clips)
        {
            var clip = c;
            UIElement lead = c.Kind switch
            {
                "color" when TryColor(c.Text) is Color col => new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(6), Background = new SolidColorBrush(col), BorderBrush = Look.Stroke, BorderThickness = new Thickness(1) },
                "link" => Ui.Icon("globe", 15, Look.Accent),
                "code" => Ui.Icon("hammer", 15, Look.Accent),
                "files" => Ui.Icon("doc.on.doc", 15, Look.Accent),
                _ => Ui.Icon("doc.on.clipboard", 15, Look.Secondary),
            };
            var preview = c.Text.Length > 400 ? c.Text[..400] + "…" : c.Text;
            var body = Ui.V(3, Ui.T(preview, 13, mono: c.Kind == "code", wrap: true).Also(t => t.MaxHeight = 80),
                Ui.T($"{SearchPage.Ago(c.Date)}{(c.Source != null ? " · " + c.Source : "")}{(c.Pinned ? " · pinned" : "")}", 10, color: Look.Tertiary));
            var actions = Ui.H(4,
                Ui.IconBtn("doc.on.doc", () => { ClipboardStore.Shared.CopyText(clip.Text); Shell.Toast("Copied"); }, "Copy"),
                Ui.IconBtn("pin", () => ClipboardStore.Shared.Pin(clip.Id, !clip.Pinned), clip.Pinned ? "Unpin" : "Pin"),
                Ui.IconBtn("trash", () => ClipboardStore.Shared.Remove(clip.Id), "Delete"));
            var row = Ui.Card(Ui.Row(Ui.H(12, lead, body), actions), 12);
            row.Margin = new Thickness(0, 0, 0, 8);
            row.MouseLeftButtonDown += (_, e) => { if (e.ClickCount == 2) { ClipboardStore.Shared.CopyText(clip.Text); Shell.Toast("Copied"); } };
            if (c.Kind == "link") row.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open link", () => Platform.Open(clip.Text.Trim())) } };
            v.Children.Add(row);
        }
        return v;
    }

    static Color? TryColor(string s) { try { return (Color)ColorConverter.ConvertFromString(s.Trim()); } catch { return null; } }
}

// MARK: - Converter

public sealed class ConverterPage : PageBase
{
    readonly List<string> files = new();
    string? target;
    double quality = 0.85;
    string? outDir;
    string status = "";
    bool busy;
    public ConverterPage(Shell s) : base(s) { AllowDrop = true; Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f) { files.AddRange(f.Where(File.Exists)); Render(); } }; }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("converter", "Drop images, audio, or video here (or choose them), pick a format, convert them all at once."));
        var pick = Ui.Btn("Choose files…", () =>
        {
            var d = new Microsoft.Win32.OpenFileDialog { Multiselect = true };
            if (d.ShowDialog() == true) { files.AddRange(d.FileNames); Render(); }
        }, icon: "plus");
        var fams = files.Select(Converter.FamilyOf).Distinct().ToList();
        var outs = fams.Count == 1 ? Converter.Outputs(fams[0]).ToList() : fams.Count > 1 ? fams.Select(f => Converter.Outputs(f)).Aggregate((a, b) => a.Intersect(b)).ToList() : new List<string>();
        if (target == null || !outs.Contains(target)) target = outs.FirstOrDefault();
        col.Children.Add(Ui.H(10, pick, files.Count > 0 ? (UIElement)Ui.Btn("Clear", () => { files.Clear(); Render(); }, small: true) : new Border()).Also(h => h.Margin = new Thickness(0, 16, 0, 12)));
        var drop = Ui.Card(files.Count == 0
            ? Ui.V(6, Ui.Icon("tray.and.arrow.down", 28, Look.Tertiary), Ui.T("Drop files here", 14, color: Look.Secondary)).Also(s => s.HorizontalAlignment = HorizontalAlignment.Center)
            : Ui.V(4, files.Take(200).Select(f => (UIElement)Ui.Row(Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(f, 32), Width = 18, Height = 18 }, Ui.T(Path.GetFileName(f), 12)),
                Ui.T(Converter.FamilyOf(f), 11, color: Look.Secondary))).ToArray()), 18);
        drop.MinHeight = 120;
        col.Children.Add(drop);
        if (files.Count > 0)
        {
            if (outs.Count == 0)
                col.Children.Add(Ui.T(fams.Any(f => f is "audio" or "video") && Converter.Ffmpeg == null ? "Audio and video need FFmpeg: winget install ffmpeg (then reopen Triage)." : "These files can't be converted together. Pick files of one kind.", 13, color: Look.Warn, wrap: true).Also(t => t.Margin = new Thickness(0, 14, 0, 0)));
            else
            {
                col.Children.Add(Ui.Caps("Convert to").Also(t => t.Margin = new Thickness(0, 18, 0, 6)));
                col.Children.Add(Ui.Segments(outs.Select(o => (o, Converter.Describe(o))).ToList(), target!, v => { target = v; Render(); }));
                var slider = new Slider { Minimum = 0.3, Maximum = 1, Value = quality, Width = 240 };
                slider.ValueChanged += (_, e) => quality = e.NewValue;
                col.Children.Add(Ui.H(10, Ui.T("Quality", 12, color: Look.Secondary), slider).Also(h => h.Margin = new Thickness(0, 12, 0, 0)));
                col.Children.Add(Ui.H(10, Ui.T("Save to:", 12, color: Look.Secondary), Ui.T(outDir == null ? "next to each file" : Platform.Tilde(outDir), 12),
                    Ui.Btn("Change…", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { outDir = d.FolderName; Render(); } }, small: true)).Also(h => h.Margin = new Thickness(0, 10, 0, 0)));
                var go = Ui.Btn(busy ? status : $"Convert {ToolPages.Plural(files.Count, "file")}", Convert, primary: true).Also(b => { b.IsEnabled = !busy; b.Margin = new Thickness(0, 16, 0, 0); b.HorizontalAlignment = HorizontalAlignment.Left; });
                col.Children.Add(go);
            }
        }
        if (!busy && status.Length > 0) col.Children.Add(Ui.T(status, 12, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 10, 0, 0)));
        return Ui.Scroll(col);
    }

    void Convert()
    {
        var list = files.ToList(); var ext = target!; var q = quality; var dir = outDir;
        busy = true; status = "Converting…"; Render();
        Task.Run(() =>
        {
            var made = new List<string>(); var failed = 0;
            for (var i = 0; i < list.Count; i++)
            {
                var n = i;
                Dispatcher.BeginInvoke(() => { status = $"Converting {n + 1} of {list.Count}…"; Render(); });
                try { made.AddRange(Converter.Convert(list[i], ext, dir ?? Path.GetDirectoryName(list[i])!, q)); } catch { failed++; }
            }
            Dispatcher.BeginInvoke(() =>
            {
                busy = false; status = $"Made {ToolPages.Plural(made.Count, "file")}{(failed > 0 ? $", {failed} failed" : "")}.";
                files.Clear(); Render();
                Shell.Toast(status, () => made.ForEach(Platform.Recycle));
                if (made.Count > 0) Platform.Reveal(made[0]);
            });
        });
    }
}

// MARK: - Batch Rename

public sealed class RenamePage : PageBase
{
    readonly List<string> files = new();
    string pattern = "{name}", find = "", replace = "", caseMode = "keep";
    bool regex; int start = 1, pad = 2;
    public RenamePage(Shell s) : base(s) { AllowDrop = true; Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f) { files.AddRange(f); Render(); } }; }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("rename", "Drop files here or choose them. Tokens: {name} {n} {date} {created} {folder}."));
        col.Children.Add(Ui.H(10,
            Ui.Btn("Choose files…", () => { var d = new Microsoft.Win32.OpenFileDialog { Multiselect = true }; if (d.ShowDialog() == true) { files.AddRange(d.FileNames); Render(); } }, icon: "plus"),
            files.Count > 0 ? (UIElement)Ui.Btn("Clear", () => { files.Clear(); Render(); }, small: true) : new Border()).Also(h => h.Margin = new Thickness(0, 16, 0, 12)));
        TextBox F(string v, string hint, double w, Action<string> set) { var t = Ui.Field(v, hint, w); t.TextChanged += (_, _) => { set(t.Text); preview.Refresh(); }; return t; }
        col.Children.Add(Ui.Card(Ui.V(10,
            Ui.H(10, Ui.T("Pattern", 12, color: Look.Secondary).Also(t => t.Width = 70), F(pattern, "{name}", 300, v => pattern = v)),
            Ui.H(10, Ui.T("Find", 12, color: Look.Secondary).Also(t => t.Width = 70), F(find, "text to find", 200, v => find = v), Ui.T("Replace", 12, color: Look.Secondary), F(replace, "with", 200, v => replace = v),
                Ui.Toggle("Regex", regex, v => { regex = v; preview.Refresh(); })),
            Ui.H(10, Ui.T("Numbers", 12, color: Look.Secondary).Also(t => t.Width = 70), Ui.T("start at", 12), F(start.ToString(), "1", 60, v => int.TryParse(v, out start)), Ui.T("digits", 12), F(pad.ToString(), "2", 50, v => int.TryParse(v, out pad))),
            Ui.H(10, Ui.T("Case", 12, color: Look.Secondary).Also(t => t.Width = 70), Ui.Segments(new List<(string, string)> { ("keep", "Keep"), ("lower", "lower"), ("upper", "UPPER"), ("title", "Title"), ("kebab", "kebab-case") }, caseMode, v => { caseMode = v; Render(); }))), 16));
        preview = new Live(Preview, onTick: false);
        col.Children.Add(preview.Also(p => p.Margin = new Thickness(0, 14, 0, 0)));
        return Ui.Scroll(col);
    }

    Live preview = null!;

    UIElement Preview()
    {
        var plan = BatchRename.Plan(files, pattern, find, replace, regex, caseMode, start, Math.Clamp(pad, 1, 8));
        var v = new StackPanel();
        var clashes = plan.Count(p => p.Clash);
        var go = Ui.Btn($"Rename {ToolPages.Plural(plan.Count(p => !p.Clash && p.Name != Path.GetFileName(p.Path)), "file")}", () =>
        {
            var undo = plan.Where(p => !p.Clash).Select(p => (to: Path.Combine(Path.GetDirectoryName(p.Path)!, p.Name), from: p.Path)).ToList();
            var (n, skipped) = BatchRename.Apply(plan);
            Shell.Toast($"Renamed {ToolPages.Plural(n, "file")}{(skipped.Count > 0 ? $", skipped {skipped.Count}" : "")}", () => { foreach (var (to, from) in undo) try { if (File.Exists(to)) File.Move(to, from); else if (Directory.Exists(to)) Directory.Move(to, from); } catch { } });
            for (var i = 0; i < files.Count; i++) { var p = plan.FirstOrDefault(x => x.Path == files[i]); if (p != null && !p.Clash) files[i] = Path.Combine(Path.GetDirectoryName(p.Path)!, p.Name); }
            Render();
        }, primary: true).Also(b => b.IsEnabled = plan.Count > 0 && plan.Any(p => !p.Clash));
        v.Children.Add(Ui.Row(Ui.T(clashes > 0 ? $"{clashes} name{(clashes == 1 ? "" : "s")} would clash and will be skipped" : $"{plan.Count} files", 12, color: clashes > 0 ? Look.Warn : Look.Secondary), go));
        foreach (var p in plan.Take(400))
            v.Children.Add(Ui.Row(Ui.H(8, Ui.T(Path.GetFileName(p.Path), 12, color: Look.Secondary), Ui.T("→", 12, color: Look.Tertiary), Ui.T(p.Name, 12, FontWeights.Medium, p.Clash ? Look.Warn : Look.Text))).Also(r => r.Margin = new Thickness(0, 4, 0, 0)));
        return v;
    }
}

// MARK: - Folder Autopilot

public sealed class AutopilotPage : PageBase
{
    public AutopilotPage(Shell s) : base(s) { RuleStore.Shared.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded) RenderKeepingScroll(); }); }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(Ui.Row(ToolPages.Title("autopilot", "Rules run every few minutes while Triage is open, and every move can be undone."),
            Ui.Btn("New rule", () => { RuleStore.Shared.Rules.Add(new Rule()); RuleStore.Shared.Save(); }, primary: true, icon: "plus")));
        var rules = RuleStore.Shared.Rules;
        if (rules.Count == 0)
            col.Children.Add(Ui.Card(Ui.V(8, Ui.T("No rules yet", 15, FontWeights.SemiBold),
                Ui.T("For example: when screenshots are on the Desktop for 3 days, move them to Pictures\\Screenshots.", 12, color: Look.Secondary, wrap: true),
                Ui.Btn("Add that one", () => { RuleStore.Shared.Rules.Add(new Rule { Name = "Old screenshots", Folder = "Desktop", Kind = "screenshots", OlderThanDays = 3, Destination = Path.Combine(Places.Pictures, "Screenshots") }); RuleStore.Shared.Save(); }, small: true)), 18).Also(c => c.Margin = new Thickness(0, 16, 0, 0)));
        foreach (var r in rules) col.Children.Add(Editor(r).Also(e => e.Margin = new Thickness(0, 14, 0, 0)));
        return Ui.Scroll(col);
    }

    FrameworkElement Editor(Rule r)
    {
        void Save() => RuleStore.Shared.Save();
        var name = Ui.Field(r.Name, "Name", 220); name.LostFocus += (_, _) => { r.Name = name.Text; Save(); };
        var folder = Ui.Field(r.Folder, "Folder", 220); folder.LostFocus += (_, _) => { r.Folder = folder.Text; Save(); };
        var contains = Ui.Field(r.NameContains, "name contains (optional)", 200); contains.LostFocus += (_, _) => { r.NameContains = contains.Text; Save(); };
        var days = Ui.Field(r.OlderThanDays.ToString(), "0", 60); days.LostFocus += (_, _) => { r.OlderThanDays = int.TryParse(days.Text, out var d) ? d : 0; Save(); };
        var dest = Ui.Field(r.Destination, "Destination folder", 260); dest.LostFocus += (_, _) => { r.Destination = dest.Text; Save(); };
        var kind = new ComboBox { Width = 130, ItemsSource = new[] { "any", "images", "documents", "videos", "audio", "archives", "installers", "screenshots" }, SelectedItem = r.Kind };
        kind.SelectionChanged += (_, _) => { r.Kind = (string)kind.SelectedItem; Save(); };
        var matches = RuleStore.Shared.Matches(r).Count;
        var v = Ui.V(10,
            Ui.Row(Ui.H(10, Ui.Toggle("", r.Enabled, on => { r.Enabled = on; Save(); }), name), Ui.H(6,
                Ui.Btn($"Run now ({matches})", () => { var moved = RuleStore.Shared.Run(r); Shell.Toast($"“{r.Name}”: {ToolPages.Plural(moved.Count, "file")}", () => { FileOps.MoveBack(moved); Triage.Remote.RemoteUndo.Rest(moved.Select(m => m.from)); }); }, small: true),
                Ui.IconBtn("trash", () => { RuleStore.Shared.Rules.Remove(r); Save(); }, "Delete rule"))),
            Ui.H(8, Ui.T("When", 12, color: Look.Secondary), kind, Ui.T("in", 12, color: Look.Secondary), folder,
                Ui.IconBtn("folder", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { r.Folder = d.FolderName; Save(); } }, "Choose")),
            Ui.H(8, contains, Ui.T("older than", 12, color: Look.Secondary), days, Ui.T("days", 12, color: Look.Secondary)),
            Ui.H(8, Ui.Segments(new List<(string, string)> { ("move", "Move to"), ("trash", "Recycle Bin") }, r.Action, a => { r.Action = a; Save(); }),
                r.Action == "move" ? (UIElement)Ui.H(6, dest, Ui.IconBtn("folder", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { r.Destination = d.FolderName; Save(); } }, "Choose")) : new Border()),
            Ui.T(r.Sentence + (r.LastRun is double t ? $" · last ran {SearchPage.Ago(t)}, moved {r.LastCount}" : ""), 11, color: Look.Secondary, wrap: true));
        return Ui.Card(v, 16);
    }
}

// MARK: - Disk Map

public sealed class DiskMapPage : PageBase
{
    readonly DiskMapModel model = new();
    readonly List<string> trail = new();
    readonly DispatcherTimer throttle = new() { Interval = TimeSpan.FromMilliseconds(400) };
    bool dirty;

    public DiskMapPage(Shell s) : base(s)
    {
        model.Changed += () => dirty = true;
        throttle.Tick += (_, _) => { if (dirty) { dirty = false; Render(); } };
        Loaded += (_, _) => { throttle.Start(); if (model.Nodes.Count == 0) model.Load(Places.Home); };
        Unloaded += (_, _) => throttle.Stop();
    }

    void Go(string p) { trail.Add(model.Root); model.Load(p); }

    protected override UIElement Build()
    {
        var dock = new DockPanel { Margin = new Thickness(28, 22, 28, 22) };
        var head = new StackPanel();
        head.Children.Add(ToolPages.Title("diskmap", "Bigger boxes take more space. Click a folder to go inside; right-click for options."));
        var crumbs = Ui.H(6,
            Ui.IconBtn("chevron.left", () => { if (trail.Count > 0) { var b = trail[^1]; trail.RemoveAt(trail.Count - 1); model.Load(b); } }, "Back").Also(b => b.IsEnabled = trail.Count > 0),
            Ui.T(Platform.Tilde(model.Root), 13, FontWeights.SemiBold),
            Ui.T(model.Loading ? $"Measuring… {model.Scanned:N0} files" : $"{Fmt.Bytes(model.Nodes.Sum(n => n.Size))} in {model.Nodes.Count:N0} items", 12, color: Look.Secondary));
        var roots = Ui.H(6, DriveInfo.GetDrives().Where(d => d.IsReady).Select(d => (UIElement)Ui.Btn(d.Name.TrimEnd('\\'), () => Go(d.Name), small: true))
            .Prepend(Ui.Btn("Home", () => Go(Places.Home), small: true)).Append(Ui.Btn("Rescan", () => model.Load(model.Root, true), small: true)).ToArray());
        head.Children.Add(Ui.Row(crumbs, roots).Also(r => r.Margin = new Thickness(0, 14, 0, 12)));
        DockPanel.SetDock(head, Dock.Top);
        dock.Children.Add(head);
        var nodes = model.Nodes.ToList();
        var map = new Treemap(nodes.Select(n => (n.Name, (double)n.Size, (object)n)).ToList(), o => { var n = (DiskNode)o; if (n.Dir) Go(n.Path); else Platform.Reveal(n.Path); });
        var menu = new ContextMenu();
        map.ContextMenu = menu;
        map.ContextMenuOpening += (_, _) =>
        {
            menu.Items.Clear();
            var top = nodes.Take(12);
            foreach (var n in top)
            {
                var sub = new MenuItem { Header = $"{n.Name} · {Fmt.Bytes(n.Size)}" };
                sub.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Reveal(n.Path)));
                sub.Items.Add(Shell.Menu("Can I Delete This?", () => Advisor.Show(Shell, n.Path)));
                sub.Items.Add(Shell.Menu("Move to Recycle Bin", () => { Platform.Recycle(n.Path); Shell.Toast($"Moved {n.Name} to the Recycle Bin", () => RecycleBin.Restore(new() { n.Path })); model.Load(model.Root, true); }));
                menu.Items.Add(sub);
            }
        };
        dock.Children.Add(Ui.Card(map, 4).Also(c => c.MinHeight = 300));
        return dock;
    }
}

// MARK: - Drive Health

public sealed class DriveHealthPage : PageBase
{
    readonly DriveHealthModel model = new();
    bool loading = true;
    string? check;
    public DriveHealthPage(Shell s) : base(s) { Loaded += (_, _) => Work(model.Load, () => { loading = false; Render(); }); }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("diskhealth", "Each drive's own health report (SMART), read through Windows Storage. Some USB drives don't share theirs."));
        if (loading) { col.Children.Add(Ui.T("Asking the drives…", 13, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 20, 0, 0))); return Ui.Scroll(col); }
        foreach (var d in model.Drives)
        {
            var c = Look.Of(d.Level == "good" ? "good" : d.Level == "warn" ? "warn" : "net");
            var facts = new WrapPanel();
            void F(string k, string? v) { if (v != null) facts.Children.Add(Ui.V(1, Ui.T(k.ToUpperInvariant(), 9, FontWeights.SemiBold, Look.Tertiary), Ui.T(v, 14, FontWeights.SemiBold)).Also(x => x.Margin = new Thickness(0, 0, 26, 8))); }
            F("Health", d.Health);
            F("Wear", d.Wear is int w ? $"{w}% used" : null);
            F("Temperature", d.Temp is int t ? $"{t} °C" : null);
            F("Powered on", d.Hours is long h ? $"{h:N0} hours" : null);
            F("Read errors", d.ReadErrors?.ToString("N0"));
            F("Size", Fmt.Bytes(d.Size));
            F("Connection", d.Bus);
            col.Children.Add(Ui.Card(Ui.V(10,
                Ui.Row(Ui.H(10, Ui.Icon("internaldrive", 22, c), Ui.V(1, Ui.T(d.Name, 16, FontWeights.Bold), Ui.T($"{(d.Ssd ? "SSD" : "Hard drive")} · {(d.Internal ? "internal" : "external")}", 11, color: Look.Secondary))),
                    Ui.Pill(d.Level == "good" ? "Healthy" : d.Level == "warn" ? "Needs attention" : "Unknown", c, Brushes.White)),
                Ui.T(d.Summary, 13, wrap: true), facts,
                d.Notes.Length > 0 ? (UIElement)Ui.T(d.Notes, 11, color: Look.Secondary, wrap: true) : new Border()), 18).Also(x => x.Margin = new Thickness(0, 16, 0, 0)));
        }
        col.Children.Add(Ui.Caps("Volumes").Also(t => t.Margin = new Thickness(0, 22, 0, 8)));
        foreach (var v in model.Volumes)
            col.Children.Add(Ui.Card(Ui.V(6, Ui.Row(Ui.T(v.Name, 14, FontWeights.SemiBold), Ui.T($"{Fmt.Bytes(v.Free)} free of {Fmt.Bytes(v.Total)} · {v.Format}", 12, color: Look.Secondary)),
                Ui.Bar(1 - (double)v.Free / Math.Max(1, v.Total), (double)v.Free / Math.Max(1, v.Total) < 0.1 ? Look.Warn : Look.Accent, 8),
                Ui.H(8, Ui.Btn("Check for errors", () => RunCheck(v.Path), small: true), Ui.Btn("Open", () => Platform.Open(v.Path), small: true))), 14).Also(x => x.Margin = new Thickness(0, 0, 0, 10)));
        if (check != null) col.Children.Add(Ui.Card(Ui.T(check, 11, mono: true, wrap: true), 14));
        col.Children.Add(Ui.T(model.RestorePoints > 0 ? $"{model.RestorePoints} restore points saved." : "No restore points. Turn on System Protection to be able to roll back a bad update.", 12, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 12, 0, 0)));
        return Ui.Scroll(col);
    }

    void RunCheck(string vol)
    {
        // Scanning a drive needs administrator rights: ask Windows (the usual Yes/No prompt), run the read-only scan
        // there, and bring its answer back through a temp file.
        var letter = vol[0];
        check = $"Checking {letter}: (read-only). Say Yes to Windows' prompt…"; Render();
        var outFile = Path.Combine(Path.GetTempPath(), $"triage-check-{letter}-{Guid.NewGuid():N}.txt");
        var script = $"$r = Repair-Volume -DriveLetter {letter} -Scan -EA Stop 2>&1 | Out-String; Set-Content -LiteralPath '{outFile}' -Value $r -Encoding UTF8";
        var encoded = Convert.ToBase64String(System.Text.Encoding.Unicode.GetBytes("try { " + script + $" }} catch {{ Set-Content -LiteralPath '{outFile}' -Value ('ERROR: ' + $_.Exception.Message) -Encoding UTF8 }}"));
        Process? p;
        try
        {
            p = Process.Start(new ProcessStartInfo("powershell.exe", $"-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand {encoded}")
                { Verb = "runas", UseShellExecute = true, WindowStyle = ProcessWindowStyle.Hidden });
        }
        catch (System.ComponentModel.Win32Exception e) when (e.NativeErrorCode == 1223)
        {
            check = $"Not checked: Windows asked for permission and it wasn't given. Click Check for errors again and choose Yes."; Render(); return;
        }
        catch (Exception e) { check = $"Couldn't start the check ({e.Message})."; Render(); return; }
        check = $"Checking {letter}: (read-only). This can take a few minutes on a big drive…"; Render();
        Work(() =>
        {
            p?.WaitForExit(15 * 60_000);
            try { return File.Exists(outFile) ? File.ReadAllText(outFile).Trim() : ""; }
            finally { try { File.Delete(outFile); } catch { } }
        }, r =>
        {
            check = r switch
            {
                "" => $"The check on {letter}: didn't finish. Try again, or open Explorer › {letter}: › Properties › Tools › Check.",
                var x when x.Contains("NoErrorsFound", StringComparison.OrdinalIgnoreCase) => $"{letter}: No errors found.",
                var x when x.Contains("ErrorsFound", StringComparison.OrdinalIgnoreCase) || x.Contains("SpotFix", StringComparison.OrdinalIgnoreCase)
                    => $"{letter}: Windows found errors. To fix them, open Explorer › {letter}: › Properties › Tools › Check › Repair drive (C: is repaired on the next restart).",
                var x when x.StartsWith("ERROR: ") => $"{letter}: The check couldn't run ({x[7..]}).",
                var x => $"{letter}: {x}",
            };
            Render();
        });
    }
}

// MARK: - Duplicates

public sealed class DuplicatesPage : PageBase
{
    readonly DupModel model = new();
    readonly HashSet<string> keep = new(StringComparer.OrdinalIgnoreCase);
    readonly DispatcherTimer throttle = new() { Interval = TimeSpan.FromMilliseconds(500) };
    bool dirty;
    public DuplicatesPage(Shell s) : base(s)
    {
        model.Changed += () => dirty = true;
        throttle.Tick += (_, _) => { if (dirty) { dirty = false; Render(); } };
        Loaded += (_, _) => throttle.Start(); Unloaded += (_, _) => throttle.Stop();
    }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("duplicates", "Files with exactly the same contents (checked byte for byte). The oldest copy is kept unless you pick another."));
        var root = Ui.T(Platform.Tilde(model.Root), 13, FontWeights.SemiBold);
        var min = Ui.Field(model.MinMB.ToString(), "1", 60);
        min.LostFocus += (_, _) => model.MinMB = double.TryParse(min.Text, out var m) ? m : 1;
        col.Children.Add(Ui.H(10, Ui.T("Look in", 12, color: Look.Secondary), root,
            Ui.Btn("Change…", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { model.Root = d.FolderName; Render(); } }, small: true),
            Ui.T("bigger than", 12, color: Look.Secondary), min, Ui.T("MB", 12, color: Look.Secondary),
            model.Scanning ? Ui.Btn("Stop", model.Stop, small: true) : Ui.Btn("Scan", () => { keep.Clear(); model.Scan(); }, primary: true, small: true)).Also(h => h.Margin = new Thickness(0, 16, 0, 12)));
        col.Children.Add(Ui.T(model.Status, 12, color: Look.Secondary));
        var groups = model.Groups.ToList();
        if (groups.Count > 0)
        {
            var extra = groups.SelectMany(g => g.Where(f => f.Path != Kept(g).Path)).ToList();
            col.Children.Add(Ui.Row(Ui.T($"{groups.Count} sets · {Fmt.Bytes(model.Wasted)} could come back", 16, FontWeights.SemiBold),
                Ui.Btn($"Recycle {ToolPages.Plural(extra.Count, "copy")}", () =>
                {
                    var paths = extra.Select(f => f.Path).ToList();
                    foreach (var p in paths) Platform.Recycle(p);
                    Shell.Toast($"Moved {ToolPages.Plural(paths.Count, "copy")} to the Recycle Bin", () => RecycleBin.Restore(paths));
                    model.Scan();
                }, primary: true)).Also(r => r.Margin = new Thickness(0, 14, 0, 10)));
        }
        foreach (var g in groups.Take(200))
        {
            var kept = Kept(g);
            var v = Ui.V(4, Ui.T($"{g.Count} copies · {Fmt.Bytes(g[0].Size)} each", 12, FontWeights.SemiBold, Look.Secondary));
            foreach (var f in g)
            {
                var file = f; var isKeep = f.Path == kept.Path;
                v.Children.Add(Ui.Row(Ui.H(8, Ui.T(isKeep ? "◉" : "○", 13, color: isKeep ? Look.Good : Look.Secondary).Also(t => { t.Cursor = System.Windows.Input.Cursors.Hand; t.MouseLeftButtonUp += (_, _) => { foreach (var x in g) keep.Remove(x.Path); keep.Add(file.Path); Render(); }; t.ToolTip = "Keep this one"; }),
                    new System.Windows.Controls.Image { Source = Thumbs.Icon(f.Path, 32), Width = 16, Height = 16 }, Ui.T(Platform.Tilde(f.Path), 12, isKeep ? FontWeights.SemiBold : FontWeights.Normal)),
                    Ui.H(8, Ui.T(isKeep ? "keep" : "recycle", 11, color: isKeep ? Look.Good : Look.Heat), Ui.IconBtn("arrow.up.forward.square", () => Platform.Reveal(file.Path), "Show in Explorer", 11))));
            }
            col.Children.Add(Ui.Card(v, 12).Also(c => c.Margin = new Thickness(0, 0, 0, 8)));
        }
        return Ui.Scroll(col);
    }

    DupFile Kept(List<DupFile> g) => g.FirstOrDefault(f => keep.Contains(f.Path)) ?? g.OrderBy(f => f.Modified).First();
}

// MARK: - Forgotten files

public sealed class ForgottenPage : PageBase
{
    readonly ForgottenModel model = new();
    readonly HashSet<string> picked = new();
    public ForgottenPage(Shell s) : base(s)
    {
        model.Changed += () => Dispatcher.BeginInvoke(Render);
        Loaded += (_, _) => { if (model.Items.Count == 0 && !model.Searching) model.Run(); };
    }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("forgotten"));
        col.Children.Add(Ui.H(10, Ui.T("Not opened in", 12, color: Look.Secondary),
            Ui.Segments(new List<(int, string)> { (6, "6 months"), (12, "1 year"), (24, "2 years"), (36, "3 years") }, model.Months, m => { model.Months = m; model.Run(); }),
            Ui.T("and bigger than", 12, color: Look.Secondary),
            Ui.Segments(new List<(int, string)> { (10, "10 MB"), (50, "50 MB"), (200, "200 MB"), (1000, "1 GB") }, model.MinMB, m => { model.MinMB = m; model.Run(); })).Also(h => h.Margin = new Thickness(0, 16, 0, 12)));
        if (model.Searching) col.Children.Add(Ui.T("Looking through your files…", 13, color: Look.Secondary));
        var items = model.Items.ToList();
        if (items.Count > 0)
        {
            var sel = items.Where(i => picked.Contains(i.Path)).ToList();
            col.Children.Add(Ui.Row(Ui.T($"{items.Count} files · {Fmt.Bytes(items.Sum(i => i.Size))}", 15, FontWeights.SemiBold),
                Ui.Btn(sel.Count > 0 ? $"Recycle {sel.Count} · {Fmt.Bytes(sel.Sum(i => i.Size))}" : "Tick files to recycle", () =>
                {
                    var paths = sel.Select(i => i.Path).ToList();
                    foreach (var p in paths) Platform.Recycle(p);
                    picked.Clear();
                    Shell.Toast($"Moved {ToolPages.Plural(paths.Count, "file")} to the Recycle Bin", () => RecycleBin.Restore(paths));
                    model.Run();
                }, primary: true).Also(b => b.IsEnabled = sel.Count > 0)).Also(r => r.Margin = new Thickness(0, 0, 0, 10)));
        }
        var cols = new[] { new Col("", 30), new Col("File", 0), new Col("Last opened", 140), new Col("Size", 90, null, true) };
        if (items.Count > 0) col.Children.Add(Table.Header(cols, "", true, _ => { }));
        foreach (var i in items.Take(500))
        {
            var it = i; var on = picked.Contains(i.Path);
            var row = Table.Row(cols, new UIElement?[]
            {
                Ui.Tick(on, size: 15),
                Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(i.Path, 32), Width = 18, Height = 18 }, Ui.V(0, Ui.T(Path.GetFileName(i.Path), 12), Ui.T(Platform.Tilde(Path.GetDirectoryName(i.Path) ?? ""), 10, color: Look.Tertiary))),
                Ui.T(SearchPage.Ago(i.Touched), 12, color: Look.Secondary),
                Ui.T(Fmt.Bytes(i.Size), 12, mono: true),
            }, click: () => { if (!picked.Remove(it.Path)) picked.Add(it.Path); Render(); }, doubleClick: () => Platform.Reveal(it.Path));
            row.ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in Explorer", () => Platform.Reveal(it.Path)), Shell.Menu("Can I Delete This?", () => Advisor.Show(Shell, it.Path)) } };
            col.Children.Add(row);
        }
        return Ui.Scroll(col);
    }
}

// MARK: - App Uninstaller

public sealed class UninstallerPage : PageBase
{
    readonly UninstallModel model = ToolHub.Shared.Uninstaller;
    string filter = "", sortKey = "size"; bool asc; bool system;
    public UninstallerPage(Shell s) : base(s)
    {
        model.Changed += () => Dispatcher.BeginInvoke(Render);
        Loaded += (_, _) => { if (model.Apps.Count == 0) model.Load(); };
    }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        var f = Ui.Field(filter, "Filter apps", 220);
        f.TextChanged += (_, _) => { filter = f.Text; list.Refresh(); };
        col.Children.Add(Ui.Row(ToolPages.Title("uninstaller", "Runs each app's own uninstaller, then sends what it leaves behind (settings, caches) to the Recycle Bin."),
            Ui.H(8, f, Ui.Toggle("Show Windows components", system, v => { system = v; list.Refresh(); }))));
        if (model.Loading && model.Apps.Count == 0) col.Children.Add(Ui.T("Reading installed apps…", 13, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 16, 0, 0)));
        list = new Live(Rows, onTick: false);
        col.Children.Add(list.Also(l => l.Margin = new Thickness(0, 14, 0, 0)));
        return Ui.Scroll(col);
    }

    Live list = null!;
    static readonly Col[] Cols = { new("App", 0, "name"), new("Publisher", 170, "publisher"), new("Last used", 110, "used"), new("Size", 90, "size", true), new("", 110, null, true) };

    UIElement Rows()
    {
        IEnumerable<InstalledApp> l = model.Apps.Where(a => (system || !a.SystemComponent) && (filter.Length == 0 || a.Name.Contains(filter, StringComparison.OrdinalIgnoreCase) || (a.Publisher ?? "").Contains(filter, StringComparison.OrdinalIgnoreCase)));
        l = sortKey switch
        {
            "name" => l.OrderBy(a => a.Name), "publisher" => l.OrderBy(a => a.Publisher), "used" => l.OrderBy(a => a.LastUsed ?? 0), _ => l.OrderBy(a => a.Size + a.LeftoverBytes),
        };
        var list = (asc ? l : l.Reverse()).ToList();
        var v = new StackPanel();
        v.Children.Add(Table.Header(Cols, sortKey, asc, k => { Table.Toggle(ref sortKey, ref asc, k, k is "size" or "used"); this.list.Refresh(); }));
        foreach (var a in list)
        {
            var app = a;
            v.Children.Add(Table.Row(Cols, new UIElement?[]
            {
                Ui.H(10, new System.Windows.Controls.Image { Source = Thumbs.Icon(a.Icon ?? a.Location, 32), Width = 22, Height = 22 },
                    Ui.V(0, Ui.T(a.Name, 13, FontWeights.Medium), Ui.T($"{a.Version}{(a.LeftoverBytes > 0 ? $" · leaves {Fmt.Bytes(a.LeftoverBytes)}" : "")}", 10, color: Look.Secondary))),
                Ui.T(a.Publisher ?? "", 11, color: Look.Secondary),
                Ui.T(a.LastUsed is double u ? SearchPage.Ago(u) : "—", 11, color: Look.Secondary),
                Ui.T(a.Size > 0 ? Fmt.Bytes(a.Size + a.LeftoverBytes) : "—", 12, mono: true),
                a.Uninstall != null ? Ui.Btn("Uninstall", () =>
                {
                    if (MessageBox.Show($"Uninstall {app.Name}? Its own uninstaller opens next; leftovers go to the Recycle Bin after.", "App Uninstaller", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
                    try { model.Uninstall(app); } catch (Exception e) { Shell.Toast(e.Message); }
                }, small: true) : null,
            }));
        }
        v.Children.Add(Ui.T($"{list.Count} apps · {Fmt.Bytes(list.Sum(a => a.Size))}", 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(8, 10, 0, 0)));
        return v;
    }
}

// MARK: - Startup items

public sealed class StartupPage : PageBase
{
    readonly StartupModel model = new();
    public StartupPage(Shell s) : base(s) { Loaded += (_, _) => Work(model.Load, Render); }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("startup", "What starts when you sign in. Turning one off doesn't uninstall it; it just stops it opening by itself."));
        foreach (var g in model.Items.GroupBy(i => i.Kind))
        {
            col.Children.Add(Ui.Caps(g.Key).Also(t => t.Margin = new Thickness(0, 20, 0, 8)));
            foreach (var i in g)
            {
                var item = i;
                var row = Ui.Card(Ui.Row(
                    Ui.H(12, new System.Windows.Controls.Image { Source = Thumbs.Icon(i.Program, 32), Width = 24, Height = 24 },
                        Ui.V(1, Ui.H(8, Ui.T(i.Label, 13, FontWeights.SemiBold), i.Running ? Ui.Pill("running", Look.B(Look.C(Look.Theme.Good), 38), Look.Good) : new Border()),
                            Ui.T($"{i.Vendor}{(i.Vendor.Length > 0 ? " · " : "")}{i.Scope}", 11, color: Look.Secondary),
                            Ui.T(i.Program, 10, color: Look.Tertiary).Also(t => t.MaxWidth = 600))),
                    Ui.H(8,
                        i.CanToggle ? Ui.Toggle(i.Enabled ? "On" : "Off", i.Enabled, on => { try { model.SetEnabled(item, on); Shell.Toast($"{item.Label} {(on ? "will" : "won't")} start at sign-in"); } catch (Exception e) { Shell.Toast(e.Message); } Render(); }) : Flavor.IsStore ? Ui.Btn(i.Enabled ? "On · change" : "Off · change", () => { try { Platform.Open("ms-settings:startupapps"); } catch { } }, small: true) : (UIElement)Ui.T("managed by Windows", 10, color: Look.Tertiary),
                        Flavor.IsStore ? new Border() : Ui.IconBtn("trash", () => { if (MessageBox.Show($"Remove {item.Label} from startup?", "Startup Items", MessageBoxButton.OKCancel) == MessageBoxResult.OK) { try { model.Remove(item); } catch (Exception e) { Shell.Toast(e.Message); } Render(); } }, "Remove"))), 12);
                row.Margin = new Thickness(0, 0, 0, 8);
                col.Children.Add(row);
            }
        }
        if (model.Items.Count == 0) col.Children.Add(Ui.T("Reading startup items…", 13, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 16, 0, 0)));
        if (Flavor.IsStore) col.Children.Add(Ui.T("Windows switches these on and off for the Store version of Triage: \"change\" opens Settings › Apps › Startup.", 12, color: Look.Secondary).Also(t => { t.Margin = new Thickness(0, 16, 0, 0); t.TextWrapping = TextWrapping.Wrap; }));
        col.Children.Add(Ui.Btn(Flavor.IsStore ? "Open Settings › Startup" : "Open Task Manager › Startup", () => { if (Flavor.IsStore) { try { Platform.Open("ms-settings:startupapps"); } catch { } } else Platform.Run("taskmgr.exe", "/0 /startup", 500); }, small: true).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 16, 0, 0); }));
        return Ui.Scroll(col);
    }
}

// MARK: - Network by app

public sealed class NetworkPage : PageBase
{
    readonly NetworkModel model = new();
    public NetworkPage(Shell s) : base(s) { }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("network", "Live, every couple of seconds. Each app's share is estimated from its open connections."));
        col.Children.Add(new Live(() =>
        {
            Task.Run(model.Sample);
            var s = Vitals.Snap;
            var v = new StackPanel { Margin = new Thickness(0, 16, 0, 0) };
            v.Children.Add(Ui.Grid(260, 14, new UIElement[]
            {
                Ui.Card(Ui.V(6, Ui.Caps("Download"), Ui.T(Fmt.Rate(s.NetIn), 26, FontWeights.Bold, Look.Net), new Sparkline(Vitals.NetIn, 0, Look.C(Look.Theme.Net)) { Height = 34 }), 16),
                Ui.Card(Ui.V(6, Ui.Caps("Upload"), Ui.T(Fmt.Rate(s.NetOut), 26, FontWeights.Bold, Look.Cpu), new Sparkline(Vitals.NetOut, 0, Look.C(Look.Theme.Cpu)) { Height = 34 }), 16),
            }));
            var cols = new[] { new Col("App", 0), new Col("Down", 110, null, true), new Col("Up", 110, null, true), new Col("Connections", 100, null, true) };
            v.Children.Add(Table.Header(cols, "", true, _ => { }).Also(h => ((FrameworkElement)h).Margin = new Thickness(0, 18, 0, 0)));
            foreach (var a in model.Apps.Take(40))
                v.Children.Add(Table.Row(cols, new UIElement?[]
                {
                    Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(Vitals.Apps.FirstOrDefault(x => x.Processes.Any(p => p.Name.Equals(a.Name, StringComparison.OrdinalIgnoreCase)))?.ExePath, 32), Width = 18, Height = 18 }, Ui.T(a.Name, 13)),
                    Ui.T(Fmt.Rate(a.Down), 12, mono: true), Ui.T(Fmt.Rate(a.Up), 12, mono: true), Ui.T(a.Connections.ToString(), 12, color: Look.Secondary),
                }));
            return v;
        }));
        return Ui.Scroll(col);
    }
}

// MARK: - Dev servers & ports

public sealed class PortsPage : PageBase
{
    readonly PortsModel model = new();
    bool localOnly = true;
    public PortsPage(Shell s) : base(s) { Loaded += (_, _) => Reload(); }

    void Reload() => Work(model.Refresh, Render);

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(Ui.Row(ToolPages.Title("ports"), Ui.H(8, Ui.Toggle("Dev servers only", localOnly, v => { localOnly = v; Render(); }), Ui.Btn("Refresh", Reload, small: true))));
        var ls = model.Listeners.Where(l => !localOnly || l.Port is >= 1024 and < 49152).ToList();
        col.Children.Add(Ui.Caps($"Listening · {ls.Count}").Also(t => t.Margin = new Thickness(0, 18, 0, 8)));
        var cols = new[] { new Col("Port", 80), new Col("App", 0), new Col("Address", 150), new Col("", 150, null, true) };
        col.Children.Add(Table.Header(cols, "", true, _ => { }));
        foreach (var l in ls)
        {
            var li = l;
            col.Children.Add(Table.Row(cols, new UIElement?[]
            {
                Ui.T(l.Port.ToString(), 13, FontWeights.SemiBold, Look.Accent, mono: true),
                Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(l.Command, 32), Width = 18, Height = 18 }, Ui.V(0, Ui.T(l.App, 13), Ui.T($"pid {l.Pid}", 10, color: Look.Tertiary))),
                Ui.T(l.LocalOnly ? "this PC only" : $"{l.Host} (network)", 11, color: l.LocalOnly ? Look.Secondary : Look.Heat),
                Ui.H(6, Ui.Btn("Open", () => Platform.Open($"http://localhost:{li.Port}"), small: true),
                    Ui.Btn("Stop", () => { model.Kill(li); Shell.Toast($"Stopped {li.App} on {li.Port}"); Reload(); }, small: true)),
            }));
        }
        if (model.DockerPath != null)
        {
            col.Children.Add(Ui.Caps($"Docker · {model.Containers.Count}").Also(t => t.Margin = new Thickness(0, 22, 0, 8)));
            foreach (var c in model.Containers)
            {
                var ct = c;
                col.Children.Add(Ui.Card(Ui.Row(Ui.H(10, Ui.Icon("shippingbox", 16, c.Running ? Look.Good : Look.Secondary), Ui.V(1, Ui.T(c.Name, 13, FontWeights.SemiBold), Ui.T($"{c.Image} · {c.Status}{(c.Ports.Length > 0 ? " · " + c.Ports : "")}", 11, color: Look.Secondary))),
                    Ui.H(6, c.Running ? Ui.Btn("Stop", () => Work(() => model.DockerRun("stop", ct), Reload), small: true) : Ui.Btn("Start", () => Work(() => model.DockerRun("start", ct), Reload), small: true),
                        Ui.Btn("Restart", () => Work(() => model.DockerRun("restart", ct), Reload), small: true))), 12).Also(x => x.Margin = new Thickness(0, 0, 0, 8)));
            }
        }
        return Ui.Scroll(col);
    }
}

// MARK: - Health History

public sealed class HistoryPage : PageBase
{
    int hours = 24;
    public HistoryPage(Shell s) : base(s) { }

    protected override UIElement Build()
    {
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("history", "Triage writes down your PC's heart rate once a minute while it runs. Here's how it's been."));
        col.Children.Add(Ui.Segments(new List<(int, string)> { (6, "6 hours"), (24, "Day"), (72, "3 days"), (168, "Week"), (336, "2 weeks") }, hours, h => { hours = h; Render(); }).Also(x => { x.Margin = new Thickness(0, 16, 0, 14); x.HorizontalAlignment = HorizontalAlignment.Left; }));
        var cut = Time.Now - hours * 3600;
        var pts = HealthLog.Shared.Samples.Where(x => x.T >= cut).ToList();
        if (pts.Count < 3) { col.Children.Add(Ui.T("Not enough history yet. Leave Triage running and check back.", 13, color: Look.Secondary)); return Ui.Scroll(col); }
        string L(double t) => DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime.ToString(hours <= 24 ? "h tt" : "ddd h tt");
        var labels = Enumerable.Range(0, 5).Select(i => L(pts[0].T + (pts[^1].T - pts[0].T) * i / 4)).ToArray();
        var hc = Look.C(Look.Theme.Heart);
        col.Children.Add(Ui.Card(Ui.V(8, Ui.Caps("Heart rate"), new Area(pts.Select(p => (p.T, p.Bpm)).ToList(), hc, 50, 180) { Height = 160, XLabels = labels }), 16));
        col.Children.Add(Ui.Grid(300, 14, new UIElement[]
        {
            Ui.Card(Ui.V(8, Ui.Caps("Processor"), new Area(pts.Select(p => (p.T, p.Cpu)).ToList(), Look.C(Look.Theme.Cpu), 0, 100) { Height = 90 }), 16),
            Ui.Card(Ui.V(8, Ui.Caps("Memory"), new Area(pts.Select(p => (p.T, p.Mem)).ToList(), Look.C(Look.Theme.Mem), 0, 100) { Height = 90 }), 16),
        }).Also(g => g.Margin = new Thickness(0, 14, 0, 0)));

        // report card
        var avg = pts.Average(p => p.Bpm); var calm = (double)pts.Count(p => p.Bpm < 80) / pts.Count; var avgHealth = pts.Average(p => p.Health);
        var grade = avgHealth >= 90 ? "A" : avgHealth >= 80 ? "B" : avgHealth >= 70 ? "C" : avgHealth >= 60 ? "D" : "F";
        var spikes = new List<(double t, double bpm, string? top)>();
        for (var i = 1; i < pts.Count - 1; i++)
            if (pts[i].Bpm >= 110 && pts[i].Bpm >= pts[i - 1].Bpm && pts[i].Bpm >= pts[i + 1].Bpm && (spikes.Count == 0 || pts[i].T - spikes[^1].t > 1800)) spikes.Add((pts[i].T, pts[i].Bpm, pts[i].Top));
        var card = Ui.V(8, Ui.Caps("Report card"),
            Ui.H(18, Ui.T(grade, 54, FontWeights.Bold, Look.Of(grade is "A" or "B" ? "good" : grade == "C" ? "net" : "warn")),
                Ui.V(4, Ui.T($"Average {Math.Round(avg)} bpm · health {Math.Round(avgHealth)}/100", 14, FontWeights.SemiBold), Ui.T($"Calm {(int)(calm * 100)}% of the time · {spikes.Count} spike{(spikes.Count == 1 ? "" : "s")}", 12, color: Look.Secondary))));
        var tops = pts.Where(p => p.Top != null && !WinFacts.IsSystem(p.Top!)).GroupBy(p => p.Top!).OrderByDescending(g => g.Count()).Take(3).Select(g => g.Key).ToList();
        if (tops.Count > 0) card.Children.Add(Ui.T("Busiest: " + string.Join(", ", tops), 12, color: Look.Secondary));
        col.Children.Add(Ui.Card(card, 16).Also(c => c.Margin = new Thickness(0, 14, 0, 0)));
        if (spikes.Count > 0)
        {
            var sv = Ui.V(6, Ui.Caps("Spikes"));
            foreach (var sp in spikes.OrderByDescending(x => x.bpm).Take(10))
                sv.Children.Add(Ui.Row(Ui.T($"{DateTimeOffset.FromUnixTimeSeconds((long)sp.t).LocalDateTime:ddd MMM d, h:mm tt}", 12), Ui.T($"{Math.Round(sp.bpm)} bpm{(sp.top != null ? " · " + sp.top : "")}", 12, color: Look.Secondary)));
            col.Children.Add(Ui.Card(sv, 16).Also(c => c.Margin = new Thickness(0, 14, 0, 0)));
        }
        // alerts
        col.Children.Add(Ui.Card(Ui.V(8, Ui.Caps("Alerts"), Ui.Row(Ui.T($"Get told here and on your {Phone.Word} when the heart rate, processor, memory, heat, or space gets out of hand.", 12, color: Look.Secondary, wrap: true), Ui.Btn("Choose Alerts", () => Shell.Go("tool:alerts"), small: true))), 16).Also(c => c.Margin = new Thickness(0, 14, 0, 0)));
        return Ui.Scroll(col);
    }
}

// MARK: - Wi-Fi

public sealed class WifiPage : PageBase
{
    bool scanning;
    public WifiPage(Shell s) : base(s) { Loaded += (_, _) => Scan(); }

    void Scan() { scanning = true; Render(); Work(() => WiFi.Shared.Refresh(true), () => { scanning = false; Render(); }); }

    protected override UIElement Build()
    {
        var w = WiFi.Shared;
        var col = new StackPanel();
        col.Children.Add(Ui.Row(ToolPages.Title("wifi"), Ui.H(8, w.HasAdapter ? Ui.Toggle("Wi-Fi", w.PowerOn, on => Work(() => { w.SetPower(on); w.Refresh(true); }, Render)) : null, Ui.Btn(scanning ? "Scanning…" : "Scan", Scan, small: true))));
        if (w.Message != null) col.Children.Add(Ui.T(w.Message, 12, color: Look.Heat, wrap: true).Also(t => t.Margin = new Thickness(0, 10, 0, 0)));
        if (!w.LocationAllowed) col.Children.Add(Ui.Btn("Open Location settings", () => Platform.Open("ms-settings:privacy-location"), small: true).Also(b => b.Margin = new Thickness(0, 8, 0, 0)));
        if (!w.HasAdapter)
        {
            if (w.Wired is { } c)
                col.Children.Add(Ui.Card(Ui.V(8, Ui.Caps("Connected by cable"),
                    Ui.H(12, Ui.Icon("network", 26, Look.Accent), Ui.V(2, Ui.T(c.Name, 22, FontWeights.Bold),
                        Ui.T($"{(c.Mbps >= 1000 ? $"{c.Mbps / 1000.0:0.#} Gbps" : $"{c.Mbps} Mbps")} link{(c.Ip != null ? " · " + c.Ip : "")}", 12, color: Look.Secondary)))), 18).Also(x => x.Margin = new Thickness(0, 16, 0, 0)));
            col.Children.Add(Ui.Btn("Network settings", () => Platform.Open("ms-settings:network-status"), small: true).Also(b => b.Margin = new Thickness(0, 12, 0, 0)));
            return Ui.Scroll(col);
        }
        if (w.Ssid != null)
            col.Children.Add(Ui.Card(Ui.V(8, Ui.Caps("Connected"),
                Ui.H(12, Ui.Icon("wifi", 26, Look.Accent), Ui.V(2, Ui.T(w.Ssid, 22, FontWeights.Bold), Ui.T($"Signal {w.Rssi}%{(w.TxRate > 0 ? $" · {w.TxRate:0} Mbps" : "")}{(w.Ip != null ? " · " + w.Ip : "")}", 12, color: Look.Secondary))),
                Ui.Bar(w.Rssi / 100.0, w.Rssi > 60 ? Look.Good : w.Rssi > 35 ? Look.Net : Look.Warn, 6)), 18).Also(c => c.Margin = new Thickness(0, 16, 0, 0)));
        col.Children.Add(Ui.Caps($"Networks nearby · {w.Networks.Count}").Also(t => t.Margin = new Thickness(0, 20, 0, 8)));
        if (w.Networks.Count == 0 && w.Scanned && !scanning && w.LocationAllowed)
            col.Children.Add(Ui.T(w.PowerOn ? "None found. Scan again in a moment: Windows refreshes its list every few seconds." : "Wi-Fi is off. Turn it on to see networks nearby.", 12, color: Look.Secondary, wrap: true));
        foreach (var n in w.Networks.OrderByDescending(n => n.Ssid == w.Ssid).ThenByDescending(n => n.Rssi))
        {
            var net = n;
            col.Children.Add(Ui.Card(Ui.Row(
                Ui.H(10, Ui.T(new string('▮', Math.Max(1, n.Bars)) + new string('▯', Math.Max(0, 4 - n.Bars)), 12, color: Look.Accent, mono: true),
                    Ui.V(0, Ui.T(n.Ssid, 13, n.Ssid == w.Ssid ? FontWeights.Bold : FontWeights.Normal), Ui.T($"{(n.Secure ? "secured" : "open")} · channel {n.Channel}{(n.Known ? " · saved" : "")}", 10, color: Look.Secondary))),
                n.Ssid == w.Ssid ? (UIElement)Ui.T("connected", 11, color: Look.Good) : Ui.Btn("Join", () =>
                {
                    string? pw = null;
                    if (net.Secure && !net.Known) { pw = Ask.Text("Join " + net.Ssid, "Password:"); if (pw == null) return; }
                    Work(() => { w.Join(net, pw); w.Refresh(false); }, Render);
                }, small: true)), 10).Also(c => c.Margin = new Thickness(0, 0, 0, 6)));
        }
        return Ui.Scroll(col);
    }
}

// MARK: - Sound Mixer

public sealed class SoundPage : PageBase
{
    public SoundPage(Shell s) : base(s) { }

    protected override UIElement Build()
    {
        var m = Mixer.Shared;
        m.Refresh();
        var col = new StackPanel();
        col.Children.Add(ToolPages.Title("sound"));
        if (m.Problem != null) col.Children.Add(Ui.T(m.Problem, 12, color: Look.Heat, wrap: true));
        var outCombo = new ComboBox { ItemsSource = m.Devices.Select(d => d.Name).ToList(), SelectedIndex = m.OutputIndex, MinWidth = 280 };
        outCombo.SelectionChanged += (_, _) => { if (outCombo.SelectedIndex >= 0 && outCombo.SelectedIndex != m.OutputIndex) { m.SetOutput(outCombo.SelectedIndex); Render(); } };
        var master = new Slider { Minimum = 0, Maximum = 1, Value = m.Master, Width = 320 };
        master.ValueChanged += (_, e) => m.SetMaster((float)e.NewValue);
        col.Children.Add(Ui.Card(Ui.V(12,
            Ui.Row(Ui.H(10, Ui.Icon("speaker.wave.2", 20, Look.Accent), Ui.T("Main volume", 15, FontWeights.SemiBold)), Ui.Toggle("Mute", m.Muted, v => m.SetMute(v))),
            master, Ui.H(10, Ui.T("Output", 12, color: Look.Secondary), outCombo)), 18).Also(c => c.Margin = new Thickness(0, 16, 0, 0)));
        col.Children.Add(Ui.Row(Ui.Caps("Apps"), Ui.Btn("Reset all to 100%", () => { m.ResetAll(); Render(); }, small: true)).Also(r => r.Margin = new Thickness(0, 20, 0, 8)));
        foreach (var a in m.Apps)
        {
            var app = a;
            var s = new Slider { Minimum = 0, Maximum = 1, Value = a.Level, Width = 280 };
            s.ValueChanged += (_, e) => m.SetLevel(app.Id, (float)e.NewValue);
            col.Children.Add(Ui.Card(Ui.Row(Ui.H(10, new System.Windows.Controls.Image { Source = Thumbs.Icon(Vitals.Apps.FirstOrDefault(x => x.Name == a.Name)?.ExePath, 32), Width = 22, Height = 22 },
                Ui.V(0, Ui.T(a.Name, 13, FontWeights.SemiBold), Ui.T(a.Playing ? "playing" : "quiet", 10, color: a.Playing ? Look.Good : Look.Tertiary))), s), 12).Also(c => c.Margin = new Thickness(0, 0, 0, 8)));
        }
        if (m.Apps.Count == 0) col.Children.Add(Ui.T("No apps are using sound right now.", 13, color: Look.Secondary));
        return Ui.Scroll(col);
    }
}
