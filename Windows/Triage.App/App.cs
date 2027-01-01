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
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int which);
    [DllImport("kernel32.dll")] static extern bool SetStdHandle(int which, IntPtr h);
    [DllImport("kernel32.dll")] static extern uint GetFileType(IntPtr h);
    /// Print into the terminal it was typed in (a GUI app has none of its own). Attaching swaps the handles, so what a
    /// script sent to a file or another program goes back the way it was.
    static void UseConsole()
    {
        var kept = new[] { -10, -11, -12 }.Select(n => (n, h: GetStdHandle(n))).Where(x => GetFileType(x.h) is 1 or 3).ToList();      // a file, or a pipe
        AttachConsole(-1);
        foreach (var (n, h) in kept) SetStdHandle(n, h);
    }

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
            "\n\nOnly one Triage can run at a time. You can do this later in Settings, Advanced.",
            "Move from the Microsoft Store version?", MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (ask != MessageBoxResult.Yes) return;
        if (!StoreMove.QuitStore()) { MessageBox.Show("The Microsoft Store version didn't close. Close it from the tray, then try again in Settings, Advanced.", "Triage"); return; }
        var (n, err) = StoreMove.Copy();
        if (err != null) { MessageBox.Show(err, "Triage"); return; }
        var rm = MessageBox.Show($"Moved {n} files. Uninstall the Microsoft Store version now? (Recommended: two copies would take turns opening.)",
            "Triage", MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (rm == MessageBoxResult.Yes && StoreMove.Uninstall() is string why)
            MessageBox.Show("Windows didn't uninstall it: " + why + "\n\nUninstall it in Windows Settings, Apps instead.", "Triage");
    }

    [STAThread]
    public static int Main(string[] args)
    {
        // typed as `triage …`: triage.cmd puts "cli" in front, so something it doesn't know is a mistake, not a way to open the app
        var typed = args.Length > 0 && args[0] == "cli"; if (typed) args = args[1..];
        if (typed && args.Length > 0 && args[0].Any(char.IsWhiteSpace)) args = args.Prepend("notify").ToArray();      // the older command took the message by itself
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
        // `triage guard`: an agent about to do something (Agent Guard)
        if (args.Length > 0 && args[0] == "guard")
            return Triage.Guard.AgentGuard.Cli(args[1..], () => Stdin.Read(), new StreamWriter(Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false)) { AutoFlush = true }, AiAlerts.PipeName,
                () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Flavor.Exe, "--background") { UseShellExecute = true }), Ancestry.Above(), Ancestry.HungUp());
        // `triage mcp`: an AI app that uses Triage as a connector (Settings › AI)
        if (args.Length > 0 && args[0] == "mcp")
            return ConnectorCli.Run(args[1..], Console.OpenStandardInput(), Console.OpenStandardOutput(), AiAlerts.PipeName,
                () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Flavor.Exe, "--background") { UseShellExecute = true }));
        // `triage notify "…"`: an AI agent asking for you. Runs, hands the message to the running Triage, and exits.
        if (args.Length > 0 && args[0].Equals("notify", StringComparison.OrdinalIgnoreCase))
        {
            UseConsole();           // print into the terminal it was typed in (a GUI app has none of its own)
            return AiAlerts.Cli(args[1..],
                () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Flavor.Exe, "--background") { UseShellExecute = true }),
                Console.Out, Console.Error, () => Stdin.Read(3));
        }
        // Triage from a script: `triage overview`, `triage quit-app Chrome` (ScriptCli.cs)
        if (args.Length > 0 && (typed || ScriptCli.Tool(args[0]) != null || args[0] == "tools"))
        {
            UseConsole();
            using var o = new StreamWriter(Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false)) { AutoFlush = true, NewLine = "\n" };
            using var x = new StreamWriter(Console.OpenStandardError(), new System.Text.UTF8Encoding(false)) { AutoFlush = true, NewLine = "\n" };
            if (ScriptCli.Run(args, q => ConnectorCli.Ask(q, AiAlerts.PipeName, () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Flavor.Exe, "--background") { UseShellExecute = true }), new CancellationTokenSource(TimeSpan.FromSeconds(90)).Token), o.WriteLine, x.WriteLine) is int code) return code;
            var help = args[0] is "help" or "--help" or "-h" or "/?"; (help ? o : x).WriteLine((help ? "" : $"triage: there's no “{args[0]}”.\n\n") + AiAlerts.Usage); return help ? 0 : 64;
        }
        if (typed) { UseConsole(); Console.Error.WriteLine(AiAlerts.Usage); return 64; }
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
        // triage://go/rewind (a page to open: Guide.cs)
        var place = Guide.AskedFromArgs(args) ?? Guide.Asked(activatedLink);
        // one Triage per user: a second launch just brings the first one forward (and hands it the link, if any)
        using var mutex = new Mutex(true, @"Local\Triage.App.Single", out var first);
        if (!first)
        {
            try
            {
                using var c = new NamedPipeClientStream(".", PipeName, PipeDirection.Out);
                c.Connect(2000);
                if (link == null && place != null) { c.WriteByte(3); var b = System.Text.Encoding.UTF8.GetBytes(place); c.Write(b, 0, b.Length); }
                else if (link == null) c.WriteByte(1);
                else { c.WriteByte(2); var b = System.Text.Encoding.UTF8.GetBytes(link); c.Write(b, 0, b.Length); }
                c.Flush();
            }
            catch { }
            return 0;
        }
        var shots = Array.IndexOf(args, "--shots") is int si && si >= 0 && si + 1 < args.Length ? args[si + 1] : null;
        var app = new TriageApplication((args.Contains("--background") || atSignIn) && link == null && place == null) { ShotsDir = shots, PendingLink = link, PendingPlace = place };
        Task.Run(() =>
        {
            while (true)
            {
                try
                {
                    using var s = new NamedPipeServerStream(PipeName, PipeDirection.In);
                    s.WaitForConnection();
                    // 1: come forward · 2 + UTF-8 key: come forward and unlock with it · 3 + a guide id: open its page
                    var kind = s.ReadByte();
                    string? key = null;
                    if (kind is 2 or 3) { using var r = new StreamReader(s, System.Text.Encoding.UTF8); key = r.ReadToEnd(); }
                    app.Dispatcher.BeginInvoke(() => { if (kind == 3 && key != null) app.OpenPlace(key); else if (key != null) app.OpenLink(key); else app.ShowMain(); });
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
    Window? pairing;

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
        Startup += (_, _) => { Ground.Watch(); Boot(); };
    }

    bool crashAsk;

    /// The launch after a problem: one question, once a window is up, and the report goes only on Yes.
    void AskAboutCrash()
    {
        if (!crashAsk || Main == null) return;
        crashAsk = false;
        if (Ui.Confirm(CrashReports.AskTitle, CrashReports.AskText + "\n\nYou can change this in Settings, Privacy.", "Send Report")) _ = CrashReports.Send(); else CrashReports.Drop();
    }

    void Boot()
    {
        if (ShotsDir != null) License.Showcase = true;    // pictures show everything
        Shots.Plan(ShotsDir);
        Skin.Renew();                 // the theme, before the first window
        InstallHooks();
        if (ShotsDir == null) Stats.Start();      // before anything that's counted
        Monitor.Shared.Start();
        AppTime.Shared.Start();
        ClipboardStore.Shared.Start();
        RuleStore.Shared.Start();
        RemoteServer.Shared.Start();
        if (ShotsDir == null) LicenseCheckIn.Start();       // tells triage.fyi the key is in use (its hash only), about once a day
        AiAlerts.Shared.Start();      // `triage notify …` from AI agents → the iPhone
        if (ShotsDir == null && !Flavor.IsStore) NetworkRepair.Start();   // (the Store package declares its firewall rules) keeps Windows' firewall from locking the iPhone out, no clicks
        if (ShotsDir == null) ConnectorCard.Start();   // an AI app's request for your yes
        if (ShotsDir == null) RecycleKeeper.Start();   // empties Triage's own clears from the Recycle Bin when they're due
        if (ShotsDir == null)
        {
            var guard = Triage.Guard.AgentGuard.Shared; void Sync() => Task.Run(() => { try { guard.Sync(License.IsUnlocked); } catch { } });
            guard.Tell = (title, words) => { Dispatcher.BeginInvoke(() => Tray.Balloon(title, words)); if (Pro.IsUnlocked) Webhooks.Shared.Tell("agent", title, words, Time.Now); _ = AiAlerts.Shared.Send(title, words); };
            License.Shared.Changed += Sync; Sync();
        }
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
        if (ShotsDir == null) { StartRenewReminders(); Watch.Shared.Local = (title, words) => Dispatcher.BeginInvoke(() => { if (Store.Bool("alerts.sound")) System.Media.SystemSounds.Asterisk.Play(); Tray.Balloon(title, words); }); Watch.Shared.Hook = (kind, title, words, t) => { if (Pro.IsUnlocked) Webhooks.Shared.Tell(kind, title, words, t); }; }
        if (ShotsDir == null) ShellIcon.Refresh();                          // after an update with a new icon
        if (ShotsDir == null && !Flavor.IsStore) LicenseLink.Register(Environment.ProcessPath ?? "");   // triage: links open this copy (the Store package declares them)
        if (!background || !Store.Bool("app.startHidden", true)) ShowMain();
        if (ShotsDir != null) Shots.Run(this, ShotsDir);
        else if (CrashReports.Settle()) crashAsk = true;
        if (crashAsk && Main != null) Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, AskAboutCrash);
        if (PendingPlace is { } at) { PendingPlace = null; Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, () => OpenPlace(at)); }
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
    public string? PendingPlace { get; set; }

    /// triage://go/exposure: that page. One we don't know, or one with no page here: the guide, so you're never nowhere.
    public void OpenPlace(string id)
    {
        ShowMain();
        if (Help.Guide.Named(id) is { Opens: true } e) Main!.Go(e.Place!); else Help.Show(Main!);
    }

    /// The receipt email's "Unlock Triage", by way of triage://license?key=…: the same offline check as a pasted key,
    /// then a plain answer either way. Never silent: a bad link says why and offers Settings, Plan.
    public void OpenLink(string key)
    {
        ShowMain();
        var l = License.Shared;
        var same = l.State == License.Kind.Licensed && l.Info != null && LicenseKey.Decode(key) == l.Info;
        var error = LicenseLink.ShapeProblem(key) ?? (same ? null : l.Enter(key));
        if (error != null) { if (Ui.Confirm("The full version didn't unlock", error, "Open Plan", "Settings")) Go("settings:plan"); return; }
        if (l.Info is not { } i) return;
        if (l.State == License.Kind.UpdatesEnded)
        {
            if (Ui.Confirm(i.Beta ? LicenseInfo.BetaEndedTitle : $"Key saved: {i.PlanName}", License.EndedLine(i), i.Beta ? "See the Offer" : "Renew Updates", "Settings"))
                try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(License.EndedUrl(i)) { UseShellExecute = true }); } catch { }
            return;
        }
        Ui.Answer(new Question
        {
            Title = same ? "The full version is already unlocked here" : "You have the full version", From = "Settings", Icon = "check", Text = i.Founder != null ? "Thank you for being early." : "",
            Rows = new[] { new QRow(i.PlanName, "", i.Seats), new QRow("Updates", "", i.UpdatesLine), i.Founder is int n ? new QRow($"Founder {n} of 1,000") : null }.OfType<QRow>().ToList(), Buttons = { ("ok", "OK", true) },
        });
    }

    /// The `triage` command is there from the first launch, no button to find. Once only: if the person removes it,
    /// it stays removed. A command left pointing at an old copy of Triage (moved or reinstalled elsewhere) is rewritten.
    static void AutoInstallCommand()
    {
        try
        {
            var cmd = SettingsPage.CmdFile;
            var exe = Flavor.Exe;
            if (File.Exists(cmd)) { if (exe.Length > 0 && File.ReadAllText(cmd) != SettingsPage.CmdText) SettingsPage.InstallCommand(); return; }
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
            if (Ui.Confirm($"Let your AI reach your {Phone.Word}?", $"Triage found {names} on this PC. When one gets stuck at a sign-in, a payment, or an Allow button, it can buzz your {Phone.Word}, and tapping the alert opens this PC's screen.\n\nTriage adds a short, marked note to each tool's own instructions. You can take it back out in Settings, AI.", "Let It")) Triage.Remote.AiConnect.ConnectAll();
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
        tray?.Dispose(); Tally.Shared?.Save();
        Shutdown();
        Environment.Exit(0);
    }

    void ShowPairing(PairingRequest? p)
    {
        if (p == null) { pairing?.Close(); pairing = null; return; }
        pairing?.Close();
        pairing = PairingWindow.Make(p);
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
    /// Pictures are kept ready for the colors that are on (Ground.Natural).
    static Thumbs() { var was = Ground.Smart; Look.Changed += () => { if (was != Ground.Smart) { was = Ground.Smart; icons.Clear(); } }; }
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItemImageFactory { [PreserveSig] int GetImage(SIZE size, int flags, out IntPtr phbm); }

    [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, [MarshalAs(UnmanagedType.LPStruct)] Guid riid, [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory item);

    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);

    const int SIIGBF_RESIZETOFIT = 0, SIIGBF_BIGGERSIZEOK = 1, SIIGBF_ICONONLY = 4, SIIGBF_THUMBNAILONLY = 8;

    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, ImageSource> icons = new();
    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, long> none = new();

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
            return Ground.Natural(outBmp);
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
        if (none.TryGetValue(key, out var at) && Environment.TickCount64 - at < 120_000) return null;     // asked a moment ago, and it has none
        var img = Get(path, size, iconOnly: true);
        if (img != null) icons[key] = img; else none[key] = Environment.TickCount64;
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
        m.Items.Add("Search (Alt+Space)", null, (_, _) => app.Dispatcher.BeginInvoke(QuickSearch.Toggle));
        m.Items.Add("Grab Text from the Screen (Ctrl+Shift+2)", null, (_, _) => app.Dispatcher.BeginInvoke(TextGrab.Start));
        m.Items.Add("Things You Copied (Alt+Shift+V)", null, (_, _) => app.Dispatcher.BeginInvoke(ClipPopup.Toggle));
        m.Items.Add("Phone", null, (_, _) => app.Dispatcher.BeginInvoke(() => app.Go("settings:iphone")));
        m.Items.Add(new System.Windows.Forms.ToolStripSeparator());
        m.Items.Add("Quit Triage", null, (_, _) => app.Dispatcher.BeginInvoke(app.Quit));
        icon.ContextMenuStrip = m;
        timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        timer.Tick += (_, _) =>
        {
            var h = Monitor.Shared.Heart;
            var t = h == null ? "Triage" : $"{Needs.Sentence} {Math.Round(Monitor.Shared.Bpm)} bpm, {BpmWord.Of(Monitor.Shared.Bpm)}";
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
public static class PairingWindow
{
    static Window Card(string title, params UIElement?[] kids)
    {
        var v = Ui.V(14, kids.OfType<UIElement>().ToArray()); foreach (FrameworkElement k in v.Children) { k.HorizontalAlignment = HorizontalAlignment.Center; if (k is System.Windows.Controls.TextBlock t) t.TextAlignment = TextAlignment.Center; }
        var w = Win.Make(null, title, 400, double.NaN, new System.Windows.Controls.Border { Padding = new Thickness(26, 6, 26, 26), Child = v });
        w.Topmost = true; w.ShowInTaskbar = true; return w;
    }

    public static Window Make(PairingRequest p)
    {
        Window w = null!; void Cancel() { RemoteServer.Shared.CancelPairing(); w.Close(); }
        var head = Ui.T($"“{p.Device}” wants to connect", 20, FontWeights.SemiBold, wrap: true);
        if (!p.Allowed)
            return w = Card($"Pair {Phone.A}", Ui.Icon("phone", 30, Look.Accent), head, Ui.T("Only allow a phone you're holding right now. The code shows after you press Allow.", 13, color: Look.Secondary, wrap: true),
                Ui.H(10, Ui.Btn("Not Now", Cancel), Ui.Btn("Allow", () => RemoteServer.Shared.AllowPairing(), primary: true)));
        return w = Card($"Pair {Phone.A}", head, Qr(p.Qr) is { } qr ? GetPhone.Code(qr, 184, "QR code for pairing") : null, Ui.T($"Scan this with Triage on your {Phone.Word}, or type the code.", 13, color: Look.Secondary, wrap: true),
            Digits(string.Join("  ", p.Code.Chunk(3).Select(c => new string(c))), 36), Ui.T($"Only pair phones you own. You can remove it in Settings, {Phone.Section}.", 11, color: Look.Secondary, wrap: true), Ui.Btn("Cancel", Cancel));
    }

    /// Pair from anywhere: a one-time code (and QR) a phone without iCloud types or scans away from home. 10 minutes.
    public static void Invite(string code, string qrText)
    {
        Window w = null!;
        w = Card("Pair a phone from anywhere", Ui.T("Pair a phone from anywhere", 20, FontWeights.SemiBold), Qr(qrText) is { } qr ? GetPhone.Code(qr, 184, "QR code for pairing") : null, Digits(code, 24),
            Ui.T("In Triage on the phone, choose “Away from your computer? Pair with its code.” Then scan this or type the code. It works once, for the next 10 minutes, and no one in between can read it.", 13, color: Look.Secondary, wrap: true), Ui.Btn("Done", () => w.Close(), primary: true));
        w.Show();
    }
    static System.Windows.Controls.TextBlock Digits(string s, double size) => new() { Text = s, FontFamily = Look.Mono, FontSize = size * Math.Min(1.2, Look.TextScale), FontWeight = FontWeights.SemiBold, Foreground = Look.Text };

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

/// For CI: open every page (and a few themes), save a picture of each, then quit. `Triage.exe --shots <folder>`
/// With TRIAGE_SHOTS_THEMES ("vitalos win95-light"), instead: the same few pages in each of those themes, with one sample story, so
/// themes can be held side by side. A name can end in -light or -dark; without that, a theme with both gets both. -big after it: text at 130%.
public static class Shots
{
    static List<(string id, string? mode, bool big, string name)>? themes;

    /// Before anything is drawn: which pictures, and whether they're the sample story.
    public static void Plan(string? dir)
    {
        if (dir == null || Environment.GetEnvironmentVariable("TRIAGE_SHOTS_THEMES") is not { } want || want.Trim().Length == 0) return;
        themes = new();
        foreach (var whole in want.Split(new[] { ' ', ',' }, StringSplitOptions.RemoveEmptyEntries))
        {
            var big = whole.EndsWith("-big"); var w = big ? whole[..^4] : whole;
            var mode = w.EndsWith("-light") ? "light" : w.EndsWith("-dark") ? "dark" : null; var id = mode == null ? w : w[..^(mode.Length + 1)];
            if (mode == null && Look.HasModes(id)) { themes.Add((id, "dark", big, id + "-dark" + (big ? "-big" : ""))); themes.Add((id, "light", big, id + "-light" + (big ? "-big" : ""))); } else themes.Add((id, mode, big, whole));
        }
        Demo.On = true; PulseLine.Still = true;
        if (themes.Count > 0) { Store.Set("theme.mode", themes[0].mode ?? "auto"); Triage.Theme.ID = themes[0].id; }
    }

    public static void Run(TriageApplication app, string dir)
    {
        Directory.CreateDirectory(dir);
        Store.Set("tour.seen", true); Store.Set("guide.seen", "99.0.0");
        Reports.Sample = ReportPage.Sample;
        try { File.WriteAllText(Path.Combine(dir, "quic.txt"), $"QUIC supported: {System.Net.Quic.QuicListener.IsSupported}. Windows {Environment.OSVersion.Version}. msquic.dll next to exe: {File.Exists(Path.Combine(AppContext.BaseDirectory, "msquic.dll"))}"); } catch (Exception e) { File.WriteAllText(Path.Combine(dir, "quic.txt"), e.ToString()); }
        app.ShowMain();
        var w = app.Main!;
        var plan = new List<(string name, Action act)>();
        if (themes != null) Story(w, plan); else Everything(w, plan);
        var i = 0; var numbered = themes == null;
        // a page that hangs says so, instead of the whole run ending with nothing to go on
        long moved = Environment.TickCount64;
        new Thread(() =>
        {
            while (Environment.TickCount64 - Interlocked.Read(ref moved) < 60_000) Thread.Sleep(1000);
            try { File.AppendAllText(Path.Combine(dir, "errors.txt"), $"{(i < plan.Count ? plan[i].name : "the end")}: nothing happened for a minute\n"); } catch { }
            Environment.Exit(3);
        }) { IsBackground = true }.Start();
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(themes == null ? 2.8 : 1.1) };
        void Do() { try { plan[i].act(); } catch (Exception e) { File.AppendAllText(Path.Combine(dir, "errors.txt"), $"{plan[i].name} (open): {e}\n"); } }
        if (plan.Count == 0) { app.Quit(); return; }
        Do();
        timer.Tick += (_, _) =>
        {
            Interlocked.Exchange(ref moved, Environment.TickCount64);
            var name = plan[i].name;
            if (name.Length > 0)
                try
                {
                    var el = name.StartsWith("panel-") || themes != null && name.EndsWith("-tray") ? (FrameworkElement)(TrayPanel.Current ?? throw new("the panel never opened")).Content : name.StartsWith("overlay-") ? GameOverlay.Picture ?? throw new("the overlay never opened") : stage!;
                    var k = name.StartsWith("theme-") || themes != null ? 2 : 1;      // theme pictures at 2x
                    double wide = el.ActualWidth + el.Margin.Left + el.Margin.Right, tall = el.ActualHeight + el.Margin.Top + el.Margin.Bottom;      // with the panel's shadow
                    var rtb = new RenderTargetBitmap((int)Math.Ceiling(wide * k), (int)Math.Ceiling(tall * k), 96 * k, 96 * k, PixelFormats.Pbgra32);
                    if (themes != null) { var desk = new DrawingVisual(); using (var dc = desk.RenderOpen()) dc.DrawRectangle(Skin.B(Skin.Current.T.Dark ? Color.FromRgb(0x22, 0x41, 0x3D) : Color.FromRgb(0xB9, 0xC7, 0xC1)), null, new Rect(0, 0, wide, tall)); rtb.Render(desk); }
                    rtb.Render(el);
                    var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
                    using var f = File.Create(Path.Combine(dir, numbered ? $"{i:00}-{name}.png" : name + ".png")); enc.Save(f);
                }
                catch (Exception e) { File.AppendAllText(Path.Combine(dir, "errors.txt"), $"{name}: {e}\n"); }
            i++;
            if (i >= plan.Count) { timer.Stop(); app.Quit(); return; }
            Do();
        };
        timer.Start();
    }

    static FrameworkElement? stage;
    /// The window's insides at an exact size, whatever the build machine's screen is, and with no pointer over them.
    static void Stage(Shell w, double width, double height)
    {
        if (stage == null) { stage = (FrameworkElement)w.Content; w.Content = null; w.Content = new System.Windows.Controls.Canvas { Children = { stage }, IsHitTestVisible = false }; }
        stage.Width = width; stage.Height = height;
    }

    static void Story(Shell w, List<(string name, Action act)> plan)
    {
        var ai = Environment.GetEnvironmentVariable("TRIAGE_SHOTS_AI") != null;      // the AI page and its cards too
        foreach (var (id, mode, big, name) in themes!)
        {
            void Add(string page, Action act) => plan.Add(($"{name}-{page}", act));
            Add("home", () => { TrayPanel.Current?.Hide(); Stage(w, 1200, 736); Store.Set("theme.mode", mode ?? "auto"); Store.Set("theme.textScale", big ? 1.3 : 1.0); if (Triage.Theme.ID == id) Look.Reload(); else Triage.Theme.ID = id; w.Go("home"); });
            Add("heart", () => w.Go("heart"));
            Add("files", () => { w.Go("place:" + Demo.Downloads); if (w.Page is FilesPage f) { var p = f.Active; p.Sort = "size"; p.Asc = false; p.Selection.Clear(); p.Selection.Add(Demo.Downloads + @"\Printer setup.exe"); f.Render(); w.Toast("“Old invoice.zip” is in the Recycle Bin.", () => { }); } });
            Add("space", () => w.Go("clean"));
            Add("apps", () => w.Go("apps"));
            Add("hardware", () => w.Go("hardware"));
            Add("tools", () => w.Go("utilities"));
            Add("settings", () => w.Go("settings:appearance"));
            Add("alerts", () => w.Go("settings:alerts"));
            Add("tool", () => w.Go("tool:history"));
            Add("extra", () => { if (Skin.Current.OwnPage("slow", w) != null) w.Go("slow"); });
            Add("tray", () => TrayPanel.Make().Show("vitals"));
            Add("question", () => { TrayPanel.Current?.Hide(); w.Go("clean"); if (w.Page is CleanPage c) w.ShowQuestion(c.PickedQuestion); });
            if (ai) Add("ai", () => { w.ShowQuestion(null); Stage(w, 1200, 2000); w.Go("settings:ai"); });
            if (ai) foreach (var t in new[] { "now", "rules", "record", "one" }) Add("guard-" + t, () => { Stage(w, 1200, t is "rules" or "now" ? 1300 : 800); w.Go("tool:guard"); (w.Page as GuardPage)?.Show(t); });
            if (ai) Add("sweep", () => { Stage(w, 1200, 1100); w.Go("tool:sweep"); (w.Page as SweepPage)?.ShowFirst(); });
            if (ai) Add("rewind", () => { Stage(w, 1200, 1300); w.Go("tool:rewind"); });
            if (ai) Add("live", () => { Stage(w, 1200, 1500); w.Go("tool:live"); });
            if (ai) Add("exposure", () => { Stage(w, 1200, 1500); w.Go("tool:exposure"); });
            if (ai) Add("xray", () => { Stage(w, 1200, 1700); w.Go("tool:xray"); });
            if (ai) foreach (var t in new[] { "day", "week", "year" }) Add("stats-" + t, () => { Stage(w, 1200, 1500); w.Go("tool:stats"); (w.Page as StatsPage)?.Show(t); });
            if (ai) Add("guard-card", () => { Stage(w, 760, 620); w.Go("home"); w.ShowQuestion(AskDialog.Build(Demo.GuardAsk, Ui.Field("", "Optional"))); });
            if (ai) Add("connector", () => { Stage(w, 760, 620); w.Go("home"); w.ShowQuestion(AskDialog.Build(Demo.ConnectorAsk, Ui.Field("", "Optional"))); });
            if (ai) Add("connector-question", () => w.ShowQuestion(AskDialog.Build(Demo.ConnectorQuestion, Ui.Field("", ""))));
            Add("home-900", () => { w.ShowQuestion(null); Stage(w, 900, 600); w.Go("home"); });
        }
    }

    static void Everything(Shell w, List<(string name, Action act)> plan)
    {
        Stage(w, 1360, 860);
        void Page(string r) => plan.Add((r.Replace(":", "-"), () => w.Go(r)));
        foreach (var r in new[] { "home", "heart", "apps", "files", "clean", "hardware", "utilities", "search" }) Page(r);
        foreach (var s in SettingsPage.Sections) Page(s.Route);
        plan.Add(("files-columns", () => { Store.Set("files.view", "columns"); w.Go(@"place:C:\Windows\System32\drivers"); }));
        plan.Add(("files-phone", () => { Store.Set("files.view", "list"); Triage.Remote.PhoneFiles.Sample = PhonePane.Sample(); w.Go("files"); w.Go("phone:A"); }));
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
    }
}
