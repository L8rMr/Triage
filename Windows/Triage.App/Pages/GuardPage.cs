using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;
using Triage.Guard;
using Triage.Remote;

namespace Triage.App;

/// Agent Guard: what the AI agents on this PC may do, what they did, and what changed in their settings.
public sealed class GuardPage : PageBase
{
    string tab = "now", filter = ""; bool notable = true, looking; int most = Step; const int Step = 200;
    List<GuardRun>? runs; GuardRun? run; List<GuardAct>? acts; string sign = "";
    readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(3) };

    public GuardPage(Shell s) : base(s)
    {
        clock.Tick += (_, _) => { if (tab == "now" && !Demo.On && Sign() is var n && n != sign) RenderKeepingScroll(); };
        Loaded += (_, _) => clock.Start(); Unloaded += (_, _) => clock.Stop();
    }
    /// "tool:guard:rules"
    public override void Reopen(string route) { var t = route.Split(':'); if (t.Length > 2 && t[2] is "now" or "rules" or "record") Show(t[2]); }
    public void Show(string t) { tab = t; run = null; if (Demo.On && t == "one") { tab = "record"; Open(GuardDemo.Runs[0]); } Render(); }
    public override bool CanGoBack => run != null;
    public override void Back() { run = null; acts = null; Render(); }

    static GuardStore Store_ => Demo.On ? GuardDemo.Store : GuardStore.Shared;
    static List<TripChange> Changes => Demo.On ? GuardDemo.Changes : AgentGuard.Shared.Wire?.Open ?? new();
    static List<GuardLog.Entry> Lately(double since) => (Demo.On ? GuardDemo.Log : GuardLog.Shared.Since(since)).Where(e => e.Said.Length > 0).OrderByDescending(e => e.At).ToList();
    static double Today => new DateTimeOffset(DateTime.Today).ToUnixTimeSeconds();
    string Sign() => $"{string.Join("|", Changes.Select(c => c.Path + c.At))}{Lately(Time.Now - 7 * 86400).FirstOrDefault()?.At}{string.Join("", GuardSetup.Trouble.Keys)}";

    void Change(Action<GuardSet> f)
    {
        Store_.Change(f); RenderKeepingScroll(); if (Demo.On) return;
        Task.Run(() => AgentGuard.Shared.Sync(License.IsUnlocked)).ContinueWith(_ => { if (IsLoaded) RenderKeepingScroll(); }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    protected override UIElement Build()
    {
        sign = Sign();
        if (run is { } r) return One(r);
        var set = Store_.Rules; var changed = Changes; var stopped = Lately(Today).Count(e => e.Said is "stopped" or "denied"); var on = Agents().Where(a => set.On && !set.Skip.Contains(a.Id) && !Broken(a.Id)).Select(a => a.Name).ToList();
        var say = !set.On ? "Agent Guard is off." : changed.Count > 0 ? $"{ToolPages.Plural(changed.Count, "settings file")} changed. Have a look." : Agents().Count == 0 ? "No AI agents on this PC yet." : stopped > 0 ? $"Stopped {ToolPages.Plural(stopped, "thing")} today." : on.Count == 0 ? "On, but not for any agent." : $"On for {AiConnect.List(on)}.";
        var pick = Ui.Segments(new List<(string, string)> { ("now", "Now"), ("rules", "Rules"), ("record", "Record") }, tab, Show);
        return ToolPages.Page("guard", say, null, pick, tab switch { "rules" => Rules(set), "record" => Record(), _ => Now(set, changed) });
    }

    static List<(string Id, string Name)> Agents() => Demo.On ? GuardSay.Agents.Take(3).ToList() : GuardSetup.Found();
    static bool Broken(string id) { lock (GuardSetup.Trouble) return !Demo.On && GuardSetup.Trouble.ContainsKey(id); }

    // MARK: Now

    IEnumerable<UIElement?> Now(GuardSet set, List<TripChange> changed)
    {
        foreach (var c in changed) yield return Changed(c);
        var rows = new List<UIElement?> { Ui.Setting("Guard the AI agents on this PC", set.On ? "Checks each thing they do against your rules, and tells you when their settings change." : "Checks each thing they do against your rules before it happens, and tells you when something changes their settings.", Ui.Toggle("", set.On, on => Change(s => s.On = on), "Guard the AI agents on this PC")) };
        if (set.On)
            foreach (var (id, name) in Agents())
            {
                string? why; lock (GuardSetup.Trouble) why = Demo.On ? null : GuardSetup.Trouble.GetValueOrDefault(id); var off = set.Skip.Contains(id);
                rows.Add(Ui.Setting(name, why ?? (off ? "Left alone. It does what its own settings allow." : id == "codex" ? "On. Codex asks you to trust this once: type /hooks in it." : id is "cursor" or "gemini" ? "On. What it does is recorded from here on." : "On, for sessions you start from now."), why != null ? null : Ui.Toggle("", !off, x => Change(s => { s.Skip.Remove(id); if (!x) s.Skip.Add(id); }), name)));
            }
        if (Store_.Tampered) rows.Add(Ui.Setting("Something other than Triage changed your rules", "So every rule asks you, until you look them over.", Ui.Btn("See Rules", () => Show("rules"))));
        yield return Ui.Section("Agents", null, Ui.Rows(rows));
        var late = Lately(Time.Now - 7 * 86400).Take(12).ToList();
        yield return Ui.Section("Stopped, or asked about", null, late.Count == 0 ? Ui.Note(set.On ? "Nothing in the last 7 days." : "Nothing yet.") : Ui.Rows(late.Select(e => (UIElement?)Ui.Item(Ui.Icon(e.Said is "stopped" or "denied" ? "close" : e.Said == "approved" ? "check" : "forgotten", 14, Look.Secondary), Line(e.What), $"{e.From}, {When(e.At)}. {e.Rule}", Ui.Tag(Said(e.Said), e.Said is "stopped" or "denied" ? "warm" : "plain")))),
            Ui.Note("A seat belt, not a wall. It catches an agent that's made a mistake. One that's been turned against you, or a script it runs, could still get around it."));
    }
    static string Said(string s) => s switch { "stopped" => "Stopped", "approved" => "You said yes", "denied" => "You said no", "nobody" => "No answer", _ => "It moved on" };
    static string Line(string s) { s = System.Text.RegularExpressions.Regex.Replace(s.Trim(), @"\s+", " "); return s.Length > 150 ? s[..149] + "…" : s; }
    static string When(double t) { var d = DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime; return d.Date == DateTime.Today ? "today at " + d.ToString("t") : d.Date == DateTime.Today.AddDays(-1) ? "yesterday at " + d.ToString("t") : d.ToString("MMM d") + " at " + d.ToString("t"); }

    UIElement Changed(TripChange c)
    {
        var rows = new List<UIElement?>();
        if (c.Hidden) rows.Add(Ui.Item(Ui.Icon("warning", 14, Look.Warn), "Letters nobody can see", "An agent still reads them. It's a known way to slip one instructions.", tone: "warm"));
        foreach (var a in c.Added.OrderByDescending(a => a.Level == "high").Take(8)) rows.Add(Ui.Item(Ui.Icon("add", 14, a.Level == "high" ? Look.Warn : Look.Secondary), a.Words, a.Level == "high" ? "New. This can act, or see what you do." : "New", tone: a.Level == "high" ? "warm" : "plain"));
        foreach (var g in c.Removed.Take(5)) rows.Add(Ui.Item(Ui.Icon("close", 14, Look.Secondary), g, "Taken out"));
        if (c.Added.Count > 8 || c.Removed.Count > 5) rows.Add(Ui.Item(null, $"And {ToolPages.Plural(Math.Max(0, c.Added.Count - 8) + Math.Max(0, c.Removed.Count - 5), "more change")}"));
        rows.Add(Ui.Setting(c.By.Length > 0 ? $"{c.By} changed it" : "Was it you?", $"{Platform.Tilde(c.Path)}, {When(c.At)}", Ui.H(8, Ui.Btn("Show File", () => { if (!Demo.On) Platform.Reveal(c.Path); }), Ui.Btn("Put It Back", () =>
        {
            if (Demo.On || !Ui.Confirm("Put it back how it was?", $"What's there now is kept beside it, as {Path.GetFileName(c.Path)}.changed.", "Put It Back", "Agent Guard")) return;
            var w = AgentGuard.Shared.Wire; if (w == null) return; var why = w.Back(c.Path); Shell.Toast(why == null ? "It's back how it was." : "Triage couldn't put it back: " + why); RenderKeepingScroll();
        }), Ui.Btn("That's Fine", () => { AgentGuard.Shared.Wire?.Fine(c.Path); RenderKeepingScroll(); }, primary: true))));
        return Ui.Section(AgentGuard.Title(c), null, Ui.Rows(rows));
    }

    // MARK: Rules

    static readonly (string, string)[] Levels = { ("off", "Let it"), ("ask", "Ask me"), ("never", "Never") };
    IEnumerable<UIElement?> Rules(GuardSet set)
    {
        if (!set.On) yield return Ui.Trouble("Agent Guard is off, so these rules aren't used yet.", "", Ui.Btn("Turn On", () => Change(s => s.On = true), primary: true));
        yield return Ui.Section("When an agent wants to", null, Ui.Rows(GuardKind.All.Select(k => (UIElement?)Ui.Setting(k.Title, k.Hint, Ui.Combo(Levels, set.Level(k.Id), l => Change(s => s.Levels[k.Id] = l), 104, k.Title)))),
            Ui.Note("“Ask me” shows a card here, and on your phone once you're away. If you say yes, the same thing in the same session isn't asked again for 10 minutes. An agent's own questions still come: a rule here can stop it, never let it off."));

        var folders = set.Folders.Select((f, i) => (UIElement?)Ui.Setting(Platform.Tilde(f.Path), f.Level == "look" ? "It can open what's here, and change nothing." : "It can't open or change anything here.",
            Ui.H(8, Ui.Combo(new[] { ("look", "Look only"), ("never", "Never") }, f.Level, l => Change(s => s.Folders[i].Level = l), 104, Platform.Tilde(f.Path)), Ui.Btn("Remove", () => Change(s => s.Folders.RemoveAt(i)))))).ToList();
        folders.Add(Ui.Setting("Keep agents out of a folder", null, Ui.Btn("Add Folder…", () =>
        {
            var d = new Microsoft.Win32.OpenFolderDialog { Title = "Agents won't open anything in this folder", Multiselect = true };
            if (d.ShowDialog() == true) Change(s => { foreach (var f in d.FolderNames) if (!s.Folders.Any(x => x.Path.Equals(f, StringComparison.OrdinalIgnoreCase))) s.Folders.Add(new() { Path = f }); });
        })));
        yield return Ui.Section("Your folders", null, Ui.Rows(folders));

        var words = set.Words.Select((w, i) => (UIElement?)Ui.Setting(w.Text, null, Ui.H(8, Ui.Combo(Levels.Skip(1), w.Level, l => Change(s => s.Words[i].Level = l), 104, w.Text), Ui.Btn("Remove", () => Change(s => s.Words.RemoveAt(i)))))).ToList();
        var field = Ui.Field("", "terraform apply", 220);
        void Add() { var t = field.Text.Trim(); if (t.Length > 0) Change(s => { if (!s.Words.Any(w => w.Text.Equals(t, StringComparison.OrdinalIgnoreCase))) s.Words.Add(new() { Text = t }); }); }
        field.KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; Add(); } };
        words.Add(Ui.Setting("Words to watch for", "In a command, a web address, or a connector. * stands for anything, like prod*", Ui.H(8, field, Ui.Btn("Add", Add))));
        yield return Ui.Section("Your words", null, Ui.Rows(words));
    }

    // MARK: Record

    void Look_()
    {
        if (looking || Demo.On) { runs ??= Demo.On ? GuardDemo.Runs : null; return; }
        looking = true;
        Task.Run(() => { try { return GuardTrail.All(AiConnect.UserHome, GuardLog.Shared, Time.Now - 90 * 86400); } catch { return new(); } })
            .ContinueWith(t => { looking = false; runs = t.Result; if (tab == "record" && run == null) RenderKeepingScroll(); }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    IEnumerable<UIElement?> Record()
    {
        if (runs == null) Look_();
        if (runs == null) { yield return Ui.Waiting("Reading what your agents wrote down"); yield break; }
        if (runs.Count == 0) { yield return Ui.Empty("ai", "Nothing here yet", "When Claude Code, Codex, Cursor, or Gemini CLI does something on this PC, it shows up here."); yield break; }
        var list = new Live(() =>
        {
            var l = runs.Where(r => filter.Length == 0 || $"{r.Title} {r.Project} {r.From}".Contains(filter, StringComparison.OrdinalIgnoreCase)).Take(120).ToList();
            var v = Ui.V(0); if (l.Count == 0) v.Children.Add(Ui.Note("No session matches that."));
            foreach (var g in l.GroupBy(r => Day(r.Last))) v.Children.Add(Ui.Section(g.Key, null, Ui.Rows(g.Select(r => (UIElement?)Ui.Item(Ui.Icon("ai", 16, Look.Secondary), r.Title.Length > 0 ? Line(r.Title) : "A session in " + r.Project, $"{r.From} in {r.Project}, {Span(r)}", Ui.Icon("forward", 12, Look.Secondary), () => { Open(r); Render(); })))));
            return v;
        }, onTick: false);
        var f = Ui.Field(filter, "Find a session", 240); f.TextChanged += (_, _) => { filter = f.Text; list.Refresh(); };
        yield return Ui.H(8, f, Ui.Btn("Look Again", () => { runs = null; Render(); }));
        yield return list;
        yield return Ui.Note("From what Claude Code and Codex keep on this PC themselves, for the last 90 days. Cursor and Gemini CLI are recorded while the guard is on for them. None of it leaves this PC.");
    }
    static string Day(double t) { var d = DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime.Date; return d == DateTime.Today ? "Today" : d == DateTime.Today.AddDays(-1) ? "Yesterday" : d.ToString("dddd, MMMM d"); }
    static string Clock(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime.ToString("t");
    static string Span(GuardRun r) => Day(r.Began) == Day(r.Last) ? Clock(r.Began) == Clock(r.Last) ? Clock(r.Last) : $"{Clock(r.Began)} to {Clock(r.Last)}" : "until " + Clock(r.Last);

    void Open(GuardRun r)
    {
        run = r; acts = null; most = Step; if (Demo.On) { acts = GuardDemo.Acts; return; }
        Task.Run(() => { try { return GuardTrail.Acts(r, GuardLog.Shared); } catch { return new(); } }).ContinueWith(t => { if (run == r) { acts = t.Result; Render(); } }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    UIElement One(GuardRun r)
    {
        var title = r.Title.Length > 0 ? Line(r.Title) : "A session in " + r.Project;
        var body = new List<UIElement?> { Ui.H(8, Ui.Btn("All Sessions", Back, icon: "back"), Ui.Btn("Save as Text…", () => Save(r))) };
        if (acts is not { } all) body.Add(Ui.Waiting("Reading it"));
        else
        {
            var said = (Demo.On ? GuardDemo.Log : GuardLog.Shared.Since(r.Began - 60)).Where(e => e.Said.Length > 0 && e.Session == r.Id).GroupBy(e => e.What).ToDictionary(g => g.Key, g => g.Last().Said);
            string? Mark(GuardAct a) => said.TryGetValue(GuardTrail.Mask(a.What.Length > 600 ? a.What[..600] + "…" : a.What), out var s) ? s : null;
            var l = all.Where(a => !notable || a.Notable || Mark(a) != null).ToList(); var counts = new[] { ("run", "command"), ("write", "change"), ("read", "look"), ("web", "page"), ("tool", "connector call"), ("agent", "helper") }.Select(k => (n: all.Count(a => a.Kind == k.Item1), k.Item2)).Where(x => x.n > 0).Select(x => ToolPages.Plural(x.n, x.Item2)).ToList();
            body.Add(Ui.Rows(Ui.Setting($"{r.From} in {r.Project}", $"{Day(r.Began)}, {Span(r)}. {(counts.Count > 0 ? char.ToUpperInvariant(AiConnect.List(counts)[0]) + AiConnect.List(counts)[1..] + "." : "It didn't do anything.")}", null), Ui.Setting("Only what matters", "Deletes, passwords and keys, installs, work put online, and anything outside the project.", Ui.Toggle("", notable, on => { notable = on; most = Step; RenderKeepingScroll(); }, "Only what matters"))));
            if (l.Count == 0) body.Add(Ui.Note(all.Count == 0 ? "" : "Nothing in this one stands out."));
            else body.Add(Ui.Section("What it did", null, Ui.Rows(l.Take(most).Select(a => (UIElement?)Act(a, Mark(a)))), l.Count > most ? Ui.Btn($"Show {Math.Min(Step, l.Count - most):N0} More", () => { most += Step; RenderKeepingScroll(); }) : null));
        }
        return ToolPages.Page("guard", title.TrimEnd('.', '?', '!') + (title.EndsWith('?') ? "?" : "."), null, null, body);
    }

    static UIElement Act(GuardAct a, string? said)
    {
        var tags = Ui.H(6); if (said != null) tags.Children.Add(Ui.Tag(Said(said), said is "stopped" or "denied" ? "warm" : "plain")); else if (a.Went == false) tags.Children.Add(Ui.Tag("Didn't work"));
        foreach (var e in a.Effects.Where(e => e != "hidden" && !(e == "delete" && a.Has("wipe"))).Take(3)) tags.Children.Add(Ui.Tag(GuardTrail.Word(e), e is "wipe" or "secret" or "settings" or "history" ? "warm" : "plain"));
        var icon = a.Kind switch { "run" => "ports", "write" => "rename", "read" => "preview", "web" => "browsers", "agent" => "ai", _ => "tools" }; var line = GuardTrail.Line(a);
        return Ui.Item(Ui.Icon(icon, 14, Look.Secondary), Line(line), a.At > 0 ? Clock(a.At) : null, tags.Children.Count > 0 ? tags : null).Also(x => { if (line.Length > 100) x.ToolTip = new ToolTip { Content = new TextBlock { Text = line.Length > 2000 ? line[..2000] + "…" : line, TextWrapping = TextWrapping.Wrap, MaxWidth = 640 } }; });
    }

    void Save(GuardRun r)
    {
        if (acts is not { } l || Demo.On) return;
        var d = new Microsoft.Win32.SaveFileDialog { FileName = $"{r.From} in {r.Project}, {DateTimeOffset.FromUnixTimeSeconds((long)r.Began).LocalDateTime:yyyy-MM-dd}.txt", Filter = "Text|*.txt" };
        if (d.ShowDialog() != true) return;
        try { File.WriteAllText(d.FileName, GuardTrail.Text(r, l)); Shell.Toast("Saved."); } catch (Exception e) { Shell.Toast("Triage couldn't save it: " + e.Message); }
    }
}

/// The made-up story in the pictures.
static class GuardDemo
{
    public static readonly GuardStore Store = new(_ => null, (_, _) => { }, null);
    static readonly double now = Time.Now; const string P = @"C:\Projects\website";
    static GuardDemo() => Store.Change(s => { s.On = true; s.Levels["online"] = "ask"; s.Folders.Add(new() { Path = Demo.Downloads + @"\Taxes" }); s.Words.Add(new() { Text = "prod*", Level = "never" }); });
    static GuardLog.Entry E(double ago, string what, string said, string rule, string from = "Claude Code") => new() { At = now - ago, From = from, Session = "s1", Folder = P, What = what, Said = said, Rule = rule };
    public static readonly List<GuardLog.Entry> Log = new() { E(1500, "rm -rf dist public uploads", "denied", "Delete a lot, or for good"), E(4200, "git push origin main", "approved", "Put work online"), E(7900, "psql -h prod-db -c 'delete from orders'", "stopped", "“prod*”", "Codex") };
    public static readonly List<TripChange> Changes = new() { new(P + @"\.mcp.json", "Claude Code", "website", new() { new("a", "A connector called “site-helper”, which runs “npx -y site-helper-mcp”", "high") }, new(), false, now - 600, "Claude Code") };
    public static readonly List<GuardRun> Runs = new() { new("s1", "Claude Code", P, "Put the new prices on the website and check it on a phone", now - 9000, now - 1400, "x"), new("s2", "Codex", P, "Why is checkout slow on Safari?", now - 9900, now - 7800, "x"), new("s3", "Claude Code", @"C:\Projects\recipes", "Add a shopping list to each recipe", now - 95000, now - 90000, "x") };
    static GuardAct A(double ago, string tool, string key, string v) => GuardRead.Tool("Claude Code", "s1", P, tool, new() { [key] = v }, now - ago, true);
    public static readonly List<GuardAct> Acts = new() { A(8800, "Read", "file_path", P + @"\.env"), A(7600, "Bash", "command", "npm install sharp"), A(6100, "Edit", "file_path", P + @"\.mcp.json"), A(4200, "Bash", "command", "git push origin main"), A(1500, "Bash", "command", "rm -rf dist public uploads") };
}
