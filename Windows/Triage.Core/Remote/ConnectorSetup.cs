using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Triage.Remote;

// Putting Triage in an AI app's own list of connectors, and taking it out again.
//
// Each app keeps that list in its own settings file. Triage adds one entry called "triage" and removes just that one. The
// first time it changes a file it leaves a copy beside it. A file it can't read is left alone, and the page offers the same
// lines to paste. The Mac has the same (Sources/Triage/ConnectorSetup.swift): change both together.

/// Way: "json" (File, Key), "toml" (File), or "claude" (Claude Code's own command).
public sealed record ConnectorApp(string Id, string Name, string[] Home, string Way, string File, string Key, string After);

public static class ConnectorSetup
{
    static string H => Platform.Home;
    static string Local => Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    static string Roaming => Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);

    /// Claude keeps its file in one of three places, depending on how it was installed: the one that's there, else the usual one.
    static string ClaudeDir()
    {
        var all = new List<string> { Path.Combine(Local, "Claude-Data") };
        try { all.AddRange(Directory.GetDirectories(Path.Combine(Local, "Packages"), "*Claude*").Select(p => Path.Combine(p, "LocalCache", "Roaming", "Claude"))); } catch { }
        all.Add(Path.Combine(Roaming, "Claude"));
        return all.Where(Directory.Exists).OrderByDescending(d => { try { return System.IO.File.GetLastWriteTimeUtc(Path.Combine(d, "claude_desktop_config.json")); } catch { return DateTime.MinValue; } }).FirstOrDefault() ?? all[0];
    }

    public static List<ConnectorApp> All()
    {
        var claude = ClaudeDir();
        return new()
        {
            new("claude-desktop", "Claude", new[] { claude, Path.Combine(Local, "AnthropicClaude") }, "json", Path.Combine(claude, "claude_desktop_config.json"), "mcpServers", "Quit Claude and open it again to start using it."),
            new("claude", "Claude Code", new[] { Path.Combine(H, ".claude") }, "claude", "", "", "It's there the next time you start Claude Code."),
            new("codex", "Codex", new[] { Path.Combine(H, ".codex") }, "toml", Path.Combine(H, ".codex", "config.toml"), "", "It's there the next time you start Codex."),
            new("cursor", "Cursor", new[] { Path.Combine(H, ".cursor") }, "json", Path.Combine(H, ".cursor", "mcp.json"), "mcpServers", "If Cursor asks, turn on Triage in its settings, under MCP."),
            new("gemini", "Gemini CLI", new[] { Path.Combine(H, ".gemini") }, "json", Path.Combine(H, ".gemini", "settings.json"), "mcpServers", "It's there the next time you start Gemini CLI."),
            new("windsurf", "Windsurf", new[] { Path.Combine(H, ".codeium", "windsurf") }, "json", Path.Combine(H, ".codeium", "windsurf", "mcp_config.json"), "mcpServers", "Open Windsurf again to start using it."),
            new("vscode", "VS Code", new[] { Path.Combine(Roaming, "Code", "User") }, "json", Path.Combine(Roaming, "Code", "User", "mcp.json"), "servers", "VS Code asks whether you trust it the first time."),
        };
    }
    public static List<ConnectorApp> Found() => All().Where(a => a.Home.Any(Directory.Exists)).ToList();

    public static JsonObject Entry(string? id, string exe) => new() { ["command"] = exe, ["args"] = new JsonArray((id == null ? new[] { "mcp" } : new[] { "mcp", "--as", id }).Select(x => (JsonNode)x).ToArray()) };

    static bool Ours(JsonNode? e) => e is JsonObject o && o["args"] is JsonArray { Count: > 0 } a && a[0]?.ToString() == "mcp";
    static JsonObject? Open(string f) { try { return JsonNode.Parse(System.IO.File.ReadAllText(f)) as JsonObject; } catch { return null; } }
    public static bool Has(ConnectorApp a) => a.Way switch
    {
        "json" => Ours((Open(a.File)?[a.Key] as JsonObject)?["triage"]),
        "toml" => TryText(a.File)?.Contains(Begin) == true,
        _ => Ours((Open(Path.Combine(H, ".claude.json"))?["mcpServers"] as JsonObject)?["triage"]),
    };
    static string? TryText(string f) { try { return System.IO.File.ReadAllText(f); } catch { return null; } }

    /// null when it worked, otherwise what to say. Takes a few seconds for Claude Code, so not on the window's thread.
    public static string? Change(ConnectorApp a, bool on, string exe)
    {
        if (!Apply(a, on, exe)) return $"Triage couldn't change {a.Name}'s settings. You can add it yourself with the lines below.";
        if (on) { ConnectorStore.Shared.Met(a.Id, a.Name, null); ConnectorStore.Shared.Turn(true); }
        return null;
    }
    static bool Apply(ConnectorApp a, bool on, string exe)
    {
        switch (a.Way)
        {
            case "json":
                var e = on ? Entry(a.Id, exe) : null;
                if (e != null && a.Key == "servers") e["type"] = "stdio";
                return EditJson(a.File, a.Key, e);
            case "toml": return EditToml(a.File, on ? exe : null, a.Id);
            default:
                if (ClaudeExe() is not { } claude) return false;
                AiConnect.Before(a.File);
                Tool(claude, "mcp remove --scope user triage");
                if (on) Tool(claude, $"mcp add --scope user triage -- \"{exe}\" mcp --as {a.Id}");
                AiConnect.After(a.File);
                return Has(a) == on;
        }
    }

    /// Adds, replaces, or removes just our entry; everything else in the file stays.
    public static bool EditJson(string f, string key, JsonObject? e)
    {
        var old = TryText(f); JsonObject root;
        if (!string.IsNullOrWhiteSpace(old))
        {
            try { if (JsonNode.Parse(old) is not JsonObject o) return false; root = o; } catch { return false; }        // comments, say: not ours to rewrite
        }
        else if (e == null) return true;
        else if (old == null && System.IO.File.Exists(f)) return false;
        else root = new();
        if (root[key] is { } x and not JsonObject) return false;
        var list = root[key] as JsonObject;
        if (e == null && list?["triage"] == null) return true;
        if (list == null) root[key] = list = new();
        list.Remove("triage");
        if (e != null) list["triage"] = e; else if (list.Count == 0) root.Remove(key);
        return Write(f, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping }) + "\n", old);
    }

    public const string Begin = "# triage:connector", End = "# /triage:connector";
    public static bool EditToml(string f, string? exe, string id)
    {
        var old = TryText(f); if (old == null && System.IO.File.Exists(f)) return false;
        var s = Regex.Replace(old ?? "", @"# triage:connector\r?\n.*?# /triage:connector\r?\n?", "", RegexOptions.Singleline);
        if (exe != null)
        {
            if (Regex.IsMatch(s, @"^\s*\[mcp_servers\.(""triage""|triage)\]", RegexOptions.Multiline) || exe.Contains('\'')) return false;      // one of their own by that name
            var nl = s.Contains("\r\n") ? "\r\n" : "\n";
            s = s.TrimEnd('\r', '\n'); if (s.Length > 0) s += nl + nl;
            s += string.Join(nl, Begin, "[mcp_servers.triage]", $"command = '{exe}'", $"args = ['mcp', '--as', '{id}']", "tool_timeout_sec = 90", End, "");
        }
        return s == (old ?? "") || Write(f, s, old);
    }

    static bool Write(string f, string text, string? old)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(f)!); AiConnect.Before(f);
            if (old != null && !System.IO.File.Exists(f + ".before-triage")) System.IO.File.Copy(f, f + ".before-triage");
            // a link to a file kept elsewhere stays a link
            var real = new FileInfo(f) is { Exists: true, LinkTarget: not null } i ? i.ResolveLinkTarget(true)?.FullName ?? f : f;
            var tmp = real + ".triage-new";
            System.IO.File.WriteAllText(tmp, text, new UTF8Encoding(false));
            if (System.IO.File.Exists(real)) System.IO.File.Replace(tmp, real, null); else System.IO.File.Move(tmp, real);
            AiConnect.After(f);
            return true;
        }
        catch { return false; }
    }

    static string? ClaudeExe() => new[]
    {
        Path.Combine(H, ".local", "bin", "claude.exe"), Path.Combine(H, ".claude", "local", "claude.exe"), Path.Combine(Roaming, "npm", "claude.cmd"),
        Path.Combine(Local, "Microsoft", "WinGet", "Links", "claude.exe"), Path.Combine(H, ".bun", "bin", "claude.exe"),
    }.FirstOrDefault(System.IO.File.Exists);
    static void Tool(string exe, string args)
    {
        // a .cmd needs the command prompt to run it; the outer quotes are its own rule for a line with quotes in it
        if (exe.EndsWith(".cmd", StringComparison.OrdinalIgnoreCase)) Platform.Run(Path.Combine(Environment.SystemDirectory, "cmd.exe"), $"/d /s /c \"\"{exe}\" {args}\"", 30_000);
        else Platform.Run(exe, args, 30_000);
    }

    /// For any app that isn't on the list.
    public static string Lines(string exe) => new JsonObject { ["mcpServers"] = new JsonObject { ["triage"] = Entry(null, exe) } }.ToJsonString(new JsonSerializerOptions { WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping });
}
