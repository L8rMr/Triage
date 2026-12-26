using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Triage.Remote;
using Asked = Triage.Remote.Ask;

namespace Triage.App;

/// What needs a person right now: an AI agent's question, or a reading past its mark. Home's sentence, the count on the bell, and
/// the tray all say the same.
public static class Needs
{
    public static List<Need> Now { get; private set; } = new();
    public static int Count => Now.Count;
    /// The set changed (not just a number inside it).
    public static event Action? Changed;
    static string key = ""; static DateTime changedAt;
    /// "Not Now", and until when: kept through a restart. A day for what passes by itself, a week for what doesn't (a full drive, a worn battery).
    static Dictionary<string, double>? later;
    static Dictionary<string, double> Put => later ??= Store.Load<Dictionary<string, double>>("not-now.json") ?? new();
    static bool PutOff(string id) => Put.TryGetValue(id, out var until) && until > Time.Now;
    public static void NotNow(string id, Shell shell)
    {
        foreach (var old in Put.Where(p => p.Value <= Time.Now).Select(p => p.Key).ToList()) Put.Remove(old);
        Put[id] = Time.Now + (id is "disk" or "service" ? 7 : 1) * 86_400;
        Store.Save("not-now.json", Put);
        // off the page at once, and nothing takes its place right away: Look waits 30 seconds after a change before the next
        Set(Now.Where(n => n.Id != id).ToList(), shell);
    }

    /// Called with every beat. A reading has to have changed 30 seconds ago before the list changes again, so Home never twitches; an
    /// agent's question shows at once.
    public static void Look(Shell shell)
    {
        var asks = Demo.On ? Demo.Asks : Asks.Shared.Pending;
        var now = asks.Where(a => a.Kind != "reply").Select(a => new Need("ask:" + a.Id, "ai", Title(a), Detail(a), "Review", () => AskDialog.Review(shell, a), Level: 1)).ToList();
        var warn = new List<Need>();
        if (!Demo.On && Vitals.Heart is { } h)
            foreach (var s in Coach.Suggestions(h, Vitals.Snap, Vitals.Apps, shell).Where(s => s.Id is not ("iphone" or "tidy" or "general" or "restart") && !PutOff(s.Id)))
                warn.Add(new Need(s.Id, s.Symbol, s.Title, s.Detail, s.ActionLabel ?? "See Why", s.Action ?? (() => shell.Go("heart")), Later: () => NotNow(s.Id, shell), Level: 2));
        now.AddRange(warn.Take(3));
        var k = string.Join("|", now.Select(n => n.Id));
        if (k == key) return;
        var asked = string.Join("|", now.Where(n => n.Id.StartsWith("ask:")).Select(n => n.Id)) != string.Join("|", Now.Where(n => n.Id.StartsWith("ask:")).Select(n => n.Id));
        if (!asked && (DateTime.Now - changedAt).TotalSeconds < 30) return;
        Set(now, shell);
    }

    static void Set(List<Need> now, Shell shell)
    {
        key = string.Join("|", now.Select(n => n.Id)); changedAt = DateTime.Now; Now = now;
        Skin.Current.Notice("alert", now.Count, shell);
        Changed?.Invoke();
    }

    /// "1 thing needs you."
    public static string Sentence => Count == 0 ? $"{Vitals.Computer} is on and doing well." : Count == 1 ? "1 thing needs you." : $"{Count} things need you.";

    /// The agent's own few words for it when it gave some, else what it wants.
    public static string Title(Asked a) => a.About.Length > 0 ? $"{a.From} wants to {char.ToLowerInvariant(a.About[0])}{a.About[1..].TrimEnd('.')}" : a.Title;
    static string Detail(Asked a)
    {
        var first = a.Kind == "choice" ? "It's waiting for your answer." : AskWords.Notes(a.Title, a.Text)[0];
        return a.Kind == "choice" ? first : first == AskWords.Unknown ? "It's waiting for your answer." : $"{first.TrimEnd('.')}, and it's waiting for your answer.";
    }
}

/// An AI agent's question, on this PC: what Triage can see in it, the exact command, and Deny or Approve. Not Now leaves it in Alerts.
public static class AskDialog
{
    public static Question Build(Asked a, TextBox why)
    {
        var body = new StackPanel();
        if (a.Kind == "choice") foreach (var c in a.Choices) body.Children.Add(Ui.V(2, Ui.T(c.Question, 13, FontWeights.SemiBold, wrap: true), Ui.T(string.Join(", ", c.Options), 12, color: Look.Secondary, wrap: true)).Also(v => v.Margin = new Thickness(0, 0, 0, 10)));
        else
        {
            body.Children.Add(Ui.Caps("What Triage can see in it"));
            foreach (var n in AskWords.Notes(a.Title, a.Text)) body.Children.Add(Ui.H(10, Ui.Icon(n switch { "It sends work online." => "send", "It changes the project's saved history." => "history", "It runs the project's own scripts." => "startup", AskWords.Unknown => "warning", _ => "info" }, 13, Look.Secondary), Ui.T(n, 13, wrap: true)).Also(h => h.Margin = new Thickness(0, 6, 0, 0)));
            body.Children.Add(Ui.Caps(a.Folder.Length > 0 ? $"In {a.Folder}" : "Exactly this").Also(t => t.Margin = new Thickness(0, 16, 0, 6)));
            body.Children.Add(new Box(Part.Code, new ScrollViewer { MaxHeight = 170, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = Ui.T(a.Text, 13, mono: true, wrap: true) }));
            if (a.Cut) body.Children.Add(Ui.Note("It's longer than Triage can show, so it can't be approved here. Answer it where the agent is running."));
            body.Children.Add(Ui.Caps("Why not (if you deny it)").Also(t => t.Margin = new Thickness(0, 16, 0, 6)));
            body.Children.Add(why);
        }
        var q = new Question { Title = Needs.Title(a), From = a.From, Icon = "ai", Body = body, Width = 520 };
        q.Buttons.Add(("later", "Not Now", false));
        if (a.Kind == "permission") { q.Buttons.Add(("deny", "Deny", false)); if (!a.Cut) q.Buttons.Add(("approve", "Approve", true)); }
        return q;
    }

    public static void Review(Shell shell, Asked a)
    {
        var why = Ui.Field("", "Optional");
        var said = shell.Ask(Build(a, why));
        if (said is not ("deny" or "approve")) return;
        try
        {
            // the same door a phone's answer comes through: the first answer counts, and a late one is told so
            Asks.Shared.Answer(a.Id, new JsonObject { ["answer"] = said == "approve" ? "allow" : "deny", ["message"] = said == "deny" ? why.Text.Trim() : "", ["at"] = "pc" });
            RemoteServer.Shared.Record("This PC", $"{(said == "approve" ? "Approved" : "Denied")}: {a.Title}");
            shell.Toast(said == "approve" ? $"Approved. {a.From} is going ahead." : $"Denied. {a.From} knows.");
        }
        catch (Exception e) { shell.Toast(e.Message); }
        Needs.Look(shell);
    }
}

/// What Free Up Space found last time, for the lines and captions elsewhere. Measured in the background, at most every six hours.
public static class Leftovers
{
    sealed class Kept { public double At { get; set; } public double Total { get; set; } public string Name { get; set; } = ""; public double Size { get; set; } }
    static Kept? kept; static bool looking;
    static Kept Last => kept ??= Store.Load<Kept>("space-last.json") ?? new();
    public static event Action? Changed;

    public static double? Total => Demo.On ? 23.5e9 : Last.At > 0 ? Last.Total : null;
    public static (string name, double size)? Biggest => Demo.On ? ("Old iPhone backups", 11.8e9) : Last.Size > 200e6 ? (Last.Name, Last.Size) : null;

    public static void Note(IEnumerable<CleanTarget> measured)
    {
        if (Demo.On) return;
        var l = measured.Where(t => t.Size > 0).ToList(); var top = l.Where(t => t.Id != "trash").MaxBy(t => t.Size);
        kept = new Kept { At = Time.Now, Total = l.Sum(t => (double)t.Size), Name = top?.Title ?? "", Size = top?.Size ?? 0 };
        Store.Save("space-last.json", kept);
        Changed?.Invoke();
    }

    public static void Look()
    {
        if (Demo.On || looking || Time.Now - Last.At < 6 * 3600) return;
        looking = true;
        Task.Run(() =>
        {
            System.Threading.Thread.CurrentThread.Priority = System.Threading.ThreadPriority.Lowest;
            try { var l = Cleaner.Targets(); foreach (var t in l) try { Cleaner.Measure(t); } catch { } Application.Current?.Dispatcher.BeginInvoke(() => Note(l)); }
            finally { System.Threading.Thread.CurrentThread.Priority = System.Threading.ThreadPriority.Normal; looking = false; }
        });
    }
}

public sealed record RecentFile(string Path, string Name, string When);

/// Home's recent files, and the downloads nobody has opened in 90 days. Both read in the background.
public static class Lately
{
    static List<RecentFile> files = new(); static (int count, double bytes)? old; static DateTime at; static bool reading;
    public static event Action? Changed;
    public static List<RecentFile> Files => Demo.On ? Demo.Recent : files;
    public static (int count, double bytes)? OldDownloads => Demo.On ? (31, 6.4e9) : old;

    public static void Look()
    {
        if (Demo.On || reading || (DateTime.Now - at).TotalMinutes < 2) return;
        reading = true; at = DateTime.Now;
        Task.Run(() =>
        {
            try
            {
                var f = SearchEngine.Recents(12).Where(h => !h.Dir).Take(5).Select(h => new RecentFile(h.Path, h.Name, When(DateTimeOffset.FromUnixTimeSeconds((long)(h.Used ?? h.Modified)).LocalDateTime))).ToList();
                (int, double) o = (0, 0);
                try { var cut = DateTime.Now.AddDays(-90); foreach (var x in new DirectoryInfo(Places.Downloads).EnumerateFiles()) if (x.LastAccessTime < cut && x.LastWriteTime < cut) o = (o.Item1 + 1, o.Item2 + x.Length); } catch { }
                Application.Current?.Dispatcher.BeginInvoke(() => { files = f; old = o; Changed?.Invoke(); });
            }
            catch { }
            finally { reading = false; }
        });
    }

    /// "9:12 AM", "Yesterday", "Dec 3".
    public static string When(DateTime d) => d.Date == Vitals.Now.Date ? d.ToString("t") : d.Date == Vitals.Now.Date.AddDays(-1) ? "Yesterday" : d.Year == Vitals.Now.Year ? d.ToString("MMM d") : d.ToString("d");
}
