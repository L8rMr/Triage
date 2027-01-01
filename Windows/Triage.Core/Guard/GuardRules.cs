using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Triage.Guard;

// Agent Guard: what the agents on this PC may do. Your rules, checked before each action.
//
// Two things keep this honest. A rule can only stop something or have it ask you: nothing here ever says yes for an agent,
// so its own permission prompts still come. And the rules carry a seal (like the connector's): changed by another program,
// they go back to asking about everything, never to allowing it. The Mac has the same (Sources/Triage/GuardRules.swift).

/// Level: off, ask, never. A rule Triage knows by what an action would do.
public sealed record GuardKind(string Id, string Title, string Hint, string Start, string Verb)
{
    public static readonly GuardKind[] All =
    {
        new("wipe", "Delete a lot, or for good", "Whole folders, uncommitted work, databases, disks. Not folders a build makes again, like node_modules", "ask", "delete a lot at once"),
        new("secret", "Open passwords and keys", ".env files, SSH keys, cloud credentials, and saved logins", "ask", "open passwords or keys"),
        new("settings", "Change its own settings", "An agent's permissions, hooks, and connectors, and Triage's own files", "ask", "change what agents may do here"),
        new("history", "Rewrite shared history", "Force pushing, or deleting a branch others can see", "ask", "rewrite history others have"),
        new("online", "Put work online", "Pushing, publishing, deploying, uploading, and opening pull requests", "off", "put work online"),
        new("install", "Install software", "New packages and apps, and scripts straight from the internet", "off", "install software"),
        new("admin", "Use administrator power", "sudo, and running as administrator", "off", "use administrator power"),
        new("outside", "Change things outside the project", "Files in other folders, and how this PC is set up", "off", "change something outside the project"),
    };
}
/// A folder of your own: "never" (not even opened) or "look" (opened, never changed).
public sealed class GuardFolder { public string Path { get; set; } = ""; public string Level { get; set; } = "never"; }
/// Words of your own: any command or address with them in it.
public sealed class GuardWords { public string Text { get; set; } = ""; public string Level { get; set; } = "ask"; }

public sealed class GuardSet
{
    public bool On { get; set; }
    /// Agents it leaves alone.
    public List<string> Skip { get; set; } = new();
    public Dictionary<string, string> Levels { get; set; } = new();
    public List<GuardFolder> Folders { get; set; } = new();
    public List<GuardWords> Words { get; set; } = new();

    public string Level(string id) => Levels.TryGetValue(id, out var l) && l is "off" or "ask" or "never" ? Levels[id] : GuardKind.All.FirstOrDefault(k => k.Id == id)?.Start ?? "off";

    /// Which tools have to stop and check. Reading is by far the most common thing agents do, so it's only checked when a rule is about it.
    public bool Reads => Level("secret") != "off" || Folders.Any(f => f.Level == "never");
    public bool Anything => Reads || Folders.Count > 0 || Words.Count > 0 || GuardKind.All.Any(k => Level(k.Id) != "off");
}

/// Level: go, ask, never. Why: "delete a lot at once", for a sentence that starts "Claude Code wants to".
public sealed record GuardVerdict(string Level, string Rule, string Why)
{
    public static readonly GuardVerdict Go = new("go", "", "");
}

public static class GuardRules
{
    /// The strictest rule that fits wins.
    public static GuardVerdict Decide(GuardAct a, GuardSet s)
    {
        var best = GuardVerdict.Go;
        void Take(string level, string rule, string why) { if (level == "never" && best.Level != "never" || level == "ask" && best.Level == "go") best = new(level, rule, why); }
        foreach (var k in GuardKind.All) if (a.Has(k.Id)) Take(s.Level(k.Id), k.Title, k.Verb);
        foreach (var f in s.Folders)
        {
            var name = Platform.Tilde(f.Path);
            // a command that names a folder above it, and wipes, takes this one with it
            var hit = a.Paths.Where(p => GuardPaths.Within(p.Path, f.Path) || p.Change && a.Has("wipe") && GuardPaths.Within(f.Path, p.Path)).ToList();
            if (hit.Count == 0) continue;
            if (f.Level == "never") Take("never", $"Never touch {name}", $"touch {name}");
            else if (hit.Any(p => p.Change && !p.Maybe)) Take("never", $"Look, don't change {name}", $"change something in {name}");
            else if (hit.Any(p => p.Maybe)) Take("ask", $"Look, don't change {name}", $"run something that could change {name}");
        }
        if (a.Kind is "run" or "web" or "tool")
            foreach (var w in s.Words) if (w.Text.Trim().Length > 0 && Contains(a.Kind == "tool" ? a.Tool + " " + a.What : a.What, w.Text.Trim())) Take(w.Level, $"“{w.Text.Trim()}”", $"use “{w.Text.Trim()}”");
        return best;
    }
    /// Words match whole words, with any amount of space between them. "*" stands for anything.
    static bool Contains(string text, string words)
    {
        var re = string.Join(@"\s+", words.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).Select(x => Regex.Escape(x).Replace(@"\*", @"\S*")));
        return Regex.IsMatch(text, $@"(?<![\w-]){re}(?![\w-])", RegexOptions.IgnoreCase, TimeSpan.FromMilliseconds(200));
    }

    /// What the agent is told, so it stops instead of finding another way round.
    public static string Told(GuardVerdict v, bool person, string why = "") => person
        ? $"The person said no{(why.Length > 0 ? $": “{why}”" : ".")} Don't do this another way. Carry on without it, or tell them why you need it."
        : $"Blocked by the person's rule in Triage: {v.Rule}. Don't do this another way, and don't change the rule. If it's really needed, tell them, and they can do it or change it in Triage, under Agent Guard.";
}

/// Your rules, where they're kept, and which agents they're on for.
public sealed class GuardStore
{
    static readonly Lazy<GuardStore> shared = new(() => new(Store.Str, (k, v) => Store.Set(k, v), SealKeyBytes()));
    public static GuardStore Shared => shared.Value;
    public const string DataKey = "guard.rules", SealKey = "guard.seal";
    readonly object gate = new(); readonly Func<string, string?> get; readonly Action<string, string> put; readonly byte[]? key;
    GuardSet set = new();
    public event Action? Changed;
    /// The rules weren't the ones Triage wrote, so everything they're about asks.
    public bool Tampered { get; private set; }

    /// For `triage guard`: reads what the running Triage wrote, and writes nothing.
    public static GuardStore Reading() => new(Store.Str, (_, _) => { }, Secrets.Get("guard-seal"));

    public GuardStore(Func<string, string?> get, Action<string, string> put, byte[]? key)
    {
        this.get = get; this.put = put; this.key = key;
        if (get(DataKey) is not { } raw) return;
        GuardSet? s = null; try { s = JsonSerializer.Deserialize<GuardSet>(raw); } catch { }
        if (key == null || s != null && get(SealKey) is { } seal && CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(seal), Encoding.ASCII.GetBytes(Seal(raw)))) { set = s ?? new(); return; }
        Tampered = true; set = Strict(s ?? new()); Save();
    }
    static GuardSet Strict(GuardSet s) { foreach (var k in GuardKind.All) if (s.Level(k.Id) == "off") s.Levels[k.Id] = "ask"; foreach (var w in s.Words) if (w.Level is not ("ask" or "never")) w.Level = "ask"; return s; }
    public static byte[]? SealKeyBytes() { if (Secrets.Get("guard-seal") is { Length: 32 } k) return k; k = RandomNumberGenerator.GetBytes(32); return Secrets.Set("guard-seal", k) ? k : null; }
    string Seal(string raw) => Convert.ToHexString(HMACSHA256.HashData(key!, Encoding.UTF8.GetBytes(raw)));
    void Save() { var raw = JsonSerializer.Serialize(set); put(DataKey, raw); if (key != null) put(SealKey, Seal(raw)); }

    public GuardSet Rules { get { lock (gate) return JsonSerializer.Deserialize<GuardSet>(JsonSerializer.Serialize(set))!; } }
    public void Change(Action<GuardSet> f) { lock (gate) { f(set); Tampered = false; Save(); } Changed?.Invoke(); }
}
