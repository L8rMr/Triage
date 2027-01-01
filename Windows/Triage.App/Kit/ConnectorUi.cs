using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;
using Triage.Remote;
using Asked = Triage.Remote.Ask;

namespace Triage.App;

/// Settings, AI: which AI apps can use Triage, and what each one may do.
public static class ConnectorSettings
{
    static List<(ConnectorApp app, bool on)>? apps; static bool looking, busy; static string? said, open;

    static UIElement Row(string title, string? hint = null, UIElement? control = null) => Ui.Setting(title, hint, control);
    static string Word(string level) => level switch { "off" => "Off", "ask" => "Ask me", _ => "Allow" };

    /// `again` draws the page again where it was.
    public static IEnumerable<UIElement?> Build(SettingsPage page, Action again, Func<string, string, UIElement> command)
    {
        if (Demo.On) { apps = Demo.ConnectorApps; open = "claude"; }
        var store = Demo.On ? Demo.Connector : ConnectorStore.Shared;
        if (apps == null) Look(page, again);
        void Change(ConnectorApp a, bool on)
        {
            if (busy || Demo.On) return;
            busy = true; said = on ? $"Adding Triage to {a.Name}…" : $"Taking Triage out of {a.Name}…"; again();
            Task.Run(() =>
            {
                var wrong = ConnectorSetup.Change(a, on, Flavor.Exe);
                page.Dispatcher.BeginInvoke(() => { busy = false; said = wrong ?? (on ? $"Added Triage to {a.Name}. {a.After}" : $"Took Triage out of {a.Name}."); if (!on && open == a.Id) open = null; Look(page, again); });
            });
        }
        UIElement More(string id) => Ui.Btn(open == id ? "Done" : "Permissions", () => { open = open == id ? null : id; again(); });

        var rows = new List<UIElement?>
        {
            Row("Let AI apps use Triage", store.On ? "Each one starts by looking only. You decide the rest below." : "Off: they can't see or do anything here.", Ui.Toggle("", store.On, on => { store.Turn(on); again(); }, "Let AI apps use Triage")),
        };
        foreach (var (a, on) in apps ?? new())
        {
            var c = store.Client(a.Id);
            rows.Add(Row(a.Name, on ? c == null ? "Connected" : About(c) : $"Adds Triage to {a.Name}'s own list of connectors.",
                on ? c == null ? Ui.Btn("Disconnect", () => Change(a, false)) : Ui.H(8, More(a.Id), Ui.Btn("Disconnect", () => Change(a, false))) : Ui.Btn("Connect", () => Change(a, true))));
            if (on && c != null && open == a.Id) rows.AddRange(Permissions(store, c, again));
        }
        // ones that were set up by hand, or that have been taken out since
        foreach (var c in store.Clients.Where(c => c.Id != ConnectorStore.Script && apps?.Any(a => a.app.Id == c.Id && a.on) != true))
        {
            rows.Add(Row(c.Name, About(c), Ui.H(8, More(c.Id), Ui.Btn("Forget", () => { store.Forget(c.Id); if (open == c.Id) open = null; again(); }))));
            if (open == c.Id) rows.AddRange(Permissions(store, c, again));
        }
        if (said != null) rows.Add(Row(said));
        if (store.Tampered) rows.Add(Row("Something other than Triage changed these choices, so every AI app went back to looking only."));
        yield return Ui.Section("Connect Triage to your AI", "Ask Claude, Codex, and others why this PC is slow, what's filling it, or what happened last night.", Ui.Rows(rows));
        yield return Ui.Section("Any other AI app", null, Ui.Rows(command("Add these lines to its connector (MCP) settings", ConnectorSetup.Lines(Flavor.Exe)),
            Row("Where it goes", "What an AI app looks up here goes to the company that runs it, like anything you type to it. Everything it does is under Privacy, in the Connection Log.")));
    }

    static void Look(SettingsPage page, Action again)
    {
        if (looking || Demo.On) return;
        looking = true;
        Task.Run(() =>
        {
            var l = new List<(ConnectorApp, bool)>();
            try { l = ConnectorSetup.Found().Select(a => (a, ConnectorSetup.Has(a))).ToList(); } catch { }
            page.Dispatcher.BeginInvoke(() => { looking = false; apps = l; again(); });
        });
    }

    internal static IEnumerable<UIElement?> Permissions(ConnectorStore store, ConnectorClient c, Action again)
    {
        UIElement In(string title, string hint, UIElement? control) => new Border { Padding = new Thickness(22, 0, 0, 0), Child = Row(title, hint, control) };
        foreach (var k in ConnectorKind.All)
        {
            void Set(string l) { store.Set(c.Id, x => x.Levels[k.Id] = l); again(); }
            yield return In(k.Title, k.Hint, k.Choices.Contains("ask") ? Ui.Combo(k.Choices.Select(l => (l, Word(l))), c.Level(k.Id), Set, 104, k.Title) : Ui.Toggle("", c.Level(k.Id) == "allow", on => Set(on ? "allow" : "off"), k.Title));
            if (k.Id != "names") continue;
            yield return In("Read text files", c.Folders.Count == 0 ? "Only in folders you pick. None yet. Never keys, passwords, or hidden files" : "Only in these folders. Never keys, passwords, or hidden files", Ui.Btn("Add Folder…", () =>
            {
                var d = new Microsoft.Win32.OpenFolderDialog { Title = $"{c.Name} can read text files in this folder, and they go to the company that runs it", Multiselect = true };
                if (d.ShowDialog() != true) return;
                var ok = d.FolderNames.Where(Readable).ToList();
                said = ok.Count < d.FolderNames.Length ? "Pick a folder inside your own user folder, not the whole of it, and not AppData or a hidden one." : null;
                store.Set(c.Id, x => x.Folders = x.Folders.Union(ok).ToList()); again();
            }));
            foreach (var f in c.Folders) yield return new Border { Padding = new Thickness(44, 0, 0, 0), Child = Row(Platform.Tilde(f), null, Ui.Btn("Remove", () => { store.Set(c.Id, x => x.Folders.Remove(f)); again(); })) };
        }
        if (c.Id != ConnectorStore.Script) yield return In(c.Blocked ? $"{c.Name} is cut off" : $"Cut off {c.Name}", c.Blocked ? "It can't see or do anything here until you let it back in." : "Stops everything at once. Your choices above are kept.",
            Ui.Btn(c.Blocked ? "Let Back In" : "Cut Off", () => { store.Set(c.Id, x => x.Blocked = !x.Blocked); again(); }));
    }

    /// Not all of your user folder, and nowhere the phone's View only wouldn't go either.
    static bool Readable(string f) => RemoteApi.Viewable(f) && !ConnectorFiles.Real(f).TrimEnd('\\').Equals(ConnectorFiles.Real(Platform.Home).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);

    static string About(ConnectorClient c)
    {
        if (c.Blocked) return "Cut off";
        var can = ConnectorKind.All.Count(k => c.Level(k.Id) != "off" && k.Id is not ("look" or "phone")) + (c.Folders.Count > 0 ? 1 : 0); var things = $"thing{(can == 1 ? "" : "s")}";
        var what = c.Level("look") == "off" ? can == 0 ? "Can't see anything here" : $"{can} {things} turned on" : can == 0 ? "Looks only" : $"Looks, and {can} more {things} you turned on";
        if (c.Seen is not double s) return what + ". Hasn't asked for anything yet";
        var at = DateTimeOffset.FromUnixTimeSeconds((long)s).LocalDateTime;
        return what + ". Last asked " + (Time.Now - s < 90 ? "just now" : at.Date == DateTime.Now.Date ? "at " + at.ToString("t") : Lately.When(at).Replace("Yesterday", "yesterday"));
    }
}

/// The card that asks you, over whatever you're doing, in the corner by the clock. It never takes the keyboard, so an Enter meant
/// for something else can't say yes.
public sealed class ConnectorCard : FloatingPanel
{
    static readonly List<Asked> waiting = new(); static ConnectorCard? up;
    readonly Asked ask;

    public static void Start()
    {
        void On(Action a) => Application.Current?.Dispatcher.BeginInvoke(a);
        Asks.Shared.Show = a => On(() => { waiting.Add(a); System.Media.SystemSounds.Asterisk.Play(); Next(); });
        Asks.Shared.Hide = id => On(() => Drop(id));
        Look.Changed += () => { if (up is { } u) { up = null; u.Close(); Next(); } };       // another theme: drawn again in it
    }
    static void Drop(string id) { waiting.RemoveAll(a => a.Id == id); if (up?.ask.Id == id) { var u = up; up = null; u.Close(); } Next(); }
    static void Next()
    {
        if (up != null || waiting.Count == 0) return;
        up = new ConnectorCard(waiting[0]); up.Show();
    }

    ConnectorCard(Asked a)
    {
        ask = a; Title = "Triage: " + a.Title; ShowActivated = false; SizeToContent = SizeToContent.WidthAndHeight; MaxHeight = SystemParameters.WorkArea.Height;
        var why = Ui.Field("", "Optional");
        var d = Skin.Current.Dialog(AskDialog.Build(a, why, o => Done("choose", o)), id => Done(id, why.Text));
        // a click already on its way to whatever was here before doesn't answer
        d.IsHitTestVisible = false; var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(700) }; t.Tick += (_, _) => { t.Stop(); d.IsHitTestVisible = true; }; t.Start();
        Content = waiting.Count > 1 ? Ui.V(0, d, new Border { Background = App.Look.Bg, Padding = new Thickness(12, 5, 12, 5), Margin = new Thickness(0, 0, 0, 12), HorizontalAlignment = HorizontalAlignment.Center, Child = Ui.T($"{waiting.Count - 1} more waiting", 12) }) : d;
        SizeChanged += (_, _) => { var w = SystemParameters.WorkArea; Left = w.Right - ActualWidth - 8; Top = w.Bottom - ActualHeight - 8; };
        PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) { e.Handled = true; Done(null, ""); } };
    }

    /// "Not Now" and Escape: off the screen, still waiting on Home and on the phone.
    void Done(string? said, string words)
    {
        if (said is "approve" or "deny" or "choose") AskDialog.Answer(ask, said, words, s => TriageApplication.Current?.Main?.Toast(s));
        Drop(ask.Id);
    }
}
