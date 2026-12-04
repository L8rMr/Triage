using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage.Remote;

/// "Connect your AI". A new user shouldn't have to know their agent can run `triage notify`. This finds the AI tools on
/// this PC and, with one OK, tells each of them: a short marked block in the tool's own instruction file (the file the
/// person would edit by hand), and for Claude Code also its built-in Notification hook, which fires on permission prompts
/// and questions on its own. Disconnect takes exactly that back out, nothing else.
public sealed record AiTool(string Id, string Name, string Home, string? File, string Hint);

public static class AiConnect
{
    public const string Begin = "<!-- triage:ai-alerts -->";
    public const string End = "<!-- /triage:ai-alerts -->";
    public const string AskedKey = "ai.connectAsked";

    /// The user's folder (tests point it somewhere else).
    public static string UserHome { get; set; } = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    /// The program the agent runs; the app sets it to its own exe.
    public static string Exe { get; set; } = Environment.ProcessPath ?? @"C:\Program Files\Triage\Triage.exe";

    static string P(params string[] parts) => Path.Combine(new[] { UserHome }.Concat(parts).ToArray());

    public static IReadOnlyList<AiTool> All => new[]
    {
        new AiTool("claude", "Claude Code", P(".claude"), P(".claude", "CLAUDE.md"),
            "Its permission prompts and questions alert your iPhone on their own, and it knows to call you for sign-ins and payments."),
        new AiTool("codex", "Codex", P(".codex"), P(".codex", "AGENTS.md"), "Added to its global AGENTS.md."),
        new AiTool("gemini", "Gemini CLI", P(".gemini"), P(".gemini", "GEMINI.md"), "Added to its global GEMINI.md."),
        new AiTool("windsurf", "Windsurf", P(".codeium", "windsurf"), P(".codeium", "windsurf", "memories", "global_rules.md"), "Added to its global rules."),
        new AiTool("cursor", "Cursor", P(".cursor"), null,
            "Cursor keeps its rules inside the app: copy the line below into Cursor Settings › Rules › User Rules."),
    };

    public static List<AiTool> Found() => All.Where(t => Directory.Exists(t.Home)).ToList();
    public static List<AiTool> Connectable() => Found().Where(t => t.File != null).ToList();

    public static bool IsConnected(AiTool t)
    {
        if (t.File == null || !System.IO.File.Exists(t.File)) return false;
        try { return System.IO.File.ReadAllText(t.File).Contains(Begin); } catch { return false; }
    }

    static string Cmd => Exe.Replace('\\', '/');

    public static string Block =>
        $"{Begin}\n" +
        "## Reaching me on my iPhone (Triage)\n" +
        "When you can't go on without me (a password or sign-in, a 2FA code, a payment, an Allow or permission button, or a question only I can answer), run:\n\n" +
        $"    \"{Cmd}\" notify \"<one short line saying what you need>\"\n\n" +
        "It buzzes my iPhone, and tapping it opens this computer's screen so I can do my part. Send it once per stop, then wait; don't repeat it while you wait.\n" +
        $"{End}";

    /// The same instruction as one line, for tools we can't write to.
    public static string Line => $"When you need me (a password, a 2FA code, a payment, an Allow button, a question), run: \"{Cmd}\" notify \"<what you need>\"";

    public static bool Connect(AiTool t)
    {
        if (t.File == null || !WriteBlock(t.File)) return false;
        if (t.Id == "claude") SetClaudeHook(true);
        return true;
    }

    public static void Disconnect(AiTool t)
    {
        if (t.File != null) RemoveBlock(t.File);
        if (t.Id == "claude") SetClaudeHook(false);
    }

    /// Connects every tool it can write to; returns a sentence for Settings.
    public static string ConnectAll()
    {
        var done = new List<string>(); var failed = new List<string>();
        foreach (var t in Connectable()) (Connect(t) ? done : failed).Add(t.Name);
        Store.Set(AskedKey, true);
        if (done.Count == 0 && failed.Count == 0) return "No AI tools found on this PC yet. Copy the line below into any agent's instructions.";
        var s = done.Count > 0 ? $"Connected {List(done)}." : "";
        if (failed.Count > 0) s += $" Couldn't write to {List(failed)}; copy the line below instead.";
        return s.Trim();
    }

    public static string List(IList<string> a) => a.Count <= 1 ? string.Join("", a) : string.Join(", ", a.Take(a.Count - 1)) + " and " + a[^1];

    /// Once a phone is paired and there's an AI tool here that isn't connected, the app may ask a single time.
    public static bool ShouldAsk() =>
        !Store.Bool(AskedKey) && RemoteServer.Shared.Devices.Count > 0 && Connectable() is { Count: > 0 } c && !c.Any(IsConnected);

    // MARK: instruction files: one marked block, replaced in place, nothing else touched

    public static bool WriteBlock(string path)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var s = (System.IO.File.Exists(path) ? Stripped(System.IO.File.ReadAllText(path)) : "").TrimEnd('\r', '\n');
            if (s.Length > 0) s += "\n\n";
            System.IO.File.WriteAllText(path, s + Block + "\n");
            return true;
        }
        catch { return false; }
    }

    public static void RemoveBlock(string path)
    {
        try
        {
            if (!System.IO.File.Exists(path)) return;
            var s = System.IO.File.ReadAllText(path);
            if (!s.Contains(Begin)) return;
            var o = Stripped(s);
            while (o.EndsWith("\n\n")) o = o[..^1];
            if (o.Trim().Length == 0) System.IO.File.Delete(path); else System.IO.File.WriteAllText(path, o);
        }
        catch { }
    }

    static string Stripped(string s)
    {
        var a = s.IndexOf(Begin, StringComparison.Ordinal);
        if (a < 0) return s;
        var b = s.IndexOf(End, a, StringComparison.Ordinal);
        if (b < 0) return s;
        var upper = b + End.Length;
        if (upper < s.Length && s[upper] == '\r') upper++;
        if (upper < s.Length && s[upper] == '\n') upper++;
        return s.Remove(a, upper - a);
    }

    // MARK: Claude Code's Notification hook, merged into ~/.claude/settings.json

    /// Adds (or removes) only our own hook entry. A settings file that isn't plain JSON is left alone.
    public static bool SetClaudeHook(bool on)
    {
        var path = P(".claude", "settings.json");
        try
        {
            JsonObject root;
            if (System.IO.File.Exists(path) && new FileInfo(path).Length > 0)
            {
                var text = System.IO.File.ReadAllText(path);
                if (JsonNode.Parse(text) is not JsonObject o) return false;
                root = o;
                var backup = path + ".before-triage";
                if (!System.IO.File.Exists(backup)) System.IO.File.WriteAllText(backup, text);
            }
            else if (!on) return true;
            else root = new JsonObject();

            var hooks = root["hooks"] as JsonObject ?? new JsonObject();
            var list = new JsonArray();
            if (hooks["Notification"] is JsonArray old)
                foreach (var e in old.ToList()) if (e != null && !IsOurs(e)) list.Add(e.DeepClone());
            if (on)
                list.Add(new JsonObject
                {
                    ["matcher"] = "permission_prompt|idle_prompt|elicitation_dialog",
                    ["hooks"] = new JsonArray(new JsonObject { ["type"] = "command", ["command"] = $"\"{Cmd}\" notify --from \"Claude Code\"" }),
                });
            if (list.Count == 0) hooks.Remove("Notification"); else hooks["Notification"] = list;
            if (hooks.Count == 0) root.Remove("hooks"); else root["hooks"] = hooks;
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            System.IO.File.WriteAllText(path, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
            return true;
        }
        catch { return false; }
    }

    static bool IsOurs(JsonNode entry)
    {
        if (entry["hooks"] is not JsonArray hs) return false;
        foreach (var h in hs)
        {
            var c = h?["command"]?.GetValue<string>() ?? "";
            if (c.Contains(" notify") && (c.Contains("Triage.exe", StringComparison.OrdinalIgnoreCase) || c.Contains("triage.cmd", StringComparison.OrdinalIgnoreCase))) return true;
        }
        return false;
    }
}
