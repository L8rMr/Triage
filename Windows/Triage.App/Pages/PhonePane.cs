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
    static string Kind(F f) => f.Dir ? "Folder" : Pane.KindOf(f.Name);
    static string Symbol(F f) => f.Dir ? "folder.fill" : Pane.KindOf(f.Name) switch { "Image" => "photo", "Video" => "film", "Audio" => "music.note", "Archive" => "shippingbox", _ => "doc" };

    // MARK: Doing

    List<F> Picked => items.Where(i => picked.Contains(i.Path)).ToList();
    string N(int n) => $"{n} item{(n == 1 ? "" : "s")}";

    async void Try(Func<Task> what)
    {
        try { await what(); } catch (OperationCanceledException) { shell.Toast("Stopped"); } catch (Exception e) { shell.Toast(e.Message); }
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
            shell.Toast($"Copied {N(want.Count)} to {Folders.Name(to)}", null);
            if (want.Count == 1) Platform.Reveal(last);
        });
    }

    void Send(string[] files)
    {
        if (busy != null || !Pro.Allow("Remote files")) return;
        if (phone?.CanChange != true) { shell.Toast($"{phone?.Name ?? "The phone"} only lets computers look. Change it in Triage on the phone: Files › This phone."); return; }
        var want = files.Where(File.Exists).ToList(); var to = asked == null && !dupes ? dir : phone.Home + "/Download";
        if (want.Count == 0) { shell.Toast("Folders can't be sent whole yet. Drop the files inside."); return; }
        copying = new();
        Try(async () =>
        {
            var n = 0;
            foreach (var f in want) { Busy($"Sending {System.IO.Path.GetFileName(f)} ({++n} of {want.Count})", 0); await PhoneFiles.Shared.Send(Id, f, to, p => Busy(null, p), copying!.Token); }
            shell.Toast($"Sent {N(want.Count)} to {phone.Name}"); await Load();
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
        shell.Toast($"{phone?.Name ?? "The phone"} only lets computers look. Change it in Triage on the phone: Files › This phone."); return false;
    }

    void Trash()
    {
        var want = Picked.Where(i => i.CanTrash).Select(i => i.Path).ToList();
        if (want.Count == 0 || !MayChange()) return;
        Try(async () => { var n = ((await Call("trash", ("paths", want)))["trashed"] as JsonArray)?.Count ?? 0; shell.Toast($"Moved {N(n)} to the phone's Trash. They stay there for 30 days."); await Load(); });
    }

    void Rename(F f)
    {
        if (!MayChange()) return;
        var name = Ask.Text("Rename", "New name:", f.Name);
        if (string.IsNullOrWhiteSpace(name) || name == f.Name) return;
        Try(async () => { await Call("rename", ("path", f.Path), ("name", name)); await Load(); });
    }

    void NewFolder()
    {
        if (!MayChange()) return;
        var name = Ask.Text("New folder", "Name:", "New folder");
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
            shell.Toast($"Moved {gone.Count} cop{(gone.Count == 1 ? "y" : "ies")} to the phone's Trash. They stay there for 30 days.");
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

    static readonly Col[] Cols = { new("Name", 0, "name"), new("Date Modified", 138, "date"), new("Size", 78, "size", true), new("Kind", 104, "kind") };

    UIElement Middle(string symbol, string title, string text, UIElement? more = null)
    {
        var v = Ui.V(10, Ui.Icon(symbol, 30, Look.Secondary), Ui.T(title, 16, FontWeights.SemiBold).Also(t => t.TextAlignment = TextAlignment.Center), Ui.T(text, 13, color: Look.Secondary, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.MaxWidth = 420; }));
        if (more != null) v.Children.Add(more);
        return v.Also(s => { s.VerticalAlignment = VerticalAlignment.Center; s.HorizontalAlignment = HorizontalAlignment.Center; s.Margin = new Thickness(30); });
    }

    void Draw()
    {
        if (phone == null) { Child = Middle("iphone", "This phone isn't connected", "Open Triage on the phone and it shows up here. Its files can only be seen while Triage is open on it."); return; }
        if (phone.Sharing == "off") { Child = Middle("lock", $"{phone.Name} isn't sharing its files", "It's your phone's choice, so it's switched on there: open Triage on the phone, then Files › This phone › From your computers."); return; }
        var dock = new DockPanel { Margin = new Thickness(12, 10, 12, 8) };
        var ask = Ui.Field(asked ?? "", "Ask: largest videos", 190);
        ask.KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; Search(ask.Text); } };
        var bar = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
        var nav = Ui.H(2, Ui.IconBtn("chevron.left", Back, "Back").Also(b => b.IsEnabled = dupes || asked != null || back.Count > 0), Ui.IconBtn("arrow.up", Up, "Enclosing folder (Backspace)"));
        DockPanel.SetDock(nav, Dock.Left); bar.Children.Add(nav);
        var tools = Ui.H(4, ask, Ui.IconBtn("plus", NewFolder, "New folder"), Ui.IconBtn("arrow.clockwise", () => _ = Load(), "Refresh"), Ui.Btn("Find duplicates", Duplicates, small: true));
        DockPanel.SetDock(tools, Dock.Right); bar.Children.Add(tools);
        var title = dupes ? "Duplicates" : asked != null ? $"“{asked}”" : dir == phone.Home ? phone.Name : dir[(dir.LastIndexOf('/') + 1)..];
        bar.Children.Add(Ui.T(title, 15, FontWeights.SemiBold).Also(t => { t.Margin = new Thickness(8, 0, 8, 0); t.VerticalAlignment = VerticalAlignment.Center; t.TextTrimming = TextTrimming.CharacterEllipsis; }));
        DockPanel.SetDock(bar, Dock.Top); dock.Children.Add(bar);
        var chips = new WrapPanel { Margin = new Thickness(0, 0, 0, 8) };
        foreach (var p in places) { var at = p.Path; chips.Children.Add(Ui.Btn(p.Name, () => Go(at), primary: at == dir && asked == null && !dupes, small: true).Also(b => b.Margin = new Thickness(0, 0, 6, 4))); }
        DockPanel.SetDock(chips, Dock.Top); dock.Children.Add(chips);
        var foot = Footer(); DockPanel.SetDock(foot, Dock.Bottom); dock.Children.Add(foot);
        dock.Children.Add(new Border { Child = dupes ? Copies() : Listing(), CornerRadius = new CornerRadius(Math.Min(12, Look.Radius)), BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), Background = Look.Card });
        Child = dock;
    }

    UIElement Footer()
    {
        var v = new DockPanel { Margin = new Thickness(2, 8, 2, 0), MinHeight = 28 };
        if (busy != null)
        {
            var stop = Ui.Btn("Stop", () => copying?.Cancel(), small: true); DockPanel.SetDock(stop, Dock.Right); v.Children.Add(stop);
            v.Children.Add(Ui.V(4, Ui.T(busy, 12), new ProgressBar { Height = 4, Maximum = 1, Value = progress, Foreground = Look.Accent, Background = Look.Faint, BorderThickness = new Thickness(0) }).Also(x => x.Margin = new Thickness(0, 0, 12, 0)));
            return v;
        }
        if (dupes)
        {
            var b = Ui.Btn($"Move {extra.Count} cop{(extra.Count == 1 ? "y" : "ies")} to the phone's Trash", TrashCopies, primary: true, small: true).Also(x => x.IsEnabled = extra.Count > 0);
            DockPanel.SetDock(b, Dock.Right); v.Children.Add(b);
            v.Children.Add(Ui.T(scanning ? scanStatus : $"{Fmt.Bytes(groups.SelectMany(g => g).Where(f => extra.Contains(f.Path)).Sum(f => f.Size))} to free. Only files that match byte for byte are shown.", 11, color: Look.Tertiary));
            return v;
        }
        var sel = Picked;
        var acts = Ui.H(6);
        if (sel.Any(i => !i.Dir))
        {
            acts.Children.Add(Ui.Btn("Copy to Downloads", () => Copy(Places.Downloads), primary: true, small: true));
            acts.Children.Add(Ui.Btn("Copy to…", () => { var d = new Microsoft.Win32.OpenFolderDialog { Title = "Copy to" }; if (d.ShowDialog() == true) Copy(d.FolderName); }, small: true));
        }
        if (sel.Any(i => i.CanTrash) && phone!.CanChange) acts.Children.Add(Ui.Btn("Move to Trash", Trash, small: true));
        if (sel.Count == 0 && phone!.CanChange) acts.Children.Add(Ui.Btn("Send files…", () => { var d = new Microsoft.Win32.OpenFileDialog { Multiselect = true, Title = $"Send to {phone.Name}" }; if (d.ShowDialog() == true) Send(d.FileNames); }, small: true));
        DockPanel.SetDock(acts, Dock.Right); v.Children.Add(acts);
        v.Children.Add(Ui.T(loading ? "Loading…" : sel.Count > 0 ? $"{sel.Count} of {items.Count} selected · {Fmt.Bytes(sel.Sum(i => i.Size))}" : N(items.Count) + (phone!.CanChange ? " · drop files here to send them" : " · look only"), 11, color: Look.Tertiary).Also(t => t.VerticalAlignment = VerticalAlignment.Center));
        return v;
    }

    UIElement Listing()
    {
        if (error != null) return Middle("lock", "Couldn't open this", error, Ui.Btn("Try Again", () => _ = Load(), primary: true));
        if (items.Count == 0) return Middle("folder", loading ? "Loading…" : asked != null ? "Nothing matched" : "This folder is empty", "");
        var shown = Sorted(); var list = new StackPanel();
        foreach (var it in shown.Take(2000))
        {
            var f = it;
            var row = Table.Row(Cols, new UIElement?[]
            {
                Ui.H(8, Ui.Icon(Symbol(f), 14, f.Dir ? Look.Accent : Look.Secondary).Also(i => i.Width = 18), Ui.T(f.Name, 13)),
                Ui.T(f.Modified.ToString("g"), 12, color: Look.Secondary), Ui.T(f.Dir ? "--" : Fmt.Bytes(f.Size), 12, color: Look.Secondary, mono: true), Ui.T(Kind(f), 12, color: Look.Secondary),
            }, picked.Contains(f.Path), () => Pick(f, shown), () => Open(f));
            var m = new ContextMenu();
            m.Opened += (_, _) => { if (picked.Add(f.Path) && picked.Count > 1 && anchor != f.Path) { picked.Clear(); picked.Add(f.Path); } anchor = f.Path; };
            m.Items.Add(Shell.Menu("Open", () => Open(f)));
            if (!f.Dir) m.Items.Add(Shell.Menu("Copy to Downloads", () => Copy(Places.Downloads)));
            if (asked != null) m.Items.Add(Shell.Menu("Show in Folder", () => Go(f.Path.LastIndexOf('/') is > 0 and var i ? f.Path[..i] : "/")));
            if (f.CanTrash && phone!.CanChange) { m.Items.Add(Shell.Menu("Rename", () => Rename(f))); m.Items.Add(new Separator()); m.Items.Add(Shell.Menu("Move to the Phone's Trash", Trash)); }
            row.ContextMenu = m; list.Children.Add(row);
        }
        if (shown.Count > 2000) list.Children.Add(Ui.T($"…and {shown.Count - 2000:N0} more. Ask for what you're after to narrow it down.", 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(10)));
        var d = new DockPanel();
        var header = Table.Header(Cols, sort, asc, k => { if (sort == k) asc = !asc; else { sort = k; asc = k is "name" or "kind"; } Draw(); });
        DockPanel.SetDock(header, Dock.Top); d.Children.Add(header);
        var sv = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(4) };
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
        if (scanning) return Middle("doc.on.doc", "Looking for duplicates…", scanStatus, Ui.Btn("Stop", () => { _ = Call("toolScan", ("kind", "dupes"), ("action", "stop")); }, small: true));
        if (groups.Count == 0) return Middle("doc.on.doc", scanned ? "No duplicates" : "", scanned ? "Every file over 100 KB on the phone is one of a kind." : "");
        var v = new StackPanel { Margin = new Thickness(12) };
        foreach (var g in groups.Take(300))
        {
            v.Children.Add(Ui.T($"{g[0].Name} · {Fmt.Bytes(g[0].Size)} × {g.Count}", 13, FontWeights.SemiBold).Also(t => t.Margin = new Thickness(0, 10, 0, 4)));
            foreach (var f in g)
            {
                var c = new CheckBox { IsChecked = extra.Contains(f.Path), Margin = new Thickness(4, 3, 0, 3), Foreground = Look.Text, Content = Ui.T($"{f.Path.Replace(phone!.Home + "/", "")}  ·  {f.Modified:d}", 12, color: Look.Secondary), ToolTip = "Ticked copies go to the phone's Trash" };
                c.Click += (_, _) => { if (c.IsChecked == true) extra.Add(f.Path); else extra.Remove(f.Path); Draw(); };
                v.Children.Add(c);
            }
        }
        var sv = new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        sv.ScrollChanged += (_, _) => scrolled = ("dupes", sv.VerticalOffset); if (scrolled.key == "dupes") sv.Loaded += (_, _) => sv.ScrollToVerticalOffset(scrolled.at);
        return sv;
    }
}
