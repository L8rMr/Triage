using System.Text.Json;
using System.Text.Json.Nodes;
using Triage.Remote;

namespace Triage.Guard;

/// Puts `triage guard` into each agent's own hooks, and takes exactly that back out. Everything else in the file stays.
public static class GuardSetup
{
    static string P(params string[] p) => Path.Combine(new[] { AiConnect.UserHome }.Concat(p).ToArray());
    public static string File_(string id) => id switch { "claude" => P(".claude", "settings.json"), "codex" => P(".codex", "hooks.json"), "cursor" => P(".cursor", "hooks.json"), _ => P(".gemini", "settings.json") };
    public static List<(string Id, string Name)> Found() => GuardSay.Agents.Where(a => Directory.Exists(Path.GetDirectoryName(File_(a.Id)))).ToList();

    /// Which agents couldn't be set up, and why.
    public static Dictionary<string, string> Trouble { get; } = new();

    /// set: on for all but the ones you skipped. null: off everywhere.
    public static void Apply(GuardSet? set)
    {
        foreach (var (id, _) in Found())
        {
            var why = Put(id, set != null && !set.Skip.Contains(id) && set.Anything ? set : null);
            lock (Trouble) if (why == null) Trouble.Remove(id); else Trouble[id] = why;
        }
    }
    public static bool On(string id)
    {
        try { return (JsonNode.Parse(System.IO.File.ReadAllText(File_(id))) as JsonObject)?["hooks"] is JsonObject h && new[] { "PreToolUse", "BeforeTool", "beforeShellExecution" }.Any(k => h[k] is JsonArray l && l.Any(e => e != null && AiConnect.IsGuard(e))); }
        catch { return false; }
    }

    /// Looking at files is most of what agents do: Claude Code only stops for it when a rule is about reading.
    static string Matcher(GuardSet s) => "Bash|PowerShell|Write|Edit|MultiEdit|NotebookEdit|mcp__.*" + (s.Reads ? "|Read|Grep|Glob" : "") + (s.Words.Count > 0 ? "|WebFetch" : "");

    static string? Put(string id, GuardSet? s)
    {
        var file = File_(id);
        try
        {
            var text = System.IO.File.Exists(file) ? System.IO.File.ReadAllText(file) : "";
            if (text.Trim().Length == 0 && s == null) return null;
            JsonObject? root = null; try { root = text.Trim().Length == 0 ? new() : JsonNode.Parse(text) as JsonObject; } catch { }
            if (root == null) return s == null && !text.Contains("triage-guard") ? null : $"Its settings file couldn't be read, so Triage left it alone: {Platform.Tilde(file)}";
            var hooks = root["hooks"] as JsonObject; if (hooks == null) root["hooks"] = hooks = new JsonObject();
            var cmd = s == null ? "" : AiConnect.HookCommand("triage-guard.cmd", "guard", id);
            JsonObject Nested(string? matcher, long timeout) { var o = new JsonObject(); if (matcher != null) o["matcher"] = matcher; o["hooks"] = new JsonArray(new JsonObject { ["type"] = "command", ["command"] = cmd, ["timeout"] = timeout }); return o; }
            JsonObject Flat(string? matcher = null) { var o = new JsonObject { ["command"] = cmd, ["timeout"] = 3600 }; if (matcher != null) o["matcher"] = matcher; return o; }
            switch (id)
            {
                case "claude": AiConnect.PutHook(hooks, "PreToolUse", s == null ? null : Nested(Matcher(s), 3600)); break;
                case "codex": AiConnect.PutHook(hooks, "PreToolUse", s == null ? null : Nested(null, 3600)); break;        // one that never changes: Codex asks you to trust it again each time it does
                case "gemini": AiConnect.PutHook(hooks, "BeforeTool", s == null ? null : Nested(null, 3_600_000)); break;
                default:
                    if (s != null) root["version"] ??= 1;
                    AiConnect.PutHook(hooks, "beforeShellExecution", s == null ? null : Flat()); AiConnect.PutHook(hooks, "beforeMCPExecution", s == null ? null : Flat());
                    AiConnect.PutHook(hooks, "beforeReadFile", s is { Reads: true } ? Flat() : null); AiConnect.PutHook(hooks, "preToolUse", s == null ? null : Flat("Write|Delete")); break;
            }
            if (hooks.Count == 0) root.Remove("hooks");
            var bare = root.Count == 0 || id == "cursor" && root.Count == 1 && root["version"] != null;
            var now = root.ToJsonString(AiConnect.Pretty); if (now == text) return null;
            AiConnect.Before(file);
            if (bare && s == null) System.IO.File.Delete(file);
            else { var bak = file + ".before-triage"; if (text.Length > 0 && !System.IO.File.Exists(bak)) System.IO.File.WriteAllText(bak, text); System.IO.File.WriteAllText(file, now); }
            AiConnect.After(file);
            return null;
        }
        catch (Exception e) { return e.Message; }
    }
}
