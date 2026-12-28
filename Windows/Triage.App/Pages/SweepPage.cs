using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using Triage.Sweep;

namespace Triage.App;

/// Secrets Sweep: passwords and keys left lying around, the ones that got furthest first.
public sealed class SweepPage : PageBase
{
    readonly SweepStore store = Demo.On ? SweepDemo.Store : SweepStore.Shared; readonly HashSet<string> open = new(); bool left; List<string>? folders;
    public SweepPage(Shell s) : base(s)
    {
        void Again() => Dispatcher.BeginInvoke(() => { if (IsLoaded) RenderKeepingScroll(); });
        Loaded += (_, _) => { store.Changed += Again; if (!Demo.On) Task.Run(store.Folders).ContinueWith(t => { folders = t.IsCompletedSuccessfully ? t.Result : new(); Again(); }); else folders = SweepDemo.Folders; }; Unloaded += (_, _) => store.Changed -= Again;
    }

    protected override UIElement Build()
    {
        var last = store.Last; var all = store.Shown; var high = all.Count(f => f.Level == "high");
        var say = store.Busy ? "Looking for passwords and keys." : last.At == 0 ? "See what's been left lying around." : all.Count == 0 ? "No passwords or keys lying around." : high > 0 ? $"{high:N0} {(high == 1 ? "has" : "have")} got out, or could." : $"{all.Count:N0} found. None in Git or online.";
        var go = store.Busy ? Ui.Btn("Stop", store.Stop) : Ui.Btn(last.At == 0 ? "Look Now" : "Look Again", () => _ = store.Look(), primary: last.At == 0);
        return ToolPages.Page("sweep", say, null, go, Body(last, all));
    }

    IEnumerable<UIElement?> Body(SweepStore.Kept last, List<SecretFind> all)
    {
        if (store.Busy) { yield return Ui.Waiting(store.Where.Length > 0 ? "Looking in " + Platform.Tilde(store.Where) : "Starting"); yield break; }
        if (last.At > 0)
        {
            foreach (var (level, title, note) in new[] { ("high", "These got out, or could", "In Git, in a web address, or in a folder that's copied online."), ("mid", "Somewhere they shouldn't be", "In a command history, in Downloads, or in what an AI agent wrote down."), ("low", "Where you'd expect them", "Settings files, only on this PC.") })
            {
                var l = all.Where(f => f.Level == level).ToList(); if (l.Count == 0) continue;
                yield return Ui.Section(title, note, Ui.Rows(l.Take(100).SelectMany(Find)));
            }
            yield return Ui.Note($"{last.Files:N0} files, {When(last.At)}{(last.Stopped ? ", stopped before the end" : "")}. A sweep can miss one, and what it isn't sure of is marked.");
        }
        yield return Ui.Section("Where it looks", null, Ui.Rows(Places()));
        var hid = last.Finds.Where(f => last.Left.Contains(f.Print)).ToList();
        if (hid.Count > 0) yield return Ui.Section("Ones you left", null, left ? Ui.Rows(hid.Select(f => (UIElement?)Ui.Setting($"{f.What} {f.Shown}", SweepStore.Say(f.Places[0]), Ui.Btn("Show Again", () => store.Leave(f.Print, false))))) : Ui.Btn($"Show {hid.Count:N0}", () => { left = true; RenderKeepingScroll(); }));
    }

    IEnumerable<UIElement?> Find(SecretFind f)
    {
        var on = open.Contains(f.Print); void Flip() { if (!open.Remove(f.Print)) open.Add(f.Print); RenderKeepingScroll(); }
        var right = Ui.H(8); if (!f.Sure) right.Children.Add(Ui.Tag("Not sure")); if (f.Places.Count > 1) right.Children.Add(Ui.Tag($"{f.Places.Count} places")); right.Children.Add(Ui.Icon(on ? "down" : "forward", 12, Look.Secondary));
        var worst = f.Places.OrderBy(p => Array.IndexOf(new[] { "git", "remote", "synced", "agent", "history", "download", "disk" }, p.Where)).ToList();
        yield return Ui.Item(Ui.Icon("lock", 16, f.Level == "high" ? Look.Warn : Look.Secondary), $"{f.What} {f.Shown}", SweepStore.Say(worst[0]), right, Flip, f.Level == "high" ? "warm" : "plain");
        if (!on) yield break;
        foreach (var p in worst.Take(12))
        {
            var buttons = Ui.H(8); if (p.Where == "history") buttons.Children.Add(Ui.Btn("Clear It", () => Clear(p.Path, f))); buttons.Children.Add(Ui.Btn("Show File", () => { if (!Demo.On) Platform.Reveal(p.Path); }));
            yield return new Border { Padding = new Thickness(26, 0, 0, 0), Child = Ui.Setting(SweepStore.Say(p), Platform.Tilde(p.Path) + (p.Line > 0 ? $", line {p.Line:N0}" : ""), buttons) };
        }
        if (worst.Count > 12) yield return new Border { Padding = new Thickness(26, 0, 0, 0), Child = Ui.Setting($"And {worst.Count - 12:N0} more", null, null) };
        yield return new Border { Padding = new Thickness(26, 0, 0, 0), Child = Ui.Setting("What to do", SweepStore.Do(f), Ui.H(8, new UIElement?[] { Ui.Btn("Leave It", () => store.Leave(f.Print)), f.Fix.Length > 0 && f.Level != "low" ? Ui.Btn("Turn It Off…", () => { if (!Demo.On) Platform.Open(f.Fix); }, primary: true) : null }.Where(x => x != null).Select(x => x!).ToArray())) };
    }
    void Clear(string path, SecretFind f)
    {
        if (Demo.On || !Ui.Confirm("Take it out of your command history?", $"The lines with {f.Shown} in them go. The rest stays. You can't undo this.", "Clear It", "Secrets Sweep")) return;
        Task.Run(() => store.Clear(path, f.Print)).ContinueWith(t => Shell.Toast(t.Result is int n ? $"Cleared {ToolPages.Plural(n, "line")}. An open window can still have it until it's closed." : "Triage couldn't change that history."), TaskScheduler.FromCurrentSynchronizationContext());
    }

    IEnumerable<UIElement?> Places()
    {
        var yours = store.Last.Folders;
        foreach (var d in (folders ?? new()).Take(30)) yield return Ui.Setting(Platform.Tilde(d), yours.Contains(d) ? "You added it." : "An agent worked here.", yours.Contains(d) ? Ui.Btn("Remove", () => { store.Folder(d, false); folders!.Remove(d); }) : null);
        yield return Ui.Setting("Your command history, Downloads, and shell settings", null, null);
        yield return Ui.Setting("What Claude Code and Codex wrote down", "For the last 90 days.", null);
        yield return Ui.Setting("Another folder", "Nothing it finds leaves this PC, and it never tries one to see if it works.", Ui.Btn("Add Folder…", () =>
        {
            var d = new Microsoft.Win32.OpenFolderDialog { Title = "Look for passwords and keys in this folder too", Multiselect = true };
            if (d.ShowDialog() == true) foreach (var f in d.FolderNames) { store.Folder(f, true); if (folders?.Contains(f) == false) folders.Add(f); }
        }));
    }
    static string When(double t) { var d = DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime; return d.Date == DateTime.Today ? "today at " + d.ToString("t") : d.Date == DateTime.Today.AddDays(-1) ? "yesterday at " + d.ToString("t") : d.ToString("MMMM d"); }
    /// For the pictures: the first one opened.
    public void ShowFirst() { if (store.Shown.FirstOrDefault() is { } f) { open.Add(f.Print); Render(); } }
}

/// The made-up story in the pictures.
static class SweepDemo
{
    const string P = @"C:\Projects\website"; public static readonly List<string> Folders = new() { P, @"C:\Projects\recipes" };
    static SecretPlace At(string path, int line, string where, string project = "website") => new(path, line, where, project);
    public static readonly SweepStore Store = Make();
    static SweepStore Make()
    {
        var s = new SweepStore(Path.Combine(Path.GetTempPath(), "none", "none.json"), @"C:\Users\Alex", new byte[32]);
        s.Last.At = Time.Now - 300; s.Last.Files = 4812; s.Last.Finds = new()
        {
            new("a", "Stripe key", "sk_live_••••9fQ2", true, new() { At(P + @"\src\pay.ts", 14, "git"), At(@"C:\Users\Alex\.claude\projects\website\1.jsonl", 0, "agent", "Claude Code in website") }),
            new("b", "GitHub token", "ghp_••••4f2a", true, new() { At(P + @"\.git\config", 9, "remote") }), new("c", "OpenAI key", "sk-proj-••••Zk81", true, new() { At(@"C:\Users\Alex\AppData\Roaming\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt", 231, "history", ""), At(P + @"\.env", 3, "disk") }),
            new("d", "Key or token", "••••c07e", false, new() { At(@"C:\Users\Alex\Downloads\config.json", 6, "download", "") }), new("e", "Password in a web address", "••••••••", true, new() { At(P + @"\.env", 1, "disk") }),
        }; return s;
    }
}
