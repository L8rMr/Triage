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

/// Keeps Triage current from GitHub: every new build CI publishes ("windows-latest") is downloaded and
/// installed over this one, then Triage reopens. Windows asks once per update, because Triage lives in Program Files.
public sealed class Updater
{
    public static readonly Updater Shared = new();
    const string Repo = "L8rMr/Triage";

    public enum State { Idle, Checking, UpToDate, Available, Installing, Failed }
    public State Now { get; private set; } = State.Idle;
    public string Message { get; private set; } = "";
    public string? LatestSha, LatestNote, Download;
    public DateTime? LatestDate;
    public DateTime? LastCheck = Store.Dbl("update.lastCheck", 0) is var t && t > 0 ? DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime : null;
    public event Action? Changed;
    DispatcherTimer? timer;

    public bool Automatic { get => Store.Bool("update.auto", true); set => Store.Set("update.auto", value); }

    /// The commit this copy was built from (CI stamps it into the version as "1.0.0+sha"); "local" when built by hand.
    public static string Installed
    {
        get
        {
            var v = Assembly.GetEntryAssembly()?.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "";
            var i = v.IndexOf('+');
            return i >= 0 && v.Length > i + 7 ? v[(i + 1)..] : "local";
        }
    }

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
            var rel = JsonNode.Parse(await h.GetStringAsync($"https://api.github.com/repos/{Repo}/releases/tags/windows-latest"))!;
            var sha = (string?)rel["target_commitish"] ?? "";
            if (sha.Length < 40) sha = System.Text.RegularExpressions.Regex.Match((string?)rel["body"] ?? "", "[0-9a-f]{40}").Value;
            LatestSha = sha;
            LatestDate = DateTime.TryParse((string?)rel["published_at"], out var d) ? d.ToLocalTime() : null;
            Download = rel["assets"]?.AsArray().Select(a => (string?)a?["browser_download_url"]).FirstOrDefault(u => u != null && u.EndsWith(".exe"));
            try
            {
                var c = JsonNode.Parse(await h.GetStringAsync($"https://api.github.com/repos/{Repo}/commits/{sha}"))!;
                LatestNote = ((string?)c["commit"]?["message"] ?? "").Split('\n')[0];
            }
            catch { LatestNote = null; }
            LastCheck = DateTime.Now; Store.Set("update.lastCheck", (double)DateTimeOffset.Now.ToUnixTimeSeconds());
            var mine = Installed;
            var built = File.GetLastWriteTime(Environment.ProcessPath ?? "");
            // a different commit AND published after this copy was built (never "update" to an older build)
            var newer = sha.Length > 0 && !sha.StartsWith(mine) && !mine.StartsWith(sha) && LatestDate > built.AddMinutes(-30);
            Set(newer && Download != null ? State.Available : State.UpToDate);
            if (Now == State.Available && auto && Automatic) await Install();
        }
        catch (Exception e) { Set(State.Failed, "GitHub didn't answer: " + e.Message); }
    }

    /// Download the installer, run it silently (it closes Triage, installs, and reopens it).
    public async Task Install()
    {
        if (Download == null) return;
        Set(State.Installing, "Downloading the update…");
        try
        {
            var file = Path.Combine(Path.GetTempPath(), $"TriageSetup-{(LatestSha ?? "new")[..Math.Min(7, (LatestSha ?? "new").Length)]}.exe");
            using (var h = Http())
            using (var s = await h.GetStreamAsync(Download))
            using (var f = File.Create(file)) await s.CopyToAsync(f);
            Set(State.Installing, "Installing… Triage reopens by itself.");
            Process.Start(new ProcessStartInfo(file, "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS") { UseShellExecute = true, Verb = "runas" });
            await Task.Delay(1500);
            TriageApplication.Current.Quit();
        }
        catch (System.ComponentModel.Win32Exception) { Set(State.Available, "Windows asked for permission and didn't get it. Click Update now to try again."); }
        catch (Exception e) { Set(State.Failed, e.Message); }
    }
}
