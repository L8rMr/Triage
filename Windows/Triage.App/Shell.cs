using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Shell;
using System.Windows.Threading;

namespace Triage.App;

/// Every tool, same ids, names, and order as on the Mac and the phones.
public sealed record ToolDef(string Id, string Title, string Symbol, string Blurb, string Category);

public static class Tools
{
    public static readonly ToolDef[] All =
    {
        new("clean", "Free Up Space", "space", "Clear what's safe", "Make room"),
        new("diskmap", "Disk Map", "diskmap", "See what's biggest", "Make room"),
        new("duplicates", "Duplicate Finder", "dupes", "The same file twice", "Make room"),
        new("forgotten", "Forgotten Files", "forgotten", "Big, and long unopened", "Make room"),
        new("uninstaller", "App Uninstaller", "uninstall", "Remove an app and its bits", "Make room"),
        new("browsers", "Browser Cleanup", "browsers", "Caches and cookies", "Make room"),
        new("startup", "Startup Items", "startup", "What opens by itself", "Speed up"),
        new("network", "Network by App", "network", "Who's using the internet", "Speed up"),
        new("ports", "Servers and Ports", "ports", "What's listening", "Speed up"),
        new("tidy", "Tidy Downloads", "tidy", "Sort them into folders", "Files and PDFs"),
        new("pdf", "PDF Editor", "pdf", "Sign, fill, and rearrange", "Files and PDFs"),
        new("converter", "Converter", "convert", "Change a file's type", "Files and PDFs"),
        new("rename", "Batch Rename", "rename", "Many names at once", "Files and PDFs"),
        new("autopilot", "Folder Autopilot", "autopilot", "Files that sort themselves", "Files and PDFs"),
        new("clipboard", "Clipboard", "clips", "Things you copied", "Files and PDFs"),
        new("diskhealth", "Drive Health", "drives", "Is the disk all right?", "This computer"),
        new("sensors", "Temperatures and Fans", "sensors", "How hot, how fast", "This computer"),
        new("history", "Health History", "history", "Days, weeks, and months", "This computer"),
        new("crashes", "Crash History", "crashes", "What quit, and when", "This computer"),
        new("privacy", "Camera and Mic", "privacy", "Who's watching or listening", "This computer"),
        new("wifi", "Wi-Fi", "wifi", "How strong it is here", "This computer"),
        new("sound", "Sound Mixer", "sound", "Volume for each app", "This computer"),
        new("overlay", "Game Overlay", "game", "Frames a second, in games", "This computer"),
        new("rewind", "Rewind", "history", "What happened, and when", "This computer"),
        new("live", "Live Connections", "network", "Who every app is talking to", "Speed up"),
        new("xray", "Process X-Ray", "preview", "See all the way through one", "Speed up"),
        new("exposure", "Exposure Map", "wifi", "What others can reach on this PC", "This computer"),
        new("stats", "Your Stats", "speedup", "What Triage has done for you", "This computer"),
        new("sweep", "Secrets Sweep", "search", "Passwords left lying around", "This computer"),
        new("guard", "Agent Guard", "lock", "What AI agents may do", "This computer"),
        new("alerts", "Alerts", "alerts", "What to tell you about", "This computer"),
    };

    public static readonly string[] Categories = { "Make room", "Speed up", "Files and PDFs", "This computer" };

    /// The Tools page: every tool, with the two pages that are also tools (Apps, Hardware) where people look for them.
    public static IEnumerable<ToolDef> In(string category) =>
        (category == "Speed up" ? new[] { new ToolDef("apps", "Apps", "apps", "What's running, and Quit", category) } : category == "This computer" ? new[] { new ToolDef("hardware", "Hardware", "hardware", "What's inside", category) } : Array.Empty<ToolDef>())
        .Concat(All.Where(t => t.Category == category));

    public static ToolDef? Find(string id) => All.FirstOrDefault(t => t.Id == id);

    public static string Route(ToolDef t) => t.Id is "clean" or "apps" or "hardware" ? t.Id : "tool:" + t.Id;

    /// Favorites (pinned tools): the same setting and default as the Mac.
    public static List<string> Favorites
    {
        get => (Store.Str("utilities.pinned") ?? "clean,tidy,clipboard,pdf").Split(',', StringSplitOptions.RemoveEmptyEntries).Where(x => Find(x) != null).ToList();
        set => Store.Set("utilities.pinned", string.Join(",", value.Distinct()));
    }

    public static void Pin(string id, bool on)
    {
        var f = Favorites;
        if (on && !f.Contains(id)) f.Add(id);
        if (!on) f.Remove(id);
        Favorites = f;
    }
}

/// The main window. The skin draws everything around the page (Skins/Shells.cs); this keeps the pages, where you've been, the
/// questions in the middle of the window, and the messages with an Undo.
public sealed class Shell : Window
{
    string route = "home";
    readonly List<string> back = new(), forward = new();
    readonly Dictionary<string, PageBase> pages = new();
    readonly Grid frame = new(), questions = new(), toasts = new();
    readonly Border edge = new();
    /// Pages that belong to the theme that's on: they leave with it.
    readonly HashSet<string> own = new();
    ShellView? view; string wearing = "";
    readonly DispatcherTimer beat;

    public string Route => route;
    public SearchBox? HeaderSearch => view?.Search;
    public ShellView? View => view;
    /// The page that's showing.
    public PageBase? Page => view?.Host.Child as PageBase;

    public Shell()
    {
        Title = "Triage";
        Width = Store.Dbl("window.w", 1200); Height = Store.Dbl("window.h", 736);
        MinWidth = 900; MinHeight = 600;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Icon = new System.Windows.Media.Imaging.BitmapImage(new Uri("pack://application:,,,/Assets/Triage.ico"));
        Caption.Listen(this); FocusVisualStyle = null;
        SizeChanged += (_, e) => { if (WindowState == WindowState.Normal && !Demo.On) { Store.Set("window.w", e.NewSize.Width); Store.Set("window.h", e.NewSize.Height); } };
        Look.Changed += Rebuild;
        Closed += (_, _) =>
        {
            Look.Changed -= Rebuild; Needs.Changed -= Pulse; beat!.Stop();
            // the pages hear about things for as long as Triage runs; what they drew needn't stay with them
            foreach (var p in pages.Values) p.Child = null;
            pages.Clear(); if (view != null) { view.Host.Child = null; frame.Children.Remove(view); }
        };
        PreviewMouseDown += (_, e) =>
        {
            if (Asking) return;
            if (e.ChangedButton == MouseButton.XButton1) { GoBack(); e.Handled = true; }
            if (e.ChangedButton == MouseButton.XButton2) { GoForward(); e.Handled = true; }
        };
        PreviewKeyDown += Keys;
        StateChanged += (_, _) => Rebuild();
        // every Image says this once when it's first drawn, and it bubbles up here: only the window's own counts
        DpiChanged += (_, e) => { if (ReferenceEquals(e.OriginalSource, this) && e.OldDpi.DpiScaleX != e.NewDpi.DpiScaleX) Dispatcher.BeginInvoke(() => { Styles.Apply(Skin.Current); Rebuild(); }); };
        Activated += (_, _) => { Monitor.Showing = true; view?.Active(true); };
        Deactivated += (_, _) => view?.Active(false);
        frame.Children.Add(questions); frame.Children.Add(toasts);
        Panel.SetZIndex(questions, 20); Panel.SetZIndex(toasts, 10);
        edge.Child = frame; Content = edge;
        route = Store.Str("pending.route") ?? "home";
        Rebuild();
        beat = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
        beat.Tick += (_, _) => Pulse();
        beat.Start();
        Needs.Changed += Pulse;
        if (!Store.Bool("tour.seen")) Dispatcher.BeginInvoke(() => Tour.Start(this), DispatcherPriority.ApplicationIdle); else Tour.News(this);
    }

    /// Takes the keyboard back from whatever has it, so the page's own keys work. (A window hands it to what had it last, unless it forgets that first.)
    public void Rest() { FocusManager.SetFocusedElement(this, null); Focus(); }

    int level = -1;
    void Pulse()
    {
        Needs.Look(this);
        view?.Beat();
        var l = BpmWord.Level(Vitals.Bpm);
        if (level >= 0 && l != level) Skin.Current.Notice("level", l, this);
        level = l;
    }

    void Keys(object s, KeyEventArgs e)
    {
        if (Asking) return;
        var ctrl = (Keyboard.Modifiers & ModifierKeys.Control) != 0;
        var alt = (Keyboard.Modifiers & ModifierKeys.Alt) != 0;
        if (alt && ctrl) return;      // AltGr types characters
        if (view?.Typed(e) == true) { e.Handled = true; return; }
        if (ctrl && e.Key == Key.F || ctrl && e.Key == Key.K) { if (HeaderSearch != null) HeaderSearch.FocusBox(); else Go("search"); e.Handled = true; }
        else if (alt && e.SystemKey == Key.Left || ctrl && e.Key == Key.OemOpenBrackets) { GoBack(); e.Handled = true; }
        else if (alt && e.SystemKey == Key.Right || ctrl && e.Key == Key.OemCloseBrackets) { GoForward(); e.Handled = true; }
        else if (ctrl && e.Key == Key.OemComma) { Go("settings"); e.Handled = true; }
        else if (ctrl && e.Key == Key.Z && CanUndo && Keyboard.FocusedElement is not TextBox && route != "tool:pdf") { Undo(); e.Handled = true; }
        else if (ctrl && e.Key == Key.B && Keyboard.FocusedElement is not TextBox) { view?.Sidebar(); e.Handled = true; }
        else if (e.Key == Key.F1) { Help.Show(this); e.Handled = true; }
        else if (ctrl && e.Key >= Key.D1 && e.Key < Key.D1 + Nav.All.Length) { Go(Nav.All[e.Key - Key.D1].Route); e.Handled = true; }
    }

    // MARK: Navigation

    /// Files goes back through its folders first, then to the page before it.
    public bool CanGoBack => Page?.CanGoBack == true || back.Count > 0;
    /// The pages behind and ahead of this one, nearest first, for the looks that list them.
    public IEnumerable<string> Behind => Enumerable.Reverse(back); public IEnumerable<string> Ahead => Enumerable.Reverse(forward);
    public bool CanGoForward => Page?.CanGoForward == true || forward.Count > 0;

    public void Go(string r)
    {
        if (r == "place:::trash") { Platform.Run("explorer.exe", "shell:RecycleBinFolder", 1000); return; }      // Windows shows its own
        if (r == route) { pages.GetValueOrDefault(PageKey(r))?.Reopen(r); return; }
        back.Add(route);
        if (back.Count > 50) back.RemoveAt(0);
        forward.Clear();
        Show(r);
    }

    public void GoBack() { if (Page?.CanGoBack == true) { Page.Back(); return; } if (back.Count == 0) return; forward.Add(route); var r = back[^1]; back.RemoveAt(back.Count - 1); Show(r); }
    public void GoForward() { if (Page?.CanGoForward == true) { Page.Forward(); return; } if (forward.Count == 0) return; back.Add(route); var r = forward[^1]; forward.RemoveAt(forward.Count - 1); Show(r); }

    /// Files moved to another folder by itself (a double click, Up): the shell's folder list follows, and the history doesn't grow.
    public void At(string r) { if (Nav.IsFiles(route)) { route = r; view?.Moved(route); } }

    static string PageKey(string r) => r.StartsWith("place:") || r.StartsWith("phone:") ? "files" : r.StartsWith("settings") ? "settings" : r;

    void Show(string r)
    {
        route = r;
        Store.Set("pending.route", r.StartsWith("tool:") || r is "home" or "heart" or "apps" or "files" or "clean" or "hardware" or "utilities" ? r : "home");
        SwapPage();
    }

    /// Only the page and the highlight change; the shell (and what you typed in search) stays.
    void SwapPage()
    {
        if (view == null) return;
        var page = PageFor(route);
        if (page.Parent is Border was && was != view.Host) was.Child = null;
        view.Host.Child = page;
        view.Moved(route);
        view.Beat();
    }

    PageBase PageFor(string r)
    {
        var k = PageKey(r);
        if (k.StartsWith("pro:")) return new LockedPage(this, k[4..]);
        if (k.StartsWith("tool:") && Pro.Locks(k[5..]) is { } locked) return new LockedPage(this, locked);
        if (!pages.TryGetValue(k, out var p))
        {
            if (Skin.Current.OwnPage(k, this) is { } mine) { own.Add(k); return pages[k] = mine; }
            p = k switch
            {
                "home" => new HomePage(this),
                "heart" => new HeartPage(this),
                "apps" => new AppsPage(this),
                "files" => new FilesPage(this),
                "clean" => new CleanPage(this),
                "hardware" => new HardwarePage(this),
                "utilities" => new ToolsHub(this),
                "search" => new SearchPage(this),
                "settings" => new SettingsPage(this),
                _ when k.StartsWith("tool:") => ToolPages.Make(k[5..], this),
                _ => new HomePage(this),
            };
            pages[k] = p;
        }
        p.Reopen(r);
        return p;
    }

    /// Everything again: another theme, mode, text size, or window state. Pages keep their own state.
    public void Rebuild()
    {
        var skin = Skin.Current; var shape = skin.Shape;
        if (wearing != skin.Id)
        {
            foreach (var k in own) if (pages.Remove(k, out var gone)) gone.Child = null;
            if (own.Contains(route)) route = "home";
            own.Clear(); wearing = skin.Id;
        }
        FontFamily = skin.Font; Foreground = Look.Text; Background = Look.Bg; edge.Effect = Ground.Effect;
        MinWidth = shape.MinWidth; MinHeight = shape.MinHeight;
        var zoom = skin.ZoomNow; frame.LayoutTransform = Math.Abs(zoom - 1) > 0.001 ? new ScaleTransform(zoom, zoom) : Transform.Identity;
        TextOptions.SetTextFormattingMode(this, skin.Formatting(VisualTreeHelper.GetDpi(this).DpiScaleX));
        TextOptions.SetTextRenderingMode(this, skin.Smooth ? TextRenderingMode.Auto : TextRenderingMode.Aliased);
        Caption.Frame(this, shape, resize: true);
        if (view != null) { view.Host.Child = null; frame.Children.Remove(view); }
        view = skin.MakeShell(this);
        frame.Children.Insert(0, view);
        SwapPage();
        // the size Windows gives a full-size window arrives after this event
        Dispatcher.BeginInvoke(() => edge.Margin = Caption.Overhang(this), DispatcherPriority.Loaded);
    }

    public static MenuItem Menu(string title, Action a, string keys = "") { var m = new MenuItem { Header = title.Replace("_", "__"), InputGestureText = keys }; m.Click += (_, _) => a(); return m; }

    // MARK: Questions, in the middle of the window

    /// A question is up: the rest of the window waits.
    public bool Asking => questions.Children.Count > 0;

    /// Shows a question and waits for the answer, like a dialog, without freezing the app.
    public string? Ask(Question q)
    {
        string? answer = null; var loop = new DispatcherFrame(); Grid? layer = null;
        var before = Keyboard.FocusedElement;
        void Done(string? a) { if (layer == null) return; answer = a; questions.Children.Remove(layer); layer = null; loop.Continue = false; }
        layer = Layer(q, Done); var outer = answering; answering = Done;
        void Gone(object? s, EventArgs e) => Done(null);
        Closed += Gone;
        try { Dispatcher.PushFrame(loop); } finally { Closed -= Gone; answering = outer; }
        before?.Focus();
        return answer;
    }

    Action<string?>? answering;
    /// Answers the question that's up, from something inside it.
    public void CloseQuestion(string a) => answering?.Invoke(a);

    Grid Layer(Question q, Action<string?> done)
    {
        var layer = new Grid { Focusable = true, FocusVisualStyle = null };
        layer.Children.Add(new Border { Background = Skin.Current.Shade });
        var d = Skin.Current.Dialog(q, done);
        layer.Children.Add(d);
        KeyboardNavigation.SetTabNavigation(layer, KeyboardNavigationMode.Cycle); KeyboardNavigation.SetControlTabNavigation(layer, KeyboardNavigationMode.Cycle); KeyboardNavigation.SetDirectionalNavigation(layer, KeyboardNavigationMode.Cycle);
        System.Windows.Automation.AutomationProperties.SetName(layer, q.Title);
        layer.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) { e.Handled = true; done(null); }
            else if (e.Key == Key.Enter && Keyboard.FocusedElement is not Press && !(Keyboard.FocusedElement is TextBox { AcceptsReturn: true }) && q.Buttons.FirstOrDefault(b => b.main).id is { } main) { e.Handled = true; done(main); }
        };
        questions.Children.Add(layer);
        if (Skin.Current.Animates) layer.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(120)));
        Dispatcher.BeginInvoke(DispatcherPriority.Input, () => { if (Ui.Find<Press>(d, p => p.Name == "MainButton") is { } b) b.Focus(); else layer.Focus(); });
        return layer;
    }

    /// A question left on screen for a picture. `null` takes it away.
    public void ShowQuestion(Question? q) { questions.Children.Clear(); if (q != null) Layer(q, _ => questions.Children.Clear()); }

    // MARK: Messages, and Undo

    Action? undo; DispatcherTimer? fade;
    public bool CanUndo => undo != null;
    /// The last thing that can be undone, from Ctrl+Z, a menu, or the message itself.
    public void Undo()
    {
        var u = undo; undo = null; toasts.Children.Clear();
        if (u == null) return;
        view?.Undone();
        try { u(); Skin.Current.Notice("undone", 0, this); } catch (Exception e) { Toast(e.Message); }
        view?.Beat();
    }

    /// "In the Recycle Bin.  Undo". Stays 10 seconds with an Undo, or while it's pointed at; Ctrl+Z works after it leaves.
    public void Toast(string message, Action? undo = null, double seconds = 0)
    {
        if (undo != null) this.undo = undo;
        toasts.Children.Clear(); fade?.Stop();
        view?.Beat();
        if (Page?.Say(message, undo != null ? "Undo" : null, undo != null ? Undo : null) == true) return;
        if (view?.Message(message, undo != null ? "Undo" : null, undo != null ? Undo : null) == true) return;
        FrameworkElement bar = null!;
        void Close() => toasts.Children.Remove(bar);
        bar = Skin.Current.Toast(message, undo != null ? "Undo" : null, undo != null ? Undo : Close, Close);
        System.Windows.Automation.AutomationProperties.SetLiveSetting(bar, System.Windows.Automation.AutomationLiveSetting.Polite);
        toasts.Children.Add(bar);
        if (Skin.Current.Animates) bar.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(120)));
        fade = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds > 0 ? seconds : undo != null ? 10 : 6) };
        fade.Tick += (_, _) => { if (bar.IsMouseOver || bar.IsKeyboardFocusWithin) return; fade!.Stop(); Close(); };
        fade.Start();
    }
}

/// Every page: built in code, kept alive between visits so scroll position and choices stay put. The skin may lay it out its own way.
public abstract class PageBase : Border
{
    public readonly Shell Shell;
    // A look change (theme, mode, accent, text size) rebuilds every page: keep each where it was scrolled to, so picking
    // themes in Settings doesn't jump back to the top after every click.
    protected PageBase(Shell shell) { Shell = shell; Look.Changed += () => { if (IsLoaded) RenderKeepingScroll(); else Child = null; }; Loaded += (_, _) => { if (Child == null) Render(); }; }

    /// Redraw in place: live updates (a phone connecting, the log growing) shouldn't throw you back to the top.
    public void RenderKeepingScroll()
    {
        var before = Scrollers(this).Select(v => v.VerticalOffset).ToList();
        Render();
        if (before.All(o => o <= 0)) return;
        // after layout, or the new scroll area has no height yet to scroll into
        Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, () =>
        {
            var now = Scrollers(this).ToList();
            for (var i = 0; i < Math.Min(now.Count, before.Count); i++) now[i].ScrollToVerticalOffset(before[i]);
        });
    }

    static IEnumerable<ScrollViewer> Scrollers(DependencyObject root)
    {
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(root); i++)
        {
            var c = VisualTreeHelper.GetChild(root, i);
            if (c is ScrollViewer sv) { yield return sv; continue; }
            foreach (var x in Scrollers(c)) yield return x;
        }
    }

    /// Called whenever the page is shown (with the full route, e.g. "settings:iphone").
    public virtual void Reopen(string route) { }

    /// Steps inside the page that the window's own arrows take first (folders in Files).
    public virtual bool CanGoBack => false;
    public virtual bool CanGoForward => false;
    public virtual void Back() { }
    public virtual void Forward() { }
    /// A message with an Undo, if the page has its own place for one. False: the window shows it.
    public virtual bool Say(string text, string? action, Action? act) => false;

    /// The page in shared pieces (Ui.*).
    protected abstract UIElement Build();

    public void Render()
    {
        try { Child = Skin.Current.Takeover(this) ?? Skin.Current.Around(this, Build()); }
        catch (Exception e)
        {
            // in the build's picture run this fails the build (windows.yml)
            if (TriageApplication.Current?.ShotsDir is string dir) try { System.IO.File.AppendAllText(System.IO.Path.Combine(dir, "errors.txt"), $"{GetType().Name} in {Skin.Current.Id}: {e}\n"); } catch { }
            Child = Skin.Current.Around(this, Ui.Scroll(Ui.Trouble("Something went wrong drawing this page.", e.Message)));
        }
    }

    /// Run work off the UI thread, then come back with the result.
    public void Work<T>(Func<T> job, Action<T> done)
    {
        System.Threading.Tasks.Task.Run(() =>
        {
            T r;
            try { r = job(); }
            catch (Exception e) { Dispatcher.BeginInvoke(() => Shell.Toast(e.Message)); return; }
            Dispatcher.BeginInvoke(() => done(r));
        });
    }

    public void Work(Action job, Action? done = null) => Work(() => { job(); return 0; }, _ => done?.Invoke());
}

