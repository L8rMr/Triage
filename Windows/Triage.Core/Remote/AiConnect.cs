using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage.Remote;

/// "Connect your AI". A new user shouldn't have to know their agent can run `triage notify`. This finds the AI tools on
/// this PC and, with one OK, tells each of them: a short marked block in the tool's own instruction file (the file the
/// person would edit by hand), and for Claude Code also its built-in Notification hook, which fires on permission prompts
/// and questions on its own. Disconnect takes exactly that back out, nothing else.
public sealed record AiTool(string Id, string Name, string Home, string? File, string Hint, string? SkillDir = null);

public static class AiConnect
{
    public const string Begin = "<!-- triage:ai-alerts -->";
    public const string End = "<!-- /triage:ai-alerts -->";
    public const string AskedKey = "ai.connectAsked";

    /// The user's folder (tests point it somewhere else).
    public static string UserHome { get; set; } = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    /// The program the agent runs; the app sets it to its own exe.
    public static string Exe { get; set; } = Flavor.Exe;

    static string P(params string[] parts) => Path.Combine(new[] { UserHome }.Concat(parts).ToArray());

    public static IReadOnlyList<AiTool> All => new[]
    {
        new AiTool("claude", "Claude Code", P(".claude"), P(".claude", "CLAUDE.md"),
            "Gets the full triage-notify skill, and its permission prompts and questions alert your iPhone on their own.", P(".claude", "skills", "triage-notify")),
        new AiTool("codex", "Codex", P(".codex"), P(".codex", "AGENTS.md"),
            "Gets the full triage-notify skill, plus the short version in its global AGENTS.md.", P(".codex", "skills", "triage-notify")),
        new AiTool("gemini", "Gemini CLI", P(".gemini"), P(".gemini", "GEMINI.md"), "The rules for when and how to reach you, in its global GEMINI.md."),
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

    /// The same text ships in the Mac app (Sources/Triage/AIConnect.swift): change both together.
    public const string SkillTemplate = """""
---
name: triage-notify
description: Ping the user's iPhone through Triage when they ask you to ("ping me", "notify me", "text my phone when done", "test the alert"), or when you are blocked on something only they can do (a sign-in, a 2FA code, a CAPTCHA, a payment, an Allow or admin prompt, a decision that is theirs to make) or when they asked to be told when a long task finishes. Use it whenever you would otherwise stop and wait for the user while they may be away from this {COMPUTER}.
---

# Reaching the user on their iPhone (Triage)
{CUSTOM}
The user may have stepped away from this {COMPUTER}. Triage, running here, sends a notification to their paired iPhone. Tapping it opens this {COMPUTER}'s screen on the phone, so they can do their part (type a password, click Allow, approve a payment) from wherever they are.

## The command

    "{PATH}" notify "<what you need, one line>" --from "<your name>"

- `--from`: your tool's name ("Claude Code", "Codex", "Gemini CLI"). The alert's title becomes "<name> needs you".
- `--title "<short heading>"`: only when a different heading helps.
- Keep the message to one line, under about 100 characters, so it reads in full on the lock screen.
- Always use the full path above: your shell may not have Triage on its PATH.

What it answers, and what to do:

| Exit | Output | Meaning | Then |
|---|---|---|---|
| 0 | `Sent…` | On its way to the iPhone | Wait (see below) |
| 0 | `Queued…` | Triage isn't open; sent as soon as it is | Wait, and mention it in chat |
| 0 | `Held…` | It's the user's quiet hours; sent when they end | Wait. Don't resend |
| 75 | `triage: <reason>` | Not delivered (no iPhone reachable, or a limit below) | Say so in chat with the reason. Don't retry in a loop |
| 69 | `triage: Triage isn't running…` | Triage couldn't be started | Say so in chat |
| 64 | usage text | Empty message | Fix the command |

{QUIET}Limits: the same message is dropped if sent again within 60 seconds, and at most 20 alerts go out per 10 minutes.

If your sandbox refuses to run it (permission or network error), ask once to run it outside the sandbox. Triage also accepts the alert through this user's temp folder, which most sandboxes allow, so this is rarely needed.

## When the user asks you to, always

If the user asks you to ping them, to test this, or to remind them about something later, send it right away, even while they're at the keyboard. Their request comes before every rule below (quiet hours still apply; Triage handles those).

## Otherwise, ping when you're blocked on the person, and only then

{WHEN}

## Don't ping

- For progress updates, or questions you can settle with a sensible default.{DONT}
- For anything you can fix yourself: retry, read the docs, try another way first.
- While they're plainly at the keyboard and answering you in chat, unless they asked you to ping them. Ask in chat instead.
- More than once for the same wait. After pinging, wait (see below).
- With secrets or private content in the message. Never include passwords, one-time codes, tokens, API keys, card numbers or the text of private messages. Say what's needed, never the secret itself.

## Writing the message

Lead with what you need from them, then where. Make it something they can act on from the lock screen.

Good:
- `Sign in to GitHub in Chrome: it wants your 2FA code`
- `Click Allow on the Screen Recording prompt for Terminal`
- `Confirm the $49 Figma renewal in Chrome. I stopped before paying`
- `OK to delete 12 GB of old Docker images? Answer in chat`
- `Build done: all 214 tests pass. PR #42 is ready to review`
- `Failed: deploy stopped at database migration 0042. Details in chat`

Bad:
- `Need help`, `Error`, `Done`: too vague to act on.
- `Your code is 482913`: a secret.
- Three pings for one sign-in screen.

## After pinging

- Wait. Every minute or so, check whether they've acted: look at the screen or the state, or retry the step that was blocked.
- When the blocker clears, carry on without another ping. Don't ping to say you've resumed.
- If nothing changes for 15 minutes, you may send one reminder starting with `Still waiting:`. After that, keep waiting quietly and leave a clear note in chat.
- If they answer in chat instead, follow what they said.
""""";

    public const string BlockTemplate = """""
## Reaching me on my iPhone (Triage)
{CUSTOM_SHORT}When you're blocked on me and I may be away from this {COMPUTER}, run:

    "{PATH}" notify "<what you need, one line>" --from "<your name>"

Tapping the alert opens this {COMPUTER}'s screen on my phone so I can do my part.
- Always ping when I ask you to (including to test it or to remind me later).
- Otherwise ping only for: {WHEN_SHORT}.
- Never for progress updates, things you can fix yourself, or while I'm answering you in chat (unless I asked).{DONT_SHORT}
- One ping per wait. Then check every minute or so and carry on when it clears. At most one "Still waiting:" reminder after 15 minutes.
- Lead with what you need and where, e.g. "Click Allow on the Screen Recording prompt for Terminal". Never put passwords, codes, tokens or card numbers in it.
- Exit code 0 means sent (or queued until Triage opens). Anything else: tell me in chat, don't retry in a loop.
""""";

    static string Render(string t) => AiPrefs.Fill(t).Replace("{PATH}", Cmd).Replace("{COMPUTER}", "PC");
    public static string Skill => Render(SkillTemplate);
    public static string BlockFor(AiTool? t) =>
        $"{Begin}\n{Render(BlockTemplate)}{(t?.SkillDir != null ? "\n\nFull guidance: the triage-notify skill." : "")}\n{End}";

    /// The same instruction as one line, for tools we can't write to.
    public static string Line => $"When you need me (a password, a 2FA code, a payment, an Allow button, a question), run: \"{Cmd}\" notify \"<what you need>\"";

    public static bool Connect(AiTool t)
    {
        if (t.File == null || !WriteBlock(t.File, BlockFor(t))) return false;
        if (t.SkillDir != null) WriteSkill(t.SkillDir);
        if (t.Id == "claude") SetClaudeHook(true);
        if (t.Id == "codex") { CodexNote = SetCodexNotify(true); SetCodexHooks(true); }
        return true;
    }

    public static void Disconnect(AiTool t)
    {
        if (t.File != null) RemoveBlock(t.File);
        if (t.SkillDir != null) RemoveSkill(t.SkillDir);
        if (t.Id == "claude") SetClaudeHook(false);
        if (t.Id == "codex") { SetCodexNotify(false); SetCodexHooks(false); }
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

    public static string List(IList<string> a) => a.Count <= 1 ? string.Join("", a) : string.Join(", ", a.Take(a.Count - 1)) + (a.Count > 2 ? ", and " : " and ") + a[^1];

    /// Once a phone is paired and there's an AI tool here that isn't connected, the app may ask a single time.
    public static bool ShouldAsk() =>
        !Store.Bool(AskedKey) && RemoteServer.Shared.Devices.Count > 0 && Connectable() is { Count: > 0 } c && !c.Any(IsConnected);

    // MARK: instruction files: one marked block, replaced in place, nothing else touched

    public static bool WriteBlock(string path, string text)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var s = (System.IO.File.Exists(path) ? Stripped(System.IO.File.ReadAllText(path)) : "").TrimEnd('\r', '\n');
            if (s.Length > 0) s += "\n\n";
            Put(path, s + text + "\n");
            return true;
        }
        catch { return false; }
    }

    // MARK: the skill: its own folder, so it's ours to replace and to take away

    public static void WriteSkill(string dir)
    {
        try { Directory.CreateDirectory(dir); System.IO.File.WriteAllText(Path.Combine(dir, "SKILL.md"), Skill); } catch { }
    }

    public static void RemoveSkill(string dir)
    {
        try
        {
            var f = Path.Combine(dir, "SKILL.md");
            if (System.IO.File.Exists(f)) System.IO.File.Delete(f);
            if (Directory.Exists(dir) && !Directory.EnumerateFileSystemEntries(dir).Any()) Directory.Delete(dir);
        }
        catch { }
    }

    /// Tools connected by an older Triage (or before the command moved) get the current text and skill.
    public static void Upgrade()
    {
        foreach (var t in Found().Where(IsConnected))
        {
            var want = BlockFor(t);
            try { if (!System.IO.File.ReadAllText(t.File!).Contains(want)) WriteBlock(t.File!, want); } catch { }
            if (t.SkillDir != null)
            {
                var f = Path.Combine(t.SkillDir, "SKILL.md");
                try { if (!System.IO.File.Exists(f) || System.IO.File.ReadAllText(f) != Skill) WriteSkill(t.SkillDir); } catch { }
            }
            if (t.Id == "claude") SetClaudeHook(true);
            if (t.Id == "codex") { CodexNote = SetCodexNotify(true); SetCodexHooks(true); }
        }
    }

    // MARK: Codex's own hook: `notify` in ~/.codex/config.toml, run every time it finishes a turn and hands back to you

    public const string TomlMark = "# triage:ai-alerts";
    /// Set when Codex already runs a notify program of its own, which Triage leaves alone.
    public static string? CodexNote { get; private set; }

    /// null when done; a sentence when Codex already has a notify program of its own (left alone).
    public static string? SetCodexNotify(bool on)
    {
        var path = P(".codex", "config.toml");
        try
        {
            var text = System.IO.File.Exists(path) ? System.IO.File.ReadAllText(path) : "";
            var lines = text.Length == 0 ? new List<string>() : text.Split('\n').ToList();
            var ours = lines.FindIndex(l => l.Contains(TomlMark));
            var top = lines.FindIndex(l => l.TrimStart().StartsWith('['));          // only top-level keys count
            if (top < 0) top = lines.Count;
            var theirs = lines.Take(top).Any(l => System.Text.RegularExpressions.Regex.IsMatch(l, @"^\s*notify\s*=") && !l.Contains(TomlMark));
            var changed = false;
            if (ours >= 0) { lines.RemoveAt(ours); changed = true; }
            string? note = null;
            if (on && theirs) note = "Codex already runs its own notify program, so Triage left it alone. Codex still has the skill.";
            else if (on) { lines.Insert(0, $"notify = ['{Cmd.Replace("'", "")}', 'notify', '--auto', '--from', 'Codex']  {TomlMark}"); changed = true; }
            if (changed) { Directory.CreateDirectory(Path.GetDirectoryName(path)!); Put(path, string.Join("\n", lines)); }
            return note;
        }
        catch { return null; }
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
            if (o.Trim().Length == 0) { Before(path); System.IO.File.Delete(path); After(path); } else Put(path, o);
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
            PutHook(hooks, "Notification", on && AiPrefs.ClaudeMatcher is { } matcher ? new JsonObject
            {
                ["matcher"] = matcher,
                ["hooks"] = new JsonArray(new JsonObject { ["type"] = "command", ["command"] = $"\"{Cmd}\" notify --auto --from \"Claude Code\"" }),
            } : null);
            PutHook(hooks, "PermissionRequest", on && AiPrefs.Answer ? AskHook("Claude Code") : null);
            PutHook(hooks, "Stop", on && AiPrefs.Answer && AiPrefs.Reply ? AskHook("Claude Code") : null);
            if (hooks.Count == 0) root.Remove("hooks"); else root["hooks"] = hooks;
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var now = root.ToJsonString(Pretty);
            if (!System.IO.File.Exists(path) || System.IO.File.ReadAllText(path) != now) Put(path, now);
            return true;
        }
        catch { return false; }
    }

    internal static readonly JsonSerializerOptions Pretty = new() { WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    /// Waits for the phone: an hour at most, and it's always free to be answered at the computer meanwhile.
    static JsonObject AskHook(string from) => new()
    {
        ["hooks"] = new JsonArray(new JsonObject { ["type"] = "command", ["command"] = AskCommand(from), ["timeout"] = 3600 }),
    };

    /// A quoted path only works in Git Bash (what Claude Code runs hooks in): PowerShell takes it for a piece of text, and
    /// Codex's way in fails on it too. So the agents get a small command file in a folder whose path needs no quotes
    /// wherever that's possible, and the same line works in Git Bash, PowerShell, and cmd. The build tries all three.
    static string AskCommand(string from) => HookCommand("triage-ask.cmd", "ask", from == "Codex" ? "codex" : "claude");
    internal static string HookCommand(string name, string verb, string from)
    {
        var file = Path.Combine(UserHome, "AppData", "Local", "Triage", "bin", name);
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        var exe = Exe.Replace('/', '\\');
        foreach (var v in new[] { "LOCALAPPDATA", "USERPROFILE" })      // a name with accents in it would be garbled in a command file
            if (Environment.GetEnvironmentVariable(v) is { Length: > 3 } at && exe.StartsWith(at + "\\", StringComparison.OrdinalIgnoreCase)) { exe = $"%{v}%{exe[at.Length..]}"; break; }
        var text = $"@\"{exe}\" {verb} %*\r\n";
        if (!System.IO.File.Exists(file) || System.IO.File.ReadAllText(file) != text) System.IO.File.WriteAllText(file, text);
        var plain = Plain(file) ? file : Short(file) is { } s && Plain(s) ? s : null;
        if (from == "codex") return $"{plain ?? $"\"{file}\""} --from codex";
        if (from is "cursor" or "gemini") return $"{plain?.Replace('\\', '/') ?? $"& \"{file}\""} --from {from}";      // PowerShell
        return $"{(plain ?? $"\"{file}\"").Replace('\\', '/')} --from claude";
    }

    static bool Plain(string p) => System.Text.RegularExpressions.Regex.IsMatch(p, @"^[A-Za-z0-9:\\/._~-]+$");
    /// Windows' old 8-letter name for a path with spaces, where it keeps one.
    static string? Short(string p)
    {
        if (!OperatingSystem.IsWindows()) return null;
        var b = new char[1024]; var n = GetShortPathName(p, b, b.Length);
        return n > 0 && n < b.Length ? new string(b, 0, n) : null;
    }
    [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, EntryPoint = "GetShortPathNameW")] static extern int GetShortPathName(string p, [System.Runtime.InteropServices.Out] char[] b, int n);

    /// Ours goes last (or away); everything else in the list stays exactly where it was.
    internal static void PutHook(JsonObject hooks, string name, JsonObject? ours)
    {
        var list = new JsonArray();
        if (hooks[name] is JsonArray old) foreach (var e in old) if (e != null && !IsOurs(e)) list.Add(e.DeepClone());
        if (ours != null) list.Add(ours);
        if (list.Count == 0) hooks.Remove(name); else hooks[name] = list;
    }

    /// Codex keeps its hooks in ~/.codex/hooks.json, and asks you to look at new ones once before they run.
    public static bool SetCodexHooks(bool on)
    {
        var path = P(".codex", "hooks.json");
        try
        {
            var text = System.IO.File.Exists(path) ? System.IO.File.ReadAllText(path) : "";
            if (text.Trim().Length == 0 && !on) return true;
            if ((text.Trim().Length == 0 ? new JsonObject() : JsonNode.Parse(text)) is not JsonObject root) return false;
            var hooks = root["hooks"] as JsonObject;
            if (hooks == null) root["hooks"] = hooks = new JsonObject();
            PutHook(hooks, "PermissionRequest", on && AiPrefs.Answer ? AskHook("Codex") : null);
            PutHook(hooks, "Stop", on && AiPrefs.Answer && AiPrefs.Reply ? AskHook("Codex") : null);
            if (hooks.Count == 0) root.Remove("hooks");
            if (root.Count == 0) { if (System.IO.File.Exists(path)) { Before(path); System.IO.File.Delete(path); After(path); } return true; }
            var now = root.ToJsonString(Pretty);
            if (now != text) { Directory.CreateDirectory(Path.GetDirectoryName(path)!); Put(path, now); }
            return true;
        }
        catch { return false; }
    }

    static bool IsOurs(JsonNode entry)
    {
        // most agents keep a list inside each entry; Cursor's entry is the command itself
        foreach (var h in entry["hooks"] is JsonArray hs ? hs.ToList() : new() { entry })
        {
            var c = (h as JsonObject)?["command"] is JsonValue v && v.TryGetValue<string>(out var t) ? t : "";
            if (c.Contains("triage-ask.cmd", StringComparison.OrdinalIgnoreCase) || c.Contains("triage-guard.cmd", StringComparison.OrdinalIgnoreCase) || System.Text.RegularExpressions.Regex.IsMatch(c, @"TRIAGE~\d\.CMD""? --from (claude|codex|cursor|gemini)$", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) return true;
            if ((c.Contains(" notify") || c.Contains(" ask --from")) && (c.Contains("Triage.exe", StringComparison.OrdinalIgnoreCase) || c.Contains("triage.cmd", StringComparison.OrdinalIgnoreCase))) return true;
        }
        return false;
    }
    /// In the places only the guard uses (before each action), any of ours is the guard's.
    internal static bool IsGuard(JsonNode entry) => IsOurs(entry);

    /// Agent Guard watches these files: it's told when it's Triage itself that's changing one.
    public static Action<string> Before = _ => { }, After = _ => { };
    static void Put(string path, string text) { Before(path); System.IO.File.WriteAllText(path, text); After(path); }
}
