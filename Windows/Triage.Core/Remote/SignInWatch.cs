using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace Triage.Remote;

// A password box or an admin prompt is waiting and nobody's there: your phone hears, whichever AI (or app) brought it
// up, and without that AI having to say so. Triage sees that a box is there and which app it's in. It never reads what's
// in the box, and the name of the page stays here. The Mac has the same rules (Sources/Triage/SignInWatch.swift).

/// What's waiting. Kind: "admin" (Windows wants an administrator), "password" (a password box), "page" (a browser page
/// whose name says it's a sign-in or a code).
public sealed record SignIn(string Kind, string App);

/// When to say so. Pure: the clock, the keyboard, and what's on screen come in from outside, so every case is tested.
public sealed class SignInRule
{
    string? key; double since, seen; bool before, told, looking;
    /// Nobody's looked for this long: from here on it's worth checking the screen at all.
    public const double Still = 5;
    /// It has to stay: an AI that signs in by itself, or a page passing through, isn't waiting for you.
    public const double Stays = 12;
    /// A box that was already there when you left is probably one you opened yourself, so it gets longer.
    public const double Yours = 120;
    /// Windows' own prompt covers the screen, so anyone there would have touched something by now.
    public const double Prompts = 15;

    /// The one to tell the phone about now, once each.
    public SignIn? Tick(double now, double idle, double away, SignIn? at)
    {
        if (idle < Still) { key = null; looking = false; return null; }
        var first = !looking; looking = true;
        if (at == null) { if (key != null && now - seen > 10) key = null; return null; }
        // a page and then its password box, in the same app, are one sign-in
        var k = at.Kind == "admin" ? "admin" : at.App;
        if (k != key) { key = k; since = now; before = first; told = false; }
        seen = now;
        if (told || now - since < Stays || idle < (at.Kind == "admin" ? Prompts : before ? Math.Max(away, Yours) : Math.Max(away, Still))) return null;
        told = true;
        return at;
    }

    public static (string Title, string Message) Words(SignIn s, string machine) => s.Kind switch
    {
        "admin" => ("An admin prompt is waiting", $"The {machine} is asking for an administrator's OK."),
        "password" => ("A password is needed", $"{s.App} is waiting for a password on the {machine}."),
        _ => ("A sign-in is waiting", $"{s.App} is on what looks like a sign-in page on the {machine}."),
    };

    /// It didn't go out: say it again in a minute if it's still there.
    public void Failed(double now) { told = false; since = now + 60 - Stays; }

    const string Asks = @"(sign[ -]?in|log[ -]?in|log[ -]?on)", Sep = @" ?[-|–—:·•] ";
    static readonly Regex Starts = new($@"^({Asks}( (to|with|or|using) .{{1,40}}?| page)?|verify (it'?s you|your .{{1,30}}|you are human)|(two|2)[ -](factor|step) (authentication|verification)|(enter|check) (your |the )?(code|password|passkey|email|phone)|(email |phone |account )?verification( code)?|authentication required|security (check|code)|just a moment(\.{{3}}|…)?)({Sep}.*)?$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex Ends = new($@"^.{{1,40}}?({Sep}| ){Asks}( or sign up| page)?$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    /// A browser page's name that says somebody has to sign in or enter a code: "Sign in to GitHub", "Amazon Sign-In". An
    /// article about it ("How to log in to…") doesn't count.
    public static bool SignInPage(string page)
    {
        var t = page.Trim();
        return Starts.IsMatch(t) || (Ends.IsMatch(t) && !Regex.IsMatch(t, @"^(how|why|what|can'?t|unable|fix|the|a) ", RegexOptions.IgnoreCase));
    }
}

public sealed class SignInWatch
{
    public static readonly SignInWatch Shared = new();
    /// Settings › AI alerts.
    public static bool On { get => Store.Bool("ai.signinWatch", true); set => Store.Set("ai.signinWatch", value); }

    readonly SignInRule rule = new();
    Timer? timer; int busy; double restUntil;

    public void Start()
    {
        if (timer != null || !OperatingSystem.IsWindows()) return;
        timer = new Timer(async _ => await Look(), null, TimeSpan.FromSeconds(20), TimeSpan.FromSeconds(4));
    }

    /// Somebody was using this PC from a phone; and the alert that's on the phone now, which comes off once there's nothing to answer.
    double remoteAt; string? sent;
    /// Seconds since anybody used this PC, here or from a phone: whoever has its screen on their phone sees the box already.
    double? IdleNow() { if (RemoteServer.Shared.ScreenWatched) remoteAt = Time.Now; return AiAlerts.IdleSeconds() is double i ? Math.Min(i, Time.Now - remoteAt) : null; }

    async Task Look()
    {
        if (!On || !License.IsUnlocked || Interlocked.Exchange(ref busy, 1) == 1) return;
        try
        {
            if (IdleNow() is not double idle || RemoteServer.Shared.DevicesSnapshot().Count == 0) return;
            var slow = Time.Now < restUntil;
            var began = Stopwatch.StartNew();
            var at = idle < SignInRule.Still ? null : Waiting(!slow);
            if (began.Elapsed.TotalSeconds > 1.5) restUntil = Time.Now + 60;      // a huge page: look at it less
            if (at == null && sent is { } gone) { sent = null; RemoteServer.Shared.PushAlertGone(gone); }
            if (rule.Tick(Time.Now, idle, AiPrefs.AwaySeconds, at) is not { } s) return;
            var (title, message) = SignInRule.Words(s, "PC");
            var (ok, id) = await AiAlerts.Shared.Waiting(title, message, () => IdleNow() >= SignInRule.Still && Waiting(!slow) != null);
            if (ok) sent = id; else rule.Failed(Time.Now);
        }
        catch { }
        finally { busy = 0; }
    }

    // MARK: What's on screen

    /// `deep`: also look for a password box in the window in front.
    public static SignIn? Waiting(bool deep = true)
    {
        if (!OperatingSystem.IsWindows()) return null;
        // Windows' own approval screen runs as consent.exe for exactly as long as it's up
        if (Running("consent")) return new("admin", "Windows");
        var fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return null;
        GetWindowThreadProcessId(fg, out var pid);
        if (pid == 0 || pid == Environment.ProcessId) return null;
        string exe, app;
        try
        {
            using var p = Process.GetProcessById((int)pid);
            exe = app = p.ProcessName;
            try { if (p.MainModule?.FileVersionInfo.FileDescription is { Length: > 0 and < 60 } d) app = d; } catch { }
        }
        catch { return null; }
        if (exe.Equals("CredentialUIBroker", StringComparison.OrdinalIgnoreCase)) return new("password", "Windows Security");
        var (name, browser) = ScrollContext.Classify(exe, app);
        if (deep && HasPasswordBox(fg)) return new("password", name);
        if (browser)
        {
            var b = new StringBuilder(400); GetWindowText(fg, b, b.Capacity);
            if (SignInRule.SignInPage(Page(b.ToString()))) return new("page", name);
        }
        return null;
    }

    /// What's in front, for the test with real windows.
    public static string Front()
    {
        var b = new StringBuilder(400); GetWindowText(GetForegroundWindow(), b, b.Capacity); return b.ToString();
    }

    /// The page's own name, without what the browser adds ("Sign in - Google Accounts and 2 more pages - Personal - Microsoft Edge").
    public static string Page(string title)
    {
        var m = Regex.Match(title, @"^(.*?)( and \d+ more pages?)?( [-–—] [^-–—]{1,30})? [-–—] (Google Chrome|Chromium|Mozilla Firefox|Brave|Opera|Vivaldi|LibreWolf|Microsoft\W{0,3}Edge)\b.*$");
        // Edge puts the profile before its own name; anywhere else that part belongs to the page
        return !m.Success ? title : m.Groups[2].Success || title.Contains("Edge") ? m.Groups[1].Value : m.Groups[1].Value + m.Groups[3].Value;
    }

    static bool Running(string name)
    {
        var all = Process.GetProcessesByName(name);
        foreach (var p in all) p.Dispose();
        return all.Length > 0;
    }

    static IUia? uia; static IUiaCondition? box; static bool broken;

    /// Whether a password box is on show in this window. Asks Windows' accessibility service for one box of that kind,
    /// and nothing about what it holds.
    static bool HasPasswordBox(IntPtr window)
    {
        if (broken) return false;
        try
        {
            uia ??= (IUia)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("ff48dba4-60ef-4201-aa87-54103eef594e"), true)!)!;
            box ??= uia.CreateAndCondition(uia.CreatePropertyCondition(30019, true), uia.CreatePropertyCondition(30022, false));      // IsPassword, and not off screen
            return uia.ElementFromHandle(window)?.FindFirst(4, box) != null;      // anywhere inside
        }
        catch (COMException) { return false; }
        catch (InvalidCastException) { broken = true; return false; }
        catch (TypeLoadException) { broken = true; return false; }
    }

    // vtable order as in UIAutomationClient.h
    [ComImport, Guid("30cbe57d-d9d0-452a-ab13-7ac5ac4825ee"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUia
    {
        void _CompareElements(); void _CompareRuntimeIds(); void _GetRootElement();
        IUiaElement? ElementFromHandle(IntPtr hwnd);
        void _ElementFromPoint(); void _GetFocusedElement(); void _GetRootElementBuildCache(); void _ElementFromHandleBuildCache();
        void _ElementFromPointBuildCache(); void _GetFocusedElementBuildCache(); void _CreateTreeWalker();
        void _ControlViewWalker(); void _ContentViewWalker(); void _RawViewWalker(); void _RawViewCondition(); void _ControlViewCondition();
        void _ContentViewCondition(); void _CreateCacheRequest(); void _CreateTrueCondition(); void _CreateFalseCondition();
        IUiaCondition CreatePropertyCondition(int property, [MarshalAs(UnmanagedType.Struct)] object value);
        void _CreatePropertyConditionEx();
        IUiaCondition CreateAndCondition(IUiaCondition a, IUiaCondition b);
    }

    [ComImport, Guid("d22108aa-8ac5-49a5-837b-37bbb3d7591e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUiaElement
    {
        void _SetFocus(); void _GetRuntimeId();
        IUiaElement? FindFirst(int scope, IUiaCondition condition);
    }

    [ComImport, Guid("352ffba8-0973-437c-a61f-f64cafd81df9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IUiaCondition { }

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder text, int max);
}
