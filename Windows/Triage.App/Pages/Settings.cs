using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Win32;
using Triage.Cloud;
using Triage.Remote;

namespace Triage.App;

/// Settings: the same sections as the Mac (Menu Bar becomes Tray; Privacy isn't needed on Windows).
public sealed class SettingsPage : PageBase
{
    string tab = "general";

    static readonly (string id, string title, string symbol, uint tint)[] Tabs =
    {
        ("general", "General", "gearshape", 0x8E8E93),
        ("iphone", $"{Phone.Section}", "iphone", 0x30D158), ("log", "Connection Log", "network", 0x0A84FF),
        ("shortcuts", "Shortcuts", "keyboard", 0xAC8E68), ("updates", "Updates", "arrow.down.circle", 0x30B0C7), ("advanced", "Advanced", "wrench.and.screwdriver", 0x48484A),
        ("license", "License", "checkmark.seal.fill", 0xFF9F0A),
    };

    public SettingsPage(Shell s) : base(s)
    {
        RemoteServer.Shared.Changed += () => Dispatcher.BeginInvoke(() =>
        {
            // those two pages show live connections; elsewhere only a renamed phone (the sidebar carries its name)
            if (IsLoaded && (tab is "iphone" or "log" || PhoneTitle() != shownPhone)) RenderKeepingScroll();
        });
        Updater.Shared.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded && tab == "updates") RenderKeepingScroll(); });
        CloudPresence.Shared.Changed += () => Dispatcher.BeginInvoke(() => { if (IsLoaded && tab == "iphone") RenderKeepingScroll(); });
        PortMap.Tcp.Changed += _ => Dispatcher.BeginInvoke(() => { if (IsLoaded && tab == "iphone") RenderKeepingScroll(); });
    }

    public override void Reopen(string route)
    {
        if (route.StartsWith("settings:"))
        {
            tab = route[9..];
            // Appearance, Tray, Heart & Readings, and Files live inside General now: open General at that part
            if (Merged.Contains(tab)) { jump = tab; tab = "general"; }
            if (IsLoaded) Render();
        }
    }

    protected override UIElement Build()
    {
        var g = new Grid();
        var ks = Math.Max(1, Look.Scale);      // the section list grows with Text size like the rest of the app
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(220 * ks) });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        var side = new StackPanel { Margin = new Thickness(12, 20, 12, 12) };
        var owned = License.Shared.State == License.Kind.Licensed && License.Shared.Info is not null;
        foreach (var (id, t0, symbol, tint) in Tabs)
        {
            if (owned && id == "license") continue;     // Pro you already own: one quiet line at the bottom instead
            var title = id == "iphone" ? (shownPhone = PhoneTitle()) : t0;
            var on = tab == id;
            var row = Ui.H(10, new Border { Width = 24 * ks, Height = 24 * ks, CornerRadius = new CornerRadius(6), Background = Look.B(tint), Child = Ui.Icon(symbol, 12 * ks, Brushes.White) },
                Ui.T(title, 13, on ? FontWeights.SemiBold : FontWeights.Normal));
            var b = new Border { Child = row, Padding = new Thickness(8, 6, 8, 6), CornerRadius = new CornerRadius(8), Background = on ? Look.Faint : Brushes.Transparent, Cursor = System.Windows.Input.Cursors.Hand };
            var t = id;
            b.MouseLeftButtonUp += (_, _) => { tab = t; Render(); };
            side.Children.Add(b);
        }
        var sideWrap = new DockPanel { LastChildFill = true };
        if (owned && License.Shared.Info is { } own)
        {
            var line = new Border { Padding = new Thickness(20, 8, 12, 16), Cursor = System.Windows.Input.Cursors.Hand,
                Child = Ui.H(6, Ui.Icon("checkmark.seal.fill", 11, Look.Good), Ui.T(own.Lifetime || own.Gift ? "Full version · Lifetime" : own.PlanName, 11, tab == "license" ? FontWeights.SemiBold : FontWeights.Normal, color: Look.Good)) };
            line.MouseLeftButtonUp += (_, _) => { tab = "license"; Render(); };
            DockPanel.SetDock(line, Dock.Bottom);
            sideWrap.Children.Add(line);
        }
        sideWrap.Children.Add(side);
        g.Children.Add(new Border { Child = sideWrap, Background = Look.Sidebar, BorderBrush = Look.Stroke, BorderThickness = new Thickness(0, 0, 1, 0) });
        var body = tab switch
        {
            "iphone" => IPhone(), "log" => ConnectionLog(), "shortcuts" => Shortcuts(), "advanced" => Advanced(), "license" => LicenseTab(), "updates" => UpdatesTab(),
            _ => GeneralAll(),
        };
        var sc = Ui.Scroll(body);
        Grid.SetColumn(sc, 1);
        g.Children.Add(sc);
        return g;
    }

    // MARK: Building blocks (same as the Mac: page header, groups of rows)

    static UIElement Header(string title, string subtitle) => Ui.V(4, Ui.T(title, 24, FontWeights.Bold), Ui.T(subtitle, 13, color: Look.Secondary, wrap: true)).Also(v => v.Margin = new Thickness(0, 0, 0, 18));

    static UIElement Group(string title, params UIElement[] rows)
    {
        var v = new StackPanel();
        rows = rows.Where(r => r != null).ToArray();      // a row can be left out by passing null
        for (var i = 0; i < rows.Length; i++)
        {
            if (i > 0) v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Opacity = 0.6, Margin = new Thickness(0, 10, 0, 10) });
            v.Children.Add(rows[i]);
        }
        return Ui.V(6, Ui.Caps(title), Ui.Card(v, 16)).Also(x => x.Margin = new Thickness(0, 0, 0, 18));
    }

    static UIElement Row(string title, string? hint, UIElement? control) =>
        Ui.Row(Ui.V(2, Ui.T(title, 13, FontWeights.Medium), hint != null ? (UIElement)Ui.T(hint, 11, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 520) : new Border()), control);

    static CheckBox Switch(bool on, Action<bool> set) => Ui.Toggle("", on, set);

    // MARK: Appearance

    UIElement Appearance()
    {
        var v = new StackPanel();
        v.Children.Add(Header("Appearance", "Each theme changes colors, type, cards, buttons, and the window frame. Your files and settings stay the same."));
        v.Children.Add(Ui.Grid(220, 14, AppTheme.All.Select(t =>
        {
            var on = Theme.ID == t.Id;
            var swatch = new Grid { Height = 92 };
            swatch.Children.Add(new Border { Background = Look.B(t.Dark == false ? t.Bg : t.Bg), CornerRadius = new CornerRadius(Math.Min(10, t.Radius)) });
            var mini = Ui.V(6,
                new Border { Height = 10, Width = 60, CornerRadius = new CornerRadius(3), Background = Look.B(t.Accent), HorizontalAlignment = HorizontalAlignment.Left },
                new Border { Height = 30, CornerRadius = new CornerRadius(Math.Min(8, t.Radius)), Background = Look.B(t.Card), BorderBrush = Look.B(t.Stroke), BorderThickness = new Thickness(1),
                    Child = new TextBlock { Text = "72 bpm", Foreground = Look.B(t.Good), FontWeight = FontWeights.Bold, Margin = new Thickness(8, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center } });
            mini.Margin = new Thickness(12);
            swatch.Children.Add(mini);
            var card = Ui.Card(Ui.V(8, swatch, Ui.Row(Ui.T(t.Name, 13, FontWeights.SemiBold), on ? Ui.Icon("checkmark.circle", 14, Look.Accent) : null), Ui.T(t.Era, 11, color: Look.Secondary), Ui.T(t.About, 11, color: Look.Tertiary, wrap: true).Also(x => x.MaxHeight = 44)), 10);
            card.BorderBrush = on ? Look.Accent : Look.Stroke;
            card.BorderThickness = new Thickness(on ? 2 : 1);
            if (!License.AllowsTheme(t.Id)) card.Opacity = 0.55;
            card.Hand(() => { if (License.AllowsTheme(t.Id) || Pro.Allow("Every theme")) Theme.ID = t.Id; });
            return (UIElement)card;
        })));
        var accents = new uint[] { 0, 0x00B49B, 0x0A84FF, 0x5E5CE6, 0xBF5AF2, 0xFF375F, 0xFF453A, 0xFF9F0A, 0xFFD60A, 0x30D158, 0x64D2FF, 0x8E8E93 };
        // a row of color dots for one setting; the first is "not set" (the theme's own, or All buttons for the kinds)
        UIElement Swatches(string key, string firstTip, Action? also = null)
        {
            var cur = Store.Str(key);
            return Ui.H(6, accents.Select(a =>
            {
                var on = a == 0 ? cur == null : cur == a.ToString("X6");
                var e = new System.Windows.Shapes.Ellipse
                {
                    Width = 20, Height = 20, Cursor = System.Windows.Input.Cursors.Hand, ToolTip = a == 0 ? firstTip : "#" + a.ToString("X6"),
                    Fill = a == 0 ? Look.B(Look.Theme.Accent) : Look.B(a), Stroke = on ? Look.Text : Look.Stroke, StrokeThickness = on ? 2.5 : 1,
                };
                e.MouseLeftButtonUp += (_, _) => { Store.Set(key, a == 0 ? null : a.ToString("X6")); also?.Invoke(); Look.Reload(); };
                return (UIElement)e;
            }).ToArray());
        }
        // All buttons resets the kinds, so "all" means all again
        var sw = Swatches("theme.accent", "The theme's own", () => { Store.Set("theme.buttonColor", (string?)null); Store.Set("theme.choiceColor", (string?)null); Store.Set("theme.highlightColor", (string?)null); });
        var scale = new Slider { Minimum = 0.85, Maximum = 1.3, Value = Store.Dbl("theme.textScale", 1), Width = 200, TickFrequency = 0.05, IsSnapToTickEnabled = true };
        scale.PreviewMouseUp += (_, _) => { Store.Set("theme.textScale", scale.Value); Look.Reload(); };
        v.Children.Add(Ui.V(0).Also(x => x.Margin = new Thickness(0, 18, 0, 0)));
        v.Children.Add(Group("Look",
            Row("Mode", Theme.Current.Id switch
                {
                    "vitalos" => "Triage is dark on Auto and Dark; Light gives it a light version",
                    "apple" or "win11" => "Auto follows Windows, or pick one",
                    _ => "This theme has one look of its own. Pick Triage, Apple Pro, or Windows 11 for Light and Dark.",
                },
                Ui.Segments(new List<(string, string)> { ("auto", "Auto"), ("light", "Light"), ("dark", "Dark") }, Store.Str("theme.mode") ?? "auto", m => { Store.Set("theme.mode", m); Look.Reload(); })
                    .Also(x => { x.IsEnabled = AppTheme.HasModes(Theme.Current.Id); x.Opacity = x.IsEnabled ? 1 : 0.45; })),
            Row("All buttons", "One color for every kind below. The first uses the theme's own", sw),
            Row("Buttons and switches", "Their own color. The first follows All buttons", Swatches("theme.buttonColor", "Follow All buttons")),
            Row("Selected choices", "The picked segment, like Day or Week", Swatches("theme.choiceColor", "Follow All buttons")),
            Row("Highlights", "Icons, links, selection, and chart lines", Swatches("theme.highlightColor", "Follow All buttons")),
            Row("Layout density", null, Ui.Segments(new List<(string, string)> { ("compact", "Compact"), ("normal", "Normal"), ("roomy", "Roomy") }, Store.Str("theme.density") ?? "normal", d => { Store.Set("theme.density", d); Look.Reload(); })),
            Row("Text size", $"{Math.Round(Store.Dbl("theme.textScale", 1) * 100)}%", scale)));
        v.Children.Add(Group("Effects",
            Row("Phosphor glow", "Soft glow on the CRT theme", Switch(Store.Bool("theme.glow", true), x => { Store.Set("theme.glow", x); Look.Reload(); })),
            Row("Reduce motion", "Follows your system setting. Stops the moving heart line.", Switch(Look.ReduceMotion, x => { Store.Set("theme.reduceMotion", x); Look.Reload(); }))));
        // what shows: hide sidebar pages and Home parts you don't use (Home itself always stays)
        UIElement Show(string title, string id) => Row(title, null, Switch(HomePage.Shown(id), on =>
        {
            var set = (Store.Str("custom.hidden") ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries).ToHashSet();
            if (on) set.Remove(id); else set.Add(id);
            Store.Set("custom.hidden", set.Count == 0 ? null : string.Join(",", set));
            Look.Reload();
        }));
        v.Children.Add(Group("Show in the sidebar",
            Show("Heart", "rail.heart"), Show("Files", "rail.files"), Show("Free Up Space", "rail.space"), Show("Apps", "rail.apps"), Show("Tools", "rail.tools")));
        v.Children.Add(Group("Show on Home",
            Show("Heart card", "home.heart"), Show("Storage card", "home.storage"), Show("Memory card", "home.memory"),
            Show("At a glance", "home.glance"), Show("Screen time", "home.screentime"), Show("Heart rate today", "home.heartday"),
            Show("Uptime", "home.uptime"), Show("Your PC", "home.computer"), Show("Hungriest apps", "home.hungry"), Show("Battery", "home.battery"),
            Show("Jump to", "home.jump")));
        return v;
    }

    // MARK: General

    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

    static bool OpensAtSignIn
    {
        get
        {
            if (Flavor.IsStore) return StorePackage.OpensAtSignIn;   // the package's startup task, not the Run key
            using var k = Registry.CurrentUser.OpenSubKey(RunKey); return k?.GetValue("Triage") != null;
        }
        set
        {
            if (Flavor.IsStore) { StorePackage.SetOpensAtSignIn(value); return; }
            using var k = Registry.CurrentUser.CreateSubKey(RunKey, true);
            if (value) k.SetValue("Triage", $"\"{Environment.ProcessPath}\" --background"); else k.DeleteValue("Triage", false);
        }
    }

    /// The phone's page is named after the phone: what you called it in the app ("Lvovich iPhone"), the one seen most
    /// recently when there are several, else "Phone" (or "iPhone").
    static string PhoneTitle() =>
        RemoteServer.Shared.DevicesSnapshot().OrderByDescending(d => d.LastSeen ?? d.Paired).FirstOrDefault()?.Name is { Length: > 0 } n
            ? (n.Length > 22 ? n[..21] + "…" : n) : Phone.Section;

    string? shownPhone;

    static readonly string[] Merged = { "appearance", "tray", "heart", "files" };
    string? jump;

    /// General: the everyday settings, then the look, the tray, Heart & Readings, and Files, one page to scroll.
    UIElement GeneralAll()
    {
        var v = new StackPanel();
        FrameworkElement? target = null;
        foreach (var (id, el) in new (string, UIElement)[] { ("general", General()), ("appearance", Appearance()), ("tray", TrayTab()), ("heart", HeartTab()), ("files", FilesTab()) })
        {
            if (el is FrameworkElement fe) { fe.Margin = new Thickness(fe.Margin.Left, fe.Margin.Top, fe.Margin.Right, 28); if (id == jump) target = fe; }
            v.Children.Add(el);
        }
        if (target != null)
        {
            jump = null;
            Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, () => target.BringIntoView(new Rect(0, 0, 1, 1)));
        }
        return v;
    }

    /// Settings › Updates: its own page, like on the Mac.
    UIElement UpdatesTab()
    {
        var v = new StackPanel();
        v.Children.Add(Header("Updates", "Which version this is, and how new ones arrive."));
        var u = Updater.Shared;
        var status = u.Now switch
        {
            Updater.State.Checking => "Checking GitHub…",
            Updater.State.Available => "New version: " + (u.LatestNote ?? "ready to install"),
            Updater.State.Installing => u.Message,
            Updater.State.Failed => "Couldn't update: " + u.Message,
            Updater.State.UpToDate => "Up to date" + (u.LatestSha is { Length: >= 7 } ls ? $" · newest is {ls[..7]}" : "") + (u.LastCheck is DateTime t ? $" · checked {t:t}" : ""),
            _ => "Checks GitHub every few hours",
        };
        if (u.Now == Updater.State.Available && u.Message.Length > 0) status = u.Message;
        UIElement action = u.Now switch
        {
            Updater.State.Available => Ui.Btn("Update now", () => _ = u.Install(), primary: true, small: true),
            Updater.State.Installing when u.Progress is double pr => new ProgressBar { Width = 160, Height = 6, Minimum = 0, Maximum = 1, Value = pr, Foreground = Look.Accent, VerticalAlignment = VerticalAlignment.Center },
            Updater.State.Checking or Updater.State.Installing => new ProgressBar { Width = 160, Height = 6, IsIndeterminate = true, Foreground = Look.Accent, VerticalAlignment = VerticalAlignment.Center },
            _ => Ui.Btn("Check now", () => _ = u.Check(), small: true),
        };
        if (Flavor.IsStore)
            v.Children.Add(Group("Updates",
                Row($"Triage {typeof(SettingsPage).Assembly.GetName().Version?.ToString(3)}", "The Microsoft Store keeps Triage up to date.",
                    Ui.Btn("Open in Store", () => { try { Platform.Open(Flavor.StoreLink); } catch { } }, small: true))));
        else
        v.Children.Add(Group("Updates",
            Row($"Triage {typeof(SettingsPage).Assembly.GetName().Version?.ToString(3)} · {(Updater.Installed.Length > 7 ? Updater.Installed[..7] : Updater.Installed)}", status, action),
            Row("Update automatically", "New versions from GitHub install by themselves and Triage reopens. Windows asks for permission once each time.", Switch(u.Automatic, x => u.Automatic = x))));
        return v;
    }

    UIElement General()
    {
        var v = new StackPanel();
        v.Children.Add(Header("General", "Make Triage yours."));
        v.Children.Add(Group("Startup",
            Row("Open at sign-in", "Starts quietly in the tray", Switch(OpensAtSignIn, on => { try { OpensAtSignIn = on; } catch (Exception e) { Shell.Toast(e.Message); } })),
            Row("Start hidden", "When it opens at sign-in, stay in the tray until you click it", Switch(Store.Bool("app.startHidden", true), x => Store.Set("app.startHidden", x))),
            Row("Show the welcome tour again", "Next time Triage opens", Ui.Btn("Show tour", () => { Store.Set("tour.seen", false); Tour.Start(Shell); }, small: true))));
        v.Children.Add(Group("Window",
            Row("Closing the window", $"Triage keeps watching your PC (and stays reachable from your {Phone.Word}) from the tray", Ui.T("keeps running in the tray", 12, color: Look.Secondary)),
            Row("Quit Triage", "Stops the monitor and remote access until you open it again", Ui.Btn("Quit", TriageApplication.Current.Quit, small: true))));
        v.Children.Add(Contact());
        return v;
    }

    /// Settings › General › Talk to the developer: one email to hello@triage.fyi, already addressed, with the version and
    /// Windows build filled in so a reply can get straight to it. Nothing else about you goes in it.
    static UIElement Contact()
    {
        static void Mail()
        {
            var ver = typeof(SettingsPage).Assembly.GetName().Version?.ToString(3);
            var body = $"Feedback, a feature you wish for, a question, or a problem (if it's about connecting, attach the diagnostics):\n\n\n—\nTriage {ver} for Windows · {Platform.OSName}";
            Platform.Open($"mailto:hello@triage.fyi?subject={Uri.EscapeDataString("Triage for Windows")}&body={Uri.EscapeDataString(body)}");
        }
        return Group("Talk to the developer",
            Row("Contact the developer", "Feedback, a feature idea, a question, or a problem: it goes straight to the person who makes Triage.",
                Ui.Btn("Email…", Mail, icon: "envelope", small: true)));
    }

    // MARK: Tray (the Mac's Menu Bar)

    UIElement TrayTab()
    {
        var v = new StackPanel();
        v.Children.Add(Header("Tray", "The icon by the clock. Hover it for the heart rate; right-click for quick actions; click to open Triage."));
        v.Children.Add(Group("Tray icon",
            Row("Tooltip shows", null, Ui.T("Heart rate and status", 12, color: Look.Secondary)),
            Row("Keep the icon visible", "Windows hides new tray icons. Drag Triage out of the ^ overflow onto the taskbar, or turn it on here.",
                Ui.Btn("Taskbar settings", () => Platform.Open("ms-settings:taskbar"), small: true))));
        return v;
    }

    // MARK: Heart & Readings

    UIElement HeartTab()
    {
        var v = new StackPanel();
        v.Children.Add(Header("Heart & Readings", "How often Triage checks your PC. Slower readings use less battery."));
        var rate = Store.Dbl("heart.rate", 1.5); var bg = Store.Dbl("heart.bgrate", 5);
        v.Children.Add(Group("Readings",
            Row("While a window is open", $"Every {rate:0.#} seconds", Ui.Segments(new List<(double, string)> { (1, "1 s"), (1.5, "1.5 s"), (3, "3 s"), (5, "5 s") }, rate, x => { Store.Set("heart.rate", x); Render(); })),
            Row("In the background", bg <= 0 ? "Off: no readings while Triage is closed to the tray. The tray pulse and heat alerts pause until you open it or your phone checks in." : $"Every {bg:0.#} seconds",
                Ui.Segments(new List<(double, string)> { (0, "Off"), (3, "3 s"), (5, "5 s"), (10, "10 s"), (30, "30 s") }, bg, x => { Store.Set("heart.bgrate", x); Render(); })),
            Row("Still heart line", "Same as Reduce motion in Appearance", Switch(Look.ReduceMotion, x => { Store.Set("theme.reduceMotion", x); Look.Reload(); }))));
        return v;
    }

    // MARK: iPhone (remote access)

    UIElement IPhone()
    {
        var r = RemoteServer.Shared; var cloud = CloudPresence.Shared;
        var v = new StackPanel();
        v.Children.Add(Header(PhoneTitle(), $"Check on this PC from your {Phone.Word}: vitals, files, apps, and the screen. Pair once on your Wi-Fi; after that it works from anywhere your router allows (Ready for away? below checks). Encrypted end to end, no servers in between."));
        v.Children.Add(Ui.Btn("Get a tap on your phone when Claude Code needs you", () => AiSetup.Show(Shell), icon: "iphone", small: true).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 0, 0, 18); }));
        var hint = r.Mode switch
        {
            RemoteMode.Full => "Quit apps, move files to the Recycle Bin, and control the screen. Every action is logged below.",
            RemoteMode.View => "See vitals, browse files, and watch the screen. Nothing can be changed.",
            _ => $"Remote access is off. Your {Phone.Word} can't see this PC.",
        };
        var rows = new List<UIElement>
        {
            Row($"Your {Phone.Word} can", hint, Ui.Segments(new List<(RemoteMode, string)> { (RemoteMode.Off, "Off"), (RemoteMode.View, "View only"), (RemoteMode.Full, "Full control") }, r.Mode, m => { r.Mode = m; Render(); })),
        };
        if (r.Mode != RemoteMode.Off)
            rows.Add(Row("Reach this PC from anywhere", r.ReachAnywhere
                    ? $"Paired {Phone.Word}s connect away from home. Triage asks your router to open ports 52384 and 52385{(Phone.ShowICloud ? " and keeps this PC's address in your iCloud" : "")}."
                    : $"Off: your {Phone.Word} connects on this Wi-Fi only. Nothing is opened on your router{(Phone.ShowICloud ? " and nothing goes to iCloud" : "")}.",
                Switch(r.ReachAnywhere, on => { r.ReachAnywhere = on; Render(); })));
        if (r.Exposed)
            rows.Add(Row("Pair from anywhere", "For a phone that isn't on this Wi-Fi and has no iCloud (Android): a one-time code, good for 10 minutes.",
                Ui.Btn("Show a code", async () =>
                {
                    try { var (c, q) = await Relay.Shared.MakeInvite(); new InviteWindow(c, q).Show(); }
                    catch (Exception e) { Shell.Toast(e.Message); }
                }, small: true)));
        if (r.PairingBlocked)
            rows.Add(Row("Pairing is off", $"Someone typed too many wrong codes, so new {Phone.Word}s can't pair. Phones already paired still connect.",
                Ui.Btn("Turn pairing back on", () => { r.ResumePairing(); Render(); }, small: true)));
        if (r.Watcher != null) rows.Add(Row("Remote desktop", $"{r.Watcher} is viewing{(r.Mode == RemoteMode.Full ? " and controlling" : "")} this PC", Ui.Btn("Stop", r.EndDesktop, small: true)));
        var signIn = !CloudKitWeb.Shared.Configured ? (UIElement)Ui.T("not in this build", 11, color: Look.Tertiary)
            : CloudKitWeb.Shared.HasToken ? Ui.Btn("Sign out", () => { CloudKitWeb.Shared.SignOut(); Render(); }, small: true)
            : Ui.Btn("Sign in to iCloud", async () =>
            {
                var url = await CloudKitWeb.Shared.BeginSignIn();
                if (url != null) Platform.Open(url); else Shell.Toast("Couldn't reach iCloud. Check the internet connection.");
            }, primary: true, small: true);
        var v6 = Reach.PublicV6();
        var door = PortMap.Tcp.Mapped;
        var away = r.Mode == RemoteMode.Off ? "Off" : !r.ReachAnywhere ? "Home network only (Reach this PC from anywhere is off)"
            : door is var (dh, dp) ? $"Ready. Paired {Phone.Word}s can connect from anywhere."
            : v6.Count > 0 ? "Works if your router allows it. To be sure, turn on UPnP in your router's app."
            : "Home Wi-Fi only for now: your router isn't letting phones in from outside. Turn on UPnP in your router's app, then reopen Triage.";
        if (r.Exposed)
            away += !QuicDoor.Shared.Open ? $" Fast link: not running{(QuicDoor.Shared.Why is { } w ? " (" + w + ")" : "")}."
                  : PortMap.Udp.Mapped is var (uh, up) ? $" Fast link: open on {uh}:{up}, the way in on phone networks."
                  : " Fast link: your router didn't forward it, so phone networks may stall the connection. Turn on UPnP in the router, or forward UDP 52386 (Triage's front gate) to this PC.";
        rows.Add(Row("From anywhere", away, Ui.T(door is var (_, p2) ? $"port {p2}" : "", 11, color: Look.Secondary, mono: true)));
        rows.Add(Row("Stay reachable", $"This PC never goes to sleep while {Phone.Word} access is on, so your {Phone.Word} can always get in. The screen still turns off. Also on your {Phone.Word}.",
            Switch(Store.Bool("remote.keepAwake"), on => { r.SetKeepAwake(on, "This PC"); Render(); })));
        // iCloud is for iPhones only, and only in builds that have it set up
        if (CloudKitWeb.Shared.Configured && Phone.ShowICloud)
            rows.Add(Row("iCloud (optional)", cloud.PublicAddress != null ? $"{cloud.Status} · internet address {cloud.PublicAddress}" : cloud.Status, signIn));
        rows.Add(Row("Status", r.KeepAwake ? $"{r.Status} · staying reachable" : r.Status, Ui.T(r.Listening ? $"port {r.Port}" : "", 11, color: Look.Secondary, mono: true)));
        rows.Add(Row("This PC is called", $"Your {Phone.Word} shows this name, with a Windows badge, in its list of computers", Ui.T(RemoteServer.ComputerName, 13, FontWeights.SemiBold)));
        var ips = Bonjour.LanAddresses().Select(a => a.ToString()).ToList();
        rows.Add(Row("This PC's address", $"Not in your {Phone.Word}'s list? Tap “Not listed? Type its address” there and enter this.",
            Ui.T(ips.Count == 0 ? "no network" : string.Join("  ·  ", ips), 13, FontWeights.SemiBold, Look.Accent, mono: true)));
        if (netCategory == null && !checkingNet) { checkingNet = true; Work(() => Platform.PowerShell("(Get-NetConnectionProfile | Select-Object -ExpandProperty NetworkCategory) -join ','", 8000).Trim(), c => { netCategory = c; checkingNet = false; Render(); }); }
        var isPublic = netCategory?.Contains("Public") == true;
        rows.Add(Row($"Let your {Phone.Word} in",
            isPublic ? $"Windows has this network marked Public. Opening Triage's ports lets your {Phone.Word} in on every kind of network (Windows asks for permission); the network stays Public, so other apps stay shut off on café Wi-Fi."
                     : netCategory == null ? "Checking this network…" : (NetworkRepair.Last ?? $"This network is {netCategory}.") + " Triage keeps its firewall rules fixed on its own; this button is only a backup.",
            Ui.Btn(isPublic ? "Fix it" : "Open the ports", LetIn, primary: isPublic, small: true)));
        v.Children.Add(Group("Remote access", rows.ToArray()));
        AwayCheck.PublicNetwork = netCategory == null ? null : isPublic;
        v.Children.Add(AwayGroup());
        v.Children.Add(GetPhone.Card().Also(c => c.Margin = new Thickness(0, 0, 0, 18)));
        v.Children.Add(Pro.IsUnlocked ? AiAlertsGroup() : Pro.Card("AI alerts", compact: true).Also(c => c.Margin = new Thickness(0, 0, 0, 18)));

        var connectedNames = r.ConnectedNames();
        var devices = r.DevicesSnapshot().Select(d =>
        {
            var online = connectedNames.Contains(d.Name);
            var kind = d.Model != null ? d.Model + " · " : d.IsAndroid ? "Android · " : "";
            return Row(d.Name, kind + $"Paired {DateTimeOffset.FromUnixTimeSeconds((long)d.Paired).LocalDateTime:MMM d, yyyy}" + (online ? " · connected now" : d.LastSeen is double ls ? $" · last seen {SearchPage.Ago(ls)}" : ""),
                Ui.H(10,
                    // with View only for everyone there's nothing to limit
                    r.Mode == RemoteMode.Full
                        ? Ui.Segments(new List<(bool, string)> { (true, "View only"), (false, "Full control") }, d.ViewOnly == true, only => { r.SetViewOnly(d, only); Render(); })
                        : new Border(),
                    Ui.Btn("Remove", () => { if (MessageBox.Show($"Remove {d.Name}? It will need the code again to connect.", "Triage", MessageBoxButton.OKCancel) == MessageBoxResult.OK) { r.Forget(d); Render(); } }, small: true)));
        }).ToList();
        if (devices.Count == 0) devices.Add(Row("None yet", $"Open Triage on your phone. This PC shows a 6-digit code to type in.", null));
        v.Children.Add(Group("Paired phones", devices.ToArray()));
        // answering Windows approval prompts from the phone: needs the installer's box, then a one-time scan
        var helper = Triage.Remote.SecureDesk.Available;
        var scannedPhones = Triage.Remote.SecureDesk.Phones;
        v.Children.Add(Group("Windows prompts", Row("Answer them from your phone",
            !helper ? "Off. Windows only lets the real mouse and keyboard answer its approval and sign-in prompts, the lock screen included. Turn on adds a small Triage service that can (Windows asks once), then you scan a code with your phone."
            : scannedPhones == 0 ? "Ready. Click Set up: this PC shows a code on a screen of its own (like Windows' approval screen, nothing else can see it), and you scan it with your phone in Triage."
            : $"On for {scannedPhones} phone{(scannedPhones == 1 ? "" : "s")}. Only a phone that scanned this PC's code can answer its prompts. Set up adds another phone; on its screen, Delete removes every phone set up before.",
            helper ? (UIElement)Ui.Btn("Set up", () =>
            {
                if (Triage.Remote.SecureDesk.Enroll(Triage.Remote.RemoteServer.MacID)) Shell.Toast("Scan the code with your phone");
                else Shell.Toast("Couldn't show the code. Try again in a few minutes.");
            }, small: true) : Ui.Btn("Turn on", TurnOnHelper, small: true))));

        // what happened lives in its own tab now: Settings › Connection Log
        return v;
    }

    /// Adds the prompt helper service (what the installer's box does), behind Windows' one Yes/No prompt.
    void TurnOnHelper()
    {
        var exe = Environment.ProcessPath ?? "";
        // the service runs as the system: only from a folder that needs administrator rights to change
        var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        if (!exe.StartsWith(pf + System.IO.Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
        {
            MessageBox.Show("The prompt helper runs as Windows itself, so it only works from Triage installed in Program Files. Install Triage from triage.alenlvovich.com, then turn it on here.", "Triage");
            return;
        }
        var q = exe.Replace("'", "''");
        var script = $"$e = Get-Service TriageDesk -EA SilentlyContinue; " +
                     $"if ($e) {{ sc.exe config TriageDesk binPath= ('\"' + '{q}' + '\" --service') start= auto | Out-Null }} " +
                     $"else {{ New-Service -Name TriageDesk -BinaryPathName ('\"' + '{q}' + '\" --service') -StartupType Automatic -DisplayName 'Triage prompt helper' -Description 'Lets phones you set up in Triage answer Windows approval and sign-in prompts.' | Out-Null }}; " +
                     "Start-Service TriageDesk";
        var encoded = Convert.ToBase64String(System.Text.Encoding.Unicode.GetBytes(script));
        try
        {
            var p = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("powershell.exe", $"-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand {encoded}")
                { Verb = "runas", UseShellExecute = true, WindowStyle = System.Diagnostics.ProcessWindowStyle.Hidden });
            Shell.Toast("Turning on the prompt helper…");
            Work(() => { p?.WaitForExit(30_000); System.Threading.Thread.Sleep(6_000); return Triage.Remote.SecureDesk.Available; }, ok =>
            {
                Shell.Toast(ok ? "Prompt helper on. Click Set up and scan the code with your phone." : "It didn't start. Try Turn on again in a minute.");
                Render();
            });
        }
        catch (System.ComponentModel.Win32Exception) { Shell.Toast("Windows asked for permission and didn't get it. Click Turn on to try again."); }
    }

    static string When(double t) => DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime.ToString("MMM d, h:mm:ss tt");

    /// Words that mean something went wrong, so those lines stand out in the log.
    static bool Trouble(string a) =>
        new[] { "didn't", "couldn't", "failed", "unavailable", "refused", "blocked", "no answer", "lost", "wrong", "denied" }
            .Any(w => a.Contains(w, StringComparison.OrdinalIgnoreCase));

    string logFilter = "all";

    /// Settings › Connection Log: everything the phone link did, newest first, with problems in orange.
    UIElement ConnectionLog()
    {
        var r = RemoteServer.Shared;
        var all = r.LogSnapshot().OrderByDescending(e => e.T).ToList();
        var shown = logFilter switch
        {
            "trouble" => all.Where(e => Trouble(e.Action)).ToList(),
            "phones" => all.Where(e => e.Device is not ("Internet" or "This PC")).ToList(),
            _ => all,
        };
        var v = new StackPanel();
        var bar = new WrapPanel { Margin = new Thickness(0, 0, 0, 12) };
        foreach (var (id, label) in new[] { ("all", "Everything"), ("phones", "Devices"), ("trouble", "Failed connections") })
        {
            var b = Ui.Btn(label, () => { logFilter = id; Render(); }, primary: logFilter == id, small: true);
            b.Margin = new Thickness(0, 0, 8, 0);
            bar.Children.Add(b);
        }
        var copy = Ui.Btn("Copy", () =>
        {
            var text = string.Join(Environment.NewLine, shown.Select(e => $"{When(e.T)}  {e.Device}  {e.Action}"));
            try { Clipboard.SetText(text.Length == 0 ? "(empty)" : text); Shell.Toast("Copied the log"); } catch { Shell.Toast("Couldn't copy"); }
        }, icon: "doc.on.doc", small: true);
        copy.Margin = new Thickness(16, 0, 8, 0);
        bar.Children.Add(copy);
        bar.Children.Add(Ui.Btn("Clear", () => { r.ClearLog(); Shell.Toast("Log cleared"); }, small: true));
        v.Children.Add(bar);
        var rows = shown.Take(300).Select(e => Trouble(e.Action)
            ? Ui.Row(Ui.V(2, Ui.T(e.Action, 13, FontWeights.Medium, Look.Warn, wrap: true).Also(t => t.MaxWidth = 720),
                Ui.T($"{e.Device} · {When(e.T)}", 11, color: Look.Secondary)), null)
            : Row(e.Action, $"{e.Device} · {When(e.T)}", null)).ToList();
        if (rows.Count == 0) rows.Add(Row(logFilter == "trouble" ? "No failed connections" : "Nothing yet", "It fills in as phones connect and leave.", null));
        v.Children.Add(Group($"{shown.Count} of the last {all.Count} events", rows.ToArray()));
        return v;
    }

    string? netCategory; bool checkingNet;

    // MARK: Ready for away?

    /// Two ticks before you leave home: reachable from outside, and Windows' firewall letting Triage in. Each red one
    /// says why in one sentence and has a Fix button, because neither can be fixed from the phone.
    UIElement AwayGroup()
    {
        var c = AwayCheck.Now();
        var r = RemoteServer.Shared;
        UIElement Tick(bool ok, UIElement? fix) => Ui.H(10, ok ? new Border() : fix ?? new Border(),
            Ui.Icon(ok ? "checkmark.circle" : "xmark.circle", 16, ok ? Look.Good : Look.Heat).Also(i => System.Windows.Automation.AutomationProperties.SetName(i, ok ? "Ready" : "Not ready")));
        UIElement? reachFix = r.Mode == RemoteMode.Off ? Ui.Btn("Turn on", () => { r.Mode = RemoteMode.View; Render(); }, small: true)
            : AwayCheck.AnywhereSetting == false ? null
            : Ui.Btn("Check again", () =>
            {
                PortMap.Udp.Stop(); PortMap.Tcp.Stop();
                PortMap.Udp.Start(Ports.Quic); if (r.Port > 0) PortMap.Tcp.Start(r.Port);
                var t = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(4) };
                t.Tick += (_, _) => { t.Stop(); Render(); };
                t.Start();
            }, small: true);
        return Group("Ready for away?",
            Row(c.Ready ? "Works away from home ✓" : "Only works on home Wi-Fi for now",
                c.Ready ? $"Your {Phone.Word} can reach this PC from anywhere." : "Fix the red ones before you leave. They can't be fixed from your phone.", null),
            Row("Reachable from outside", c.Reachable ? null : c.ReachWhy, Tick(c.Reachable, reachFix)),
            Row("Windows firewall lets Triage in", c.Firewall ? null : c.FirewallWhy, Tick(c.Firewall, Ui.Btn("Fix", LetIn, small: true))));
    }

    // MARK: AI alerts

    internal static string CmdDir => System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Triage", "bin");
    internal static string CmdFile => System.IO.Path.Combine(CmdDir, "triage.cmd");
    static string Exe => Flavor.Exe;
    string? aiSaid;

    UIElement AiAlertsGroup()
    {
        var installed = Flavor.IsStore || System.IO.File.Exists(CmdFile);   // the Store package's triage.exe alias is already on PATH
        var exe = Exe.Replace('\\', '/');
        var hook = "{\n  \"hooks\": {\n    \"Notification\": [\n      {\n        \"matcher\": \"permission_prompt|idle_prompt|elicitation_dialog\",\n" +
                   "        \"hooks\": [\n          { \"type\": \"command\", \"command\": \"\\\"" + exe + "\\\" notify --from \\\"Claude Code\\\"\" }\n        ]\n      }\n    ]\n  }\n}";
        var rows = new List<UIElement>
        {
            Flavor.IsStore ? Row("The triage command", "Ready. Windows puts triage on your PATH for you. Open a new terminal to use it.", null) :
            Row("The triage command", installed ? $"Installed in {Platform.Tilde(CmdDir)} and added to your PATH. Open a new terminal to use it."
                    : "Adds triage to your PATH (just for you, no admin needed).",
                installed ? Ui.Btn("Remove", () => { aiSaid = UninstallCommand(); Render(); }, small: true)
                          : Ui.Btn("Install command", () => { aiSaid = InstallCommand(); Render(); }, primary: true, small: true)),
        };
        if (aiSaid != null) rows.Add(Row(aiSaid, null, null));
        rows.AddRange(ConnectAiRows());
        rows.AddRange(PingPrefRows());
        rows.Add(CommandBox("Any other agent: put this line in its instructions", AiConnect.Line));
        rows.Add(CommandBox("Send an alert yourself", (installed ? "triage" : $"\"{Exe}\"") + " notify \"Waiting at a sign-in\""));
        var cloudHint = !Phone.HasIPhone ? $"Reaches your {Phone.Word} even with Triage closed there, through Triage push."
            : CloudKitWeb.Shared.HasToken ? $"With Triage closed on the {Phone.Word}, alerts go through your iCloud."
            : CloudKitWeb.Shared.Configured ? $"Arrives while Triage is open on your {Phone.Word}. To reach it when it's closed, sign in to iCloud above."
            : $"Arrives while Triage is open on your {Phone.Word}.";
        rows.Add(Row("Try it", AiAlerts.Shared.Last ?? cloudHint, Ui.Btn("Send a test", async () => { await AiAlerts.Shared.SendTest(); Render(); }, small: true)));
        // the test always goes out; real pings follow the away rule, so say it right here
        rows.Add(Row(AiSetup.AwayRule + (AiPrefs.AwaySeconds == 0 ? "" : " Change this under Automatic pings."),
            CloudKitWeb.Shared.HasToken || !Phone.HasIPhone || !CloudKitWeb.Shared.Configured ? null : "To get alerts with the phone app closed, sign in to iCloud above with the same Apple Account as your iPhone.", null));
        return Group("AI alerts", rows.ToArray());
    }

    string? connectSaid;

    /// What agents may ping you for, your own rule, and quiet hours. Saved choices rewrite every connected tool's skill and note.
    IEnumerable<UIElement> PingPrefRows()
    {
        yield return Row("Answer from your phone", $"When Claude Code or Codex asks to run something, your {Phone.Word} shows exactly what, with Approve and Deny. It needs Full control, and it only asks your {Phone.Word} while you're away from this PC. Codex asks you to look at the new hook once, the next time you open it.",
            Switch(AiPrefs.Answer, on => { AiPrefs.Answer = on; Render(); }));
        if (AiPrefs.Answer)
            yield return Row("Send the next instruction", "When one of them finishes while you're away, it waits up to an hour for your reply. Touch this PC and it lets go.", Switch(AiPrefs.Reply, on => AiPrefs.Reply = on));
        yield return Row("Passwords and admin prompts", $"If a password box, a sign-in page, or an admin prompt is waiting and nobody's at this PC, your {Phone.Word} hears, whichever AI or app brought it up. Triage only sees that it's there and which app it's in, never what's in the box. Codes and CAPTCHAs are caught when the page's name says so.",
            Switch(SignInWatch.On, on => SignInWatch.On = on));
        foreach (var k in AiPrefs.Kinds)
        {
            var (title, hint) = AiPrefs.Labels[k.Id];
            var id = k.Id;
            yield return Row(title, hint, Switch(AiPrefs.Allowed(id), on => AiPrefs.SetAllowed(id, on)));
        }
        yield return Row("Automatic pings", "Claude Code and Codex ping on their own whenever they stop and wait for you. To keep your desk quiet, they only buzz your phone once you've been away from this PC for:", AiSetup.AwayPicker());

        var fin = new ComboBox { Width = 170, FontSize = 12 };
        foreach (var (tag, label) in new[] { ("never", "Never"), ("asked", "Only when I ask"), ("always", "Always") })
            fin.Items.Add(new ComboBoxItem { Content = label, Tag = tag, IsSelected = AiPrefs.Finished == tag });
        fin.SelectionChanged += (_, _) => { if (fin.SelectedItem is ComboBoxItem c && c.Tag is string t) AiPrefs.Finished = t; };
        yield return Row("When a long task finishes", "Long means more than a few minutes.", fin);

        var rule = new TextBox { Text = AiPrefs.Rule, Width = 280, FontSize = 12, Padding = new Thickness(6, 4, 6, 4) };
        rule.LostFocus += (_, _) => { if (AiPrefs.Clean(rule.Text) != AiPrefs.Rule) AiPrefs.Rule = rule.Text; };
        rule.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) AiPrefs.Rule = rule.Text; };
        yield return Row("Your own rule", "In your words; it comes before everything above. For example: Never ping me about work repos. Or: Always ping before any git push.", rule);

        ComboBox Times(int value, Action<int> set)
        {
            var c = new ComboBox { Width = 80, FontSize = 12 };
            for (var m = 0; m < 24 * 60; m += 30) c.Items.Add(new ComboBoxItem { Content = AiPrefs.Hhmm(m), Tag = m, IsSelected = m == value - value % 30 });
            c.SelectionChanged += (_, _) => { if (c.SelectedItem is ComboBoxItem i && i.Tag is int m) { set(m); Render(); } };
            return c;
        }
        var quiet = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        if (AiPrefs.QuietOn)
        {
            quiet.Children.Add(Times(AiPrefs.QuietStart, m => AiPrefs.QuietStart = m));
            quiet.Children.Add(new TextBlock { Text = "to", Margin = new Thickness(6, 0, 6, 0), VerticalAlignment = VerticalAlignment.Center, Foreground = Look.Secondary });
            quiet.Children.Add(Times(AiPrefs.QuietEnd, m => AiPrefs.QuietEnd = m).Also(x => x.Margin = new Thickness(0, 0, 10, 0)));
        }
        quiet.Children.Add(Switch(AiPrefs.QuietOn, on => { AiPrefs.QuietOn = on; Render(); }));
        yield return Row("Quiet hours", AiPrefs.QuietOn
                ? $"Triage holds alerts from {AiPrefs.Hhmm(AiPrefs.QuietStart)} to {AiPrefs.Hhmm(AiPrefs.QuietEnd)} and sends them when quiet hours end. Triage enforces this itself, whatever the agent does."
                : "Hold alerts overnight and send them in the morning.", quiet);
    }

    /// "Connect your AI": each AI tool found on this PC, one button to tell it how to reach the iPhone.
    IEnumerable<UIElement> ConnectAiRows()
    {
        AiConnect.Exe = Exe;
        var found = AiConnect.Found();
        var open = found.Where(t => t.File != null && !AiConnect.IsConnected(t)).ToList();
        if (open.Count > 0)
            yield return Row("Connect your AI", null, Ui.Btn("Connect all", () => { if (!System.IO.File.Exists(CmdFile)) InstallCommand(); connectSaid = AiConnect.ConnectAll(); Render(); }, primary: true, small: true));
        foreach (var t in found)
        {
            UIElement? control = null;
            if (t.File != null)
                control = AiConnect.IsConnected(t)
                    ? Ui.Btn("Disconnect", () => { AiConnect.Disconnect(t); connectSaid = null; Render(); }, small: true)
                    : Ui.Btn("Connect", () => { connectSaid = AiConnect.Connect(t) ? $"Connected {t.Name}." : $"Couldn't write to {t.Name}'s instructions; copy the line below instead."; Render(); }, small: true);
            var hint = string.Join(" ", new[] { t.Hint, t.Id == "codex" ? AiConnect.CodexNote : null }.Where(x => x != null));
            yield return Row(t.Name + (AiConnect.IsConnected(t) ? "  ·  connected" : ""), hint, control);
            // a visible status line: "Last ping from Claude Code: skipped — you were at the PC (12:41 PM)"
            if (AiSetup.LastLine(t.Name) is { } line)
                yield return Row(line, null, new System.Windows.Shapes.Ellipse { Width = 8, Height = 8, Fill = line.Contains("skipped") || line.Contains("not sent") ? Look.Heat : Look.Good });
        }
        if (connectSaid != null) yield return Row(connectSaid, null, null);
    }

    UIElement CommandBox(string title, string text)
    {
        var code = new TextBox
        {
            Text = text, IsReadOnly = true, TextWrapping = TextWrapping.Wrap, BorderThickness = new Thickness(0), Background = Look.Faint, Foreground = Look.Text,
            FontFamily = new FontFamily("Consolas"), FontSize = 11.5, Padding = new Thickness(8, 6, 8, 6), Margin = new Thickness(0, 6, 0, 0),
        };
        var copy = Ui.Btn("Copy", () => { try { Clipboard.SetText(text); Shell.Toast("Copied"); } catch { } }, small: true);
        return Ui.V(0, Ui.Row(Ui.T(title, 12, color: Look.Secondary, wrap: true), copy), code).Also(x => x.Margin = new Thickness(0, 6, 0, 6));
    }

    /// A tiny triage.cmd that runs this Triage.exe (cmd waits for it, so exit codes and output come back), in a folder
    /// added to this user's PATH. No admin rights, nothing outside your own profile.
    internal static string InstallCommand()
    {
        if (Flavor.IsStore) return "Ready. Windows puts triage on your PATH for the Store version.";   // the package's app alias; no shim, no PATH write
        try
        {
            System.IO.Directory.CreateDirectory(CmdDir);
            System.IO.File.WriteAllText(CmdFile, $"@echo off\r\n\"{Exe}\" notify %*\r\nexit /b %ERRORLEVEL%\r\n");
            using var env = Registry.CurrentUser.CreateSubKey("Environment");
            var path = env.GetValue("Path", "", RegistryValueOptions.DoNotExpandEnvironmentNames) as string ?? "";
            var parts = path.Split(';', StringSplitOptions.RemoveEmptyEntries).ToList();
            if (!parts.Any(p => string.Equals(p.TrimEnd('\\'), CmdDir, StringComparison.OrdinalIgnoreCase)))
            {
                parts.Add(CmdDir);
                env.SetValue("Path", string.Join(";", parts), RegistryValueKind.ExpandString);
                BroadcastEnvironment();
            }
            return "Installed. Open a new terminal and type: triage notify \"hello\"";
        }
        catch (Exception e) { return "Couldn't install the command: " + e.Message; }
    }

    static string UninstallCommand()
    {
        try
        {
            if (System.IO.File.Exists(CmdFile)) System.IO.File.Delete(CmdFile);
            using var env = Registry.CurrentUser.CreateSubKey("Environment");
            var path = env.GetValue("Path", "", RegistryValueOptions.DoNotExpandEnvironmentNames) as string ?? "";
            var parts = path.Split(';', StringSplitOptions.RemoveEmptyEntries).Where(p => !string.Equals(p.TrimEnd('\\'), CmdDir, StringComparison.OrdinalIgnoreCase)).ToList();
            env.SetValue("Path", string.Join(";", parts), RegistryValueKind.ExpandString);
            BroadcastEnvironment();
            return "Removed.";
        }
        catch (Exception e) { return "Couldn't remove it: " + e.Message; }
    }

    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, IntPtr wParam, string lParam, uint flags, uint timeout, out IntPtr result);

    /// New terminals pick up the PATH change without signing out.
    static void BroadcastEnvironment() => SendMessageTimeout((IntPtr)0xffff, 0x001A, IntPtr.Zero, "Environment", 0x0002, 2000, out _);

    /// Mark the network Private and add the firewall rules, in one elevated step (Windows shows its own permission prompt).
    void LetIn()
    {
        // Public network: Triage's own rules (profile=any) go in through Windows' prompt; the network is never turned
        // Private, which would also open it up for every other app. Otherwise the repair task fixes them with no prompt.
        if (netCategory?.Contains("Public") != true)
        {
            Work(() => NetworkRepair.RunTask(), ok =>
            {
                if (ok) { _ = NetworkRepair.CheckAsync(); Shell.Toast($"Done. Try connecting from your {Phone.Word} again."); Render(); }
                else LetInElevated();
            });
            return;
        }
        LetInElevated();
    }

    void LetInElevated()
    {
        var exe = Environment.ProcessPath;
        var script = string.Join("; ", new[]
        {
            // only block rules for this very Triage.exe, never for another file that happens to be called that
            $"Get-NetFirewallApplicationFilter | Where-Object {{ $_.Program -eq '{exe}' }} | Get-NetFirewallRule | Where-Object {{ $_.Action -eq 'Block' }} | Remove-NetFirewallRule",
            "netsh advfirewall firewall delete rule name=Triage",
            $"netsh advfirewall firewall add rule name=Triage dir=in action=allow program='{exe}' enable=yes profile=any",
            "netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=TCP localport=52384 enable=yes profile=any",
            "netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=UDP localport=52385 enable=yes profile=any",
            "netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=UDP localport=52386 enable=yes profile=any",
            "netsh advfirewall firewall add rule name=Triage dir=in action=allow protocol=UDP localport=5353 enable=yes profile=any",
        });
        try
        {
            var p = Process.Start(new ProcessStartInfo("powershell.exe", $"-NoProfile -WindowStyle Hidden -Command \"{script}\"") { Verb = "runas", UseShellExecute = true, WindowStyle = ProcessWindowStyle.Hidden });
            Work(() => p?.WaitForExit(30_000), () => { netCategory = null; Shell.Toast($"Done. Try connecting from your {Phone.Word} again."); Render(); });
        }
        catch { Shell.Toast("Windows didn't allow it. You can say Yes to the prompt next time."); }
    }

    // MARK: Files

    UIElement FilesTab()
    {
        var v = new StackPanel();
        v.Children.Add(Header("Files", "How the file manager starts out."));
        v.Children.Add(Group("Browsing",
            Row("Show hidden files", "Hidden and system files", Switch(Store.Bool("files.hidden"), x => Store.Set("files.hidden", x))),
            Row("Folders first", "When sorting by name", Switch(Store.Bool("files.foldersFirst", true), x => Store.Set("files.foldersFirst", x))),
            Row("Open PDFs in Triage", "Double-clicking a PDF opens the PDF Editor instead of your default app", Switch(Store.Bool("files.pdfInTriage"), x => Store.Set("files.pdfInTriage", x))),
            Row("Start in", null, Ui.Segments(new List<(string, string)> { ("list", "List"), ("icons", "Icons") }, Store.Str("files.view") ?? "list", x => { Store.Set("files.view", x); Render(); }))));
        v.Children.Add(Group("Free Up Space",
            Row("Auto-empty Triage's clears after 7 days", "Your own files go to the Recycle Bin so you can undo, and your disk gets the space back when they're emptied. With this on, Triage empties just its own clears a week later. The rest of the Recycle Bin is left alone.",
                Switch(RecycleKeeper.AutoEmpty, x => RecycleKeeper.AutoEmpty = x))));
        return v;
    }

    // MARK: Shortcuts

    UIElement Shortcuts()
    {
        var keys = new (string what, string hint, string key)[]
        {
            ("Search", "From any page", "Ctrl+K or Ctrl+F"), ("Back / Forward", "Mouse side buttons work too", "Alt+← / Alt+→"),
            ("Pages", "Home, Heart, Files, Space, Apps, Tools", "Ctrl+1 … Ctrl+6"), ("Settings", "", "Ctrl+,"), ("Help", "", "F1"),
            ("Files: quick preview", "Space again or Esc closes it", "Space"), ("Files: rename", "", "F2"), ("Files: Recycle Bin", "", "Delete"), ("Files: enclosing folder", "", "Backspace"),
            ("Files: copy / cut / paste", "", "Ctrl+C / X / V"), ("Files: duplicate", "", "Ctrl+D"), ("Files: new folder", "", "Ctrl+Shift+N"),
            ("Files: switch pane", "With two panes open", "Tab"), ("PDF: undo / save", "", "Ctrl+Z / Ctrl+S"), ("PDF: zoom", "", "Ctrl + scroll"),
        };
        var v = new StackPanel();
        v.Children.Add(Header("Shortcuts", "Keys that save you a trip to the mouse."));
        v.Children.Add(Group("Anywhere on this PC", Hotkeys.All.Select(h => Row(h.what,
            Hotkeys.Failed.Contains(h.keys) ? $"{h.keys} is taken by another app (PowerToys?), so it's off" : h.keys,
            Switch(Store.Bool("hotkey." + h.id, true), on => { Hotkeys.Set(h.id, on); Render(); }))).ToArray()));
        v.Children.Add(Group("Keys", keys.Select(k => Row(k.what, k.hint.Length == 0 ? null : k.hint, Ui.T(k.key, 12, color: Look.Secondary, mono: true))).ToArray()));
        return v;
    }

    // MARK: Advanced

    // MARK: License

    string? licenseError;

    UIElement LicenseTab()
    {
        var l = License.Shared;
        var v = new StackPanel();
        v.Children.Add(Header("License", "One price, no subscription, no account. Your key is checked on this PC, offline."));
        if (l.Revoked && l.Info is { } gone)
            v.Children.Add(Group("This key was turned off",
                Row("License " + gone.Id, "This key was revoked, usually because it was shared publicly. Triage is on the free plan now. If you bought it, reply to your receipt email and we'll send a new one.",
                    Ui.Btn("Remove key from this PC", l.Remove, small: true))));
        if (l.State == License.Kind.UpdatesEnded && l.Info is { } old)
            v.Children.Add(Group(old.Beta ? LicenseInfo.BetaEndedTitle : "Updates ended",
                Row(old.PlanName, License.EndedLine(old), old.Beta ? Ui.Btn(License.EndedButton(old), () => Pro.Ended(old), primary: true, small: true)
                    : Ui.Btn("Get Updates Forever", Pro.Renew, primary: true, small: true)),
                Row("License " + old.Id, "A renewed key replaces this one below.", Ui.Btn("Remove key from this PC", l.Remove, small: true))));
        if (l.State == License.Kind.Licensed && l.Info is { } i)
            v.Children.Add(Group("Full version", new[]
            {
                Row(i.PlanName, i.Seats, Ui.Icon("checkmark.seal.fill", 18, Look.Good)),
                l.OverSeats ? Row($"On {l.SeenOn} computers", $"This key covers {i.Computers}. Nothing stops working, but if it's on a computer you don't use any more, remove it there (Settings › License).", null) : null,
                Row("Updates", i.UpdatesLine, null),
                l.UpdatesDaysLeft is int ud ? Row($"{ud} day{(ud == 1 ? "" : "s")} of updates left", RenewReminder.Detail(Flavor.IsStore),
                    Ui.Btn("Get Updates Forever", () => { try { Platform.Open(l.RenewLink); } catch { } }, primary: ud <= 30, small: true)) : null,
                i.Founder is int n ? Row($"Founder #{n} of 1,000", "Thank you for being early.", null) : null,
                Row("License " + i.Id, $"Issued {i.Issued:MMM d, yyyy}", Ui.H(8,
                    Ui.Btn("Copy key", () => { try { Clipboard.SetText(l.KeyText ?? ""); Shell.Toast("Key copied"); } catch { Shell.Toast("Another app is using the clipboard. Try again."); } }, small: true),
                    Ui.Btn("Remove key from this PC", l.Remove, small: true))),
            }.OfType<UIElement>().ToArray()));
        else
        {
            v.Children.Add(Group("Status", l.State == License.Kind.Trial
                ? Row($"Free trial: {l.DaysLeft} day{(l.DaysLeft == 1 ? "" : "s")} left", $"Everything is on until {l.TrialEnds.ToLocalTime():MMMM d}. Then the free parts stay free: Heart, Checkup, Home, Files, and safe cleanup.", null)
                : Row("Free", $"Heart, Checkup, the tray pulse, Home, Files, and safe cleanup are yours to keep. The full version adds remote control from your {Phone.Word}, AI alerts, every tool and theme, and more.", null)));
            var box = Ui.Field("", "TRIAGE-XXXXXXXX-XXXXXXXX-…", 520);
            box.FontFamily = Look.Mono;
            box.TextWrapping = TextWrapping.Wrap;
            void Take(string text) { licenseError = l.Enter(text); if (licenseError != null) Render(); }   // a good key reloads everything (License.Changed)
            box.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) Take(box.Text); };
            var rows = new List<UIElement>
            {
                box,
                Ui.H(8, Ui.Btn("Enter Key", () => Take(box.Text), primary: true), Ui.Btn("Paste", () => Take(Clipboard.ContainsText() ? Clipboard.GetText() : "")),
                    Ui.Btn($"Buy the Full Version — {License.Price}", Pro.Buy)),
            };
            if (licenseError != null) rows.Insert(1, Ui.T(licenseError, 12, color: Look.Warn, wrap: true));
            v.Children.Add(Group("Enter key", rows.ToArray()));
        }
        v.Children.Add(Group("Plans and restore",
            Ui.T($"Full version, {License.Price} once: you, on up to 3 computers (PC or Mac), every phone, every update forever. No subscription.", 12, color: Look.Secondary, wrap: true),
            Ui.T($"Already have the full version on another computer? Connect your {Phone.Word} to it, then to this PC, and the key comes along by itself. Or copy it there (Settings › License › Copy key), or from your receipt email, and paste it here. Bought it on your {Phone.Word}? Open Triage there › Settings › Full version › Unlock this computer.", 12, color: Look.Secondary, wrap: true)));
        return v;
    }

    UIElement Advanced()
    {
        var v = new StackPanel();
        var me = Process.GetCurrentProcess();
        v.Children.Add(Header("Advanced", "For tinkerers."));
        v.Children.Add(Group("Performance",
            Row("Triage right now", "Its own memory use, the same number Task Manager shows", Ui.T($"{Fmt.Mem(me.PrivateMemorySize64)} · {me.Threads.Count} threads", 12, mono: true)),
            Row("Settings folder", Platform.Tilde(Store.Dir), Ui.Btn("Open", () => Platform.Open(Store.Dir), small: true))));
        if (!Flavor.IsStore && (StoreMove.Folder != null || StoreMove.StoreInstalled))
            v.Children.Add(Group("Microsoft Store version",
                StoreMove.Folder != null ? Row("Bring everything over",
                    (StoreMove.Done ? "Done once already. Doing it again copies anything the Store version saved since. " : "") +
                    $"Your license key, settings, and paired {Phone.Word}s move to this version, and the Store version closes. Triage restarts.",
                    Ui.Btn("Bring over", () =>
                    {
                        if (MessageBox.Show("Close the Microsoft Store version, bring its key, settings, and phones here, and restart Triage?", "Triage", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
                        if (!StoreMove.QuitStore()) { Shell.Toast("The Store version didn't close. Close it from the tray, then try again."); return; }
                        var (_, err) = StoreMove.Copy();
                        if (err != null) { Shell.Toast(err); return; }
                        // a fresh start reads the copied settings; the new process waits for this one to let go
                        Process.Start(new ProcessStartInfo(Environment.ProcessPath!, $"--wait-pid {Environment.ProcessId}") { UseShellExecute = true });
                        ((TriageApplication)Application.Current).Quit();
                    }, primary: !StoreMove.Done, small: true)) : null,
                StoreMove.StoreInstalled ? Row("Uninstall the Store version", "Only one Triage runs at a time, so keep one. Bring everything over first: uninstalling deletes the Store version's own copy.",
                    Ui.Btn("Uninstall", () =>
                    {
                        if (MessageBox.Show("Uninstall Triage from the Microsoft Store version on this PC?", "Triage", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
                        StoreMove.QuitStore();
                        Work(() => StoreMove.Uninstall(), why => { Shell.Toast(why == null ? "Uninstalled the Microsoft Store version." : "Windows didn't uninstall it: " + why); Render(); });
                    }, small: true)) : null));
        v.Children.Add(Group("Diagnostics",
            Row("Export diagnostics", $"One text file to send when something won't connect: versions, how remote access is set up, which ways in are open, paired {Phone.Word}s, and the Connection Log. No key, secrets, or files.",
                Ui.Btn("Export…", () =>
                {
                    var d = new SaveFileDialog { FileName = $"Triage diagnostics {DateTime.Now:yyyy-MM-dd HHmm}.txt", Filter = "Text|*.txt", InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.Desktop) };
                    if (d.ShowDialog() != true) return;
                    try { File.WriteAllText(d.FileName, Diagnostics.Build()); Shell.Toast("Saved diagnostics"); Platform.Reveal(d.FileName); }
                    catch (Exception e) { Shell.Toast("Couldn't save: " + e.Message); }
                }, small: true))));
        var restartNote = $"Takes effect when Triage restarts. Turn things off only to narrow down a {Phone.Word} that won't connect from away.";
        UIElement NetSwitch(string key) => Switch(Store.Bool(key, true), on => { Store.Set(key, on); Shell.Toast("Restart Triage to apply"); });
        v.Children.Add(Group("Remote access network",
            Row("Triage's introducer", $"Lets a {Phone.Word} away from home ask this PC to open the way in, through any router. " + restartNote, NetSwitch("net.introducer")),
            Row("Front gate (UDP 52386)", "Where phones come in from the internet: it opens the router toward them and passes them to the door.", NetSwitch("net.gate")),
            Row("Use IPv6", "Direct connections over IPv6, the most reliable way on cellular when your internet has it.", NetSwitch("net.ipv6")),
            Row("Ask the router to open ports", "UPnP and NAT-PMP. Harmless when the router ignores it.", NetSwitch("net.router")),
            Row("Restart Triage", "Applies the switches above.", Ui.Btn("Restart", () =>
            {
                Process.Start(new ProcessStartInfo(Environment.ProcessPath!, $"--wait-pid {Environment.ProcessId}") { UseShellExecute = true });
                ((TriageApplication)Application.Current).Quit();
            }, small: true))));
        var idle = RemoteServer.FullControlIdleMinutes;
        var idleChoices = new[] { (0, "Never"), (15, "15 minutes"), (60, "1 hour"), (240, "4 hours"), (1440, "1 day"), (-1, "Custom…") };
        var custom = idle > 0 && idleChoices.All(c => c.Item1 != idle);
        var idleBox = new ComboBox { Width = 140 };
        foreach (var (m, label) in idleChoices) idleBox.Items.Add(new ComboBoxItem { Content = label, Tag = m, IsSelected = m == idle || (m == -1 && custom) });
        // Custom: a number and a unit (minutes, hours, days), saved as you type
        var amount = new TextBox { Width = 56, Height = 28, VerticalContentAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 6, 0) };
        var unit = new ComboBox { Width = 96 };
        foreach (var (u, label) in new[] { (1, "minutes"), (60, "hours"), (1440, "days") }) unit.Items.Add(new ComboBoxItem { Content = label, Tag = u });
        var (startN, startU) = idle % 1440 == 0 && idle > 0 ? (idle / 1440, 2) : idle % 60 == 0 && idle > 0 ? (idle / 60, 1) : (Math.Max(idle, 30), 0);
        amount.Text = startN.ToString(); unit.SelectedIndex = startU;
        var customRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 6, 0, 0), Visibility = custom ? Visibility.Visible : Visibility.Collapsed,
            Children = { amount, unit } };
        void SaveCustom()
        {
            if (int.TryParse(amount.Text.Trim(), out var n) && n > 0 && unit.SelectedItem is ComboBoxItem { Tag: int mult })
                RemoteServer.FullControlIdleMinutes = Math.Min(n * mult, 60 * 24 * 365);
        }
        amount.TextChanged += (_, _) => SaveCustom();
        unit.SelectionChanged += (_, _) => SaveCustom();
        idleBox.SelectionChanged += (_, _) =>
        {
            if (idleBox.SelectedItem is not ComboBoxItem { Tag: int m }) return;
            customRow.Visibility = m == -1 ? Visibility.Visible : Visibility.Collapsed;
            if (m == -1) { SaveCustom(); amount.Focus(); } else RemoteServer.FullControlIdleMinutes = m;
        };
        if (LidAwake.HasLid)
            v.Children.Add(Group("Lid",
                Row("Stay reachable with the lid closed", $"While it's plugged in, closing the lid won't sleep this PC, so your {Phone.Word} can still reach it. On battery it sleeps as usual. This is Windows' own lid setting (plugged in: Do nothing), so it stays until you turn it off here.",
                    Switch(LidAwake.On, on => { if (LidAwake.Set(on) is string err) Shell.Toast(err); else Shell.Toast(on ? "The lid won't sleep this PC while it's plugged in" : "Closing the lid sleeps this PC again"); }))));
        v.Children.Add(Group("Security",
            Row("Full control turns off after", $"With no {Phone.Word} connected for this long, Full control drops to View only, so a lost {Phone.Word} can look but not click. The Connection Log notes when it happens.",
                new StackPanel { HorizontalAlignment = HorizontalAlignment.Right, Children = { idleBox, customRow } })));
        if (CrashReports.Available)
            v.Children.Add(Group("Crash reports",
                Row("Send a report after a crash", "The kind of error, where in Triage's code, and version numbers. Never file names, screenshots, or anything you typed.",
                    Ui.Segments(new List<(string, string)> { ("ask", "Ask me"), ("always", "Always"), ("never", "Never") }, CrashReports.Choice, c => { CrashReports.Choice = c; Render(); }))));
        v.Children.Add(Group("Reset",
            Row("Reset all settings", $"Theme, tray, and page choices. Paired {Phone.Word}s, rules, and your signature stay.", Ui.Btn("Reset", () =>
            {
                if (MessageBox.Show("Reset all settings?", "Triage", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
                foreach (var k in new[] { "theme.id", "theme.mode", "theme.accent", "theme.density", "theme.textScale", "theme.glow", "theme.reduceMotion", "utilities.pinned", "files.view", "files.hidden", "heart.rate", "heart.bgrate", "apps.tab" })
                    Store.Set(k, (string?)null);
                Look.Reload();
            }, small: true))));
        v.Children.Add(Ui.T($"Triage {typeof(SettingsPage).Assembly.GetName().Version?.ToString(3)} for Windows · {Platform.OSName}", 11, color: Look.Tertiary));
        return v;
    }
}
