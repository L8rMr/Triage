using System.IO.Pipes;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage.Remote;

// Answering an AI agent from the phone.
//
// Claude Code and Codex run `triage ask` when they need a person (their own PermissionRequest and Stop hooks). It waits
// for the phone's answer and prints it in the form the agent expects. Printing nothing means "ask at the computer", and
// that is what happens whenever anything is off: Triage closed, no phone, no answer, someone back at the keyboard.
// Nothing here can approve by itself: only an answer from a phone with Full control, or a click on Approve in Triage's own
// window on this PC, turns into an "allow".

public sealed record AskChoice(string Question, bool Many, List<string> Options);

/// What the phone is shown. The agent's own request stays with the `triage ask` that's waiting.
public sealed record Ask(string Id, string From, string Kind, string Title, string Text, string Folder, List<AskChoice> Choices, bool Cut, bool Blocks,
    string Session = "",        // which of the agent's conversations: two can be open at once
    string About = "")          // the agent's own few words for what a command does ("" when it gave none)
{
    /// One of your own rules is asking (Agent Guard): shown on this PC straight away, and its words are Triage's.
    public bool Guard { get; init; }
    /// The whole request fits in a notification, so it can be approved from there. Anything longer has to be opened and
    /// read first: nobody should approve the half of a command they can see.
    public bool Short => Fits(Kind, Text, Cut);
    static bool Fits(string kind, string text, bool cut) => !cut && kind == "permission" && text.Length <= 160 && !text.Contains('\n');
    /// The kind is in the id, because an id is all that survives every way an alert can reach a phone: p can be approved
    /// from the notification, l has to be opened and read, c is a question to pick from, r takes a reply.
    public static string NewId(string kind, string text, bool cut) =>
        $"ask-{(kind == "choice" ? "c" : kind == "reply" ? "r" : Fits(kind, text, cut) ? "p" : "l")}-{Guid.NewGuid().ToString().ToUpperInvariant()}";
    /// One line for the notification. Never passes for the whole when it isn't.
    public string Line => Short ? Text : AiAlertText.Clip(Text, 200);

    public D Wire()
    {
        return new D
        {
            ["id"] = Id, ["from"] = From, ["kind"] = Kind, ["title"] = Title, ["text"] = Text, ["folder"] = Folder, ["cut"] = Cut, ["short"] = Short, ["about"] = About, ["connector"] = Session == Connector.Session_ || Guard, ["guard"] = Guard,
            ["choices"] = Choices.Select(c => (object?)new D { ["question"] = c.Question, ["many"] = c.Many, ["options"] = c.Options.Cast<object?>().ToList() }).ToList(),
        };
    }

    public JsonObject Json() => (JsonObject)JsonNode.Parse(JsonSerializer.Serialize(this))!;
    public static Ask? From_(JsonNode? n) 
    {
        // only Triage itself can say a request's words are its own: one that comes in saying so is shown like any other
        try { return n.Deserialize<Ask>() is { } a ? a with { Session = a.Session == Connector.Session_ ? "" : a.Session, Guard = false } : null; } catch { return null; }
    }
}

static class AiAlertText
{
    public static string Clip(string s, int n)
    {
        var t = s.Trim().Replace("\r", " ").Replace("\n", " ");
        return t.Length > n ? t[..(n - 1)] + "…" : t;
    }
}

/// The agents' hook formats, in and out. Pure, so every case is tested.
public static class AskFormat
{
    public const int Most = 8000;

    static string S(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : "";

    /// null: not something to send to a phone.
    public static Ask? Read(string from, JsonObject hook, bool window = false)
    {
        // like Codex: held only when nobody's there, so its own prompt is never kept from someone at the desk
        var codex = from == "Codex" || window;
        var folder = Path.GetFileName(S(hook["cwd"]).TrimEnd('/', '\\'));
        var session = S(hook["session_id"]) is { Length: <= 80 } id ? id : "";
        if (S(hook["hook_event_name"]) == "Stop")
        {
            var said = S(hook["last_assistant_message"]).Trim();
            if (said.Length == 0) return null;
            { var t = Clip(said, out var cut); return new(Ask.NewId("reply", t, cut), from, "reply", $"{from} is done", t, folder, new(), cut, true, session); }
        }
        if (S(hook["hook_event_name"]) != "PermissionRequest") return null;
        var tool = S(hook["tool_name"]);
        if (tool.Length == 0) return null;
        var input = hook["tool_input"] as JsonObject ?? new();
        if (tool == "AskUserQuestion")
        {
            var qs = (input["questions"] as JsonArray ?? new()).OfType<JsonObject>()
                .Select(q => new AskChoice(S(q["question"]), q["multiSelect"] is JsonValue m && m.TryGetValue<bool>(out var b) && b,
                    (q["options"] as JsonArray ?? new()).OfType<JsonObject>().Select(o => S(o["label"])).Where(l => l.Length > 0).ToList())).ToList();
            if (qs.Count == 0 || qs.Any(q => q.Question.Length == 0)) return null;
            var asked = Clip(string.Join("\n", qs.Select(q => q.Question)), out var c);
            return new(Ask.NewId("choice", asked, c), from, "choice", $"{from} has a question", asked, folder, qs, c, codex, session);
        }
        // what it wants, in full: a command, a file and what goes in it, a plan, or the raw request for anything else
        string title, text;
        if (S(input["command"]) is { Length: > 0 } cmd) { title = $"{from} wants to run"; text = cmd; }
        else if (S(input["plan"]) is { Length: > 0 } plan) { title = $"{from} has a plan"; text = plan; }
        else if (S(input["file_path"]) is { Length: > 0 } file)
        {
            title = $"{from} wants to change a file";
            var body = S(input["content"]) is { Length: > 0 } w ? w : S(input["new_string"]);
            text = body.Length > 0 ? file + "\n\n" + body : file;
            if (tool == "Read") title = $"{from} wants to read a file";
        }
        else if (S(input["url"]) is { Length: > 0 } url) { title = $"{from} wants to open"; text = url; }
        else { title = $"{from} wants to use {tool}"; text = input.Count == 0 ? tool : input.ToJsonString(); }
        var full = Clip(text, out var k);
        return new(Ask.NewId("permission", full, k), from, "permission", title, full, folder, new(), k, codex, session,
            S(input["command"]).Length > 0 ? AiAlertText.Clip(S(input["description"]), 120) : "");
    }

    static string Clip(string s, out bool cut) { s = s.Trim(); cut = s.Length > Most; return cut ? s[..Most] : s; }

    /// What to print for the agent. null (print nothing) unless the answer is one it was asked for.
    public static string? Write(Ask ask, JsonObject hook, JsonObject answer)
    {
        var what = S(answer["answer"]); var said = S(answer["message"]).Trim();
        if (ask.Kind == "reply") return what == "reply" && said.Length > 0 ? new JsonObject { ["decision"] = "block", ["reason"] = said }.ToJsonString() : null;
        JsonObject d;
        var where = S(answer["at"]) == "pc" ? "Denied in Triage" : "Denied from the phone";
        if (what == "deny") d = new() { ["behavior"] = "deny", ["message"] = said.Length > 0 ? where + ": " + said : where };
        else if (what == "allow" && ask.Kind == "permission" && !ask.Cut)      // cut: nobody could have read all of it
        {
            d = new() { ["behavior"] = "allow" };
            // Claude Code wants a plan handed back with its approval
            if (S(hook["tool_name"]) == "ExitPlanMode" && hook["tool_input"] is JsonObject p) d["updatedInput"] = p.DeepClone();
        }
        else if (what == "choose" && ask.Kind == "choice" && answer["answers"] is JsonObject picked && hook["tool_input"] is JsonObject q)
        {
            var a = new JsonObject();
            foreach (var c in ask.Choices)
            {
                var v = S(picked[c.Question]).Trim();
                if (v.Length == 0) return null;      // half an answer isn't one
                a[c.Question] = v;
            }
            var back = (JsonObject)q.DeepClone(); back["answers"] = a;
            d = new() { ["behavior"] = "allow", ["updatedInput"] = back };
        }
        else return null;
        return new JsonObject { ["hookSpecificOutput"] = new JsonObject { ["hookEventName"] = "PermissionRequest", ["decision"] = d } }.ToJsonString();
    }

    /// Claude Code inside the Claude desktop app, VS Code, or another editor: started by a program, but with a person looking.
    public static bool InWindow(string from, Func<string, string?> env) =>
        from != "Codex" && env("CLAUDE_CODE_ENTRYPOINT") is { } e && (e.StartsWith("claude-desktop") || e is "claude-vscode" or "claude-jetbrains");

    /// Scripts and scheduled runs have nobody to ask and must never be held up.
    public static bool Unattended(string from, Func<string, string?> env, string parent)
    {
        if (from == "Codex") return System.Text.RegularExpressions.Regex.IsMatch(parent, @"(^|\s)(exec|e|review)(\s|$)");
        if (InWindow(from, env)) return false;
        if (env("CLAUDE_CODE_SESSION_ATTENDED") is { Length: > 0 } a) return a == "0";
        return env("CLAUDE_CODE_ENTRYPOINT") is { Length: > 0 } e && e != "cli";
    }

    /// Claude Code doesn't tell a waiting hook that you answered at the computer, but it writes the outcome to the
    /// session's log: true once the request that was open when we started has one.
    public static bool Settled(IEnumerable<string> log, JsonObject hook)
    {
        var tool = S(hook["tool_name"]); var input = hook["tool_input"]?.ToJsonString();
        var open = new HashSet<string>(); var seen = false;
        foreach (var line in log)
        {
            if (!line.Contains("tool_use") && !line.Contains("tool_result")) continue;
            JsonArray? c = null;
            try { c = (JsonNode.Parse(line)?["message"] as JsonObject)?["content"] as JsonArray; } catch { }
            foreach (var x in c?.OfType<JsonObject>() ?? Enumerable.Empty<JsonObject>())
            {
                if (S(x["type"]) == "tool_use" && S(x["name"]) == tool && x["input"]?.ToJsonString() == input) { open.Add(S(x["id"])); seen = true; }
                if (S(x["type"]) == "tool_result") open.Remove(S(x["tool_use_id"]));
            }
        }
        return seen && open.Count == 0;
    }
}

/// What a request would do, in plain words, from the command itself: never a promise that it's safe. iPhone and Android say the same.
public static class AskWords
{
    public const string Unknown = "Triage can't tell what this does.";
    static readonly (string, string)[] Rules =
    {
        (@"\brm\s|\brmdir\b|\bdel\s|\berase\s|remove-item|git\s+clean|reset\s+--hard|drop\s+(table|database)|\btruncate\b|\bmkfs|\bdd\s+if=|\s-delete\b|\bshred\b|\bunlink\b", "It can delete things."),
        (@"\bsudo\b|\brunas\b|\bchmod\b|\bchown\b|\blaunchctl\b|\bcrontab\b|\breg\s+add\b|\bdefaults\s+write\b|\bschtasks\b|set-executionpolicy", "It can change how the computer is set up."),
        (@"\.env\b|id_rsa|\.ssh\b|credential|keychain|password|secret|\btoken\b|\.pem\b|\.p8\b", "It touches passwords or keys."),
        (@"git\s+push|npm\s+publish|\bgh\s+(pr|release|repo|api)\b|deploy|\bvercel\b|\bnetlify\b|\bscp\b|\brsync\b|\baws\s|\bgcloud\s|docker\s+push|\bkubectl\b|terraform\s+apply", "It sends work online."),
        (@"\bnpm\s+(i|install|ci|add)\b|\bnpx\s|\b(yarn|pnpm|bun)\s+(add|install)\b|\bpip3?\s+install|\bbrew\s+install|\bapt(-get)?\s+install|\bwinget\s+install|\bchoco\s+install|\bcargo\s+install|\|\s*(ba|z)?sh\b", "It installs software from the internet."),
        (@"\bkill(all)?\s|\bpkill\b|\btaskkill\b|stop-process|\bshutdown\b|\breboot\b", "It can close running programs."),
        (@"\bcurl\b|\bwget\b|invoke-webrequest|\bssh\s", "It talks to the internet."),
        (@"\bgit\s+(commit|add|merge|rebase|checkout|switch|stash|pull|push)\b", "It changes the project's saved history."),
        (@"\b(npm|yarn|pnpm|bun)\s+(run\b|test\b|start\b|build\b)|\bmake\b|\bpytest\b|\b(cargo|swift|go|dotnet)\s+(build|test|run)\b|\bgradlew?\b|\bxcodebuild\b", "It runs the project's own scripts."),
    };

    public static List<string> Notes(string title, string text)
    {
        var name = text.Split('\n')[0].Split('/', '\\')[^1];
        if (title.EndsWith("wants to change a file")) return new() { $"It changes one file: {name}." };
        if (title.EndsWith("wants to read a file")) return new() { $"It reads one file, {name}, and changes nothing." };
        if (title.EndsWith("wants to open")) return new() { "It opens a web address." };
        if (title.EndsWith("has a plan")) return new() { "It's a plan. Approve it, and the agent starts." };
        if (!title.EndsWith("wants to run")) return new() { Unknown };
        var t = text.ToLowerInvariant();
        var o = Rules.Where(r => System.Text.RegularExpressions.Regex.IsMatch(t, r.Item1)).Select(r => r.Item2).ToList();
        if (o.Count == 0) return new() { OnlyReads(t) ? "It only reads. Nothing changes." : Unknown };
        if (o.Count > 1) o.Remove("It talks to the internet.");       // the others say more
        return o;
    }

    /// Every part is a command that can't change anything, with nothing that writes, or runs something else, tucked inside.
    static bool OnlyReads(string t)
    {
        if (new[] { ">", "$(", "`", "<(", "-exec", "-ok", "-fprint", "-fls", "--output", " -o", "--pre", "ext-diff" }.Any(t.Contains)) return false;
        var looks = new HashSet<string> { "ls", "pwd", "cat", "head", "tail", "wc", "grep", "find", "which", "whoami", "echo", "dir", "type" };
        var parts = t.Split('\n', ';', '|', '&').Select(p => p.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)).Where(p => p.Length > 0).ToList();
        return parts.Count > 0 && parts.All(p => looks.Contains(p[0]) || p[0] == "git" && p.Length > 1 && p[1] is "status" or "log" or "diff" or "show");
    }
}

/// An agent stopped for you while you were still at the PC, or had only just left. It isn't on your phone, but it isn't
/// forgotten either: if you don't touch the PC again, your phone hears once you've really been away. The agent does
/// nothing for this. Pure: the clock and the keyboard come in from outside, so every case is tested. Mac: the same.
public sealed class AskLater
{
    public sealed record Entry(string Key, string From, string Session, string Title, string Message, double At, double Grace, bool Hook);
    readonly List<Entry> list = new(); readonly Dictionary<string, double> sent = new();
    public const double Keep = 60 * 60;
    public int Count { get { lock (list) return list.Count; } }

    /// From a hook that knows what it's about. The newest from the same conversation is the one that counts.
    public void Add(Ask a, double now, string machine)
    {
        var done = a.Kind == "reply";
        // using the PC right after a question means you saw it; a finished job is still news if you leave half a minute later
        var e = new Entry($"{a.From}|{(a.Session.Length > 0 ? a.Session : a.Folder)}", a.From, a.Session, a.Title, done ? a.Line : $"Waiting at the {machine}: {a.Line}", now, done ? 30 : 3, true);
        lock (list) { list.RemoveAll(x => x.Key == e.Key || (x.From == e.From && !x.Hook)); list.Add(e); }
    }

    /// From a tool's own "I've stopped", which says less: only when nothing better is there.
    public void Add(string from, string title, string message, double now)
    {
        lock (list) { if (list.Any(x => x.From == from && x.Hook)) return; list.RemoveAll(x => x.From == from); list.Add(new(from, from, "", title, message, now, 3, false)); }
    }

    /// What to send now. `idle`: seconds since the PC was last touched. `holding`: already asking through the phone (agent, conversation).
    public List<Entry> Due(double now, double idle, double away, Func<string, string, bool> holding)
    {
        lock (list)
        {
            list.RemoveAll(e => now - e.At > Keep || now - idle > e.At + e.Grace || holding(e.From, e.Session));
            if (idle < away) return new();
            var due = list.ToList(); list.Clear(); foreach (var e in due) sent[e.From] = now; return due;
        }
    }

    /// Claude Code says "waiting for you" a minute after it's done, too: once is enough until you've touched the PC.
    public bool Told(string from, double now, double idle) { lock (list) return sent.TryGetValue(from, out var t) && now >= t && now - idle <= t; }
}

/// Everything waiting for an answer on this PC.
public sealed class Asks
{
    public static readonly Asks Shared = new();

    // what the rest of Triage tells it (the tests put their own in)
    public Func<bool> On = () => false;
    public Func<double?> Idle = () => null;
    public Func<double> AwaySeconds = () => 120;
    /// Sends it to the phones. False when there's no phone that could answer.
    public Func<Ask, Task<bool>> Tell = _ => Task.FromResult(false);
    /// It's settled: phones take it down.
    public Action<string> Gone = _ => { };
    /// Nobody could be asked through the phone just now; it may still want telling later.
    public Action<Ask> Missed = _ => { };
    /// Sends an ordinary alert, no buttons.
    public Func<AskLater.Entry, Task> Plain = _ => Task.CompletedTask;
    public TimeSpan Longest = TimeSpan.FromMinutes(55);
    public TimeSpan Beat = TimeSpan.FromMilliseconds(400);

    sealed class Waiting { public required Ask Ask; public readonly double At = Time.Now; public readonly TaskCompletionSource<JsonObject?> Done = new(TaskCreationOptions.RunContinuationsAsynchronously); public volatile bool Told; }
    readonly Dictionary<string, Waiting> open = new();

    public List<Ask> Pending { get { lock (open) return open.Values.Where(w => w.Told).Select(w => w.Ask).ToList(); } }

    /// This agent has a question open here, on the phone already or about to be. With a conversation, only that one's: a
    /// question waiting in one window mustn't swallow what another has to say.
    public bool Holding(string from, string session = "")
    {
        lock (open) return open.Values.Any(w => w.Ask.From == from && !w.Done.Task.IsCompleted && (session == "" || w.Ask.Session == "" || w.Ask.Session == session));
    }

    bool Away => Idle() is not double i || i >= AwaySeconds();

    /// Waits for the phone. null: ask at the computer. `gone` is the agent hanging up (answered there, or Escape).
    public async Task<JsonObject?> Wait(Ask ask, CancellationToken gone)
    {
        if (!On()) { Missed(ask); return null; }
        // Codex shows nothing while it waits for us, and a finished turn looks busy: only hold those when nobody's there
        if (ask.Blocks && !Away) { Missed(ask); return null; }
        var w = new Waiting { Ask = ask };
        lock (open) { if (open.Count >= 20) return null; open[ask.Id] = w; }
        try
        {
            var until = DateTime.UtcNow + Longest;
            while (!gone.IsCancellationRequested && DateTime.UtcNow < until && !w.Done.Task.IsCompleted)
            {
                if (!On()) return null;
                // back at the keyboard: hand it straight back
                if (ask.Blocks && Idle() is double i && i < 3) return null;
                if (!w.Told && Away) { w.Told = true; if (!await Tell(ask)) { Missed(ask); return null; } }
                await Task.WhenAny(w.Done.Task, Task.Delay(Beat, gone));
            }
            return w.Done.Task.IsCompletedSuccessfully ? w.Done.Task.Result : null;
        }
        finally
        {
            lock (open) open.Remove(ask.Id);
            w.Done.TrySetResult(null);
            if (w.Told) Gone(ask.Id);
        }
    }

    /// Shows it on this PC, and takes it down again.
    public Action<Ask> Show = _ => { }; public Action<string> Hide = _ => { };
    /// Every question from the connector still open, for Alerts on this PC.
    public List<Ask> Here { get { lock (open) return open.Values.Where(w => w.Told || w.Ask.Guard || w.Ask.Session == Connector.Session_).Select(w => w.Ask).ToList(); } }

    /// For the connector, whose apps show nothing of their own: on this PC straight away, and on the phone as well once
    /// you're away. null: nobody answered in time.
    public async Task<JsonObject?> Hold(Ask ask, TimeSpan most, CancellationToken gone = default)
    {
        var w = new Waiting { Ask = ask };
        lock (open) { if (open.Count >= 20) return null; open[ask.Id] = w; }
        Show(ask);
        try
        {
            var until = DateTime.UtcNow + most; var next = DateTime.UtcNow;
            while (DateTime.UtcNow < until && !w.Done.Task.IsCompleted && !gone.IsCancellationRequested)
            {
                if (!w.Told && DateTime.UtcNow >= next && On() && Away)
                {
                    w.Told = true;
                    // no phone could be reached, or it's quiet hours: it's still here on the PC, and worth another try in a minute
                    if (!await Tell(ask)) { w.Told = false; next = DateTime.UtcNow.AddMinutes(1); }
                }
                await Task.WhenAny(w.Done.Task, Task.Delay(Beat));
            }
            return w.Done.Task.IsCompletedSuccessfully ? w.Done.Task.Result : null;
        }
        finally
        {
            lock (open) open.Remove(ask.Id);
            w.Done.TrySetResult(null);
            Hide(ask.Id);
            if (w.Told) Gone(ask.Id);
        }
    }

    /// The answer, from a phone or from Triage's own window here. The first one counts; a second, or one that's too late, is told so.
    public Ask Answer(string id, JsonObject answer)
    {
        Waiting? w;
        lock (open) open.TryGetValue(id, out w);
        if (w == null || !w.Done.TrySetResult(answer)) throw new RemoteError("That was already answered, or the agent moved on. Nothing was changed.");
        Tally.Answered(answer.Str("answer") ?? "", Time.Now - w.At);
        return w.Ask;
    }

    // MARK: The door: the one `triage notify` uses, open to this Windows user only

    public static string Door = "";

    /// Holds the line open until the phone answers. The agent hanging up closes it.
    public static async Task Serve(Stream s, Ask ask)
    {
        using var gone = new CancellationTokenSource();
        _ = Task.Run(async () => { try { while (await s.ReadAsync(new byte[16]) > 0) { } } catch { } try { gone.Cancel(); } catch { } });
        JsonObject? got = null;
        // you said yes to exactly this a moment ago, on the guard's own card: once is enough
        if (Triage.Guard.AgentGuard.Shared.Answered(ask)) got = new() { ["answer"] = "allow", ["at"] = "pc" };
        else try { got = await Shared.Wait(ask, gone.Token); } catch (OperationCanceledException) { }
        await s.WriteAsync(Encoding.UTF8.GetBytes(new JsonObject { ["answer"] = got?.DeepClone() }.ToJsonString() + "\n"));
        await s.FlushAsync();
    }

    /// Connects to the running Triage, and only to one this same Windows user started (no impostor listening in). Windows'
    /// own check (CurrentUserOnly) says no when one side runs as administrator or under Git Bash, which change whose name
    /// goes on things, so this looks for the person themselves.
    public static NamedPipeClientStream Dial(string door)
    {
        var win = OperatingSystem.IsWindows();
        var c = new NamedPipeClientStream(".", door, PipeDirection.InOut, PipeOptions.Asynchronous | (win ? 0 : PipeOptions.CurrentUserOnly));
        try
        {
            c.Connect(800);
            if (win && OperatingSystem.IsWindows())
            {
                using var me = System.Security.Principal.WindowsIdentity.GetCurrent();
                var owner = c.GetAccessControl().GetOwner(typeof(System.Security.Principal.SecurityIdentifier));
                if (owner == null || !owner.Equals(me.User)) throw new UnauthorizedAccessException("Something else is answering there");
            }
            return c;
        }
        catch { c.Dispose(); throw; }
    }

    /// For `triage ask`: the same door, waiting as long as it takes. null when Triage isn't there or `stop` says so.
    static JsonObject? AskAndWait(JsonObject req, CancellationToken stop)
    {
        try
        {
            using var c = Dial(Door);
            c.Write(Encoding.UTF8.GetBytes(req.ToJsonString() + "\n"));
            c.Flush();
            var ms = new MemoryStream(); var buf = new byte[4096];
            while (true)
            {
                var n = c.ReadAsync(buf, stop).AsTask().GetAwaiter().GetResult();
                if (n <= 0) break;
                ms.Write(buf, 0, n);
                if (Array.IndexOf(buf, (byte)'\n', 0, n) >= 0) break;
            }
            return JsonNode.Parse(Encoding.UTF8.GetString(ms.ToArray())) as JsonObject;
        }
        catch { return null; }
    }

    // MARK: `triage ask`, run by the agent

    /// Always exits 0 with either a real answer or nothing: a problem here must never block or approve anything.
    /// `hungUp` ends when whatever is waiting for the answer is gone (Windows: the shells in between can be ended without us).
    public static int Cli(string[] a, Func<string?> stdin, TextWriter output, string parent, Task? hungUp = null)
    {
        try
        {
            var f = Array.IndexOf(a, "--from"); var from = f >= 0 && f + 1 < a.Length ? a[f + 1] : "Claude Code";
            from = from switch { "claude" => "Claude Code", "codex" => "Codex", _ => from };
            if (JsonNode.Parse(stdin() ?? "") is not JsonObject hook || AskFormat.Unattended(from, Environment.GetEnvironmentVariable, parent)) return 0;
            if (AskFormat.Read(from, hook, AskFormat.InWindow(from, Environment.GetEnvironmentVariable)) is not { } ask) return 0;
            using var stop = new CancellationTokenSource();
            hungUp?.ContinueWith(_ => { try { stop.Cancel(); } catch { } });
            var log = hook["transcript_path"]?.ToString();
            if (from != "Codex" && ask.Kind != "reply" && !string.IsNullOrEmpty(log)) _ = Task.Run(() => Watch(log, hook, stop));
            var r = AskAndWait(new JsonObject { ["ask"] = ask.Json() }, stop.Token);
            if (r?["answer"] is JsonObject got && AskFormat.Write(ask, hook, got) is { } text) output.WriteLine(text);
        }
        catch { }
        return 0;
    }

    static async Task Watch(string path, JsonObject hook, CancellationTokenSource stop)
    {
        long last = -1;
        while (!stop.IsCancellationRequested)
        {
            try
            {
                var n = new FileInfo(path).Length;
                if (n != last)
                {
                    last = n;
                    using var s = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                    s.Seek(Math.Max(0, n - 2_000_000), SeekOrigin.Begin);      // the open request is always near the end
                    var text = await new StreamReader(s).ReadToEndAsync();
                    if (AskFormat.Settled(text.Split('\n'), hook)) { stop.Cancel(); return; }
                }
            }
            catch { }
            await Task.Delay(500);
        }
    }
}
