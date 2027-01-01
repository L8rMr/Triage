using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Triage.Remote;

// What each AI app may see and do through the connector (Settings › AI).
//
// Everything starts at looking only. The choices are kept with a seal made from a key only this Windows user can open, so a
// program that edits Triage's settings file behind its back gets looking only, not whatever it wrote. The Mac has the same
// rules (Sources/Triage/ConnectorStore.swift): change both together.

public sealed class ConnectorClient
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public double? Seen { get; set; }
    public bool Blocked { get; set; }
    public Dictionary<string, string> Levels { get; set; } = new();
    /// Folders whose text files it may read.
    public List<string> Folders { get; set; } = new();

    public string Level(string cat)
    {
        if (ConnectorKind.All.FirstOrDefault(k => k.Id == cat) is not { } k) return "off";
        var l = Levels.TryGetValue(cat, out var v) ? v : k.Start;
        return k.Choices.Contains(l) ? l : k.Choices.Contains("ask") && l == "allow" ? "ask" : "off";
    }
    public ConnectorClient Copy() => new() { Id = Id, Name = Name, Seen = Seen, Blocked = Blocked, Levels = new(Levels), Folders = new(Folders) };
}

/// One thing to decide about an AI app. Levels: off, ask, allow.
public sealed record ConnectorKind(string Id, string Title, string Hint, string Start, string[] Choices)
{
    static readonly string[] Two = { "off", "allow" }, Three = { "off", "ask", "allow" }, Asks = { "off", "ask" };
    public static readonly ConnectorKind[] All =
    {
        new("look", "See how this PC is doing", "Processor, memory, disk, apps, network, servers, containers, crashes, and what happened earlier", "allow", Two),
        new("names", "Find files", "Names, places, sizes, and dates in your own folders. Never hidden or system files", "off", Two),
        new("apps", "Quit apps", "And end a stuck process. Force quitting always asks", "off", Three),
        new("servers", "Run servers and containers", "Start, stop, and restart containers, and stop what's on a port", "off", Three),
        new("tidy", "Move and clear files", "To the Recycle Bin, or into another folder. Always asks, and shows you exactly which", "off", Asks),
        new("computer", "Sound, screen, and sleep", "Volume, screen off, sleep, and keeping this PC awake", "off", Three),
        new("phone", "Reach you", "Send your phone an alert, or ask you a question. Quiet hours still count", "allow", Two),
    };
    public static string TitleOf(string id) => id == "contents" ? "Folders it can read" : All.FirstOrDefault(k => k.Id == id)?.Title ?? id;
}

public sealed class ConnectorStore
{
    static readonly Lazy<ConnectorStore> shared = new(() => new(Store.Str, (k, v) => Store.Set(k, v), Key()));
    public static ConnectorStore Shared => shared.Value;
    sealed class Saved { public bool On { get; set; } public List<ConnectorClient> Clients { get; set; } = new(); public bool Scripts { get; set; } }
    public const string DataKey = "connector.settings", SealKey = "connector.seal";

    readonly object gate = new();
    readonly Func<string, string?> get; readonly Action<string, string> put; readonly byte[]? key;
    bool on, scripts; List<ConnectorClient> clients = new();
    public event Action? Changed;
    /// The settings weren't the ones Triage wrote.
    public bool Tampered { get; private set; }

    /// The tests bring their own settings and key.
    public ConnectorStore(Func<string, string?> get, Action<string, string> put, byte[]? key)
    {
        this.get = get; this.put = put; this.key = key;
        if (get(DataKey) is not { } raw) return;
        Saved? s = null;
        try { s = JsonSerializer.Deserialize<Saved>(raw); } catch { }
        if (s == null) return;
        on = s.On; clients = s.Clients;
        if (key == null || get(SealKey) is { } seal && CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(seal), Encoding.ASCII.GetBytes(Seal(raw)))) { scripts = s.Scripts; return; }
        Tampered = true;
        clients = clients.Select(c => new ConnectorClient { Id = c.Id, Name = c.Name, Seen = c.Seen, Blocked = c.Blocked }).ToList();
        Save();
    }
    static byte[]? Key()
    {
        if (Secrets.Get("connector-seal") is { Length: 32 } k) return k;
        k = RandomNumberGenerator.GetBytes(32);
        return Secrets.Set("connector-seal", k) ? k : null;
    }
    string Seal(string raw) => Convert.ToHexString(HMACSHA256.HashData(key!, Encoding.UTF8.GetBytes(raw)));
    void Save()
    {
        var raw = JsonSerializer.Serialize(new Saved { On = on, Clients = clients, Scripts = scripts });
        put(DataKey, raw);
        if (key != null) put(SealKey, Seal(raw));
    }

    public bool On { get { lock (gate) return on; } }
    /// The `triage` command in scripts: a switch of its own.
    public bool Scripts { get { lock (gate) return scripts; } }
    public const string Script = "script";
    /// Whether this one may ask for anything at all.
    public bool Lets(string id) => id == Script ? Scripts : On;
    public List<ConnectorClient> Clients { get { lock (gate) return clients.Select(c => c.Copy()).ToList(); } }
    public ConnectorClient? Client(string id) { lock (gate) return clients.FirstOrDefault(c => c.Id == id)?.Copy(); }

    public void Turn(bool v) { lock (gate) { on = v; Save(); } Changed?.Invoke(); }
    public void TurnScripts(bool v) { if (v) Met(Script, "A script", null); lock (gate) { scripts = v; Save(); } Changed?.Invoke(); }
    public void Set(string id, Action<ConnectorClient> change)
    {
        lock (gate) { if (clients.FirstOrDefault(c => c.Id == id) is not { } c) return; change(c); Save(); }
        Changed?.Invoke();
    }
    public void Forget(string id) { lock (gate) { clients.RemoveAll(c => c.Id == id); Save(); } Changed?.Invoke(); }

    /// This app just asked for something (now), or was just connected (null). A new one starts at looking only.
    public ConnectorClient Met(string id, string name, double? now)
    {
        ConnectorClient c; var tell = false;
        lock (gate)
        {
            if (clients.FirstOrDefault(x => x.Id == id) is { } old)
            {
                // once a minute is often enough to write down
                if (now is double n && !(n - old.Seen < 60)) { old.Seen = n; Save(); tell = true; }
                c = old.Copy();
            }
            else
            {
                clients.Add(new ConnectorClient { Id = id, Name = name, Seen = now });
                if (clients.Count > 40) clients.Remove(clients.SkipLast(1).MinBy(x => x.Seen ?? 0)!);
                Save(); tell = true;
                c = clients[^1].Copy();
            }
        }
        if (tell) Changed?.Invoke();
        return c;
    }

    // MARK: Who's asking

    static readonly (string id, string name, string[] aka)[] Known =
    {
        ("claude-desktop", "Claude", new[] { "claude-ai", "claude-desktop", "claude" }), ("claude", "Claude Code", new[] { "claude-code" }),
        ("codex", "Codex", new[] { "codex-mcp-client", "codex" }), ("cursor", "Cursor", new[] { "cursor-vscode", "cursor" }),
        ("gemini", "Gemini CLI", new[] { "gemini-cli-mcp-client", "gemini-cli" }), ("windsurf", "Windsurf", new[] { "windsurf", "windsurf-client" }),
        (Script, "A script", Array.Empty<string>()), ("vscode", "VS Code", new[] { "visual studio code", "visual-studio-code", "vscode" }),
    };
    /// `as` is what Triage wrote in that app's settings; without it, what the app calls itself. A name is only a label: any
    /// program you run could use it, so nothing here counts as proof of who's asking.
    public static (string Id, string Name) Who(string given, string client)
    {
        foreach (var k in Known) if (k.id == given) return (k.id, k.name);
        var said = Plain(client.Length == 0 ? given : client, 40);
        foreach (var k in Known) if (k.aka.Contains(said.ToLowerInvariant())) return (k.id, k.name);
        var slug = new string(said.ToLowerInvariant().Select(c => char.IsLetterOrDigit(c) ? c : '-').ToArray());
        return slug.Any(c => c != '-') ? ("other:" + slug, said) : ("other", "Another AI app");
    }

    /// One line with nothing hidden in it: no line breaks, and none of the marks that make text read backwards.
    public static string Plain(string? s, int most = 200)
    {
        var t = new string((s ?? "").Select(c => char.IsControl(c) || CharUnicodeInfo.GetUnicodeCategory(c) is UnicodeCategory.Format or UnicodeCategory.LineSeparator or UnicodeCategory.ParagraphSeparator ? ' ' : c).ToArray()).Trim();
        return t.Length > most ? t[..(most - 1)] + "…" : t;
    }
}

/// Files the connector never opens, whatever folder they're in.
public static class ConnectorFiles
{
    static readonly HashSet<string> Ends = new() { "pem", "key", "p8", "p12", "pfx", "ppk", "jks", "keystore", "kdbx", "kdb", "keychain", "keychain-db", "ovpn", "gpg", "asc", "pgp", "agekey", "tfstate", "tfvars", "env", "mobileprovision", "rdp" };
    static readonly string[] Words = { "password", "passwd", "credential", "secret", "adminsdk", "service-account", "service_account", "serviceaccount", "private-key", "private_key", "privatekey",
        "authkey", "apikey", "api-key", "api_key", "wallet", "seed-phrase", "seed phrase", "recovery-code", "recovery code", "backup-code", "backup code" };
    public static bool Secret(string path)
    {
        var n = Path.GetFileName(path.Replace('\\', '/').TrimEnd('/')).ToLowerInvariant();
        // "notes.txt:hidden" is another file tucked inside notes.txt
        if (n.StartsWith('.') || n.Contains(':') || n.StartsWith("id_rsa") || n.StartsWith("id_ed25519") || n.StartsWith("id_ecdsa") || n.StartsWith("id_dsa")) return true;
        if (Ends.Contains(Path.GetExtension(n).TrimStart('.'))) return true;
        return Words.Any(n.Contains) || n.Contains("token") && !n.Contains("tokeniz");
    }

    /// The real place, with every link along the way followed.
    public static string Real(string path)
    {
        var full = Path.GetFullPath(path); var root = Path.GetPathRoot(full) ?? ""; var cur = root;
        foreach (var part in full[root.Length..].Split(new[] { Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar }, StringSplitOptions.RemoveEmptyEntries))
        {
            cur = Path.Combine(cur, part);
            try
            {
                FileSystemInfo i = Directory.Exists(cur) ? new DirectoryInfo(cur) : new FileInfo(cur);
                if (i.Exists && i.LinkTarget != null && i.ResolveLinkTarget(true) is { } to) cur = Path.GetFullPath(to.FullName);
            }
            catch { }
        }
        return cur;
    }
    public static bool Inside(string path, IEnumerable<string> folders)
    {
        var how = Platform.Win ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        try
        {
            var p = Real(path);
            return folders.Any(f => { var r = Real(f).TrimEnd('\\', '/'); return p.Equals(r, how) || p.StartsWith(r + Path.DirectorySeparatorChar, how); });
        }
        catch { return false; }
    }
    public const int Part = 60_000;
    /// Text from a piece of a file, cut between letters. null: it isn't text.
    public static (string Text, int Used)? Text(ReadOnlySpan<byte> d)
    {
        if (d.Contains((byte)0)) return null;
        var strict = new UTF8Encoding(false, true);
        for (var cut = 0; cut < 4 && cut <= d.Length; cut++) try { return (strict.GetString(d[..^cut]), d.Length - cut); } catch (ArgumentException) { }
        return null;
    }
}
