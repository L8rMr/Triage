using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Triage.Remote;

namespace Triage.App;

/// A paired phone in Files: browse, ask in plain words, copy both ways, clean up duplicates. Every question goes to the
/// phone, which answers (or says no) itself. The Mac: PhonePane in Sources/Triage/PhoneFilesView.swift.
public sealed class PhonePane : Border
{
    sealed record F(string Path, string Name, bool Dir, long Size, DateTime Modified, bool CanTrash);
    sealed record Place(string Name, string Path, string Symbol);

    readonly Shell shell;
    public readonly string Id;
    PhoneFiles.Phone? phone;
    List<Place> places = new();
    List<F> items = new(); readonly HashSet<string> picked = new();
    readonly List<string> back = new();
    string dir = ""; string? asked, error, busy, anchor; bool loading, dupes;
    string sort = "name"; bool asc = true;
    double progress; CancellationTokenSource? copying;
    // duplicates
    List<List<F>> groups = new(); readonly HashSet<string> extra = new(); bool scanning, scanned; string scanStatus = "";

    public PhonePane(Shell shell, string id)
    {
        this.shell = shell; Id = id;
        AllowDrop = true; Focusable = true; Background = Brushes.Transparent;
        Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f) { e.Handled = true; Send(f); } };
        KeyDown += (_, e) =>
        {
            if (e.OriginalSource is TextBox) return;
            if (e.Key == Key.Back) Up(); else if (e.Key == Key.Delete && picked.Count > 0) Trash(); else if (e.Key == Key.Enter && picked.Count == 1) Open(items.First(i => picked.Contains(i.Path)));
            else if (e.Key == Key.A && Keyboard.Modifiers == ModifierKeys.Control) { foreach (var i in items) picked.Add(i.Path); Draw(); } else return;
            e.Handled = true;
        };
        Loaded += (_, _) => { PhoneFiles.Shared.Changed += Moved; Look.Changed += Draw; Moved(); };
        Unloaded += (_, _) => { PhoneFiles.Shared.Changed -= Moved; Look.Changed -= Draw; };
        Draw();
    }

    /// The phone came, went, or moved its switch.
    void Moved() => Dispatcher.BeginInvoke(() =>
    {
        var was = phone; phone = PhoneFiles.Shared.Phones.FirstOrDefault(p => p.Id == Id);
        if (phone != null && phone.Sharing != "off" && (was == null || was.Sharing == "off")) { if (dir == "") dir = phone.Home; _ = Start(); }
        Draw();
    });

    async Task Start()
    {
        try { places = (await Call("favorites"))["places"] is JsonArray a ? a.OfType<JsonObject>().Select(p => new Place(p.Str("name") ?? "", p.Str("path") ?? "", p.Str("symbol") ?? "folder")).ToList() : new(); } catch (Exception e) { error = e.Message; }
        await Load();
    }

    Task<JsonObject> Call(string op, params (string, object?)[] a) => PhoneFiles.Shared.Ask(Id, op, a.ToDictionary(x => x.Item1, x => x.Item2));

    static F Entry(JsonObject o) => new(o.Str("path") ?? "", o.Str("name") ?? System.IO.Path.GetFileName(o.Str("path") ?? ""), o.Bool("dir") ?? false, o.Long("size") ?? 0,
        DateTimeOffset.FromUnixTimeMilliseconds((long)((o.Dbl("modified") ?? 0) * 1000)).LocalDateTime, o.Bool("trashable") ?? false);

    async Task Load()
    {
        loading = true; error = null; picked.Clear(); Draw();
        var (d, q) = (dir, asked);
        try
        {
            var r = q == null ? await Call("list", ("path", d)) : await Call("search", ("q", q), ("limit", 300));
            if (d != dir || q != asked) return;
            items = ((r["entries"] ?? r["hits"]) as JsonArray)?.OfType<JsonObject>().Select(Entry).ToList() ?? new();
        }
        catch (Exception e) { if (d == dir && q == asked) { error = e.Message; items = new(); } }
        loading = false; Draw();
    }

    void Go(string to) { if (asked == null && !dupes) back.Add(dir); dupes = false; asked = null; dir = to; _ = Load(); }
    void Back() { if (dupes || asked != null) { dupes = false; asked = null; } else if (back.Count > 0) { dir = back[^1]; back.RemoveAt(back.Count - 1); } _ = Load(); }
    void Up() { if (phone != null && !dupes && asked == null && dir != phone.Home && dir.Contains('/')) Go(dir.LastIndexOf('/') is > 0 and var i ? dir[..i] : "/"); else Back(); }
    void Search(string q) { if (q.Trim().Length == 0) return; asked = q.Trim(); dupes = false; _ = Load(); }

    List<F> Sorted()
    {
        if (asked != null && sort == "name") return items;       // an answer comes in its own order
        var cmp = new NaturalComparer();
        IEnumerable<F> o = sort switch { "date" => items.OrderBy(i => i.Modified), "size" => items.OrderBy(i => i.Size), "kind" => items.OrderBy(i => Kind(i)), _ => items.OrderBy(i => i.Name, cmp) };
        if (!asc) o = o.Reverse();
        return sort == "name" ? o.OrderByDescending(i => i.Dir).ToList() : o.ToList();
    }
    static string Kind(F f) => f.Dir ? "Folder" : Kinds.Say(Pane.KindOf(f.Name));
    

    // MARK: Doing

    List<F> Picked => items.Where(i => picked.Contains(i.Path)).ToList();
    string N(int n) => ToolPages.Plural(n, "file");

    async void Try(Func<Task> what)
    {
        try { await what(); } catch (OperationCanceledException) { shell.Toast("Stopped."); } catch (Exception e) { shell.Toast(e.Message); }
        busy = null; copying = null; Draw();
    }

    void Copy(string to)
    {
        if (busy != null || !Pro.Allow("Remote files")) return;
        var want = Picked.Where(i => !i.Dir).ToList();
        if (want.Count == 0) { shell.Toast("Pick files to copy. Folders can't be copied whole yet."); return; }
        copying = new();
        Try(async () =>
        {
            var last = ""; var n = 0;
            foreach (var f in want) { Busy($"Copying {f.Name} ({++n} of {want.Count})", 0); last = await PhoneFiles.Shared.Pull(Id, f.Path, f.Name, to, p => Busy(null, p), copying!.Token); }
            shell.Toast($"{N(want.Count)} {(want.Count == 1 ? "was" : "were")} copied to {Folders.Name(to)}.", null);
            if (want.Count == 1) Platform.Reveal(last);
        });
    }

    void Send(string[] files)
    {
        if (busy != null || !Pro.Allow("Remote files")) return;
        if (phone?.CanChange != true) { shell.Toast($"{phone?.Name ?? "The phone"} only lets computers look. Change it in Triage on the phone: Files, This phone."); return; }
        var want = files.Where(File.Exists).ToList(); var to = asked == null && !dupes ? dir : phone.Home + "/Download";
        if (want.Count == 0) { shell.Toast("Folders can't be sent whole yet. Drop the files inside."); return; }
        copying = new();
        Try(async () =>
        {
            var n = 0;
            foreach (var f in want) { Busy($"Sending {System.IO.Path.GetFileName(f)} ({++n} of {want.Count})", 0); await PhoneFiles.Shared.Send(Id, f, to, p => Busy(null, p), copying!.Token); }
            shell.Toast($"{N(want.Count)} went to {phone.Name}."); await Load();
        });
    }

    DateTime drawn;
    void Busy(string? what, double p) => Dispatcher.BeginInvoke(() =>
    {
        if (what != null) busy = what; progress = p;
        if (what != null || (DateTime.Now - drawn).TotalMilliseconds > 200) { drawn = DateTime.Now; Draw(); }
    });

    void Open(F f)
    {
        if (f.Dir) { Go(f.Path); return; }
        if (busy != null || !Pro.Allow("Remote files")) return;
        copying = new();
        Try(async () =>
        {
            Busy($"Opening {f.Name}", 0);
            var tmp = Path.Combine(Path.GetTempPath(), "Triage phone", Guid.NewGuid().ToString("N")[..8]);
            var at = await PhoneFiles.Shared.Pull(Id, f.Path, f.Name, tmp, p => Busy(null, p), copying!.Token);
            // something that runs is shown, never started, just because it was double-clicked on a phone
            if (Pane.KindOf(at) is "Program" or "Code" or "Shortcut" or "Web shortcut" or "System file") Platform.Reveal(at); else Platform.Open(at);
        });
    }

    bool MayChange()
    {
        if (!Pro.Allow("Remote files")) return false;
        if (phone?.CanChange == true) return true;
        shell.Toast($"{phone?.Name ?? "The phone"} only lets computers look. Change it in Triage on the phone: Files, This phone."); return false;
    }

    void Trash()
    {
        var want = Picked.Where(i => i.CanTrash).Select(i => i.Path).ToList();
        if (want.Count == 0 || !MayChange()) return;
        Try(async () => { var n = ((await Call("trash", ("paths", want)))["trashed"] as JsonArray)?.Count ?? 0; shell.Toast($"{N(n)} {(n == 1 ? "is" : "are")} in the phone's Trash, for 30 days."); await Load(); });
    }

    void Rename(F f)
    {
        if (!MayChange()) return;
        var name = Ask.Text("Rename", "New name", f.Name);
        if (string.IsNullOrWhiteSpace(name) || name == f.Name) return;
        Try(async () => { await Call("rename", ("path", f.Path), ("name", name)); await Load(); });
    }

    void NewFolder()
    {
        if (!MayChange()) return;
        var name = Ask.Text("New folder", "Name", "New folder", yes: "Make It");
        if (!string.IsNullOrWhiteSpace(name)) Try(async () => { await Call("mkdir", ("dir", dir), ("name", name)); await Load(); });
    }

    public void Duplicates()
    {
        if (!Pro.Allow("Duplicate Finder")) return;
        dupes = true; asked = null; scanning = true; scanned = false; groups = new(); extra.Clear(); Draw();
        Try(async () =>
        {
            var d = await Call("toolScan", ("kind", "dupes"), ("action", "start"), ("minMB", 0.1));
            while (dupes)
            {
                scanning = d.Bool("running") ?? false; scanStatus = d.Str("status") ?? "";
                if (!scanning)
                {
                    groups = (d["groups"] as JsonArray)?.OfType<JsonArray>().Select(g => g.OfType<JsonObject>().Select(Entry).ToList()).ToList() ?? new();
                    foreach (var g in groups) foreach (var f in g.OrderBy(x => x.Modified).Skip(1)) extra.Add(f.Path);      // the oldest stays
                    break;
                }
                Draw(); await Task.Delay(800); d = await Call("toolScan", ("kind", "dupes"), ("action", "state"));
            }
            scanning = false; scanned = true;
        });
    }

    void TrashCopies()
    {
        if (extra.Count == 0 || !MayChange()) return;
        // one of every file always stays, whatever was ticked
        if (groups.Any(g => g.All(f => extra.Contains(f.Path)))) { shell.Toast("Leave at least one copy of every file unticked."); return; }
        var want = extra.ToList();
        Try(async () =>
        {
            var gone = ((await Call("trash", ("paths", want)))["trashed"] as JsonArray)?.Select(x => x?.ToString() ?? "").ToHashSet() ?? new();
            groups = groups.Select(g => g.Where(f => !gone.Contains(f.Path)).ToList()).Where(g => g.Count > 1).ToList(); extra.ExceptWith(gone);
            shell.Toast($"{ToolPages.Plural(gone.Count, "copy")} {(gone.Count == 1 ? "is" : "are")} in the phone's Trash, for 30 days.");
        });
    }

    // MARK: Showing

    /// For the pictures: two phones with nobody's files on them.
    public static (List<PhoneFiles.Phone>, Func<string, string, JsonObject>) Sample()
    {
        const string home = "/storage/emulated/0";
        var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        JsonObject F(string name, double mb, int days, bool dir = false, string? at = null) => new() { ["name"] = name, ["path"] = $"{at ?? home}/{name}", ["dir"] = dir, ["size"] = (long)(mb * 1e6), ["modified"] = now - days * 86400.0, ["trashable"] = !dir };
        return (new() { new("A", "Pixel 11", true, "full", home), new("B", "Kitchen iPad", false, "off", "/") }, (_, op) => op switch
        {
            "favorites" => new() { ["places"] = new JsonArray(new[] { ("This phone", home), ("Downloads", home + "/Download"), ("Camera", home + "/DCIM"), ("Movies", home + "/Movies"), ("Documents", home + "/Documents") }.Select(p => (JsonNode)new JsonObject { ["name"] = p.Item1, ["path"] = p.Item2, ["symbol"] = "folder" }).ToArray()) },
            "list" => new() { ["entries"] = new JsonArray(F("DCIM", 0, 1, true), F("Download", 0, 2, true), F("Movies", 0, 40, true), F("Beach day.mp4", 412, 12), F("Boarding pass.pdf", 0.3, 3), F("Kitchen measurements.jpg", 4.1, 20), F("Voice memo.m4a", 7.7, 6)) },
            "toolScan" => new() { ["running"] = false, ["groups"] = new JsonArray(new JsonArray(F("Beach day.mp4", 412, 12, at: home + "/DCIM/Camera"), F("Beach day (1).mp4", 412, 11, at: home + "/Download")), new JsonArray(F("menu.pdf", 2.2, 80, at: home + "/Download"), F("menu (1).pdf", 2.2, 79, at: home + "/Download"), F("menu (2).pdf", 2.2, 30, at: home + "/Download"))) },
            _ => new(),
        });
    }

    static readonly Col[] Cols = { new("", 34), new("Name", 0, "name"), new("Changed", 120, "date"), new("Size", 88, "size", true), new("Kind", 110, "kind") };

    static UIElement Middle(string symbol, string title, string text, UIElement? more = null) => Ui.Empty(symbol, title, text, more).Also(e => e.VerticalAlignment = VerticalAlignment.Top);

    void Draw()
    {
        var pad = Skin.Current.T.Pad * Look.Density;
        UIElement Alone(UIElement e) => new Border { Child = e, Padding = new Thickness(pad, 14, pad, 0) };
        if (phone == null) { Child = Alone(Middle("phone", "This phone isn't connected.", "Open Triage on the phone and it shows up here. Its files can only be seen while Triage is open on it.")); return; }
        if (phone.Sharing == "off") { Child = Alone(Middle("lock", $"{phone.Name} isn't sharing its files.", "That's switched on from the phone: open Triage there, then Files, This phone, From your computers.")); return; }
        var ask = Ui.Field(asked ?? "", "Ask: largest videos", 180); Aid.SetSign(ask, "search");
        ask.KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; Search(ask.Text); } };
        var tools = Ui.H(6, Ui.IconBtn("back", Back, "Back").Also(b => b.IsEnabled = dupes || asked != null || back.Count > 0), Ui.IconBtn("up", Up, "Up to the folder around this (Backspace)"), ask, Ui.IconBtn("add", NewFolder, "New folder"), Ui.Btn("Find Duplicates", Duplicates));
        var title = dupes ? "Duplicates" : asked != null ? $"“{asked}”" : dir == phone.Home ? phone.Name : dir[(dir.LastIndexOf('/') + 1)..];
        var dock = new DockPanel { Margin = new Thickness(pad, 14, 18, 0) };
        var head = Skin.Current.PaneHead(title, Ui.T(phone.CanChange ? $"{phone.Name}. Drop files here to send them." : $"{phone.Name}. You can look, and copy.", 11, color: Look.Secondary), new Border(), tools, false, true); DockPanel.SetDock(head, Dock.Top); dock.Children.Add(head);
        var chips = new WrapPanel { Margin = new Thickness(0, 0, 0, 8) };
        foreach (var p in places) { var at = p.Path; chips.Children.Add(new Press(Part.Chip, Ui.Lbl(p.Name), () => Go(at), p.Name) { On = at == dir && asked == null && !dupes, Height = Skin.Current.HeightOf(Part.Chip), Margin = new Thickness(0, 0, 8, 6) }); }
        DockPanel.SetDock(chips, Dock.Top); dock.Children.Add(chips);
        dock.Children.Add(dupes ? Copies() : Listing());
        var foot = new Border { Child = Footer(), BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(pad, 0, 26, 0) }; var all = new DockPanel(); DockPanel.SetDock(foot, Dock.Bottom); all.Children.Add(foot); all.Children.Add(dock);
        Child = all;
    }

    UIElement Footer()
    {
        TextBlock Say(string t) => Ui.T(t, 11, color: Look.Secondary).Also(x => x.VerticalAlignment = VerticalAlignment.Center);
        if (busy != null) return Ui.Row(Ui.H(14, Ui.Bar(progress, live: true).Also(b => b.Width = 160), Say(busy + ".")), Ui.Btn("Stop", () => copying?.Cancel())).Also(r => r.MinHeight = 48);
        if (dupes) return Ui.Row(Say(scanning ? scanStatus : $"{Fmt.Gb(groups.SelectMany(g => g).Where(f => extra.Contains(f.Path)).Sum(f => (double)f.Size))} to get back. Only files that are exactly the same are shown."), Ui.Btn($"Move {ToolPages.Plural(extra.Count, "Copy").Replace("Copys", "Copies")} to the Phone's Trash", TrashCopies, primary: true).Also(x => x.IsEnabled = extra.Count > 0)).Also(r => r.MinHeight = 48);
        var sel = Picked; var acts = Ui.H(8);
        if (sel.Any(i => i.CanTrash) && phone!.CanChange) acts.Children.Add(Ui.Btn("Move to Trash", Trash));
        if (sel.Any(i => !i.Dir))
        {
            acts.Children.Add(Ui.Btn("Copy to…", () => { var d = new Microsoft.Win32.OpenFolderDialog { Title = "Copy to" }; if (d.ShowDialog() == true) Copy(d.FolderName); }));
            acts.Children.Add(Ui.Btn("Copy to Downloads", () => Copy(Places.Downloads), primary: true));
        }
        if (sel.Count == 0 && phone!.CanChange) acts.Children.Add(Ui.Btn("Send Files…", () => { var d = new Microsoft.Win32.OpenFileDialog { Multiselect = true, Title = $"Send to {phone.Name}" }; if (d.ShowDialog() == true) Send(d.FileNames); }));
        return Ui.Row(Say(loading ? "Opening" : sel.Count > 0 ? $"{sel.Count} of {items.Count:N0} picked, {Fmt.Bytes(sel.Sum(i => i.Size))}." : $"{ToolPages.Plural(items.Count, "thing")}."), acts).Also(r => r.MinHeight = 48);
    }

    UIElement Listing()
    {
        if (error != null) return Ui.Trouble("It couldn't be opened.", error, Ui.Btn("Try Again", () => _ = Load())).Also(t => t.VerticalAlignment = VerticalAlignment.Top);
        if (items.Count == 0) return loading ? new Border() : Middle("folder", asked != null ? "Nothing matched." : "This folder is empty.", asked != null ? "Ask another way." : "");
        var shown = Sorted(); var list = new StackPanel { Margin = new Thickness(0, 4, 8, 12) }; var n = 0;
        foreach (var it in shown.Take(2000))
        {
            var f = it;
            var row = Table.Row(Cols, new UIElement?[]
            {
                Ui.FileIcon(f.Name, f.Dir), Ui.T(f.Name, 13), Ui.T(FilesPage.Short(f.Modified), 13, color: Look.Secondary), Ui.T(f.Dir ? "" : Fmt.Bytes(f.Size), 13), Ui.T(Kind(f), 13, color: Look.Secondary),
            }, picked.Contains(f.Path), () => Pick(f, shown), () => Open(f), n++ % 2 == 1);
            var m = new ContextMenu();
            m.Opened += (_, _) => { if (picked.Add(f.Path) && picked.Count > 1 && anchor != f.Path) { picked.Clear(); picked.Add(f.Path); } anchor = f.Path; };
            m.Items.Add(Shell.Menu("Open", () => Open(f)));
            if (!f.Dir) m.Items.Add(Shell.Menu("Copy to Downloads", () => Copy(Places.Downloads)));
            if (asked != null) m.Items.Add(Shell.Menu("Show in Folder", () => Go(f.Path.LastIndexOf('/') is > 0 and var i ? f.Path[..i] : "/")));
            if (f.CanTrash && phone!.CanChange) { m.Items.Add(Shell.Menu("Rename", () => Rename(f))); m.Items.Add(new Separator()); m.Items.Add(Shell.Menu("Move to the Phone's Trash", Trash)); }
            row.ContextMenu = m; list.Children.Add(row);
        }
        if (shown.Count > 2000) list.Children.Add(Ui.Note($"{shown.Count - 2000:N0} more aren't shown. Ask for what you're after to narrow it down."));
        var d = new DockPanel();
        var header = Table.Header(Cols, sort, asc, k => { if (sort == k) asc = !asc; else { sort = k; asc = k is "name" or "kind"; } Draw(); });
        DockPanel.SetDock(header, Dock.Top); d.Children.Add(header);
        var sv = Ui.Scroller(list);
        var key = dir + asked; sv.ScrollChanged += (_, _) => scrolled = (key, sv.VerticalOffset); if (scrolled.key == key) sv.Loaded += (_, _) => sv.ScrollToVerticalOffset(scrolled.at);
        d.Children.Add(sv);
        return d;
    }
    (string key, double at) scrolled;

    void Pick(F f, List<F> shown)
    {
        var ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0; var shift = (Keyboard.Modifiers & ModifierKeys.Shift) != 0;
        if (shift && anchor != null && shown.FindIndex(x => x.Path == anchor) is >= 0 and var a) { var b = shown.IndexOf(f); picked.Clear(); for (var i = Math.Min(a, b); i <= Math.Max(a, b); i++) picked.Add(shown[i].Path); }
        else { if (ctrl) { if (!picked.Remove(f.Path)) picked.Add(f.Path); } else { picked.Clear(); picked.Add(f.Path); } anchor = f.Path; }
        Draw(); Focus();
    }

    UIElement Copies()
    {
        if (scanning) return Middle("dupes", "Looking for the same file twice.", scanStatus, Ui.Btn("Stop", () => { _ = Call("toolScan", ("kind", "dupes"), ("action", "stop")); }));
        if (groups.Count == 0) return Middle("dupes", scanned ? "No duplicates." : "", scanned ? "Every file over 100 KB on the phone is one of a kind." : "");
        var sv = Ui.Scroller(Ui.Rows(groups.Take(300).Select(g =>
        {
            var v = Ui.V(4, Ui.T($"{g[0].Name}, {ToolPages.Plural(g.Count, "copy")}, {Fmt.Bytes(g[0].Size)} each", 14, FontWeights.SemiBold));
            foreach (var f in g) v.Children.Add(Ui.H(10, Ui.Tick(extra.Contains(f.Path), act: () => { if (!extra.Remove(f.Path)) extra.Add(f.Path); Draw(); }, name: f.Path), Ui.T($"{f.Path.Replace(phone!.Home + "/", "")}, {FilesPage.Short(f.Modified)}", 13, color: Look.Secondary)).Also(h => h.MinHeight = 28));
            return (UIElement?)v.Also(x => x.Margin = new Thickness(0, 12, 0, 12));
        })));
        sv.ScrollChanged += (_, _) => scrolled = ("dupes", sv.VerticalOffset); if (scrolled.key == "dupes") sv.Loaded += (_, _) => sv.ScrollToVerticalOffset(scrolled.at);
        return sv;
    }
}
