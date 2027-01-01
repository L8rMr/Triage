using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Triage.Guard;

// Agent Guard: the flight recorder. What each agent did, session by session.
//
// Claude Code and Codex already write down everything they do, on this PC, so there's nothing to set up and last week is
// there too. This reads those files and never changes them. Cursor and Gemini CLI are recorded as they go, once the guard is
// on for them, in Triage's own file. Nothing here leaves the PC. The Mac has the same (Sources/Triage/GuardTrail.swift).

/// One session of one agent. File: where its own record is ("" when it's in Triage's).
public sealed record GuardRun(string Id, string From, string Folder, string Title, double Began, double Last, string File)
{
    public string Project => Folder.Replace('\\', '/').TrimEnd('/').Split('/')[^1] is { Length: > 0 } n ? n : "Somewhere";
}

public static class GuardTrail
{
    static string S(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : "";
    static double T(JsonNode? n) => DateTimeOffset.TryParse(S(n), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var d) ? d.ToUnixTimeMilliseconds() / 1000.0 : 0;
    static JsonObject? J(string l) { try { return JsonNode.Parse(l) as JsonObject; } catch { return null; } }
    static IEnumerable<string> Lines(string file)
    {
        FileStream f; try { f = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 65536); } catch { yield break; }
        using (f) using (var r = new StreamReader(f, new UTF8Encoding(false))) while (true) { string? l; try { l = r.ReadLine(); } catch { yield break; } if (l == null) yield break; yield return l; }
    }

    // MARK: Which sessions there are

    /// The newest first. `home` is where the agents keep their files (the tests bring their own).
    public static List<GuardRun> Runs(string home, double since, int most = 200)
    {
        var found = new List<(string file, string from, double at)>();
        void Look(string dir, string pattern, SearchOption how, string from)
        {
            try { if (!Directory.Exists(dir)) return; foreach (var f in Directory.EnumerateFiles(dir, pattern, how)) { var at = new DateTimeOffset(File.GetLastWriteTimeUtc(f)).ToUnixTimeSeconds(); if (at >= since) found.Add((f, from, at)); } } catch { }
        }
        try { foreach (var d in Directory.EnumerateDirectories(Path.Combine(home, ".claude", "projects"))) Look(d, "*.jsonl", SearchOption.TopDirectoryOnly, "Claude Code"); } catch { }
        Look(Path.Combine(home, ".codex", "sessions"), "rollout-*.jsonl", SearchOption.AllDirectories, "Codex");
        return found.OrderByDescending(x => x.at).Take(most).Select(x => Head(x.file, x.from, x.at)).Where(r => r != null).Select(r => r!).ToList();
    }

    static readonly Dictionary<string, GuardRun> heads = new();
    static GuardRun? Head(string file, string from, double last)
    {
        lock (heads) if (heads.TryGetValue(file, out var h)) return h with { Last = last };
        string id = Path.GetFileNameWithoutExtension(file), folder = "", title = ""; double began = 0; var n = 0; var acts = false;
        foreach (var l in Lines(file))
        {
            if (++n > 400 || folder.Length > 0 && title.Length > 0 && began > 0) break;
            if (J(l) is not { } o) continue;
            if (began == 0) began = T(o["timestamp"]);
            var p = o["payload"] as JsonObject;
            if (folder.Length == 0) folder = S(o["cwd"]) is { Length: > 0 } c ? c : S(p?["cwd"]);
            if (S(o["type"]) == "session_meta" && S(p?["id"]) is { Length: > 0 } i) id = i;
            if (title.Length == 0) title = Asked(o, p);
            acts |= S(o["type"]) is "assistant" or "response_item";
        }
        if (folder.Length == 0 || !acts && title.Length == 0) return null;
        var run = new GuardRun(id, from, folder, title, began > 0 ? began : last, Math.Max(began, last), file);
        if (title.Length > 0) lock (heads) { if (heads.Count > 2000) heads.Clear(); heads[file] = run; }
        return run;
    }
    /// The first thing you asked it, on one line. What the tools add around it is left out.
    static string Asked(JsonObject o, JsonObject? p)
    {
        var content = S(o["type"]) == "user" && o["isMeta"] is null ? (o["message"] as JsonObject)?["content"] : S(p?["type"]) == "message" && S(p?["role"]) == "user" ? p?["content"] : null;
        var t = S(content); if (t.Length == 0 && content is JsonArray a) t = a.OfType<JsonObject>().Select(x => S(x["text"])).FirstOrDefault(x => x.Length > 0 && !x.TrimStart().StartsWith('<') && !x.StartsWith("# AGENTS.md")) ?? "";
        t = Regex.Replace(t, @"<([\w-]+)>.*?</\1>", " ", RegexOptions.Singleline).Trim();
        return t.StartsWith('<') || t.StartsWith("Caveat:") || t.StartsWith("# AGENTS.md") ? "" : Triage.Remote.ConnectorStore.Plain(Regex.Replace(t, @"\s+", " "), 120);
    }

    // MARK: What one did

    static readonly Dictionary<string, (long size, List<GuardAct> acts)> read = new();
    public static List<GuardAct> Acts(GuardRun r)
    {
        long size; try { size = new FileInfo(r.File).Length; } catch { return new(); }
        lock (read) if (read.TryGetValue(r.File, out var hit) && hit.size == size) return hit.acts;
        var l = Parse(r, r.File);
        // a session's helpers write in a folder of their own beside it
        try { var sub = Path.Combine(Path.GetDirectoryName(r.File)!, Path.GetFileNameWithoutExtension(r.File), "subagents"); if (Directory.Exists(sub)) foreach (var f in Directory.EnumerateFiles(sub, "*.jsonl", SearchOption.AllDirectories)) l.AddRange(Parse(r, f)); } catch { }
        l = l.OrderBy(a => a.At).ToList();
        lock (read) { if (read.Count > 12) read.Clear(); read[r.File] = (size, l); }
        return l;
    }

    static List<GuardAct> Parse(GuardRun r, string file)
    {
        var o = new List<(string id, GuardAct act)>(); var how = new Dictionary<string, bool>(); var seen = new HashSet<string>(); var folder = r.Folder;
        foreach (var line in Lines(file))
        {
            if (!(line.Contains("tool_use") || line.Contains("tool_result") || line.Contains("_call") || line.Contains("turn_context"))) continue;
            if (J(line) is not { } d) continue;
            var at = T(d["timestamp"]); if (S(d["cwd"]) is { Length: > 0 } c) folder = c;
            if (S(d["type"]) is "assistant" or "user" && (d["message"] as JsonObject)?["content"] is JsonArray parts)      // it keeps copies of what it sent, too
                foreach (var p in parts.OfType<JsonObject>())
                {
                    if (S(p["type"]) == "tool_use" && seen.Add(S(p["id"]))) o.Add((S(p["id"]), GuardRead.Tool(r.From, r.Id, folder, S(p["name"]), p["input"] as JsonObject ?? new(), at)));
                    else if (S(p["type"]) == "tool_result") how[S(p["tool_use_id"])] = p["is_error"]?.ToString() != "true";
                }
            if (d["payload"] is not JsonObject q) continue;
            if (S(d["type"]) == "turn_context" && S(q["cwd"]) is { Length: > 0 } cwd) folder = cwd;
            switch (S(q["type"]))
            {
                case "function_call":
                    o.Add((S(q["call_id"]), GuardRead.Tool(r.From, r.Id, folder, S(q["name"]), J(S(q["arguments"])) ?? new(), at))); break;
                case "custom_tool_call":
                    o.Add((S(q["call_id"]), GuardRead.Tool(r.From, r.Id, folder, S(q["name"]), new JsonObject { ["input"] = S(q["input"]), ["command"] = S(q["input"]) }, at))); break;
                case "local_shell_call":
                    o.Add((S(q["call_id"]), GuardRead.Tool(r.From, r.Id, folder, "local_shell", new JsonObject { ["command"] = (q["action"] as JsonObject)?["command"]?.DeepClone() }, at))); break;
                case "web_search_call": o.Add(("", GuardRead.Tool(r.From, r.Id, folder, "web_search", new JsonObject { ["query"] = S((q["action"] as JsonObject)?["query"]) }, at))); break;
                case "function_call_output" or "custom_tool_call_output":
                    var said = S(q["output"]); if (said.Length == 0) said = q["output"]?.ToJsonString() ?? "";
                    var m = Regex.Match(said.Length > 4000 ? said[..4000] : said, @"exit(?:ed with)?[_ ]code""?:?\s*(-?\d+)"); if (m.Success) how[S(q["call_id"])] = m.Groups[1].Value == "0"; else if (said.StartsWith("Command blocked by")) how[S(q["call_id"])] = false; break;
            }
        }
        return o.Select(x => how.TryGetValue(x.id, out var w) ? x.act with { Went = w } : x.act).ToList();
    }

    /// These, and the ones only Triage has written down (Cursor, Gemini CLI).
    public static List<GuardRun> All(string home, GuardLog log, double since) =>
        Runs(home, since, 400).Concat(log.Since(since).Where(e => e.From is "Cursor" or "Gemini CLI").GroupBy(e => (e.From, e.Session)).Select(g => new GuardRun(g.Key.Session, g.Key.From, g.First().Folder, "", g.First().At, g.Last().At, ""))).OrderByDescending(r => r.Last).ToList();
    public static List<GuardAct> Acts(GuardRun r, GuardLog log) => r.File.Length > 0 ? Acts(r)
        : log.Since(r.Began).Where(e => e.From == r.From && e.Session == r.Id).Select(e => new GuardAct(e.From, e.Session, e.Folder, e.Kind, e.Tool, e.What, e.Kind is "write" or "read" ? new[] { new GuardPath(GuardPaths.Full(e.What, e.Folder), e.Kind == "write") } : Array.Empty<GuardPath>(), e.Effects, e.At, null)).ToList();

    /// A session as plain text, to keep or send to someone.
    public static string Text(GuardRun r, List<GuardAct> acts)
    {
        string At(double t, string f) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime.ToString(f);
        var s = new StringBuilder(); s.Append($"{r.From} in {r.Folder}\n{At(r.Began, "f")} to {At(r.Last, "f")}\n"); if (r.Title.Length > 0) s.Append($"Asked: {r.Title}\n"); s.Append('\n');
        foreach (var a in acts) s.Append($"{(a.At > 0 ? At(a.At, "T") : "")}  {(a.Kind == "run" ? "$ " + Mask(a.What.Trim()) : Line(a))}{(a.Effects.Count > 0 ? $"  [{string.Join(", ", a.Effects.Select(Word))}]" : "")}{(a.Went == false ? "  (didn't work)" : "")}\n");
        return s.ToString();
    }

    // MARK: In words

    /// "Ran a command", "Changed 3 files"…: a run of the same small thing is one line.
    public static string Line(GuardAct a) => a.Kind switch
    {
        "run" => Mask(Regex.Replace(a.What.Trim(), @"\s+", " ")), "write" => (a.Has("delete") ? "Deleted " : "Changed ") + Short(a), "read" => "Looked at " + (a.Paths.Count > 0 ? Short(a) : a.What), "web" => "Opened " + a.What, "agent" => "Started a helper: " + a.What,
        "tool" => "Used " + Regex.Replace(a.Tool, @"^(mcp__|mcp_|MCP:)", "").Replace("__", ", "), _ => a.Tool,
    };
    static string Short(GuardAct a)
    {
        string One(GuardPath p) => GuardPaths.Within(p.Path, a.Folder) && a.Folder.Length > 0 ? p.Path[Math.Min(p.Path.Length, a.Folder.TrimEnd('/', '\\').Length)..].TrimStart('/', '\\') is { Length: > 0 } s ? s : Platform.Tilde(p.Path) : Platform.Tilde(p.Path);
        return a.Paths.Count == 0 ? a.What : a.Paths.Count == 1 ? One(a.Paths[0]) : $"{One(a.Paths[0])} and {a.Paths.Count - 1} more";
    }
    /// What an effect is called, on a label.
    public static string Word(string effect) => effect switch { "wipe" => "Deletes a lot", "delete" => "Deletes", "secret" => "Passwords or keys", "settings" => "Agent settings", "history" => "Shared history", "online" => "Online", "install" => "Installs", "admin" => "Administrator", "outside" => "Outside the project", "hidden" => "Runs a script", _ => effect };

    static readonly Regex Keys = new(@"\b(sk-[A-Za-z0-9_-]{12,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}|xox[abprs]-[\w-]{10,}|AKIA[A-Z0-9]{16}|AIza[\w-]{30,}|eyJ[\w-]{10,}\.[\w-]{10,}\.[\w-]*|glpat-[\w-]{16,}|npm_[A-Za-z0-9]{30,})|((?:password|passwd|secret|token|api[_-]?key|authorization|bearer)[""']?\s*[:= ]\s*[""']?(?:bearer\s+)?)([^\s""'&|;,]{8,})", RegexOptions.IgnoreCase);
    /// Keys that give themselves away are never shown, or kept.
    public static string Mask(string s) => Keys.Replace(s, m => m.Groups[2].Success && m.Groups[2].Length > 0 ? (m.Groups[3].Value.StartsWith('$') ? m.Value : m.Groups[2].Value + "••••") : m.Value[..Math.Min(4, m.Length)] + "••••");
}

/// What the guard itself saw: everything it stopped or asked about, and for agents that keep no record of their own,
/// everything they did.
public sealed class GuardLog
{
    public sealed class Entry { public double At { get; set; } public string From { get; set; } = ""; public string Session { get; set; } = ""; public string Folder { get; set; } = ""; public string Tool { get; set; } = ""; public string Kind { get; set; } = ""; public string What { get; set; } = ""; public List<string> Effects { get; set; } = new(); public string Said { get; set; } = ""; public string Rule { get; set; } = ""; }
    public static readonly GuardLog Shared = new(Path.Combine(Store.Dir, "guard-log.jsonl"));
    readonly string file; readonly object gate = new(); List<Entry>? all; long size = -1; public event Action? Changed;
    public GuardLog(string file) { this.file = file; }
    List<Entry> All()
    {
        // `triage guard` writes here too, from its own process
        long n = 0; try { n = new FileInfo(file) is { Exists: true } i ? i.Length : 0; } catch { }
        if (all != null && n == size) return all;
        size = n; all = new(); try { foreach (var l in File.ReadLines(file)) try { if (JsonSerializer.Deserialize<Entry>(l) is { } e) all.Add(e); } catch { } } catch { }
        if (all.Count > 6000) { all = all.Skip(all.Count - 4000).ToList(); try { File.WriteAllLines(file, all.Select(e => JsonSerializer.Serialize(e))); size = new FileInfo(file).Length; } catch { } }
        return all;
    }
    /// Said: "stopped", "approved", "denied", "nobody" (no answer), "gone" (the agent moved on), or "" for something only noted.
    public void Add(GuardAct a, string said, string rule)
    {
        var e = new Entry { At = Time.Now, From = a.From, Session = a.Session, Folder = a.Folder, Tool = a.Tool, Kind = a.Kind, What = GuardTrail.Mask(a.What.Length > 600 ? a.What[..600] + "…" : a.What), Effects = a.Effects.ToList(), Said = said, Rule = rule };
        lock (gate) try { File.AppendAllText(file, JsonSerializer.Serialize(e) + "\n"); } catch { }
        Changed?.Invoke();
    }
    public List<Entry> Since(double t) { lock (gate) return All().Where(e => e.At >= t).ToList(); }
}
