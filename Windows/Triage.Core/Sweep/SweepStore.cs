using System.Security.Cryptography;
using System.Text.Json;
using Triage.Guard;
using Triage.Remote;

namespace Triage.Sweep;

/// The last sweep, the folders you added, and the finds you said to leave. Prints, places, and "ghp_••••4f2a": never a secret.
public sealed class SweepStore
{
    public sealed class Kept { public double At { get; set; } public int Files { get; set; } public bool Stopped { get; set; } public List<SecretFind> Finds { get; set; } = new(); public List<string> Folders { get; set; } = new(); public List<string> Left { get; set; } = new(); }
    static readonly Lazy<SweepStore> shared = new(() => new(Store.PathOf("secrets-sweep.json"), AiConnect.UserHome, Key()));
    public static SweepStore Shared => shared.Value;
    readonly string file, home; readonly byte[] key; readonly object gate = new(); CancellationTokenSource? stop; double told;
    public Kept Last { get; private set; } = new();
    public bool Busy => stop != null; public string Where { get; private set; } = "";
    public event Action? Changed;

    public SweepStore(string file, string home, byte[] key) { this.file = file; this.home = home; this.key = key; try { if (File.Exists(file)) Last = JsonSerializer.Deserialize<Kept>(File.ReadAllText(file)) ?? new(); } catch { } }
    static byte[] Key() { if (Secrets.Get("sweep-print") is { Length: 32 } k) return k; k = RandomNumberGenerator.GetBytes(32); Secrets.Set("sweep-print", k); return k; }
    void Save() { try { File.WriteAllText(file, JsonSerializer.Serialize(Last)); } catch { } Changed?.Invoke(); }

    public List<SecretFind> Shown => Last.Finds.Where(f => !Last.Left.Contains(f.Print)).ToList();
    /// The folders agents worked in lately, and yours.
    public List<string> Folders() => GuardTrail.Runs(home, Time.Now - 90 * 86400, 400).Select(r => r.Folder).Concat(Last.Folders).Where(f => f.Length > 3 && !f.TrimEnd('/', '\\').Equals(home.TrimEnd('/', '\\'), StringComparison.OrdinalIgnoreCase) && Directory.Exists(f)).Distinct(StringComparer.OrdinalIgnoreCase).ToList()
        is var l ? l.Where(f => !l.Any(o => !o.Equals(f, StringComparison.OrdinalIgnoreCase) && GuardPaths.Within(f, o))).ToList() : new();      // one inside another is looked in once

    /// In the background, start to finish. A second press while it's looking does nothing.
    public Task Look()
    {
        lock (gate) { if (stop != null) return Task.CompletedTask; stop = new(); }
        var t = stop.Token; Changed?.Invoke();
        return Task.Factory.StartNew(() =>
        {
            try { Thread.CurrentThread.Priority = ThreadPriority.BelowNormal; } catch { }
            var s = new SecretSweep(home, key) { Now = w => { Where = w; if (Time.Now - told > 0.3) { told = Time.Now; Changed?.Invoke(); } } };
            try { foreach (var f in Folders()) if (!t.IsCancellationRequested) s.Project(f, t); if (!t.IsCancellationRequested) s.Yours(t); if (!t.IsCancellationRequested) s.Agents(Time.Now - 90 * 86400, t); } catch { }
            lock (gate) { Last = new() { At = Time.Now, Files = s.Files, Stopped = t.IsCancellationRequested, Finds = s.Finds, Folders = Last.Folders, Left = Last.Left }; stop = null; Where = ""; }
            Save();
        }, CancellationToken.None, TaskCreationOptions.LongRunning, TaskScheduler.Default);
    }
    public void Stop() { lock (gate) stop?.Cancel(); }
    public void Leave(string print, bool on = true) { lock (gate) { Last.Left.Remove(print); if (on) Last.Left.Add(print); } Save(); }
    public void Folder(string f, bool on) { lock (gate) { Last.Folders.RemoveAll(x => x.Equals(f, StringComparison.OrdinalIgnoreCase)); if (on) Last.Folders.Add(f); } Save(); }
    /// Takes it out of one command history. null: it couldn't.
    public int? Clear(string history, string print)
    {
        var n = new SecretSweep(home, key).Clear(history, print); if (n == null) return null;
        lock (gate) foreach (var f in Last.Finds.Where(f => f.Print == print).ToList()) { f.Places.RemoveAll(p => p.Path == history); if (f.Places.Count == 0) Last.Finds.Remove(f); }
        Save(); return n;
    }

    // MARK: In words
    public static string Say(SecretPlace p) => p.Where switch
    {
        "git" => $"Saved in Git with {p.Project}, so everyone with the project has it", "remote" => $"In {p.Project}'s own Git address", "synced" => "In a folder that's copied online", "history" => "Typed into a command, and still in its history",
        "agent" => $"In what {p.Project} wrote down, so it was sent to the company that runs it", "download" => "In Downloads", _ => p.Project.Length > 0 ? $"In {p.Project}, only on this PC" : "In your own settings, only on this PC",
    };
    /// What to do about it, the worst place first.
    public static string Do(SecretFind f) => f.Level switch
    {
        "high" => "Make a new one, then turn this one off. Deleting the line isn't enough: older copies keep it.",
        "mid" => f.Places.Any(p => p.Where == "agent") ? "If it matters, make a new one, and turn this one off." : "Take it out of there, or make a new one if someone else uses this PC.",
        _ => "Fine where it is, as long as the file stays out of Git and off shared folders.",
    };
}
