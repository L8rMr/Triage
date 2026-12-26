using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using WinDevices = Windows.Devices;

namespace Triage.App;

public sealed class BtDevice
{
    public string Id = "", Name = "";
    public bool Connected;
    public int? Battery;
    public string Symbol => Name.ToLowerInvariant() switch
    {
        var n when n.Contains("bud") || n.Contains("pod") || n.Contains("head") || n.Contains("ear") || n.Contains("wh-") || n.Contains("wf-") || n.Contains("speaker") => "headphones",
        var n when n.Contains("mouse") || n.Contains("mx ") => "computermouse",
        var n when n.Contains("keyboard") || n.Contains("keys") => "keyboard",
        var n when n.Contains("controller") || n.Contains("xbox") || n.Contains("dualsense") || n.Contains("pad") => "gamecontroller",
        var n when n.Contains("iphone") || n.Contains("phone") => "iphone",
        _ => "wave.3.right",
    };
}

/// Bluetooth through Windows' own APIs: the radio switch, paired devices, connected or not, battery when the device reports it.
public static class Bluetooth
{
    const string Classic = "{e0cbf06c-cd8b-4647-bb8a-263b43f0f974}", LE = "{bb7bb05e-5972-42b5-94fc-76eaa7084d49}";
    const string BatteryKey = "{104EA319-6EE2-4701-BD47-8DDBF425BBE5} 2";

    public static async Task<bool?> Power()
    {
        try
        {
            var radios = await WinDevices.Radios.Radio.GetRadiosAsync();
            var bt = radios.FirstOrDefault(r => r.Kind == WinDevices.Radios.RadioKind.Bluetooth);
            return bt == null ? null : bt.State == WinDevices.Radios.RadioState.On;
        }
        catch { return null; }
    }

    public static async Task<bool> SetPower(bool on)
    {
        try
        {
            if (await WinDevices.Radios.Radio.RequestAccessAsync() != WinDevices.Radios.RadioAccessStatus.Allowed) return false;
            var radios = await WinDevices.Radios.Radio.GetRadiosAsync();
            var bt = radios.FirstOrDefault(r => r.Kind == WinDevices.Radios.RadioKind.Bluetooth);
            return bt != null && await bt.SetStateAsync(on ? WinDevices.Radios.RadioState.On : WinDevices.Radios.RadioState.Off) == WinDevices.Radios.RadioAccessStatus.Allowed;
        }
        catch { return false; }
    }

    public static async Task<List<BtDevice>> Devices()
    {
        var sel = $"(System.Devices.Aep.ProtocolId:=\"{Classic}\" OR System.Devices.Aep.ProtocolId:=\"{LE}\") AND System.Devices.Aep.IsPaired:=System.StructuredQueryType.Boolean#True";
        var found = await WinDevices.Enumeration.DeviceInformation.FindAllAsync(sel, new[] { "System.Devices.Aep.IsConnected", BatteryKey },
            WinDevices.Enumeration.DeviceInformationKind.AssociationEndpoint);
        var list = new List<BtDevice>();
        foreach (var d in found)
        {
            if (string.IsNullOrWhiteSpace(d.Name)) continue;
            var b = new BtDevice
            {
                Id = d.Id, Name = d.Name,
                Connected = d.Properties.TryGetValue("System.Devices.Aep.IsConnected", out var c) && c is bool cb && cb,
                Battery = d.Properties.TryGetValue(BatteryKey, out var bat) && bat is byte by ? by : null,
            };
            var same = list.FirstOrDefault(x => x.Name == b.Name);       // one device often shows up as Classic and LE
            if (same == null) list.Add(b);
            else { same.Connected |= b.Connected; same.Battery ??= b.Battery; }
        }
        return list.OrderByDescending(x => x.Connected).ThenBy(x => x.Name).ToList();
    }
}

/// The panel that opens from the tray icon, like the Mac's menu bar panel: Vitals · Wi-Fi & Bluetooth · Sound.
public sealed class TrayPanel : Window
{
    static TrayPanel? shared;
    public static TrayPanel? Current => shared;
    public void Show(string t) { tab = t; Store.Set("panel.tab", t); if (!IsVisible) Open(); else { Build(); _ = Refresh(); } }
    string tab = Store.Str("panel.tab") ?? "vitals";
    readonly Border body = new();
    readonly DispatcherTimer tick = new() { Interval = TimeSpan.FromSeconds(1.5) };
    PulseLine pulse = null!; Border head = new();
    List<BtDevice> bt = new();
    bool? btOn; ContextMenu? menu;
    long? caches;
    bool clearing, showNetworks = true;
    string? speed;
    DateTime closedAt;

    public static TrayPanel Make() => shared ??= new TrayPanel();

    public static void Toggle()
    {
        shared ??= new TrayPanel();
        if (shared.IsVisible) { shared.Hide(); return; }
        if ((DateTime.Now - shared.closedAt).TotalMilliseconds < 250) return;   // the click that closed it
        shared.Open();
    }

    TrayPanel()
    {
        WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ResizeMode = ResizeMode.NoResize; Title = "Triage";
        Topmost = true; ShowInTaskbar = false; SizeToContent = SizeToContent.WidthAndHeight;
        Deactivated += (_, _) => { if (Demo.On) return; Hide(); closedAt = DateTime.Now; };
        IsVisibleChanged += (_, _) => { if (IsVisible) tick.Start(); else tick.Stop(); };
        tick.Tick += (_, _) => { Head(); if (tab == "vitals" && menu?.IsOpen != true && Mouse.LeftButton != MouseButtonState.Pressed) Draw(); };      // not under an open menu, and never under a press, or the click is lost
        SizeChanged += (_, _) => { if (IsVisible) Corner(); };      // Connectivity and Sound are taller than Vitals, and every theme has its own height
        PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) Hide(); };
        Look.Changed += Build;
        Build();
    }


    void Open()
    {
        Build();
        Show();
        UpdateLayout();
        Corner();
        Activate();
        Monitor.Showing = true;
        _ = Refresh();
    }

    /// By the clock, whatever size it is.
    void Corner() { var wa = SystemParameters.WorkArea; Left = wa.Right - ActualWidth - 4; Top = Math.Max(wa.Top, wa.Bottom - ActualHeight - 4); }

    async Task Refresh()
    {
        if (Demo.On) return;
        if (tab == "net")
        {
            btOn = await Bluetooth.Power();
            try { bt = await Bluetooth.Devices(); } catch { bt = new(); }
            await Task.Run(() => WiFi.Shared.Refresh(false));
            Draw();
        }
        if (tab == "vitals" && caches == null)
        {
            caches = await Task.Run(() =>
            {
                long t = 0;
                foreach (var c in Cleaner.Targets().Where(x => x.Safe && x.Id != "trash")) { Cleaner.Measure(c); t += c.Size; }
                return t;
            });
            Draw();
        }
    }

    void Go(string route) { Hide(); TriageApplication.Current.Go(route); }

    void Build()
    {
        var app = TriageApplication.Current; var skin = Skin.Current;
        FontFamily = skin.Font; Foreground = Look.Text;
        TextOptions.SetTextFormattingMode(this, skin.Formatting(VisualTreeHelper.GetDpi(this).DpiScaleX)); TextOptions.SetTextRenderingMode(this, skin.Smooth ? TextRenderingMode.Auto : TextRenderingMode.Aliased);
        if (body.Parent is Panel old) old.Children.Remove(body); if (head.Parent is Panel was) was.Children.Remove(head);
        var side = new Thickness(16, 0, 16, 0); var col = new StackPanel();
        pulse = Ui.Pulse(PulseSize.Panel); pulse.Height = 62; pulse.Margin = new Thickness(0, 6, 0, 4); pulse.Cursor = Cursors.Hand; pulse.ToolTip = "See what's behind it"; pulse.MouseLeftButtonUp += (_, _) => Go("heart");
        Head(); col.Children.Add(head); col.Children.Add(pulse);
        col.Children.Add(TrayTabs().Also(x => x.Margin = new Thickness(16, 0, 16, 10)));
        body.Margin = side; col.Children.Add(body);
        if (skin.Slot("tray", null) is FrameworkElement extra) { extra.Margin = new Thickness(16, 10, 16, 0); col.Children.Add(extra); }
        var foot = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1, Margin = new Thickness(12, 0, 12, 0) };
        foreach (var b in new[] { Ui.Btn("Open Triage", () => { Hide(); app.ShowMain(); }, primary: true), Ui.Btn("Free Up Space", () => Go("clean")) }) { b.Margin = new Thickness(4, 0, 4, 0); b.HorizontalAlignment = HorizontalAlignment.Stretch; if (b is Control c) c.HorizontalContentAlignment = HorizontalAlignment.Center; foot.Children.Add(b); }
        col.Children.Add(Rule(10, 12)); col.Children.Add(foot);
        if (Pro.TrialChip(() => Go("settings:license")) is FrameworkElement chip) { chip.HorizontalAlignment = HorizontalAlignment.Center; chip.Margin = new Thickness(0, 10, 0, 0); col.Children.Add(chip); }
        if (skin.Tray(new TrayParts(head, pulse, () => TrayTabs(), body, () => { foreach (var e in new FrameworkElement[] { head, pulse, body }) if (e.Parent is Panel in_) in_.Children.Remove(e); }, foot, () => { Hide(); closedAt = DateTime.Now; })) is { } own) { Content = own; Draw(); return; }
        Content = skin.PanelFrame(new StackPanel { Width = 340 * Math.Max(1, Math.Min(1.25, Look.TextScale)), Margin = new Thickness(0, 14, 0, 12), Children = { col } });
        Draw();
    }
    FrameworkElement TrayTabs() => Ui.Segments(new List<(string, string)> { ("vitals", "Vitals"), ("net", "Connectivity"), ("sound", "Sound") }, tab, t => { tab = t; Store.Set("panel.tab", t); Build(); _ = Refresh(); }, wide: true);
    static Border Rule(double above, double below) => new() { Height = 1, Background = Look.Stroke, Margin = new Thickness(16, above, 16, below) };

    /// The same sentence as Home, and the bpm.
    void Head()
    {
        var n = Ui.H(6, new TextBlock { Text = $"{Math.Round(App.Vitals.Bpm)}", FontFamily = Skin.Current.NumberFont, FontSize = 34 * Look.TextScale, FontWeight = FontWeights.Medium, Foreground = Look.Text, LineHeight = 30 * Look.TextScale, LineStackingStrategy = LineStackingStrategy.BlockLineHeight }, Ui.T($"bpm, {App.Vitals.Word}", 11, color: Look.Secondary));
        foreach (FrameworkElement k in n.Children) k.VerticalAlignment = VerticalAlignment.Bottom;
        n.VerticalAlignment = VerticalAlignment.Bottom;
        // the panel is for how the PC is; what needs you is one press away
        var say = Ui.T(Demo.On ? $"{App.Vitals.Computer} is on and doing well." : Needs.Sentence, Skin.Current.PanelTitle, FontWeights.SemiBold, wrap: true); say.VerticalAlignment = VerticalAlignment.Bottom; say.MaxWidth = 170;
        if (Needs.Count > 0 && !Demo.On) { say.Cursor = Cursors.Hand; say.MouseLeftButtonUp += (_, _) => Go("home"); }
        var d = new DockPanel { Margin = new Thickness(16, 0, 16, 0) }; DockPanel.SetDock(n, Dock.Right); d.Children.Add(n); d.Children.Add(say); head.Child = d;
    }

    void Draw()
    {
        UIElement c;
        try { c = tab switch { "net" => Connectivity(), "sound" => Sound(), _ => Vitals_() }; }
        catch (Exception e) { c = Ui.Trouble("Couldn't show this.", e.Message); }
        body.Child = tab == "vitals" ? c : new ScrollViewer { Content = c, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Height = 316, Focusable = false };
    }

    // MARK: Vitals

    UIElement Vitals_()
    {
        var s = App.Vitals.Snap; var v = new StackPanel();
        void Line(Reading r, string value) => v.Children.Add(Skin.Current.SmallLine(r with { Open = null }, value));
        Line(Readings.Processor(null), $"{s.Cpu:0}%"); Line(Readings.Memory(null), $"{Fmt.Ram(s.MemUsed).Replace(" GB", "")} of {Fmt.Ram(s.MemTotal)}"); var heat = Readings.Heat(null); Line(heat, heat.Value);
        Line(Readings.Storage("Storage", null), $"{Fmt.Gb(s.DiskFree)} free"); if (Readings.Battery(null) is { } b) Line(b, b.Value);
        v.Children.Add(Rule(10, 10).Also(r => r.Margin = new Thickness(0, 10, 0, 10)));
        FrameworkElement more = null!; more = Ui.IconBtn("more", () => Nav.Open(more, menu = More()), "Quick fixes and more"); more.Margin = new Thickness(0, -8, -6, -8);
        v.Children.Add(Ui.Row(Ui.T("Using the most", 11, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center), more));
        foreach (var a in App.Vitals.RealApps.OrderByDescending(a => a.Cpu).ThenByDescending(a => a.Memory).Take(3))
        {
            var app = a;
            v.Children.Add(Ui.Row(Ui.H(0, Ui.T(a.Name, 13).Also(t => { t.MaxWidth = 170; t.VerticalAlignment = VerticalAlignment.Center; })), Ui.H(12, Ui.T(Demo.On ? Fmt.Ram(a.Memory) : a.Cpu >= 1 ? $"{a.Cpu:0}%, {Fmt.Ram(a.Memory)}" : Fmt.Ram(a.Memory), 13, color: Look.Secondary), Ui.Link("Quit", () => { Monitor.Shared.Quit(app); TriageApplication.Current.Main?.Toast($"{app.Name} was asked to quit."); Draw(); }).Also(l => System.Windows.Automation.AutomationProperties.SetName(l, $"Quit {app.Name}")))).Also(r => r.Height = 32));
        }
        return v;
    }

    /// Everything else the panel does: the quick fixes, search, settings, and quitting Triage.
    ContextMenu More()
    {
        var s = App.Vitals.Snap; var m = new ContextMenu();
        var idle = App.Vitals.RealApps.Where(a => a.Memory > 100_000_000 && a.Processes.All(p => { try { return Process.GetProcessById(p.Pid).MainWindowHandle == IntPtr.Zero; } catch { return true; } })).ToList();
        MenuItem Item(string t, Action a, bool on, string tip) => Shell.Menu(t, a).Also(i => { i.IsEnabled = on; i.ToolTip = tip; });
        m.Items.Add(Item(idle.Count == 0 ? "Quit Idle Apps" : $"Quit {ToolPages.Plural(idle.Count, "Idle App")} ({Fmt.Mem(idle.Aggregate(0UL, (t, a) => t + a.Memory))})", () => { foreach (var a in idle) Monitor.Shared.Quit(a); Draw(); }, idle.Count > 0, idle.Count == 0 ? "Every app has a window open." : "No window open: " + string.Join(", ", idle.Select(a => a.Name))));
        m.Items.Add(Item(clearing ? "Clearing Caches" : caches is > 0 ? $"Clear Caches ({Fmt.Bytes(caches.Value)})" : "Clear Caches", ClearCaches, caches is > 0 && !clearing, "Copies apps keep to open faster. They make new ones."));
        m.Items.Add(Item("Remind Me to Restart Tonight", RemindTonight, true, s.SwapUsed > 0 ? $"At 10 PM. A restart clears the {Fmt.Mem(s.SwapUsed)} Windows has set aside on the disk." : "At 10 PM. A restart clears anything stuck in the background."));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Search", () => { Hide(); QuickSearch.Toggle(); }, "Alt+Space"));
        m.Items.Add(Shell.Menu("Settings", () => Go("settings")));
        m.Items.Add(new Separator());
        m.Items.Add(Shell.Menu("Quit Triage", TriageApplication.Current.Quit));
        return m;
    }

    static DispatcherTimer? reminder;
    static void RemindTonight()
    {
        var at = DateTime.Today.AddHours(22);
        if (at < DateTime.Now) at = at.AddDays(1);
        reminder?.Stop();
        reminder = new DispatcherTimer { Interval = at - DateTime.Now };
        reminder.Tick += (_, _) => { reminder!.Stop(); Tray.Balloon("Time for a restart", "Save your work first. A restart clears anything stuck in the background."); };
        reminder.Start();
        Tray.Balloon("Triage", "You'll get a reminder to restart at 10 PM.");
    }

    void ClearCaches()
    {
        clearing = true; Draw();
        var freed = caches ?? 0;
        Task.Run(() =>
        {
            foreach (var t in Cleaner.Targets().Where(x => x.Safe && x.Id != "trash")) { Cleaner.Measure(t); foreach (var p in t.Parts) try { Cleaner.Remove(p.Path); } catch { } }
        }).ContinueWith(_ => Dispatcher.BeginInvoke(() => { clearing = false; caches = 0; Draw(); Tray.Balloon("Triage", $"Cleared {Fmt.Bytes(freed)} of caches."); }));
    }

    // MARK: Connectivity

    UIElement Connectivity()
    {
        var w = WiFi.Shared; var v = new StackPanel();
        var how = !w.PowerOn ? "Off" : w.Ssid == null ? "Not connected" : $"{(w.Rssi > 70 ? "Strong" : w.Rssi > 40 ? "Good" : "Weak")} signal{(w.TxRate > 0 ? $", {w.TxRate:0} megabits a second" : "")}";
        v.Children.Add(Ui.Item(Ui.Icon("wifi", 16, Look.Accent), w.Ssid ?? "Wi-Fi", how, Ui.Toggle("", w.PowerOn, on => Task.Run(() => { w.SetPower(on); w.Refresh(true); }).ContinueWith(_ => Dispatcher.BeginInvoke(Draw)), "Wi-Fi")));
        // they wrap when a theme draws them as buttons, or the speed is there to read
        var links = new WrapPanel(); foreach (var l in new[] { Ui.Link(speed ?? "Test the Speed", () => _ = SpeedTest()), Ui.Link("Wi-Fi", () => Go("tool:wifi")), Ui.Link("Network by App", () => Go("tool:network")) }) links.Children.Add(new Border { Child = l, Margin = new Thickness(0, 0, 4, 4) });
        links.Margin = new Thickness(((Border)links.Children[0]).Child is Press { Part: Part.Link } ? -4 : 0, 0, 0, 0); v.Children.Add(links);
        var others = w.Networks.Where(n => n.Ssid != w.Ssid).OrderByDescending(n => n.Rssi).ToList();
        if (w.PowerOn && others.Count > 0)
        {
            v.Children.Add(Ui.Row(Ui.T("Other networks", 11, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center), Ui.IconBtn(showNetworks ? "up" : "down", () => { showNetworks = !showNetworks; Draw(); }, showNetworks ? "Hide them" : "Show them", 11)));
            if (showNetworks) foreach (var n in others.Take(8))
            {
                var net = n;
                v.Children.Add(new Press(Part.Row, Ui.Row(Ui.H(10, Ui.Icon("wifi", 13, null!), Ui.Lbl(n.Ssid)), Ui.T(n.Secure ? "Has a password" : "Open", 11, color: Look.Secondary).Also(t => t.VerticalAlignment = VerticalAlignment.Center)), () =>
                {
                    string? pw = null;
                    if (net.Secure && !net.Known) { Hide(); pw = Ask.Text($"Join {net.Ssid}", "Password", yes: "Join", secret: true); if (pw == null) return; }
                    Task.Run(() => { w.Join(net, pw); w.Refresh(false); }).ContinueWith(_ => Dispatcher.BeginInvoke(Draw));
                }, $"Join {n.Ssid}") { MinHeight = 32, HorizontalContentAlignment = HorizontalAlignment.Stretch, Margin = new Thickness(-10, 0, -10, 0) });
            }
        }
        v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Margin = new Thickness(0, 8, 0, 4) });
        v.Children.Add(Ui.Item(Ui.Icon("bluetooth", 16, Look.Accent), "Bluetooth", btOn == null ? "This PC doesn't have it" : btOn == true ? $"{bt.Count(d => d.Connected)} connected" : "Off", btOn == null ? null : Ui.Toggle("", btOn == true, on => _ = Task.Run(async () => { await Bluetooth.SetPower(on); btOn = await Bluetooth.Power(); }).ContinueWith(_ => Dispatcher.BeginInvoke(Draw)), "Bluetooth")));
        if (btOn != true) return v;
        if (bt.Count == 0) v.Children.Add(Ui.Note("Nothing is paired yet. Pair new things in Windows Settings, Bluetooth."));
        foreach (var d in bt)
            v.Children.Add(Ui.Item(Ui.Icon(d.Symbol, 16, d.Connected ? Look.Text : Look.Tertiary), d.Name, d.Connected ? "Connected" : "Not connected", d.Connected && d.Battery is int b ? Ui.T($"{b}%", 13, color: b < 25 ? Look.Warn : Look.Secondary) : null, () => { Hide(); Platform.Open("ms-settings:bluetooth"); }).Also(x => x.ToolTip = d.Connected ? "Open Bluetooth settings" : $"Connect {d.Name} in Bluetooth settings"));
        return v;
    }

    /// 25 MB from Cloudflare's speed test server, timed.
    async Task SpeedTest()
    {
        speed = "Testing"; Draw();
        try
        {
            using var h = new HttpClient { Timeout = TimeSpan.FromSeconds(40) };
            var sw = Stopwatch.StartNew();
            var bytes = await h.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=25000000");
            speed = $"{bytes.Length * 8 / sw.Elapsed.TotalSeconds / 1_000_000:0} megabits a second";
        }
        catch { speed = "Couldn't test. Try again"; }
        Draw();
    }

    // MARK: Sound

    UIElement Sound()
    {
        var m = Mixer.Shared;
        if (!Demo.On) m.Refresh();
        var v = new StackPanel(); FrameworkElement Slide(double value, Action<double> set, string name) => new Slider { Minimum = 0, Maximum = 1, Value = value, Margin = new Thickness(0, 2, 0, 4) }.Also(s => { s.ValueChanged += (_, e) => set(e.NewValue); System.Windows.Automation.AutomationProperties.SetName(s, name); });
        v.Children.Add(Ui.Item(Ui.Icon(m.Muted ? "mute" : "volume", 16, Look.Accent), "Volume", m.Muted ? "Off" : $"{m.Master * 100:0}%", Ui.Toggle("Mute", m.Muted, x => { m.SetMute(x); Draw(); })));
        v.Children.Add(Slide(m.Master, x => m.SetMaster((float)x), "Volume"));
        if (m.Devices.Count > 1) v.Children.Add(Ui.Combo(m.Devices.Select((d, i) => (i, d.Name)), m.OutputIndex, i => { if (i == m.OutputIndex) return; m.SetOutput(i); Draw(); }, name: "Play sound through").Also(c => c.Margin = new Thickness(0, 4, 0, 8)));
        if (m.Apps.Count > 0) v.Children.Add(Ui.T("Apps", 11, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 8, 0, 2)));
        foreach (var a in m.Apps.Take(6))
        {
            var app = a; var s = (Slider)Slide(a.Level, x => m.SetLevel(app.Id, (float)x), a.Name); s.Width = 150;
            v.Children.Add(Ui.Row(Ui.H(10, Ui.AppIcon(App.Vitals.Apps.FirstOrDefault(x => x.Name == a.Name)?.ExePath, a.Name, 20), Ui.T(a.Name, 13).Also(t => t.MaxWidth = 120)), s).Also(r => r.MinHeight = 34));
        }
        var off = m.MicMuted;
        v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Margin = new Thickness(0, 8, 0, 4) });
        v.Children.Add(Ui.Item(Ui.Icon("mic", 16, off ? Look.Tertiary : Look.Accent), m.MicName ?? "Microphone", off ? "Off for every app" : "On", Ui.Toggle("", !off, on => { try { m.SetMicMute(!on); } catch { } Draw(); }, "Microphone")));
        return v;
    }
}
