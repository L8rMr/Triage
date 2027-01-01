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

/// Tools: every tool, in four groups by what you're trying to do. Right-click to pin.
public sealed class ToolsHub : PageBase
{
    string query = "";
    public ToolsHub(Shell s) : base(s) { }
    Live grid = null!;
    /// What's typed to find a tool.
    public string Query { get => query; set => query = value; }

    /// The four groups with their tools, narrowed by what's typed.
    public List<(string group, List<ToolDef> tools)> Groups => Tools.Categories.Select(c => (c, Tools.In(c).Where(t => query.Length == 0 || (t.Title + " " + t.Blurb).Contains(query, StringComparison.OrdinalIgnoreCase)).ToList())).Where(g => g.Item2.Count > 0).ToList();
    public void Open(ToolDef t) => Shell.Go(Tools.Route(t));
    public ContextMenu MenuFor(ToolDef t)
    {
        var pinned = Tools.Favorites.Contains(t.Id); var m = new ContextMenu();
        m.Items.Add(Shell.Menu("Open", () => Open(t)));
        if (Tools.Find(t.Id) != null && t.Id != "clean") m.Items.Add(Shell.Menu(pinned ? "Unpin" : "Pin", () => { Tools.Pin(t.Id, !pinned); Shell.Rebuild(); }));
        return m;
    }

    protected override UIElement Build()
    {
        var find = Ui.Field(query, "Find a tool", 220); Aid.SetSign(find, "search");
        find.TextChanged += (_, _) => { query = find.Text; grid.Refresh(); };
        find.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter && Groups.FirstOrDefault().tools is { Count: > 0 } l) Open(l[0]); };
        grid = new Live(() => new Adapt(Columns), onTick: false);
        return Ui.Page("Tools", null, null, find, new UIElement?[] { grid });
    }

    UIElement Columns(bool narrow)
    {
        var groups = Groups;
        if (groups.Count == 0) return Ui.Empty("tools", "No tool by that name.", "Try what you want done: rename, space, internet.");
        var across = narrow ? 2 : 4; var g = new Grid();
        for (var i = 0; i < across; i++) g.ColumnDefinitions.Add(new ColumnDefinition());
        for (var i = 0; i < groups.Count; i++)
        {
            if (i % across == 0) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var v = new StackPanel { Margin = new Thickness(i % across == 0 ? 0 : 12, i >= across ? 20 : 0, i % across == across - 1 ? 0 : 12, 0) };
            v.Children.Add(new Border { Child = Ui.Head(groups[i].group), BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 0, 0, 8), Margin = new Thickness(0, 0, 0, 6) });
            foreach (var t in groups[i].tools) v.Children.Add(Ui.Tile(t.Symbol, t.Title, t.Blurb, () => Open(t)).Also(x => x.ContextMenu = MenuFor(t)));
            Grid.SetColumn(v, i % across); Grid.SetRow(v, i / across); g.Children.Add(v);
        }
        return g;
    }
}

public static class ToolPages
{
    /// A folder in a sentence: your own by its name, not a lone "~".
    public static string Where(string p) => string.Equals(p.TrimEnd('\\'), Platform.Home.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase) ? Folders.Name(p) : Platform.Tilde(p);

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
        "guard" => new GuardPage(s),
        "sweep" => new SweepPage(s),
        "stats" => new StatsPage(s),
        "rewind" => new RewindPage(s),
        "live" => new WiresPage(s),
        "xray" => new XRayPage(s),
        "exposure" => new ExposurePage(s),
        "sensors" or "privacy" or "crashes" or "browsers" or "alerts" => new ReportPage(s, id),
        _ => new ToolsHub(s),
    };

    /// A tool's page, in shared pieces. `sentence` null: the tool is a place, not a finding.
    public static UIElement Page(string id, string? sentence, string? note, UIElement? actions, IEnumerable<UIElement?> body, UIElement? foot = null, bool fill = false) => Ui.Page(Tools.Find(id)!.Title, sentence, note, actions, body, foot, fill);

    public static string Plural(int n, string w) => $"{n:N0} {(n == 1 ? w : w.EndsWith("copy") ? "copies" : w + "s")}";
}

// MARK: - Tidy Downloads

public sealed class TidyPage : PageBase
{
    List<TidyItem> items = new();
    HashSet<string> skip = new();
    string kindFilter = "all";
    public TidyPage(Shell s) : base(s) { Loaded += (_, _) => Load(); }

    bool loaded;
    void Load() { if (!Demo.On) Work(Tidier.Plan, l => { items = l; loaded = true; Render(); }); }

    protected override UIElement Build()
    {
        if (Demo.On && items.Count == 0) items = Demo.Files(Demo.Downloads).Where(f => !f.Dir).Select(f => new TidyItem { Path = f.Path, Name = f.Name, Size = f.Size, Kind = f.Kind switch { "Video" => "Videos", "Audio" => "Audio", "Archive" => "Archives", "Program" => "Installers", "Image" => "Images", _ => "Documents" }, Added = new DateTimeOffset(f.Modified).ToUnixTimeSeconds() }).ToList();
        var kinds = items.GroupBy(i => i.Kind).OrderByDescending(g => g.Count()).Select(g => (g.Key, $"{g.Key}, {g.Count()}")).ToList();
        kinds.Insert(0, ("all", $"All, {items.Count}"));
        var picked = items.Where(i => !skip.Contains(i.Path)).ToList(); var shown = items.Where(i => kindFilter == "all" || i.Kind == kindFilter).ToList();
        void Tidy() => Work(() => Tidier.Apply(picked), moved => { Shell.Toast($"Tidied {ToolPages.Plural(moved.Count, "file")}.", () => { FileOps.MoveBack(moved); Load(); }); Load(); });
        if (items.Count == 0) return ToolPages.Page("tidy", loaded ? "Downloads is already tidy." : "Looking through Downloads.", null, null, Array.Empty<UIElement?>());
        var cols = new[] { new Col("", 34), new Col("", 26), new Col("Name", 0), new Col("Goes to", 120), new Col("From", 140), new Col("Size", 90, null, true), new Col("Added", 110, null, true) };
        return ToolPages.Page("tidy", $"{ToolPages.Plural(items.Count, "loose file")} could go into folders.", "Untick anything you want left where it is. You can undo it.", Ui.Combo(kinds, kindFilter, k => { kindFilter = k; Render(); }, 170, "Kind"), new UIElement?[]
        {
            Table.Header(cols, "", true, _ => { }),
            Ui.V(0, shown.Select((i, n) =>
            {
                var it = i; var on = !skip.Contains(i.Path); void Flip() { if (!skip.Remove(it.Path)) skip.Add(it.Path); RenderKeepingScroll(); }
                return (UIElement)Table.Row(cols, new UIElement?[]
                {
                    Ui.Tick(on, act: Flip, name: i.Name), Ui.FileIcon(i.Path), Ui.H(8, Ui.T(i.Name, 13), i.Flags.Length > 0 ? Ui.Tag(i.Flags, "warm") : null!), Ui.T(i.Kind, 12, color: Look.Secondary), Ui.T(i.Source ?? "", 12, color: Look.Secondary), Ui.T(Fmt.Bytes(i.Size), 12), Ui.T(SearchPage.Ago(i.Added), 12, color: Look.Secondary),
                }, doubleClick: () => Platform.Open(it.Path), alt: n % 2 == 1);
            }).ToArray()),
        }, Ui.Foot($"{ToolPages.Plural(picked.Count, "file")} ticked", $"{Fmt.Gb(picked.Sum(i => (double)i.Size))} in all.", Ui.Btn($"Tidy {ToolPages.Plural(picked.Count, "File")}", Tidy, primary: true).Also(x => x.IsEnabled = picked.Count > 0)));
    }
}

// MARK: - Clipboard

public sealed class ClipboardPage : PageBase
{
    string filter = "";
    public ClipboardPage(Shell s) : base(s) { ClipboardStore.Shared.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded) RenderKeepingScroll(); }); }

    protected override UIElement Build()
    {
        var f = Ui.Field(filter, "Filter", 180);
        f.TextChanged += (_, _) => { filter = f.Text; list.Refresh(); };
        list = new Live(Clips, onTick: false);
        return ToolPages.Page("clipboard", null, $"Everything you copy, newest first. Text you copy on a paired {Phone.Word} shows up here too.", Ui.H(8, f, Ui.Btn("Clear Unpinned", () => { if (Ui.Confirm("Clear everything that isn't pinned?", "You can't undo this.", "Clear Unpinned", "Clipboard", danger: true)) ClipboardStore.Shared.Clear(); })), new UIElement?[] { list });
    }

    Live list = null!;

    UIElement Clips()
    {
        var clips = ClipboardStore.Shared.Clips.Where(c => filter.Length == 0 || c.Text.Contains(filter, StringComparison.OrdinalIgnoreCase)).Take(300).ToList();
        if (clips.Count == 0) return Ui.Empty("clips", filter.Length > 0 ? "Nothing matches." : "Nothing copied yet.", filter.Length > 0 ? "Try fewer letters." : "Copy something and it appears here.");
        return Ui.Rows(clips.Select(c =>
        {
            var clip = c;
            UIElement lead = c.Kind == "color" && TryColor(c.Text) is Color col ? new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(Math.Min(5, Look.Radius)), Background = new SolidColorBrush(col), BorderBrush = Look.Stroke, BorderThickness = new Thickness(1) }
                : Ui.Icon(c.Kind switch { "link" => "browsers", "code" => "ports", "files" => "dupes", _ => "clips" }, 16, Look.Secondary);
            var text = c.Text.Length > 400 ? c.Text[..400] + "…" : c.Text;
            var row = new DockPanel { Margin = new Thickness(0, 10, 0, 10), Background = Brushes.Transparent };
            ((FrameworkElement)lead).Margin = new Thickness(0, 2, 14, 0); ((FrameworkElement)lead).VerticalAlignment = VerticalAlignment.Top; DockPanel.SetDock(lead, Dock.Left); row.Children.Add(lead);
            var acts = Ui.H(2, Ui.IconBtn("dupes", () => { ClipboardStore.Shared.CopyText(clip.Text); Shell.Toast("Copied"); }, "Copy again"), Ui.Link(clip.Pinned ? "Unpin" : "Pin", () => ClipboardStore.Shared.Pin(clip.Id, !clip.Pinned)), Ui.IconBtn("trash", () => ClipboardStore.Shared.Remove(clip.Id), "Remove from the list"));
            acts.VerticalAlignment = VerticalAlignment.Top; acts.Margin = new Thickness(16, -4, 0, 0); DockPanel.SetDock(acts, Dock.Right); row.Children.Add(acts);
            row.Children.Add(Ui.V(2, Ui.T(text, 13, mono: c.Kind == "code", wrap: true).Also(t => t.MaxHeight = 80), Ui.T($"{SearchPage.Ago(c.Date)}{(c.Source != null ? ", " + c.Source : "")}{(c.Pinned ? ", pinned" : "")}", 11, color: Look.Secondary)));
            row.MouseLeftButtonDown += (_, e) => { if (e.ClickCount == 2) { ClipboardStore.Shared.CopyText(clip.Text); Shell.Toast("Copied"); } };
            if (c.Kind == "link") row.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open Link", () => Platform.Open(clip.Text.Trim())) } };
            return (UIElement)row;
        }));
    }

    static Color? TryColor(string s) { try { return (Color)ColorConverter.ConvertFromString(s.Trim()); } catch { return null; } }
}

// MARK: - Converter

public sealed class ConverterPage : PageBase
{
    /// Files sent here from Files, for the next time this page shows.
    public static List<string>? Pending;
    public override void Reopen(string route) { if (Pending is not { } p) return; Pending = null; files.Clear(); files.AddRange(p.Where(File.Exists)); Render(); }
    readonly List<string> files = new();
    string? target;
    double quality = 0.85;
    string? outDir;
    string status = "";
    bool busy;
    public ConverterPage(Shell s) : base(s) { AllowDrop = true; Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f) { files.AddRange(f.Where(File.Exists)); Render(); } }; }

    protected override UIElement Build()
    {
        var pick = Ui.Btn("Choose Files…", () =>
        {
            var d = new Microsoft.Win32.OpenFileDialog { Multiselect = true };
            if (d.ShowDialog() == true) { files.AddRange(d.FileNames); Render(); }
        }, icon: "add");
        if (files.Count == 0)
            return ToolPages.Page("converter", null, "Change pictures, sound, video, and documents into another type, as many at once as you like.", null, new UIElement?[] { Ui.Empty("convert", "Drop files here.", "Or choose them. The originals stay as they are.", pick), status.Length > 0 ? Ui.Note(status) : null });
        var fams = files.Select(Converter.FamilyOf).Distinct().ToList();
        var outs = fams.Count == 1 ? Converter.Outputs(fams[0]).ToList() : fams.Select(f => Converter.Outputs(f)).Aggregate((a, b) => a.Intersect(b)).ToList();
        if (target == null || !outs.Contains(target)) target = outs.FirstOrDefault();
        UIElement choices = outs.Count == 0
            ? Ui.Trouble(fams.Any(f => f is "audio" or "video") && Converter.Ffmpeg == null ? "Sound and video need FFmpeg." : "These can't be converted together.", fams.Any(f => f is "audio" or "video") && Converter.Ffmpeg == null ? "In a terminal, type winget install ffmpeg. Then open Triage again." : "Pick files of one kind.")
            : Ui.Rows(Ui.Setting("Change them to", null, Ui.Combo(outs.Select(o => (o, Converter.Describe(o))), target!, v => { target = v; Render(); }, 240, "Change them to")),
                Ui.Setting("Quality", "Higher looks better and takes more room.", Ui.Slide(0.3, 1, quality, v => $"{v * 100:0}%", v => quality = v, 200, "Quality")),
                Ui.Setting("Save them", outDir == null ? "Next to each file" : Platform.Tilde(outDir), Ui.Btn("Change…", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { outDir = d.FolderName; Render(); } })));
        return ToolPages.Page("converter", ToolPages.Plural(files.Count, "file") + " to change.", null, Ui.H(8, pick, Ui.Btn("Clear", () => { files.Clear(); Render(); })), new UIElement?[]
        {
            choices, Ui.Section("Files", null, Ui.Rows(files.Take(200).Select(f => (UIElement)Ui.Item(Ui.FileIcon(f), Path.GetFileName(f), Platform.Tilde(Path.GetDirectoryName(f) ?? "")))))
        }, outs.Count == 0 ? null : Ui.Foot(busy ? status : ToolPages.Plural(files.Count, "file"), "The originals stay as they are.", Ui.Btn(busy ? "Converting" : $"Convert {ToolPages.Plural(files.Count, "File")}", Convert, primary: true).Also(b => b.IsEnabled = !busy)));
    }

    void Convert()
    {
        var list = files.ToList(); var ext = target!; var q = quality; var dir = outDir;
        busy = true; status = "Converting"; Render();
        Task.Run(() =>
        {
            var made = new List<string>(); var failed = 0;
            for (var i = 0; i < list.Count; i++)
            {
                var n = i;
                Dispatcher.BeginInvoke(() => { status = $"Converting {n + 1} of {list.Count}"; RenderKeepingScroll(); });
                try { made.AddRange(Converter.Convert(list[i], ext, dir ?? Path.GetDirectoryName(list[i])!, q)); } catch { failed++; }
            }
            Dispatcher.BeginInvoke(() =>
            {
                busy = false; status = $"Made {ToolPages.Plural(made.Count, "file")}{(failed > 0 ? $", {failed} failed" : "")}.";
                files.Clear(); Render();
                Shell.Toast(status, () => { made.ForEach(Platform.Unmake); Tally.Count("files.made", -made.Count); });
                if (made.Count > 0) Platform.Reveal(made[0]);
            });
        });
    }
}

// MARK: - Batch Rename

public sealed class RenamePage : PageBase
{
    public static List<string>? Pending;
    public override void Reopen(string route) { if (Pending is not { } p) return; Pending = null; files.Clear(); files.AddRange(p); Render(); }
    readonly List<string> files = new();
    string pattern = "{name}", find = "", replace = "", caseMode = "keep";
    bool regex; int start = 1, pad = 2;
    public RenamePage(Shell s) : base(s) { AllowDrop = true; Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f) { files.AddRange(f); Render(); } }; }

    protected override UIElement Build()
    {
        var pick = Ui.Btn("Choose Files…", () => { var d = new Microsoft.Win32.OpenFileDialog { Multiselect = true }; if (d.ShowDialog() == true) { files.AddRange(d.FileNames); Render(); } }, icon: "add");
        if (files.Count == 0) return ToolPages.Page("rename", null, "Give many files new names at once, with numbers, dates, and find and replace.", null, new UIElement?[] { Ui.Empty("rename", "Drop files here.", "Or choose them. You see every new name before anything changes.", pick) });
        TextBox F(string v, string hint, double w, Action<string> set) { var t = Ui.Field(v, hint, w); t.TextChanged += (_, _) => { set(t.Text); preview.Refresh(); }; return t; }
        preview = new Live(Preview, onTick: false);
        return ToolPages.Page("rename", ToolPages.Plural(files.Count, "file") + " to rename.", null, Ui.H(8, pick, Ui.Btn("Clear", () => { files.Clear(); Render(); })), new UIElement?[]
        {
            Ui.Rows(
                Ui.Setting("Name", "Put these where you want them: {name} {n} {date} {created} {folder}", F(pattern, "{name}", 280, v => pattern = v)),
                Ui.Setting("Find and replace", null, Ui.H(8, F(find, "Find", 150, v => find = v), F(replace, "Replace with", 150, v => replace = v), Ui.Check("Pattern", regex, v => { regex = v; preview.Refresh(); }))),
                Ui.Setting("Numbers", "For {n}", Ui.H(8, Ui.T("Start at", 13, color: Look.Secondary), F(start.ToString(), "1", 64, v => int.TryParse(v, out start)), Ui.T("Digits", 13, color: Look.Secondary), F(pad.ToString(), "2", 56, v => int.TryParse(v, out pad)))),
                Ui.Setting("Capitals", null, Ui.Combo(new[] { ("keep", "As they are"), ("lower", "all small"), ("upper", "ALL CAPITALS"), ("title", "First Letter Of Each"), ("kebab", "words-with-dashes") }, caseMode, v => { caseMode = v; preview.Refresh(); }, 200, "Capitals"))),
            preview,
        }, Ui.Foot("Look the names over", "You can undo it.", Ui.Btn("Rename", Apply, primary: true)));
    }

    Live preview = null!;
    List<RenamePlan> Plan() => BatchRename.Plan(files, pattern, find, replace, regex, caseMode, start, Math.Clamp(pad, 1, 8));

    void Apply()
    {
        var plan = Plan(); if (!plan.Any(p => !p.Clash && p.Name != Path.GetFileName(p.Path))) { Shell.Toast("The names wouldn't change."); return; }
        var undo = plan.Where(p => !p.Clash).Select(p => (to: Path.Combine(Path.GetDirectoryName(p.Path)!, p.Name), from: p.Path)).ToList();
        var (n, skipped) = BatchRename.Apply(plan);
        Shell.Toast($"Renamed {ToolPages.Plural(n, "file")}{(skipped.Count > 0 ? $", and left {skipped.Count} alone" : "")}.", () => { foreach (var (to, from) in undo) try { if (File.Exists(to)) File.Move(to, from); else if (Directory.Exists(to)) Directory.Move(to, from); } catch { } });
        for (var i = 0; i < files.Count; i++) { var p = plan.FirstOrDefault(x => x.Path == files[i]); if (p != null && !p.Clash) files[i] = Path.Combine(Path.GetDirectoryName(p.Path)!, p.Name); }
        Render();
    }

    UIElement Preview()
    {
        var plan = Plan(); var clashes = plan.Count(p => p.Clash);
        var cols = new[] { new Col("Now", 0), new Col("After", 0) };
        return Ui.Section("New names", clashes > 0 ? $"{ToolPages.Plural(clashes, "name")} would be the same as another file's, so {(clashes == 1 ? "it stays" : "they stay")} as {(clashes == 1 ? "it is" : "they are")}." : null, Table.Header(cols, "", true, _ => { }),
            Ui.V(0, plan.Take(400).Select((p, i) => (UIElement)Table.Row(cols, new UIElement?[] { Ui.T(Path.GetFileName(p.Path), 13, color: Look.Secondary), Ui.T(p.Name, 13, color: p.Clash ? Look.Warn : null) }, alt: i % 2 == 1)).ToArray()));
    }
}

// MARK: - Folder Autopilot

public sealed class AutopilotPage : PageBase
{
    public AutopilotPage(Shell s) : base(s) { RuleStore.Shared.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded) RenderKeepingScroll(); }); }

    protected override UIElement Build()
    {
        var rules = RuleStore.Shared.Rules; var add = Ui.Btn("New Rule", () => { RuleStore.Shared.Rules.Add(new Rule()); RuleStore.Shared.Save(); }, primary: true, icon: "add");
        var on = rules.Count(r => r.Enabled);
        return ToolPages.Page("autopilot", rules.Count == 0 ? "No folder sorts itself yet." : on == 0 ? "All the rules are off." : $"{ToolPages.Plural(on, "rule")} {(on == 1 ? "is" : "are")} sorting files.", "Rules run every few minutes while Triage is open, and every move can be undone.", add, rules.Count == 0
            ? new UIElement?[] { Ui.Empty("autopilot", "Try one.", "When a screenshot has been on the Desktop for 3 days, move it to Pictures\\Screenshots.", Ui.Btn("Add That Rule", () => { RuleStore.Shared.Rules.Add(new Rule { Name = "Old screenshots", Folder = "Desktop", Kind = "screenshots", OlderThanDays = 3, Destination = Path.Combine(Places.Pictures, "Screenshots") }); RuleStore.Shared.Save(); })) }
            : new UIElement?[] { Ui.Rows(rules.Select(r => (UIElement)Editor(r))) });
    }

    FrameworkElement Editor(Rule r)
    {
        void Save() => RuleStore.Shared.Save();
        TextBox F(string v, string hint, double w, Action<string> set) { var t = Ui.Field(v, hint, w); t.LostFocus += (_, _) => { if (t.Text == v) return; set(t.Text); Save(); }; return t; }
        FrameworkElement Pick(Action<string> set) => Ui.IconBtn("folder", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { set(d.FolderName); Save(); } }, "Choose a folder");
        TextBlock W(string t) => Ui.T(t, 13, color: Look.Secondary);
        var matches = RuleStore.Shared.Matches(r).Count;
        WrapPanel Line(params UIElement[] kids) { var w = new WrapPanel(); foreach (FrameworkElement k in kids) { k.Margin = new Thickness(0, 4, 8, 4); k.VerticalAlignment = VerticalAlignment.Center; w.Children.Add(k); } return w; }
        return Ui.V(4,
            Ui.Row(Ui.H(12, Ui.Toggle("", r.Enabled, v => { r.Enabled = v; Save(); }, r.Name), F(r.Name, "Name", 220, v => r.Name = v)), Ui.H(6,
                Ui.Btn($"Run Now, {matches}", () => { var moved = RuleStore.Shared.Run(r); Shell.Toast($"“{r.Name}” moved {ToolPages.Plural(moved.Count, "file")}.", () => { FileOps.MoveBack(moved); Triage.Remote.RemoteUndo.Rest(moved.Select(m => m.from)); }); }).Also(b => b.IsEnabled = matches > 0),
                Ui.IconBtn("trash", () => { if (Ui.Confirm($"Remove the rule “{r.Name}”?", "Files it already moved stay where they are.", "Remove", "Folder Autopilot")) { RuleStore.Shared.Rules.Remove(r); Save(); } }, "Remove this rule"))),
            Line(W("When"), Ui.Combo(new[] { ("any", "any file"), ("images", "a picture"), ("documents", "a document"), ("videos", "a video"), ("audio", "a sound"), ("archives", "an archive"), ("installers", "an installer"), ("screenshots", "a screenshot") }, r.Kind, v => { r.Kind = v; Save(); }, 150, "Kind of file"), W("is in"), F(r.Folder, "Folder", 200, v => r.Folder = v), Pick(v => r.Folder = v),
                W("and its name has"), F(r.NameContains, "anything", 130, v => r.NameContains = v), W("and it's older than"), F(r.OlderThanDays.ToString(), "0", 56, v => r.OlderThanDays = int.TryParse(v, out var d) ? d : 0), W("days,")),
            Line(Ui.Segments(new List<(string, string)> { ("move", "Move it to"), ("trash", "Recycle it") }, r.Action, v => { r.Action = v; Save(); }), r.Action == "move" ? F(r.Destination, "Folder", 260, v => r.Destination = v) : new Border(), r.Action == "move" ? Pick(v => r.Destination = v) : new Border()),
            Ui.T(r.Sentence.TrimEnd('.') + "." + (r.LastRun is double t ? $" Last ran {SearchPage.Ago(t)}, moved {r.LastCount}." : ""), 11, color: Look.Secondary, wrap: true)).Also(v => v.Margin = new Thickness(0, 14, 0, 14));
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
        var nodes = model.Nodes.ToList(); var top = nodes.MaxBy(n => n.Size); var sum = nodes.Sum(n => (double)n.Size);
        var roots = Ui.H(8, Ui.IconBtn("back", () => { if (trail.Count > 0) { var b = trail[^1]; trail.RemoveAt(trail.Count - 1); model.Load(b); } }, "Back").Also(b => b.IsEnabled = trail.Count > 0),
            Ui.Combo(DriveInfo.GetDrives().Where(d => d.IsReady).Select(d => (d.Name, Folders.Name(d.Name))).Prepend((Places.Home, "Your folder")).Prepend(("", Folders.Name(model.Root))).DistinctBy(x => x.Item2).ToList(), "", d => { if (d.Length > 0) Go(d); }, 200, "Where to look"), Ui.Btn("Look Again", () => model.Load(model.Root, true)));
        var map = new Treemap(nodes.Select(n => (n.Name, (double)n.Size, (object)n)).ToList(), o => { var n = (DiskNode)o; if (n.Dir) Go(n.Path); else Platform.Reveal(n.Path); }) { MinHeight = 260 };
        var menu = new ContextMenu(); map.ContextMenu = menu;
        map.ContextMenuOpening += (_, _) =>
        {
            menu.Items.Clear();
            foreach (var n in nodes.OrderByDescending(n => n.Size).Take(12))
            {
                var sub = new MenuItem { Header = $"{n.Name}, {Fmt.Gb(n.Size)}" };
                sub.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Reveal(n.Path)));
                sub.Items.Add(Shell.Menu("Can I Delete This?", () => Advisor.Show(Shell, n.Path)));
                sub.Items.Add(Shell.Menu("Move to Recycle Bin", () => { Platform.Recycle(n.Path); Shell.Toast($"“{n.Name}” is in the Recycle Bin.", () => RecycleBin.PutBack(new() { n.Path })); model.Load(model.Root, true); }));
                menu.Items.Add(sub);
            }
        };
        var say = model.Loading ? $"Measuring. {model.Scanned:N0} files so far." : top == null ? "This folder is empty." : $"{top.Name} is the biggest, {Fmt.Gb(top.Size)}.";
        return ToolPages.Page("diskmap", say, $"{ToolPages.Where(model.Root)}, {Fmt.Gb(sum)} in {ToolPages.Plural(nodes.Count, "thing")}. A bigger box takes more room. Click a folder to go inside.", roots, new UIElement?[] { map }, fill: true);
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
        var bad = model.Drives.FirstOrDefault(d => d.Level is not "good" and not "unknown" && d.Level == "warn");
        var say = loading ? "Asking the drives how they are." : model.Drives.Count == 0 ? "No drive shared its health." : bad != null ? $"{bad.Name} needs a look." : model.Drives.Count == 1 ? "The disk is all right." : "Every disk is all right.";
        var body = new List<UIElement?>();
        foreach (var d in model.Drives)
            body.Add(Ui.Section(d.Name, d.Summary, Ui.H(8, Ui.Tag(d.Level == "good" ? "Healthy" : d.Level == "warn" ? "Needs a look" : "Doesn't say", d.Level == "good" ? "good" : d.Level == "warn" ? "warn" : "plain"), Ui.T($"{(d.Ssd ? "SSD" : "Hard drive")}, {(d.Internal ? "built in" : "plugged in")}, {Fmt.Gb(d.Size)}{(d.Bus is { Length: > 0 } bus ? $", {bus}" : "")}", 12, color: Look.Secondary)).Also(h => h.Margin = new Thickness(0, 0, 0, 8)),
                d.Wear is int w ? Ui.Line(new Reading("wear", "Wear", w / 100.0, 0.9, w >= 90, true, $"{w}%", "of its life used", "", "", null)) : null, d.Temp is int t ? Ui.Line(new Reading("temp", "Heat", t / 100.0, 0.7, t >= 70, false, $"{t} °C", "", "", "", null)) : null,
                d.Hours is long h ? Ui.Fact("On for", $"{h:N0} hours in all") : null, d.ReadErrors is { } e ? Ui.Fact("Read errors", $"{e:N0}") : null, Ui.Fact("Health", d.Health), d.Notes.Length > 0 ? Ui.Note(d.Notes) : null));
        if (model.Volumes.Count > 0) body.Add(Ui.Section("Drives", null, Ui.Rows(model.Volumes.Select(v => { var f = 1 - (double)v.Free / Math.Max(1, v.Total); return (UIElement)Ui.Item(Ui.Icon("storage", 16, Look.Secondary), v.Name, $"{Fmt.Gb(v.Free)} free of {Fmt.Gb(v.Total)}, {v.Format}", Ui.H(8, Ui.Bar(f, mark: 0.9, past: f > 0.9, warn: true).Also(b => b.Width = 160), Ui.Btn("Check for Errors", () => RunCheck(v.Path)), Ui.Btn("Open", () => Shell.Go("place:" + v.Path)))); }))));
        if (check != null) body.Add(Ui.Section("The check", null, new Box(Part.Code, Ui.T(check, 12, wrap: true))));
        if (!loading) body.Add(Ui.Note(model.RestorePoints > 0 ? $"Windows has {ToolPages.Plural(model.RestorePoints, "restore point")} to go back to." : "Windows has no restore points. Turn on System Protection to be able to go back after a bad update."));
        return ToolPages.Page("diskhealth", say, "Each drive's own report, read through Windows. Some USB drives don't share theirs.", null, body);
    }

    void RunCheck(string vol)
    {
        // Scanning a drive needs administrator rights: ask Windows (the usual Yes/No prompt), run the read-only scan
        // there, and bring its answer back through a temp file.
        var letter = vol[0];
        check = $"Checking {letter}: (read-only). Say Yes to Windows' prompt."; Render();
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
        check = $"Checking {letter}: (read-only). This can take a few minutes on a big drive."; Render();
        Work(() =>
        {
            p?.WaitForExit(15 * 60_000);
            try { return File.Exists(outFile) ? File.ReadAllText(outFile).Trim() : ""; }
            finally { try { File.Delete(outFile); } catch { } }
        }, r =>
        {
            check = r switch
            {
                "" => $"The check on {letter}: didn't finish. Try again, or open File Explorer, right-click {letter}:, then Properties, Tools, Check.",
                var x when x.Contains("NoErrorsFound", StringComparison.OrdinalIgnoreCase) => $"{letter}: No errors found.",
                var x when x.Contains("ErrorsFound", StringComparison.OrdinalIgnoreCase) || x.Contains("SpotFix", StringComparison.OrdinalIgnoreCase)
                    => $"{letter}: Windows found errors. To fix them, open File Explorer, right-click {letter}:, then Properties, Tools, Check, Repair drive (C: is repaired on the next restart).",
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
        var groups = model.Groups.ToList(); var extra = groups.SelectMany(g => g.Where(f => f.Path != Kept(g).Path)).ToList();
        var min = Ui.Field(model.MinMB.ToString(), "1", 60);
        min.LostFocus += (_, _) => model.MinMB = double.TryParse(min.Text, out var m) ? m : 1;
        void Scan() { keep.Clear(); searched = true; model.Scan(); }
        void Recycle()
        {
            var paths = extra.Select(f => f.Path).ToList(); var bytes = extra.Sum(f => (double)f.Size);
            if (!Ui.Confirm($"Move {ToolPages.Plural(paths.Count, "copy")} to the Recycle Bin?", $"One of each stays. They take {Fmt.Gb(bytes)}, which comes back when the Recycle Bin is emptied, and you can undo it.", $"Move {ToolPages.Plural(paths.Count, "Copy").Replace("Copys", "Copies")}", "Duplicate Finder")) return;
            foreach (var p in paths) Platform.Recycle(p); Tally.Count("space.copies", paths.Count);
            Shell.Toast($"{ToolPages.Plural(paths.Count, "copy")} {(paths.Count == 1 ? "is" : "are")} in the Recycle Bin.", () => RecycleBin.PutBack(paths));
            model.Scan();
        }
        var where = Ui.H(8, Ui.T(ToolPages.Where(model.Root), 13).Also(t => t.MaxWidth = 260), Ui.Btn("Change…", () => { var d = new Microsoft.Win32.OpenFolderDialog(); if (d.ShowDialog() == true) { model.Root = d.FolderName; Render(); } }),
            Ui.T("over", 13, color: Look.Secondary), min, Ui.T("MB", 13, color: Look.Secondary), model.Scanning ? Ui.Btn("Stop", model.Stop) : Ui.Btn("Look", Scan, primary: groups.Count == 0));
        var say = model.Scanning ? "Looking for the same file twice." : groups.Count > 0 ? $"{Fmt.Gb(model.Wasted)} is the same file twice." : searched ? "Every file is one of a kind." : null;
        return ToolPages.Page("duplicates", say, model.Scanning || groups.Count > 0 || searched ? model.Status : "Finds files with exactly the same contents. The oldest stays unless you pick another.", null, new UIElement?[]
        {
            where, new Border { Height = 12 }, groups.Count == 0 ? null : Ui.Rows(groups.Take(200).Select(g =>
            {
                var kept = Kept(g); var v = Ui.V(0, Ui.T($"{ToolPages.Plural(g.Count, "copy")}, {Fmt.Gb(g[0].Size)} each", 14, FontWeights.SemiBold));
                foreach (var f in g)
                {
                    var file = f; var stays = f.Path == kept.Path;
                    v.Children.Add(Ui.Row(Ui.H(10, Ui.Radio(stays, () => { foreach (var x in g) keep.Remove(x.Path); keep.Add(file.Path); RenderKeepingScroll(); }, $"Keep {f.Path}"), Ui.FileIcon(f.Path, size: 18), Ui.T(Platform.Tilde(f.Path), 13, color: stays ? null : Look.Secondary).Also(t => { t.MaxWidth = 620; t.ToolTip = f.Path; })),
                        Ui.H(8, Ui.T(stays ? "Stays" : "Goes", 12, color: Look.Secondary), Ui.IconBtn("send", () => Platform.Reveal(file.Path), "Show in File Explorer", 11))));
                }
                return (UIElement)v.Also(x => x.Margin = new Thickness(0, 12, 0, 12));
            })),
        }, extra.Count == 0 ? null : Ui.Foot($"{ToolPages.Plural(extra.Count, "copy")} can go", "They go to the Recycle Bin, and you can undo it.", Ui.Btn($"Move {extra.Count:N0} to Recycle Bin", Recycle, primary: true)));
    }
    bool searched;

    DupFile Kept(List<DupFile> g) => g.FirstOrDefault(f => keep.Contains(f.Path)) ?? g.OrderBy(f => f.Modified).First();
}

// MARK: - Forgotten files

public sealed class ForgottenPage : PageBase
{
    readonly ForgottenModel model = new();
    readonly HashSet<string> picked = new();
    public ForgottenPage(Shell s) : base(s)
    {
        model.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded) Render(); else Child = null; });
        Loaded += (_, _) => { if (model.Items.Count == 0 && !model.Searching) model.Run(); };
    }

    protected override UIElement Build()
    {
        var items = model.Items.ToList(); var sel = items.Where(i => picked.Contains(i.Path)).ToList();
        void Recycle()
        {
            var paths = sel.Select(i => i.Path).ToList();
            if (paths.Count > 1 && !Ui.Confirm($"Move {ToolPages.Plural(paths.Count, "file")} to the Recycle Bin?", $"They take {Fmt.Gb(sel.Sum(i => (double)i.Size))}, which comes back when the Recycle Bin is emptied, and you can undo it.", $"Move {ToolPages.Plural(paths.Count, "File")}", "Forgotten Files", sel.Take(4).Select(i => new QRow(Path.GetFileName(i.Path), Fmt.Gb(i.Size))))) return;
            foreach (var p in paths) Platform.Recycle(p);
            picked.Clear();
            Shell.Toast(paths.Count == 1 ? $"“{Path.GetFileName(paths[0])}” is in the Recycle Bin." : $"{ToolPages.Plural(paths.Count, "file")} are in the Recycle Bin.", () => RecycleBin.PutBack(paths));
            model.Run();
        }
        var span = model.Months switch { 6 => "six months", 12 => "a year", 24 => "two years", _ => "three years" };
        var say = model.Searching ? "Looking through your files." : items.Count == 0 ? "No forgotten files." : $"{ToolPages.Plural(items.Count, "big file")} you haven't opened in {span}.";
        var cols = new[] { new Col("", 34), new Col("", 26), new Col("File", 0), new Col("Last opened", 140), new Col("Size", 90, null, true) };
        return ToolPages.Page("forgotten", say, items.Count == 0 && !model.Searching ? $"Everything over {model.MinMB:N0} MB has been opened in the last {span}." : null,
            Ui.H(8, Ui.Combo(new[] { (6, "Six months"), (12, "A year"), (24, "Two years"), (36, "Three years") }, model.Months, m => { model.Months = m; model.Run(); }, 140, "Not opened in"), Ui.Combo(new[] { (10, "Over 10 MB"), (50, "Over 50 MB"), (200, "Over 200 MB"), (1000, "Over 1 GB") }, model.MinMB, m => { model.MinMB = m; model.Run(); }, 140, "Size")), new UIElement?[]
        {
            items.Count == 0 ? null : Table.Header(cols, "", true, _ => { }),
            Ui.V(0, items.Take(500).Select((i, n) =>
            {
                var it = i; void Flip() { if (!picked.Remove(it.Path)) picked.Add(it.Path); RenderKeepingScroll(); }
                var row = Table.Row(cols, new UIElement?[] { Ui.Tick(picked.Contains(i.Path), act: Flip, name: Path.GetFileName(i.Path)), Ui.FileIcon(i.Path), Ui.V(0, Ui.T(Path.GetFileName(i.Path), 13), Ui.T(Platform.Tilde(Path.GetDirectoryName(i.Path) ?? ""), 11, color: Look.Secondary)), Ui.T(SearchPage.Ago(i.Touched), 12, color: Look.Secondary), Ui.T(Fmt.Gb(i.Size), 13) }, doubleClick: () => Platform.Reveal(it.Path), alt: n % 2 == 1);
                row.MinHeight = 46;
                row.ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(it.Path)), Shell.Menu("Can I Delete This?", () => Advisor.Show(Shell, it.Path)) } };
                return (UIElement)row;
            }).ToArray()),
        }, items.Count == 0 ? null : Ui.Foot(sel.Count == 0 ? "Nothing ticked" : $"{Fmt.Gb(sel.Sum(i => (double)i.Size))} ticked", "They go to the Recycle Bin, and you can undo it.", Ui.Btn(sel.Count == 0 ? "Move to Recycle Bin" : $"Move {ToolPages.Plural(sel.Count, "File")}", Recycle, primary: true).Also(x => x.IsEnabled = sel.Count > 0)));
    }
}

// MARK: - App Uninstaller

public sealed class UninstallerPage : PageBase
{
    readonly UninstallModel model = ToolHub.Shared.Uninstaller;
    string filter = "", sortKey = "size"; bool asc; bool system;
    public UninstallerPage(Shell s) : base(s)
    {
        // every program's own picture is read before the list is drawn: dozens of them at once, on the window's own thread, froze it
        model.Changed += () => Task.Run(() => { foreach (var a in model.Apps.ToList()) Thumbs.Icon(a.Icon ?? a.Location, 32); Dispatcher.BeginInvoke(() => { if (IsLoaded) RenderKeepingScroll(); else Child = null; }); });
        Loaded += (_, _) => { if (model.Apps.Count == 0) model.Load(); };
    }

    protected override UIElement Build()
    {
        var f = Ui.Field(filter, "Find an app", 200);
        f.TextChanged += (_, _) => { filter = f.Text; list.Refresh(); };
        list = new Live(Rows, onTick: false);
        var apps = model.Apps.Where(a => !a.SystemComponent).ToList(); var size = apps.Sum(a => (double)a.Size);
        return ToolPages.Page("uninstaller", model.Loading && model.Apps.Count == 0 ? "Reading what's installed." : apps.Count == 0 ? null : $"{ToolPages.Plural(apps.Count, "app")}{(size > 0 ? $", {Fmt.Gb(size)} in all" : "")}.",
            "Each app's own uninstaller runs first. What it leaves behind (settings, caches) then goes to the Recycle Bin.", Ui.H(16, Ui.Check("Show parts of Windows", system, v => { system = v; list.Refresh(); }), f), new UIElement?[] { list });
    }

    Live list = null!;
    static readonly Col[] Cols = { new("App", 0, "name"), new("Made by", 170, "publisher"), new("Last used", 110, "used"), new("Size", 90, "size", true), new("", 130, null, true) };

    UIElement Rows()
    {
        IEnumerable<InstalledApp> l = model.Apps.Where(a => (system || !a.SystemComponent) && (filter.Length == 0 || a.Name.Contains(filter, StringComparison.OrdinalIgnoreCase) || (a.Publisher ?? "").Contains(filter, StringComparison.OrdinalIgnoreCase)));
        l = sortKey switch
        {
            "name" => l.OrderBy(a => a.Name), "publisher" => l.OrderBy(a => a.Publisher), "used" => l.OrderBy(a => a.LastUsed ?? 0), _ => l.OrderBy(a => a.Size + a.LeftoverBytes),
        };
        var list = (asc ? l : l.Reverse()).ToList();
        if (list.Count == 0) return model.Loading ? new Border() : Ui.Empty("uninstall", filter.Length > 0 ? "No app by that name." : "Nothing to show.", "");
        var v = new StackPanel();
        v.Children.Add(Table.Header(Cols, sortKey, asc, k => { Table.Toggle(ref sortKey, ref asc, k, k is "size" or "used"); this.list.Refresh(); }));
        foreach (var (a, n) in list.Select((a, n) => (a, n)))
        {
            var app = a;
            var row = Table.Row(Cols, new UIElement?[]
            {
                new DockPanel { Children = { Ui.AppIcon(a.Icon ?? a.Location, a.Name).Also(i => { i.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(i, Dock.Left); }), Ui.V(0, Ui.T(a.Name, 13, FontWeights.SemiBold), Ui.T($"{a.Version}{(a.LeftoverBytes > 0 ? $"{(string.IsNullOrEmpty(a.Version) ? "" : ", ")}leaves {Fmt.Bytes(a.LeftoverBytes)} behind" : "")}", 11, color: Look.Secondary)) } },
                Ui.T(a.Publisher ?? "", 11, color: Look.Secondary),
                Ui.T(a.LastUsed is double u ? SearchPage.Ago(u) : "", 11, color: Look.Secondary),
                Ui.T(a.Size > 0 ? Fmt.Bytes(a.Size + a.LeftoverBytes) : "", 13),
                a.Uninstall != null ? Ui.Btn("Uninstall…", () =>
                {
                    if (!Ui.Confirm($"Uninstall {app.Name}?", "Its own uninstaller opens next. What it leaves behind goes to the Recycle Bin after.", "Uninstall", "App Uninstaller", danger: true)) return;
                    try { model.Uninstall(app); } catch (Exception e) { Shell.Toast(e.Message); }
                }, small: true) : null,
            }, alt: n % 2 == 1);
            row.MinHeight = 48; v.Children.Add(row);
        }
        return v;
    }
}

// MARK: - Startup items

public sealed class StartupPage : PageBase
{
    readonly StartupModel model = new(); bool loaded;
    public StartupPage(Shell s) : base(s) { Loaded += (_, _) => Work(model.Load, () => { loaded = true; RenderKeepingScroll(); }); }

    static void Windows() { if (Flavor.IsStore) { try { Platform.Open("ms-settings:startupapps"); } catch { } } else Platform.Run("taskmgr.exe", "/0 /startup", 500); }

    protected override UIElement Build()
    {
        var on = model.Items.Count(i => i.Enabled);
        var body = new List<UIElement?>();
        foreach (var g in model.Items.GroupBy(i => i.Kind))
            body.Add(Ui.Section(g.Key, null, Ui.Rows(g.Select(i =>
            {
                var item = i;
                UIElement control = i.CanToggle ? Ui.Toggle("", i.Enabled, v => { try { model.SetEnabled(item, v); Shell.Toast($"{item.Label} {(v ? "will" : "won't")} open when you sign in."); } catch (Exception e) { Shell.Toast(e.Message); } RenderKeepingScroll(); }, i.Label)
                    : Flavor.IsStore ? Ui.Btn(i.Enabled ? "On, change…" : "Off, change…", Windows, small: true) : Ui.T("Windows looks after this one", 11, color: Look.Secondary);
                var right = Ui.H(10, i.Running ? Ui.Tag("Running", "good") : null!, Flavor.IsStore ? null! : Ui.IconBtn("trash", () =>
                {
                    if (!Ui.Confirm($"Take {item.Label} off the list?", "It stays installed. It just isn't asked to open when you sign in.", "Take It Off", "Startup Items")) return;
                    try { model.Remove(item); } catch (Exception e) { Shell.Toast(e.Message); } RenderKeepingScroll();
                }, "Take it off the list"), control);
                return (UIElement)Ui.Item(Ui.AppIcon(i.Program, i.Label), i.Label, string.Join(", ", new[] { i.Vendor, i.Scope }.Where(x => x.Length > 0)), right).Also(x => x.ToolTip = i.Program);
            }))));
        if (Flavor.IsStore) body.Add(Ui.Note("Windows switches these on and off for the Store version of Triage: Settings, Apps, Startup."));
        return ToolPages.Page("startup", !loaded ? "Reading what opens by itself." : model.Items.Count == 0 ? "Nothing opens by itself." : $"{ToolPages.Plural(on, "thing")} {(on == 1 ? "opens" : "open")} when you sign in.", "Turning one off doesn't uninstall it. Fewer means a quicker start.",
            Ui.Btn(Flavor.IsStore ? "Open Settings" : "Open Task Manager", Windows), body);
    }
}

// MARK: - Network by app

public sealed class NetworkPage : PageBase
{
    readonly NetworkModel model = new();
    public NetworkPage(Shell s) : base(s) { }

    protected override UIElement Build() => new Live(() =>
    {
        Task.Run(model.Sample);
        var s = Vitals.Snap; var top = model.Apps.FirstOrDefault();
        var cols = new[] { new Col("App", 0), new Col("Down", 110, null, true), new Col("Up", 110, null, true), new Col("Connections", 130, null, true) };
        FrameworkElement Speed(string name, double v, List<double> h) => Ui.V(4, Ui.Caps(name), Ui.T(Fmt.Rate(v), 20, FontWeights.SemiBold), Ui.Spark(h, 0, "net", 44));
        return ToolPages.Page("network", top != null && top.Down + top.Up > 50_000 ? $"{top.Name} is using the internet the most." : "The internet is quiet.", "Each app's share is worked out from its open connections.", null, new UIElement?[]
        {
            Ui.Grid(280, 28, new UIElement[] { Speed("Down", s.NetIn, Vitals.NetIn), Speed("Up", s.NetOut, Vitals.NetOut) }),
            new Border { Height = 20 }, Table.Header(cols, "", true, _ => { }),
            Ui.V(0, model.Apps.Take(40).Select((a, n) => (UIElement)Table.Row(cols, new UIElement?[]
            {
                Ui.H(12, Ui.AppIcon(Vitals.Apps.FirstOrDefault(x => x.Processes.Any(p => p.Name.Equals(a.Name, StringComparison.OrdinalIgnoreCase)))?.ExePath, a.Name, 20), Ui.T(a.Name, 13)),
                Ui.T(Fmt.Rate(a.Down), 13), Ui.T(Fmt.Rate(a.Up), 13), Ui.T(a.Connections.ToString(), 13, color: Look.Secondary),
            }, alt: n % 2 == 1)).ToArray()),
        });
    });
}

// MARK: - Dev servers & ports

public sealed class PortsPage : PageBase
{
    readonly PortsModel model = new(); bool loaded;
    bool localOnly = true;
    public PortsPage(Shell s) : base(s) { Loaded += (_, _) => Reload(); }

    void Reload() => Work(model.Refresh, () => { loaded = true; RenderKeepingScroll(); });

    protected override UIElement Build()
    {
        var ls = model.Listeners.Where(l => !localOnly || l.Port is >= 1024 and < 49152).ToList(); var open = ls.Count(l => !l.LocalOnly);
        var cols = new[] { new Col("Port", 80), new Col("App", 0), new Col("Who can reach it", 190), new Col("", 170, null, true) };
        var body = new List<UIElement?>();
        if (ls.Count > 0) body.Add(Table.Header(cols, "", true, _ => { }));
        body.Add(Ui.V(0, ls.Select((l, n) =>
        {
            var li = l;
            return (UIElement)Table.Row(cols, new UIElement?[]
            {
                Ui.T(l.Port.ToString(), 13, FontWeights.SemiBold), Ui.H(12, Ui.AppIcon(l.Command, l.App, 20), Ui.T(l.App, 13)).Also(h => h.ToolTip = $"Process {li.Pid}"),
                Ui.T(l.LocalOnly ? "Only this PC" : $"Your network ({l.Host})", 13, color: l.LocalOnly ? Look.Secondary : Look.Heat),
                Ui.H(6, Ui.Btn("Open", () => Platform.Open($"http://localhost:{li.Port}"), small: true), Ui.Btn("Stop", () => { model.Kill(li); Shell.Toast($"Stopped {li.App}, port {li.Port}."); Reload(); }, small: true)),
            }, alt: n % 2 == 1).Also(r => r.MinHeight = 42);
        }).ToArray()));
        if (model.DockerPath != null && model.Containers.Count > 0)
            body.Add(Ui.Section("Docker", null, Ui.Rows(model.Containers.Select(c =>
            {
                var ct = c;
                return (UIElement)Ui.Item(Ui.Icon("ports", 16, c.Running ? Look.Good : Look.Secondary), c.Name, string.Join(", ", new[] { c.Image, c.Status, c.Ports }.Where(x => x.Length > 0)),
                    Ui.H(6, c.Running ? Ui.Btn("Stop", () => Work(() => model.DockerRun("stop", ct), Reload), small: true) : Ui.Btn("Start", () => Work(() => model.DockerRun("start", ct), Reload), small: true), Ui.Btn("Restart", () => Work(() => model.DockerRun("restart", ct), Reload), small: true)));
            }))));
        return ToolPages.Page("ports", !loaded ? "Looking for what's listening." : ls.Count == 0 ? "Nothing is listening." : open == 0 ? $"{ToolPages.Plural(ls.Count, "app")} {(ls.Count == 1 ? "is" : "are")} listening, only on this PC." : $"{open} of {ls.Count} can be reached from your network.", null,
            Ui.H(16, Ui.Check("Servers you started", localOnly, v => { localOnly = v; Render(); }), Ui.Btn("Look Again", Reload)), body);
    }
}

// MARK: - Health History

public sealed class HistoryPage : PageBase
{
    int hours = 24;
    public HistoryPage(Shell s) : base(s) { }

    static DateTime When(double t) => DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime;

    protected override UIElement Build()
    {
        var pick = Ui.Segments(new List<(int, string)> { (6, "6 hours"), (24, "Day"), (72, "3 days"), (168, "Week"), (336, "2 weeks") }, hours, h => { hours = h; Render(); });
        var cut = (Demo.On ? new DateTimeOffset(Demo.Now).ToUnixTimeSeconds() : Time.Now) - hours * 3600;
        var pts = (Demo.On ? Demo.History() : HealthLog.Shared.Samples).Where(x => x.T >= cut).ToList();
        if (pts.Count < 3) return ToolPages.Page("history", "There isn't enough history yet.", "Triage writes down the heart rate once a minute while it's open. Leave it running and look again later.", pick, new[] { Skin.Current.Slot("history", this) });
        string L(double t) => When(t).ToString(hours <= 24 ? "h tt" : "ddd h tt");
        var labels = Enumerable.Range(0, 5).Select(i => L(pts[0].T + (pts[^1].T - pts[0].T) * i / 4)).ToArray();
        var avg = pts.Average(p => p.Bpm); var calm = (double)pts.Count(p => BpmWord.Level(p.Bpm) == 0) / pts.Count; var avgHealth = pts.Average(p => p.Health);
        var spikes = new List<(double t, double bpm, string? top)>();
        for (var i = 1; i < pts.Count - 1; i++)
            if (pts[i].Bpm >= 100 && pts[i].Bpm >= pts[i - 1].Bpm && pts[i].Bpm >= pts[i + 1].Bpm && (spikes.Count == 0 || pts[i].T - spikes[^1].t > 1800)) spikes.Add((pts[i].T, pts[i].Bpm, pts[i].Top));
        var span = hours switch { 6 => "six hours", 24 => "day", 72 => "three days", 168 => "week", _ => "two weeks" };
        var hungry = HomePage.Hungriest(5); var body = new List<UIElement?>
        {
            Ui.Section("Heart", $"Average {avg:0} bpm. Calm {calm * 100:0}% of the time. Health {avgHealth:0} of 100.", Ui.Area(pts.Select(p => (p.T, p.Bpm)).ToList(), "heart", 50, Math.Max(120, pts.Max(p => p.Bpm) + 6), 160, labels)),
            Ui.Grid(300, 28, new UIElement[]
            {
                Ui.Section("Processor", null, Ui.Area(pts.Select(p => (p.T, p.Cpu)).ToList(), "cpu", 0, 100, 90)),
                Ui.Section("Memory", null, Ui.Area(pts.Select(p => (p.T, p.Mem)).ToList(), "mem", 0, 100, 90)),
            }),
            Skin.Current.Slot("history", this),
        };
        if (spikes.Count > 0) body.Add(Ui.Section("When it worked hardest", null, Ui.Rows(spikes.OrderByDescending(x => x.bpm).Take(10).Select(sp => (UIElement)Ui.Item(Ui.AppIcon(Vitals.Apps.FirstOrDefault(a => a.Name == sp.top)?.ExePath, sp.top ?? "?"), sp.top ?? "Not sure what", $"{When(sp.t):dddd, MMMM d, h:mm tt}", Ui.T($"{sp.bpm:0} bpm", 13, FontWeights.SemiBold))))));
        if (hungry.Count > 0) body.Add(Ui.Section("Hungriest apps this week", "The share of the time each one was working the hardest.", Ui.Rows(hungry.Select(h => (UIElement)Ui.Item(Ui.AppIcon(Vitals.Apps.FirstOrDefault(a => a.Name == h.name)?.ExePath, h.name), h.name, null, Ui.H(12, Ui.Bar(h.share / 100.0).Also(b => b.Width = 180), Ui.T($"{h.share}%", 13).Also(t => t.MinWidth = 40)))))));
        body.Add(Ui.Section("Alerts", $"Hear about it here, and on your {Phone.Word}, when a reading passes its mark.", Ui.Btn("Choose Alerts", () => Shell.Go("tool:alerts")).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left)));
        return ToolPages.Page("history", calm >= 0.9 ? $"A calm {span}." : calm >= 0.6 ? $"Mostly calm this {span}.".Replace("this three", "these three").Replace("this two", "these two").Replace("this six", "these six") : $"A hard-working {span}.", null, pick, body);
    }
}

// MARK: - Wi-Fi

public sealed class WifiPage : PageBase
{
    bool scanning;
    public WifiPage(Shell s) : base(s) { Loaded += (_, _) => Scan(); }

    void Scan() { scanning = true; RenderKeepingScroll(); Work(() => WiFi.Shared.Refresh(true), () => { scanning = false; RenderKeepingScroll(); }); }

    /// Four bars of rising height, the first `on` of them filled.
    static FrameworkElement Strength(int on)
    {
        var h = new StackPanel { Orientation = Orientation.Horizontal, Width = 24, VerticalAlignment = VerticalAlignment.Center };
        for (var i = 0; i < 4; i++) h.Children.Add(new Border { Width = 4, Height = 5 + i * 4, Margin = new Thickness(0, 0, 2, 0), VerticalAlignment = VerticalAlignment.Bottom, Background = i < on ? Look.Text : Look.Stroke });
        return h;
    }
    static string Say(int percent) => percent > 75 ? "strong" : percent > 50 ? "good" : percent > 30 ? "weak" : "very weak";

    protected override UIElement Build()
    {
        var w = WiFi.Shared; var body = new List<UIElement?>();
        var actions = Ui.H(12, w.HasAdapter ? Ui.Toggle("Wi-Fi", w.PowerOn, on => Work(() => { w.SetPower(on); w.Refresh(true); }, Render)) : null!, Ui.Btn(scanning ? "Looking" : "Look Again", Scan).Also(b => b.IsEnabled = !scanning), Ui.Btn("Network Settings", () => Platform.Open("ms-settings:network-status")));
        if (w.Message != null) body.Add(Ui.Trouble(w.Message, "", w.LocationAllowed ? null : Ui.Btn("Open Location Settings", () => Platform.Open("ms-settings:privacy-location"))));
        if (!w.HasAdapter)
        {
            if (w.Wired is { } c) body.Add(Ui.Rows(Ui.Item(Ui.Icon("wifi", 16, Look.Accent), c.Name, string.Join(", ", new[] { c.Mbps >= 1000 ? $"{c.Mbps / 1000.0:0.#} gigabits a second" : $"{c.Mbps} megabits a second", c.Ip }.Where(x => !string.IsNullOrEmpty(x))))));
            return ToolPages.Page("wifi", w.Wired != null ? "Connected by cable." : scanning ? "Looking for a connection." : "This PC has no Wi-Fi.", w.Wired != null ? "A cable is as steady as it gets." : null, actions, body);
        }
        if (w.Ssid != null)
            body.Add(Ui.Line(new Reading("wifi", "Signal", w.Rssi / 100.0, 0.35, w.Rssi < 35, false, $"{w.Rssi}%", Say(w.Rssi), string.Join(", ", new[] { w.TxRate > 0 ? $"{w.TxRate:0} megabits a second" : "", w.Ip ?? "" }.Where(x => x.Length > 0)), "Below the small mark, things load slowly.", null)));
        if (w.Networks.Count == 0 && w.Scanned && !scanning && w.LocationAllowed && w.PowerOn) body.Add(Ui.Empty("wifi", "No networks found.", "Look again in a moment. Windows makes a new list every few seconds."));
        if (w.Networks.Count > 0) body.Add(Ui.Section("Nearby", null, Ui.Rows(w.Networks.OrderByDescending(n => n.Ssid == w.Ssid).ThenByDescending(n => n.Rssi).Select(n =>
        {
            var net = n; var mine = n.Ssid == w.Ssid;
            return (UIElement)Ui.Item(Strength(n.Bars), n.Ssid, $"{(n.Secure ? "Has a password" : "Open to anyone")}, channel {n.Channel}{(n.Known ? ", saved" : "")}", mine ? Ui.Tag("Connected", "good") : Ui.Btn("Join", () =>
            {
                string? pw = null;
                if (net.Secure && !net.Known) { pw = Ask.Text($"Join {net.Ssid}", "Password", yes: "Join", secret: true); if (pw == null) return; }
                Work(() => { w.Join(net, pw); w.Refresh(false); }, Render);
            }, small: true));
        }))));
        return ToolPages.Page("wifi", !w.PowerOn ? "Wi-Fi is off." : w.Ssid != null ? $"{w.Ssid} is {Say(w.Rssi)} here." : scanning ? "Looking for networks." : "Not connected.", !w.PowerOn ? "Turn it on to see the networks nearby." : null, actions, body);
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
        var loud = m.Apps.Where(a => a.Playing).ToList();
        var output = Ui.Combo(m.Devices.Select((d, i) => (i, d.Name)), m.OutputIndex, i => { if (i == m.OutputIndex) return; m.SetOutput(i); Render(); }, 280, "Play sound through");
        return ToolPages.Page("sound", m.Muted ? "The sound is off." : loud.Count == 1 ? $"{loud[0].Name} is playing." : loud.Count > 1 ? $"{loud.Count} apps are playing." : "It's quiet.", null, null, new UIElement?[]
        {
            m.Problem != null ? Ui.Trouble(m.Problem) : null,
            Ui.Rows(Ui.Setting("Volume", null, Ui.Slide(0, 1, m.Master, v => $"{v * 100:0}%", v => m.SetMaster((float)v), 260, "Volume")), Ui.Setting("Mute", null, Ui.Toggle("", m.Muted, v => { m.SetMute(v); Render(); }, "Mute")), Ui.Setting("Play sound through", null, output)),
            Ui.Section("Apps", null, m.Apps.Count == 0 ? Ui.Empty("sound", "No app is using sound.", "Start something playing and it shows up here.") : Ui.Rows(m.Apps.Select(a =>
            {
                var app = a;
                return (UIElement)Ui.Item(Ui.AppIcon(Vitals.Apps.FirstOrDefault(x => x.Name == a.Name)?.ExePath, a.Name), a.Name, a.Playing ? "Playing" : "Quiet", Ui.Slide(0, 1, a.Level, v => $"{v * 100:0}%", v => m.SetLevel(app.Id, (float)v), 260, a.Name));
            }))),
        }, m.Apps.Count == 0 ? null : Ui.Foot("Too loud, too soft?", "Put every app back to where it started.", Ui.Btn("Reset All to 100%", () => { m.ResetAll(); Render(); })));
    }
}
