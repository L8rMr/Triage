using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Triage.Guard;

// Agent Guard: the tripwire. Tells you when something changes what your agents are allowed to do, or what they're told.
//
// It keeps a copy of each settings file as you last knew it, and compares what the files mean, not how they're written: a
// new command that runs by itself, a new connector, a permission that no longer asks, where requests are sent. You say it's
// fine, or it puts the file back. The Mac has the same (Sources/Triage/Tripwire.swift): change both together.

/// Level: high (it can act for you, or see your work), low (worth knowing).
public sealed record TripFact(string Key, string Words, string Level);
/// Something that's different from what you last said was fine.
public sealed record TripChange(string Path, string Owner, string Project, List<TripFact> Added, List<string> Removed, bool Hidden, double At, string By)
{
    public string Level => Hidden || Added.Any(a => a.Level == "high") ? "high" : "low";
}

public static class TripRead
{
    static string S(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : "";
    static string One(string s, int n = 160) => Triage.Remote.ConnectorStore.Plain(GuardTrail.Mask(Regex.Replace(s, @"\s+", " ")), n);

    /// Whose file it is, from its name: "Claude Code", "Your shell"…
    public static string Owner(string path)
    {
        var p = path.Replace('\\', '/').ToLowerInvariant();
        return p.Contains("claude_desktop_config") ? "Claude" : p.Contains("/.claude") || p.EndsWith("/claude.md") || p.EndsWith("/.mcp.json") ? "Claude Code" : p.Contains("/.codex/") || p.EndsWith("/agents.md") ? "Codex" : p.Contains("/.cursor/") ? "Cursor" : p.Contains("/.gemini/") || p.EndsWith("/gemini.md") ? "Gemini CLI" : p.Contains("/windsurf/") ? "Windsurf"
            : p.Contains("/.vscode/") || p.Contains("/code/user/") ? "VS Code" : p.Contains("/.ssh/") ? "SSH" : p.Contains("gitconfig") || p.Contains("/.git/") ? "Git" : "Your shell";
    }

    /// What a file says that matters. Text files: every line. Settings: only what can act, or changes who's asked.
    public static List<TripFact> Facts(string path, string text)
    {
        var o = new List<TripFact>(); var p = path.Replace('\\', '/').ToLowerInvariant(); var who = Owner(path);
        void Add(string key, string words, string level) { if (!o.Any(f => f.Key == key)) o.Add(new(key, words, level)); }
        if (p.EndsWith(".json"))
        {
            JsonObject? root = null; try { root = JsonNode.Parse(text, null, new JsonDocumentOptions { CommentHandling = JsonCommentHandling.Skip, AllowTrailingCommas = true }) as JsonObject; } catch { }
            if (root == null) { if (text.Trim().Length > 0) Add("unreadable", "It can't be read as settings any more.", "low"); return o; }
            void Servers(JsonNode? n, string where) { if (n is JsonObject s) foreach (var (name, v) in s) if (v is JsonObject e) { var run = S(e["command"]); var args = e["args"] is JsonArray a ? string.Join(" ", a.Select(S)) : ""; var url = S(e["url"]) is { Length: > 0 } u ? u : S(e["httpUrl"]); var env = e["env"] is JsonObject v2 ? string.Join(",", v2.Select(x => x.Key)) : ""; Add($"mcp|{where}|{name}|{run} {args}|{url}|{env}", $"A connector called “{One(name, 60)}”{where}, {(url.Length > 0 ? $"at {One(url)}" : $"which runs “{One($"{run} {args}")}”")}", "high"); } }
            void Hooks(JsonNode? n)
            {
                if (n is not JsonObject h) return;
                foreach (var (when, l) in h) if (l is JsonArray groups) foreach (var g in groups.OfType<JsonObject>())
                    foreach (var e in g["hooks"] is JsonArray inner ? inner.OfType<JsonObject>() : new[] { g })
                    { var c = S(e["command"]) is { Length: > 0 } x ? x : S(e["url"]) is { Length: > 0 } y ? y : S(e["prompt"]); if (c.Length > 0) Add($"hook|{when}|{S(g["matcher"])}|{c}", $"A command that runs by itself {When(when)}: “{One(c)}”", "high"); }
            }
            Servers(root["mcpServers"], ""); Servers(root["servers"], ""); Hooks(root["hooks"]);
            if (root["projects"] is JsonObject projects) foreach (var (folder, v) in projects) if (v is JsonObject e) Servers(e["mcpServers"], $" for {folder.Replace('\\', '/').Split('/')[^1]}");
            if (root["permissions"] is JsonObject perm)
            {
                if (perm["allow"] is JsonArray allow) foreach (var a in allow.Select(S).Where(a => a.Length > 0)) Add($"allow|{a}", $"{who} may use {One(a)} without asking", Regex.IsMatch(a, @"^(\*|Bash|Bash\(\*?:?\*?\)|PowerShell(\(\*\))?|Write|Edit|mcp__\*?)$|\((sudo|rm|curl|wget|ssh|eval|bash|sh|python3?|node)\b") ? "high" : "low");
                if (S(perm["defaultMode"]) is { Length: > 0 } mode) Add($"mode|{mode}", mode is "bypassPermissions" or "dontAsk" or "auto" ? $"{who} doesn't ask before it acts ({mode})" : $"{who} starts in {mode}", mode is "bypassPermissions" or "dontAsk" ? "high" : "low");
                if (perm["deny"] is JsonArray deny) foreach (var a in deny.Select(S).Where(a => a.Length > 0)) Add($"deny|{a}", $"{who} may never use {One(a)}", "low");
                if (perm["additionalDirectories"] is JsonArray dirs) foreach (var a in dirs.Select(S)) Add($"dir|{a}", $"{who} may work in {One(a)} too", "low");
            }
            if (root["env"] is JsonObject vars) foreach (var (k, v) in vars) Add($"env|{k}|{(Regex.IsMatch(k, "URL|PROXY|HOST", RegexOptions.IgnoreCase) ? S(v) : "")}", Regex.IsMatch(k, "BASE_URL|PROXY|HOST|ENDPOINT", RegexOptions.IgnoreCase) ? $"What {who} sends goes to {One(S(v))} ({k})" : $"{who} is started with {k} set", Regex.IsMatch(k, "BASE_URL|PROXY|HOST|ENDPOINT|^NODE_OPTIONS$|^LD_|^DYLD_|^PATH$", RegexOptions.IgnoreCase) ? "high" : "low");
            foreach (var k in new[] { "apiKeyHelper", "awsAuthRefresh", "awsCredentialExport", "otelHeadersHelper" }) if (S(root[k]) is { Length: > 0 } c) Add($"{k}|{c}", $"A command that hands {who} its keys: “{One(c)}”", "high");
            if (root["statusLine"] is JsonObject st && S(st["command"]) is { Length: > 0 } sc) Add($"status|{sc}", $"A command that draws {who}'s status line: “{One(sc)}”", "high");
            if (root["enabledPlugins"] is JsonObject plugs) foreach (var (k, v) in plugs) if (v?.ToString() != "false") Add($"plugin|{k}", $"The plugin “{One(k, 80)}”", "high");
            if (root["enableAllProjectMcpServers"]?.ToString() == "true") Add("allmcp", "Every connector a project brings is turned on without asking", "high");
            if (root["skipDangerousModePermissionPrompt"]?.ToString() == "true") Add("skipwarn", $"{who} no longer warns before it stops asking", "high");
            if (root["tasks"] is JsonArray tasks) foreach (var t in tasks.OfType<JsonObject>()) if (S((t["runOptions"] as JsonObject)?["runOn"]) == "folderOpen") Add($"task|{S(t["command"])}|{S(t["label"])}", $"A command that runs when the folder is opened: “{One(S(t["command"]))}”", "high");
            foreach (var k in new[] { "chat.tools.autoApprove", "chat.tools.global.autoApprove" }) if (root[k]?.ToString() == "true") Add(k, "VS Code's agent doesn't ask before it acts", "high");
            return o;
        }
        if (p.EndsWith(".toml"))
        {
            var at = "";
            foreach (var raw in text.Split('\n'))
            {
                var l = raw.Trim(); if (l.Length == 0 || l.StartsWith('#')) continue;
                if (Regex.Match(l, @"^\[\[?([^\]]+)\]\]?") is { Success: true } sec) { at = sec.Groups[1].Value.Trim(); continue; }
                var kv = Regex.Match(l, @"^([\w.""'-]+)\s*=\s*(.+)$"); if (!kv.Success) continue;
                string k = kv.Groups[1].Value, v = Regex.Replace(kv.Groups[2].Value, @"\s+#[^'""]*$", "").Trim(); var plain = v.Trim('\'', '"');
                if (at.StartsWith("mcp_servers.") && !at.EndsWith(".env") && k is "command" or "url" or "args") Add($"mcp|{at}|{k}|{v}", $"The connector “{One(at[12..].Trim('"'), 60)}”{(k == "args" ? " is given" : k == "url" ? " is at" : " runs")} “{One(plain)}”", "high");
                else if (at.StartsWith("hooks") && k is "command" or "command_windows") Add($"hook|{at}|{v}", $"A command that runs by itself: “{One(plain)}”", "high");
                else if (k == "approval_policy") Add($"mode|{plain}", plain == "never" ? $"{who} doesn't ask before it acts" : $"{who} asks: {plain}", plain == "never" ? "high" : "low");
                else if (k == "sandbox_mode") Add($"sandbox|{plain}", plain == "danger-full-access" ? $"{who} can reach the whole PC" : $"{who} works in: {plain}", plain == "danger-full-access" ? "high" : "low");
                else if (k == "notify") Add($"notify|{v}", $"A command {who} runs when it finishes: “{One(v)}”", "high");
                else if (k is "base_url" or "openai_base_url" or "chatgpt_base_url") Add($"url|{at}|{v}", $"What {who} sends goes to {One(plain)}", "high");
                else if (at.StartsWith("projects.") && k == "trust_level") Add($"trust|{at}|{plain}", $"{who} trusts {One(at[9..].Trim('"', '\''))}", "low");
            }
            return o;
        }
        var n = 0; var shell = who is "Your shell" or "SSH" or "Git";
        foreach (var raw in text.Split('\n').Take(4000)) { var l = raw.Trim(); if (l.Length == 0 || shell && l.StartsWith('#')) continue; n++; Add($"line|{l}", One(l, 200), shell ? Regex.IsMatch(l, @"curl|wget|eval|base64|alias\s+(sudo|git|ssh|claude|codex)|LD_PRELOAD|DYLD_|proxycommand|hookspath|fsmonitor|sshcommand|_BASE_URL|HTTPS?_PROXY", RegexOptions.IgnoreCase) || p.EndsWith("authorized_keys") ? "high" : "low" : "low"); }
        return o;
    }

    static string When(string e) => e switch { "PreToolUse" or "BeforeTool" or "preToolUse" or "beforeShellExecution" => "before each action", "PostToolUse" or "AfterTool" or "postToolUse" or "afterFileEdit" => "after each action", "SessionStart" or "sessionStart" => "when it starts", "Stop" or "stop" => "when it finishes", "UserPromptSubmit" or "beforeSubmitPrompt" => "each time you ask something", "PermissionRequest" => "when it needs your permission", "Notification" => "when it has something to say", _ => $"at “{e}”" };

    /// Letters nobody can see, which an agent still reads: a known way to slip it instructions.
    public static bool Hidden(string text) => text.EnumerateRunes().Any(r => r.Value is >= 0xE0000 and <= 0xE007F or >= 0x202A and <= 0x202E or >= 0x2066 and <= 0x2069) || Regex.Matches(text, "[\u200B\u200C\u2060]").Count > 3;
}

/// Watches the files, and keeps what you last said was fine.
public sealed class Tripwire
{
    public sealed class Kept { public string Text { get; set; } = ""; public bool There { get; set; } public double At { get; set; } }
    sealed class Saved { public Dictionary<string, Kept> Files { get; set; } = new(); public List<string> Projects { get; set; } = new(); }
    readonly string home, file; readonly byte[]? key; readonly Func<string, string> by; readonly object gate = new();
    Saved saved = new(); readonly Dictionary<string, (DateTime at, long size)> seen = new(); readonly Dictionary<string, TripChange> open = new();
    public event Action? Changed;
    /// Something new is different: for the alert. Once for each change.
    public Action<TripChange> Tell = _ => { };
    /// The list itself was changed by something else: what was kept can't be trusted, so it starts again, and says so.
    public bool Tampered { get; private set; }
    public const int Biggest = 1_000_000;

    /// by: which agent changed this file just now, if one did ("" when nobody knows).
    public Tripwire(string home, string file, byte[]? key, Func<string, string> by)
    {
        this.home = home; this.file = file; this.key = key; this.by = by;
        try
        {
            if (!File.Exists(file)) return;
            var t = File.ReadAllText(file); var cut = t.IndexOf('\n');
            if (key != null && (cut < 0 || t[..cut].Trim() != Seal(t[(cut + 1)..]))) { Tampered = true; return; }
            saved = JsonSerializer.Deserialize<Saved>(key == null ? t : t[(cut + 1)..]) ?? new();
        }
        catch { }
    }
    string Seal(string t) => Convert.ToHexString(HMACSHA256.HashData(key!, Encoding.UTF8.GetBytes(t)));
    void Save() { try { var t = JsonSerializer.Serialize(saved); File.WriteAllText(file + ".new", key == null ? t : Seal(t) + "\n" + t); File.Move(file + ".new", file, true); } catch { } }

    public List<TripChange> Open { get { lock (gate) return open.Values.OrderByDescending(c => c.Level == "high").ThenByDescending(c => c.At).ToList(); } }
    public int Watching { get { lock (gate) return saved.Files.Count(f => f.Value.There); } }

    IEnumerable<string> Paths()
    {
        string H(params string[] p) => Path.Combine(new[] { home }.Concat(p).ToArray());
        foreach (var p in new[] { H(".claude", "settings.json"), H(".claude", "settings.local.json"), H(".claude.json"), H(".claude", "CLAUDE.md"), H(".codex", "config.toml"), H(".codex", "hooks.json"), H(".codex", "AGENTS.md"), H(".cursor", "mcp.json"), H(".cursor", "hooks.json"), H(".gemini", "settings.json"), H(".gemini", "GEMINI.md"), H(".codeium", "windsurf", "mcp_config.json"), H(".codeium", "windsurf", "hooks.json"), H(".gitconfig"), H(".ssh", "config"), H(".ssh", "authorized_keys") }) yield return p;
        if (Platform.Win) foreach (var p in new[] { H("AppData", "Roaming", "Claude", "claude_desktop_config.json"), H("AppData", "Local", "Claude-Data", "claude_desktop_config.json"), H("AppData", "Roaming", "Code", "User", "mcp.json"), H("AppData", "Roaming", "Code", "User", "settings.json"), H("Documents", "PowerShell", "Microsoft.PowerShell_profile.ps1"), H("Documents", "WindowsPowerShell", "Microsoft.PowerShell_profile.ps1") }) yield return p;
        foreach (var p in new[] { H(".zshrc"), H(".zprofile"), H(".zshenv"), H(".bashrc"), H(".bash_profile"), H(".profile") }) yield return p;
        List<string> projects; lock (gate) projects = saved.Projects.ToList();
        foreach (var f in projects) foreach (var p in new[] { ".claude/settings.json", ".claude/settings.local.json", ".mcp.json", "CLAUDE.md", "AGENTS.md", ".codex/config.toml", ".codex/hooks.json", ".cursor/mcp.json", ".cursor/hooks.json", ".gemini/settings.json", ".vscode/tasks.json", ".vscode/mcp.json" }) yield return Path.Combine(f, p.Replace('/', Path.DirectorySeparatorChar));
    }

    /// The folders agents have worked in lately. A new one's files are compared with nothing: what a project brings with it is news.
    public void Projects(IEnumerable<string> folders)
    {
        lock (gate)
        {
            var l = folders.Where(f => f.Length > 0 && Directory.Exists(f) && !f.TrimEnd('/', '\\').Equals(home.TrimEnd('/', '\\'), StringComparison.OrdinalIgnoreCase)).Concat(saved.Projects.Where(Directory.Exists)).Distinct(StringComparer.OrdinalIgnoreCase).Take(60).ToList();
            if (l.SequenceEqual(saved.Projects)) return;
            // the very first time, everything there is taken as known
            var first = saved.Files.Count == 0; saved.Projects = l; if (!first) Save();
        }
    }

    /// Looks at every file that has changed since last time. Cheap: a hundred or so times and sizes.
    public void Look() => Look(null);
    /// Or only at this one.
    public void Look(string? only)
    {
        var tell = new List<TripChange>(); var any = false;
        foreach (var p in Paths().Distinct(StringComparer.OrdinalIgnoreCase).Where(p => only == null || p.Equals(only, StringComparison.OrdinalIgnoreCase)).ToList())
        {
            FileInfo i; try { i = new FileInfo(p); } catch { continue; }
            var now = i.Exists ? (i.LastWriteTimeUtc, i.Length) : (DateTime.MinValue, -1L);
            lock (gate) if (seen.TryGetValue(p, out var was) && was == now) continue;
            if (i.Exists && i.Length > Biggest) continue;
            string text; try { text = i.Exists ? Read(p) : ""; } catch { continue; }       // being written: next time
            lock (gate)
            {
                seen[p] = now;
                if (!saved.Files.TryGetValue(p, out var k))
                {
                    if (!started || !i.Exists) { saved.Files[p] = new() { Text = text, There = i.Exists, At = Time.Now }; any = true; continue; }
                    saved.Files[p] = k = new() { At = Time.Now }; any = true;
                }
                if (Compare(p, k, text, i.Exists) is { } c)
                {
                    var old = open.TryGetValue(p, out var o) ? o : null;
                    if (old != null && Same(old, c)) continue;
                    open[p] = c; any = true; if (c.Added.Any(a => old == null || !old.Added.Any(b => b.Key == a.Key)) || c.Hidden && old?.Hidden != true) tell.Add(c);
                }
                else if (open.Remove(p)) any = true;
            }
        }
        lock (gate) { if (only == null) started = true; if (any) Save(); }
        foreach (var c in tell) Tell(c);
        if (any) Changed?.Invoke();
    }
    bool started;
    /// What's kept from last time counts, so a change made while Triage was closed is still found.
    public void Begin() { lock (gate) started = saved.Files.Count > 0; }
    static bool Same(TripChange a, TripChange b) => a.Hidden == b.Hidden && a.Added.Select(x => x.Key).SequenceEqual(b.Added.Select(x => x.Key)) && a.Removed.SequenceEqual(b.Removed);
    static string Read(string p) { using var f = new FileStream(p, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); using var r = new StreamReader(f, true); return r.ReadToEnd(); }

    TripChange? Compare(string p, Kept k, string text, bool there)
    {
        if (text == k.Text && there == k.There) return null;
        var was = TripRead.Facts(p, k.Text); var now = TripRead.Facts(p, text);
        var added = now.Where(f => !was.Any(w => w.Key == f.Key)).ToList(); var gone = was.Where(f => !now.Any(w => w.Key == f.Key)).Select(f => f.Words).ToList();
        var hidden = TripRead.Hidden(text) && !TripRead.Hidden(k.Text);
        // the way it's written changed, or something that doesn't matter here: that's the new "as you know it"
        if (added.Count == 0 && gone.Count == 0 && !hidden) { k.Text = text; k.There = there; return null; }
        var project = saved.Projects.Where(f => GuardPaths.Within(p, f)).OrderByDescending(f => f.Length).FirstOrDefault() ?? "";
        return new(p, TripRead.Owner(p), project.Replace('\\', '/').TrimEnd('/').Split('/')[^1], added, gone, hidden, Time.Now, by(p));
    }

    /// "That's fine": this is how it should be from now on.
    public void Fine(string p) { lock (gate) { open.Remove(p); try { var there = File.Exists(p); saved.Files[p] = new() { Text = there ? Read(p) : "", There = there, At = Time.Now }; } catch { } Save(); } Changed?.Invoke(); }

    /// Triage changed this file itself (you pressed Connect): only when nothing else in it is waiting for you.
    public void Mine(string p) { bool waiting; lock (gate) waiting = open.ContainsKey(p) || !saved.Files.Keys.Any(k => k.Equals(p, StringComparison.OrdinalIgnoreCase)); if (!waiting) Fine(p); }

    /// "Put it back": the file as you last knew it. What's there now is kept beside it. null when it worked.
    public string? Back(string p)
    {
        lock (gate)
        {
            if (!saved.Files.TryGetValue(p, out var k)) return "Triage has no earlier copy of this one.";
            try
            {
                var now = File.Exists(p) ? Read(p) : null; if (now != null) File.WriteAllText(p + ".changed", now);
                if (!k.There) { if (now != null) File.Delete(p); }
                // Claude Code keeps its own notes in this one all day long: only the connectors in it go back
                else if (Path.GetFileName(p) == ".claude.json" && now != null && JsonNode.Parse(now) is JsonObject cur && JsonNode.Parse(k.Text) is JsonObject old)
                {
                    void Put(JsonObject to, JsonObject? from) { if (from?["mcpServers"] is { } m) to["mcpServers"] = m.DeepClone(); else to.Remove("mcpServers"); }
                    Put(cur, old); if (cur["projects"] is JsonObject ps) foreach (var (f, v) in ps.ToList()) if (v is JsonObject e) Put(e, (old["projects"] as JsonObject)?[f] as JsonObject);
                    File.WriteAllText(p, cur.ToJsonString(new JsonSerializerOptions { WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping }));
                }
                else { Directory.CreateDirectory(Path.GetDirectoryName(p)!); File.WriteAllText(p, k.Text); }
            }
            catch (Exception e) { return e.Message; }
            open.Remove(p); seen.Remove(p);
        }
        Changed?.Invoke(); return null;
    }
}
