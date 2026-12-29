using System;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Triage.Remote;

namespace Triage.App;

/// One file or folder in a listing.
public sealed class Item
{
    public string Path = "", Name = "", Kind = "";
    public long Size;
    public DateTime Modified;
    public bool Dir, Hidden;
}

/// One browser pane: where it is, history, selection, sort, view.
public sealed class Pane
{
    public string Dir = Places.Home;
    public readonly List<string> Back = new(), Forward = new();
    public List<Item> Items = new();
    public HashSet<string> Selection = new(StringComparer.OrdinalIgnoreCase);
    public string? Anchor;
    public string Sort = "name"; public bool Asc = true;
    public string View = License.IsUnlocked ? Store.Str("files.view") ?? "list" : "list";   // free: the list
    public string Filter = "";
    public string? Error;
    public bool Loading;
    FileSystemWatcher? watcher;
    public event Action? Changed;

    public void Go(string dir, bool record = true)
    {
        if (Demo.On) { Dir = dir; Items = Demo.Files(dir); Changed?.Invoke(); return; }
        if (string.Equals(dir, Dir, StringComparison.OrdinalIgnoreCase) && Items.Count > 0) { Load(); return; }
        if (record) { Back.Add(Dir); Forward.Clear(); }
        Dir = dir;
        Selection.Clear(); Filter = "";
        Load();
    }

    public void GoBack() { if (Back.Count == 0) return; Forward.Add(Dir); Dir = Back[^1]; Back.RemoveAt(Back.Count - 1); Selection.Clear(); Load(); }
    public void GoForward() { if (Forward.Count == 0) return; Back.Add(Dir); Dir = Forward[^1]; Forward.RemoveAt(Forward.Count - 1); Selection.Clear(); Load(); }
    public void Up() { if (Dir == "::drives") return; var p = System.IO.Path.GetDirectoryName(Dir.TrimEnd('\\')); Go(string.IsNullOrEmpty(p) ? "::drives" : p); }

    public void Load()
    {
        Loading = true; Error = null;
        Changed?.Invoke();
        var dir = Dir;
        var hidden = Store.Bool("files.hidden");
        Task.Run(() =>
        {
            var list = Read(dir, hidden, out var err);
            Application.Current.Dispatcher.BeginInvoke(() =>
            {
                if (dir != Dir) return;
                Items = list; Error = err; Loading = false;
                Watch();
                Changed?.Invoke();
            });
        });
    }

    /// Everything in one folder (or the drive list), as items.
    public static List<Item> Read(string dir, bool hidden, out string? err)
    {
        var list = new List<Item>();
        err = null;
        if (Demo.On) return Demo.Files(dir);
        try
        {
            if (dir == "::drives")
                foreach (var d in DriveInfo.GetDrives())
                {
                    long size = 0; string label = d.Name;
                    try { if (d.IsReady) { size = d.TotalSize - d.TotalFreeSpace; label = Folders.Name(d.Name); } } catch { }
                    list.Add(new Item { Path = d.Name, Name = label, Kind = d.DriveType == DriveType.Network ? "Network drive" : d.DriveType == DriveType.Removable ? "Removable disk" : "Local disk", Size = size, Dir = true });
                }
            else
            {
                var di = new DirectoryInfo(dir);
                foreach (var e in di.EnumerateFileSystemInfos())
                {
                    var isHidden = (e.Attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0 || e.Name.StartsWith('.');
                    if (isHidden && !hidden) continue;
                    var isDir = (e.Attributes & FileAttributes.Directory) != 0;
                    list.Add(new Item
                    {
                        // shortcuts (.lnk) and web links (.url) without their ending, as File Explorer shows them
                        Path = e.FullName, Name = !isDir && e.Extension.ToLowerInvariant() is ".lnk" or ".url" ? System.IO.Path.GetFileNameWithoutExtension(e.Name) : e.Name, Dir = isDir, Hidden = isHidden, Modified = e.LastWriteTime,
                        Size = isDir ? 0 : ((FileInfo)e).Length, Kind = isDir ? "Folder" : KindOf(e.FullName),
                    });
                }
            }
        }
        catch (UnauthorizedAccessException) { err = "Windows won't let Triage look in here."; }
        catch (Exception ex) { err = ex.Message; }
        return list;
    }

    void Watch()
    {
        watcher?.Dispose(); watcher = null;
        if (Dir == "::drives" || !Directory.Exists(Dir)) return;
        try
        {
            watcher = new FileSystemWatcher(Dir) { IncludeSubdirectories = false, EnableRaisingEvents = true };
            var pending = false;
            void Bump(object? s, EventArgs e)
            {
                if (pending) return;
                pending = true;
                Task.Delay(400).ContinueWith(_ => Application.Current.Dispatcher.BeginInvoke(() => { pending = false; Load(); }));
            }
            watcher.Created += Bump; watcher.Deleted += Bump; watcher.Renamed += Bump; watcher.Changed += Bump;
        }
        catch { }
    }

    public List<Item> Shown
    {
        get
        {
            IEnumerable<Item> l = Items;
            if (Filter.Length > 0) l = l.Where(i => i.Name.Contains(Filter, StringComparison.OrdinalIgnoreCase));
            var cmp = new NaturalComparer();
            IOrderedEnumerable<Item> o = Sort switch
            {
                "date" => Asc ? l.OrderBy(i => i.Modified) : l.OrderByDescending(i => i.Modified),
                "size" => Asc ? l.OrderBy(i => i.Size) : l.OrderByDescending(i => i.Size),
                "kind" => Asc ? l.OrderBy(i => i.Kind) : l.OrderByDescending(i => i.Kind),
                _ => Asc ? l.OrderBy(i => i.Name, cmp) : l.OrderByDescending(i => i.Name, cmp),
            };
            return Store.Bool("files.foldersFirst", true) ? o.OrderByDescending(i => i.Dir).ToList() : o.ToList();
        }
    }

    /// What a .url shortcut opens: a Steam (or Epic, GOG, Battle.net) game, or a web page. Read from its URL= line.
    static string UrlKind(string path)
    {
        try
        {
            var fi = new FileInfo(path);
            if (!fi.Exists || fi.Length > 8192) return "Web shortcut";
            var url = File.ReadLines(path).FirstOrDefault(l => l.StartsWith("URL=", StringComparison.OrdinalIgnoreCase))?[4..].Trim() ?? "";
            if (url.StartsWith("steam://", StringComparison.OrdinalIgnoreCase)) return "Steam game";
            if (url.StartsWith("com.epicgames.launcher://", StringComparison.OrdinalIgnoreCase)) return "Epic Games game";
            if (url.StartsWith("goggalaxy://", StringComparison.OrdinalIgnoreCase)) return "GOG game";
            if (url.StartsWith("battlenet://", StringComparison.OrdinalIgnoreCase)) return "Battle.net game";
            if (url.StartsWith("http", StringComparison.OrdinalIgnoreCase)) return "Web shortcut";
            return "Shortcut";
        }
        catch { return "Shortcut"; }
    }

    public List<string> Selected => Items.Where(i => Selection.Contains(i.Path)).Select(i => i.Path).ToList();

    public static string KindOf(string name)
    {
        var e = System.IO.Path.GetExtension(name).TrimStart('.').ToLowerInvariant();
        if (e == "lnk") return "Shortcut";
        if (e == "url") return UrlKind(name);
        // by the ending (TypeOf answers in type ids like "public.jpeg", which never matched the old words: everything
        // read "EXE file", "JPG file")
        return e switch
        {
            "exe" or "msi" or "appx" or "msix" => "Program",
            "jpg" or "jpeg" or "png" or "gif" or "webp" or "bmp" or "heic" or "tif" or "tiff" or "svg" or "ico" => "Image",
            "mp4" or "mov" or "m4v" or "mkv" or "avi" or "wmv" or "webm" => "Video",
            "mp3" or "m4a" or "wav" or "flac" or "aac" or "ogg" or "wma" => "Audio",
            "pdf" => "PDF document",
            "zip" or "7z" or "rar" or "gz" or "tar" or "iso" => "Archive",
            "doc" or "docx" or "rtf" or "odt" => "Document",
            "xls" or "xlsx" or "csv" or "ods" => "Spreadsheet",
            "ppt" or "pptx" or "odp" => "Presentation",
            "txt" or "log" or "md" or "ini" or "cfg" => "Text",
            "cs" or "js" or "ts" or "py" or "json" or "xml" or "html" or "htm" or "css" or "ps1" or "bat" or "cmd" or "sh" => "Code",
            "dll" or "sys" => "System file",
            _ => e.Length > 0 ? e.ToUpperInvariant() + " file" : "File",
        };
    }
}

/// Files, in pieces: the folders on the left (null when the shell shows them), a head and a list for each pane, the preview (null when
/// it's hidden), and the foot with what's in the folder. A skin puts all of them somewhere.
public sealed class FilesSpec
{
    public UIElement? Places; public List<(FrameworkElement head, FrameworkElement list)> Panes = new(); public Border? Preview; public Border Foot = null!;
    /// One thing is picked, so the preview has something to show.
    public Func<bool> Picked = () => false;
    /// Set this to hear when what's picked changes (to show a preview only then).
    public Action? Refit;
}

/// The one file that's picked, for a skin that draws its preview: the picture, "Can I delete this?" answered, and what to do with it.
public sealed record PreviewSpec(Item Item, FrameworkElement Picture, string Verdict, string Level, Action Open, Action Rename, Action Copy, Action Trash, Func<ContextMenu> Menu);

/// Words for the Kind column.
public static class Kinds
{
    public static string Say(string kind) => kind switch { "Image" => "Picture", "Audio" => "Sound", "PDF document" => "PDF", _ => kind };
}

/// The file manager: places on the left, one or two panes, toolbar, preview. Mirrors the Mac's FilesWorkspace.
public sealed class FilesPage : PageBase
{
    readonly List<Pane> panes = new() { new Pane() };
    int active;
    static List<string> clip = new(); static bool clipCut;
    bool preview = Store.Bool("files.preview", true);
    Pane A => panes[Math.Min(active, panes.Count - 1)];

    public FilesPage(Shell s) : base(s)
    {
        foreach (var p in panes) Hook(p);
        A.Go(Places.Home, false);
        Loaded += (_, _) => PhoneFiles.Shared.Changed += PhonesMoved; Unloaded += (_, _) => PhoneFiles.Shared.Changed -= PhonesMoved;
    }

    /// A phone's files instead of this PC's, until something else on the left is picked.
    PhonePane? phone;
    string phonesWere = "";
    void PhonesMoved() => Dispatcher.BeginInvoke(() =>
    {
        var now = string.Join("|", PhoneFiles.Shared.Phones.Select(p => p.Id + p.Name + p.Sharing));
        if (now != phonesWere) { phonesWere = now; Render(); }
    });

    void Hook(Pane p) => p.Changed += () => { Render(); if (phone == null && IsLoaded && p == A) Shell.At("place:" + p.Dir); };

    public override void Reopen(string route)
    {
        if (route == "files" && phone != null) { phone = null; Render(); }
        if (route.StartsWith("phone:")) { phone = new PhonePane(Shell, route[6..]); Render(); if (route.EndsWith("!dupes")) { phone = new PhonePane(Shell, route[6..^6]); Render(); phone.Duplicates(); } }
        if (route.StartsWith("place:")) { phone = null; A.View = Store.Str("files.view") ?? A.View; var d = route[6..]; if (d == "::drives" || Demo.On || Directory.Exists(d)) A.Go(d); }
    }

    // MARK: Back and forward, from the window's own arrows

    public override bool CanGoBack => phone == null && A.Back.Count > 0;
    public override bool CanGoForward => phone == null && A.Forward.Count > 0;
    public override void Back() => A.GoBack();
    public override void Forward() => A.GoForward();
    public Pane Active => A;

    // MARK: What a skin that lays out Files itself uses (Skin.Takeover)

    public IReadOnlyList<Pane> Panes => panes;
    public int ActiveIndex => active;
    public void Activate(int index) { if (active != index) { active = index; Render(); } }
    public bool OnPhone => phone != null;
    /// Set in Takeover: something else was picked, or the folder changed under it. While it's set, messages go to the window.
    public Action? Picked;
    public List<Item> PickedItems => A.Items.Where(i => A.Selection.Contains(i.Path)).ToList();
    public bool PreviewOn => preview;
    public void RenameThis(string path) => Rename(path);
    public void CopyThese(List<string> paths) => Copy(paths, false);
    public void TogglePreview() { preview = !preview; Store.Set("files.preview", preview); Render(); }
    public void Filter(int index, string words) { panes[index].Filter = words; RefreshList(index); Picked?.Invoke(); }
    /// "Can I delete this?": how sure Triage is, and why.
    public static (string level, string words) Verdict(string path) { var (level, _, reasons) = Judged(path); return (level, string.Join(" ", reasons)); }

    /// Messages show at the foot of the list, with their Undo.
    public override bool Say(string text, string? action, Action? act)
    {
        if (phone != null || !IsVisible || Picked != null || !Skin.Current.FilesSays) return false;
        said = (text, action, act); quiet?.Stop();
        quiet = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(action != null ? 10 : 6) };
        quiet.Tick += (_, _) => { if (foot.IsMouseOver || foot.IsKeyboardFocusWithin) return; quiet!.Stop(); said = default; Foot(); };
        quiet.Start(); Foot();
        return true;
    }
    (string text, string? action, Action? act) said; System.Windows.Threading.DispatcherTimer? quiet;
    readonly Border foot = new(); Border? over;

    protected override UIElement Build()
    {
        Detach(foot); Picked = null;
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = Skin.Current.FolderNav ? new GridLength(0) : new GridLength(212 * Math.Max(1, Look.TextScale)) });
        g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        if (!Skin.Current.FolderNav) g.Children.Add(new Box(Part.Side, Sidebar()) { Padding = new Thickness(0) });
        if (phone != null)
        {
            Detach(phone);
            Grid.SetColumn(phone, 1); Grid.SetColumnSpan(phone, 2); g.Children.Add(phone);
            return g;
        }
        var panesGrid = new Grid();
        for (var i = 0; i < panes.Count; i++)
        {
            panesGrid.ColumnDefinitions.Add(new ColumnDefinition());
            var v = PaneView(i);
            Grid.SetColumn(v, i);
            panesGrid.Children.Add(v);
        }
        if (Skin.Current.OwnsFiles && Skin.Current.FilesLayout(Parts()) is { } own) return own;
        var middle = new DockPanel(); foot.BorderBrush = Look.Stroke; foot.BorderThickness = new Thickness(0, 1, 0, 0);
        DockPanel.SetDock(foot, Dock.Bottom); middle.Children.Add(foot); middle.Children.Add(panesGrid); Foot();
        Grid.SetColumn(middle, 1); g.Children.Add(middle);
        over = null;
        if (preview)
        {
            over = new Border { BorderBrush = Look.Stroke, BorderThickness = new Thickness(1, 0, 0, 0), Width = 278, Background = Look.Bg, Child = Preview() };
            Grid.SetColumn(over, 2); g.Children.Add(over);
            // narrow: over the list, and only when there's something to show
            void Fit() { if (over == null) return; var narrow = g.ActualWidth - g.ColumnDefinitions[0].ActualWidth <= 860; Grid.SetColumn(over, narrow ? 1 : 2); over.HorizontalAlignment = HorizontalAlignment.Right; over.Visibility = narrow && A.Selection.Count != 1 ? Visibility.Collapsed : Visibility.Visible; }
            g.SizeChanged += (_, _) => Fit(); fit = Fit; g.Loaded += (_, _) => Fit();
        }
        else fit = null;
        return g;
    }
    Action? fit;
    readonly Dictionary<int, (FrameworkElement head, FrameworkElement list)> pieces = new();
    /// "42 things, 8.3 GB.": what's in the folder, or what's picked.
    public string Summary => phone != null ? "" : Status(A);

    /// The page in pieces, already filled in, for a skin that sets them out its own way.
    FilesSpec Parts()
    {
        foreach (var (h, l) in pieces.Values) { Detach(h); Detach(l); }
        var spec = new FilesSpec { Places = Skin.Current.FolderNav ? null : Sidebar(), Panes = Enumerable.Range(0, panes.Count).Select(i => pieces[i]).ToList(), Foot = foot, Picked = () => A.Selection.Count == 1 };
        over = preview ? new Border { Child = Preview() } : null; spec.Preview = over; fit = () => spec.Refit?.Invoke(); Foot();
        return spec;
    }
    static void Detach(FrameworkElement e) { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; }

    /// The bottom of the page: what just happened, and what's in the folder.
    void Foot()
    {
        UIElement left = said.text != null
            ? Ui.H(10, Ui.Icon(said.text.Contains("Recycle Bin") ? "trash" : "check", 16, Look.Text), Ui.T(said.text, 13), said.action != null ? Ui.Link(said.action, () => { said = default; Foot(); Shell.Undo(); }) : null!)
            : Ui.H(0);
        var d = Ui.Row(said.text == null && Skin.Current.Slot("files.foot", this) is { } extra ? extra : left, Ui.T(said.text != null && foot.ActualWidth > 0 && foot.ActualWidth < 660 * Look.TextScale ? "" : Status(A), 11, color: Look.Secondary).Also(t => t.Margin = new Thickness(16, 0, 0, 0)));
        d.MinHeight = 44; d.Margin = new Thickness(Skin.Current.T.Pad, 0, 26, 0); foot.Child = d;
    }

    // MARK: Folders, when the window's own navigation doesn't have them

    UIElement Sidebar()
    {
        var v = new StackPanel { Margin = new Thickness(10, 14, 10, 12) };
        var section = "";
        foreach (var p in Nav.Places())
        {
            if (p.Section != section && p.Section.Length > 0) v.Children.Add(Ui.Caps(p.Section).Also(x => x.Margin = new Thickness(12, 14, 0, 4)));
            section = p.Section;
            v.Children.Add(PlaceRow(p));
        }
        var add = new Press(Part.Nav, Ui.H(10, Ui.Icon("add", 13, Look.Secondary), Ui.Lbl("Add Folder…")), null, "Add Folder") { Height = Skin.Current.HeightOf(Part.Nav) };
        add.Click += (_, _) => AddFolderMenu(add);
        v.Children.Insert(Math.Max(0, Nav.Places().Count(p => p.Section == "")), add);
        return Ui.Scroller(v);
    }

    /// One folder in the list on the left. Shells that show the folders themselves use this too, so a file dropped on one is moved there everywhere.
    public static void Wire(FrameworkElement row, PlaceItem p, Shell shell)
    {
        if (!p.Route.StartsWith("place:")) return;
        var path = p.Route[6..];
        if (path == "::trash")
        {
            row.AllowDrop = true; row.Drop += (_, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f && f.Length > 0) { e.Handled = true; if (!Nav.IsFiles(shell.Route)) shell.Go("files"); (shell.Page as FilesPage)?.Trash(f.ToList()); } };
            row.ContextMenu = new ContextMenu { Items = { Shell.Menu("Open", () => shell.Go(p.Route)), Shell.Menu("See It in Free Up Space", () => shell.Go("clean")) } };
            return;
        }
        FilesPage? Page() { if (!Nav.IsFiles(shell.Route)) shell.Go("files"); return shell.Page as FilesPage; }
        row.AllowDrop = path != "::drives";
        row.Drop += (_, e) => Page()?.DropInto(path, e);
        var m = new ContextMenu();
        m.Items.Add(Shell.Menu("Open", () => shell.Go(p.Route)));
        m.Items.Add(Shell.Menu("Open in Other Pane", () => Page()?.Other(path)));
        if (path != "::drives") m.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Open(path)));
        m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(path)));
        if (p.Pinned) m.Items.Add(Shell.Menu("Take It Off This List", () => { Folders.Pin(path, false); shell.Rebuild(); }));
        row.ContextMenu = m;
    }

    UIElement PlaceRow(PlaceItem p)
    {
        var on = phone != null ? p.Route == "phone:" + phone.Id : p.Route.StartsWith("place:") && string.Equals(A.Dir, p.Route[6..], StringComparison.OrdinalIgnoreCase);
        var row = new DockPanel();
        if (p.Note.Length > 0) { var n = Ui.T(p.Note, 11, color: Look.Secondary); n.VerticalAlignment = VerticalAlignment.Center; n.Margin = new Thickness(8, 0, 0, 0); DockPanel.SetDock(n, Dock.Right); row.Children.Add(n); }
        row.Children.Add(Ui.H(10, Ui.Icon(p.Icon, 13, null!, on), Ui.Lbl(p.Name)).Also(h => ((Spaced)h).Trim = true));
        var b = new Press(Part.Nav, row, () => { if (p.Route.StartsWith("phone:")) { Reopen(p.Route); return; } if (p.Route == "place:::trash") { Shell.Go(p.Route); return; } if (phone != null) { phone = null; Render(); } A.Go(p.Route[6..]); }, p.Name) { On = on, Height = Skin.Current.HeightOf(Part.Nav), HorizontalContentAlignment = HorizontalAlignment.Stretch };
        Wire(b, p, Shell);
        return b;
    }

    public void Other(string path) { if (panes.Count == 1) ToggleSplit(); if (panes.Count > 1) panes[1 - active].Go(path); }

    public     void AddFolderMenu(FrameworkElement anchor)
    {
        var m = new ContextMenu { PlacementTarget = anchor };
        m.Items.Add(Shell.Menu("Choose a Folder…", () =>
        {
            var d = new Microsoft.Win32.OpenFolderDialog { Title = "Add a folder", Multiselect = true };
            if (d.ShowDialog() == true) { foreach (var f in d.FolderNames) Folders.Pin(f, true); Shell.Rebuild(); }
        }));
        m.Items.Add(Shell.Menu($"This Folder ({Folders.Name(A.Dir)})", () => { Folders.Pin(A.Dir, true); Shell.Rebuild(); }));
        foreach (var s in Folders.Suggestions.Where(s => Folders.Pinned.All(p => !string.Equals(p.path, s, StringComparison.OrdinalIgnoreCase))))
            m.Items.Add(Shell.Menu($"{Folders.Name(s)}", () => { Folders.Pin(s, true); Shell.Rebuild(); }));
        m.IsOpen = true;
    }

    // MARK: A pane

    static Col[] ColsFor(double width) => width > 0 && width < Skin.Current.KindRoom ? Skin.Current.FileColumns.Where(c => c.SortKey != "kind").ToArray() : Skin.Current.FileColumns;

    public void SortBy(Pane p, string k) { if (p.Sort == k) p.Asc = !p.Asc; else { p.Sort = k; p.Asc = k is "name" or "kind"; } Render(); }

    public ContextMenu More(Pane p)
    {
        var m = new ContextMenu(); MenuItem Tick(string t, bool on, Action a) => Shell.Menu(t, a).Also(i => { i.IsCheckable = true; i.IsChecked = on; });
        m.Items.Add(Shell.Menu("Up to the Folder Around This", p.Up, "Backspace"));
        m.Items.Add(Shell.Menu("Select All", () => { foreach (var i in p.Shown) p.Selection.Add(i.Path); Selected(p); }, "Ctrl+A"));
        if (clip.Count > 0 && p.Dir != "::drives") m.Items.Add(Shell.Menu($"Paste {ToolPages.Plural(clip.Count, "thing")}", () => Paste(p.Dir), "Ctrl+V"));
        m.Items.Add(new Separator());
        foreach (var (k, t) in new[] { ("name", "Sort by Name"), ("date", "Sort by Changed"), ("size", "Sort by Size"), ("kind", "Sort by Kind") }) m.Items.Add(Tick(t, p.Sort == k, () => SortBy(p, k)));
        m.Items.Add(new Separator());
        m.Items.Add(Tick("Show as Columns", p.View == "columns", () => Show(p, p.View == "columns" ? "list" : "columns")));
        m.Items.Add(Tick("Show Hidden Files", Store.Bool("files.hidden"), () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); foreach (var x in panes) x.Load(); }));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Open(p.Dir)));
        if (Skin.Current.FolderNav && p.Dir != "::drives") m.Items.Add(Shell.Menu("Keep This Folder in the List", () => { Folders.Pin(p.Dir, true); Shell.Rebuild(); }));
        return m;
    }

    public void Show(Pane p, string view)
    {
        if (view != "list" && !Pro.Allow("Icon and column views")) { Render(); return; }
        p.View = view; Store.Set("files.view", view); Render();
    }

    UIElement PaneView(int index)
    {
        var p = panes[index]; var two = panes.Count > 1;
        var isActive = index == active;
        var dock = new DockPanel { Margin = new Thickness(two && index > 0 ? 12 : Skin.Current.T.Pad * Look.Density, 14, two && index == 0 ? 12 : 18, 0) };
        dock.PreviewMouseDown += (_, _) => { if (active != index) { active = index; Render(); } };

        var crumbs = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var (name, path) in Crumbs(p.Dir))
        {
            var c = Ui.T(name, 11, color: Look.Secondary);
            c.Cursor = Cursors.Hand; c.Background = Brushes.Transparent; c.TextTrimming = TextTrimming.None;
            var pp = path;
            c.MouseEnter += (_, _) => c.Foreground = Look.Text; c.MouseLeave += (_, _) => c.Foreground = Look.Secondary;
            c.MouseLeftButtonUp += (_, _) => p.Go(pp);
            c.AllowDrop = true; c.Drop += (_, e) => DropInto(pp, e);
            if (crumbs.Children.Count > 0) crumbs.Children.Add(Ui.T("›", 11, color: Look.Secondary).Also(x => x.Margin = new Thickness(5, 0, 5, 0)));
            crumbs.Children.Add(c);
        }
        var pathBar = new ScrollViewer { Content = crumbs, HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false };
        pathBar.Loaded += (_, _) => pathBar.ScrollToRightEnd();

        var filter = Ui.Field(p.Filter, "Filter", two ? 100 : 132); Aid.SetSign(filter, "filter");
        filter.TextChanged += (_, _) => { p.Filter = filter.Text; RefreshList(index); };
        var tools = Ui.H(6, filter,
            Ui.IconBtn("add", () => NewFolder(p), "New folder (Ctrl+Shift+N)").Also(b => b.IsEnabled = p.Dir != "::drives"),
            Skin.Current.Views(p.View, v => Show(p, v)),
            Ui.IconBtn("panes", ToggleSplit, two ? "One pane" : "Two panes", on: two),
            Ui.IconBtn("preview", () => { preview = !preview; Store.Set("files.preview", preview); Render(); }, "Preview", on: preview));
        FrameworkElement more = null!; more = Ui.IconBtn("more", () => Nav.Open(more, More(p)), "More"); tools.Children.Add(more);
        var nav = Ui.H(2, Ui.IconBtn("back", p.GoBack, "Back").Also(b => b.IsEnabled = p.Back.Count > 0), Ui.IconBtn("forward", p.GoForward, "Forward").Also(b => b.IsEnabled = p.Forward.Count > 0), Ui.IconBtn("up", p.Up, "Up to the folder around this (Backspace)"));
        var head = Skin.Current.PaneHead(p.Dir.Length <= 3 || p.Dir == "::drives" || !Demo.On ? Folders.Name(p.Dir) : System.IO.Path.GetFileName(p.Dir), pathBar, nav, tools, two, isActive);
        DockPanel.SetDock(head, Dock.Top); dock.Children.Add(head);
        var body = (FrameworkElement)PaneBody(index); dock.Children.Add(body); pieces[index] = (head, body);
        if (Skin.Current.OwnsFiles) foreach (var e in new FrameworkElement[] { head, body }) e.PreviewMouseDown += (_, _) => { if (active != index) { active = index; Render(); } };
        return dock;
    }

    /// A folder's list, with its menus, keys, and dropping.
    public UIElement PaneBody(int index)
    {
        var p = panes[index];
        var host = new Border { Child = Listing(index) };
        listHosts[index] = host;
        var body = new Border { Child = host, Background = Brushes.Transparent, AllowDrop = true, Focusable = true, FocusVisualStyle = null };
        System.Windows.Automation.AutomationProperties.SetName(body, "Files in " + Folders.Name(p.Dir));
        body.Drop += (_, e) => DropInto(p.Dir, e);
        body.KeyDown += (_, e) => Keys(p, e);
        body.MouseLeftButtonDown += (_, e) => { if (e.OriginalSource == body || e.OriginalSource is ScrollViewer) { p.Selection.Clear(); Selected(p); } body.Focus(); };
        body.ContextMenu = FolderMenu(p);
        body.SizeChanged += (_, e) => { var was = widths.GetValueOrDefault(index); widths[index] = e.NewSize.Width; if (ColsFor(was).Length != ColsFor(e.NewSize.Width).Length) RefreshList(index); };
        if (index == active && !Demo.On) Dispatcher.BeginInvoke(() => { if (Keyboard.FocusedElement is not TextBox) body.Focus(); }, System.Windows.Threading.DispatcherPriority.Input);
        return body;
    }

    readonly Dictionary<int, double> widths = new();
    readonly Dictionary<int, Border> listHosts = new();
    void RefreshList(int i) { if (listHosts.TryGetValue(i, out var h)) h.Child = Listing(i); }

    /// The rows on screen, so picking one doesn't draw the whole folder again.
    readonly Dictionary<Pane, List<(Item item, RowBox row, TextBlock name)>> drawn = new();
    void Selected(Pane p)
    {
        if (p.View == "columns" || !drawn.TryGetValue(p, out var rows)) { Render(); return; }
        foreach (var (i, row, name) in rows)
        {
            var on = p.Selection.Contains(i.Path); if (row.On == on) continue;
            row.On = on; name.FontWeight = on ? Skin.Current.Weight(FontWeights.SemiBold) : FontWeights.Normal; name.Foreground = on ? Look.SelectionText : i.Hidden ? Look.Secondary : Look.Text;
        }
        if (over != null) over.Child = Preview();
        fit?.Invoke(); Foot(); Picked?.Invoke();
        if (p.Anchor != null && rows.FirstOrDefault(r => r.item.Path == p.Anchor).row is { } at) at.BringIntoView();
    }

    public static string Status(Pane p)
    {
        if (p.Loading && p.Items.Count == 0) return "Opening";
        if (Demo.On) return "42 things, 8.3 GB. 31 are old, 6.4 GB.";
        var sel = p.Items.Where(i => p.Selection.Contains(i.Path)).ToList(); var free = "";
        try { if (p.Dir != "::drives") free = $" {Fmt.Bytes(new DriveInfo(System.IO.Path.GetPathRoot(p.Dir)!).AvailableFreeSpace)} free."; } catch { }
        return sel.Count > 0 ? $"{sel.Count} of {p.Items.Count:N0} picked, {Fmt.Bytes(sel.Sum(i => i.Size))}.{free}" : $"{ToolPages.Plural(p.Items.Count, "thing")}, {Fmt.Bytes(p.Items.Sum(i => i.Size))}.{free}";
    }

    public static List<(string name, string path)> Crumbs(string dir)
    {
        var l = new List<(string, string)> { ("This PC", "::drives") };
        if (Demo.On) return dir.TrimEnd('\\').Split('\\').Select((n, i) => i == 0 ? ("This PC", "::drives") : (n, dir)).ToList();
        if (dir == "::drives") return l;
        var parts = new List<string>();
        var cur = dir;
        while (!string.IsNullOrEmpty(cur)) { parts.Insert(0, cur); cur = System.IO.Path.GetDirectoryName(cur.TrimEnd('\\'))!; if (cur == null) break; }
        foreach (var p in parts) l.Add((Folders.Name(p), p));
        if (l.Count > 6) l = l.Take(1).Concat(l.Skip(l.Count - 5)).ToList();
        return l;
    }

    UIElement Listing(int index)
    {
        var p = panes[index];
        if (p.Error != null) return Ui.Trouble(p.Error, "It may need an administrator, or it may be gone.", Ui.Btn("Try Again", p.Load)).Also(t => { t.VerticalAlignment = VerticalAlignment.Top; t.Margin = new Thickness(12, 24, 12, 0); });
        var shown = p.Shown;
        if (p.View == "columns") return Columns(p, shown);
        if (shown.Count == 0) return p.Loading ? new Border() : Ui.Empty("folder", p.Filter.Length > 0 ? "Nothing matches." : "This folder is empty.", p.Filter.Length > 0 ? "Try fewer letters." : "Drop files here to put them in it.", p.Filter.Length > 0 ? Ui.Btn("Clear the Filter", () => { p.Filter = ""; Render(); }) : null).Also(e => e.VerticalAlignment = VerticalAlignment.Top);
        var rows = drawn[p] = new();
        if (p.View == "icons")
        {
            var w = new WrapPanel { Margin = new Thickness(0, 8, 0, 8) };
            foreach (var it in shown.Take(1500)) w.Children.Add(IconCell(p, it, shown, rows));
            return Ui.Scroller(w);
        }
        var list = new StackPanel { Margin = Skin.Current.ListPad }; var cols = ColsFor(widths.GetValueOrDefault(index)); var n = 0; var drives = p.Dir == "::drives";
        Item? above = null;
        // the first 2,000 are drawn; the filter finds the rest
        foreach (var it in shown.Take(2000))
        {
            var item = it; var on = p.Selection.Contains(it.Path);
            var name = Ui.T(it.Name, 13, on ? FontWeights.SemiBold : null, on ? Look.SelectionText : it.Hidden ? Look.Secondary : null);
            var row = Table.Row(cols, cols.Select(c => (UIElement?)(c.SortKey switch
            {
                null => Ui.FileIcon(it.Path, it.Dir), "name" => name, "date" => Ui.T(drives ? "" : Skin.Current.FileDate(it.Modified), 13, color: Look.Secondary),
                "size" => Ui.T(it.Dir && !drives && it.Size == 0 ? "" : Fmt.Bytes(it.Size), 13), _ => Ui.T(Kinds.Say(it.Kind), 13, color: Look.Secondary),
            })).ToArray(), on, () => Select(p, item, shown), () => Open(p, item), n++ % 2 == 1);
            Drag(row, p, item);
            if (it.Dir) { row.AllowDrop = true; row.Drop += (_, e) => DropInto(item.Path, e); }
            row.ContextMenuOpening += (_, _) => row.ContextMenu = ItemMenu(p, item); row.ContextMenu = later;
            if (Skin.Current.FileGroup(above, it, p.Sort) is { } group) list.Children.Add(group); above = it;
            rows.Add((it, row, name)); list.Children.Add(row);
        }
        if (shown.Count > 2000) list.Children.Add(Ui.Note($"{shown.Count - 2000:N0} more aren't shown. Filter to narrow it down."));
        var dock = new DockPanel();
        var header = Table.Header(cols, p.Sort, p.Asc, k => SortBy(p, k)).Also(h => h.Margin = Skin.Current.HeadPad);
        DockPanel.SetDock(header, Dock.Top);
        dock.Children.Add(header);
        dock.Children.Add(Ui.Scroller(list));
        return dock;
    }
    // each row makes its menu when it's asked for; a row needs one to be asked
    static readonly ContextMenu later = new();

    // MARK: Columns

    static readonly Dictionary<string, (DateTime at, List<Item> items)> colCache = new(StringComparer.OrdinalIgnoreCase);

    static List<Item> Cached(string dir)
    {
        if (colCache.TryGetValue(dir, out var c) && (DateTime.Now - c.at).TotalSeconds < 5) return c.items;
        var items = Pane.Read(dir, Store.Bool("files.hidden"), out _);
        var cmp = new NaturalComparer();
        items = items.OrderByDescending(i => i.Dir).ThenBy(i => i.Name, cmp).ToList();
        if (colCache.Count > 40) colCache.Clear();
        colCache[dir] = (DateTime.Now, items);
        return items;
    }

    static List<string> Chain(string dir)
    {
        var l = new List<string>();
        var cur = dir;
        while (!string.IsNullOrEmpty(cur) && cur != "::drives") { l.Insert(0, cur); cur = System.IO.Path.GetDirectoryName(cur.TrimEnd('\\'))!; }
        l.Insert(0, "::drives");
        return l;
    }

    UIElement Columns(Pane p, List<Item> shown)
    {
        var chain = Chain(p.Dir);
        // keep the last few levels in view; the path bar covers the rest
        var from = Math.Max(0, chain.Count - 5);
        var row = new StackPanel { Orientation = Orientation.Horizontal };
        for (var c = from; c < chain.Count; c++)
        {
            var dir = chain[c];
            var last = c == chain.Count - 1;
            var items = last ? shown : Cached(dir);
            var next = last ? null : chain[c + 1];
            row.Children.Add(Column(p, dir, items, next, last, shown));
        }
        var sv = new ScrollViewer { Content = row, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled };
        sv.Loaded += (_, _) => sv.ScrollToRightEnd();
        return sv;
    }

    UIElement Column(Pane p, string dir, List<Item> items, string? open, bool current, List<Item> shown)
    {
        var list = new StackPanel { Margin = new Thickness(4) };
        FrameworkElement? openRow = null;
        foreach (var it in items.Take(1500))
        {
            var item = it;
            var inChain = open != null && string.Equals(it.Path.TrimEnd('\\'), open.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
            var sel = current ? p.Selection.Contains(it.Path) : inChain;
            var line = new DockPanel { LastChildFill = true };
            if (it.Dir) { var chev = Ui.Icon("forward", 9, sel ? Look.Text : Look.Tertiary); DockPanel.SetDock(chev, Dock.Right); line.Children.Add(chev); }
            line.Children.Add(Ui.H(8, Ui.FileIcon(it.Path, it.Dir, 18), Ui.T(it.Name, 13, color: it.Hidden ? Look.Secondary : null).Also(t => t.MaxWidth = 150)));
            var b = new RowBox { Child = line, Padding = new Thickness(8, 5, 8, 5), On = sel };
            b.MouseLeftButtonDown += (_, e) =>
            {
                if (e.ClickCount == 2 && !item.Dir) { Open(p, item); return; }
                if (item.Dir) { p.Go(item.Path); return; }
                if (!current) { p.Go(dir); p.Selection.Add(item.Path); p.Anchor = item.Path; return; }
                Select(p, item, shown);
            };
            Drag(b, p, item);
            b.ContextMenuOpening += (_, _) => b.ContextMenu = ItemMenu(p, item); b.ContextMenu = later;
            if (item.Dir) { b.AllowDrop = true; b.Drop += (_, e) => DropInto(item.Path, e); }
            if (inChain || (current && sel && openRow == null)) openRow = b;
            list.Children.Add(b);
        }
        if (items.Count == 0) list.Children.Add(Ui.T("Empty", 11, color: Look.Secondary).Also(t => t.Margin = new Thickness(10)));
        var scroller = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        // keep the open folder (or the selection) in view, a little below the top
        if (openRow != null) scroller.Loaded += (_, _) => { try { var y = openRow.TransformToAncestor(list).Transform(new Point(0, 0)).Y; if (y > scroller.ViewportHeight - 40) scroller.ScrollToVerticalOffset(y - 60); } catch { } };
        var col = new Border
        {
            Width = 220, BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0),
            Child = scroller,
        };
        if (!current) { col.AllowDrop = true; col.Drop += (_, e) => DropInto(dir, e); }
        return col;
    }

    /// When it changed, short: "2:40 PM", "Yesterday", "Dec 3", "Mar 2025".
    public static string Short(DateTime d)
    {
        var now = Vitals.Now.Date;
        if (d.Date == now) return d.ToString("t");
        if (d.Date == now.AddDays(-1)) return "Yesterday";
        return d.Year == now.Year ? d.ToString("MMM d") : d.ToString("MMM yyyy");
    }

    UIElement IconCell(Pane p, Item it, List<Item> shown, List<(Item, RowBox, TextBlock)> rows)
    {
        var sel = p.Selection.Contains(it.Path); var holder = new Border { Height = 64, Child = Ui.FileIcon(it.Path, it.Dir, 48), HorizontalAlignment = HorizontalAlignment.Center };
        if (!it.Dir && !Demo.On && RemoteApi.TypeOf(it.Path) is "image" or "video" or "pdf")
            Task.Run(() => Thumbs.Get(it.Path, 128)).ContinueWith(t => { if (t.Result != null) holder.Child = new Image { Source = t.Result, Height = 64, MaxWidth = 92 }; }, TaskScheduler.FromCurrentSynchronizationContext());
        var name = Ui.T(it.Name, 11, sel ? FontWeights.SemiBold : null, it.Hidden ? Look.Secondary : null, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.HorizontalAlignment = HorizontalAlignment.Center; t.MaxHeight = 32 * Look.TextScale; });
        var b = new RowBox
        {
            Width = 108 * Math.Max(1, Look.TextScale), MinHeight = 124, Margin = new Thickness(0, 0, 8, 8), Padding = new Thickness(6), On = sel,
            Child = Ui.V(4, holder, name, Ui.T(p.Dir == "::drives" ? "" : Short(it.Modified), 11, color: Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)),
            ToolTip = p.Dir == "::drives" ? null : $"{it.Name}\nChanged {it.Modified:f}",
        };
        b.Does(() => Select(p, it, shown), () => Open(p, it));
        Drag(b, p, it);
        if (it.Dir) { b.AllowDrop = true; b.Drop += (_, e) => DropInto(it.Path, e); }
        b.ContextMenuOpening += (_, _) => b.ContextMenu = ItemMenu(p, it); b.ContextMenu = later;
        rows.Add((it, b, name));
        return b;
    }

    void Select(Pane p, Item it, List<Item> shown)
    {
        var ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0;
        var shift = (Keyboard.Modifiers & ModifierKeys.Shift) != 0;
        if (shift && p.Anchor != null)
        {
            var a = shown.FindIndex(x => x.Path == p.Anchor); var b = shown.FindIndex(x => x.Path == it.Path);
            if (a >= 0 && b >= 0) { p.Selection.Clear(); for (var i = Math.Min(a, b); i <= Math.Max(a, b); i++) p.Selection.Add(shown[i].Path); }
        }
        else if (ctrl) { if (!p.Selection.Remove(it.Path)) p.Selection.Add(it.Path); p.Anchor = it.Path; }
        else { p.Selection.Clear(); p.Selection.Add(it.Path); p.Anchor = it.Path; }
        Selected(p);
    }

    public void Open(Pane p, Item it)
    {
        if (it.Dir) p.Go(it.Path);
        else if (it.Path.EndsWith(".pdf", StringComparison.OrdinalIgnoreCase) && Store.Bool("files.pdfInTriage")) { PdfEditorPage.Pending = it.Path; Shell.Go("tool:pdf"); }
        else { Platform.Open(it.Path); Skin.Current.Notice("opened", 0, Shell); }
    }

    // drag files out to other apps (and to the other pane / sidebar)
    void Drag(FrameworkElement e, Pane p, Item it)
    {
        Point? start = null;
        e.PreviewMouseLeftButtonDown += (_, ev) => start = ev.GetPosition(e);
        e.PreviewMouseMove += (_, ev) =>
        {
            if (start == null || ev.LeftButton != MouseButtonState.Pressed) return;
            var d = ev.GetPosition(e) - start.Value;
            if (Math.Abs(d.X) < 6 && Math.Abs(d.Y) < 6) return;
            start = null;
            var paths = p.Selection.Contains(it.Path) ? p.Selected : new List<string> { it.Path };
            var data = new DataObject(DataFormats.FileDrop, paths.ToArray());
            DragDrop.DoDragDrop(e, data, DragDropEffects.Copy | DragDropEffects.Move);
        };
    }

    void DropInto(string dir, DragEventArgs e)
    {
        if (!e.Data.GetDataPresent(DataFormats.FileDrop) || dir == "::drives") return;
        var files = (string[])e.Data.GetData(DataFormats.FileDrop);
        var sameDrive = files.All(f => string.Equals(System.IO.Path.GetPathRoot(f), System.IO.Path.GetPathRoot(dir), StringComparison.OrdinalIgnoreCase));
        var copy = (e.KeyStates & DragDropKeyStates.ControlKey) != 0 || !sameDrive;
        Transfer(files.ToList(), dir, !copy);
        e.Handled = true;
    }

    // MARK: Keyboard

    void Keys(Pane p, KeyEventArgs e)
    {
        var ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0;
        var shift = (Keyboard.Modifiers & ModifierKeys.Shift) != 0;
        var sel = p.Selected;
        switch (e.Key)
        {
            case Key.Delete when sel.Count > 0: Trash(sel); break;
            case Key.F2 when sel.Count == 1: Rename(sel[0]); break;
            case Key.Enter when sel.Count > 0: foreach (var s in sel.Take(10)) { var it = p.Items.First(i => i.Path == s); Open(p, it); } break;
            case Key.Space when sel.Count > 0: QuickLook.Show(Shell, sel[0]); break;
            case Key.Back: p.Up(); break;
            case Key.A when ctrl: foreach (var i in p.Shown) p.Selection.Add(i.Path); Selected(p); break;
            case Key.C when ctrl && sel.Count > 0: Copy(sel, false); break;
            case Key.X when ctrl && sel.Count > 0: Copy(sel, true); break;
            case Key.V when ctrl: Paste(p.Dir); break;
            case Key.D when ctrl && sel.Count > 0: Duplicate(sel); break;
            case Key.N when ctrl && shift: NewFolder(p); break;
            case Key.Up or Key.Down:
                var shown = p.Shown;
                if (shown.Count == 0) break;
                var idx = p.Anchor == null ? -1 : shown.FindIndex(x => x.Path == p.Anchor);
                idx = Math.Clamp(idx + (e.Key == Key.Down ? 1 : -1), 0, shown.Count - 1);
                if (!shift) p.Selection.Clear();
                p.Selection.Add(shown[idx].Path); p.Anchor = shown[idx].Path; Selected(p); break;
            case Key.Right when p.View == "columns" && sel.Count == 1 && Directory.Exists(sel[0]): p.Go(sel[0]); break;
            case Key.Left when p.View == "columns" && p.Dir != "::drives":
                var came = p.Dir; p.Up();
                p.Selection.Add(came); p.Anchor = came; break;
            case Key.Tab when panes.Count > 1: active = 1 - active; Render(); break;
            default: return;
        }
        e.Handled = true;
    }

    // MARK: Menus

    ContextMenu FolderMenu(Pane p)
    {
        var m = new ContextMenu();
        m.Items.Add(Shell.Menu("New Folder", () => NewFolder(p)));
        if (clip.Count > 0) m.Items.Add(Shell.Menu($"Paste {ToolPages.Plural(clip.Count, "thing")}", () => Paste(p.Dir)));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Open(p.Dir)));
        m.Items.Add(Shell.Menu("Open in Terminal", () => Platform.Run("wt.exe", $"-d \"{p.Dir}\"", 1000)));
        m.Items.Add(Shell.Menu("Keep in the List of Folders", () => { Folders.Pin(p.Dir, true); Shell.Rebuild(); }));
        m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(p.Dir)));
        return m;
    }

    ContextMenu ItemMenu(Pane p, Item it)
    {
        var m = new ContextMenu();
        if (!p.Selection.Contains(it.Path)) { p.Selection.Clear(); p.Selection.Add(it.Path); p.Anchor = it.Path; Selected(p); }
        List<string> Sel() => p.Selection.Contains(it.Path) ? p.Selected : new List<string> { it.Path };
        m.Items.Add(Shell.Menu("Open", () => Open(p, it)));
        if (!it.Dir) m.Items.Add(Shell.Menu("Open With…", () => Platform.Run("rundll32.exe", $"shell32.dll,OpenAs_RunDLL \"{it.Path}\"", 1000)));
        if (it.Path.EndsWith(".pdf", StringComparison.OrdinalIgnoreCase)) m.Items.Add(Shell.Menu("Edit in PDF Editor", () => { PdfEditorPage.Pending = it.Path; Shell.Go("tool:pdf"); }));
        if (it.Dir) m.Items.Add(Shell.Menu("Open in Other Pane", () => Other(it.Path)));
        m.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Reveal(it.Path)));
        if (it.Dir) m.Items.Add(Shell.Menu("Open in Terminal", () => Platform.Run("wt.exe", $"-d \"{it.Path}\"", 1000)));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Can I Delete This?", () => Advisor.Show(Shell, it.Path)));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Copy", () => Copy(Sel(), false)));
        m.Items.Add(Shell.Menu("Cut", () => Copy(Sel(), true)));
        if (it.Dir && clip.Count > 0) m.Items.Add(Shell.Menu("Paste Into", () => Paste(it.Path)));
        m.Items.Add(Shell.Menu("Duplicate", () => Duplicate(Sel())));
        m.Items.Add(Shell.Menu("Rename", () => Rename(it.Path), "F2"));
        if (Sel().Count > 1) m.Items.Add(Shell.Menu("Batch Rename", () => { RenamePage.Pending = Sel(); Shell.Go("tool:rename"); }));
        if (!it.Dir) m.Items.Add(Shell.Menu("Convert", () => { ConverterPage.Pending = Sel(); Shell.Go("tool:converter"); }));
        m.Items.Add(Shell.Menu("Compress to ZIP", () => Zip(Sel())));
        if (it.Path.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)) m.Items.Add(Shell.Menu("Extract Here", () => Unzip(it.Path)));
        m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(string.Join(Environment.NewLine, Sel()))));
        if (panes.Count > 1)
        {
            var other = panes[1 - panes.IndexOf(p)];
            m.Items.Add(Shell.Menu("Copy to Other Pane", () => Transfer(Sel(), other.Dir, false)));
            m.Items.Add(Shell.Menu("Move to Other Pane", () => Transfer(Sel(), other.Dir, true)));
        }
        if (it.Dir) m.Items.Add(Shell.Menu("Keep in the List of Folders", () => { Folders.Pin(it.Path, true); Shell.Rebuild(); }));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Move to Recycle Bin", () => Trash(Sel()), "Delete"));
        m.Items.Add(Shell.Menu("Properties", () => Props.Show(it.Path)));
        return m;
    }

    // MARK: File operations (undoable where Windows allows)

    void Copy(List<string> paths, bool cut)
    {
        clip = paths; clipCut = cut;
        var d = new DataObject();
        var sc = new StringCollection(); sc.AddRange(paths.ToArray());
        d.SetFileDropList(sc);
        d.SetData("Preferred DropEffect", new MemoryStream(BitConverter.GetBytes(cut ? 2 : 5)));
        Clipboard.SetDataObject(d, true);
        Shell.Toast($"{(cut ? "Cut" : "Copied")} {ToolPages.Plural(paths.Count, "thing")}.");
    }

    void Paste(string dir)
    {
        var files = Clipboard.ContainsFileDropList() ? Clipboard.GetFileDropList().Cast<string>().ToList() : clip;
        if (files.Count == 0) return;
        var cut = clipCut && files.SequenceEqual(clip);
        Transfer(files, dir, cut);
        if (cut) clip = new();
    }

    void Transfer(List<string> files, string dir, bool move)
    {
        Work(() =>
        {
            var done = new List<(string from, string to)>();
            foreach (var f in files)
            {
                var dest = RemoteApi.UniquePath(System.IO.Path.Combine(dir, System.IO.Path.GetFileName(f.TrimEnd('\\'))));
                if (string.Equals(System.IO.Path.GetDirectoryName(f), dir, StringComparison.OrdinalIgnoreCase) && move) continue;
                if (Directory.Exists(f)) { if (move) Directory.Move(f, dest); else FS.CopyDir(f, dest); }
                else if (move) File.Move(f, dest); else File.Copy(f, dest);
                done.Add((f, dest));
            }
            Tally.Count(move ? "files.moved" : "files.copied", done.Count);
            return done;
        }, done =>
        {
            foreach (var x in panes) x.Load();
            Shell.Toast(done.Count == 1 ? $"“{System.IO.Path.GetFileName(done[0].to)}” {(move ? "moved" : "was copied")} to {Folders.Name(dir)}." : $"{ToolPages.Plural(done.Count, "thing")} {(move ? "moved" : "were copied")} to {Folders.Name(dir)}.",
                move ? () => FileOps.MoveBack(done) : () => { foreach (var (_, to) in done) Platform.Unmake(to); Tally.Count("files.copied", -done.Count); });
        });
    }

    void Duplicate(List<string> paths)
    {
        Work(() =>
        {
            var made = new List<string>();
            foreach (var f in paths)
            {
                var dir = System.IO.Path.GetDirectoryName(f)!;
                var dest = RemoteApi.UniquePath(System.IO.Path.Combine(dir, System.IO.Path.GetFileNameWithoutExtension(f) + " copy" + System.IO.Path.GetExtension(f)));
                if (Directory.Exists(f)) FS.CopyDir(f, dest); else File.Copy(f, dest);
                made.Add(dest);
            }
            Tally.Count("files.copied", made.Count);
            return made;
        }, made => { A.Load(); Shell.Toast($"Made {ToolPages.Plural(made.Count, "copy")}.", () => { made.ForEach(Platform.Unmake); Tally.Count("files.copied", -made.Count); }); });
    }

    public void Trash(List<string> paths)
    {
        var blocked = paths.Where(p => !RemoteApi.Trashable(p) && !p.StartsWith(Places.Home, StringComparison.OrdinalIgnoreCase)).ToList();
        if (blocked.Count > 0 && !Ui.Confirm($"Move {(blocked.Count == 1 ? $"“{System.IO.Path.GetFileName(blocked[0].TrimEnd('\\'))}”" : ToolPages.Plural(blocked.Count, "thing"))} to the Recycle Bin?", $"{(blocked.Count == 1 ? "It's" : "They're")} outside your own folder, so an app may need {(blocked.Count == 1 ? "it" : "them")}. You can undo it.", "Move to Recycle Bin", "Files", danger: true)) return;
        Work(() => { foreach (var p in paths) Platform.Recycle(p); }, () =>
        {
            foreach (var x in panes) x.Load();
            Shell.Toast(paths.Count == 1 ? $"“{System.IO.Path.GetFileName(paths[0].TrimEnd('\\'))}” is in the Recycle Bin." : $"{ToolPages.Plural(paths.Count, "thing")} are in the Recycle Bin.", () => RecycleBin.PutBack(paths));
        });
    }

    void Rename(string path)
    {
        var name = Ask.Text("Rename", "New name", System.IO.Path.GetFileName(path.TrimEnd('\\')));
        if (string.IsNullOrWhiteSpace(name) || name == System.IO.Path.GetFileName(path)) return;
        var dest = System.IO.Path.Combine(System.IO.Path.GetDirectoryName(path)!, name);
        try
        {
            if (Directory.Exists(path)) Directory.Move(path, dest); else File.Move(path, dest);
            A.Load();
            if (System.IO.Path.GetFileName(path) != "New folder") Tally.Count("files.renamed");
            Shell.Toast($"Renamed to “{name}”.", () => { if (Directory.Exists(dest)) Directory.Move(dest, path); else File.Move(dest, path); A.Load(); });
        }
        catch (Exception e) { Shell.Toast(e.Message); }
    }

    public void NewFolder(Pane p)
    {
        if (p.Dir == "::drives") return;
        var dest = RemoteApi.UniquePath(System.IO.Path.Combine(p.Dir, "New folder"));
        try { Directory.CreateDirectory(dest); p.Load(); p.Selection = new(StringComparer.OrdinalIgnoreCase) { dest }; Rename(dest); }
        catch (Exception e) { Shell.Toast(e.Message); }
    }

    void Zip(List<string> paths)
    {
        Work(() =>
        {
            var dir = System.IO.Path.GetDirectoryName(paths[0])!;
            var dest = RemoteApi.UniquePath(System.IO.Path.Combine(dir, paths.Count == 1 ? System.IO.Path.GetFileNameWithoutExtension(paths[0].TrimEnd('\\')) + ".zip" : "Archive.zip"));
            using var z = ZipFile.Open(dest, ZipArchiveMode.Create);
            foreach (var p in paths)
            {
                if (Directory.Exists(p))
                    foreach (var f in Directory.EnumerateFiles(p, "*", SearchOption.AllDirectories))
                        z.CreateEntryFromFile(f, System.IO.Path.Combine(System.IO.Path.GetFileName(p.TrimEnd('\\')), System.IO.Path.GetRelativePath(p, f)));
                else z.CreateEntryFromFile(p, System.IO.Path.GetFileName(p));
            }
            return dest;
        }, dest => { A.Load(); Shell.Toast($"Made “{System.IO.Path.GetFileName(dest)}”.", () => Platform.Unmake(dest)); });
    }

    void Unzip(string zip)
    {
        Work(() =>
        {
            var dest = RemoteApi.UniquePath(System.IO.Path.Combine(System.IO.Path.GetDirectoryName(zip)!, System.IO.Path.GetFileNameWithoutExtension(zip)));
            ZipFile.ExtractToDirectory(zip, dest);
            return dest;
        }, dest => { A.Load(); Shell.Toast($"Everything inside is in “{System.IO.Path.GetFileName(dest)}”.", () => Platform.Unmake(dest)); });
    }

    public void ToggleSplit()
    {
        if (panes.Count == 1 && !Pro.Allow("Two panes")) return;
        if (panes.Count > 1) { panes.RemoveAt(1); active = 0; }
        else { var p = new Pane(); Hook(p); p.Go(A.Dir, false); panes.Add(p); active = 1; }
        Render();
    }

    // MARK: Preview

    static (string level, string color, string[] reasons) Judged(string path) => Demo.On ? ("Safe to delete", "good", new[] { "It put the printer software on this PC, and that job is done. The printer keeps working without it." }) : Advisor.Judge(path);

    UIElement Preview()
    {
        var v = new StackPanel { Margin = new Thickness(24, 12, 24, 20) };
        void Picture(UIElement e) => v.Children.Add(new Box(Part.Well, e) { Height = 164, Margin = new Thickness(0, 0, 0, 16), Padding = new Thickness(12) });
        var sel = A.Items.Where(i => A.Selection.Contains(i.Path)).ToList();
        if (sel.Count != 1)
        {
            var c = Ui.Icon("preview", 40, Look.Tertiary); c.HorizontalAlignment = HorizontalAlignment.Center; c.VerticalAlignment = VerticalAlignment.Center; Picture(c);
            v.Children.Add(Ui.T(sel.Count == 0 ? "Pick a file to see it here." : $"{sel.Count:N0} things, {Fmt.Bytes(sel.Sum(i => i.Size))}.", 13, color: Look.Secondary, wrap: true));
            return Ui.Scroller(v);
        }
        var it = sel[0]; var path = it.Path;
        var pic = new Border { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Child = Ui.FileIcon(path, it.Dir, 96) };
        if (!Demo.On) Task.Run(() => Thumbs.Get(path, 400)).ContinueWith(t => { if (t.Result != null) pic.Child = new Image { Source = t.Result, Stretch = Stretch.Uniform, MaxHeight = 140 }; }, TaskScheduler.FromCurrentSynchronizationContext());
        if (Skin.Current.OwnsFiles && A.Dir != "::drives")
        {
            var (lv, _, why) = Judged(path);
            if (Skin.Current.FilePreview(new(it, pic, $"{Advisor.Say(lv)} {string.Join(" ", why)}", lv, () => Open(A, it), () => Rename(path), () => Copy(new() { path }, false), () => Trash(new() { path }), () => ItemMenu(A, it))) is { } own) return own;
        }
        Picture(pic);
        v.Children.Add(Ui.T(it.Name, 16, FontWeights.SemiBold, wrap: true).Also(t => t.Margin = new Thickness(0, 0, 0, 8)));
        v.Children.Add(Ui.Fact("Kind", Kinds.Say(it.Kind)));
        if (it.Dir && A.Dir != "::drives" && it.Size == 0)
        {
            var size = Ui.Fact("Size", "Counting"); v.Children.Add(size);
            Task.Run(() => FS.Size(path, 100_000)).ContinueWith(t => { var at = v.Children.IndexOf(size); if (at < 0) return; v.Children.RemoveAt(at); v.Children.Insert(at, Ui.Fact("Size", Fmt.Bytes(t.Result))); }, TaskScheduler.FromCurrentSynchronizationContext());
        }
        else v.Children.Add(Ui.Fact("Size", Fmt.Bytes(it.Size)));
        if (A.Dir != "::drives") v.Children.Add(Ui.Fact("Changed", it.Modified.ToString(it.Modified.Year == Vitals.Now.Year ? "MMMM d" : "MMMM d, yyyy")));
        try { if (!it.Dir && !Demo.On) v.Children.Add(Ui.Fact("Made", File.GetCreationTime(path).ToString("MMMM d, yyyy"))); } catch { }
        if (!it.Dir && !Demo.On && RemoteApi.TypeOf(path) is "text" or "code" && it.Size < 200_000)
        {
            string text;
            try { text = string.Join("\n", File.ReadLines(path).Take(40)); } catch { text = ""; }
            v.Children.Add(new Box(Part.Code, Ui.T(text, 11, mono: true, wrap: true).Also(t => t.MaxHeight = 220)) { Margin = new Thickness(0, 12, 0, 0) });
        }
        if (A.Dir != "::drives")
        {
            var (level, _, reasons) = Judged(path);
            v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Margin = new Thickness(0, 14, 0, 14) });
            v.Children.Add(Ui.Head("Can I delete this?"));
            v.Children.Add(Ui.T($"{Advisor.Say(level)} {string.Join(" ", reasons)}", 13, wrap: true).Also(t => t.Margin = new Thickness(0, 4, 0, 14)));
            if (level != "Don't touch")
            {
                v.Children.Add(Ui.Btn("Move to Recycle Bin", () => Trash(new() { path }), primary: level is "Safe to delete" or "Probably safe").Also(b => { b.HorizontalAlignment = HorizontalAlignment.Stretch; if (b is Control c) c.HorizontalContentAlignment = HorizontalAlignment.Center; }));
                v.Children.Add(Ui.T("You can undo this.", 11, color: Look.Secondary).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(0, 8, 0, 0); }));
            }
        }
        return Ui.Scroller(v);
    }
}

/// "Can I delete this?": a plain answer from where the item lives and what it is.
public static class Advisor
{
    public static (string level, string color, string[] reasons) Judge(string path)
    {
        var p = path.ToLowerInvariant();
        var win = Environment.GetFolderPath(Environment.SpecialFolder.Windows).ToLowerInvariant();
        var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles).ToLowerInvariant();
        var pf86 = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86).ToLowerInvariant();
        var local = Places.LocalAppData.ToLowerInvariant();
        var roaming = Places.AppData.ToLowerInvariant();
        var ext = System.IO.Path.GetExtension(p);
        if (p.StartsWith(win) || p.Length <= 3 || p.Contains("\\system volume information") || p.EndsWith("pagefile.sys") || p.EndsWith("hiberfil.sys"))
            return ("Don't touch", "warn", new[] { "Windows needs this to start and run.", "Use Free Up Space or Disk Cleanup instead of deleting system files." });
        if (p.StartsWith(pf) || p.StartsWith(pf86))
            return ("Keep", "warn", new[] { "This belongs to an installed program.", "Remove the program with App Uninstaller so its leftovers go too." });
        if (p.Contains("\\temp\\") || p.StartsWith(System.IO.Path.GetTempPath().ToLowerInvariant()) || p.Contains("\\cache") || p.Contains("\\crashdumps") || p.Contains("\\inetcache"))
            return ("Safe to delete", "good", new[] { "Temporary or cache data. Apps rebuild it when they need it." });
        if (p.Contains("\\node_modules") || p.EndsWith("\\.gradle") || p.Contains("\\.nuget\\packages") || p.EndsWith("\\obj") || p.EndsWith("\\bin\\debug"))
            return ("Probably safe", "cpu", new[] { "Build output or downloaded packages. Your projects can download or rebuild it." });
        if (p.StartsWith(local) || p.StartsWith(roaming))
            return ("Check first", "net", new[] { "App data: settings, saved logins, game saves, or mail can live here.", "Only delete it if the app it belongs to is gone." });
        if (ext is ".exe" or ".msi" or ".msix" && p.StartsWith(Places.Downloads.ToLowerInvariant()))
            return ("Safe to delete", "good", new[] { "An installer in Downloads. Once the program is installed you don't need it." });
        if (p.StartsWith(Places.Home.ToLowerInvariant()))
        {
            var reasons = new List<string> { "Your own file. Only you know if you still need it." };
            try
            {
                var t = File.GetLastAccessTime(path);
                if ((DateTime.Now - t).TotalDays > 365) reasons.Add($"Not opened since {t:MMMM yyyy}.");
            }
            catch { }
            reasons.Add("It goes to the Recycle Bin first, so you can bring it back.");
            return ("Check first", "net", reasons.ToArray());
        }
        return ("Check first", "net", new[] { "Outside your user folder. Make sure no program depends on it." });
    }

    public static string Say(string level) => level switch { "Safe to delete" => "Yes.", "Probably safe" => "Probably.", "Check first" => "Look first.", _ => "No." };

    public static void Show(Shell shell, string path)
    {
        var (level, _, reasons) = Judge(path); var name = System.IO.Path.GetFileName(path.TrimEnd('\\'));
        var q = new Question { Title = $"Can I delete “{name}”?", From = "Files", Text = $"{Say(level)} {string.Join(" ", reasons)}", Rows = { new(Platform.Tilde(path)) }, Icon = level is "Don't touch" or "Keep" ? "warning" : "help" };
        if (level == "Don't touch") q.Buttons.Add(("close", "OK", true));
        else { q.Buttons.Add(("close", "Keep It", level == "Keep")); q.Buttons.Add(("go", "Move to Recycle Bin", level != "Keep")); }
        if (Ui.Answer(q) != "go") return;
        Platform.Recycle(path); shell.Toast($"“{name}” is in the Recycle Bin.", () => RecycleBin.PutBack(new() { path }));
    }
}
/// Bring items back out of the Recycle Bin (for Undo).
public static class RecycleBin
{
    /// Undo: on a thread of its own, because Windows reads the whole bin to find them, and a full one takes seconds. Files sees them come back.
    public static void PutBack(List<string> originals)
    {
        var t = new System.Threading.Thread(() => { Restore(originals); var back = originals.Where(p => File.Exists(p) || Directory.Exists(p)).ToList(); Tally.PutBack(back.Sum(p => { try { return (double)(File.Exists(p) ? new FileInfo(p).Length : FS.Size(p)); } catch { return 0; } }), back.Count); }) { IsBackground = true };
        t.SetApartmentState(System.Threading.ApartmentState.STA); t.Start();
    }

    public static void Restore(List<string> originals)
    {
        try
        {
            var t = Type.GetTypeFromProgID("Shell.Application");
            if (t == null) return;
            dynamic sh = Activator.CreateInstance(t)!;
            var bin = sh.NameSpace(10);
            var want = new HashSet<string>(originals, StringComparer.OrdinalIgnoreCase);
            foreach (var item in bin.Items())
            {
                string orig = System.IO.Path.Combine((string)bin.GetDetailsOf(item, 1), (string)item.Name);
                var match = want.FirstOrDefault(w => string.Equals(System.IO.Path.GetFileNameWithoutExtension(w), System.IO.Path.GetFileNameWithoutExtension(orig), StringComparison.OrdinalIgnoreCase)
                    && string.Equals(System.IO.Path.GetDirectoryName(w), System.IO.Path.GetDirectoryName(orig), StringComparison.OrdinalIgnoreCase));
                if (match == null) continue;
                foreach (var verb in item.Verbs())
                    if (((string)verb.Name).Replace("&", "").Contains("Restore", StringComparison.OrdinalIgnoreCase)) { verb.DoIt(); break; }
            }
        }
        catch { }
    }

    /// Deletes for good just these items from the Recycle Bin (matched by where they came from). Everything else
    /// in the bin is left alone. Returns how many it removed.
    public static int Purge(List<string> originals)
    {
        var n = 0;
        try
        {
            var t = Type.GetTypeFromProgID("Shell.Application");
            if (t == null) return 0;
            dynamic sh = Activator.CreateInstance(t)!;
            var bin = sh.NameSpace(10);
            var want = new HashSet<string>(originals, StringComparer.OrdinalIgnoreCase);
            var paths = new List<string>();
            foreach (var item in bin.Items())
            {
                string orig = System.IO.Path.Combine((string)bin.GetDetailsOf(item, 1), (string)item.Name);
                var match = want.FirstOrDefault(w => string.Equals(System.IO.Path.GetFileNameWithoutExtension(w), System.IO.Path.GetFileNameWithoutExtension(orig), StringComparison.OrdinalIgnoreCase)
                    && string.Equals(System.IO.Path.GetDirectoryName(w), System.IO.Path.GetDirectoryName(orig), StringComparison.OrdinalIgnoreCase));
                if (match != null) paths.Add((string)item.Path);
            }
            foreach (var p in paths)
            {
                // $R… holds the data, $I… the "where it came from" note: both go
                if (!p.Contains("$Recycle.Bin", StringComparison.OrdinalIgnoreCase)) continue;
                var dir = System.IO.Path.GetDirectoryName(p) ?? "";
                var name = System.IO.Path.GetFileName(p);
                try
                {
                    if (System.IO.Directory.Exists(p)) System.IO.Directory.Delete(p, true); else System.IO.File.Delete(p);
                    if (name.StartsWith("$R", StringComparison.OrdinalIgnoreCase)) System.IO.File.Delete(System.IO.Path.Combine(dir, "$I" + name[2..]));
                    n++;
                }
                catch { }
            }
        }
        catch { }
        return n;
    }
}

/// The Windows Properties sheet for a file.
public static class Props
{
    [System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern bool SHObjectProperties(IntPtr hwnd, uint type, string name, string? page);
    public static void Show(string path) { try { SHObjectProperties(IntPtr.Zero, 2, path, null); } catch { } }
}

/// A question answered with a line of text.
public static class Ask
{
    public static string? Text(string title, string prompt, string initial = "", string yes = "", bool secret = false)
    {
        var box = Ui.Field(initial); var hidden = new PasswordBox(); FrameworkElement field = secret ? hidden : box;
        box.HorizontalAlignment = HorizontalAlignment.Stretch;
        System.Windows.Automation.AutomationProperties.SetName(field, prompt);
        field.Loaded += (_, _) => field.Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.ContextIdle, () =>
        {
            field.Focus(); if (secret) return;
            var dot = initial.LastIndexOf('.');
            if (dot > 0) box.Select(0, dot); else box.SelectAll();
        });
        var q = new Question { Title = title, Icon = "help", Width = 420, Body = Ui.V(6, Ui.T(prompt, 11, color: Look.Secondary), field), Buttons = { ("no", "Cancel", false), ("yes", yes.Length > 0 ? yes : title.StartsWith("Rename") ? "Rename" : "OK", true) } };
        return Ui.Answer(q) == "yes" ? secret ? hidden.Password : box.Text : null;
    }
}

/// Space bar: the selected file, big, without opening an app. Space or Esc closes it.
public static class QuickLook
{
    public static void Show(Window owner, string path)
    {
        UIElement body; Window w = null!;
        var kind = RemoteApi.TypeOf(path);
        if (Directory.Exists(path))
        {
            var items = new DirectoryInfo(path).EnumerateFileSystemInfos().Take(200).Count();
            body = Ui.V(12, Ui.FileIcon(path, true, 128), Ui.T($"{items}{(items == 200 ? " or more" : "")} things inside", 14, color: Look.Secondary)).Also(v => { v.VerticalAlignment = VerticalAlignment.Center; v.HorizontalAlignment = HorizontalAlignment.Center; foreach (FrameworkElement k in v.Children) k.HorizontalAlignment = HorizontalAlignment.Center; });
        }
        else if (kind is "text" or "code" && new FileInfo(path).Length < 2_000_000)
        {
            string text;
            try { text = File.ReadAllText(path); } catch (Exception e) { text = e.Message; }
            var t = Ui.T(text, 13, mono: true, wrap: kind == "text"); t.TextTrimming = TextTrimming.None;
            body = new ScrollViewer { Content = t, Padding = new Thickness(20), VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = kind == "text" ? ScrollBarVisibility.Disabled : ScrollBarVisibility.Auto };
        }
        else
        {
            var img = new Image { Stretch = Stretch.Uniform, Source = Thumbs.Icon(path, 256), Margin = new Thickness(16) };
            if (kind == "image")
                try { var b = new BitmapImage(); b.BeginInit(); b.UriSource = new Uri(path); b.CacheOption = BitmapCacheOption.OnLoad; b.DecodePixelWidth = 2400; b.EndInit(); img.Source = b; }
                catch { }
            else
                Task.Run(() => Thumbs.Get(path, 1600)).ContinueWith(t => { if (t.Result != null) img.Source = t.Result; }, TaskScheduler.FromCurrentSynchronizationContext());
            body = img;
        }
        var name = System.IO.Path.GetFileName(path);
        var info = Ui.Row(Ui.T(Directory.Exists(path) ? "Folder" : $"{Kinds.Say(Pane.KindOf(path))}, {Fmt.Bytes(new FileInfo(path).Length)}", 13, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center),
            Ui.H(8, Ui.Btn("Show in File Explorer", () => Platform.Reveal(path)), Ui.Btn("Open", () => { w.Close(); Platform.Open(path); }, primary: true)));
        info.Margin = new Thickness(20, 12, 20, 16);
        var dock = new DockPanel();
        DockPanel.SetDock(info, Dock.Bottom);
        dock.Children.Add(info);
        dock.Children.Add(body);
        w = Win.Make(owner, name, Math.Min(1100, owner.ActualWidth * 0.85), Math.Min(820, owner.ActualHeight * 0.9), dock, resize: true);
        w.PreviewKeyDown += (_, e) => { if (e.Key is Key.Space or Key.Escape) { w.Close(); e.Handled = true; } };
        w.Show();
    }
}
