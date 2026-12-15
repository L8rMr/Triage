using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

public sealed record TourStep(string Route, string Symbol, string Title, string Body, string? Tip = null, Action<Shell>? Action = null);

/// The welcome tour: a card floats over the real pages and walks through them (same stops as the Mac's quick tour).
public static class Tour
{
    public static readonly TourStep[] Quick =
    {
        new("home", "heart.fill", "Welcome to Triage",
            "An activity monitor and a file manager in one window. Your PC gets a pulse, and your files get a smarter home.",
            "This takes about two minutes. Use the arrows or press Skip anytime."),
        new("heart", "waveform.path.ecg", "Your PC's heartbeat",
            "One heart rate built from processor, memory, heat, disk, and battery. Calm PC, slow beat. Strained PC, fast beat and a diagnosis.",
            "Click any channel to see exactly what's behind it."),
        new("apps", "square.grid.2x2", "Apps, not processes",
            "Every helper is counted under the app that owns it, so Chrome's 30 processes show up as one Chrome.",
            "Click a row to see its processes. Quit asks nicely; Force doesn't."),
        new("files", "folder", "Files, with superpowers",
            "Your folders, cloud drives, and disks, with previews, sorting, filters, and two panes. Right-click anything for more, including “Can I delete this?”.",
            "Drag files between panes, onto the sidebar, or out to other apps."),
        new("search", "magnifyingglass", "Search the way you talk",
            "The search box is at the top (Ctrl+K), and Alt+Space opens it from any app. Try “pdfs from last week”. It also does math, converts money (“100 usd to eur”) and runs Triage actions (“quit chrome”, “wifi off”).",
            null, s => { s.HeaderSearch?.SetText("pdfs from last week"); }),
        new("clean", "externaldrive.badge.minus", "Free up space safely",
            "Suggestions split into Comes back on its own and Your call. Your own files go to the Recycle Bin first, with Undo. Empty the Recycle Bin to get the space back.",
            null, s => s.HeaderSearch?.SetText("")),
        new("utilities", "wrench.and.screwdriver", "Tools",
            $"{Tools.All.Length} tools in one place: Clipboard, PDF Editor, Converter, Disk Map, Duplicates, App Uninstaller, Dev Servers & Ports, Health History, and more.",
            "Right-click a tool to pin it to the bar on the left and to Home."),
        new("settings:iphone", "iphone", $"Your {Phone.Word}, too",
            $"Triage on your {Phone.Word} connects to this PC just like it does to a Mac: vitals, files, apps, and the screen, on Wi-Fi or from anywhere. Turn it on here when you're ready.",
            $"Your {Phone.Word} lists every computer it's paired with, and you can switch between them."),
        new("home", "iphone", "Get a tap on your phone when Claude Code needs you",
            $"Pair your {Phone.Word} and connect Claude Code, and its permission prompts and questions buzz your phone once you've stepped away. The card on Home walks you through it in four steps.",
            $"Or Settings › {Phone.Section}. Type “alerts” in search to jump there."),
        new("settings:appearance", "paintpalette", "Make it yours",
            "Ten themes, from Windows 95 and XP to Aqua and a green CRT terminal, plus accent color, text size, and density.",
            "Type “theme xp” in search to switch instantly."),
        new("home", "questionmark.circle", "You're all set",
            "Back and forward work like a browser: the arrows by the search box, your mouse's side buttons, or Alt+← and Alt+→. The heart in the tray shows your PC's pulse.",
            "The ? in the corner lists everything and replays the tour."),
    };

    static Window? card;

    public static void Start(Shell shell)
    {
        card?.Close();
        var i = 0;
        var w = new Window
        {
            Owner = shell, WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ShowInTaskbar = false,
            SizeToContent = SizeToContent.WidthAndHeight, ResizeMode = ResizeMode.NoResize,
        };
        card = w;
        void Show()
        {
            var s = Quick[i];
            shell.Go(s.Route);
            s.Action?.Invoke(shell);
            var dots = Ui.H(5, Quick.Select((_, k) => (UIElement)new Border { Width = k == i ? 16 : 6, Height = 6, CornerRadius = new CornerRadius(3), Background = k == i ? Look.Accent : Look.Faint }).ToArray());
            var buttons = Ui.H(8,
                Ui.Btn("Skip", Done, small: true),
                i > 0 ? (UIElement)Ui.Btn("Back", () => { i--; Show(); }, small: true) : new Border(),
                Ui.Btn(i == Quick.Length - 1 ? "Done" : "Next", () => { if (i == Quick.Length - 1) Done(); else { i++; Show(); } }, primary: true, small: true));
            var v = Ui.V(10,
                Ui.H(10, new Border { Width = 34, Height = 34, CornerRadius = new CornerRadius(9), Background = Look.B(Look.AccentRGB, 40), Child = Ui.Icon(s.Symbol, 16, Look.Accent) }, Ui.T(s.Title, 17, FontWeights.Bold)),
                Ui.T(s.Body, 13, wrap: true).Also(t => t.MaxWidth = 380),
                s.Tip != null ? (UIElement)Ui.T("Tip: " + s.Tip, 11, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 380) : new Border(),
                Ui.Row(dots, buttons));
            w.Content = new Border
            {
                Child = v, Padding = new Thickness(20), Width = 420, Background = Look.Card, BorderBrush = Look.Accent, BorderThickness = new Thickness(1.5),
                CornerRadius = new CornerRadius(Math.Max(6, Math.Min(16, Look.Radius))), Margin = new Thickness(14),
                Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 24, ShadowDepth = 4, Opacity = 0.4 },
            };
            w.UpdateLayout();
            w.Left = shell.Left + shell.ActualWidth - 470;
            w.Top = shell.Top + shell.ActualHeight - (w.ActualHeight > 0 ? w.ActualHeight : 260) - 30;
        }
        void Done() { Store.Set("tour.seen", true); w.Close(); card = null; }
        shell.LocationChanged += (_, _) => { if (card == w) { w.Left = shell.Left + shell.ActualWidth - 470; w.Top = shell.Top + shell.ActualHeight - w.ActualHeight - 30; } };
        w.Show();
        Show();
    }
}

/// Help: replay the tour, or find a feature and jump to it.
public static class Help
{
    static readonly (string section, string title, string detail, string route)[] Features =
    {
        ("Heart", "Heart rate", "One number from processor, memory, heat, disk, and battery.", "heart"),
        ("Heart", "Channels", "Click a channel on Heart to see the apps behind it.", "heart"),
        ("Heart", "Health History", "Days of heart rate, spikes, a report card, and alerts.", "tool:history"),
        ("Vitals", "Apps", "Everything running, grouped by app, with Quit and Force.", "apps"),
        ("Vitals", "Startup Items", "Stop things from opening at sign-in.", "tool:startup"),
        ("Vitals", "Network by App", "Who's using your connection right now.", "tool:network"),
        ("Vitals", "Dev Servers & Ports", "Local servers and Docker containers.", "tool:ports"),
        ("Files", "Two panes", "The split button in the Files toolbar.", "files"),
        ("Files", "Can I delete this?", "Right-click any file or folder.", "files"),
        ("Files", "Add a folder to the sidebar", "Add Folder under Favorites, or right-click a folder.", "files"),
        ("Search", "Smart search", "“big videos last month”, “pdfs in Downloads”, “1200 * 12”, “100 usd to eur”.", "search"),
        ("Anywhere", "Search from any app", "Alt+Space opens a search panel over whatever you're doing.", "settings:shortcuts"),
        ("Anywhere", "Grab text from the screen", "Ctrl+Shift+2, then drag over any text: it's copied.", "settings:shortcuts"),
        ("Anywhere", "Clipboard history", "Alt+Shift+V lists what you copied; pick one to paste it.", "settings:shortcuts"),
        ("Search", "Actions", "“quit chrome”, “volume 30”, “wifi off”, “theme win95”.", "search"),
        ("Free Up Space", "Free Up Space", "Caches, temp files, old installers, and the Recycle Bin.", "clean"),
        ("Free Up Space", "Disk Map", "A clickable map of what takes space.", "tool:diskmap"),
        ("Free Up Space", "Duplicate Finder", "Byte-for-byte identical files.", "tool:duplicates"),
        ("Free Up Space", "Forgotten Files", "Big files you haven't opened in ages.", "tool:forgotten"),
        ("Free Up Space", "App Uninstaller", "Removes the leftovers too.", "tool:uninstaller"),
        ("Tools", "Clipboard", $"History, pins, and text from your {Phone.Word}.", "tool:clipboard"),
        ("Tools", "PDF Editor", "Text, replace, highlight, redact, sign, images, pages.", "tool:pdf"),
        ("Tools", "Converter", "Images, audio, and video in bulk.", "tool:converter"),
        ("Tools", "Batch Rename", "Patterns, numbering, find & replace.", "tool:rename"),
        ("Tools", "Folder Autopilot", "Rules that tidy folders by themselves.", "tool:autopilot"),
        ("Tools", "Wi-Fi", "Signal, speed, switch networks.", "tool:wifi"),
        ("Tools", "Sound Mixer", "A volume for every app.", "tool:sound"),
        ($"{Phone.Section}", "Remote access", $"Vitals, files, apps, and the screen from your {Phone.Word}.", "settings:iphone"),
        ($"{Phone.Section}", "AI alerts", "Get a tap on your phone when Claude Code needs you. Real pings wait until you've stepped away.", "settings:iphone"),
        ($"{Phone.Section}", "Ready for away?", $"Checks that your {Phone.Word} can reach this PC once it leaves home Wi-Fi, with a Fix button for each problem.", "settings:iphone"),
        ("Appearance", "Themes", "Ten looks, accent color, text size.", "settings:appearance"),
        ("Getting around", "Keyboard shortcuts", "Ctrl+K search, Ctrl+1–6 pages, Alt+arrows back/forward.", "settings:shortcuts"),
    };

    public static void Show(Shell shell)
    {
        var w = new Window { Owner = shell, Title = "Help", Width = 620, Height = 640, WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg, FontFamily = Look.Font };
        var query = "";
        var list = new StackPanel();
        void Fill()
        {
            list.Children.Clear();
            foreach (var g in Features.Where(f => query.Length == 0 || (f.title + " " + f.detail + " " + f.section).Contains(query, StringComparison.OrdinalIgnoreCase)).GroupBy(f => f.section))
            {
                list.Children.Add(Ui.Caps(g.Key).Also(t => t.Margin = new Thickness(0, 14, 0, 6)));
                foreach (var f in g)
                {
                    var r = Table.Row(new[] { new Col("", 0), new Col("", 70, null, true) }, new UIElement?[] { Ui.V(1, Ui.T(f.title, 13, FontWeights.SemiBold), Ui.T(f.detail, 11, color: Look.Secondary, wrap: true)), Ui.T("Show me →", 11, color: Look.Accent) },
                        click: () => { w.Close(); shell.Go(f.route); });
                    list.Children.Add(r);
                }
            }
        }
        var box = Ui.Field("", "Find a feature or shortcut");
        box.TextChanged += (_, _) => { query = box.Text; Fill(); };
        Fill();
        var v = Ui.V(12,
            Ui.T("Everything Triage can do", 22, FontWeights.Bold), Ui.T("Take the tour, or find a feature and jump straight to it.", 12, color: Look.Secondary),
            Ui.Btn($"Take the tour · {Tour.Quick.Length} stops", () => { w.Close(); Tour.Start(shell); }, primary: true, icon: "play").Also(b => b.HorizontalAlignment = HorizontalAlignment.Left),
            box);
        var dock = new DockPanel { Margin = new Thickness(22) };
        DockPanel.SetDock(v, Dock.Top);
        dock.Children.Add(v);
        dock.Children.Add(new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        w.Content = dock;
        w.Show();
    }
}
