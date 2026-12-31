using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

public sealed record TourStep(string Route, string Symbol, string Title, string Body, string? Tip = null, Action<Shell>? Action = null);

/// The welcome tour: a card floats over the real pages and walks through them.
public static class Tour
{
    public static readonly TourStep[] Quick =
    {
        new("home", "home", "Welcome to Triage", "Home says how this PC is, in one sentence. Under it are the four things people do most, and the readings.", "The small mark on each line is where Triage speaks up."),
        new("heart", "heart", "This PC has a heart", "One heart rate, made from the processor, memory, heat, storage, and battery. A calm PC has a slow beat. A hard-working one beats faster, and Heart says why.", "The line beats on every page. Press it to come here."),
        new("files", "files", "Files", "Your folders, cloud drives, and disks, with previews, a filter, and two panes when you need them.", "Pick any file, and Preview answers “Can I delete this?”"),
        new("clean", "space", "Free Up Space", "What could go, biggest first, and nothing leaves until you press the button. Your own files go to the Recycle Bin, with Undo."),
        new("apps", "apps", "Apps", "Everything running, counted under the app it belongs to, so a browser's 30 processes show up as one.", "Click one to see what's inside it."),
        new("utilities", "tools", "Tools", $"{Tools.All.Length} tools in four groups: Make room, Speed up, Files and PDFs, and This computer.", "Right-click one to pin it, so it's always one click away."),
        new("home", "search", "Say what you want done", "The search box finds files (“pdfs from last week”), does math, converts money (“100 usd to eur”), and does things for you (“quit chrome”, “wifi off”).", "Ctrl+K from any page. Alt+Space from any app."),
        new("settings:iphone", "phone", $"Your {Phone.Word}, too", $"Triage on your {Phone.Word} sees this PC from the couch or from anywhere: how it is, its files, its apps, and its screen. It can also buzz you when an AI is waiting for your answer.", "It's off until you turn it on here."),
        new("settings:appearance", "appearance", "Make it yours", $"{Words(AppTheme.All.Length)} themes, from about 1970 to now. Each one changes everything, down to the buttons.", "Type “theme ulm” in the search box to switch at once."),
        new("home", "help", "That's all of it", "Back and forward work as they do in a browser. The mark in the tray shows how this PC is, even with this window closed.", "Help is at the top of every page, and it can play this again."),
    };
    public static string Words(int n) => n switch { 10 => "Ten", 11 => "Eleven", 12 => "Twelve", 13 => "Thirteen", 14 => "Fourteen", 15 => "Fifteen", 16 => "Sixteen", _ => n.ToString() };

    static Window? card;

    /// A card for each thing that's new, over its own page.
    public static TourStep[] New(IEnumerable<GuideEntry> list) => list.Select(e => new TourStep(e.Opens ? e.Place! : "home", Help.Sign(e), Triage.Guide.Words(e.Title), Triage.Guide.Words(e.What), Triage.Guide.Steps(e))).ToArray();

    /// Once after an update: what's new, and a way to see it. In the tour's own card, so it fits every theme.
    public static void News(Shell shell)
    {
        var wait = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
        wait.Tick += (_, _) =>
        {
            wait.Stop(); if (card != null || !shell.IsVisible) return;
            var list = Help.Fresh; if (list.Count == 0) return;
            Start(shell, New(list), new("", "add", list.Count == 1 ? "One new thing in Triage" : $"{list.Count} new things in Triage", Triage.Guide.Names(list) + ".", "They're in Help too (F1)."));
        };
        wait.Start();
    }

    /// `offer`: a card first, with Show Me and Not Now, before going anywhere.
    public static void Start(Shell shell, TourStep[]? steps = null, TourStep? offer = null)
    {
        card?.Close();
        var Quick = steps is { Length: > 0 } ? steps : Tour.Quick;
        var i = 0;
        var w = new Window { Owner = shell, WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ShowInTaskbar = false, SizeToContent = SizeToContent.WidthAndHeight, ResizeMode = ResizeMode.NoResize, Title = "Tour" };
        card = w;
        void Place() { var h = w.ActualHeight > 0 ? w.ActualHeight : 260; w.Left = shell.Left + shell.ActualWidth - w.ActualWidth - 16; w.Top = shell.Top + shell.ActualHeight - h - 16; }
        void Draw()
        {
            var s = offer ?? Quick[i]; var last = i == Quick.Length - 1;
            var buttons = offer != null ? Ui.H(8, Ui.Btn("Not Now", Done), Ui.Btn("Show Me", () => { offer = null; Show(); }, primary: true)) : Ui.H(8, last ? null! : Ui.Link("Skip", Done), i > 0 ? Ui.Btn("Back", () => { i--; Show(); }) : null!, Ui.Btn(last ? "Done" : "Next", () => { if (last) Done(); else { i++; Show(); } }, primary: true));
            var v = Ui.V(10, Ui.H(12, Ui.Icon(s.Symbol, 20, Look.Accent), Ui.Head(s.Title)), Ui.T(s.Body, 13, wrap: true), s.Tip != null ? Ui.T(s.Tip, 13, color: Look.Secondary, wrap: true) : null!, Ui.Row(Ui.T(offer != null ? "" : $"{i + 1} of {Quick.Length}", 11, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center), buttons).Also(r => r.Margin = new Thickness(0, 8, 0, 0)));
            v.Width = 380; v.Margin = new Thickness(20);
            w.FontFamily = Look.Font; w.Foreground = Look.Text; w.Content = Skin.Current.PanelFrame(v); w.UpdateLayout(); Place();
        }
        void Show() { var s = Quick[i]; shell.Go(s.Route); s.Action?.Invoke(shell); Draw(); }
        void Done() { Store.Set("tour.seen", true); w.Close(); }
        Help.Read();
        void Moved(object? s, EventArgs e) { if (w.IsLoaded) Place(); }
        w.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) Done(); };
        shell.LocationChanged += Moved; Look.Changed += Draw;
        w.Closed += (_, _) => { shell.LocationChanged -= Moved; Look.Changed -= Draw; if (card == w) card = null; };
        w.ShowActivated = offer == null;        // news doesn't take the keyboard from what you're doing
        w.Show();
        if (offer != null) Draw(); else Show();
    }
}

/// Help: what's new, everything Triage can do with the way to it (Themes/guide.json), what to type in search, and the tours.
public static class Help
{
    static Triage.Guide? guide;
    public static Triage.Guide Guide => guide ??= Read(Kit.Open("guide.json"));
    static Triage.Guide Read(System.IO.Stream? s) { using (s) return new(s); }

    static string Version => typeof(Help).Assembly.GetName().Version?.ToString(3) ?? "0.0.0";
    /// What you haven't seen yet.
    public static List<GuideEntry> Fresh => Guide.NewSince(Store.Str("guide.seen") ?? Triage.Guide.Before, Version);
    static List<GuideEntry> Lately => Guide.NewSince("1.1.19", Version);
    public static void Read() { if (Store.Str("guide.seen") is not { } s || Triage.Guide.After(Version, s)) Store.Set("guide.seen", Version); }

    /// An entry's picture: its tool's, or its page's.
    public static string Sign(GuideEntry e)
    {
        var p = e.Place ?? "";
        if (p.StartsWith("tool:") && Tools.Find(p[5..]) is { } t) return t.Symbol;
        return p.Split('/')[0] switch { "home" => "home", "heart" => "heart", "apps" => "apps", "hardware" => "processor", "files" => "files", "clean" => "space", "search" => "search", "utilities" => "tools",
            "settings:phone" => "phone", "settings:ai" => "ai", "settings:appearance" => "appearance", "settings:tray" => "computer", "settings:log" => "history", "settings:plan" => "plan", _ => "help" };
    }

    public static void Show(Shell shell)
    {
        var fresh = Fresh; var lately = Lately; Read();
        Window w = null!; var query = ""; var list = new StackPanel { Margin = new Thickness(0, 0, 8, 0) };
        void Go(GuideEntry e) { if (!e.Opens) return; w.Close(); shell.Go(e.Place!); }
        UIElement Line(GuideEntry e, bool news)
        {
            var sub = Triage.Guide.Words(e.What) + (!news && Triage.Guide.Steps(e) is { } how ? "\n" + how : "");
            var right = Ui.H(10, news ? Ui.T(e.New!, 11, color: Look.Secondary) : fresh.Contains(e) ? Ui.T("New", 11, FontWeights.SemiBold, Look.Accent) : null!,
                !news && e.Keys?.GetValueOrDefault("win") is { } k ? Ui.T(k, 11, color: Look.Secondary) : null!, e.Opens ? Ui.Icon("forward", 10, Look.Tertiary) : null!);
            var line = Ui.Item(Ui.Icon(Sign(e), 18, Look.Secondary), Triage.Guide.Words(e.Title), sub, right, e.Opens ? () => Go(e) : null);
            var menu = new ContextMenu(); void Add(string s, Action a) { var m = new MenuItem { Header = s }; m.Click += (_, _) => a(); menu.Items.Add(m); }
            if (e.Opens) Add("Open", () => Go(e));
            Add("Copy Link", () => { try { Clipboard.SetText(e.Link); shell.Toast($"Copied {e.Link}"); } catch { shell.Toast("Another app is using the clipboard. Try again."); } });
            line.ContextMenu = menu; return line;
        }
        void Fill()
        {
            list.Children.Clear();
            var words = query.Split(' ', StringSplitOptions.RemoveEmptyEntries); bool Has(string s) => words.All(x => s.Contains(x, StringComparison.OrdinalIgnoreCase));
            if (words.Length == 0 && lately.Count > 0) list.Children.Add(Ui.Section("New lately", null, Ui.Rows(lately.Select(e => (UIElement?)Line(e, true)))));
            foreach (var (title, items) in Guide.Sections)
            {
                var hits = items.Where(e => Has(Triage.Guide.Words($"{e.Title} {e.What} {title} {string.Join(" ", e.How ?? Array.Empty<string>())} {e.Keys?.GetValueOrDefault("win")}"))).ToList();
                if (hits.Count > 0) list.Children.Add(Ui.Section(title, null, Ui.Rows(hits.Select(e => (UIElement?)Line(e, false)))));
            }
            if (words.Length == 0) list.Children.Add(Ui.Section("What you can type in search", "Click one to try it.", SearchHelp.List(shell, () => w.Close())));
            var keys = Guide.Keys.Where(k => Has($"{k.Keys} {k.What} keys keyboard shortcuts")).ToList();
            if (keys.Count > 0) list.Children.Add(Ui.Section("Keys", null, Ui.V(4, keys.Select(k => (UIElement)Ui.Fact(k.Keys, k.What)).ToArray())));
            if (list.Children.Count == 0) list.Children.Add(Ui.Empty("help", "Nothing by that name.", "Try fewer letters."));
        }
        var box = Ui.Field("", "Find a feature or a key", 240); Aid.SetFind(box);
        box.TextChanged += (_, _) => { query = box.Text; Fill(); };
        Fill();
        var news = fresh.Count > 0 ? fresh : lately;
        var top = Ui.V(14, Ui.T("Everything Triage can do", 24, FontWeights.SemiBold), Ui.Row(box, Ui.H(8, news.Count == 0 ? null! : Ui.Btn("What's New", () => { w.Close(); Tour.Start(shell, Tour.New(news)); }), Ui.Btn("Quick Tour", () => { w.Close(); Tour.Start(shell); }, primary: true))));
        var dock = new DockPanel { Margin = new Thickness(24, 8, 16, 0) };
        DockPanel.SetDock(top, Dock.Top); top.Margin = new Thickness(0, 0, 8, 4);
        dock.Children.Add(top);
        dock.Children.Add(Ui.Scroller(list));
        w = Win.Make(shell, "Help", 700, 700, dock, resize: true);
        w.Show();
    }
}
