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
        catch (UnauthorizedAccessException) { err = "Windows won't let Triage look inside this folder."; }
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
            return Store.Bool("files.foldersFirst", true) && Sort == "name" ? o.OrderByDescending(i => i.Dir).ThenBy(i => 0).ToList() : o.ToList();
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

    void Hook(Pane p) => p.Changed += () => Render();

    public override void Reopen(string route)
    {
        if (route.StartsWith("phone:")) { phone = new PhonePane(Shell, route[6..]); Render(); if (route.EndsWith("!dupes")) { phone = new PhonePane(Shell, route[6..^6]); Render(); phone.Duplicates(); } }
        if (route.StartsWith("place:")) { phone = null; A.View = Store.Str("files.view") ?? A.View; var d = route[6..]; if (d == "::drives" || Directory.Exists(d)) A.Go(d); }
    }

    protected override UIElement Build()
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(232 * Look.Density) });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        if (phone != null)
        {
            g.Children.Add(new Border { Child = Sidebar(), BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0), Background = Look.Sidebar });
            (phone.Parent as Grid)?.Children.Remove(phone);
            Grid.SetColumn(phone, 1); g.Children.Add(phone);
            return g;
        }
        if (preview) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(240) });
        var side = new Border { Child = Sidebar(), BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0), Background = Look.Sidebar };
        g.Children.Add(side);
        var panesGrid = new Grid();
        for (var i = 0; i < panes.Count; i++)
        {
            panesGrid.ColumnDefinitions.Add(new ColumnDefinition());
            var v = PaneView(i);
            Grid.SetColumn(v, i);
            panesGrid.Children.Add(v);
        }
        Grid.SetColumn(panesGrid, 1);
        g.Children.Add(panesGrid);
        if (preview)
        {
            var pv = new Border { Child = Preview(), BorderBrush = Look.Stroke, BorderThickness = new Thickness(1, 0, 0, 0) };
            Grid.SetColumn(pv, 2);
            g.Children.Add(pv);
        }
        return g;
    }

    // MARK: Locations

    UIElement Sidebar()
    {
        var v = new StackPanel { Margin = new Thickness(10, 12, 10, 12) };
        void Section(string t) => v.Children.Add(Ui.T(t.ToUpperInvariant(), 10, FontWeights.SemiBold, Look.Tertiary).Also(x => x.Margin = new Thickness(10, 14, 0, 4)));
        void Row(string name, string path, string symbol, string? note = null, bool pinned = false)
        {
            var on = phone == null && string.Equals(A.Dir, path, StringComparison.OrdinalIgnoreCase);
            var r = Ui.Row(Ui.H(9, Ui.Icon(symbol, 13, Look.Accent).Also(i => i.Width = 18), Ui.T(name, 13, on ? FontWeights.SemiBold : FontWeights.Normal)),
                note != null ? Ui.T(note, 10, color: Look.Tertiary) : null);
            var b = new Border { Child = r, Padding = new Thickness(10, 6, 10, 6), CornerRadius = new CornerRadius(8), Background = on ? Look.Faint : Brushes.Transparent, Cursor = Cursors.Hand };
            b.MouseLeftButtonUp += (_, _) => { phone = null; A.Go(path); };
            b.AllowDrop = path != "::drives";
            b.Drop += (_, e) => DropInto(path, e);
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu("Open", () => { phone = null; A.Go(path); }));
            if (panes.Count > 1) m.Items.Add(Shell.Menu("Open in Other Pane", () => panes[1 - active].Go(path)));
            if (path != "::drives") m.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Open(path)));
            m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(path)));
            if (pinned) m.Items.Add(Shell.Menu("Remove from Sidebar", () => { Folders.Pin(path, false); Render(); }));
            b.ContextMenu = m;
            v.Children.Add(b);
        }
        Section("Favorites");
        foreach (var (n, p, s) in Folders.Favorites) Row(n, p, s);
        foreach (var (n, p, s) in Folders.Pinned) Row(n, p, s, pinned: true);
        var add = Ui.H(9, Ui.Icon("plus", 12, Look.Secondary).Also(i => i.Width = 18), Ui.T("Add Folder", 13, color: Look.Secondary));
        var addB = new Border { Child = add, Padding = new Thickness(10, 6, 10, 6), Cursor = Cursors.Hand, Background = Brushes.Transparent };
        addB.MouseLeftButtonUp += (_, _) => AddFolderMenu(addB);
        v.Children.Add(addB);
        var cloud = Folders.Suggestions.Where(p => p.Length > 3).ToList();
        if (cloud.Count > 0) { Section("Cloud"); foreach (var p in cloud) Row(Folders.Name(p), p, "icloud.fill"); }
        Section("Locations");
        Row("This PC", "::drives", "pc");
        foreach (var d in DriveInfo.GetDrives())
        {
            string? free = null;
            try { if (d.IsReady) free = Fmt.Bytes(d.AvailableFreeSpace) + " free"; } catch { }
            Row(Folders.Name(d.Name), d.Name, d.DriveType == DriveType.Network ? "server.rack" : "internaldrive", free);
        }
        var phones = PhoneFiles.Shared.Phones;
        if (phone != null && phones.All(p => p.Id != phone.Id)) phones.Add(new(phone.Id, "Phone", false, "off", ""));      // it just left: keep the row
        if (phones.Count > 0) Section("Phones");
        foreach (var p in phones)
        {
            var on = phone?.Id == p.Id;
            var b = new Border
            {
                Child = Ui.Row(Ui.H(9, Ui.Icon("iphone", 13, Look.Accent).Also(i => i.Width = 18), Ui.T(p.Name, 13, on ? FontWeights.SemiBold : FontWeights.Normal)), p.Sharing == "off" ? Ui.T("off", 10, color: Look.Tertiary) : null),
                Padding = new Thickness(10, 6, 10, 6), CornerRadius = new CornerRadius(8), Background = on ? Look.Faint : Brushes.Transparent, Cursor = Cursors.Hand,
            };
            b.MouseLeftButtonUp += (_, _) => { if (phone?.Id != p.Id) { phone = new PhonePane(Shell, p.Id); Render(); } };
            v.Children.Add(b);
        }
        Section("Network");
        Row("Network", @"\\", "network");
        return new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
    }

    void AddFolderMenu(FrameworkElement anchor)
    {
        var m = new ContextMenu { PlacementTarget = anchor };
        m.Items.Add(Shell.Menu("Choose a folder…", () =>
        {
            var d = new Microsoft.Win32.OpenFolderDialog { Title = "Add to sidebar", Multiselect = true };
            if (d.ShowDialog() == true) { foreach (var f in d.FolderNames) Folders.Pin(f, true); Render(); }
        }));
        m.Items.Add(Shell.Menu($"This folder ({Folders.Name(A.Dir)})", () => { Folders.Pin(A.Dir, true); Render(); }));
        foreach (var s in Folders.Suggestions.Where(s => Folders.Pinned.All(p => !string.Equals(p.path, s, StringComparison.OrdinalIgnoreCase))))
            m.Items.Add(Shell.Menu($"{Folders.Name(s)}", () => { Folders.Pin(s, true); Render(); }));
        m.IsOpen = true;
    }

    // MARK: A pane

    static readonly Col[] Cols = { new("Name", 0, "name"), new("Date Modified", 138, "date"), new("Size", 78, "size", true), new("Kind", 104, "kind") };

    UIElement PaneView(int index)
    {
        var p = panes[index];
        var isActive = index == active;
        var dock = new DockPanel();
        dock.PreviewMouseDown += (_, _) => { if (active != index) { active = index; Render(); } };

        // toolbar
        var crumbs = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        foreach (var (name, path) in Crumbs(p.Dir))
        {
            var c = Ui.T(name, 11, path == p.Dir ? FontWeights.SemiBold : FontWeights.Normal, path == p.Dir ? Look.Text : Look.Secondary);
            c.Cursor = Cursors.Hand; c.Margin = new Thickness(0, 0, 4, 0);
            var pp = path;
            c.MouseLeftButtonUp += (_, _) => p.Go(pp);
            c.AllowDrop = true; c.Drop += (_, e) => DropInto(pp, e);
            if (crumbs.Children.Count > 0) crumbs.Children.Add(Ui.T("›", 11, color: Look.Tertiary).Also(x => x.Margin = new Thickness(0, 0, 4, 0)));
            crumbs.Children.Add(c);
        }
        var filter = Ui.Field(p.Filter, "Filter", 120);
        filter.TextChanged += (_, _) => { p.Filter = filter.Text; RefreshList(index); };
        var right = Ui.H(4,
            filter,
            Ui.IconBtn("plus", () => NewFolder(p), "New folder (Ctrl+Shift+N)"),
            Ui.IconBtn(NextView(p.View) switch { "icons" => "square.grid.2x2", "columns" => "rectangle.split.3x1", _ => "list.bullet" },
                () => { if (NextView(p.View) != "list" && !Pro.Allow("Icon and column views")) return; p.View = NextView(p.View); Store.Set("files.view", p.View); Render(); }, "Show as " + NextView(p.View)),
            Ui.IconBtn("eye", () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); foreach (var x in panes) x.Load(); }, Store.Bool("files.hidden") ? "Hide hidden files" : "Show hidden files"),
            Ui.IconBtn("rectangle.split.2x1", ToggleSplit, panes.Count > 1 ? "One pane" : "Two panes"),
            Ui.IconBtn("photo.on.rectangle", () => { preview = !preview; Store.Set("files.preview", preview); Render(); }, "Preview"));
        var nav = Ui.H(2,
            Ui.IconBtn("chevron.left", p.GoBack, "Back").Also(b => b.IsEnabled = p.Back.Count > 0),
            Ui.IconBtn("chevron.right", p.GoForward, "Forward").Also(b => b.IsEnabled = p.Forward.Count > 0),
            Ui.IconBtn("arrow.up", p.Up, "Enclosing folder (Backspace)"));
        // top: arrows, the folder's name, tools · below: the path, every part clickable
        var bar = new DockPanel { Margin = new Thickness(12, 10, 12, 2) };
        DockPanel.SetDock(nav, Dock.Left); bar.Children.Add(nav);
        DockPanel.SetDock(right, Dock.Right); bar.Children.Add(right);
        bar.Children.Add(Ui.T(Folders.Name(p.Dir), 15, FontWeights.SemiBold).Also(t => { t.Margin = new Thickness(8, 0, 8, 0); t.VerticalAlignment = VerticalAlignment.Center; }));
        DockPanel.SetDock(bar, Dock.Top);
        dock.Children.Add(bar);
        var pathBar = new ScrollViewer { Content = crumbs, HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Margin = new Thickness(20, 0, 12, 8) };
        pathBar.Loaded += (_, _) => pathBar.ScrollToRightEnd();
        DockPanel.SetDock(pathBar, Dock.Top);
        dock.Children.Add(pathBar);

        var status = Ui.T(Status(p), 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(14, 4, 14, 8));
        DockPanel.SetDock(status, Dock.Bottom);
        dock.Children.Add(status);

        var host = new Border { Child = Listing(index) };
        listHosts[index] = host;
        var body = new Border
        {
            Child = host, Margin = new Thickness(10, 0, 10, 0), CornerRadius = new CornerRadius(Math.Min(12, Look.Radius)),
            BorderBrush = isActive && panes.Count > 1 ? Look.Accent : Look.Stroke, BorderThickness = new Thickness(1), Background = Look.Card,
            AllowDrop = true, Focusable = true,
        };
        body.Drop += (_, e) => DropInto(p.Dir, e);
        body.KeyDown += (_, e) => Keys(p, e);
        body.MouseLeftButtonDown += (_, e) => { if (e.OriginalSource == body || e.OriginalSource is ScrollViewer) { p.Selection.Clear(); Render(); } body.Focus(); };
        body.ContextMenu = FolderMenu(p);
        dock.Children.Add(body);
        if (isActive) Dispatcher.BeginInvoke(() => body.Focus(), System.Windows.Threading.DispatcherPriority.Input);
        return dock;
    }

    readonly Dictionary<int, Border> listHosts = new();
    void RefreshList(int i) { if (listHosts.TryGetValue(i, out var h)) h.Child = Listing(i); }

    static string Status(Pane p)
    {
        if (p.Loading && p.Items.Count == 0) return "Loading…";
        var sel = p.Items.Where(i => p.Selection.Contains(i.Path)).ToList();
        var free = "";
        try { if (p.Dir != "::drives") { var d = new DriveInfo(System.IO.Path.GetPathRoot(p.Dir)!); free = $" · {Fmt.Bytes(d.AvailableFreeSpace)} free"; } } catch { }
        return sel.Count > 0 ? $"{sel.Count} of {p.Items.Count} selected · {Fmt.Bytes(sel.Sum(i => i.Size))}{free}" : $"{p.Items.Count} items{free}";
    }

    static List<(string, string)> Crumbs(string dir)
    {
        var l = new List<(string, string)> { ("This PC", "::drives") };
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
        if (p.Error != null)
            return Ui.V(10, Ui.Icon("lock", 26, Look.Secondary), Ui.T(p.Error, 13, color: Look.Secondary, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center),
                Ui.Btn("Try Again", p.Load, primary: true)).Also(s => { s.VerticalAlignment = VerticalAlignment.Center; s.HorizontalAlignment = HorizontalAlignment.Center; s.Margin = new Thickness(30); });
        var shown = p.Shown;
        if (p.View == "columns") return Columns(p, shown);
        if (shown.Count == 0 && !p.Loading)
            return Ui.V(8, Ui.T(p.Filter.Length > 0 ? "Nothing matches" : "This folder is empty", 14, color: Look.Secondary),
                p.Filter.Length > 0 ? (UIElement)Ui.Btn("Clear filter", () => { p.Filter = ""; Render(); }, small: true) : new Border())
                .Also(s => { s.VerticalAlignment = VerticalAlignment.Center; s.HorizontalAlignment = HorizontalAlignment.Center; });
        if (p.View == "icons")
        {
            var w = new WrapPanel { Margin = new Thickness(8) };
            foreach (var it in shown.Take(1500)) w.Children.Add(IconCell(p, it, shown));
            return new ScrollViewer { Content = w, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        }
        var list = new StackPanel();
        // virtualize by hand for huge folders: draw the first 2,000
        foreach (var it in shown.Take(2000))
        {
            var item = it;
            var row = Table.Row(Cols, new UIElement?[]
            {
                Ui.H(8, new System.Windows.Controls.Image { Source = Thumbs.Icon(it.Path, 32), Width = 18, Height = 18 },
                    Ui.T(it.Name, 13, color: it.Hidden ? Look.Secondary : null)),
                Ui.T(p.Dir == "::drives" ? "" : it.Modified.ToString("g"), 12, color: Look.Secondary),
                Ui.T(it.Dir && p.Dir != "::drives" ? "--" : Fmt.Bytes(it.Size), 12, color: Look.Secondary, mono: true),
                Ui.T(it.Kind, 12, color: Look.Secondary),
            }, p.Selection.Contains(it.Path), () => Select(p, item, shown), () => Open(p, item));
            Drag(row, p, item);
            row.ContextMenu = ItemMenu(p, item);
            list.Children.Add(row);
        }
        if (shown.Count > 2000) list.Children.Add(Ui.T($"…and {shown.Count - 2000:N0} more. Filter to narrow it down.", 11, color: Look.Tertiary).Also(t => t.Margin = new Thickness(10)));
        var dock = new DockPanel();
        var header = Table.Header(Cols, p.Sort, p.Asc, k => { if (p.Sort == k) p.Asc = !p.Asc; else { p.Sort = k; p.Asc = k is "name" or "kind"; } Render(); });
        DockPanel.SetDock(header, Dock.Top);
        dock.Children.Add(header);
        dock.Children.Add(new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Padding = new Thickness(4) });
        return dock;
    }

    static string NextView(string v) => v switch { "list" => "icons", "icons" => "columns", _ => "list" };

    // MARK: Columns (like Finder's column view)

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
            if (it.Dir) { var chev = Ui.Icon("chevron.right", 9, sel ? Look.Text : Look.Tertiary); DockPanel.SetDock(chev, Dock.Right); line.Children.Add(chev); }
            line.Children.Add(Ui.H(7, new System.Windows.Controls.Image { Source = Thumbs.Icon(it.Path, 32), Width = 16, Height = 16 },
                Ui.T(it.Name, 12.5, color: it.Hidden ? Look.Secondary : null).Also(t => t.TextTrimming = TextTrimming.CharacterEllipsis)));
            var b = new Border
            {
                Child = line, Padding = new Thickness(8, 4, 8, 4), CornerRadius = new CornerRadius(6), Cursor = Cursors.Hand,
                Background = sel ? (current ? Look.Selection : Look.Faint) : Brushes.Transparent,
            };
            b.MouseLeftButtonDown += (_, e) =>
            {
                if (e.ClickCount == 2 && !item.Dir) { Open(p, item); return; }
                if (item.Dir) { p.Go(item.Path); return; }
                if (!current) { p.Go(dir); p.Selection.Add(item.Path); p.Anchor = item.Path; return; }
                Select(p, item, shown);
            };
            Drag(b, p, item);
            b.ContextMenu = ItemMenu(p, item);
            if (item.Dir) { b.AllowDrop = true; b.Drop += (_, e) => DropInto(item.Path, e); }
            if (inChain || (current && sel && openRow == null)) openRow = b;
            list.Children.Add(b);
        }
        if (items.Count == 0) list.Children.Add(Ui.T("Empty", 12, color: Look.Tertiary).Also(t => t.Margin = new Thickness(10)));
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

    /// Date last modified, short: "Today 2:40 PM", "Dec 3", "3/3/25".
    static string Short(DateTime d)
    {
        if (d.Date == DateTime.Today) return "Today " + d.ToString("t");
        if (d.Date == DateTime.Today.AddDays(-1)) return "Yesterday";
        return d.Year == DateTime.Today.Year ? d.ToString("MMM d") : d.ToString("d");
    }

    UIElement IconCell(Pane p, Item it, List<Item> shown)
    {
        var sel = p.Selection.Contains(it.Path);
        var img = new System.Windows.Controls.Image { Width = 64, Height = 64, Source = Thumbs.Icon(it.Path, 64) };
        if (!it.Dir && RemoteApi.TypeOf(it.Path) is "image" or "video" or "pdf")
            Task.Run(() => Thumbs.Get(it.Path, 128)).ContinueWith(t => { if (t.Result != null) img.Source = t.Result; }, TaskScheduler.FromCurrentSynchronizationContext());
        var b = new Border
        {
            Width = 104, Height = 128, Margin = new Thickness(4), CornerRadius = new CornerRadius(10), Padding = new Thickness(4),
            Background = sel ? Look.Selection : Brushes.Transparent,
            Child = Ui.V(4, img, Ui.T(it.Name, 11, wrap: true).Also(t => { t.TextAlignment = TextAlignment.Center; t.MaxHeight = 30; t.TextTrimming = TextTrimming.CharacterEllipsis; }),
                Ui.T(p.Dir == "::drives" ? "" : Short(it.Modified), 10, color: Look.Tertiary).Also(t => t.TextAlignment = TextAlignment.Center)),
            ToolTip = p.Dir == "::drives" ? null : "Modified " + it.Modified.ToString("f"),
        };
        b.MouseLeftButtonDown += (_, e) => { if (e.ClickCount == 2) Open(p, it); else Select(p, it, shown); };
        Drag(b, p, it);
        b.ContextMenu = ItemMenu(p, it);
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
        Render();
    }

    void Open(Pane p, Item it)
    {
        if (it.Dir) p.Go(it.Path);
        else if (it.Path.EndsWith(".pdf", StringComparison.OrdinalIgnoreCase) && Store.Bool("files.pdfInTriage")) { PdfEditorPage.Pending = it.Path; Shell.Go("tool:pdf"); }
        else Platform.Open(it.Path);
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
            case Key.A when ctrl: foreach (var i in p.Shown) p.Selection.Add(i.Path); Render(); break;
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
                p.Selection.Add(shown[idx].Path); p.Anchor = shown[idx].Path; Render(); break;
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
        if (clip.Count > 0) m.Items.Add(Shell.Menu($"Paste {clip.Count} item{(clip.Count == 1 ? "" : "s")}", () => Paste(p.Dir)));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Open in Explorer", () => Platform.Open(p.Dir)));
        m.Items.Add(Shell.Menu("Open in Terminal", () => Platform.Run("wt.exe", $"-d \"{p.Dir}\"", 1000)));
        m.Items.Add(Shell.Menu("Add to Sidebar", () => { Folders.Pin(p.Dir, true); Render(); }));
        m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(p.Dir)));
        return m;
    }

    ContextMenu ItemMenu(Pane p, Item it)
    {
        var m = new ContextMenu();
        m.Opened += (_, _) => { if (!p.Selection.Contains(it.Path)) { p.Selection.Clear(); p.Selection.Add(it.Path); p.Anchor = it.Path; } };
        List<string> Sel() => p.Selection.Contains(it.Path) ? p.Selected : new List<string> { it.Path };
        m.Items.Add(Shell.Menu("Open", () => Open(p, it)));
        if (!it.Dir) m.Items.Add(Shell.Menu("Open With…", () => Platform.Run("rundll32.exe", $"shell32.dll,OpenAs_RunDLL \"{it.Path}\"", 1000)));
        if (it.Path.EndsWith(".pdf", StringComparison.OrdinalIgnoreCase)) m.Items.Add(Shell.Menu("Edit in PDF Editor", () => { PdfEditorPage.Pending = it.Path; Shell.Go("tool:pdf"); }));
        if (it.Dir && panes.Count > 1) m.Items.Add(Shell.Menu("Open in Other Pane", () => panes[1 - panes.IndexOf(p)].Go(it.Path)));
        m.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Reveal(it.Path)));
        if (it.Dir) m.Items.Add(Shell.Menu("Open in Terminal", () => Platform.Run("wt.exe", $"-d \"{it.Path}\"", 1000)));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Can I Delete This?", () => Advisor.Show(Shell, it.Path)));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Copy", () => Copy(Sel(), false)));
        m.Items.Add(Shell.Menu("Cut", () => Copy(Sel(), true)));
        if (it.Dir && clip.Count > 0) m.Items.Add(Shell.Menu("Paste Into", () => Paste(it.Path)));
        m.Items.Add(Shell.Menu("Duplicate", () => Duplicate(Sel())));
        m.Items.Add(Shell.Menu("Rename", () => Rename(it.Path)));
        m.Items.Add(Shell.Menu("Compress to ZIP", () => Zip(Sel())));
        if (it.Path.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)) m.Items.Add(Shell.Menu("Extract Here", () => Unzip(it.Path)));
        m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(string.Join(Environment.NewLine, Sel()))));
        if (panes.Count > 1)
        {
            var other = panes[1 - panes.IndexOf(p)];
            m.Items.Add(Shell.Menu("Copy to Other Pane", () => Transfer(Sel(), other.Dir, false)));
            m.Items.Add(Shell.Menu("Move to Other Pane", () => Transfer(Sel(), other.Dir, true)));
        }
        if (it.Dir) m.Items.Add(Shell.Menu("Add to Sidebar", () => { Folders.Pin(it.Path, true); Render(); }));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Move to Recycle Bin", () => Trash(Sel())));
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
        Shell.Toast($"{(cut ? "Cut" : "Copied")} {paths.Count} item{(paths.Count == 1 ? "" : "s")}");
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
            return done;
        }, done =>
        {
            foreach (var x in panes) x.Load();
            Shell.Toast($"{(move ? "Moved" : "Copied")} {done.Count} item{(done.Count == 1 ? "" : "s")} to {Folders.Name(dir)}",
                move ? () => FileOps.MoveBack(done) : () => { foreach (var (_, to) in done) Platform.Recycle(to); });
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
            return made;
        }, made => { A.Load(); Shell.Toast($"Duplicated {made.Count} item{(made.Count == 1 ? "" : "s")}", () => made.ForEach(Platform.Recycle)); });
    }

    void Trash(List<string> paths)
    {
        var blocked = paths.Where(p => !RemoteApi.Trashable(p) && !p.StartsWith(Places.Home, StringComparison.OrdinalIgnoreCase)).ToList();
        if (blocked.Count > 0 && MessageBox.Show($"{blocked.Count} of these are outside your user folder. Move them to the Recycle Bin anyway?", "Triage", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;
        Work(() => { foreach (var p in paths) Platform.Recycle(p); }, () =>
        {
            foreach (var x in panes) x.Load();
            Shell.Toast($"Moved {paths.Count} item{(paths.Count == 1 ? "" : "s")} to the Recycle Bin", () => RecycleBin.Restore(paths));
        });
    }

    void Rename(string path)
    {
        var name = Ask.Text("Rename", "New name:", System.IO.Path.GetFileName(path.TrimEnd('\\')));
        if (string.IsNullOrWhiteSpace(name) || name == System.IO.Path.GetFileName(path)) return;
        var dest = System.IO.Path.Combine(System.IO.Path.GetDirectoryName(path)!, name);
        try
        {
            if (Directory.Exists(path)) Directory.Move(path, dest); else File.Move(path, dest);
            A.Load();
            Shell.Toast($"Renamed to {name}", () => { if (Directory.Exists(dest)) Directory.Move(dest, path); else File.Move(dest, path); A.Load(); });
        }
        catch (Exception e) { Shell.Toast(e.Message); }
    }

    void NewFolder(Pane p)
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
        }, dest => { A.Load(); Shell.Toast($"Made {System.IO.Path.GetFileName(dest)}", () => Platform.Recycle(dest)); });
    }

    void Unzip(string zip)
    {
        Work(() =>
        {
            var dest = RemoteApi.UniquePath(System.IO.Path.Combine(System.IO.Path.GetDirectoryName(zip)!, System.IO.Path.GetFileNameWithoutExtension(zip)));
            ZipFile.ExtractToDirectory(zip, dest);
            return dest;
        }, dest => { A.Load(); Shell.Toast($"Extracted to {System.IO.Path.GetFileName(dest)}", () => Platform.Recycle(dest)); });
    }

    void ToggleSplit()
    {
        if (panes.Count == 1 && !Pro.Allow("Two panes")) return;
        if (panes.Count > 1) { panes.RemoveAt(1); active = 0; }
        else { var p = new Pane(); Hook(p); p.Go(A.Dir, false); panes.Add(p); active = 1; }
        Render();
    }

    // MARK: Preview

    UIElement Preview()
    {
        var sel = A.Selected;
        if (sel.Count != 1)
            return Ui.V(6, Ui.Icon("photo.on.rectangle", 26, Look.Tertiary), Ui.T(sel.Count == 0 ? "Select a file to preview it" : $"{sel.Count} items · {Fmt.Bytes(A.Items.Where(i => A.Selection.Contains(i.Path)).Sum(i => i.Size))}", 12, color: Look.Secondary))
                .Also(s => { s.VerticalAlignment = VerticalAlignment.Center; s.HorizontalAlignment = HorizontalAlignment.Center; });
        var path = sel[0];
        var it = A.Items.First(i => i.Path == path);
        var img = new System.Windows.Controls.Image { MaxHeight = 200, Stretch = Stretch.Uniform, Source = Thumbs.Icon(path, 96) };
        Task.Run(() => Thumbs.Get(path, 400)).ContinueWith(t => { if (t.Result != null) img.Source = t.Result; }, TaskScheduler.FromCurrentSynchronizationContext());
        var info = new StackPanel();
        void Row(string k, string v) => info.Children.Add(Ui.Row(Ui.T(k, 11, color: Look.Secondary), Ui.T(v, 11)).Also(r => r.Margin = new Thickness(0, 2, 0, 2)));
        Row("Kind", it.Kind);
        if (!it.Dir) Row("Size", Fmt.Bytes(it.Size));
        if (A.Dir != "::drives") Row("Modified", it.Modified.ToString("g"));
        try { if (!it.Dir) Row("Created", File.GetCreationTime(path).ToString("g")); } catch { }
        var v = Ui.V(10, img, Ui.T(it.Name, 14, FontWeights.SemiBold, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center), info);
        if (!it.Dir && RemoteApi.TypeOf(path) is "text" or "code" && it.Size < 200_000)
        {
            string text;
            try { text = string.Join("\n", File.ReadLines(path).Take(40)); } catch { text = ""; }
            v.Children.Add(new Border { Background = Look.Faint, CornerRadius = new CornerRadius(8), Padding = new Thickness(8), Child = Ui.T(text, 10, mono: true, wrap: true).Also(t => t.MaxHeight = 260) });
        }
        if (it.Dir)
        {
            var size = Ui.T("Size: counting…", 11, color: Look.Secondary);
            Task.Run(() => FS.Size(path, 100_000)).ContinueWith(t => size.Text = "Size: " + Fmt.Bytes(t.Result), TaskScheduler.FromCurrentSynchronizationContext());
            v.Children.Add(size);
        }
        v.Children.Add(Ui.H(6, Ui.Btn("Open", () => Open(A, it), primary: true, small: true), Ui.Btn("Can I delete it?", () => Advisor.Show(Shell, path), small: true)));
        return new ScrollViewer { Content = v, Padding = new Thickness(16), VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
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

    public static void Show(Shell shell, string path)
    {
        var (level, color, reasons) = Judge(path);
        var v = Ui.V(10, Ui.T(System.IO.Path.GetFileName(path.TrimEnd('\\')), 16, FontWeights.Bold), Ui.T(Platform.Tilde(path), 11, color: Look.Secondary, wrap: true),
            Ui.Pill(level, Look.Of(color), Brushes.White).Also(p => p.HorizontalAlignment = HorizontalAlignment.Left));
        foreach (var r in reasons) v.Children.Add(Ui.H(8, Ui.T("•", 12, color: Look.Secondary), Ui.T(r, 12, wrap: true).Also(t => t.MaxWidth = 380)));
        var w = new Window { Owner = shell, Title = "Can I delete this?", Width = 440, SizeToContent = SizeToContent.Height, WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg, ResizeMode = ResizeMode.NoResize };
        v.Children.Add(Ui.H(8, Ui.Btn("Move to Recycle Bin", () => { Platform.Recycle(path); w.Close(); shell.Toast("Moved to the Recycle Bin", () => RecycleBin.Restore(new() { path })); }, primary: level != "Don't touch"), Ui.Btn("Close", w.Close)));
        w.Content = new Border { Padding = new Thickness(22), Child = v };
        w.ShowDialog();
    }
}

/// Bring items back out of the Recycle Bin (for Undo).
public static class RecycleBin
{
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

/// A one-line question box.
public static class Ask
{
    public static string? Text(string title, string prompt, string initial = "", Window? owner = null)
    {
        var w = new Window
        {
            Title = title, Width = 420, SizeToContent = SizeToContent.Height, WindowStartupLocation = WindowStartupLocation.CenterOwner, ResizeMode = ResizeMode.NoResize,
            Background = Look.Bg, Owner = owner ?? TriageApplication.Current.Main,
        };
        var box = Ui.Field(initial);
        string? result = null;
        void Ok() { result = box.Text; w.Close(); }
        box.KeyDown += (_, e) => { if (e.Key == Key.Enter) Ok(); if (e.Key == Key.Escape) w.Close(); };
        var v = Ui.V(10, Ui.T(prompt, 13), box, Ui.H(8, Ui.Btn("OK", Ok, primary: true), Ui.Btn("Cancel", w.Close)).Also(h => h.HorizontalAlignment = HorizontalAlignment.Right));
        w.Content = new Border { Padding = new Thickness(18), Child = v };
        w.Loaded += (_, _) =>
        {
            box.Focus();
            var dot = initial.LastIndexOf('.');
            if (dot > 0) box.Select(0, dot); else box.SelectAll();
        };
        w.ShowDialog();
        return result;
    }
}

/// Space bar: a big preview of the selected file without opening an app (like the Mac's Quick Look). Space or Esc closes it.
public static class QuickLook
{
    public static void Show(Window owner, string path)
    {
        var w = new Window
        {
            Owner = owner, Title = System.IO.Path.GetFileName(path), Width = Math.Min(1100, owner.ActualWidth * 0.85), Height = Math.Min(820, owner.ActualHeight * 0.9),
            WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg, ShowInTaskbar = false,
        };
        UIElement body;
        var kind = RemoteApi.TypeOf(path);
        if (Directory.Exists(path))
        {
            var items = new DirectoryInfo(path).EnumerateFileSystemInfos().Take(200).ToList();
            body = Ui.V(10, new Image { Source = Thumbs.Icon(path, 256), Height = 128 }, Ui.T($"{items.Count}{(items.Count == 200 ? "+" : "")} items", 14, color: Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center))
                .Also(v => { v.VerticalAlignment = VerticalAlignment.Center; v.HorizontalAlignment = HorizontalAlignment.Center; });
        }
        else if (kind is "text" or "code" && new FileInfo(path).Length < 2_000_000)
        {
            string text;
            try { text = File.ReadAllText(path); } catch (Exception e) { text = e.Message; }
            body = new TextBox { Text = text, IsReadOnly = true, FontFamily = Look.Mono, FontSize = 13, Background = Look.Card, Foreground = Look.Text, BorderThickness = new Thickness(0), Padding = new Thickness(14),
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, TextWrapping = kind == "text" ? TextWrapping.Wrap : TextWrapping.NoWrap };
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
        var info = Ui.Row(Ui.V(1, Ui.T(System.IO.Path.GetFileName(path), 14, FontWeights.SemiBold), Ui.T(Directory.Exists(path) ? "Folder" : $"{Pane.KindOf(path)} · {Fmt.Bytes(new FileInfo(path).Length)}", 11, color: Look.Secondary)),
            Ui.H(8, Ui.Btn("Open", () => { w.Close(); Platform.Open(path); }, primary: true, small: true), Ui.Btn("Show in Explorer", () => Platform.Reveal(path), small: true)));
        info.Margin = new Thickness(16, 10, 16, 10);
        var dock = new DockPanel();
        DockPanel.SetDock(info, Dock.Bottom);
        dock.Children.Add(info);
        dock.Children.Add(body);
        w.Content = dock;
        w.PreviewKeyDown += (_, e) => { if (e.Key is Key.Space or Key.Escape) { w.Close(); e.Handled = true; } };
        w.Show();
    }
}
