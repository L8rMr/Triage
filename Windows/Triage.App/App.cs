using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Pipes;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Triage.Remote;

namespace Triage.App;

public static class Program
{
    const string PipeName = "Triage.App.Show";

    [DllImport("kernel32.dll")] static extern bool AttachConsole(int pid);

    /// The installer's step: close the Store copy, bring its data over, and uninstall it if asked. 0 when it all worked.
    static int ImportStore(bool uninstall)
    {
        if (Flavor.IsStore || StoreMove.Folder == null) return 0;          // nothing to move
        if (!StoreMove.QuitStore()) return 2;
        var (_, err) = StoreMove.Copy();
        if (err != null) return 3;
        if (uninstall && StoreMove.Uninstall() != null) return 4;
        return 0;
    }

    /// First launch of this copy on a PC that has the Store copy: offer to move over, once.
    static void OfferStoreMove()
    {
        Store.Set("storemove.asked", true);
        var running = StoreMove.StoreRunning;
        var ask = MessageBox.Show(
            "Triage from the Microsoft Store is on this PC. Bring everything over to this version?\n\n" +
            "Your license key, settings, theme, and paired phones come with it, and your phones see the same computer, so nothing needs pairing again." +
            (running ? " The Store version closes first." : "") +
            "\n\nOnly one Triage can run at a time. You can do this later in Settings › Advanced.",
            "Move from the Microsoft Store version?", MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (ask != MessageBoxResult.Yes) return;
        if (!StoreMove.QuitStore()) { MessageBox.Show("The Microsoft Store version didn't close. Close it from the tray, then try again in Settings › Advanced.", "Triage"); return; }
        var (n, err) = StoreMove.Copy();
        if (err != null) { MessageBox.Show(err, "Triage"); return; }
        var rm = MessageBox.Show($"Moved {n} files. Uninstall the Microsoft Store version now? (Recommended: two copies would take turns opening.)",
            "Triage", MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (rm == MessageBoxResult.Yes && StoreMove.Uninstall() is string why)
            MessageBox.Show("Windows didn't uninstall it: " + why + "\n\nUninstall it in Settings › Apps instead.", "Triage");
    }

    [STAThread]
    public static int Main(string[] args)
    {
        // the optional helper for Windows prompts: the service (installed only when its box is ticked), and the copy of
        // Triage it starts as the system in your session. Neither shows anything but the one-time setup screen.
        if (args.Length > 0 && args[0] == "--service") return Triage.Remote.SecureDesk.RunService();
        if (args.Length > 1 && args[0] == "--desktop-helper" && int.TryParse(args[1], out var svcPid))
        {
            Triage.Remote.SecureDesk.ShowSetup = SetupDesk.Show;
            Hooks.EncodeJpeg = (px, w, h, stride, q) => TriageApplication.Encode(new System.Windows.Media.Imaging.JpegBitmapEncoder { QualityLevel = Math.Clamp(q, 10, 100) }, px, w, h, stride);
            return Triage.Remote.SecureDesk.RunHelper(svcPid);
        }
        // `triage ask`: Claude Code's or Codex's own hook, waiting for a yes or no from the phone (Asks.cs)
        if (args.Length > 0 && args[0] == "ask")
        {
            Asks.Door = AiAlerts.PipeName;      // where the running Triage listens
            return Asks.Cli(args[1..], () => Stdin.Read(),
                new StreamWriter(Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false)) { AutoFlush = true }, Ancestry.Above(), Ancestry.HungUp());
        }
        // `triage notify "…"`: an AI agent asking for you. Runs, hands the message to the running Triage, and exits.
        if (args.Length > 0 && args[0].Equals("notify", StringComparison.OrdinalIgnoreCase))
        {
            AttachConsole(-1);           // print into the terminal it was typed in (a GUI app has none of its own)
            return AiAlerts.Cli(args[1..],
                () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Flavor.Exe, "--background") { UseShellExecute = true }),
                Console.Out, Console.Error, () => Stdin.Read(3));
        }
        // Moving from the Microsoft Store copy. The installer runs `--import-store [--uninstall-store]` as you before it
        // opens Triage; Settings › Advanced restarts with `--wait-pid` so the old process lets go of the one-Triage lock.
        if (args.Length > 0 && args[0] == "--import-store") return ImportStore(args.Contains("--uninstall-store"));
        if (Array.IndexOf(args, "--wait-pid") is int wi && wi >= 0 && wi + 1 < args.Length && int.TryParse(args[wi + 1], out var waitPid))
            try { System.Diagnostics.Process.GetProcessById(waitPid).WaitForExit(15_000); } catch { }
        if (StoreMove.Offer && !Store.Bool("storemove.asked")) OfferStoreMove();
        // triage://license?key=… (the receipt email's Unlock Triage button, by way of the website)
        var link = LicenseLink.KeyFromArgs(args);
        // the Store copy: Windows says whether it was started at sign-in or by a triage: link
        var (atSignIn, activatedLink) = Flavor.IsStore ? StorePackage.Activation() : (false, (string?)null);
        if (link == null && activatedLink != null) link = LicenseLink.KeyFrom(activatedLink);
        // one Triage per user: a second launch just brings the first one forward (and hands it the link, if any)
        using var mutex = new Mutex(true, @"Local\Triage.App.Single", out var first);
        if (!first)
        {
            try
            {
                using var c = new NamedPipeClientStream(".", PipeName, PipeDirection.Out);
                c.Connect(2000);
                if (link == null) c.WriteByte(1);
                else { c.WriteByte(2); var b = System.Text.Encoding.UTF8.GetBytes(link); c.Write(b, 0, b.Length); }
                c.Flush();
            }
            catch { }
            return 0;
        }
        var shots = Array.IndexOf(args, "--shots") is int si && si >= 0 && si + 1 < args.Length ? args[si + 1] : null;
        var app = new TriageApplication((args.Contains("--background") || atSignIn) && link == null) { ShotsDir = shots, PendingLink = link };
        Task.Run(() =>
        {
            while (true)
            {
                try
                {
                    using var s = new NamedPipeServerStream(PipeName, PipeDirection.In);
                    s.WaitForConnection();
                    // 1: come forward · 2 + UTF-8 key: come forward and unlock with it
                    var kind = s.ReadByte();
                    string? key = null;
                    if (kind == 2) { using var r = new StreamReader(s, System.Text.Encoding.UTF8); key = r.ReadToEnd(); }
                    app.Dispatcher.BeginInvoke(() => { if (key != null) app.OpenLink(key); else app.ShowMain(); });
                }
                catch { Thread.Sleep(500); }
            }
        });
        return app.Run();
    }
}

public sealed class TriageApplication : Application
{
    readonly bool background;
    public Shell? Main;
    Tray? tray;
    PairingWindow? pairing;

    public static new TriageApplication Current => (TriageApplication)Application.Current;

    public TriageApplication(bool background)
    {
        this.background = background;
        ShutdownMode = ShutdownMode.OnExplicitShutdown;
        DispatcherUnhandledException += (_, e) =>
        {
            try { File.AppendAllText(Store.PathOf("crash.log"), $"{DateTime.Now:s} {e.Exception}\n\n"); } catch { }
            if (ShotsDir == null) CrashReports.Record(e.Exception, fatal: false);
            e.Handled = true;
        };
        // a crash on a background thread skips the handler above and closes Triage with no trace: write it down first
        AppDomain.CurrentDomain.UnhandledException += (_, e) =>
        {
            try { File.AppendAllText(Store.PathOf("crash.log"), $"{DateTime.Now:s} [background, closing] {e.ExceptionObject}\n\n"); } catch { }
            if (ShotsDir == null) CrashReports.Record(e.ExceptionObject as Exception, fatal: true);
        };
        System.Threading.Tasks.TaskScheduler.UnobservedTaskException += (_, e) =>
        {
            try { File.AppendAllText(Store.PathOf("crash.log"), $"{DateTime.Now:s} [task] {e.Exception}\n\n"); } catch { }
            e.SetObserved();
        };
        Startup += (_, _) => Boot();
    }

    bool crashAsk;

    /// The launch after a problem: one question, once a window is up, and the report goes only on Yes.
    void AskAboutCrash()
    {
        if (!crashAsk || Main == null) return;
        crashAsk = false;
        var r = MessageBox.Show(Main, CrashReports.AskText + "\n\nChange this any time in Settings › Advanced.", CrashReports.AskTitle, MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (r == MessageBoxResult.Yes) _ = CrashReports.Send(); else CrashReports.Drop();
    }

    void Boot()
    {
        if (ShotsDir != null) License.Showcase = true;    // pictures show everything
        InstallHooks();
        Monitor.Shared.Start();
        AppTime.Shared.Start();
        ClipboardStore.Shared.Start();
        RuleStore.Shared.Start();
        RemoteServer.Shared.Start();
        if (ShotsDir == null) LicenseCheckIn.Start();       // tells triage.fyi the key is in use (its hash only), about once a day
        AiAlerts.Shared.Start();      // `triage notify …` from AI agents → the iPhone
        if (ShotsDir == null && !Flavor.IsStore) NetworkRepair.Start();   // (the Store package declares its firewall rules) keeps Windows' firewall from locking the iPhone out, no clicks
        if (ShotsDir == null) RecycleKeeper.Start();   // empties Triage's own clears from the Recycle Bin when they're due
        AutoInstallCommand();
        _ = Task.Run(() => { Triage.Remote.AiConnect.Exe = Flavor.Exe; Triage.Remote.AiConnect.Upgrade(); });
        var ask = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(8) };
        ask.Tick += (_, _) => { ask.Interval = TimeSpan.FromMinutes(2); AskToConnectAi(); };
        ask.Start();
        if (ShotsDir == null && !Flavor.IsStore) Updater.Shared.Start();      // never self-update while CI is taking screenshots; the Store updates its own copy
        Hotkeys.Install();
        GameOverlay.Install();
        RemoteServer.Shared.PairingChanged += p => Dispatcher.BeginInvoke(() => ShowPairing(p));
        Theme.Changed += _ => Dispatcher.BeginInvoke(Look.Reload);
        License.Shared.Changed += () => Dispatcher.BeginInvoke(Look.Reload);   // a key typed here or sent from the phone
        tray = new Tray(this);
        if (ShotsDir == null) { StartRenewReminders(); Watch.Shared.Local = (title, words) => Dispatcher.BeginInvoke(() => Tray.Balloon(title, words)); }
        if (ShotsDir == null && !Flavor.IsStore) LicenseLink.Register(Environment.ProcessPath ?? "");   // triage: links open this copy (the Store package declares them)
        if (!background || !Store.Bool("app.startHidden", true)) ShowMain();
        if (ShotsDir != null) Shots.Run(this, ShotsDir);
        else if (CrashReports.Settle()) crashAsk = true;
        if (crashAsk && Main != null) Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, AskAboutCrash);
        if (PendingLink is { } k) { PendingLink = null; Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, () => OpenLink(k)); }
    }

    /// 30, 7 and 1 days before a key's updates run out: one notification each (RenewReminder), checked hourly.
    void StartRenewReminders()
    {
        void Check()
        {
            try
            {
                if (License.Shared.TakeDueReminder() == null || License.Shared.UpdatesDaysLeft is not int d) return;
                Tray.Balloon(RenewReminder.Title(d), RenewReminder.Detail(Flavor.IsStore));
            }
            catch { }
        }
        var t = new DispatcherTimer { Interval = TimeSpan.FromHours(1) };
        t.Tick += (_, _) => Check();
        t.Start();
        Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, Check);
    }

    /// Launched (or handed) a triage://license link: set when Triage starts with one.
    public string? PendingLink { get; set; }

    /// The receipt email's "Unlock Triage", by way of triage://license?key=…: the same offline check as a pasted key,
    /// then a plain answer either way. Never silent: a bad link says why and offers Settings › License.
    public void OpenLink(string key)
    {
        ShowMain();
        var l = License.Shared;
        var same = l.State == License.Kind.Licensed && l.Info != null && LicenseKey.Decode(key) == l.Info;
        var error = LicenseLink.ShapeProblem(key) ?? (same ? null : l.Enter(key));
        var owner = (Window?)Main ?? MainWindow;
        MessageBoxResult Ask(string text, string title, MessageBoxButton b, MessageBoxImage img) =>
            owner != null ? MessageBox.Show(owner, text, title, b, img) : MessageBox.Show(text, title, b, img);
        if (error != null)
        {
            if (Ask(error + "\n\nOpen Settings › License now?", "The full version didn't unlock", MessageBoxButton.YesNo, MessageBoxImage.Warning) == MessageBoxResult.Yes)
                Go("settings:license");
            return;
        }
        if (l.Info is not { } i) return;
        if (l.State == License.Kind.UpdatesEnded)
        {
            if (Ask(License.EndedLine(i) + (i.Beta ? "\n\nOpen the offer now?" : "\n\nRenew updates now?"), i.Beta ? LicenseInfo.BetaEndedTitle : $"Key saved: {i.PlanName}", MessageBoxButton.YesNo, MessageBoxImage.Warning) == MessageBoxResult.Yes)
                try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(License.EndedUrl(i)) { UseShellExecute = true }); } catch { }
            return;
        }
        var lines = new List<string> { i.PlanName, i.Seats };
        if (i.Founder is int n) lines.Add($"Founder #{n} of 1,000. Thank you for being early.");
        lines.Add(i.UpdatesLine);
        Ask(string.Join("\n", lines), same ? "The full version is already unlocked here" : "Full version unlocked", MessageBoxButton.OK, MessageBoxImage.Information);
    }

    /// The `triage` command is there from the first launch, no button to find. Once only: if the person removes it,
    /// it stays removed. A command left pointing at an old copy of Triage (moved or reinstalled elsewhere) is rewritten.
    static void AutoInstallCommand()
    {
        try
        {
            var cmd = SettingsPage.CmdFile;
            var exe = Flavor.Exe;
            if (File.Exists(cmd)) { if (exe.Length > 0 && !File.ReadAllText(cmd).Contains(exe, StringComparison.OrdinalIgnoreCase)) SettingsPage.InstallCommand(); return; }
            if (Store.Bool("ai.autoInstalled")) return;
            Store.Set("ai.autoInstalled", true);
            SettingsPage.InstallCommand();
        }
        catch { }
    }

    /// Once a phone is paired and there's an AI tool here, ask a single time whether it may reach the iPhone.
    void AskToConnectAi()
    {
        try
        {
            Triage.Remote.AiConnect.Exe = Flavor.Exe;
            if (!Triage.Remote.AiConnect.ShouldAsk()) return;
            Store.Set(Triage.Remote.AiConnect.AskedKey, true);
            var names = Triage.Remote.AiConnect.List(Triage.Remote.AiConnect.Connectable().Select(t => t.Name).ToList());
            var r = MessageBox.Show(
                $"Triage found {names} on this PC. When an agent gets stuck at a sign-in, a payment, or an Allow button, it can buzz your {Phone.Word}, and tapping the alert opens this PC's screen.\n\n" +
                $"Triage adds a short, marked note to each tool's own instructions. You can take it back out any time in Settings › {Phone.Section}.",
                $"Let your AI reach your {Phone.Word}?", MessageBoxButton.YesNo, MessageBoxImage.Question);
            if (r == MessageBoxResult.Yes) Triage.Remote.AiConnect.ConnectAll();
        }
        catch { }
    }

    public string? ShotsDir;

    public void ShowMain()
    {
        if (Main == null || !Main.IsLoaded)
        {
            Main = new Shell();
            Main.Closed += (_, _) => { Main = null; Monitor.Showing = false; };
        }
        Main.Show();
        if (Main.WindowState == WindowState.Minimized) Main.WindowState = WindowState.Normal;
        Main.Activate();
        Main.Topmost = true; Main.Topmost = false;
        Monitor.Showing = true;
        if (crashAsk) Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, AskAboutCrash);   // it started in the tray
    }

    public void Go(string route) { ShowMain(); Main!.Go(route); }

    public void Quit()
    {
        tray?.Dispose();
        Shutdown();
        Environment.Exit(0);
    }

    void ShowPairing(PairingRequest? p)
    {
        if (p == null) { pairing?.Close(); pairing = null; return; }
        pairing?.Close();
        pairing = new PairingWindow(p);
        pairing.Show();
        pairing.Activate();
    }

    // MARK: What the core needs from Windows' imaging and UI

    static void InstallHooks()
    {
        Hooks.EncodeJpeg = (px, w, h, stride, q) => Encode(new JpegBitmapEncoder { QualityLevel = Math.Clamp(q, 10, 100) }, px, w, h, stride);
        Hooks.EncodePng = (px, w, h, stride) => Encode(new PngBitmapEncoder(), px, w, h, stride);
        Hooks.Thumbnail = (path, max) =>
        {
            var src = Thumbs.Get(path, max);
            if (src == null) return null;
            var enc = new JpegBitmapEncoder { QualityLevel = 82 };
            enc.Frames.Add(BitmapFrame.Create(src));
            using var ms = new MemoryStream();
            enc.Save(ms);
            return ms.ToArray();
        };
        Hooks.Toast = (msg, undo) => Current?.Dispatcher.BeginInvoke(() => Current.Main?.Toast(msg, undo));
        Converter.ConvertImage = ConvertImage;
        DocConvert.Install();
    }

    internal static byte[]? Encode(BitmapEncoder enc, byte[] px, int w, int h, int stride)
    {
        try
        {
            var bmp = BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, stride);
            bmp.Freeze();
            enc.Frames.Add(BitmapFrame.Create(bmp));
            using var ms = new MemoryStream();
            enc.Save(ms);
            return ms.ToArray();
        }
        catch { return null; }
    }

    static string ConvertImage(string src, string ext, string destDir, double quality)
    {
        BitmapSource frame;
        using (var fs = File.OpenRead(src))
        {
            var dec = BitmapDecoder.Create(fs, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad);
            frame = dec.Frames[0];
        }
        BitmapEncoder enc = ext switch
        {
            "png" => new PngBitmapEncoder(),
            "bmp" => new BmpBitmapEncoder(),
            "gif" => new GifBitmapEncoder(),
            "tiff" or "tif" => new TiffBitmapEncoder(),
            _ => new JpegBitmapEncoder { QualityLevel = (int)Math.Clamp(quality * 100, 10, 100) },
        };
        if (enc is JpegBitmapEncoder or BmpBitmapEncoder && frame.Format != PixelFormats.Bgr24)
            frame = new FormatConvertedBitmap(frame, PixelFormats.Bgr24, null, 0);
        enc.Frames.Add(BitmapFrame.Create(frame));
        var dest = RemoteApi.UniquePath(Path.Combine(destDir, Path.GetFileNameWithoutExtension(src) + "." + (ext == "tif" ? "tiff" : ext)));
        using (var o = File.Create(dest)) enc.Save(o);
        return dest;
    }
}

/// Shell thumbnails and icons (IShellItemImageFactory: the same pictures Explorer shows).
public static class Thumbs
{
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItemImageFactory { [PreserveSig] int GetImage(SIZE size, int flags, out IntPtr phbm); }

    [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, [MarshalAs(UnmanagedType.LPStruct)] Guid riid, [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory item);

    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);

    const int SIIGBF_RESIZETOFIT = 0, SIIGBF_BIGGERSIZEOK = 1, SIIGBF_ICONONLY = 4, SIIGBF_THUMBNAILONLY = 8;

    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, ImageSource> icons = new();

    /// A thumbnail (or the file's icon when it has none), at most `max` pixels on a side.
    public static BitmapSource? Get(string path, int max, bool iconOnly = false)
    {
        IntPtr hbm = IntPtr.Zero;
        try
        {
            SHCreateItemFromParsingName(path, IntPtr.Zero, typeof(IShellItemImageFactory).GUID, out var f);
            if (f.GetImage(new SIZE { cx = max, cy = max }, iconOnly ? SIIGBF_ICONONLY : SIIGBF_RESIZETOFIT, out hbm) != 0 || hbm == IntPtr.Zero) return null;
            var src = Imaging.CreateBitmapSourceFromHBitmap(hbm, IntPtr.Zero, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            // HBITMAPs from the shell carry alpha but come in as Bgr32; keep the alpha channel
            var px = new byte[src.PixelWidth * src.PixelHeight * 4];
            src.CopyPixels(px, src.PixelWidth * 4, 0);
            var anyAlpha = false;
            for (var i = 3; i < px.Length; i += 4) if (px[i] != 0) { anyAlpha = true; break; }
            var outBmp = BitmapSource.Create(src.PixelWidth, src.PixelHeight, 96, 96, anyAlpha ? PixelFormats.Bgra32 : PixelFormats.Bgr32, null, px, src.PixelWidth * 4);
            outBmp.Freeze();
            Marshal.ReleaseComObject(f);
            return outBmp;
        }
        catch { return null; }
        finally { if (hbm != IntPtr.Zero) DeleteObject(hbm); }
    }

    /// The icon for a file, folder or program, cached by extension (by path for programs and folders).
    public static ImageSource? Icon(string? path, int size = 32)
    {
        if (string.IsNullOrEmpty(path)) return null;
        var ext = Path.GetExtension(path).ToLowerInvariant();
        // per file for things that carry their own icon: a Steam game's .url points at that game's icon, so caching .url
        // by extension gave every game shortcut the first one's picture
        var key = ext is ".exe" or ".lnk" or ".url" or ".ico" or "" ? path.ToLowerInvariant() + size : ext + size;
        if (icons.TryGetValue(key, out var hit)) return hit;
        var img = Get(path, size, iconOnly: true);
        if (img != null) icons[key] = img;
        return img;
    }
}

/// The notification-area icon: open, the pulse in the tooltip, quick actions.
public sealed class Tray : IDisposable
{
    readonly System.Windows.Forms.NotifyIcon icon;
    readonly TriageApplication app;
    readonly DispatcherTimer timer;

    static Tray? shared;
    /// A notification from the tray icon, for when the window isn't open.
    public static void Balloon(string title, string text) => shared?.icon.ShowBalloonTip(4000, title, text, System.Windows.Forms.ToolTipIcon.None);

    public Tray(TriageApplication app)
    {
        shared = this;
        this.app = app;
        icon = new System.Windows.Forms.NotifyIcon
        {
            Icon = LoadIcon(), Text = "Triage", Visible = true,
        };
        // click: the panel (like the Mac's menu bar panel) · double-click: the full window
        icon.MouseClick += (_, e) => { if (e.Button == System.Windows.Forms.MouseButtons.Left) app.Dispatcher.BeginInvoke(TrayPanel.Toggle); };
        icon.MouseDoubleClick += (_, e) => { if (e.Button == System.Windows.Forms.MouseButtons.Left) app.Dispatcher.BeginInvoke(app.ShowMain); };
        var m = new System.Windows.Forms.ContextMenuStrip();
        m.Items.Add("Open Triage", null, (_, _) => app.Dispatcher.BeginInvoke(app.ShowMain));
        m.Items.Add("Free Up Space", null, (_, _) => app.Dispatcher.BeginInvoke(() => app.Go("clean")));
        m.Items.Add("Search  (Alt+Space)", null, (_, _) => app.Dispatcher.BeginInvoke(QuickSearch.Toggle));
        m.Items.Add("Grab text from the screen  (Ctrl+Shift+2)", null, (_, _) => app.Dispatcher.BeginInvoke(TextGrab.Start));
        m.Items.Add("Clipboard history  (Alt+Shift+V)", null, (_, _) => app.Dispatcher.BeginInvoke(ClipPopup.Toggle));
        m.Items.Add($"{Phone.Cap} access", null, (_, _) => app.Dispatcher.BeginInvoke(() => app.Go("settings:iphone")));
        m.Items.Add(new System.Windows.Forms.ToolStripSeparator());
        m.Items.Add("Quit Triage", null, (_, _) => app.Dispatcher.BeginInvoke(app.Quit));
        icon.ContextMenuStrip = m;
        timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        timer.Tick += (_, _) =>
        {
            var h = Monitor.Shared.Heart;
            var t = h == null ? "Triage" : $"Triage · {Math.Round(Monitor.Shared.Bpm)} bpm · {h.Status}";
            icon.Text = t.Length > 63 ? t[..63] : t;
        };
        timer.Start();
    }

    static System.Drawing.Icon LoadIcon()
    {
        try
        {
            var s = Application.GetResourceStream(new Uri("pack://application:,,,/Assets/Triage.ico"))?.Stream;
            if (s != null) return new System.Drawing.Icon(s, 16, 16);
        }
        catch { }
        return System.Drawing.SystemIcons.Application;
    }

    public void Dispose() { timer.Stop(); icon.Visible = false; icon.Dispose(); }
}

/// A phone wants to pair: Allow first, then the QR (and the code, as a fallback) big and readable, on top of everything.
public sealed class PairingWindow : Window
{
    public PairingWindow(PairingRequest p)
    {
        Title = $"Pair {Phone.Word}";
        Width = 380; SizeToContent = SizeToContent.Height;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Topmost = true; ResizeMode = ResizeMode.NoResize;
        Background = Look.Bg;
        var head = Ui.T($"“{p.Device}” wants to connect", 17, FontWeights.Bold).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center);
        UIElement body;
        if (!p.Allowed)
        {
            body = Ui.V(12,
                Ui.Icon("iphone", 34, Look.Accent),
                head,
                Ui.T("Only allow a phone you're holding right now. The code shows after you click Allow.", 13, color: Look.Secondary, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center),
                Ui.H(10,
                    Ui.Btn("Not now", () => { RemoteServer.Shared.CancelPairing(); Close(); }),
                    Ui.Btn("Allow", () => RemoteServer.Shared.AllowPairing(), primary: true)).Also(h => h.HorizontalAlignment = HorizontalAlignment.Center));
        }
        else
        {
            var code = string.Join("  ", p.Code.Chunk(3).Select(c => new string(c)));
            var kids = new System.Collections.Generic.List<UIElement> { head };
            if (Qr(p.Qr) is BitmapSource qr)
            {
                var img = new System.Windows.Controls.Image { Source = qr, Width = 176, Height = 176 };
                RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.NearestNeighbor);
                kids.Add(new System.Windows.Controls.Border
                {
                    Background = Brushes.White, Padding = new Thickness(10), CornerRadius = new CornerRadius(12),
                    HorizontalAlignment = HorizontalAlignment.Center, Child = img,
                });
            }
            kids.Add(Ui.T($"Scan this with Triage on your {Phone.Word}, or type the code:", 13, color: Look.Secondary, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center));
            kids.Add(Ui.T(code, 36, FontWeights.Bold, Look.Accent, mono: true).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center));
            kids.Add(Ui.T($"Only pair phones you own. You can remove it any time in Settings › {Phone.Section}.", 11, color: Look.Tertiary, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center));
            kids.Add(Ui.Btn("Cancel", () => { RemoteServer.Shared.CancelPairing(); Close(); }).Also(b => b.HorizontalAlignment = HorizontalAlignment.Center));
            body = Ui.V(12, kids.ToArray());
        }
        Content = new System.Windows.Controls.Border { Padding = new Thickness(26), Child = body };
    }

    /// Black-on-white QR, one pixel per module (shown without smoothing).
    internal static BitmapSource? Qr(string text)
    {
        try
        {
            using var gen = new QRCoder.QRCodeGenerator();
            using var data = gen.CreateQrCode(text, QRCoder.QRCodeGenerator.ECCLevel.M);
            var png = new QRCoder.PngByteQRCode(data).GetGraphic(8);
            var bmp = new BitmapImage();
            bmp.BeginInit();
            bmp.CacheOption = BitmapCacheOption.OnLoad;
            bmp.StreamSource = new MemoryStream(png);
            bmp.EndInit();
            bmp.Freeze();
            return bmp;
        }
        catch { return null; }
    }
}

/// Pair from anywhere: a one-time code (and QR) a phone without iCloud types or scans away from home. 10 minutes.
public sealed class InviteWindow : Window
{
    public InviteWindow(string code, string qrText)
    {
        Title = "Pair a phone from anywhere";
        Width = 380; SizeToContent = SizeToContent.Height;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Topmost = true; ResizeMode = ResizeMode.NoResize;
        Background = Look.Bg;
        var kids = new System.Collections.Generic.List<UIElement> { Ui.T("Pair a phone from anywhere", 17, FontWeights.Bold).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center) };
        if (PairingWindow.Qr(qrText) is BitmapSource qr)
        {
            var img = new System.Windows.Controls.Image { Source = qr, Width = 176, Height = 176 };
            RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.NearestNeighbor);
            kids.Add(new System.Windows.Controls.Border
            {
                Background = Brushes.White, Padding = new Thickness(10), CornerRadius = new CornerRadius(12),
                HorizontalAlignment = HorizontalAlignment.Center, Child = img,
            });
        }
        kids.Add(Ui.T(code, 24, FontWeights.Bold, Look.Accent, mono: true).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center));
        kids.Add(Ui.T("In Triage on the phone: Away from your computer? Pair with its code. Scan this or type the code. It works once, for the next 10 minutes, and only travels sealed: the relay can't read it.",
            12, color: Look.Secondary, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center));
        kids.Add(Ui.Btn("Done", Close).Also(b => b.HorizontalAlignment = HorizontalAlignment.Center));
        Content = new System.Windows.Controls.Border { Padding = new Thickness(26), Child = Ui.V(12, kids.ToArray()) };
    }
}

/// For CI: open every page (and a few themes), save a picture of each, then quit. `Triage.exe --shots <folder>`
public static class Shots
{
    public static void Run(TriageApplication app, string dir)
    {
        Directory.CreateDirectory(dir);
        Store.Set("tour.seen", true);
        Reports.Sample = ReportPage.Sample;
        try { File.WriteAllText(Path.Combine(dir, "quic.txt"), $"QUIC supported: {System.Net.Quic.QuicListener.IsSupported} · Windows {Environment.OSVersion.Version} · msquic.dll next to exe: {File.Exists(Path.Combine(AppContext.BaseDirectory, "msquic.dll"))}"); } catch (Exception e) { File.WriteAllText(Path.Combine(dir, "quic.txt"), e.ToString()); }
        app.ShowMain();
        var w = app.Main!;
        w.Width = 1360; w.Height = 860;
        var plan = new System.Collections.Generic.List<(string name, Action act)>();
        void Page(string r) => plan.Add((r.Replace(":", "-"), () => w.Go(r)));
        foreach (var r in new[] { "home", "heart", "apps", "files", "clean", "utilities", "search", "settings:appearance", "settings:iphone", "settings:license" }) Page(r);
        plan.Add(("files-columns", () => { Store.Set("files.view", "columns"); w.Go(@"place:C:\Windows\System32\drivers"); }));
        plan.Add(("files-phone", () => { Triage.Remote.PhoneFiles.Sample = PhonePane.Sample(); w.Go("files"); w.Go("phone:A"); }));
        plan.Add(("files-phone-duplicates", () => w.Go("phone:A!dupes")));
        plan.Add(("files-phone-off", () => w.Go("phone:B")));
        foreach (var t in Tools.All.Where(t => t.Id != "clean")) Page("tool:" + t.Id);
        // every theme the app has, Home and Heart (Apple Pro in both its dark and light looks), drawn at 2x for the website
        foreach (var th in AppTheme.All)
        {
            var id = th.Id;
            foreach (var mode in id == "apple" ? new[] { "dark", "light" } : new[] { "" })
            {
                var m = mode;
                var name = "theme-" + id + (m.Length > 0 ? "-" + m : "");
                void Set() { if (m.Length > 0) { Store.Set("theme.mode", m); Look.Reload(); } Theme.ID = id; }
                plan.Add((name + "-home", () => { Set(); w.Go("home"); }));
                plan.Add((name + "-heart", () => { Set(); w.Go("heart"); }));
            }
        }
        plan.Add(("theme-back", () => { Store.Set("theme.mode", "auto"); Theme.ID = "vitalos"; w.Go("heart"); }));
        // the overlay itself, really running: a mistake in it fails the build
        plan.Add(("overlay-live", () => GameOverlay.Toggle()));
        plan.Add(("overlay-stacked", () => { (OverlayLayout.For(null) with { Stacked = true, Stats = OverlayLayout.All.Select(a => a.Id).ToList() }).Save(null); GameOverlay.Refresh(); }));
        plan.Add(("tool-overlay-on", () => w.Go("tool:overlay")));
        plan.Add(("tool-overlay-off", () => GameOverlay.Toggle()));
        foreach (var t in new[] { "vitals", "net", "sound" }) { var tt = t; plan.Add(("panel-" + tt, () => TrayPanel.Make().Show(tt))); }
        var i = 0;
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
        plan[0].act();
        timer.Tick += (_, _) =>
        {
            try
            {
                var el = plan[i].name.StartsWith("panel-") && TrayPanel.Current is { } tp ? (FrameworkElement)tp.Content : plan[i].name.StartsWith("overlay-") ? GameOverlay.Picture ?? throw new("the overlay never opened") : (FrameworkElement)w.Content;
                var k = plan[i].name.StartsWith("theme-") ? 2 : 1;      // theme pictures at 2x
                var rtb = new RenderTargetBitmap((int)el.ActualWidth * k, (int)el.ActualHeight * k, 96 * k, 96 * k, PixelFormats.Pbgra32);
                rtb.Render(el);
                var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
                using (var f = File.Create(Path.Combine(dir, $"{i:00}-{plan[i].name}.png"))) enc.Save(f);
            }
            catch (Exception e) { File.AppendAllText(Path.Combine(dir, "errors.txt"), $"{plan[i].name}: {e}\n"); }
            i++;
            if (i >= plan.Count) { timer.Stop(); app.Quit(); return; }
            try { plan[i].act(); } catch (Exception e) { File.AppendAllText(Path.Combine(dir, "errors.txt"), $"{plan[i].name} (open): {e}\n"); }
        };
        timer.Start();
    }
}
