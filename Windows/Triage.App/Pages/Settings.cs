using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Win32;
using Triage.Cloud;
using Triage.Remote;

namespace Triage.App;

/// Settings: Appearance, Phone, Alerts, Tray, Files, AI, Privacy, Advanced, and Plan, the same nine on every computer.
public sealed class SettingsPage : PageBase
{
    string tab = "appearance";

    public static readonly NavItem[] Sections =
    {
        new("appearance", "Appearance", "appearance", "settings:appearance"), new("phone", "Phone", "phone", "settings:phone"), new("alerts", "Alerts", "alerts", "settings:alerts"), new("tray", "Tray", "computer", "settings:tray"),
        new("files", "Files", "files", "settings:files"), new("ai", "AI", "ai", "settings:ai"), new("privacy", "Privacy", "lock", "settings:privacy"), new("advanced", "Advanced", "settings", "settings:advanced"), new("plan", "Plan", "plan", "settings:plan"),
    };
    /// Where the old names went, and the group to scroll to.
    static (string tab, string? at) Find(string id) => id.IndexOf('/') is > 0 and var cut ? (Find(id[..cut]).tab, id[(cut + 1)..]) : id switch
    {
        "iphone" => ("phone", null), "log" => ("privacy", "log"), "shortcuts" => ("advanced", "shortcuts"), "updates" => ("advanced", "updates"), "license" => ("plan", null), "general" => ("tray", null), "heart" => ("advanced", "readings"),
        _ => Sections.Any(s => s.Id == id) ? (id, null) : ("appearance", null),
    };

    public SettingsPage(Shell s) : base(s)
    {
        void On(params string[] tabs) => Dispatcher.BeginInvoke(() => { if (IsLoaded && tabs.Contains(tab)) RenderKeepingScroll(); });
        RemoteServer.Shared.Changed += () => On("phone", "privacy");
        Updater.Shared.Changed += () => On("advanced");
        CloudPresence.Shared.Changed += () => On("phone");
        PortMap.Tcp.Changed += _ => On("phone");
        AiAlerts.Shared.Changed += () => On("ai");
        ConnectorStore.Shared.Changed += () => On("ai"); Webhooks.Shared.Changed += () => On("ai");
    }

    public override void Reopen(string route)
    {
        // back to Settings itself: a theme that lists the sections shows the list again
        var back = route == "settings" && was.StartsWith("settings:"); was = route;
        if (back) { if (IsLoaded) Render(); else Child = null; }
        if (!route.StartsWith("settings:")) return;
        (tab, jump) = Find(route[9..]);
        if (IsLoaded) Render(); else Child = null;      // drawn when it's shown, not left on the section from last time
    }
    string? jump; string was = "settings";

    protected override UIElement Build()
    {
        var body = tab switch { "phone" => PhoneTab(), "alerts" => AlertsTab(), "tray" => TrayTab(), "files" => FilesTab(), "ai" => AiTab(), "privacy" => PrivacyTab(), "advanced" => Advanced(), "plan" => Plan(), _ => Appearance() };
        var col = new StackPanel(); foreach (var b in body) if (b != null) col.Children.Add(b);
        if (col.Children.Count > 0 && col.Children[0] is FrameworkElement first) first.Margin = new Thickness(first.Margin.Left, 0, first.Margin.Right, first.Margin.Bottom);
        if (jump is { } at && col.Children.OfType<FrameworkElement>().FirstOrDefault(e => e.Uid == at) is { } to) Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Loaded, () => to.BringIntoView(new Rect(0, 0, 1, Math.Max(1, ActualHeight - 140))));
        jump = null;
        return Ui.Page("Settings", null, null, null, new[] { Skin.Current.Tabs(Sections, tab, t => { tab = t; Render(); }, col) }, fill: true);
    }

    // MARK: Building blocks

    static UIElement Group(string title, string? note, params UIElement?[] rows) => Ui.Section(title, note, Ui.Rows(rows));
    static UIElement At(string id, UIElement e) { e.Uid = id; return e; }
    static UIElement Row(string title, string? hint, UIElement? control = null) => Ui.Setting(title, hint, control);
    static UIElement Flip(string title, string? hint, bool on, Action<bool> set) => Ui.Setting(title, hint, Ui.Toggle("", on, set, title));
    static UIElement Say(string text) => Ui.T(text, 13, color: Look.Secondary);

    // MARK: Appearance

    IEnumerable<UIElement?> Appearance()
    {
        yield return Ui.Section("Theme", null, Ui.Grid(196, 14, AppTheme.All.Select(t => (UIElement)new ThemeCard(t, Triage.Theme.ID == t.Id, () => { if (License.AllowsTheme(t.Id) || Pro.Allow("Every theme")) Triage.Theme.ID = t.Id; }))));
        var skin = Skin.Current;
        if (skin.Extras.Count > 0) yield return Group("Extras", $"Only in {Look.Theme.Name}. Turn off what you don't want.", new[] { skin.Slot("settings.first", this) }.Concat(skin.Extras.Select(x => Flip(x.Title, x.About, skin.IsOn(x.Id), on => { Store.Set($"extra.{skin.Id}.{x.Id}", on); Look.Reload(); }))).Append(skin.Slot("settings", this)).ToArray());

        if (skin.Slot("appearance", this) is { } own) yield return own;
        var both = Look.HasModes(Look.Theme.Id); var modes = both && Ground.Pick == null;
        yield return Group("Look", null,
            Row("Light or dark", !both ? "This theme has one look of its own." : modes ? "Auto follows Windows." : "Follows your background color.", Ui.Segments(new List<(string, string)> { ("auto", "Auto"), ("light", "Light"), ("dark", "Dark") }, Store.Str("theme.mode") ?? "auto", m => { Store.Set("theme.mode", m); Look.Reload(); }).Also(x => { x.IsEnabled = modes; x.Opacity = modes ? 1 : 0.45; })),
            Row("Text size", null, Ui.Slide(0.85, 1.3, Store.Dbl("theme.textScale", 1), v => $"{v * 100:0}%", _ => { }, 200, "Text size", v => { if (Math.Abs(v - Store.Dbl("theme.textScale", 1)) < 0.001) return; Store.Set("theme.textScale", Math.Round(v, 2)); Look.Reload(); }, 0.05)),
            Row("Spacing", null, Ui.Segments(new List<(string, string)> { ("compact", "Compact"), ("normal", "Normal"), ("roomy", "Roomy") }, Store.Str("theme.density") ?? "normal", d => { Store.Set("theme.density", d); Look.Reload(); })),
            Flip("Reduce motion", "Follows Windows until you choose. The heart line stands still.", Look.ReduceMotion, x => { Store.Set("theme.reduceMotion", x); Look.Reload(); }));

        yield return At("Background", Group("Background", "Panels shift with it. If words would be hard to read on a color, Triage uses its nearest readable shade.",
            Row("Background color", "The first is the theme's own.", Swatches("theme.background", "The theme's own", null, Papery)), Wheel("theme.background"),
            Row("Invert colors", Ground.Turned switch { "smart" => "Light and dark trade places. Pictures stay as they are.", "full" => "Everything, like a photo negative.", _ => "Trade light for dark, or turn every color over." },
                Ui.Segments(new List<(string, string)> { ("", "Off"), ("smart", "Light and dark"), ("full", "Everything") }, Ground.Turned, m => { Store.Set("theme.invert", m == "" ? null : m); Renew("Background"); })),
            new[] { "theme.background", "theme.invert", "theme.accent", "theme.buttonColor", "theme.choiceColor", "theme.highlightColor" }.Any(k => Store.Str(k) != null)
                ? Row("Back to the theme's own", "Undoes every color you picked.", Ui.Btn("Use Theme Colors", () => { foreach (var k in new[] { "theme.background", "theme.invert", "theme.accent", "theme.buttonColor", "theme.choiceColor", "theme.highlightColor" }) Store.Set(k, (string?)null); wheel = ""; Renew("Background"); })) : null));
        yield return At("Wallpaper", Ui.Section("Wallpaper", "Ours are drawn in your theme's colors. Faint enough that words stay easy to read.", Wallpapers()));

        if (skin.TakesColors)
            yield return Group("Your own colors", "The first is the theme's own.",
                // one color for all resets the kinds, so "all" means all again
                Row("Everything", null, Swatches("theme.accent", "The theme's own", () => { foreach (var k in new[] { "theme.buttonColor", "theme.choiceColor", "theme.highlightColor" }) Store.Set(k, (string?)null); })), Wheel("theme.accent"),
                Row("Buttons and switches", null, Swatches("theme.buttonColor", "The same as Everything")), Wheel("theme.buttonColor"),
                Row("The picked choice", "Like Day or Week.", Swatches("theme.choiceColor", "The same as Everything")), Wheel("theme.choiceColor"),
                Row("Icons, links, and lines", null, Swatches("theme.highlightColor", "The same as Everything")), Wheel("theme.highlightColor"));

        // Home itself always stays
        UIElement Show(string title, string id) => Flip(title, null, HomePage.Shown(id), on =>
        {
            var set = (Store.Str("custom.hidden") ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries).ToHashSet();
            if (on) set.Remove(id); else set.Add(id);
            Store.Set("custom.hidden", set.Count == 0 ? null : string.Join(",", set));
            Look.Reload();
        });
        yield return Group("Show in the sidebar", null, Nav.All.Where(n => n.Id != "home").Select(n => (UIElement?)Show(n.Title, "rail." + n.Id)).ToArray());
        yield return Group("Show on Home", null, Show("Storage", "home.storage"), Show("Memory", "home.memory"), Show("Battery", "home.battery"), Show("Last 24 hours", "home.screentime"), Show("Recent files", "home.recent"));
    }

    static readonly (uint color, string name)[] Dots = { (0, ""), (0x00B49B, "Teal"), (0x0A84FF, "Blue"), (0x5E5CE6, "Indigo"), (0xBF5AF2, "Purple"), (0xFF375F, "Pink"), (0xFF453A, "Red"), (0xFF9F0A, "Orange"), (0xFFD60A, "Yellow"), (0x30D158, "Green"), (0x64D2FF, "Sky"), (0x8E8E93, "Gray") };
    static readonly (uint color, string name)[] Papery = { (0, ""), (0xFFFFFF, "White"), (0xF4E8CF, "Cream"), (0xDCE9DF, "Mint"), (0xCFE0F4, "Sky"), (0xF8D3DF, "Pink"), (0x4A2C2A, "Cocoa"), (0x0F3B3A, "Deep teal"), (0x12264F, "Navy"), (0x2D1B45, "Plum"), (0x3A3A3C, "Graphite"), (0x010101, "Black") };
    /// Which color's wheel is open.
    static string wheel = "";
    /// A new color redraws all of Triage, this page too: come back to where you were.
    void Renew(string part) { jump = part; Look.Reload(); if (IsLoaded && jump != null) Render(); }

    UIElement? Wheel(string key) => wheel != key ? null : new ColorWheel(Store.Str(key) ?? Fmt6(key == "theme.background" ? Skin.Current.T.Bg : Skin.Current.Accent), hex => { Store.Set(key, hex); Renew(key == "theme.background" ? "Background" : "Your own colors"); }) { Margin = new Thickness(0, 6, 2, 16) };
    static string Fmt6(Color c) => $"{c.R:X2}{c.G:X2}{c.B:X2}";

    UIElement Wallpapers()
    {
        var now = Ground.Paper; var own = System.IO.File.Exists(Ground.Own); var w = new WrapPanel { Margin = new Thickness(0, 6, 0, 0) };
        void Choose()
        {
            var d = new Microsoft.Win32.OpenFileDialog { Title = "Pick a picture", Filter = "Pictures|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff;*.webp;*.heic;*.wdp|All files|*.*", InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures) };
            if (d.ShowDialog() != true) return;
            if (Ground.Keep(d.FileName) is { } why) { Shell.Toast(why); return; }
            Store.Set("theme.wallpaper", "own"); Renew("Wallpaper");
        }
        void Add(string id, string title, string tip)
        {
            var on = now == id; var r = new CornerRadius(Math.Min(8, Look.Radius));
            var pic = new Border { Width = 132, Height = 82, CornerRadius = r, Background = Look.Bg, BorderBrush = on ? Look.Text : Look.Stroke, BorderThickness = new Thickness(on ? 2.5 : 1) };
            if (Ground.Image(id, true, small: true) is { } i) pic.Background = new ImageBrush(i) { Stretch = Stretch.UniformToFill }; else pic.Child = Ui.Icon(id == "" ? "close" : "picture", 18, Look.Secondary).Also(x => { x.HorizontalAlignment = HorizontalAlignment.Center; x.VerticalAlignment = VerticalAlignment.Center; });
            var v = Ui.V(5, pic, Ui.T(title, 12, on ? FontWeights.SemiBold : FontWeights.Normal));
            w.Children.Add(new Press(Part.Icon, v, () => { if (id == "own" && (on || !own)) { Choose(); return; } Store.Set("theme.wallpaper", id == "" ? null : id); Renew("Wallpaper"); }, title) { Width = double.NaN, Height = double.NaN, Padding = new Thickness(5), Margin = new Thickness(-5, 0, 13, 8), ToolTip = tip });
        }
        Add("", "None", "No wallpaper"); foreach (var (id, title, what) in Ground.Papers) Add(id, title, what); Add("own", now == "own" ? "Change Yours…" : "Your Own…", "Any picture on this PC");
        if (now == "") return w;
        return Ui.V(0, w, Row("How strong", "All the way up is as strong as it gets with words still readable.", Ui.Slide(0, 1, Ground.Strength, v => $"{v * 100:0}%", _ => { }, 200, "How strong the wallpaper is", v => { if (Math.Abs(v - Ground.Strength) < 0.001) return; Store.Set("theme.wallpaperStrength", Math.Round(v, 2)); Renew("Wallpaper"); }, 0.1)));
    }

    UIElement Swatches(string key, string firstTip, Action? also = null, (uint color, string name)[]? dots = null)
    {
        var cur = Store.Str(key); var w = Ui.H(4);
        foreach (var (a, name) in dots ?? Dots)
        {
            var on = a == 0 ? cur == null : cur == a.ToString("X6"); var c = a == 0 ? dots != null ? Skin.Current.T.Bg : Skin.Current.T.Accent : Color.FromRgb((byte)(a >> 16), (byte)(a >> 8), (byte)a);
            var dot = new System.Windows.Shapes.Ellipse { Width = 18, Height = 18, Fill = Skin.B(c), Stroke = on ? Look.Text : Look.Stroke, StrokeThickness = on ? 2.5 : 1 };
            w.Children.Add(new Press(Part.Icon, dot, () => { Store.Set(key, a == 0 ? null : a.ToString("X6")); also?.Invoke(); Renew(dots != null ? "Background" : "Your own colors"); }, a == 0 ? firstTip : name) { Width = 24, Height = 24, Padding = new Thickness(0), ToolTip = a == 0 ? firstTip : name });
        }
        var mine = cur != null && !(dots ?? Dots).Any(d => d.color.ToString("X6") == cur);
        var ring = new System.Windows.Shapes.Ellipse { Width = 20, Height = 20, Stroke = mine ? Look.Text : Look.Stroke, StrokeThickness = mine ? 2.5 : 1, Fill = new LinearGradientBrush(new GradientStopCollection { new(Colors.Red, 0), new(Colors.Gold, 0.2), new(Colors.LimeGreen, 0.4), new(Colors.DeepSkyBlue, 0.6), new(Colors.BlueViolet, 0.8), new(Colors.DeepPink, 1) }, 45) };
        var mid = new System.Windows.Shapes.Ellipse { Width = 8, Height = 8, Fill = mine && Rgb.Of(cur) is { } m ? Skin.B(Color.FromRgb((byte)m.R, (byte)m.G, (byte)m.B)) : Brushes.White };
        w.Children.Add(new Press(Part.Icon, new Grid { Children = { ring, mid } }, () => { wheel = wheel == key ? "" : key; jump = dots != null ? "Background" : "Your own colors"; Render(); }, "Any color, with a wheel") { Width = 26, Height = 26, Padding = new Thickness(0), ToolTip = "Any color" });
        return w;
    }

    // MARK: Tray: opening, closing, and the icon by the clock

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

    IEnumerable<UIElement?> TrayTab()
    {
        yield return Group("When you sign in", null,
            Flip("Open Triage", "It starts quietly in the tray.", OpensAtSignIn, on => { try { OpensAtSignIn = on; } catch (Exception e) { Shell.Toast(e.Message); } }),
            Flip("Stay in the tray", "The window waits until you click the icon.", Store.Bool("app.startHidden", true), x => Store.Set("app.startHidden", x)));
        yield return Group("The icon by the clock", "Point at it for the heart rate. Click it for the panel. Right-click it for quick things to do.",
            Row("Keep the icon in sight", "Windows hides new icons. Drag Triage out of the ^ corner onto the taskbar, or turn it on there.", Ui.Btn("Taskbar Settings", () => Platform.Open("ms-settings:taskbar"))),
            Row("When you close the window", $"Triage keeps watching this PC from the tray, and your {Phone.Word} can still reach it."),
            Row("Quit Triage", $"Nothing is watched, and your {Phone.Word} can't reach this PC, until you open it again.", Ui.Btn("Quit", TriageApplication.Current.Quit)));
        yield return Group("Getting to know it", null, Row("The tour", $"{Tour.Quick.Length} stops, about two minutes.", Ui.Btn("Take the Tour", () => Tour.Start(Shell))), Row("Everything Triage can do", "Each line takes you to its page.", Ui.Btn("Open Help", () => Help.Show(Shell))));
    }

    // MARK: Alerts: where each reading's small mark sits

    IEnumerable<UIElement?> AlertsTab()
    {
        var w = Watch.Shared; void Do(string id) { try { w.Act(id); } catch (Exception e) { Shell.Toast(e.Message); } }
        UIElement Line(string name, string id, Func<int, string> say)
        {
            var k = WatchKind.Of(id)!; var steps = k.Limits; var g = new Grid { MinHeight = 46 * Look.Density, Margin = new Thickness(0, 5, 0, 5), Uid = "setting" }; var big = Math.Max(1, Look.TextScale);
            foreach (var x in new[] { new GridLength(150 * big), new GridLength(1, GridUnitType.Star), new GridLength(1, GridUnitType.Auto), new GridLength(1, GridUnitType.Auto) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x });
            g.ColumnDefinitions[2].MinWidth = 150 * big;      // wider when a theme's letters are
            void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
            var words = Ui.T(steps.Length > 0 ? say(Watch.Limit(k)) : "", 13, color: Look.Secondary); words.Margin = new Thickness(20, 0, 0, 0);
            Put(Ui.T(name, 13).Also(t => Grid.SetColumnSpan(t, steps.Length > 1 ? 1 : 3)), 0);
            if (steps.Length > 1)
            {
                var s = new Slider { Minimum = 0, Maximum = steps.Length - 1, Value = Math.Max(0, Array.IndexOf(steps, Watch.Limit(k))), TickFrequency = 1, IsSnapToTickEnabled = true, SmallChange = 1, LargeChange = 1, MaxWidth = 420 };
                s.ValueChanged += (_, e) => { var v = steps[(int)Math.Round(e.NewValue)]; words.Text = say(v); Do($"limit:{id}:{v}"); }; AutomationProperties.SetName(s, name); Put(s, 1);
            }
            Put(words, 2); Put(Ui.Toggle("", Demo.On ? id != "cpu" : Watch.On(id), on => Do($"on:{id}:{(on ? 1 : 0)}"), name), 3);
            return g;
        }
        yield return Group("Speak up when", "These are the small marks you see on every line.",
            Line("Storage is", "disk", v => $"under {v} GB free"), Line("Memory is", "mem", v => $"over {v}% used"), Line("Heat is", "hot", v => v >= 3 ? "very hot" : "hot"), Line("Processor is", "cpu", v => $"over {v}%"),
            Line("Battery is", "battery", v => $"under {v}%"), Line("Heart is", "heart", v => $"over {v} bpm"), Line("The internet is down", "net", _ => ""));
        yield return Group("How", null,
            Flip($"Send alerts to my {Phone.Word}", License.IsUnlocked ? null : "Part of the full version. Alerts still show on this PC.", Watch.ToPhones, on => Do($"phones:{(on ? 1 : 0)}")),
            Flip("Play a sound", null, Store.Bool("alerts.sound"), on => { Store.Set("alerts.sound", on); if (on) System.Media.SystemSounds.Asterisk.Play(); }),
            Row("Try it", $"Shows an alert here, and on your {Phone.Word}.", Ui.Btn("Send a Test", () => Do("test"))),
            Row("More about alerts", "How long to wait before speaking up, and what you've been told lately.", Ui.Btn("Open Alerts", () => Shell.Go("tool:alerts"))));
        yield return Ui.Note("You hear about it once, then not again until it has calmed down, and never twice in half an hour. Quiet hours are under AI.");
    }

    // MARK: Phone

    IEnumerable<UIElement?> PhoneTab()
    {
        var r = RemoteServer.Shared; var cloud = CloudPresence.Shared;
        var hint = r.Mode switch
        {
            RemoteMode.Full => "It can quit apps, move files to the Recycle Bin, and control the screen. Everything it does is written down in Privacy.",
            RemoteMode.View => "It can see how this PC is, look through files, and watch the screen. It can't change anything.",
            _ => $"Your {Phone.Word} can't see this PC.",
        };
        var rows = new List<UIElement?> { Row($"What your {Phone.Word} can do", hint, Ui.Segments(new List<(RemoteMode, string)> { (RemoteMode.Off, "Nothing"), (RemoteMode.View, "View only"), (RemoteMode.Full, "Full control") }, r.Mode, m => { r.Mode = m; Render(); })) };
        if (r.Mode != RemoteMode.Off)
            rows.Add(Flip("Reach this PC from anywhere", r.ReachAnywhere ? $"Paired {Phone.Word}s connect away from home. Triage asks your router to open ports 52384 and 52385{(Phone.ShowICloud ? ", and keeps this PC's address in your iCloud" : "")}."
                : $"Off. Your {Phone.Word} connects on this Wi-Fi only. Nothing is opened on your router{(Phone.ShowICloud ? ", and nothing goes to iCloud" : "")}.", r.ReachAnywhere, on => { r.ReachAnywhere = on; Render(); }));
        if (r.Exposed)
            rows.Add(Row("Pair from anywhere", "For a phone that isn't on this Wi-Fi: a code that works once, for 10 minutes.", Ui.Btn("Show a Code", async () => { try { var (c, q) = await Relay.Shared.MakeInvite(); PairingWindow.Invite(c, q); } catch (Exception e) { Shell.Toast(e.Message); } })));
        if (r.PairingBlocked) rows.Add(Row("Pairing is off", "Someone typed too many wrong codes, so new phones can't pair. Phones already paired still connect.", Ui.Btn("Turn Pairing Back On", () => { r.ResumePairing(); Render(); })));
        if (r.Watcher != null) rows.Add(Row("The screen is being watched", $"{r.Watcher} is looking at{(r.Mode == RemoteMode.Full ? " and controlling" : "")} this PC.", Ui.Btn("Stop", r.EndDesktop)));
        rows.Add(Flip("Stay awake for it", $"This PC doesn't sleep, so your {Phone.Word} can always get in. The screen still turns off.", Store.Bool("remote.keepAwake"), on => { r.SetKeepAwake(on, "This PC"); Render(); }));
        if (LidAwake.HasLid)
            rows.Add(Flip("Stay awake with the lid closed", $"Only while it's plugged in. This is Windows' own lid setting, so it stays until you turn it off here.", LidAwake.On, on => { if (LidAwake.Set(on) is string err) Shell.Toast(err); }));
        yield return Group($"Your {Phone.Word}", "See how this PC is, its files, its apps, and its screen. It's encrypted from end to end.", rows.ToArray());

        var connected = r.ConnectedNames();
        var devices = r.DevicesSnapshot().Select(d =>
        {
            var online = connected.Contains(d.Name); var kind = d.Model ?? (d.IsAndroid ? "Android" : "");
            return (UIElement?)Ui.Item(Ui.Icon("phone", 16, online ? Look.Good : Look.Secondary), d.Name, string.Join(", ", new[] { kind, $"paired {DateTimeOffset.FromUnixTimeSeconds((long)d.Paired).LocalDateTime:MMMM d, yyyy}", online ? "here now" : d.LastSeen is double ls ? $"last here {SearchPage.Ago(ls)}" : "" }.Where(x => x.Length > 0)),
                Ui.H(10, r.Mode == RemoteMode.Full ? Ui.Segments(new List<(bool, string)> { (true, "View only"), (false, "Full control") }, d.ViewOnly == true, only => { r.SetViewOnly(d, only); Render(); }) : null!,
                    Ui.Btn("Remove", () => { if (Ui.Confirm($"Remove {d.Name}?", "It needs a new code to connect again.", "Remove", "Settings")) { r.Forget(d); Render(); } })));
        }).ToList();
        if (devices.Count == 0) devices.Add(Row("None yet", $"Open Triage on your {Phone.Word} and pick this PC. This PC then shows a 6-digit code to type in."));
        yield return Group("Paired", null, devices.ToArray());
        // which phones may open this PC's command line: off until it's turned on here, one phone at a time
        if (r.Mode == RemoteMode.Full && r.DevicesSnapshot() is { Count: > 0 } all)
        {
            var term = all.Select(d => { var on = TermAccess.On(d.Id); return (UIElement?)Flip(d.Name, d.ViewOnly == true ? "This phone has View only." : !on ? "Off." : TermAccess.Waiting(d.Id) ? "On. Open Tools › Terminal on it to finish." : "On.", on && d.ViewOnly != true,
                x => { if (d.ViewOnly != true) { TermAccess.Set(d.Id, x); r.Record(d.Name, x ? "Terminal turned on" : "Terminal turned off"); } Render(); }); }).ToList();
            var running = PocketTerminal.Shared.Running;
            if (running > 0) term.Add(Row(running == 1 ? "1 terminal is running" : $"{running} terminals are running", "They keep going when the phone goes away.", Ui.Btn("End All", () => { PocketTerminal.Shared.End(); Render(); })));
            yield return Group("Terminal", "This PC's command line on your phone, under Tools. Whoever opens it can do anything you can do here, so the phone asks for Face ID, a fingerprint, or its passcode every time, and this PC checks the answer.", term.ToArray());
        }

        var isPublic = netCategory?.Contains("Public") == true;
        if (netCategory == null && !checkingNet && !Demo.On) { checkingNet = true; Work(() => Platform.PowerShell("(Get-NetConnectionProfile | Select-Object -ExpandProperty NetworkCategory) -join ','", 8000).Trim(), c => { netCategory = c; checkingNet = false; if (tab == "phone") RenderKeepingScroll(); }); }
        AwayCheck.PublicNetwork = netCategory == null ? null : isPublic;
        yield return Away();

        var v6 = Reach.PublicV6(); var door = PortMap.Tcp.Mapped;
        var away = r.Mode == RemoteMode.Off ? "Off." : !r.ReachAnywhere ? "Only at home, because Reach this PC from anywhere is off."
            : door is var (_, _) ? $"Ready. Paired {Phone.Word}s can connect from anywhere." : v6.Count > 0 ? "Works if your router allows it. To be sure, turn on UPnP in your router's app."
            : "Only at home for now. Your router isn't letting phones in from outside. Turn on UPnP in your router's app, then open Triage again.";
        if (r.Exposed)
            away += !QuicDoor.Shared.Open ? $" The fast link isn't running{(QuicDoor.Shared.Why is { } w ? $" ({w})" : "")}." : PortMap.Udp.Mapped is var (uh, up) ? $" The fast link is open on {uh}:{up}, the way in on phone networks."
                : " Your router didn't open the fast link, so phone networks may stall. Turn on UPnP in the router, or forward UDP 52386 to this PC.";
        var ips = Bonjour.LanAddresses().Select(a => a.ToString()).ToList();
        var signIn = CloudKitWeb.Shared.HasToken ? Ui.Btn("Sign Out", () => { CloudKitWeb.Shared.SignOut(); Render(); }) : Ui.Btn("Sign In to iCloud", async () => { var url = await CloudKitWeb.Shared.BeginSignIn(); if (url != null) Platform.Open(url); else Shell.Toast("iCloud couldn't be reached. Check the internet."); });
        yield return Group("How it connects", null,
            Row("Right now", r.KeepAwake ? $"{r.Status}. Staying awake." : r.Status, r.Listening ? Say($"Port {r.Port}") : null),
            Row("From anywhere", away, door is var (_, p2) ? Say($"Port {p2}") : null),
            Row("This PC is called", $"Your {Phone.Word} shows this name in its list of computers.", Say(RemoteServer.ComputerName)),
            Row("This PC's address", $"Not in your {Phone.Word}'s list? Type this there.", Say(ips.Count == 0 ? "No network" : string.Join(", ", ips))),
            CloudKitWeb.Shared.Configured && Phone.ShowICloud ? Row("iCloud", cloud.PublicAddress != null ? $"{cloud.Status}. Internet address {cloud.PublicAddress}." : cloud.Status, signIn) : null,
            Row($"Let your {Phone.Word} through Windows' firewall", isPublic ? $"Windows has this network marked Public. This lets only Triage through (Windows asks first). The network stays Public, so other apps stay shut off on café Wi-Fi."
                : netCategory == null ? "Checking this network." : (NetworkRepair.Last ?? $"This network is {netCategory}.") + " Triage keeps its own rules fixed. This button is only for when that didn't work.", Ui.Btn("Let It Through", LetIn, primary: isPublic)));

        // answering Windows' own prompts from the phone: needs the installer's box, then a one-time scan
        var help = SecureDesk.Available; var scanned = SecureDesk.Phones;
        yield return Group("Windows' own prompts", null, Row("Answer them from your phone",
            !help ? "Off. Windows only lets the real mouse and keyboard answer its approval and sign-in prompts, the lock screen included. This adds a small Triage service that can (Windows asks once). Then you scan a code with your phone."
            : scanned == 0 ? "Ready to set up. This PC shows a code on a screen of its own, which nothing else can see, and you scan it with your phone in Triage."
            : $"On for {ToolPages.Plural(scanned, "phone")}. Only a phone that scanned this PC's code can answer. Set Up adds another. On its screen, Delete removes every phone set up before.",
            help ? Ui.Btn("Set Up", () => Shell.Toast(SecureDesk.Enroll(RemoteServer.MacID) ? "Scan the code with your phone." : "The code couldn't be shown. Try again in a few minutes.")) : Ui.Btn("Turn On", TurnOnHelper)));
        yield return new Border { Height = 22 };
        yield return GetPhone.Card();
    }

    /// Adds the prompt helper service (what the installer's box does), behind Windows' one Yes/No prompt.
    void TurnOnHelper()
    {
        var exe = Environment.ProcessPath ?? "";
        // the service runs as the system: only from a folder that needs administrator rights to change
        var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        if (!exe.StartsWith(pf + System.IO.Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
        {
            Ui.Tell("Install Triage first", "The prompt helper runs as Windows itself, so it only works from Triage installed in Program Files. Install Triage from triage.alenlvovich.com, then turn it on here.", "Settings");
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
            Shell.Toast("Turning on the prompt helper.");
            Work(() => { p?.WaitForExit(30_000); System.Threading.Thread.Sleep(6_000); return Triage.Remote.SecureDesk.Available; }, ok =>
            {
                Shell.Toast(ok ? "It's on. Press Set Up and scan the code with your phone." : "It didn't start. Try Turn On again in a minute.");
                Render();
            });
        }
        catch (System.ComponentModel.Win32Exception) { Shell.Toast("Windows asked for permission and didn't get it. Press Turn On to try again."); }
    }

    string? netCategory; bool checkingNet;

    /// Two ticks before you leave home: reachable from outside, and Windows' firewall letting Triage in. Each one that isn't ready
    /// says why in one sentence and has a button, because neither can be fixed from the phone.
    UIElement Away()
    {
        var c = AwayCheck.Now(); var r = RemoteServer.Shared;
        UIElement Tick(bool ok, UIElement? fix) => Ui.H(10, ok ? null! : fix!, Ui.Icon(ok ? "check" : "warning", 16, ok ? Look.Good : Look.Heat).Also(i => AutomationProperties.SetName(i, ok ? "Ready" : "Not ready")));
        UIElement? reachFix = r.Mode == RemoteMode.Off ? Ui.Btn("Turn On", () => { r.Mode = RemoteMode.View; Render(); }) : AwayCheck.AnywhereSetting == false ? null
            : Ui.Btn("Check Again", () =>
            {
                PortMap.Udp.Stop(); PortMap.Tcp.Stop();
                PortMap.Udp.Start(Ports.Quic); if (r.Port > 0) PortMap.Tcp.Start(r.Port);
                var t = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(4) };
                t.Tick += (_, _) => { t.Stop(); RenderKeepingScroll(); };
                t.Start();
            });
        return Group("Ready for away?", c.Ready ? $"Yes. Your {Phone.Word} can reach this PC from anywhere." : "Not yet. Fix these before you leave. They can't be fixed from your phone.",
            Row("It can be reached from outside", c.Reachable ? null : c.ReachWhy, Tick(c.Reachable, reachFix)),
            Row("Windows' firewall lets Triage in", c.Firewall ? null : c.FirewallWhy, Tick(c.Firewall, Ui.Btn("Fix It", LetIn))));
    }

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

    // MARK: AI

    internal static string CmdDir => System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Triage", "bin");
    internal static string CmdFile => System.IO.Path.Combine(CmdDir, "triage.cmd");
    internal static string CmdText => $"@echo off\r\n\"{Exe}\" cli %*\r\nexit /b %ERRORLEVEL%\r\n";
    static string Exe => Flavor.Exe;
    string? aiSaid, connectSaid;

    IEnumerable<UIElement?> AiTab()
    {
        if (!Pro.IsUnlocked) { yield return Ui.Section("When an AI needs you", "Permission prompts and questions buzz your phone, so you can step away while it works.", Pro.Card("AI alerts")); yield break; }
        foreach (var e in ConnectorSettings.Build(this, RenderKeepingScroll, Command)) yield return e;
        AiConnect.Exe = Exe;
        var found = AiConnect.Found(); var open = found.Where(t => t.File != null && !AiConnect.IsConnected(t)).ToList();
        var tools = new List<UIElement?>();
        foreach (var t in found)
        {
            var on = AiConnect.IsConnected(t); var last = AiSetup.LastLine(t.Name);
            var control = t.File == null ? null : on ? Ui.Btn("Disconnect", () => { AiConnect.Disconnect(t); connectSaid = null; Render(); })
                : Ui.Btn("Connect", () => { connectSaid = AiConnect.Connect(t) ? $"{t.Name} is connected." : $"Triage couldn't write to {t.Name}'s instructions. Copy the line below instead."; Render(); });
            tools.Add(Row(t.Name, string.Join(" ", new[] { on ? "Connected." : null, t.Hint, t.Id == "codex" ? AiConnect.CodexNote : null, last != null ? last + "." : null }.Where(x => !string.IsNullOrEmpty(x))), control));
        }
        if (open.Count > 1) tools.Insert(0, Row("All of them at once", null, Ui.Btn("Connect All", () => { if (!File.Exists(CmdFile)) InstallCommand(); connectSaid = AiConnect.ConnectAll(); Render(); }, primary: true)));
        if (found.Count == 0) tools.Add(Row("None found", "Install Claude Code, Codex, or another AI tool, then come back here."));
        if (connectSaid != null) tools.Add(Row(connectSaid, null));
        yield return Ui.Section("When an AI needs you", $"Permission prompts and questions buzz your {Phone.Word}, so you can step away while it works.", Ui.Btn("Set It Up, Step by Step", () => AiSetup.Show(Shell)).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left));
        yield return Group("Your AI tools", null, tools.ToArray());

        var rows = new List<UIElement?>
        {
            Flip("Answer from your phone", $"When Claude Code or Codex asks to run something, your {Phone.Word} shows exactly what, with Approve and Deny. It needs Full control, and it only asks while you're away from this PC.", AiPrefs.Answer, on => { AiPrefs.Answer = on; Render(); }),
            AiPrefs.Answer ? Flip("Send the next instruction", "When one of them finishes while you're away, it waits up to an hour for your reply. Touch this PC and it lets go.", AiPrefs.Reply, on => AiPrefs.Reply = on) : null,
            Flip("Passwords and admin prompts", $"If a password box, a sign-in page, or an admin prompt is waiting and nobody's here, your {Phone.Word} hears. Triage only sees that it's there and which app it's in, never what's in the box.", SignInWatch.On, on => SignInWatch.On = on),
        };
        foreach (var k in AiPrefs.Kinds) { var (title, about) = AiPrefs.Labels[k.Id]; var id = k.Id; rows.Add(Flip(title, about, AiPrefs.Allowed(id), on => AiPrefs.SetAllowed(id, on))); }
        rows.Add(Row("When a long task finishes", "Long means more than a few minutes.", Ui.Combo(new[] { ("never", "Never"), ("asked", "Only when I ask"), ("always", "Always") }, AiPrefs.Finished, v => AiPrefs.Finished = v, 170, "When a long task finishes")));
        yield return Group("Tell me about", null, rows.ToArray());

        UIElement Times(int value, Action<int> set, string name) => Ui.Combo(Enumerable.Range(0, 48).Select(i => (i * 30, AiPrefs.Hhmm(i * 30))), value - value % 30, m => { set(m); Render(); }, 104, name);
        var rule = Ui.Field(AiPrefs.Rule, "Never tell me about work projects", 300);
        rule.LostFocus += (_, _) => { if (AiPrefs.Clean(rule.Text) != AiPrefs.Rule) AiPrefs.Rule = rule.Text; };
        rule.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) AiPrefs.Rule = rule.Text; };
        yield return Group("When", null,
            Row("Once you've been away for", AiSetup.AwayRule, AiSetup.AwayPicker(RenderKeepingScroll)),
            Row("Quiet hours", AiPrefs.QuietOn ? $"Alerts from {AiPrefs.Hhmm(AiPrefs.QuietStart)} to {AiPrefs.Hhmm(AiPrefs.QuietEnd)} wait, and arrive when quiet hours end." : "Hold alerts overnight, and send them in the morning.",
                Ui.H(8, AiPrefs.QuietOn ? Times(AiPrefs.QuietStart, m => AiPrefs.QuietStart = m, "Quiet hours start") : null!, AiPrefs.QuietOn ? Say("to") : null!, AiPrefs.QuietOn ? Times(AiPrefs.QuietEnd, m => AiPrefs.QuietEnd = m, "Quiet hours end") : null!, Ui.Toggle("", AiPrefs.QuietOn, on => { AiPrefs.QuietOn = on; Render(); }, "Quiet hours"))),
            Row("Your own rule", "In your words. It comes before everything above.", rule));

        var how = !Phone.HasIPhone ? $"Reaches your {Phone.Word} even with Triage closed there." : CloudKitWeb.Shared.HasToken ? $"With Triage closed on the {Phone.Word}, alerts go through your iCloud."
            : CloudKitWeb.Shared.Configured ? $"Arrives while Triage is open on your {Phone.Word}. To reach it when it's closed, sign in to iCloud under Phone." : $"Arrives while Triage is open on your {Phone.Word}.";
        var installed = Flavor.IsStore || File.Exists(CmdFile);   // the Store package's triage.exe alias is already on PATH
        yield return Group("Check it, or do it yourself", null,
            Row("Try it", AiAlerts.Shared.Last ?? how, Ui.Btn("Send a Test", async () => { await AiAlerts.Shared.SendTest(); Render(); })),
            Row("The triage command", aiSaid ?? (Flavor.IsStore ? "Ready. Open a new terminal to use it." : installed ? $"Ready, in {Platform.Tilde(CmdDir)}. Open a new terminal to use it." : "Lets a terminal, or any other AI, send you an alert. It's added just for you, with no administrator needed."),
                Flavor.IsStore ? null : installed ? Ui.Btn("Remove", () => { aiSaid = UninstallCommand(); Render(); }) : Ui.Btn("Add It", () => { aiSaid = InstallCommand(); Render(); })),
            Command("For any other AI, put this line in its instructions", AiConnect.Line), Command("Send an alert yourself", (installed ? "triage" : $"\"{Exe}\"") + " notify \"Waiting at a sign-in\""));
        foreach (var e in ApiSettings.Build(this, RenderKeepingScroll, Command)) yield return e;
    }

    UIElement Command(string title, string text) => Ui.V(0, Row(title, null, Ui.Btn("Copy", () => { try { Clipboard.SetText(text); Shell.Toast("Copied."); } catch { Shell.Toast("Another app is using the clipboard. Try again."); } })),
        new Box(Part.Code, Ui.T(text, 11, mono: true, wrap: true)) { Margin = new Thickness(0, 0, 0, 12) });

    /// A tiny triage.cmd that runs this Triage.exe (cmd waits for it, so exit codes and output come back), in a folder
    /// added to this user's PATH. No admin rights, nothing outside your own profile.
    internal static string InstallCommand()
    {
        if (Flavor.IsStore) return "Ready. Windows puts triage on your PATH for the Store version.";   // the package's app alias; no shim, no PATH write
        try
        {
            System.IO.Directory.CreateDirectory(CmdDir);
            System.IO.File.WriteAllText(CmdFile, CmdText);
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

    // MARK: Files

    IEnumerable<UIElement?> FilesTab()
    {
        yield return Group("The list", null,
            Row("Show files as", null, Ui.Segments(new List<(string, string)> { ("list", "List"), ("icons", "Icons"), ("columns", "Columns") }, Store.Str("files.view") ?? "list", x => { if (x != "list" && !Pro.Allow("Icon and column views")) return; Store.Set("files.view", x); Render(); })),
            Flip("Folders first", null, Store.Bool("files.foldersFirst", true), x => Store.Set("files.foldersFirst", x)),
            Flip("Show hidden files", "The ones Windows keeps out of sight.", Store.Bool("files.hidden"), x => Store.Set("files.hidden", x)),
            Flip("Show Preview", "What the picked file looks like, and whether it can go.", Store.Bool("files.preview", true), x => Store.Set("files.preview", x)),
            Flip("Open PDFs in Triage", "In the PDF Editor, instead of the app you usually use.", Store.Bool("files.pdfInTriage"), x => Store.Set("files.pdfInTriage", x)));
        yield return Group("Free Up Space", null,
            Flip("Empty what Triage cleared after 7 days", "Your own files go to the Recycle Bin, so you can undo, and the room comes back when it's emptied. With this on, Triage empties only what it put there, a week later. The rest of the Recycle Bin is left alone.", RecycleKeeper.AutoEmpty, x => RecycleKeeper.AutoEmpty = x));
    }

    // MARK: Privacy

    static string When(double t) => DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime.ToString("MMM d, h:mm:ss tt");

    /// Words that mean something went wrong, so those lines stand out in the log.
    static bool Wrong(string a) =>
        new[] { "didn't", "couldn't", "failed", "unavailable", "refused", "blocked", "no answer", "lost", "wrong", "denied" }
            .Any(w => a.Contains(w, StringComparison.OrdinalIgnoreCase));

    string logFilter = "all";

    IEnumerable<UIElement?> PrivacyTab()
    {
        yield return Ui.Section("What stays here", null, Ui.T("Everything Triage reads about this PC stays on this PC. There's no account, and nothing is sold. It goes online to look for updates, to connect your phone, to send alerts you asked for, to look up money rates, and to test your speed when you ask. If you have a key, it says about once a day that the key is in use: a scrambled form of the key and a random number, nothing else.", 13, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 720));

        var idle = RemoteServer.FullControlIdleMinutes; var choices = new[] { (0, "Never"), (15, "15 minutes"), (60, "1 hour"), (240, "4 hours"), (1440, "1 day"), (-1, "Custom…") };
        var custom = idle > 0 && choices.All(c => c.Item1 != idle);
        var (n0, u0) = idle > 0 && idle % 1440 == 0 ? (idle / 1440, 1440) : idle > 0 && idle % 60 == 0 ? (idle / 60, 60) : (Math.Max(idle, 30), 1);
        // Custom: a number and a unit, saved as you type
        var amount = Ui.Field(n0.ToString(), null, 60); var unit = u0; AutomationProperties.SetName(amount, "How long");
        void Save() { if (int.TryParse(amount.Text.Trim(), out var n) && n > 0) RemoteServer.FullControlIdleMinutes = Math.Min(n * unit, 60 * 24 * 365); }
        amount.TextChanged += (_, _) => Save();
        var mine = Ui.H(6, amount, Ui.Combo(new[] { (1, "minutes"), (60, "hours"), (1440, "days") }, u0, u => { unit = u; Save(); }, 104, "Unit")); mine.Margin = new Thickness(0, 0, 8, 0); mine.Visibility = custom ? Visibility.Visible : Visibility.Collapsed;
        var pick = Ui.Combo(choices, custom ? -1 : idle, m => { mine.Visibility = m == -1 ? Visibility.Visible : Visibility.Collapsed; if (m == -1) { Save(); amount.Focus(); } else RemoteServer.FullControlIdleMinutes = m; }, 140, "Full control turns off after");
        yield return Group("If you lose your phone", null, Row("Full control turns off after", $"When no {Phone.Word} has connected for this long, Full control drops to View only, so a lost {Phone.Word} can look but not click.", Ui.H(0, mine, pick)));
        if (CrashReports.Available)
            yield return Group("If Triage crashes", null, Row("Send a report", "The kind of error, where in Triage it happened, and version numbers. Never file names, pictures of the screen, or anything you typed.", Ui.Segments(new List<(string, string)> { ("ask", "Ask me"), ("always", "Always"), ("never", "Never") }, CrashReports.Choice, c => { CrashReports.Choice = c; Render(); })));

        // everything the phone link did, newest first, with trouble standing out
        var r = RemoteServer.Shared; var all = r.LogSnapshot().OrderByDescending(e => e.T).ToList();
        var shown = logFilter switch { "trouble" => all.Where(e => Wrong(e.Action)).ToList(), "phones" => all.Where(e => e.Device is not ("Internet" or "This PC")).ToList(), _ => all };
        var bar = Ui.Row(Ui.Segments(new List<(string, string)> { ("all", "Everything"), ("phones", "Phones"), ("trouble", "Trouble") }, logFilter, f => { logFilter = f; RenderKeepingScroll(); }),
            Ui.H(8, Ui.Btn("Copy", () => { try { Clipboard.SetText(shown.Count == 0 ? "(empty)" : string.Join(Environment.NewLine, shown.Select(e => $"{When(e.T)}  {e.Device}  {e.Action}"))); Shell.Toast("Copied."); } catch { Shell.Toast("Another app is using the clipboard. Try again."); } }), Ui.Btn("Clear", () => { r.ClearLog(); Shell.Toast("The log is empty."); })));
        ((FrameworkElement)bar).Margin = new Thickness(0, 0, 0, 10);
        var lines = shown.Take(300).Select(e => (UIElement?)Ui.Item(Wrong(e.Action) ? Ui.Icon("warning", 13, Look.Warn) : null, e.Action, $"{e.Device}, {When(e.T)}")).ToList();
        if (lines.Count == 0) lines.Add(Row(logFilter == "trouble" ? "No trouble" : "Nothing yet", "It fills in as phones connect and leave."));
        yield return At("log", Ui.Section("What phones did here", null, bar, Ui.Rows(lines)));
    }

    // MARK: Advanced

    IEnumerable<UIElement?> Advanced()
    {
        yield return At("updates", Updates());

        var rate = Store.Dbl("heart.rate", 1.5); var bg = Store.Dbl("heart.bgrate", 5);
        yield return At("readings", Group("How often it looks", "Less often uses less battery.",
            Row("While the window is open", null, Ui.Segments(new List<(double, string)> { (1, "1 s"), (1.5, "1.5 s"), (3, "3 s"), (5, "5 s") }, rate, x => { Store.Set("heart.rate", x); Render(); })),
            Row("In the background", bg <= 0 ? "Off. Alerts and the tray stop until you open Triage, or your phone looks in." : null, Ui.Segments(new List<(double, string)> { (0, "Off"), (3, "3 s"), (5, "5 s"), (10, "10 s"), (30, "30 s") }, bg, x => { Store.Set("heart.bgrate", x); Render(); }))));

        yield return At("shortcuts", Group("Shortcuts in any app", null, Hotkeys.All.Select(h => (UIElement?)Row(h.what, Hotkeys.Failed.Contains(h.keys) ? $"Another app is using {h.keys}, so it's off." : null, Ui.H(14, Say(h.keys), Ui.Toggle("", Store.Bool("hotkey." + h.id, true), on => { Hotkeys.Set(h.id, on); Render(); }, h.what)))).ToArray()));
        var keys = new (string what, string key)[]
        {
            ("Search", "Ctrl+K"), ("Home, Files, and the rest", "Ctrl+1 to Ctrl+6"), ("Back and forward", "Alt+Left, Alt+Right, or the mouse's side buttons"), ("Undo the last thing", "Ctrl+Z"), ("Settings", "Ctrl+comma"), ("Help", "F1"),
            ("Files: look at it, big", "Space"), ("Files: rename", "F2"), ("Files: Recycle Bin", "Delete"), ("Files: up a folder", "Backspace"), ("Files: copy, cut, and paste", "Ctrl+C, Ctrl+X, Ctrl+V"), ("Files: make a copy", "Ctrl+D"), ("Files: new folder", "Ctrl+Shift+N"), ("Files: other pane", "Tab"),
            ("PDF: undo and save", "Ctrl+Z, Ctrl+S"), ("PDF: closer and farther", "Ctrl and the wheel"),
        };
        yield return Ui.Section("Shortcuts in Triage", null, Ui.V(4, keys.Select(k => (UIElement)Ui.Fact(k.what, k.key)).ToArray()));

        if (!Flavor.IsStore && (StoreMove.Folder != null || StoreMove.StoreInstalled))
            yield return Group("The Microsoft Store version", null,
                StoreMove.Folder != null ? Row("Bring everything over", (StoreMove.Done ? "Done once already. Doing it again copies anything the Store version saved since. " : "") + $"Your key, settings, and paired {Phone.Word}s move to this version. The Store version closes, and Triage starts again.",
                    Ui.Btn("Bring It Over", () =>
                    {
                        if (!Ui.Confirm("Bring everything over from the Microsoft Store version?", "It closes, its key, settings, and phones come here, and Triage starts again.", "Bring It Over", "Settings")) return;
                        if (!StoreMove.QuitStore()) { Shell.Toast("The Store version didn't close. Close it from the tray, then try again."); return; }
                        var (_, err) = StoreMove.Copy();
                        if (err != null) { Shell.Toast(err); return; }
                        Restart();      // a fresh start reads the copied settings
                    }, primary: !StoreMove.Done)) : null,
                StoreMove.StoreInstalled ? Row("Uninstall the Store version", "Only one Triage runs at a time, so keep one. Bring everything over first. Uninstalling deletes the Store version's own copy.",
                    Ui.Btn("Uninstall…", () =>
                    {
                        if (!Ui.Confirm("Uninstall the Microsoft Store version?", "Its own copy of your settings goes with it.", "Uninstall", "Settings", danger: true)) return;
                        StoreMove.QuitStore();
                        Work(() => StoreMove.Uninstall(), why => { Shell.Toast(why == null ? "The Microsoft Store version is gone." : "Windows didn't uninstall it: " + why); Render(); });
                    })) : null);

        UIElement Net(string title, string about, string key) => Flip(title, about, Store.Bool(key, true), on => { Store.Set(key, on); Shell.Toast("Start Triage again to use it."); });
        yield return Group("Ways in for your phone", $"Turn these off only to find out why a {Phone.Word} won't connect from away.",
            Net("Triage's introducer", $"Lets a {Phone.Word} away from home ask this PC to open the way in, through any router.", "net.introducer"), Net("The front gate", "UDP 52386. Where phones come in from the internet.", "net.gate"),
            Net("IPv6", "The most reliable way on phone networks, when your internet has it.", "net.ipv6"), Net("Ask the router to open ports", "UPnP and NAT-PMP. Does no harm when the router won't.", "net.router"),
            Row("Start Triage again", "To use the switches above.", Ui.Btn("Restart Triage", Restart)));

        var me = Process.GetCurrentProcess(); var ver = typeof(SettingsPage).Assembly.GetName().Version?.ToString(3);
        yield return Group("About Triage", null,
            Row($"Triage {ver} for Windows", Platform.OSName), Row("What Triage itself uses", "The same number Task Manager shows.", Say($"{Fmt.Mem(me.PrivateMemorySize64)}, {me.Threads.Count} threads")), Row("Its folder", Platform.Tilde(Store.Dir), Ui.Btn("Open", () => Platform.Open(Store.Dir))),
            Row("Something won't connect?", $"Saves one text file to send: versions, how your {Phone.Word} is set up to connect, and what happened lately. No key, secrets, or files.",
                Ui.Btn("Save a Report…", () =>
                {
                    var d = new SaveFileDialog { FileName = $"Triage diagnostics {DateTime.Now:yyyy-MM-dd HHmm}.txt", Filter = "Text|*.txt", InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.Desktop) };
                    if (d.ShowDialog() != true) return;
                    try { File.WriteAllText(d.FileName, Diagnostics.Build()); Shell.Toast("The report is saved."); Platform.Reveal(d.FileName); }
                    catch (Exception e) { Shell.Toast("It couldn't be saved: " + e.Message); }
                })), Contact(),
            Row("Reset settings", $"Theme, tray, and page choices. Paired {Phone.Word}s, rules, and your signature stay.", Ui.Btn("Reset…", () =>
            {
                if (!Ui.Confirm("Reset settings?", $"Theme, tray, and page choices go back to how they were. Paired {Phone.Word}s, rules, and your signature stay.", "Reset Settings", "Settings")) return;
                foreach (var k in new[] { "theme.id", "theme.mode", "theme.accent", "theme.buttonColor", "theme.choiceColor", "theme.highlightColor", "theme.background", "theme.wallpaper", "theme.wallpaperStrength", "theme.invert", "theme.density", "theme.textScale", "theme.glow", "theme.reduceMotion", "custom.hidden", "utilities.pinned", "files.view", "files.hidden", "heart.rate", "heart.bgrate", "apps.tab" })
                    Store.Set(k, (string?)null);
                Look.Reload();
            })));
    }

    /// The new process waits for this one to let go.
    static void Restart()
    {
        Process.Start(new ProcessStartInfo(Environment.ProcessPath!, $"--wait-pid {Environment.ProcessId}") { UseShellExecute = true });
        ((TriageApplication)Application.Current).Quit();
    }

    static UIElement Updates()
    {
        var u = Updater.Shared; var ver = typeof(SettingsPage).Assembly.GetName().Version?.ToString(3);
        if (Flavor.IsStore) return Group("Updates", null, Row($"Triage {ver}", "The Microsoft Store keeps it up to date.", Ui.Btn("Open the Store", () => { try { Platform.Open(Flavor.StoreLink); } catch { } })));
        var status = u.Now switch
        {
            Updater.State.Checking => "Looking for a new version.", Updater.State.Available => u.Message.Length > 0 ? u.Message : $"There's a new version. {u.LatestNote}".Trim(), Updater.State.Installing => u.Message, Updater.State.Failed => "It couldn't update: " + u.Message,
            Updater.State.UpToDate => "Up to date." + (u.LastCheck is DateTime t ? $" Looked at {t:t}." : ""), _ => "Triage looks for a new version every few hours.",
        };
        UIElement action = u.Now switch
        {
            Updater.State.Available => Ui.Btn("Update Now", () => _ = u.Install(), primary: true),
            Updater.State.Installing when u.Progress is double pr => Ui.Bar(pr, live: true).Also(b => b.Width = 160),
            Updater.State.Checking or Updater.State.Installing => Say("One moment"),
            _ => Ui.Btn("Look Now", () => _ = u.Check()),
        };
        return Group("Updates", null, Row($"Triage {ver} ({(Updater.Installed.Length > 7 ? Updater.Installed[..7] : Updater.Installed)})", status, action), Flip("Update by itself", "New versions install on their own, and Triage opens again. Windows asks for permission once each time.", u.Automatic, x => u.Automatic = x));
    }

    /// Talk to the developer: one email to hello@triage.fyi, already addressed, with the version and
    /// Windows build filled in so a reply can get straight to it. Nothing else about you goes in it.
    static UIElement Contact()
    {
        static void Mail()
        {
            var ver = typeof(SettingsPage).Assembly.GetName().Version?.ToString(3);
            var body = $"Feedback, a feature you wish for, a question, or a problem (if it's about connecting, attach the diagnostics):\n\n\n—\nTriage {ver} for Windows · {Platform.OSName}";
            Platform.Open($"mailto:hello@triage.fyi?subject={Uri.EscapeDataString("Triage for Windows")}&body={Uri.EscapeDataString(body)}");
        }
        return Row("Write to the person who makes Triage", "Feedback, an idea, a question, or a problem.", Ui.Btn("Email…", Mail));
    }

    // MARK: Plan

    string? licenseError;

    IEnumerable<UIElement?> Plan()
    {
        var l = License.Shared; var remove = Ui.Btn("Remove the Key", l.Remove);
        if (l.Revoked && l.Info is { } gone)
            yield return Group("This key was turned off", null, Row("Key " + gone.Id, "That usually means it was shared in public. Triage is on the free plan now. If you bought it, reply to your receipt and we'll send a new one.", remove));
        else if (l.State == License.Kind.UpdatesEnded && l.Info is { } old)
            yield return Group(old.Beta ? LicenseInfo.BetaEndedTitle : "Updates have ended", null,
                Row(old.PlanName, License.EndedLine(old), old.Beta ? Ui.Btn(License.EndedButton(old), () => Pro.Ended(old), primary: true) : Ui.Btn("Get Updates Forever", Pro.Renew, primary: true)), Row("Key " + old.Id, "A new key takes this one's place.", remove));
        if (l.State == License.Kind.Licensed && l.Info is { } i)
            yield return Group("You have the full version", null, Row(i.PlanName, i.Seats, Ui.Icon("check", 16, Look.Good)),
                l.OverSeats ? Row($"It's on {l.SeenOn} computers", $"This key covers {i.Computers}. Nothing stops working. If it's on a computer you don't use any more, remove it there, under Plan.") : null,
                Row("Updates", i.UpdatesLine, l.UpdatesDaysLeft is int ud ? Ui.Btn("Get Updates Forever", () => { try { Platform.Open(l.RenewLink); } catch { } }, primary: ud <= 30) : null),
                l.UpdatesDaysLeft is int left ? Row($"{ToolPages.Plural(left, "day")} of updates left", RenewReminder.Detail(Flavor.IsStore)) : null,
                i.Founder is int n ? Row($"Founder {n} of 1,000", "Thank you for being early.") : null,
                Row("Key " + i.Id, $"From {i.Issued:MMMM d, yyyy}", Ui.H(8, Ui.Btn("Copy the Key", () => { try { Clipboard.SetText(l.KeyText ?? ""); Shell.Toast("The key is copied."); } catch { Shell.Toast("Another app is using the clipboard. Try again."); } }), remove)));
        else
        {
            yield return l.State == License.Kind.Trial
                ? Ui.Section($"{ToolPages.Plural(l.DaysLeft, "day")} left in your free trial", $"Everything is on until {l.TrialEnds.ToLocalTime():MMMM d}. After that Heart, Home, Files, and safe cleanup stay free.")
                : Ui.Section("You have the free version", $"Heart, Home, Files, the tray, and safe cleanup are yours to keep. The full version adds this PC on your {Phone.Word}, AI alerts, every tool, and every theme.");
            var box = Ui.Field("", "TRIAGE-XXXXXXXX-XXXXXXXX-…", 520); box.FontFamily = Look.Mono; box.HorizontalAlignment = HorizontalAlignment.Left;
            void Take(string text) { licenseError = l.Enter(text); if (licenseError != null) Render(); }   // a good key reloads everything (License.Changed)
            box.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) Take(box.Text); };
            yield return Ui.Section("Your key", null, box, licenseError != null ? Ui.Trouble(licenseError) : null,
                Ui.H(8, Ui.Btn($"Buy the Full Version, {License.Price}", Pro.Buy, primary: true), Ui.Btn("Enter Key", () => Take(box.Text)), Ui.Btn("Paste", () => Take(Clipboard.ContainsText() ? Clipboard.GetText() : ""))).Also(h => h.Margin = new Thickness(0, 12, 0, 0)));
        }
        yield return Ui.Section("One price, once", null, Ui.T($"The full version is {License.Price}, once: up to 3 computers, every phone, and every update. No subscription and no account. The key is checked on this PC, offline.", 13, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 720),
            Ui.T($"Have it on another computer already? Connect your {Phone.Word} to that one, then to this one, and the key comes along. Or copy it there, or from your receipt, and paste it here. Bought it on your {Phone.Word}? Open Triage there, then Settings, Full version, Unlock this computer.", 13, color: Look.Secondary, wrap: true).Also(t => { t.MaxWidth = 720; t.Margin = new Thickness(0, 10, 0, 0); }));
    }
}

/// A theme to pick: a small window painted by that theme's own skin, its name, and when it's from.
public sealed class ThemeCard : ContentControl
{
    public ThemeCard(AppTheme t, bool on, Action pick)
    {
        var allowed = License.AllowsTheme(t.Id); Focusable = false;
        var frame = new Border { Child = new Face(t) { Height = 112 }, BorderBrush = on ? Look.Accent : Look.Stroke, BorderThickness = new Thickness(on ? 2 : 1), Padding = new Thickness(on ? 2 : 3), CornerRadius = new CornerRadius(Math.Min(8, Look.Radius)) };
        var name = Ui.H(8, Ui.T(t.Name, 13, FontWeights.SemiBold), on ? Ui.Icon("check", 13, Look.Accent) : !allowed ? Ui.Icon("lock", 13, Look.Secondary) : null!);
        var v = Ui.V(0, frame, name.Also(n => n.Margin = new Thickness(2, 8, 0, 0)), Ui.T(t.Era, 11, color: Look.Secondary).Also(e => e.Margin = new Thickness(2, 0, 0, 0)));
        Content = new Press(Part.Act, v, pick, $"{t.Name}. {t.Era}. {t.About}{(on ? " On now." : "")}") { On = on, ToolTip = t.About, HorizontalContentAlignment = HorizontalAlignment.Stretch };
    }

    sealed class Face : FrameworkElement
    {
        readonly AppTheme t;
        public Face(AppTheme t) { this.t = t; ClipToBounds = true; SnapsToDevicePixels = true; }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight; if (w < 40) return;
            var s = Skin.Make(t.Id); var k = s.T; var side = Math.Round(w * 0.27);
            void Bar(double x, double y, double wide, Color c, double tall = 3) => dc.DrawRectangle(Skin.B(c), null, new Rect(Math.Round(x), Math.Round(y), Math.Round(wide), tall));
            s.Paint(dc, Part.Page, new Rect(0, 0, w, h), default); s.Paint(dc, Part.Side, new Rect(0, 0, side, h), default);
            for (var i = 0; i < 5; i++) { if (i == 0) s.Paint(dc, Part.Nav, new Rect(4, 10, side - 8, 13), new State(On: true)); Bar(10, 15 + i * 15, side * (0.5 - 0.06 * (i % 3)), i == 0 ? k.SelectionInk : k.Ink); }
            var x0 = side + 12; Bar(x0, 14, (w - x0) * 0.58, k.Ink, 6);
            var pen = new Pen(Skin.B(s.Beat(72)), 1.75) { LineJoin = PenLineJoin.Round }; var y0 = 50.0; var g = new StreamGeometry();
            using (var c = g.Open()) { c.BeginFigure(new Point(x0, y0), false, false); for (var b = x0 + 14; b < w - 26; b += 42) { c.LineTo(new Point(b, y0), true, true); c.LineTo(new Point(b + 3, y0 - 19), true, true); c.LineTo(new Point(b + 6, y0 + 6), true, true); c.LineTo(new Point(b + 9, y0), true, true); } c.LineTo(new Point(w - 10, y0), true, true); }
            dc.DrawGeometry(null, pen, g);
            for (var i = 0; i < 2; i++) { Bar(x0, 66 + i * 9, w - x0 - 12, k.Track); Bar(x0, 66 + i * 9, (w - x0 - 12) * (0.7 - i * 0.3), k.Ink); }
            s.Paint(dc, Part.Main, new Rect(x0, h - 24, 46, 15), default); s.Paint(dc, Part.Other, new Rect(x0 + 52, h - 24, 46, 15), default);
        }
    }
}
