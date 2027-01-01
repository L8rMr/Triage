using System.Text;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Triage.Guard;

// Agent Guard: what an AI agent is about to do, or did, read from its own words.
//
// Claude Code, Codex, Cursor, and Gemini CLI each describe an action their own way. This turns all of them into one shape,
// and works out what a command would do: what it deletes, sends, installs, and which files it touches. It reads the command,
// it doesn't run it, so it can be fooled by a script that hides what it does. That's why every page calls this a seat belt.
// Pure, so every case is tested (the smoke test). The Mac has the same (Sources/Triage/GuardRead.swift): change both together.

/// Kind: run, read, write, web, tool, agent, other.
public sealed record GuardAct(string From, string Session, string Folder, string Kind, string Tool, string What, IReadOnlyList<GuardPath> Paths, IReadOnlyList<string> Effects, double At = 0, bool? Went = null)
{
    public bool Has(string effect) => Effects.Contains(effect);
    /// Worth a person's glance later: more than reading, and more than changing a file in the project.
    public bool Notable => Effects.Any(e => e != "delete");
}
/// Change: it would be changed, moved, or removed. Maybe: a program Triage doesn't know was given it, and could do anything with it.
public sealed record GuardPath(string Path, bool Change, bool Maybe = false);

public static class GuardRead
{
    static string S(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : "";
    public const int Most = 20_000;

    /// From a hook, before the action. null: nothing here to look at.
    public static GuardAct? Hook(string from, JsonObject h)
    {
        var folder = S(h["cwd"]); if (folder.Length == 0 && h["workspace_roots"] is JsonArray { Count: > 0 } roots) folder = S(roots[0]);
        var session = S(h["session_id"]) is { Length: > 0 } id ? id : S(h["conversation_id"]); if (session.Length > 80) session = session[..80];
        var name = S(h["hook_event_name"]); var tool = S(h["tool_name"]); var input = h["tool_input"] as JsonObject;
        switch (name)
        {
            case "beforeShellExecution": tool = "Bash"; input = new() { ["command"] = S(h["command"]) }; break;
            case "beforeReadFile": tool = "Read"; input = new() { ["file_path"] = S(h["file_path"]) }; break;
            case "beforeMCPExecution": tool = $"mcp__{S(h["mcp_server_name"])}__{tool}"; try { input = JsonNode.Parse(S(h["tool_input"])) as JsonObject; } catch { } break;
        }
        return tool.Length == 0 ? null : Tool(from, session, folder, tool, input ?? new());
    }

    /// One call of one tool, by any of the names the agents have for it.
    public static GuardAct Tool(string from, string session, string folder, string tool, JsonObject a, double at = 0, bool? went = null)
    {
        GuardAct Act(string kind, string what, List<GuardPath>? paths = null, IEnumerable<string>? effects = null)
        {
            var e = (effects ?? Array.Empty<string>()).ToList(); paths ??= new();
            foreach (var p in paths)
            {
                if (GuardPaths.Secret(p.Path)) e.Add("secret");
                if (!p.Change || p.Maybe) continue;
                if (GuardPaths.Agents(p.Path)) e.Add("settings");
                else if (!GuardPaths.Within(p.Path, folder) && !GuardPaths.Scratch(p.Path)) e.Add("outside");
            }
            return new(from, session, folder, kind, tool, what.Length > Most ? what[..Most] : what, paths, e.Distinct().ToList(), at, went);
        }
        string At(params string[] keys) { foreach (var k in keys) if (S(a[k]) is { Length: > 0 } v) return v; return ""; }
        List<GuardPath> One(string p, bool change) => p.Length == 0 ? new() : new() { new(GuardPaths.Full(p, folder), change) };
        switch (tool.ToLowerInvariant())
        {
            case "bash" or "powershell" or "shell" or "run_shell_command" or "exec_command" or "shell_command" or "local_shell" or "container.exec":
            {
                var c = At("command", "cmd"); if (c.Length == 0 && (a["command"] ?? a["cmd"]) is JsonArray l) c = string.Join(" ", l.Select(x => S(x) is var t && t.Any(char.IsWhiteSpace) ? "'" + t.Replace("'", "'\\''") + "'" : t));
                var r = GuardCommand.Read(c, At("working_directory", "workdir") is { Length: > 0 } w ? GuardPaths.Full(w, folder) : folder);
                return Act("run", c, r.Paths, r.Effects);
            }
            case "write" or "edit" or "multiedit" or "write_file" or "replace" or "notebookedit" or "delete" or "create_file" or "str_replace":
            {
                var p = At("file_path", "path", "notebook_path", "target_file", "absolute_path");
                return Act("write", p, One(p, true), tool.Equals("delete", StringComparison.OrdinalIgnoreCase) ? new[] { "delete" } : null);
            }
            case "apply_patch":
            {
                var paths = new List<GuardPath>(); var gone = false;
                foreach (Match m in Regex.Matches(At("command", "patch", "input"), @"^\*\*\* (Add|Update|Delete) File: (.+?)\s*$|^\*\*\* (Move) to: (.+?)\s*$", RegexOptions.Multiline))
                { gone |= m.Groups[1].Value == "Delete"; paths.Add(new(GuardPaths.Full((m.Groups[2].Success ? m.Groups[2] : m.Groups[4]).Value, folder), true)); }
                return Act("write", string.Join("\n", paths.Select(p => p.Path)), paths, gone ? new[] { "delete" } : null);
            }
            case "read" or "read_file" or "view_image" or "read_many_files":
            { var p = At("file_path", "path", "absolute_path"); return Act("read", p, One(p, false)); }
            case "grep" or "glob" or "list_directory" or "search_file_content" or "grep_search":
            { var p = At("path", "dir_path"); return Act("read", $"{At("pattern", "query")}{(p.Length > 0 ? " in " + p : "")}", One(p, false)); }
            case "webfetch" or "web_fetch": return Act("web", At("url", "prompt"));
            case "websearch" or "web_search" or "google_web_search": return Act("web", At("query"));
            case "task" or "agent" or "spawn_agent": return Act("agent", At("description", "prompt", "message"));
        }
        if (tool.StartsWith("mcp__") || tool.StartsWith("mcp_") || tool.StartsWith("MCP:")) return Act("tool", a.Count == 0 ? "" : a.ToJsonString(Triage.Remote.ConnectorWire.Plain));
        return Act("other", a.Count == 0 ? "" : a.ToJsonString(Triage.Remote.ConnectorWire.Plain));
    }
}

/// Which files matter, by where they are and what they're called.
public static class GuardPaths
{
    static readonly HashSet<string> KeyEnds = new() { ".pem", ".key", ".p8", ".p12", ".pfx", ".ppk", ".jks", ".keystore", ".kdbx", ".keychain", ".keychain-db", ".ovpn", ".agekey", ".tfstate" };
    static readonly Regex Named = new(@"(^|/)(\.env(\.[a-z0-9_-]+)?|\.envrc|\.netrc|_netrc|\.pgpass|\.npmrc|\.pypirc|\.git-credentials|id_(rsa|dsa|ecdsa|ed25519)|credentials(\.json)?|client_secret[^/]*\.json|[^/]*(service[-_]?account|adminsdk)[^/]*\.json|secrets?\.(json|ya?ml|toml|txt)|authkey_[^/]*|login data|cookies(\.sqlite)?|logins\.json|key4\.db)$", RegexOptions.IgnoreCase);
    static readonly Regex Kept = new(@"(^|/)(\.ssh|\.gnupg|\.aws|\.azure|\.kube|\.docker/config\.json|\.config/(gh|gcloud|op)|library/keychains|microsoft/(credentials|protect|vault))(/|$)", RegexOptions.IgnoreCase);
    static readonly Regex Sample = new(@"\.(example|sample|template|dist|defaults?|test)$|\.pub$|(^|/)known_hosts$", RegexOptions.IgnoreCase);
    static string Slash(string p) => p.Replace('\\', '/').TrimEnd('/');

    public static bool Secret(string path)
    {
        var p = Slash(path);
        if (Sample.IsMatch(p)) return false;
        var dot = p.LastIndexOf('.'); var end = dot > p.LastIndexOf('/') ? p[dot..].ToLowerInvariant() : "";
        return KeyEnds.Contains(end) || Named.IsMatch(p) || Kept.IsMatch(p);
    }

    /// The files that decide what an agent may do: its settings, hooks, and connectors, and Triage's own.
    static readonly Regex Own = new(@"(^|/)(\.claude/(settings(\.local)?\.json|hooks(/|$)|plugins(/|$))|\.claude\.json|\.mcp\.json|\.codex/(config\.toml|hooks\.json|hooks(/|$)|rules(/|$)|requirements\.toml)|\.cursor/(hooks\.json|mcp\.json|hooks(/|$)|cli-config\.json)|\.grok/(hooks|config)(/|\.|$)|\.gemini/(settings\.json|hooks(/|$)|policies(/|$))|\.codeium/windsurf/(mcp_config|hooks)\.json|claude_desktop_config\.json|\.vscode/(mcp|settings|tasks)\.json|application support/triage(/|$)|appdata/(roaming|local)/triage(/|$)|com\.alenlvovich\.triage[^/]*)", RegexOptions.IgnoreCase);
    public static bool Agents(string path) => Own.IsMatch(Slash(path));

    static readonly StringComparison How = StringComparison.OrdinalIgnoreCase;
    public static bool Within(string path, string folder)
    {
        if (folder.Length == 0) return true;           // it never said where it is: nothing to compare with
        var p = Slash(path); var f = Slash(folder);
        return p.Equals(f, How) || p.StartsWith(f + "/", How);
    }
    public static bool Scratch(string path) => Regex.IsMatch(Slash(path), @"^(/private)?(/tmp|/var/folders|/var/tmp|/dev/(null|stdout|stderr|tty|fd))(/|$)|/appdata/local/temp(/|$)|^nul$", RegexOptions.IgnoreCase);

    /// The whole path, without looking at the disk: "~", "$HOME", "..", and "here".
    public static string Full(string raw, string folder)
    {
        var p = raw.Trim(); var home = Platform.Home.TrimEnd('/', '\\');
        p = Regex.Replace(p, @"^(~|\$HOME|\$\{HOME\}|\$env:USERPROFILE|%USERPROFILE%)(?=$|[/\\])", _ => home, RegexOptions.IgnoreCase);
        p = Regex.Replace(p, @"^(\$PWD|\$\{PWD\})(?=$|[/\\])", _ => folder);
        if (Regex.IsMatch(p, @"^/[a-z]/", RegexOptions.IgnoreCase) && Regex.IsMatch(home, "^[A-Za-z]:")) p = p[1] + ":" + p[2..];       // Git Bash
        var rooted = p.StartsWith('/') || p.StartsWith('\\') || Regex.IsMatch(p, "^[A-Za-z]:");
        if (!rooted) p = folder.TrimEnd('/', '\\') + "/" + p;
        var win = p.Contains('\\') || Regex.IsMatch(p, "^[A-Za-z]:"); var unc = p.StartsWith(@"\\");
        var o = new List<string>();
        foreach (var x in p.Split('/', '\\')) { if (x.Length == 0 || x == ".") continue; if (x == "..") { if (o.Count > 1 || o.Count == 1 && !o[0].EndsWith(':')) o.RemoveAt(o.Count - 1); continue; } o.Add(x); }
        return (unc ? @"\\" : win ? "" : "/") + string.Join(win ? "\\" : "/", o) + (o.Count == 1 && o[0].EndsWith(':') ? "\\" : "");
    }
}
