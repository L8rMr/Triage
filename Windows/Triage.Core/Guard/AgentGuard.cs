using System.IO.Pipes;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Triage.Remote;

namespace Triage.Guard;

// Agent Guard at work. The agents run `triage guard` before each action (their own hooks). It reads what's about to happen,
// checks your rules, and either says nothing (go on, and ask as you usually would), says no, or asks you: on this PC, and on
// your phone once you're away. It's a seat belt, not a wall: an agent that means harm could find another way, and one
// that's only wrong is stopped. The Mac has the same (Sources/Triage/Guard.swift).

/// What `triage guard` prints, in each agent's own words. Pure.
public static class GuardSay
{
    public static readonly (string Id, string Name)[] Agents = { ("claude", "Claude Code"), ("codex", "Codex"), ("cursor", "Cursor"), ("gemini", "Gemini CLI") };
    public static string Name(string id) => Agents.FirstOrDefault(a => a.Id == id).Name ?? "Claude Code";

    /// Nothing to say against it. Never "allow": that would skip the agent's own questions.
    public static string? Go(string from) => from is "Cursor" or "Gemini CLI" ? "{}" : null;
    public static string No(string from, string why) => (from switch
    {
        "Cursor" => new JsonObject { ["permission"] = "deny", ["user_message"] = "Stopped by Triage: " + why.Split(". ")[0] + ".", ["agent_message"] = why },
        "Gemini CLI" => new JsonObject { ["decision"] = "deny", ["reason"] = why },
        _ => new JsonObject { ["hookSpecificOutput"] = new JsonObject { ["hookEventName"] = "PreToolUse", ["permissionDecision"] = "deny", ["permissionDecisionReason"] = why } },
    }).ToJsonString(ConnectorWire.Plain);

    public const int Longest = 8000;
    /// What you're shown: the action itself, then which rule it met, and where. Raw: the same words the agent's own question would have.
    public static (Ask Ask, string Raw)? Question(string from, JsonObject hook, GuardAct a, GuardVerdict v)
    {
        var h = (JsonObject)hook.DeepClone(); h["hook_event_name"] = "PermissionRequest"; h["tool_name"] ??= a.Tool; h["tool_input"] ??= new JsonObject { ["command"] = a.What };
        var raw = AskFormat.Read(from, h)?.Text ?? a.What; string text;
        if (a.Kind == "run") { if (a.What.Length > Longest) return null; text = a.What; }        // nobody should say yes to the half they can see
        else if (a.Kind == "write")
        {
            var names = string.Join("\n", a.Paths.Select(p => p.Path)); if (names.Length > 2000) names = names[..2000] + "…";
            var body = raw.StartsWith(a.What) && a.What.Length > 0 ? raw[a.What.Length..].Trim() : a.Tool == "apply_patch" ? raw : "";
            text = names + (body.Length == 0 ? "" : "\n\n" + (body.Length > 2500 ? body[..2500] + $"\n… and {body.Length - 2500:N0} more characters" : body));
        }
        else { var w = a.Kind == "tool" ? a.Tool + "\n" + a.What : a.What; text = w.Length > 3000 ? w[..3000] + $"\n… and {w.Length - 3000:N0} more characters" : w; }
        text = text.Trim() + $"\n\nYour rule: {v.Rule}"; var folder = a.Folder.Replace('\\', '/').TrimEnd('/').Split('/')[^1];
        return (new Ask(Ask.NewId("permission", text, false), from, "permission", $"{from} wants to {v.Why}", text, folder, new(), false, false, a.Session) { Guard = true }, raw);
    }
}

public sealed class AgentGuard
{
    public static readonly AgentGuard Shared = new();
    readonly object gate = new();
    readonly Dictionary<string, double> yes = new();        // what you said yes to, and when: the same thing again isn't a new question
    readonly Dictionary<string, double> once = new();       // …and the agent's own question about it, which that yes answers too
    public Func<GuardSet> Rules = () => GuardStore.Shared.Rules;
    public GuardLog Log = GuardLog.Shared;
    public const double Again = 600;

    static string Key(string from, string session, string raw) => $"{from}\n{session}\n{raw}";

    /// The agent's own question, straight after you said yes to the very same thing here. Good once, for a minute.
    public bool Answered(Ask ask)
    {
        if (ask.Kind != "permission" || ask.Cut) return false;
        lock (gate) return once.Remove(Key(ask.From, ask.Session, ask.Text), out var at) && Time.Now - at < 60;
    }

    /// {"say":"go"} or {"say":"no","why":"…"}. Everything is worked out again here: what `triage guard` thought isn't taken on trust.
    public async Task<JsonObject> Decide(string from, JsonObject hook, bool alone, CancellationToken gone)
    {
        JsonObject Go() => new() { ["say"] = "go" }; JsonObject No(string why) => new() { ["say"] = "no", ["why"] = why };
        var set = Rules(); if (!set.On || GuardRead.Hook(from, hook) is not { } a) return Go();
        var v = GuardRules.Decide(a, set);
        if (v.Level == "go") return Go();
        if (v.Level == "never") { Log.Add(a, "stopped", v.Rule); return No(GuardRules.Told(v, false)); }
        if (GuardSay.Question(from, hook, a, v) is not { } q) { Log.Add(a, "stopped", v.Rule); return No(TooLong); }
        var key = Key(from, a.Session, q.Raw);
        lock (gate) if (yes.TryGetValue(key, out var at) && Time.Now - at < Again) { once[key] = Time.Now; return Go(); }
        // a script with nobody watching isn't held up for an hour
        var got = await Asks.Shared.Hold(q.Ask, alone ? TimeSpan.FromMinutes(5) : TimeSpan.FromMinutes(55), gone);
        if (gone.IsCancellationRequested && got == null) { Log.Add(a, "gone", v.Rule); return No("Stopped"); }
        var said = (got?["answer"] as JsonValue)?.ToString() ?? ""; var words = ((got?["message"] as JsonValue)?.ToString() ?? "").Trim();
        if (said == "allow")
        {
            lock (gate) { foreach (var k in yes.Where(x => Time.Now - x.Value > Again).Select(x => x.Key).ToList()) yes.Remove(k); yes[key] = once[key] = Time.Now; }
            Log.Add(a, "approved", v.Rule); return Go();
        }
        Log.Add(a, said == "deny" ? "denied" : "nobody", v.Rule);
        return No(said == "deny" ? GuardRules.Told(v, true, words) : "Nobody answered in time, so it wasn't done. Carry on without it, or ask the person when they're back.");
    }
    public const string TooLong = "Triage asks the person before this kind of command, and it's too long for them to read. Split it into shorter commands, or write the long part to a file first, and try again.";
    public const string Closed = "Triage asks the person before this kind of thing, and it isn't running, so nobody could be asked. Don't do it another way. Tell them, and try again when Triage is open.";

    public static async Task Serve(Stream s, JsonObject g)
    {
        using var gone = new CancellationTokenSource();
        _ = Task.Run(async () => { try { while (await s.ReadAsync(new byte[16]) > 0) { } } catch { } try { gone.Cancel(); } catch { } });
        JsonObject r;
        try { r = g["hook"] is JsonObject h ? await Shared.Decide(g["from"]?.ToString() ?? "", h, g["alone"]?.ToString() == "true", gone.Token) : new() { ["say"] = "go" }; }
        catch (Exception e) { r = new() { ["say"] = "no", ["why"] = "Triage couldn't ask: " + e.Message }; }
        await s.WriteAsync(Encoding.UTF8.GetBytes(r.ToJsonString() + "\n")); await s.FlushAsync();
    }

    // MARK: `triage guard`, run by the agent

    /// Always exits 0: a problem of Triage's own never stops an agent's ordinary work. `launch` opens Triage.
    public static int Cli(string[] a, Func<string?> stdin, TextWriter output, string door, Action launch, string parent, Task? hungUp = null, GuardSet? rules = null, GuardLog? log = null)
    {
        var f = Array.IndexOf(a, "--from"); var from = GuardSay.Name(f >= 0 && f + 1 < a.Length ? a[f + 1] : "claude");
        void Print(string? t) { if (t != null) output.WriteLine(t); }
        try
        {
            if (JsonNode.Parse(stdin() ?? "") is not JsonObject hook || GuardRead.Hook(from, hook) is not { } act) { Print(GuardSay.Go(from)); return 0; }
            var set = rules ?? GuardStore.Reading().Rules; log ??= GuardLog.Shared;
            if (!set.On) { Print(GuardSay.Go(from)); return 0; }
            var v = GuardRules.Decide(act, set);
            // these two keep no record Triage could read later
            if (v.Level == "go") { if (from is "Cursor" or "Gemini CLI") log.Add(act, "", ""); Print(GuardSay.Go(from)); return 0; }
            if (v.Level == "never") { log.Add(act, "stopped", v.Rule); Print(GuardSay.No(from, GuardRules.Told(v, false))); return 0; }
            var alone = AskFormat.Unattended(from, Environment.GetEnvironmentVariable, parent);
            var r = Ask_(new JsonObject { ["guard"] = new JsonObject { ["from"] = from, ["alone"] = alone, ["hook"] = Trim(hook) } }, door, launch, hungUp);
            if (r == null) { log.Add(act, "nobody", v.Rule); Print(GuardSay.No(from, Closed)); return 0; }
            if (r["say"]?.ToString() == "go") { if (from is "Cursor" or "Gemini CLI") log.Add(act, "", ""); Print(GuardSay.Go(from)); }
            else Print(GuardSay.No(from, r["why"]?.ToString() is { Length: > 0 } w ? w : GuardRules.Told(v, false)));
        }
        catch { Print(GuardSay.Go(from)); }
        return 0;
    }

    /// A whole file's worth of text isn't needed to ask about it.
    static JsonObject Trim(JsonObject hook)
    {
        var h = (JsonObject)hook.DeepClone(); h.Remove("content");
        if (h["tool_input"] is JsonObject i) foreach (var (k, v) in i.ToList()) if (v is JsonValue x && x.TryGetValue<string>(out var s) && s.Length > 20_000) i[k] = s[..20_000];
        return h;
    }

    /// Asks the running Triage, opening it first when it isn't. null: it couldn't be reached, or it closed before an answer.
    static JsonObject? Ask_(JsonObject req, string door, Action launch, Task? hungUp)
    {
        using var stop = new CancellationTokenSource(); hungUp?.ContinueWith(_ => { try { stop.Cancel(); } catch { } });
        var until = DateTime.UtcNow.AddSeconds(25); var opened = false; NamedPipeClientStream? c = null;
        while (c == null)
        {
            try { c = Asks.Dial(door); }
            catch (UnauthorizedAccessException) { return null; }
            catch { if (stop.IsCancellationRequested || DateTime.UtcNow > until) return null; if (!opened) { opened = true; try { launch(); } catch { } } Thread.Sleep(400); }
        }
        using (c)
            try
            {
                c.Write(Encoding.UTF8.GetBytes(req.ToJsonString() + "\n")); c.Flush();
                var ms = new MemoryStream(); var buf = new byte[4096];
                while (true) { var n = c.ReadAsync(buf, stop.Token).AsTask().GetAwaiter().GetResult(); if (n <= 0) break; ms.Write(buf, 0, n); if (Array.IndexOf(buf, (byte)'\n', 0, n) >= 0) break; }
                return JsonNode.Parse(Encoding.UTF8.GetString(ms.ToArray())) as JsonObject;
            }
            catch { return null; }
    }

    // MARK: Watching, in the running Triage

    public Tripwire? Wire { get; private set; } Timer? timer; int busy; double projects;
    /// The PC's own notification, and the phone's. Set by the app.
    public Action<string, string> Tell = (_, _) => { };
    public event Action? Changed;

    /// After Triage's settings are read. Again after a change of plan or of the switch.
    public void Sync(bool unlocked)
    {
        var on = unlocked && GuardStore.Shared.Rules.On;
        GuardSetup.Apply(on ? GuardStore.Shared.Rules : null);
        if (on && timer == null)
        {
            Wire = new Tripwire(AiConnect.UserHome, Store.PathOf("guard-files.json"), GuardStore.SealKeyBytes(), By);
            Wire.Tell = c => Tell(Title(c), Words(c)); Wire.Changed += () => Changed?.Invoke(); Wire.Begin();
            if (Wire.Tampered) Tell("Agent Guard's list was changed", "Something other than Triage changed the list of files it watches, so it's starting again from how they are now. Look over your agents' settings.");
            AiConnect.Before = p => Wire?.Look(p); AiConnect.After = p => Wire?.Mine(p);
            timer = new Timer(_ => Beat(), null, TimeSpan.FromSeconds(2), TimeSpan.FromSeconds(5));
        }
        else if (!on && timer != null) { timer.Dispose(); timer = null; Wire = null; AiConnect.Before = AiConnect.After = _ => { }; }
        Changed?.Invoke();
    }
    void Beat()
    {
        if (Interlocked.Exchange(ref busy, 1) == 1) return;
        try
        {
            if (Wire is not { } w) return;
            if (Time.Now - projects > 60) { projects = Time.Now; w.Projects(GuardTrail.Runs(AiConnect.UserHome, Time.Now - 30 * 86400).Select(r => r.Folder).Concat(Log.Since(Time.Now - 30 * 86400).Select(e => e.Folder)).Distinct()); }
            w.Look();
        }
        catch { }
        finally { busy = 0; }
    }
    /// Which agent did it, if one's own record says so in the last few minutes.
    static string By(string path)
    {
        try
        {
            var name = Path.GetFileName(path); var since = Time.Now - 180;
            foreach (var r in GuardTrail.Runs(AiConnect.UserHome, since, 12)) if (GuardTrail.Acts(r).Any(a => a.At >= since && (a.Paths.Any(p => p.Change && p.Path.Replace('\\', '/').Equals(path.Replace('\\', '/'), StringComparison.OrdinalIgnoreCase)) || a.Kind == "run" && a.What.Contains(name)))) return r.From;
        }
        catch { }
        return "";
    }
    public static string Title(TripChange c) => c.Hidden ? $"Hidden text in {Name(c)}" : c.Project.Length > 0 ? $"{c.Project}: {c.Owner}'s settings changed" : c.Owner is "Your shell" or "Git" or "SSH" ? $"{(c.Owner == "Your shell" ? "Your shell's startup file" : $"{c.Owner}'s settings")} changed" : $"{c.Owner}'s settings changed";
    static string Name(TripChange c) => c.Path.Replace('\\', '/').Split('/')[^1];
    public static string Words(TripChange c)
    {
        var top = c.Added.OrderByDescending(a => a.Level == "high").FirstOrDefault(); var more = c.Added.Count + c.Removed.Count - 1; var by = c.By.Length > 0 ? $" {c.By} did it." : "";
        return (c.Hidden ? "It has letters nobody can see, which an agent still reads." : top != null ? top.Words.TrimEnd('.') + "." : "Taken out: " + c.Removed[0].TrimEnd('.') + ".") + (more > 0 && !c.Hidden ? $" And {more} more." : "") + by;
    }
}
