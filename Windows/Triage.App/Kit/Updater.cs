using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Reflection;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;

namespace Triage.App;

/// Keeps Triage current from GitHub Releases: reads version.json from the newest tagged release ("v1.2.0"),
/// downloads its installer, and runs it only after checking its SHA-256 against version.json, its Authenticode
/// signature, and that the signer is Triage's publisher (UpdateCheck). Windows asks once per update, because
/// Triage lives in Program Files.
public sealed class Updater
{
    public static readonly Updater Shared = new();

    public enum State { Idle, Checking, UpToDate, Available, Installing, Failed }
    public State Now { get; private set; } = State.Idle;
    public string Message { get; private set; } = "";
    public string? LatestSha, LatestNote, Download;
    public DateTime? LatestDate;
    public UpdateInfo? Latest;
    public DateTime? LastCheck = Store.Dbl("update.lastCheck", 0) is var t && t > 0 ? DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime : null;
    public event Action? Changed;
    DispatcherTimer? timer;

    public bool Automatic { get => Store.Bool("update.auto", true); set => Store.Set("update.auto", value); }

    /// The commit this copy was built from (CI stamps it into the version as "1.2.0+sha"); "local" when built by hand.
    public static string Installed
    {
        get
        {
            var v = Assembly.GetEntryAssembly()?.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "";
            var i = v.IndexOf('+');
            return i >= 0 && v.Length > i + 7 ? v[(i + 1)..] : "local";
        }
    }

    static Version Mine => Assembly.GetEntryAssembly()?.GetName().Version ?? new Version(0, 0, 0);

    public void Start()
    {
        _ = Check(auto: true);
        timer = new DispatcherTimer { Interval = TimeSpan.FromMinutes(30) };
        timer.Tick += (_, _) => _ = Check(auto: true);
        timer.Start();
    }

    void Set(State s, string msg = "") { Now = s; Message = msg; Changed?.Invoke(); }

    static HttpClient Http()
    {
        var h = new HttpClient { Timeout = TimeSpan.FromSeconds(60) };
        h.DefaultRequestHeaders.UserAgent.ParseAdd("Triage-Windows");
        return h;
    }

    public async Task Check(bool auto = false)
    {
        if (Now == State.Installing) return;
        Set(State.Checking);
        try
        {
            using var h = Http();
            var info = UpdateCheck.Parse(await h.GetStringAsync($"{UpdateCheck.Feed}?t={DateTime.UtcNow.Ticks}"));
            LastCheck = DateTime.Now; Store.Set("update.lastCheck", (double)DateTimeOffset.Now.ToUnixTimeSeconds());
            if (info == null) { Set(State.Failed, "The newest release on GitHub doesn't describe its installer properly."); return; }
            Latest = info;
            LatestSha = info.Sha;
            LatestDate = info.Date;
            LatestNote = $"Triage {info.Version.ToString(3)}" + (string.IsNullOrWhiteSpace(info.Note) ? "" : $" · {info.Note}");
            Download = info.Url;
            // a hand-built copy never updates itself
            var newer = Installed != "local" && UpdateCheck.IsNewer(info, Mine);
            Set(newer ? State.Available : State.UpToDate);
            // a license's 12 months of updates over: Triage keeps working, it just stops installing newer builds on its own
            if (Now == State.Available && auto && Automatic && info.Signed && (info.Date is not { } rel || License.Shared.CoversUpdate(rel))) await Install();
        }
        catch (System.Net.Http.HttpRequestException e) when (e.StatusCode == System.Net.HttpStatusCode.NotFound)
        { Latest = null; LatestSha = null; Set(State.UpToDate); }      // nothing released yet (or one is being published right now)
        catch (Exception e) { Set(State.Failed, "GitHub didn't answer: " + e.Message); }
    }

    /// Download the installer, check it, then run it silently (it closes Triage, installs, and reopens it).
    /// 0…1 while the installer downloads (Settings draws a bar); null otherwise.
    public double? Progress { get; private set; }

    public async Task Install()
    {
        if (Latest is not UpdateInfo info) return;
        // not signed yet: the updater won't run it as administrator, so it goes to your browser and you run it yourself
        Progress = 0;
        Set(State.Installing, "Downloading the update…");
        try
        {
            // the download goes to Temp and installs quietly behind Windows' one Yes/No prompt (no setup wizard)
            var file = Path.Combine(Path.GetTempPath(), $"TriageSetup-{info.Version.ToString(3)}.exe");
            using (var h = Http())
            using (var r = await h.GetAsync(info.Url, System.Net.Http.HttpCompletionOption.ResponseHeadersRead))
            {
                r.EnsureSuccessStatusCode();
                var total = r.Content.Headers.ContentLength;
                using var s = await r.Content.ReadAsStreamAsync();
                using var f = File.Create(file);
                var buf = new byte[81920];
                long done = 0; var shown = -1;
                int n;
                while ((n = await s.ReadAsync(buf)) > 0)
                {
                    await f.WriteAsync(buf.AsMemory(0, n));
                    done += n;
                    // the bar in Settings: whole percents (and MB), so it moves without redrawing on every chunk
                    var pct = total is > 0 ? (int)(done * 100 / total.Value) : -1;
                    if (pct != shown)
                    {
                        shown = pct;
                        Progress = pct >= 0 ? pct / 100.0 : null;
                        Set(State.Installing, total is > 0 ? $"Downloading the update… {pct}% of {total.Value / 1048576.0:0} MB" : $"Downloading the update… {done / 1048576.0:0} MB");
                    }
                }
            }
            Progress = null;
            // keep it open read-only (others may read, nobody may write) from the checks until Windows has started it
            using (var held = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                Set(State.Installing, "Checking the download…");
                // signed releases: the hash and Triage's signature. Not signed yet: the hash published with the release
                // (the same file you'd get from the website), then the same quiet install.
                // The file decides, never the feed: only an installer that carries Triage's own signature is run as
                // administrator. An unsigned one (the hash checked) goes to your browser for you to open yourself.
                var hashWhy = await Task.Run(() => UpdateCheck.RefuseHash(held, info));
                if (hashWhy != null) { held.Dispose(); try { File.Delete(file); } catch { } Set(State.Failed, hashWhy); return; }
                var why = await Task.Run(() => UpdateCheck.Refuse(file, held, info));
                if (why != null)
                {
                    held.Dispose(); try { File.Delete(file); } catch { }
                    try { Process.Start(new ProcessStartInfo(info.Url) { UseShellExecute = true }); } catch { }
                    Progress = null;
                    Set(State.Available, "This update isn't signed yet, so Triage won't install it as administrator itself. Your browser is downloading it: open TriageSetup.exe to install.");
                    return;
                }
                Set(State.Installing, "Installing… Triage reopens by itself.");
                // the same choices as the first install (shortcuts, start with Windows, the prompt helper) carry over
                Process.Start(new ProcessStartInfo(file, "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS") { UseShellExecute = true, Verb = "runas" });
            }
            await Task.Delay(1500);
            TriageApplication.Current.Quit();
        }
        catch (System.ComponentModel.Win32Exception) { Progress = null; Set(State.Available, "Windows asked for permission and didn't get it. Click Update now to try again."); }
        catch (Exception e) { Progress = null; Set(State.Failed, e.Message); }
    }
}
