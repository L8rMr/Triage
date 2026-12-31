using System.Net;
using System.Text;
using System.Text.Json.Nodes;

namespace Triage.Remote;

/// The connector's other end: deciding, asking you, and doing.
///
/// Looking goes through the same list a View-only phone uses, and changes through the one a phone with Full control uses, so
/// protected places, undo, and the log are the same. On top of that: what you allowed this AI app (ConnectorStore), and
/// your yes for anything set to ask. Only a person can give that yes, here or on a paired phone: no request that comes in
/// through this door can answer another one, or change a switch. The Mac has the same (Sources/Triage/Connector.swift):
/// change both together.
public sealed class Connector
{
    public static readonly Connector Shared = new(() => ConnectorStore.Shared, () => License.IsUnlocked, Asks.Shared);
    readonly Func<ConnectorStore> store; readonly Func<bool> unlocked; readonly Asks asks;
    /// The tests bring their own.
    public Connector(Func<ConnectorStore> store, Func<bool> unlocked, Asks asks) { this.store = store; this.unlocked = unlocked; this.asks = asks; }
    /// How long a call waits for a person before handing back a request to look at later: most AI apps give up after a minute.
    public TimeSpan Patience = TimeSpan.FromSeconds(40), Longest = TimeSpan.FromMinutes(10), Watching = TimeSpan.FromSeconds(3);
    /// The same limits as `triage notify` (AiAlerts puts itself here).
    public Func<string, string?, string, Task<JsonObject>> Notify = (_, _, _) => Task.FromResult(new JsonObject { ["ok"] = false, ["error"] = "Not sent" });

    static D No(string s) => new() { ["ok"] = false, ["error"] = s };
    static D Yes(D d) => new() { ["ok"] = true, ["data"] = d };

    /// Holds the line from `triage mcp` open until there's an answer.
    public async Task Serve(Stream s, JsonObject o)
    {
        using var left = new CancellationTokenSource();
        _ = Task.Run(async () => { try { while (await s.ReadAsync(new byte[16]) > 0) { } } catch { } try { left.Cancel(); } catch { } });
        var who = ConnectorStore.Who(o.Str("as") ?? "", o.Str("client") ?? "");
        var r = await Task.Factory.StartNew(() =>
        {
            try { return Run(who, o.Str("tool") ?? "", o["args"] as JsonObject ?? new(), left.Token); }
            catch (RemoteError e) { return No(e.Message); }
            catch (Exception e) { return No("Triage couldn't do that: " + e.Message); }
        }, TaskCreationOptions.LongRunning);
        try
        {
            await s.WriteAsync(Json.Bytes(r)); await s.WriteAsync(new[] { (byte)'\n' }); await s.FlushAsync();
        }
        catch { }
    }

    readonly object gate = new();
    readonly Dictionary<string, List<double>> calls = new(); readonly Dictionary<string, double> noted = new();

    public D Run((string Id, string Name) who, string tool, JsonObject a, CancellationToken left = default)
    {
        if (ConnectorTool.Named(tool) is not { } t) return No($"Triage has no tool called {tool}");
        if (t.Problem(a) is { } bad) return No(bad);
        var script = who.Id == ConnectorStore.Script;
        if (!unlocked()) return No(script ? "The triage command is part of the full version of Triage. Unlock it in Triage › Settings › Plan." : "The connector is part of the full version of Triage. The person can unlock it in Triage › Settings › Plan.");
        if (!store().Lets(who.Id)) return No(script ? "Scripts are turned off. Turn them on in Triage › Settings › AI." : "The connector is turned off. The person can turn it on in Triage › Settings › AI.");
        var c = store().Met(who.Id, who.Name, Time.Now);
        if (c.Blocked) return No($"This person cut off {c.Name} in Triage. Don't try again unless they say they've changed that.");
        lock (gate)
        {
            if (!calls.TryGetValue(c.Id, out var l)) calls[c.Id] = l = new();
            l.RemoveAll(x => Time.Now - x >= 60); l.Add(Time.Now);
            if (l.Count > 90) return No("That's more than 90 requests in a minute. Wait a little, then carry on with what you already know.");
        }
        if (t.Cat == "always") return Check(c, a.Str("id") ?? "");
        if (t.Cat == "contents" ? c.Folders.Count == 0 : c.Level(t.Cat) == "off") return Off(c, t.Cat);
        Tally.Count("ai.used");
        return Use(c, t, a, left);
    }

    static D Off(ConnectorClient c, string cat) => No(c.Id == ConnectorStore.Script ? $"“{ConnectorKind.TitleOf(cat)}” is off for scripts. Turn it on in Triage › Settings › AI, under Scripts." : $"Turned off for {c.Name}: “{ConnectorKind.TitleOf(cat)}”. The person can change that in Triage › Settings › AI. Tell them, and carry on without it.");

    // MARK: Asking

    sealed class Request { public readonly string Id = "req-" + Guid.NewGuid().ToString("N")[..8]; public required string Client, Key; public readonly double At = Time.Now; public volatile D? Result; public double? Over; public bool Refused; }
    readonly List<Request> requests = new();
    /// Marks an Ask as the connector's: nothing in it is a shell command to pick apart.
    public const string Session_ = "triage-connector";

    /// Does it now when that's allowed; otherwise asks first. `what` is shown in full, so it has to say everything.
    D Change(ConnectorClient c, string cat, string title, string what, CancellationToken left, Func<D> go, bool always = false)
    {
        if (c.Level(cat) == "allow" && !always) return go();
        if (what.Length > AskFormat.Most) return No("That's too much to approve at once. Ask in smaller lots.");
        var ask = new Ask(Ask.NewId("permission", what, false), c.Name, "permission", $"{c.Name} wants to {title}", what, "", new(), false, false, Session_);
        return Start(c, cat, ask, left, r =>
        {
            if (r.Str("answer") != "allow") return null;
            return go();
        });
    }

    D Start(ConnectorClient c, string cat, Ask ask, CancellationToken left, Func<JsonObject, D?> done)
    {
        var key = ask.Kind + ask.Title + ask.Text; Request r;
        lock (gate)
        {
            requests.RemoveAll(x => x.Over is double o && Time.Now - o > 1800);
            var mine = requests.Where(x => x.Client == c.Id).ToList();
            if (mine.FirstOrDefault(x => x.Key == key && x.Over == null) is { } same) r = same;
            else
            {
                if (mine.Any(x => x.Key == key && x.Refused && Time.Now - x.Over < 600)) return No("They said no to this a few minutes ago. Don't ask again unless they bring it up.");
                if (mine.Count(x => x.Over == null) >= 3) return No("Three requests are already waiting for this person. Wait for those first.");
                r = new Request { Client = c.Id, Key = key };
                requests.Add(r);
                var it = r;
                _ = Task.Run(async () =>
                {
                    D o; var refused = false;
                    try
                    {
                        var a = await asks.Hold(ask, Longest);
                        // a switch turned off while it waited wins over a yes that came later
                        if (a == null) o = No("Nobody answered within 10 minutes, so nothing was changed.");
                        else if (!store().Lets(c.Id) || store().Client(c.Id) is not { Blocked: false } now || now.Level(cat) == "off") o = Off(c, cat);
                        else if (done(a) is { } did) o = did;
                        else
                        {
                            var why = ConnectorStore.Plain(a.Str("message"), 400); refused = true;
                            o = No("They said no." + (why.Length == 0 ? "" : $" “{why}”") + " Don't ask again unless they bring it up.");
                        }
                    }
                    catch (RemoteError e) { o = No(e.Message); }
                    catch (Exception e) { o = No("Triage couldn't do that: " + e.Message); }
                    lock (gate) { it.Refused = refused; it.Over = Time.Now; it.Result = o; }
                });
            }
        }
        var until = DateTime.UtcNow + Patience;
        while (DateTime.UtcNow < until)
        {
            if (r.Result is { } got) return got;
            if (left.IsCancellationRequested) return No("Let go");       // the request stays open: they may still answer, and check_request finds it
            Thread.Sleep(100);
        }
        return Yes(new D { ["status"] = "waiting", ["request_id"] = r.Id, ["note"] = "It's waiting for this person's answer, on this PC and on their phone. Nothing has been changed yet. Carry on with something else, and look once a minute with check_request." });
    }

    D Check(ConnectorClient c, string id)
    {
        Request? r; lock (gate) r = requests.FirstOrDefault(x => x.Id == id && x.Client == c.Id);
        if (r == null) return No($"No request called {ConnectorStore.Plain(id, 40)}. They're kept for half an hour after they're answered.");
        return r.Result ?? Yes(new D { ["status"] = "waiting", ["request_id"] = r.Id, ["asked"] = ConnectorShape.When(r.At) });
    }

    // MARK: Doing it, through what the phone uses

    /// A line that goes nowhere: the phone's requests come with one, the connector's don't.
    sealed class NoLink : IPhoneLink
    {
        public string Peer => ""; public IPAddress? Address => null; public bool Framed => false; public string? Why => null; public int Limit { get; set; }
        public Task<byte[]?> ReceiveAsync(CancellationToken ct) => Task.FromResult<byte[]?>(null);
        public Task SendAsync(byte[] data) => Task.CompletedTask;
        public void Close() { }
    }
    /// Not a phone: only its name counts, for the log. Never connected, never on the list of sessions.
    static D Op(ConnectorClient c, string op, JsonObject? a = null, bool change = false, int secs = 30)
    {
        var s = new Session(new NoLink(), RemoteServer.Shared) { DeviceName = c.Name };
        // through text and back, as a phone's request comes: a number built here can't be read as another kind of number
        var sent = JsonNode.Parse((a ?? new()).ToJsonString())!.AsObject();
        var t = Task.Run(() => RemoteApi.Perform(op, sent, s, change ? RemoteMode.Full : RemoteMode.View));
        try { if (!t.Wait(TimeSpan.FromSeconds(secs))) throw new RemoteError("That took too long. Try again in a moment."); }
        catch (AggregateException e) when (e.InnerException != null) { throw new RemoteError(ConnectorShape.Said(e.InnerException.Message)); }
        return t.Result;
    }
    static D Did(ConnectorClient c, string op, JsonObject a, Func<D, D>? said = null)
    {
        try { var d = Op(c, op, a, true); return Yes(said?.Invoke(d) ?? new D { ["done"] = true }); }
        catch (RemoteError e) { return No(e.Message); }
    }
    void Looked(ConnectorClient c, string what)
    {
        lock (gate) { if (noted.TryGetValue(c.Id + what, out var t) && Time.Now - t < 600) return; noted[c.Id + what] = Time.Now; }
        RemoteServer.Shared.Record(c.Name, what);
    }

    // MARK: The tools

    static JsonArray Arr(IEnumerable<string> l) => new(l.Select(x => (JsonNode)x).ToArray());
    static object? G(D d, string k) => d.TryGetValue(k, out var v) ? v : null;

    D Use(ConnectorClient c, ConnectorTool t, JsonObject a, CancellationToken left)
    {
        string S(string k) => a.Str(k) ?? "";
        static string P(string? s, int n = 200) => ConnectorStore.Plain(s, n);
        switch (t.Name)
        {
            case "overview":
                Looked(c, "Looked at how this PC is doing"); Monitor.Shared.Fresh();
                return Yes(ConnectorShape.Overview(Op(c, "vitals"), Op(c, "info")));
            case "list_apps":
            {
                Looked(c, "Looked at what's running"); Monitor.Shared.Fresh();
                var apps = ConnectorShape.L(G(Op(c, "apps"), "apps"));
                if (a["app"] != null) return Yes(ConnectorShape.Processes(Op(c, "appProcesses", new() { ["id"] = G(ConnectorShape.Pick(S("app"), apps), "id")?.ToString() })));
                return Yes(ConnectorShape.Apps(apps, S("sort") == "memory", a.Int("limit") ?? 20));
            }
            case "history":
            {
                Looked(c, "Looked at what happened earlier");
                var to = Time.Now; var from = to - (a.Int("hours") ?? 24) * 3600.0;
                if (a["around"] != null)
                {
                    if (ConnectorShape.Date(S("around")) is not double at) return No("`around` has to be a date and time like 2026-12-28T03:00, in this PC's own time.");
                    var half = (a.Int("minutes") ?? 30) * 60.0; from = at - half; to = at + half;
                }
                return Yes(ConnectorShape.History(HealthLog.Shared.Samples.Where(x => x.T >= from && x.T <= to).Select(x => (x.T, x.Cpu, x.Mem, x.Top)).ToList(), from, to));
            }
            case "network": case "servers":
            {
                var net = t.Name == "network";
                Looked(c, net ? "Looked at network use" : "Looked at servers and containers");
                if (net) { Op(c, "toolNetwork"); Thread.Sleep(Watching); }        // it needs a moment of watching before there's a speed to give
                var d = Op(c, net ? "toolNetwork" : "toolPorts");
                return Yes(net ? ConnectorShape.Network(d) : ConnectorShape.Servers(d));
            }
            case "storage":
            {
                Looked(c, "Looked at storage");
                var space = Op(c, "space", secs: 50); var drives = new D();
                try { drives = Op(c, "toolDrives"); } catch (RemoteError) { }
                return Yes(ConnectorShape.Storage(space, drives));
            }
            case "report":
                Looked(c, "Looked at a report");
                if (S("kind") == "startup") return Yes(ConnectorShape.Startup(Op(c, "toolStartup")));
                return Yes(ConnectorShape.Report(Op(c, "toolReport", new() { ["id"] = S("kind") == "camera_mic" ? "privacy" : S("kind") })));

            case "find_files":
            {
                Looked(c, "Looked for files");
                var x = new JsonObject { ["q"] = S("query"), ["limit"] = a.Int("limit") ?? 30 };
                if (a["folder"] != null) x["scope"] = S("folder");
                return Yes(new D { ["files"] = ConnectorShape.L(G(Op(c, "search", x), "hits")).Select(ConnectorShape.File).ToList() });
            }
            case "list_folder":
            {
                Looked(c, "Looked in folders");
                if (S("path").StartsWith("::") || S("path") is "\\" or "/") return No("Give the folder's full path, or ~ for home.");
                var d = Op(c, "list", new() { ["path"] = S("path") }); var e = ConnectorShape.L(G(d, "entries"));
                return Yes(new D { ["folder"] = G(d, "path"), ["items"] = e.Take(300).Select(ConnectorShape.File).ToList(), ["more"] = Math.Max(0, e.Count - 300) });
            }
            case "read_file": return Read(c, S("path"), a.Long("offset") ?? 0);

            case "quit_app":
            {
                Monitor.Shared.Fresh();
                var x = ConnectorShape.Pick(S("app"), ConnectorShape.L(G(Op(c, "apps"), "apps"))); var force = a.Bool("force") ?? false;
                var name = P(G(x, "name")?.ToString(), 80); var id = G(x, "id")?.ToString(); var mem = ConnectorShape.Mem(G(x, "memory")); var n = (int)ConnectorShape.Num(G(x, "processes"));
                if (G(x, "system") is true) return No($"{name} is part of the system, or belongs to another account, so Triage won't quit it.");
                return Change(c, "apps", force ? "force quit an app" : "quit an app", force ? $"Force quit {name} (using {mem}). Unsaved work in it is lost." : $"Quit {name} (using {mem}{(n > 1 ? $", {n} processes" : "")})", left,
                    () => Did(c, "quitApp", new() { ["id"] = id, ["force"] = force }, _ => new D { ["done"] = true, ["note"] = force ? $"{name} was ended." : $"{name} was asked to quit. It may stop to ask about unsaved work." }), force);
            }
            case "end_process":
            {
                var pid = a.Int("pid") ?? 0; var force = a.Bool("force") ?? false;
                if (Look(pid) is not { } was) return No($"Process {pid} isn't running.");
                return Change(c, "apps", force ? "force end a process" : "end a process", $"{(force ? "Force end" : "End")} {P(was.Name, 80)}, process {pid}. Unsaved work in it may be lost.", left,
                    // numbers get used again: make sure it's still the one that was approved
                    () => Look(pid) != was ? No("That process already ended.") : Did(c, "endProcess", new() { ["pid"] = pid, ["force"] = force }), force);
            }
            case "container": case "stop_server":
            {
                var d = Op(c, "toolPorts");
                if (t.Name == "container")
                {
                    var all = ConnectorShape.L(G(d, "containers")); var act = S("action");
                    if (G(d, "docker") is not true) return No("Docker isn't on this PC, or Triage can't find it.");
                    if (all.FirstOrDefault(x => G(x, "name")?.ToString() == S("name")) is not { } x) return No($"No container called {P(S("name"), 80)}. There {(all.Count == 0 ? "aren't any" : "are: " + string.Join(", ", all.Take(40).Select(y => G(y, "name"))))}.");
                    return Change(c, "servers", $"{act} a container", $"{char.ToUpperInvariant(act[0])}{act[1..]} the container {P(S("name"), 80)} ({P(G(x, "image")?.ToString(), 80)})", left,
                        () => Did(c, "docker", new() { ["id"] = G(x, "id")?.ToString(), ["verb"] = act }, _ => new D { ["done"] = true, ["note"] = $"Asked Docker to {act} it. Look with servers in a few seconds to see how it went." }));
                }
                var port = a.Int("port") ?? 0;
                if (ConnectorShape.L(G(d, "listeners")).FirstOrDefault(y => (int)ConnectorShape.Num(G(y, "port")) == port) is not { } l || (int)ConnectorShape.Num(G(l, "pid")) is var pid && Look(pid) is not { } was) return No($"Nothing that Triage can see is listening on port {port}.");
                return Change(c, "servers", "stop a server", $"Stop {P(G(l, "app")?.ToString() ?? was.Name, 80)} on port {port} (process {pid})", left,
                    () => Look(pid) != was ? No("That server already stopped.") : Did(c, "portKill", new() { ["pid"] = pid }));
            }

            case "clear_space":
            {
                var ids = a.Strs("ids").Distinct().ToList(); var found = Cleaner.Targets().Where(x => ids.Contains(x.Id) && x.Id != "trash").Select(Cleaner.Measure).ToList();
                if (found.Count != ids.Count) return No("Only ids from storage can be cleared, and the Recycle Bin itself is the person's to empty.");
                var paths = found.SelectMany(Cleaner.Resolve).Select(x => x.Path).ToList();
                if (paths.Count == 0) return No("There's nothing in those right now.");
                return Change(c, "tidy", "clear space", "Clear:\n" + string.Join("\n", found.Select(x => $"{x.Title}, {ConnectorShape.Size(x.Size)}, {(x.Safe ? "deleted for good" : "to the Recycle Bin")}: {x.Detail}")), left,
                    () => Did(c, "clean", new() { ["paths"] = Arr(paths) }, r => new D { ["moved"] = G(r, "moved"), ["size"] = ConnectorShape.Size(G(r, "freed")), ["couldnt_move"] = (G(r, "failed") as System.Collections.ICollection)?.Count ?? 0 }));
            }
            case "move_to_trash":
            {
                var paths = a.Strs("paths");
                if (Cant(paths) is { } bad) return No(bad);
                return Change(c, "tidy", paths.Count == 1 ? "move something to the Recycle Bin" : $"move {paths.Count} things to the Recycle Bin", "Move to the Recycle Bin:\n" + Shown(paths), left,
                    () => Did(c, "trash", new() { ["paths"] = Arr(paths) }, r => new D { ["moved"] = G(r, "trashed"), ["couldnt_move"] = G(r, "failed") }));
            }
            case "move_files":
            {
                var paths = a.Strs("paths"); var to = S("to");
                if (Cant(paths) is { } bad) return No(bad);
                if (!Path.IsPathFullyQualified(to) || !RemoteApi.WritableDir(to)) return No($"Triage can't put things in {P(to)}. It has to be a folder that exists, inside this person's own folders.");
                return Change(c, "tidy", paths.Count == 1 ? "move a file" : $"move {paths.Count} files", $"Move into {P(Platform.Tilde(to), 400)}:\n" + Shown(paths), left,
                    () => Did(c, "move", new() { ["paths"] = Arr(paths), ["dir"] = to }, r => new D { ["moved_to"] = G(r, "done"), ["couldnt_move"] = G(r, "failed") }));
            }
            case "rename_file":
            {
                if (Cant(new() { S("path") }) is { } bad) return No(bad);
                if (RemoteApi.CleanName(S("name")) is not { } name || P(name, 255) != name) return No("That name can't be used.");
                return Change(c, "tidy", "rename a file", $"Rename {P(Platform.Tilde(S("path")), 400)} to {name}", left, () => Did(c, "rename", new() { ["path"] = S("path"), ["name"] = name }, r => new D { ["path"] = G((D)G(r, "entry")!, "path") }));
            }
            case "make_folder":
            {
                if (!Path.IsPathFullyQualified(S("in")) || !RemoteApi.WritableDir(S("in")) || RemoteApi.CleanName(S("name")) is not { } name || P(name, 255) != name) return No("Triage can't make that folder there.");
                return Change(c, "tidy", "make a folder", $"Make the folder {name} in {P(Platform.Tilde(S("in")), 400)}", left, () => Did(c, "mkdir", new() { ["dir"] = S("in"), ["name"] = name }, r => new D { ["path"] = G((D)G(r, "entry")!, "path") }));
            }

            case "control_computer":
            {
                var act = S("action"); var v = a.Int("value");
                if (act == "volume" && v == null) return No("volume needs `value`, 0 to 100.");
                var (op, x, words) = act switch
                {
                    "volume" => ("soundSet", new JsonObject { ["master"] = (v ?? 0) / 100.0 }, $"Set the volume to {v}%"),
                    "mute" or "unmute" => ("soundSet", new() { ["muted"] = act == "mute" }, act == "mute" ? "Mute this PC" : "Unmute this PC"),
                    "keep_awake" or "allow_sleep" => ("keepAwake", new() { ["on"] = act == "keep_awake" }, act == "keep_awake" ? "Keep this PC awake" : "Let this PC sleep again"),
                    "screen_off" => ("sleepDisplay", new(), "Turn the screen off"),
                    _ => ("sleepMac", new(), "Put this PC to sleep"),
                };
                return Change(c, "computer", char.ToLowerInvariant(words[0]) + words[1..], words, left, () =>
                {
                    if (op == "soundSet") RemoteServer.Shared.Record(c.Name, words);
                    return Did(c, op, (JsonObject)x.DeepClone());
                });
            }

            case "notify_phone":
            {
                var send = Notify(S("message"), a["title"] == null ? null : S("title"), c.Name);
                if (!send.Wait(TimeSpan.FromSeconds(35))) return No("It took too long to send.");
                return send.Result.Bool("ok") == true ? Yes(new D { ["sent"] = true, ["note"] = send.Result.Str("note") ?? "Sent" }) : No(send.Result.Str("error") ?? "Not sent");
            }
            case "ask_person":
            {
                var q = S("question").Trim(); if (q.Length > 1000) q = q[..1000];
                var options = a.Strs("options").Select(x => P(x, 80)).ToList();
                if (q.Length == 0 || options.Count < 2 || options.Contains("") || options.Distinct().Count() != options.Count) return No("Give a question and 2 to 6 different answers.");
                var ask = new Ask(Ask.NewId("choice", q, false), c.Name, "choice", $"{c.Name} has a question", q, "", new() { new AskChoice(q, false, options) }, false, false, Session_);
                return Start(c, "phone", ask, left, r => r.Str("answer") == "choose" && (r["answers"] as JsonObject).Str(q) is { Length: > 0 } said ? Yes(new D { ["answer"] = P(said, 1000) }) : null);
            }
            default: return No("Triage can't do that yet");
        }
    }

    /// A process, and when it began: its number alone can be handed to another one.
    sealed record Proc(string Name, long Began);
    static Proc? Look(int pid)
    {
        try { using var p = System.Diagnostics.Process.GetProcessById(pid); long at = 0; try { at = p.StartTime.Ticks; } catch { } return new Proc(p.ProcessName, at); } catch { return null; }
    }
    static string Shown(IEnumerable<string> paths) => string.Join("\n", paths.Select(p => ConnectorStore.Plain(Platform.Tilde(p), 600)));
    static string? Cant(List<string> paths)
    {
        if (paths.Count == 0) return "Which files?";
        foreach (var f in paths)
        {
            if (!Path.IsPathFullyQualified(f) || !File.Exists(f) && !Directory.Exists(f)) return $"{ConnectorStore.Plain(f)} isn't there. Give full paths, as find_files shows them.";
            if (!RemoteApi.Trashable(f)) return $"{ConnectorStore.Plain(f)} is a protected place, so Triage leaves it alone.";
        }
        return null;
    }

    static D Read(ConnectorClient c, string raw, long offset)
    {
        var path = RemoteApi.Expand(raw) ?? "";
        if (!Path.IsPathFullyQualified(path) || path.StartsWith(@"\\") || !ConnectorFiles.Inside(path, c.Folders))
            return No($"That isn't in a folder {c.Name} can read. The person picked: {string.Join(", ", c.Folders.Select(Platform.Tilde))}. They can add one in Triage › Settings › AI.");
        var real = ConnectorFiles.Real(path);
        if (ConnectorFiles.Secret(path) || ConnectorFiles.Secret(real) || !RemoteApi.Viewable(real)) return No("Triage never opens keys, passwords, or hidden files for an AI app, whatever folder they're in.");
        if (!File.Exists(real)) return No("That file can't be read. Folders and apps can't be opened this way.");
        try
        {
            using var f = new FileStream(real, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            if (offset > f.Length) return No($"The file is only {f.Length} bytes long.");
            f.Seek(offset, SeekOrigin.Begin);
            var b = new byte[ConnectorFiles.Part]; var n = f.ReadAtLeast(b, b.Length, false);
            if (ConnectorFiles.Text(b.AsSpan(0, n)) is not { } t) return No("That isn't a plain text file, so Triage can't read it out.");
            if (offset == 0) RemoteServer.Shared.Record(c.Name, "Read " + Platform.Tilde(real));
            var o = new D { ["path"] = real, ["size"] = f.Length, ["text"] = t.Text };
            if (offset + t.Used < f.Length && t.Used > 0) o["next_offset"] = offset + t.Used;
            return Yes(o);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return No("That file can't be read right now."); }
    }
}
