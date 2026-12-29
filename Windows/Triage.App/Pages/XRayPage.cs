using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using Triage.XRay;

namespace Triage.App;

/// Process X-Ray: one running process, all the way through.
public sealed class XRayPage : PageBase
{
    /// Which one to show, from wherever it was asked for.
    public static int Target;
    Scan? scan; int pid; bool busy, gone; string find = ""; readonly Stack<int> back = new(); Live? list; List<(int pid, string name, int parent)> all = new();
    public XRayPage(Shell s) : base(s) { Loaded += (_, _) => Take(); }
    public override void Reopen(string route) => Take();
    void Take() { if (Demo.On) { scan = XRayDemo.Scan; pid = scan.Pid; Render(); return; } if (Target > 0) { var t = Target; Target = 0; back.Clear(); Look(t); } else if (pid == 0) Everyone(); }
    public static void Open(Shell s, int pid) { Target = pid; s.Go("tool:xray"); }

    static double Now => Demo.On ? new DateTimeOffset(Demo.Now).ToUnixTimeSeconds() : Time.Now;
    void Look(int to)
    {
        pid = to; busy = true; gone = false; scan = null; Render();
        Task.Run(() => XRayer.Read(to)).ContinueWith(t => { if (pid != to) return; busy = false; scan = t.IsCompletedSuccessfully ? t.Result : null; gone = scan == null; Render(); }, TaskScheduler.FromCurrentSynchronizationContext());
    }
    void Everyone() => Task.Run(() => XRayer.Everyone().Where(p => p.Key > 4).Select(p => (p.Key, p.Value.name, p.Value.parent)).OrderBy(p => p.name, StringComparer.OrdinalIgnoreCase).ThenBy(p => p.Key).ToList()).ContinueWith(t => { if (t.IsCompletedSuccessfully) { all = t.Result; list?.Refresh(); } }, TaskScheduler.FromCurrentSynchronizationContext());
    void To(int p) { if (Demo.On) return; back.Push(pid); Look(p); }
    void Choose() { pid = 0; find = ""; scan = null; gone = false; back.Clear(); Everyone(); Render(); }

    protected override UIElement Build()
    {
        if (pid == 0) return Pick();
        var buttons = Ui.H(8); if (back.Count > 0) buttons.Children.Add(Ui.Btn("Previous", () => Look(back.Pop())));
        buttons.Children.Add(Ui.Btn("Choose Another", Choose)); if (!busy) buttons.Children.Add(Ui.Btn("Look Again", () => { if (!Demo.On) Look(pid); }));
        if (busy) return ToolPages.Page("xray", "Looking through it.", null, buttons, new UIElement?[] { Ui.Waiting("Reading what Windows knows") });
        if (scan is not { } s) return ToolPages.Page("xray", gone ? "It has finished." : "Nothing here.", null, buttons, new UIElement?[] { Ui.Note("That process isn't running any more.") });
        return ToolPages.Page("xray", XRaySay.Headline(s, Now), null, buttons, Body(s));
    }

    UIElement Pick()
    {
        var field = Ui.Field(find, "Name or number", 200); Aid.SetSign(field, "filter"); field.TextChanged += (_, _) => { find = field.Text; list?.Refresh(); };
        list = new Live(() =>
        {
            var q = find.Trim(); var hit = all.Where(p => q.Length == 0 || p.name.Contains(q, StringComparison.OrdinalIgnoreCase) || p.pid.ToString() == q).ToList(); var v = new StackPanel();
            if (hit.Count > 0) v.Children.Add(Ui.Rows(hit.Take(200).Select(p => (UIElement?)Ui.Item(null, p.name, null, Ui.T($"{p.pid}", 13, color: Triage.App.Look.Secondary), () => Look(p.pid)))));
            if (hit.Count == 0 && all.Count > 0) v.Children.Add(Ui.Note("Nothing running is called that."));
            if (hit.Count > 200) v.Children.Add(Ui.Note($"And {hit.Count - 200:N0} more. Type part of a name to find one.")); return v;
        });
        return ToolPages.Page("xray", "Pick a process to see all the way through it.", null, field, new UIElement?[] { list });
    }

    static UIElement Copy(Shell shell, string text) => Ui.Btn("Copy", () => { ClipboardStore.Shared.CopyText(text); shell.Toast("Copied."); });
    IEnumerable<UIElement?> Body(Scan s)
    {
        var notes = XRaySay.Notes(s); if (notes.Count > 0) yield return Ui.Section("Worth a look", "Facts, not a verdict. Plenty of good software does one of these.", Ui.Rows(notes.Select(n => (UIElement?)Ui.Item(Ui.Icon("warning", 16, Triage.App.Look.Warn), n, null, null, null, "warm"))));
        var what = new List<UIElement?> { Ui.Setting("File", s.Path.Length > 0 ? s.Path : "Windows keeps this one to itself.", s.Path.Length > 0 ? Ui.Btn("Show File", () => { if (!Demo.On) Platform.Reveal(s.Path); }) : null) };
        if (s.About.Length > 0 && !s.About.Equals(s.Name, StringComparison.OrdinalIgnoreCase)) what.Add(Ui.Setting("Calls itself", s.About + (s.Version.Length > 0 ? $", version {s.Version}" : ""), null));
        what.Add(Ui.Setting("Made by", s.By.Say + ".", null));
        if (s.Command.Length > 0) what.Add(Ui.Setting("Command", s.Command.Length > 900 ? s.Command[..900] + "…" : s.Command, Copy(Shell, s.Command)));
        if (s.Folder.Length > 0) what.Add(Ui.Setting("Working in", Platform.Tilde(s.Folder), null));
        if (s.User.Length > 0) what.Add(Ui.Setting("Runs as", s.User + (s.Admin ? ", as administrator" : ""), null));
        if (s.Hash.Length > 0) what.Add(Ui.Setting("Fingerprint", s.Hash, Ui.H(8, Copy(Shell, s.Hash), Ui.Btn("Look It Up…", () => { if (!Demo.On) Platform.Open("https://www.virustotal.com/gui/file/" + s.Hash); }).Also(b => b.ToolTip = "Opens VirusTotal with this fingerprint. The file itself isn't sent."))));
        yield return Ui.Section("What it is", $"Process {s.Pid}.", Ui.Rows(what));
        var how = s.From.AsEnumerable().Reverse().Select(k => (UIElement?)(k.Gone ? Ui.Setting("Something that has finished", $"It was process {k.Pid}.", null) : Ui.Item(null, k.Name, k.Started > 0 ? $"Process {k.Pid}, started {XRaySay.Ago(Now - k.Started)}" : $"Process {k.Pid}", null, k.Pid > 4 ? () => To(k.Pid) : null))).ToList();
        how.Add(Ui.Setting(s.Name, s.Started > 0 ? $"This one, started {XRaySay.Ago(Now - s.Started)}" : "This one", null));
        how.AddRange(s.StartsBy.Select(x => (UIElement?)Ui.Setting("Starts by itself", x + ".", x.EndsWith("Startup Items") ? Ui.Btn("Startup Items", () => Shell.Go("tool:startup")) : null))); how.AddRange(s.Services.Take(30).Select(x => (UIElement?)Ui.Setting(x, "A Windows service, running in here.", null)));
        yield return Ui.Section("How it got here", "The first one at the top. Each started the next.", Ui.Rows(how));
        if (s.Kids.Count > 0) yield return Ui.Section("What it started", null, Ui.Rows(s.Kids.OrderByDescending(k => k.Started).Take(40).Select(k => (UIElement?)Ui.Item(null, k.Name, $"Process {k.Pid}{(k.Started > 0 ? ", started " + XRaySay.Ago(Now - k.Started) : "")}", null, () => To(k.Pid)))));
        var talk = s.Ports.Select(p => (UIElement?)Ui.Setting($"Port {p.port}", p.everyone ? "Open to other computers on your network." : "Only for programs on this PC.", null)).Concat(s.Talks.Take(60).Select(t => (UIElement?)Ui.Setting(t.To, $"Port {t.Port}{(XRaySay.Port(t.Port) is { Length: > 0 } w ? $", {w}" : "")}", Ui.T(t.State, 12, color: Triage.App.Look.Secondary)))).ToList();
        yield return Ui.Section("What it's talking to", talk.Count == 0 ? "Nothing right now." : "Right now. Addresses aren't looked up anywhere.", talk.Count == 0 ? null : Ui.Rows(talk));
        yield return Ui.Section("Loaded inside it", s.Modules == 0 ? "Windows wouldn't say. Triage would have to run as administrator." : s.Inside.Count == 0 ? $"{s.Modules:N0} files, all of them its own or part of Windows." : $"{s.Modules:N0} files. These came from somewhere else.", s.Inside.Count == 0 ? null : Ui.Rows(s.Inside.Take(60).Select(m => (UIElement?)Ui.Setting(Path.GetFileName(m.Path), $"{Platform.Tilde(m.Path)}. {(m.By.Kind is "signed" or "system" ? "Made by " + m.By.Who : m.By.Say)}.", null))));
        var end = Ui.H(8, Copy(Shell, XRaySay.Text(s, Now)));
        if (s.Pid > 4 && !s.Locked && s.By.Kind != "system" && s.Pid != Environment.ProcessId) end.Children.Add(Ui.Btn("End It…", () => End(s)));
        yield return Ui.Section("All of this", "As text, with passwords and keys in the command hidden.", end.Also(e => e.HorizontalAlignment = HorizontalAlignment.Left));
    }
    void End(Scan s)
    {
        if (Demo.On || !Ui.Confirm($"End {s.Name}?", "It closes at once, and anything not saved in it is lost.", "End It", "Process X-Ray", danger: true)) return;
        // the number could belong to another one by now
        try { if (Math.Abs(XRayer.Began(s.Pid) - s.Started) < 0.01) { System.Diagnostics.Process.GetProcessById(s.Pid).Kill(); Tally.Count("apps.forced"); } } catch (Exception e) { Shell.Toast(e.Message); return; }
        if (back.Count > 0) Look(back.Pop()); else Choose(); Shell.Toast($"Ended {s.Name}.");
    }
}

/// The made-up story in the pictures.
static class XRayDemo
{
    static double Ago(double mins) => new DateTimeOffset(Demo.Now).ToUnixTimeSeconds() - mins * 60;
    public static readonly Scan Scan = new()
    {
        Pid = 18432, Name = "node.exe", Path = @"C:\Program Files\nodejs\node.exe", Folder = @"C:\Projects\website", Command = @"""C:\Program Files\nodejs\node.exe"" server.js --port 3000 --token ghp_••••", User = "Alex", About = "Node.js JavaScript Runtime", Version = "24.4.0", Hash = "9f2c51e0a7b34d6681cfa0d2e95b7743c1f8e6602ab94d50e3377fd1c08a4be2",
        Started = Ago(12), By = new("signed", "OpenJS Foundation"), From = new() { new(17120, "claude.exe", Ago(41)), new(9044, "powershell.exe", Ago(95)), new(8120, "WindowsTerminal.exe", Ago(96)), new(6012, "explorer.exe", Ago(4100)) },
        Kids = new() { new(18520, "esbuild.exe", Ago(11)), new(18544, "cmd.exe", Ago(2)) }, Ports = new() { (3000, true) }, Talks = new() { new("140.82.112.22", 443, "connected"), new("104.16.24.34", 443, "connected") }, Modules = 61,
        Inside = new() { new(@"C:\Projects\website\node_modules\better-sqlite3\build\Release\better_sqlite3.node", new("unsigned")) },
    };
}
