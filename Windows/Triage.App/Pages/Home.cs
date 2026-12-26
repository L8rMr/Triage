using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Triage.App;

/// One of Home's four actions.
public sealed record HomeAction(string Id, string Title, string Caption, string Icon, Action<FrameworkElement> Act);

/// Home. Every skin arranges it its own way (Skin.Home) from what's here: the greeting, what needs you, the four actions, the
/// readings, the last 24 hours, and recent files.
public sealed class HomePage : PageBase
{
    public HomePage(Shell s) : base(s)
    {
        void Again() { if (IsLoaded) RenderKeepingScroll(); }
        Loaded += (_, _) => { Needs.Look(Shell); Lately.Look(); Leftovers.Look(); };
        Needs.Changed += Again; Lately.Changed += Again; Leftovers.Changed += Again;
    }

    // MARK: What Home is made of

    public static string Greeting
    {
        get
        {
            var h = Vitals.Now.Hour;
            var part = h < 5 ? "Good evening" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening";
            return $"{part}, {(Demo.On ? "Alex" : Platform.FullUserName.Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? Platform.UserName)}";
        }
    }
    /// "1 thing needs you." or "Studio PC is on and doing well."
    public string Sentence => Needs.Sentence;
    public List<Need> Waiting => Needs.Now.Take(3).ToList();

    /// Speed Up, Free Up Space, Volume, Sleep: the same four, in the same order, on every device.
    public List<HomeAction> Actions => new()
    {
        new("speed", "Speed Up", "See what's slowing it", "speedup", _ => { Store.Set("apps.sort", "cpu"); Shell.Go("apps"); }),
        new("space", "Free Up Space", Leftovers.Total is double t and > 5e8 ? $"{Fmt.Gb(t)} could go" : "See what could go", "space", _ => Shell.Go("clean")),
        new("volume", "Volume", "Louder, softer, or off", "volume", Volume),
        new("sleep", "Sleep", "Rest until you're back", "sleep", _ => Platform.SleepPC()),
    };

    /// Anything past its mark first, then Storage, Memory, and Battery (Settings, Appearance, Show on Home).
    public List<Reading> Lines
    {
        get
        {
            var o = new List<Reading>();
            var cpu = Readings.Processor(() => Shell.Go("apps")); var heat = Readings.Heat(() => Shell.Go("tool:sensors"));
            if (cpu.Past) o.Add(cpu); if (heat.Past) o.Add(heat);
            if (Shown("home.storage")) o.Add(Readings.Storage("Storage", () => Shell.Go("clean")));
            if (Shown("home.memory")) o.Add(Readings.Memory(() => { Store.Set("apps.sort", "memory"); Shell.Go("apps"); }));
            if (Shown("home.battery") && Readings.Battery(() => VitalDetail.Show(Shell, "battery")) is { } b) o.Add(b);
            return o.OrderByDescending(r => r.Past).ToList();
        }
    }

    /// The last 24 hours: screen time, the apps used most, and the heart.
    public sealed record DayFacts(double Screen, List<AppSpan> Apps, List<(double from, double to)> Used, List<(double at, double bpm)> Heart, double Average, double High, DateTime? HighAt)
    {
        public string Words
        {
            get
            {
                var a = Screen >= 60 ? $"Screen time, {Fmt.Span(Screen)}." : "Screen time starts counting now.";
                return Heart.Count > 2 ? $"{a} Heart, average {Average:0}, highest {High:0}{(HighAt is DateTime t ? $" at {t:h:mm tt}" : "")}." : a;
            }
        }
    }
    public static DayFacts Day()
    {
        var now = Vitals.Now;
        if (Demo.On) return new(23_400, Demo.Top, Demo.Used, Demo.Day(), 72, 112, Demo.Now.Date.AddDays(-1).AddHours(16).AddMinutes(10));
        var (total, top, used) = AppTime.Shared.Last24(now, 4);
        var end = Time.Now; var pts = HealthLog.Shared.Samples.Where(s => s.T >= end - 86_400).ToList(); var high = pts.MaxBy(p => p.Bpm);
        return new(total, top, used, pts.Select(p => ((p.T - end + 86_400) / 86_400, p.Bpm)).ToList(), pts.Count > 0 ? pts.Average(p => p.Bpm) : Vitals.Bpm, high?.Bpm ?? Vitals.Bpm, high == null ? null : DateTimeOffset.FromUnixTimeSeconds((long)high.T).LocalDateTime);
    }

    public static List<RecentFile> Recent => Lately.Files;
    public static (int count, double bytes)? OldDownloads => Lately.OldDownloads;
    public void OpenRecent(RecentFile f) { if (!Demo.On) Platform.Open(f.Path); }

    /// The app that worked the PC hardest each of the last seven days, by share of the time.
    public static List<(string name, int share)> Hungriest(int n)
    {
        var since = Time.Now - 7 * 86_400; var l = (Demo.On ? Demo.History() : HealthLog.Shared.Samples.Where(s => s.T >= since)).Where(s => !string.IsNullOrEmpty(s.Top)).ToList();
        return l.Where(s => !WinFacts.IsSystem(s.Top!) && s.Top != "Windows").GroupBy(s => s.Top == "VitalOS" ? "Triage" : s.Top!).OrderByDescending(g => g.Count()).Take(n).Select(g => (g.Key, g.Count() * 100 / Math.Max(1, l.Count))).ToList();
    }

    /// Folders and tools to go to from Home: what's pinned, then the everyday folders.
    public List<NavItem> JumpTo => Nav.Pinned.Concat(Nav.Places().Where(p => p.Section == "").Select(p => new NavItem(p.Route, p.Name, p.Icon, p.Route))).ToList();

    /// Settings › Appearance › Show and hide: ids that are hidden, comma-separated.
    public static bool Shown(string id) => !(Store.Str("custom.hidden") ?? "").Split(',').Contains(id);

    // MARK: Cards that come and go: what works now, the phone, a key's updates running out. Each can be closed for good.

    public List<UIElement> Notices()
    {
        var o = new List<UIElement>();
        if (Demo.On) return o;
        var l = License.Shared;
        if (l.ReminderBanner != null && l.UpdatesDaysLeft is int d)
            o.Add(Notice("plan", RenewReminder.Title(d), RenewReminder.Detail(Flavor.IsStore), "Get Updates Forever", () => { try { Platform.Open(l.RenewLink); } catch { } }, () => { l.DismissReminder(); Render(); }));
        if (!Store.Bool("home.welcomeDone"))
            o.Add(Notice("heart", "Triage works now. Turn on extras when you need them.", $"Your {Phone.Word}, AI alerts, and opening at sign-in are in Settings whenever you want them. Nothing to set up before you start.",
                "See Settings", () => Shell.Go("settings"), () => { Store.Set("home.welcomeDone", true); Render(); }));
        var claude = Triage.Remote.AiConnect.Found().FirstOrDefault(t => t.Id == "claude");
        if (!Store.Bool("home.aiCardDone") && !(claude != null && Triage.Remote.AiConnect.IsConnected(claude) && Triage.Remote.RemoteServer.Shared.Devices.Count > 0))
            o.Add(Notice("ai", "Get a tap on your phone when Claude Code needs you", $"Permission prompts and questions buzz your {Phone.Word} once you've stepped away from this PC.",
                "Set It Up", () => AiSetup.Show(Shell), () => { Store.Set("home.aiCardDone", true); Render(); }));
        if (GetPhone.ShowOnHome()) o.Add(GetPhone.Card(() => { Store.Set("getPhone.dismissed", true); Render(); }));
        return o;
    }
    static UIElement Notice(string icon, string title, string detail, string button, Action go, Action close) =>
        Ui.Item(Ui.Icon(icon, 16, Look.Accent), title, detail, Ui.H(4, Ui.Btn(button, go, small: true), Ui.IconBtn("close", close, "Hide this", 10)));

    /// The volume, right where it was pressed: a slider, mute, and the way to every app's own.
    void Volume(FrameworkElement by)
    {
        var m = Mixer.Shared; if (!Demo.On) try { m.Refresh(); } catch { }
        var pop = new System.Windows.Controls.Primitives.Popup { PlacementTarget = by, Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom, StaysOpen = false, AllowsTransparency = true, VerticalOffset = 6 };
        pop.Child = new Box(Part.Menu, Ui.V(12, Ui.Row(Ui.T("Volume", 15, FontWeights.SemiBold), Ui.Toggle("Mute", m.Muted, m.SetMute)), Ui.Slide(0, 1, m.Master, v => $"{v * 100:0}%", v => m.SetMaster((float)v), 220, "Volume"),
            Ui.Btn("Sound Mixer", () => { pop.IsOpen = false; Shell.Go("tool:sound"); }, small: true).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left))) { Padding = new Thickness(18) };
        // the keyboard goes with it: arrows change the volume, and Esc closes this, not the page
        pop.Child.PreviewKeyDown += (_, e) => { if (e.Key != System.Windows.Input.Key.Escape) return; e.Handled = true; pop.IsOpen = false; };
        pop.Closed += (_, _) => { if (System.Windows.Input.Keyboard.FocusedElement is not DependencyObject d || pop.Child.IsAncestorOf(d) || d == pop.Child) by.Focus(); };
        pop.IsOpen = true;
        Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.Input, () => Ui.Find<Slider>(pop.Child, _ => true)?.Focus());
    }

    protected override UIElement Build() => Skin.Current.Home(this);
}

/// The folders the sidebar and Jump To know about (Windows' own favorites, plus folders you pin).
public static class Folders
{
    public static List<(string name, string path, string symbol)> Favorites
    {
        get
        {
            var l = new List<(string, string, string)>
            {
                ("Home", Places.Home, "house"), ("Desktop", Places.Desktop, "laptopcomputer"), ("Documents", Places.Documents, "doc"),
                ("Downloads", Places.Downloads, "arrow.down.circle"), ("Pictures", Places.Pictures, "photo"),
            };
            if (Directory.Exists(Places.Music)) l.Add(("Music", Places.Music, "music.note"));
            if (Directory.Exists(Places.Videos)) l.Add(("Videos", Places.Videos, "film"));
            return l.Where(x => Directory.Exists(x.Item2)).ToList();
        }
    }

    public static List<(string name, string path, string symbol)> Pinned =>
        (Store.Load<List<string>>("pinned-folders.json") ?? new()).Where(Directory.Exists).Select(p => (Name(p), p, Symbol(p))).ToList();

    public static void Pin(string path, bool on)
    {
        var l = Store.Load<List<string>>("pinned-folders.json") ?? new();
        l.RemoveAll(x => string.Equals(x, path, StringComparison.OrdinalIgnoreCase));
        if (on) l.Add(path);
        Store.Save("pinned-folders.json", l);
    }

    public static string Name(string p)
    {
        if (p == "::drives") return "This PC";
        var n = Path.GetFileName(p.TrimEnd('\\'));
        if (string.IsNullOrEmpty(n)) { try { var d = new DriveInfo(p); return string.IsNullOrEmpty(d.VolumeLabel) ? $"Local Disk ({p.TrimEnd('\\')})" : $"{d.VolumeLabel} ({p.TrimEnd('\\')})"; } catch { return p; } }
        return string.Equals(p, Places.Home, StringComparison.OrdinalIgnoreCase) ? Platform.UserName : n;
    }

    public static string Symbol(string p)
    {
        var n = Path.GetFileName(p.TrimEnd('\\')).ToLowerInvariant();
        if (p.Length <= 3) return "internaldrive";
        return n switch { "onedrive" or "icloud drive" or "icloudrive" or "dropbox" or "google drive" => "icloud.fill", "downloads" => "arrow.down.circle", "pictures" => "photo", "music" => "music.note", "videos" => "film", "desktop" => "laptopcomputer", "documents" => "doc", _ => "folder" };
    }

    /// Cloud drives and other disks you could add to the sidebar.
    public static List<string> Suggestions
    {
        get
        {
            var l = new List<string>();
            foreach (var n in new[] { "OneDrive", "iCloudDrive", "Dropbox", "Google Drive", "Box" })
            {
                var p = Path.Combine(Places.Home, n);
                if (Directory.Exists(p)) l.Add(p);
            }
            var od = Environment.GetEnvironmentVariable("OneDrive");
            if (!string.IsNullOrEmpty(od) && Directory.Exists(od) && !l.Contains(od, StringComparer.OrdinalIgnoreCase)) l.Add(od);
            foreach (var d in DriveInfo.GetDrives().Where(d => d.IsReady && d.Name != Path.GetPathRoot(Places.Home))) l.Add(d.Name);
            return l;
        }
    }
}
