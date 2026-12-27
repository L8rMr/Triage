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

    public static void Start(Shell shell)
    {
        card?.Close();
        var i = 0;
        var w = new Window { Owner = shell, WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ShowInTaskbar = false, SizeToContent = SizeToContent.WidthAndHeight, ResizeMode = ResizeMode.NoResize, Title = "Tour" };
        card = w;
        void Place() { var h = w.ActualHeight > 0 ? w.ActualHeight : 260; w.Left = shell.Left + shell.ActualWidth - w.ActualWidth - 16; w.Top = shell.Top + shell.ActualHeight - h - 16; }
        void Draw()
        {
            var s = Quick[i]; var last = i == Quick.Length - 1;
            var buttons = Ui.H(8, last ? null! : Ui.Link("Skip", Done), i > 0 ? Ui.Btn("Back", () => { i--; Show(); }) : null!, Ui.Btn(last ? "Done" : "Next", () => { if (last) Done(); else { i++; Show(); } }, primary: true));
            var v = Ui.V(10, Ui.H(12, Ui.Icon(s.Symbol, 20, Look.Accent), Ui.Head(s.Title)), Ui.T(s.Body, 13, wrap: true), s.Tip != null ? Ui.T(s.Tip, 13, color: Look.Secondary, wrap: true) : null!, Ui.Row(Ui.T($"{i + 1} of {Quick.Length}", 11, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center), buttons).Also(r => r.Margin = new Thickness(0, 8, 0, 0)));
            v.Width = 380; v.Margin = new Thickness(20);
            w.FontFamily = Look.Font; w.Foreground = Look.Text; w.Content = Skin.Current.PanelFrame(v); w.UpdateLayout(); Place();
        }
        void Show() { var s = Quick[i]; shell.Go(s.Route); s.Action?.Invoke(shell); Draw(); }
        void Done() { Store.Set("tour.seen", true); w.Close(); }
        void Moved(object? s, EventArgs e) { if (w.IsLoaded) Place(); }
        w.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) Done(); };
        shell.LocationChanged += Moved; Look.Changed += Draw;
        w.Closed += (_, _) => { shell.LocationChanged -= Moved; Look.Changed -= Draw; if (card == w) card = null; };
        w.Show();
        Show();
    }
}

/// Help: what to type in search, every feature with the way to it, the shortcuts, and the tour.
public static class Help
{
    static readonly (string section, string title, string detail, string route)[] Features =
    {
        ("Heart", "Heart rate", "One number from the processor, memory, heat, storage, and battery. Click the pulse on Home to open it.", "heart"),
        ("Heart", "What's behind it", "Click a reading to see the apps behind it.", "heart"),
        ("Heart", "Health History", "Days of heart rate, and when this PC worked hardest.", "tool:history"),
        ("Heart", "Alerts", "Hear about it when a reading passes its mark.", "tool:alerts"),
        ("Speed up", "Apps", "What's running, with Quit.", "apps"),
        ("Speed up", "Startup Items", "Stop things from opening when you sign in.", "tool:startup"),
        ("Speed up", "Network by App", "Who's using the internet.", "tool:network"),
        ("Speed up", "Servers and Ports", "What's listening, and Docker.", "tool:ports"),
        ("Files", "Two panes", "The button over the list. Drag between them.", "files"),
        ("Files", "Can I delete this?", "Pick a file and look at Preview, or right-click it.", "files"),
        ("Files", "Keep a folder in the list", "Right-click any folder, or use More.", "files"),
        ("Make room", "Free Up Space", "Caches, old downloads, old backups, and the Recycle Bin.", "clean"),
        ("Make room", "Disk Map", "A map of what takes the most room.", "tool:diskmap"),
        ("Make room", "Duplicate Finder", "The same file twice.", "tool:duplicates"),
        ("Make room", "Forgotten Files", "Big, and long unopened.", "tool:forgotten"),
        ("Make room", "App Uninstaller", "Removes what an app leaves behind, too.", "tool:uninstaller"),
        ("Files and PDFs", "Clipboard", $"What you copied, what you pinned, and text from your {Phone.Word}.", "tool:clipboard"),
        ("Files and PDFs", "PDF Editor", "Sign, fill, highlight, hide, and rearrange pages.", "tool:pdf"),
        ("Files and PDFs", "Converter", "Pictures, sound, video, and documents.", "tool:converter"),
        ("Files and PDFs", "Batch Rename", "Many names at once.", "tool:rename"),
        ("Files and PDFs", "Folder Autopilot", "Rules that keep folders tidy.", "tool:autopilot"),
        ("This computer", "Hardware", "What's inside this PC.", "hardware"),
        ("This computer", "Wi-Fi", "How strong it is here, and other networks.", "tool:wifi"),
        ("This computer", "Sound Mixer", "A volume for every app.", "tool:sound"),
        ("This computer", "Game Overlay", "Frames a second, over your game.", "tool:overlay"),
        ("From any app", "Search", "Alt+Space opens search over whatever you're doing.", "settings:shortcuts"),
        ("From any app", "Grab text from the screen", "Ctrl+Shift+2, then drag over any text. It's copied.", "settings:shortcuts"),
        ("From any app", "Things you copied", "Alt+Shift+V lists them. Pick one to paste it.", "settings:shortcuts"),
        ($"{Phone.Section}", "This PC from your phone", $"How it is, its files, its apps, and its screen, from your {Phone.Word}.", "settings:iphone"),
        ($"{Phone.Section}", "When an AI is waiting", "A tap on your phone once you've stepped away.", "settings:ai"),
        ($"{Phone.Section}", "Ready for away?", $"Checks that your {Phone.Word} can reach this PC away from home, with a fix for each problem.", "settings:iphone"),
        ("Appearance", "Themes", $"{Tour.Words(AppTheme.All.Length)} looks, plus your own colors, text size, and spacing.", "settings:appearance"),
    };
    static readonly (string keys, string what)[] Keys = { ("Ctrl+K", "Search"), ("Ctrl+1 to 6", "Home to Tools, in order"), ("Alt+Left, Alt+Right", "Back and forward"), ("Ctrl+Z", "Undo the last thing"), ("Ctrl+B", "Hide or show the sidebar"), ("Ctrl+comma", "Settings"), ("F1", "Help") };

    public static void Show(Shell shell)
    {
        Window w = null!; var query = ""; var list = new StackPanel { Margin = new Thickness(0, 0, 8, 0) };
        void Fill()
        {
            list.Children.Clear();
            bool Has(string s) => query.Length == 0 || s.Contains(query, StringComparison.OrdinalIgnoreCase);
            if (query.Length == 0) list.Children.Add(Ui.Section("What you can type in search", "Click one to try it.", SearchHelp.List(shell, () => w.Close())));
            foreach (var g in Features.Where(f => Has($"{f.title} {f.detail} {f.section}")).GroupBy(f => f.section))
                list.Children.Add(Ui.Section(g.Key, null, Ui.Rows(g.Select(f => (UIElement?)Ui.Item(null, f.title, f.detail, Ui.Icon("forward", 10, Look.Tertiary), () => { w.Close(); shell.Go(f.route); })))));
            var keys = Keys.Where(k => Has($"{k.keys} {k.what} keyboard shortcuts")).ToList();
            if (keys.Count > 0) list.Children.Add(Ui.Section("Keyboard", null, Ui.V(4, keys.Select(k => (UIElement)Ui.Fact(k.keys, k.what)).ToArray())));
            if (list.Children.Count == 0) list.Children.Add(Ui.Empty("help", "Nothing by that name.", "Try fewer letters."));
        }
        var box = Ui.Field("", "Find a feature or a shortcut", 280); Aid.SetSign(box, "search");
        box.TextChanged += (_, _) => { query = box.Text; Fill(); };
        Fill();
        var top = Ui.V(14, Ui.T("Everything Triage can do", 24, FontWeights.SemiBold), Ui.Row(box, Ui.Btn("Take the Tour", () => { w.Close(); Tour.Start(shell); }, primary: true)));
        var dock = new DockPanel { Margin = new Thickness(24, 8, 16, 0) };
        DockPanel.SetDock(top, Dock.Top); top.Margin = new Thickness(0, 0, 8, 4);
        dock.Children.Add(top);
        dock.Children.Add(Ui.Scroller(list));
        w = Win.Make(shell, "Help", 640, 660, dock, resize: true);
        w.Show();
    }
}
