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
    readonly Border body = new() { Height = 372 };
    readonly DispatcherTimer tick = new() { Interval = TimeSpan.FromSeconds(1.5) };
    readonly PulseLine pulse = new(60, Colors.LimeGreen) { Height = 36 };
    List<BtDevice> bt = new();
    bool? btOn;
    long? caches;
    bool clearing, showNetworks;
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
        WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ResizeMode = ResizeMode.NoResize;
        Topmost = true; ShowInTaskbar = false; Width = 372; SizeToContent = SizeToContent.Height;
        Deactivated += (_, _) => { Hide(); closedAt = DateTime.Now; };
        IsVisibleChanged += (_, _) => { if (IsVisible) tick.Start(); else tick.Stop(); };
        tick.Tick += (_, _) => { if (tab == "vitals") Draw(); };
        Look.Changed += Build;
        Build();
    }

    void Open()
    {
        Build();
        var wa = SystemParameters.WorkArea;
        Show();
        UpdateLayout();
        Left = wa.Right - ActualWidth - 4; Top = wa.Bottom - ActualHeight - 4;
        Activate();
        Monitor.Showing = true;
        _ = Refresh();
    }

    async Task Refresh()
    {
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

    void Build()
    {
        var tabs = Ui.Segments(new List<(string, string)> { ("vitals", "Vitals"), ("net", "Wi-Fi & Bluetooth"), ("sound", "Sound") }, tab, t =>
        {
            tab = t; Store.Set("panel.tab", t); Build(); _ = Refresh();
        });
        var footer = Ui.Row(Ui.H(4,
            Ui.IconBtn("magnifyingglass", () => { Hide(); QuickSearch.Toggle(); }, "Search (Alt+Space)"),
            Ui.IconBtn("gearshape", () => { Hide(); TriageApplication.Current.Go("settings"); }, "Settings"),
            Ui.Btn("Open Triage", () => { Hide(); TriageApplication.Current.ShowMain(); }, small: true)),
            Ui.H(0, Pro.TrialChip(() => { Hide(); TriageApplication.Current.Go("settings:license"); }) ?? new Border(), Ui.Btn("Quit", TriageApplication.Current.Quit, small: true)));
        if (body.Parent is Panel old) old.Children.Remove(body);
        var v = Ui.V(8, tabs.Also(x => x.HorizontalAlignment = HorizontalAlignment.Stretch), body, footer);
        Content = new Border
        {
            Child = v, Padding = new Thickness(10), Margin = new Thickness(10),
            Background = Look.Bg, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(Math.Max(6, Math.Min(14, Look.Radius + 2))),
            Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 22, ShadowDepth = 3, Opacity = 0.4 },
        };
        Draw();
    }

    void Draw()
    {
        UIElement c;
        try { c = tab switch { "net" => Connectivity(), "sound" => Sound(), _ => Vitals_() }; }
        catch (Exception e) { c = Ui.T(e.Message, 12, color: Look.Warn, wrap: true); }
        body.Child = new ScrollViewer { Content = c, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden };
    }

    // MARK: Vitals

    UIElement Vitals_()
    {
        var s = App.Vitals.Snap;
        var color = App.Vitals.HeartColor;
        pulse.Bpm = App.Vitals.Bpm; pulse.Color = color;
        if (pulse.Parent is Panel pp) pp.Children.Remove(pulse);
        var head = new Grid();
        head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        head.ColumnDefinitions.Add(new ColumnDefinition());
        head.Children.Add(Ui.V(1, Ui.T($"{Math.Round(App.Vitals.Bpm)}", 26, FontWeights.SemiBold, Look.B(color)), Ui.T($"bpm · {App.Vitals.Heart?.Status ?? "—"}", 10, color: Look.Secondary)).Also(x => x.Margin = new Thickness(0, 0, 10, 0)));
        Grid.SetColumn(pulse, 1); head.Children.Add(pulse);
        var headCard = new Border { Child = head, Padding = new Thickness(8), CornerRadius = new CornerRadius(10), Background = Look.B(0x000000, 64), Cursor = Cursors.Hand, ToolTip = "Your PC's heartbeat. Click for the full monitor." };
        headCard.MouseLeftButtonUp += (_, _) => { Hide(); TriageApplication.Current.Go("heart"); };
        var thermal = App.Vitals.Heart?.Factors.FirstOrDefault(f => f.Id == "thermal")?.Reading ?? "—";
        var stats = new UniformGrid4(Stat("CPU", Fmt.Pct(s.Cpu), Look.Cpu), Stat("Memory", Fmt.Bytes(s.MemUsed), Look.Mem), Stat("Heat", thermal, Look.Net), Stat("Disk free", Fmt.Bytes(s.DiskFree), Look.Accent));
        var v = Ui.V(8, headCard, stats, Ui.T("USING THE MOST", 10, FontWeights.SemiBold, Look.Secondary).Also(t => t.Margin = new Thickness(0, 2, 0, 0)));
        foreach (var a in App.Vitals.Apps.Where(a => !a.IsSystem && !App.Vitals.IsMe(a)).OrderByDescending(a => a.Cpu).Take(3))
        {
            var app = a;
            v.Children.Add(Ui.Row(Ui.H(8, new Image { Source = Thumbs.Icon(a.ExePath, 32), Width = 18, Height = 18 }, Ui.T(a.Name, 12).Also(t => t.MaxWidth = 150)),
                Ui.H(8, Ui.T(Fmt.Pct(a.Cpu), 11, color: a.Cpu > 50 ? Look.Warn : Look.Text, mono: true), Ui.T(Fmt.Bytes(a.Memory), 11, color: Look.Secondary, mono: true).Also(t => { t.Width = 58; t.TextAlignment = TextAlignment.Right; }),
                    Ui.IconBtn("xmark", () => { Monitor.Shared.Quit(app); TriageApplication.Current.Main?.Toast($"Quit {app.Name}"); Draw(); }, $"Quit {a.Name}", 9))).Also(r => r.MinHeight = 28));
        }
        // the three quick fixes
        var idle = App.Vitals.Apps.Where(a => !a.IsSystem && !App.Vitals.IsMe(a) && a.Memory > 100_000_000 && a.Processes.All(p => { try { return Process.GetProcessById(p.Pid).MainWindowHandle == IntPtr.Zero; } catch { return true; } })).ToList();
        var idleBytes = idle.Aggregate(0UL, (t, a) => t + a.Memory);
        v.Children.Add(new UniformGrid3(
            Fix(idle.Count == 0 ? "No idle apps" : $"Quit {idle.Count} idle", idle.Count == 0 ? "memory in use" : $"frees {Fmt.Bytes(idleBytes)}", idle.Count > 0,
                "Quits apps with no windows open: " + string.Join(", ", idle.Select(a => a.Name)), () => { foreach (var a in idle) Monitor.Shared.Quit(a); Draw(); }),
            Fix("Restart tonight", s.SwapUsed > 0 ? $"clears {Fmt.Bytes(s.SwapUsed)} page file" : "a fresh start", true,
                "Reminds you at 10 pm. A restart clears the page file and stuck background work.", RemindTonight),
            Fix(clearing ? "Clearing…" : caches is long cb && cb > 0 ? $"Clear {Fmt.Bytes(cb)}" : "Clear caches", "of disk (caches)", (caches ?? 0) > 0 && !clearing,
                "Caches and temporary files that rebuild on their own.", ClearCaches)).Also(g => g.Margin = new Thickness(0, 4, 0, 0)));
        return v;
    }

    static UIElement Stat(string t, string v, Brush c) => new Border
    {
        Background = Look.Faint, CornerRadius = new CornerRadius(8), Padding = new Thickness(7, 5, 7, 5), Margin = new Thickness(0, 0, 6, 0),
        Child = Ui.V(1, Ui.T(t, 9, color: Look.Secondary), new Viewbox { StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left, Child = Ui.T(v, 12, FontWeights.SemiBold, c) }),
    };

    static UIElement Fix(string title, string sub, bool on, string tip, Action run)
    {
        var b = new Border
        {
            CornerRadius = new CornerRadius(9), MinHeight = 38, Margin = new Thickness(0, 0, 6, 0), ToolTip = tip, Padding = new Thickness(4),
            Background = on ? Look.Accent : Look.Faint, Cursor = on ? Cursors.Hand : Cursors.Arrow,
            Child = Ui.V(1, Ui.T(title, 11, FontWeights.SemiBold, on ? Brushes.White : Look.Secondary).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center),
                Ui.T(sub, 9, color: on ? Brushes.White : Look.Secondary).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.Opacity = 0.8; })).Also(x => x.VerticalAlignment = VerticalAlignment.Center),
        };
        if (on) b.MouseLeftButtonUp += (_, _) => run();
        return b;
    }

    static DispatcherTimer? reminder;
    static void RemindTonight()
    {
        var at = DateTime.Today.AddHours(22);
        if (at < DateTime.Now) at = at.AddDays(1);
        reminder?.Stop();
        reminder = new DispatcherTimer { Interval = at - DateTime.Now };
        reminder.Tick += (_, _) => { reminder!.Stop(); Tray.Balloon("Time for a restart", "Save your work and restart: it clears the page file and anything stuck in the background."); };
        reminder.Start();
        Tray.Balloon("Triage", "I'll remind you to restart at 10 pm.");
    }

    void ClearCaches()
    {
        clearing = true; Draw();
        var freed = caches ?? 0;
        Task.Run(() =>
        {
            foreach (var t in Cleaner.Targets().Where(x => x.Safe && x.Id != "trash")) { Cleaner.Measure(t); foreach (var p in t.Parts) try { Cleaner.Remove(p.Path); } catch { } }
        }).ContinueWith(_ => Dispatcher.BeginInvoke(() => { clearing = false; caches = 0; Draw(); Tray.Balloon("Triage", $"Cleared {Fmt.Bytes(freed)} of caches"); }));
    }

    // MARK: Wi-Fi & Bluetooth

    UIElement Connectivity()
    {
        var w = WiFi.Shared;
        var v = new StackPanel();
        var detail = !w.PowerOn ? "Turn it on with the switch" : w.Ssid == null ? "Pick a network below" : $"{(w.TxRate > 0 ? $"{w.TxRate:0} Mbps link · " : "")}{(w.Rssi > 70 ? "strong" : w.Rssi > 40 ? "good" : "weak")} signal";
        v.Children.Add(Ui.Row(Ui.H(10, Ui.Icon("wifi", 15, Look.Accent).Also(i => i.Width = 20), Ui.V(1, Ui.T(w.Ssid ?? "Wi-Fi", 13, FontWeights.SemiBold), Ui.T(detail, 10, color: Look.Secondary))),
            Ui.Toggle("", w.PowerOn, on => Task.Run(() => { w.SetPower(on); w.Refresh(true); }).ContinueWith(_ => Dispatcher.BeginInvoke(Draw)))));
        v.Children.Add(new UniformGrid3(
            Tool(speed ?? "Speed test", speed == null ? "download speed" : "tap to test again", () => _ = SpeedTest()),
            Tool("Wi-Fi tool", "signal, networks", () => { Hide(); TriageApplication.Current.Go("tool:wifi"); }),
            Tool("Network by app", "who's using it", () => { Hide(); TriageApplication.Current.Go("tool:network"); })).Also(g => g.Margin = new Thickness(0, 8, 0, 0)));
        var others = w.Networks.Where(n => n.Ssid != w.Ssid).OrderByDescending(n => n.Rssi).ToList();
        if (w.PowerOn && others.Count > 0)
        {
            var hdr = Ui.Row(Ui.T("Other networks", 12, FontWeights.SemiBold), Ui.T(showNetworks ? "▾" : "▸", 12, color: Look.Secondary));
            var hb = new Border { Child = hdr, Background = Brushes.Transparent, Cursor = Cursors.Hand, Margin = new Thickness(0, 8, 0, 2) };
            hb.MouseLeftButtonUp += (_, _) => { showNetworks = !showNetworks; Draw(); };
            v.Children.Add(hb);
            if (showNetworks)
                foreach (var n in others.Take(8))
                {
                    var net = n;
                    var r = new Border
                    {
                        Child = Ui.Row(Ui.H(8, Ui.T(new string('▮', Math.Max(1, n.Bars)) + new string('▯', Math.Max(0, 4 - n.Bars)), 10, color: Look.Accent, mono: true), Ui.T(n.Ssid, 12)), Ui.T(n.Secure ? "🔒" : "", 10)),
                        Padding = new Thickness(4, 4, 4, 4), Cursor = Cursors.Hand, Background = Brushes.Transparent,
                    };
                    r.MouseLeftButtonUp += (_, _) =>
                    {
                        string? pw = null;
                        if (net.Secure && !net.Known) { Hide(); pw = Ask.Text("Join " + net.Ssid, "Password:"); if (pw == null) return; }
                        Task.Run(() => { w.Join(net, pw); w.Refresh(false); }).ContinueWith(_ => Dispatcher.BeginInvoke(Draw));
                    };
                    v.Children.Add(r);
                }
        }
        v.Children.Add(new Border { Height = 1, Background = Look.Stroke, Margin = new Thickness(0, 10, 0, 10) });
        v.Children.Add(Ui.Row(Ui.H(10, Ui.Icon("wave.3.right", 15, Look.Cpu).Also(i => i.Width = 20), Ui.T("Bluetooth", 13, FontWeights.SemiBold)),
            btOn == null ? (UIElement)Ui.T("no Bluetooth", 10, color: Look.Tertiary) : Ui.Toggle("", btOn == true, on => _ = Task.Run(async () => { await Bluetooth.SetPower(on); btOn = await Bluetooth.Power(); }).ContinueWith(_ => Dispatcher.BeginInvoke(Draw)))));
        if (btOn == true)
        {
            if (bt.Count == 0) v.Children.Add(Ui.T("No paired devices yet. Pair new ones in Settings › Bluetooth.", 11, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(0, 6, 0, 0)));
            foreach (var d in bt)
            {
                var row = new Border
                {
                    Margin = new Thickness(0, 6, 0, 0), Cursor = Cursors.Hand, Background = Brushes.Transparent, Opacity = d.Connected ? 1 : 0.65,
                    ToolTip = d.Connected ? $"{d.Name} is connected. Click for Bluetooth settings" : $"Click to connect {d.Name} in Bluetooth settings",
                    Child = Ui.Row(Ui.H(10,
                        new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(13), Background = d.Connected ? Look.Cpu : Look.Faint, Child = Ui.Icon(d.Symbol, 11, d.Connected ? Brushes.White : Look.Secondary) },
                        Ui.V(1, Ui.T(d.Name, 12, FontWeights.SemiBold).Also(t => t.MaxWidth = 220), Ui.T(d.Connected ? "Connected" : "Not connected · click to connect", 10, color: Look.Secondary))),
                        d.Connected && d.Battery is int b ? Ui.T($"{b}%", 11, color: b < 25 ? Look.Warn : Look.Secondary, mono: true) : null),
                };
                row.MouseLeftButtonUp += (_, _) => { Hide(); Platform.Open("ms-settings:bluetooth"); };
                v.Children.Add(row);
            }
        }
        return v;
    }

    static UIElement Tool(string t, string sub, Action run)
    {
        var b = new Border
        {
            CornerRadius = new CornerRadius(9), MinHeight = 36, Margin = new Thickness(0, 0, 6, 0), Background = Look.Faint, Cursor = Cursors.Hand, Padding = new Thickness(4),
            Child = Ui.V(1, Ui.T(t, 11, FontWeights.SemiBold).Also(x => x.HorizontalAlignment = HorizontalAlignment.Center), Ui.T(sub, 9, color: Look.Secondary).Also(x => x.HorizontalAlignment = HorizontalAlignment.Center)).Also(x => x.VerticalAlignment = VerticalAlignment.Center),
        };
        b.MouseLeftButtonUp += (_, _) => run();
        return b;
    }

    /// 25 MB from Cloudflare's speed test server, timed.
    async Task SpeedTest()
    {
        speed = "Testing…"; Draw();
        try
        {
            using var h = new HttpClient { Timeout = TimeSpan.FromSeconds(40) };
            var sw = Stopwatch.StartNew();
            var bytes = await h.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=25000000");
            speed = $"{bytes.Length * 8 / sw.Elapsed.TotalSeconds / 1_000_000:0} Mbps ↓";
        }
        catch { speed = "couldn't test"; }
        Draw();
    }

    // MARK: Sound

    UIElement Sound()
    {
        var m = Mixer.Shared;
        m.Refresh();
        var v = new StackPanel();
        var master = new Slider { Minimum = 0, Maximum = 1, Value = m.Master, Margin = new Thickness(0, 6, 0, 0) };
        master.ValueChanged += (_, e) => m.SetMaster((float)e.NewValue);
        v.Children.Add(Ui.Row(Ui.H(8, Ui.Icon(m.Muted ? "speaker.slash" : "speaker.wave.2", 14, Look.Accent), Ui.T(m.Devices.ElementAtOrDefault(m.OutputIndex)?.Name ?? "Sound", 12, FontWeights.SemiBold).Also(t => t.MaxWidth = 240)),
            Ui.Toggle("Mute", m.Muted, x => { m.SetMute(x); Draw(); })));
        v.Children.Add(master);
        if (m.Devices.Count > 1)
        {
            var outs = new ComboBox { ItemsSource = m.Devices.Select(d => d.Name).ToList(), SelectedIndex = m.OutputIndex, Margin = new Thickness(0, 6, 0, 0) };
            outs.SelectionChanged += (_, _) => { if (outs.SelectedIndex >= 0 && outs.SelectedIndex != m.OutputIndex) { m.SetOutput(outs.SelectedIndex); Draw(); } };
            v.Children.Add(outs);
        }
        if (m.Apps.Count > 0) v.Children.Add(Ui.T("APPS", 10, FontWeights.SemiBold, Look.Secondary).Also(t => t.Margin = new Thickness(0, 10, 0, 2)));
        foreach (var a in m.Apps.Take(6))
        {
            var app = a;
            var s = new Slider { Minimum = 0, Maximum = 1, Value = a.Level, Width = 150 };
            s.ValueChanged += (_, e) => m.SetLevel(app.Id, (float)e.NewValue);
            v.Children.Add(Ui.Row(Ui.H(8, new Image { Source = Thumbs.Icon(App.Vitals.Apps.FirstOrDefault(x => x.Name == a.Name)?.ExePath, 32), Width = 16, Height = 16 }, Ui.T(a.Name, 12).Also(t => t.MaxWidth = 140)), s).Also(r => r.Margin = new Thickness(0, 3, 0, 3)));
        }
        var micMuted = m.MicMuted;
        var mic = new Border
        {
            Margin = new Thickness(0, 12, 0, 0), Padding = new Thickness(8), CornerRadius = new CornerRadius(10), Background = Look.Faint, Cursor = Cursors.Hand,
            ToolTip = micMuted ? "Unmute the microphone" : "Mute the microphone for every app",
            Child = Ui.H(10,
                new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(7), Background = micMuted ? Look.Warn : Look.Accent, Child = Ui.Icon(micMuted ? "mic.slash" : "mic", 12, Brushes.White) },
                Ui.V(1, Ui.T(m.MicName ?? "Microphone", 12, FontWeights.SemiBold).Also(t => t.MaxWidth = 260), Ui.T(micMuted ? "Muted for every app" : "On · click to mute it everywhere", 10, color: Look.Secondary))),
        };
        mic.MouseLeftButtonUp += (_, _) => { try { m.SetMicMute(!micMuted); } catch { } Draw(); };
        v.Children.Add(mic);
        return v;
    }
}

/// Equal-width cells in one row (stats, quick fixes).
public sealed class UniformGrid4 : System.Windows.Controls.Primitives.UniformGrid { public UniformGrid4(params UIElement[] kids) { Rows = 1; Columns = kids.Length; foreach (var k in kids) Children.Add(k); } }
public sealed class UniformGrid3 : System.Windows.Controls.Primitives.UniformGrid { public UniformGrid3(params UIElement[] kids) { Rows = 1; Columns = kids.Length; foreach (var k in kids) Children.Add(k); } }
