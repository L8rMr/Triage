using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Triage.Guard;

namespace Triage.Sweep;

// Secrets Sweep: where it looks, and how much each find matters.
//
// It never runs anything (not even git: a project's own settings can make git run a program), never changes a file unless you
// press the button for it, never tries a key to see if it works, and never keeps one: what's remembered is a print of it that
// can't be turned back. The Mac has the same (Sources/Triage/SecretSweep.swift).

/// Where: "git" (tracked: it goes wherever the project goes), "remote" (in the project's own Git address), "synced" (a folder that's copied online),
/// "history", "agent" (in an agent's record: it was sent to the company that runs it), "download", "disk".
public sealed record SecretPlace(string Path, int Line, string Where, string Project);
/// One secret, everywhere it was found.
public sealed record SecretFind(string Print, string What, string Shown, bool Sure, List<SecretPlace> Places)
{
    public string Level => Places.Any(p => p.Where is "git" or "remote" or "synced") ? "high" : Places.Any(p => p.Where is "agent" or "history" or "download") ? "mid" : "low";
    /// Where to turn the old one off. "" when nobody can know.
    public string Fix => What switch
    {
        "Anthropic key" => "https://console.anthropic.com/settings/keys", "OpenAI key" => "https://platform.openai.com/api-keys", "GitHub token" => "https://github.com/settings/tokens", "GitLab token" => "https://gitlab.com/-/user_settings/personal_access_tokens", "AWS key" => "https://console.aws.amazon.com/iam/home#/security_credentials",
        "Google API key" or "Google sign-in secret" => "https://console.cloud.google.com/apis/credentials", "Slack token" or "Slack webhook" => "https://api.slack.com/apps", "Stripe key" => "https://dashboard.stripe.com/apikeys", "SendGrid key" => "https://app.sendgrid.com/settings/api_keys", "Twilio key" => "https://console.twilio.com", "npm token" => "https://www.npmjs.com/settings/~/tokens", "PyPI token" => "https://pypi.org/manage/account/token/",
        "Hugging Face token" => "https://huggingface.co/settings/tokens", "Cloudflare token" => "https://dash.cloudflare.com/profile/api-tokens", "DigitalOcean token" => "https://cloud.digitalocean.com/account/api/tokens", "Supabase key" => "https://supabase.com/dashboard/account/tokens", "Groq key" => "https://console.groq.com/keys", "xAI key" => "https://console.x.ai", _ => "",
    };
}

public sealed class SecretSweep
{
    readonly string home; readonly byte[] key; readonly Dictionary<string, SecretFind> found = new();
    public int Files { get; private set; }
    /// The folder being looked in, for the page.
    public Action<string> Now = _ => { };
    /// key: this PC's own, so a print means nothing anywhere else.
    public SecretSweep(string home, byte[] key) { this.home = home; this.key = key; }
    public string Print(string secret) => Convert.ToHexString(HMACSHA256.HashData(key, Encoding.UTF8.GetBytes(secret)))[..24];
    /// The worst first.
    public List<SecretFind> Finds => found.Values.OrderBy(f => f.Level switch { "high" => 0, "mid" => 1, _ => 2 }).ThenByDescending(f => f.Sure).ThenByDescending(f => f.Places.Count).ToList();

    static readonly HashSet<string> Skip = new(StringComparer.OrdinalIgnoreCase) { "node_modules", ".git", "bin", "obj", "dist", "build", "out", "target", ".next", ".nuxt", ".venv", "venv", "__pycache__", "vendor", "Pods", "DerivedData", ".build", ".gradle", ".cache", ".turbo", "coverage", "site-packages", ".tox", ".terraform", "bower_components", ".svn", ".hg", "Library", "AppData" };
    static readonly HashSet<string> Not = new(StringComparer.OrdinalIgnoreCase) { ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".icns", ".bmp", ".tif", ".tiff", ".heic", ".psd", ".svg", ".mp3", ".mp4", ".mov", ".avi", ".mkv", ".wav", ".flac", ".m4a", ".ogg", ".zip", ".gz", ".tar", ".7z", ".rar", ".xz", ".bz2", ".dmg", ".iso", ".exe", ".dll", ".so", ".dylib", ".pdb", ".class", ".jar", ".wasm", ".o", ".a", ".lib", ".apk", ".ipa", ".aab", ".msi", ".pdf", ".docx", ".xlsx", ".pptx", ".ttf", ".otf", ".woff", ".woff2", ".eot", ".sqlite", ".db", ".map", ".lock", ".sum", ".pyc", ".bin", ".dat", ".pack", ".idx" };
    static readonly HashSet<string> Locks = new(StringComparer.OrdinalIgnoreCase) { "package-lock.json", "pnpm-lock.yaml", "yarn.lock", "composer.lock", "Package.resolved", "packages.lock.json" };
    const long Biggest = 2_000_000; public const int MostFiles = 60_000;

    void Add(SecretHit h, SecretPlace p)
    {
        var id = Print(h.Secret);
        if (!found.TryGetValue(id, out var f)) found[id] = f = new(id, h.What, h.Shown, h.Sure, new());
        if (f.Places.Count < 50 && !f.Places.Any(x => x.Path == p.Path && x.Where == p.Where)) f.Places.Add(p);
    }
    static string? Text(string f, long most = Biggest)
    {
        try
        {
            var i = new FileInfo(f); if (!i.Exists || i.Length == 0 || i.Length > most || (i.Attributes & (FileAttributes.Offline | (FileAttributes)0x400000)) != 0) return null;      // in the cloud only: reading it would download it
            using var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); var b = new byte[i.Length]; var n = 0; while (n < b.Length) { var k = s.Read(b, n, b.Length - n); if (k == 0) break; n += k; if (n == k && Array.IndexOf(b, (byte)0, 0, Math.Min(k, 8000)) >= 0 && !(b[0] == 0xFF && b[1] == 0xFE)) return null; }
            return b.Length > 1 && b[0] == 0xFF && b[1] == 0xFE ? Encoding.Unicode.GetString(b, 2, n - 2) : Encoding.UTF8.GetString(b, 0, n);
        }
        catch { return null; }
    }
    /// Settings, where a value has no quotes.
    static bool Loose(string f) { var n = Path.GetFileName(f).ToLowerInvariant(); var e = Path.GetExtension(n); return n.StartsWith(".env") || n is ".npmrc" or ".netrc" or "_netrc" or ".pypirc" or ".git-credentials" or "credentials" || e is ".env" or ".ini" or ".cfg" or ".conf" or ".properties" or ".toml" or ".yml" or ".yaml" or ".tfvars" or ".sh" or ".zshrc" or ".bashrc" or ".ps1" or ".bat" or ".cmd" or ".txt" or ".log"; }

    // MARK: A project

    public void Project(string folder, CancellationToken stop)
    {
        Now(folder); var name = Path.GetFileName(folder.TrimEnd('/', '\\')); var git = Tracked(folder); var synced = Synced(folder);
        if (Text(Path.Combine(folder, ".git", "config")) is { } config) foreach (var h in SecretRead.Text(config, true)) Add(h, new(Path.Combine(folder, ".git", "config"), h.Line, "remote", name));
        var todo = new Stack<string>(); todo.Push(folder); var n = 0;
        while (todo.Count > 0 && !stop.IsCancellationRequested && n < MostFiles)
        {
            var d = todo.Pop(); IEnumerable<FileSystemInfo> l; try { l = new DirectoryInfo(d).EnumerateFileSystemInfos().ToList(); } catch { continue; }
            foreach (var x in l)
            {
                if ((x.Attributes & FileAttributes.ReparsePoint) != 0 && x.LinkTarget != null) continue;       // a shortcut to somewhere else
                if (x is DirectoryInfo) { if (!Skip.Contains(x.Name)) { if (Directory.Exists(Path.Combine(x.FullName, ".git"))) Project(x.FullName, stop); else todo.Push(x.FullName); } continue; }
                if (Not.Contains(x.Extension) || Locks.Contains(x.Name) || x.Name.Contains(".min.")) continue;
                n++; if (Text(x.FullName) is not { } t) continue; Files++;
                // tests are full of made-up ones: only keys with a shape of their own count there
                var pretend = Regex.IsMatch(x.FullName[folder.Length..].Replace('\\', '/'), @"/(tests?|__tests__|specs?|fixtures?|mocks?|examples?|testdata)/|[._-](test|spec)\.\w+$|\.(example|sample|template|dist)$|/test_[^/]+$", RegexOptions.IgnoreCase);
                foreach (var h in SecretRead.Text(t, Loose(x.FullName))) if (h.Sure || !pretend) Add(h, new(x.FullName, h.Line, git?.Contains(Path.GetRelativePath(folder, x.FullName).Replace('\\', '/')) == true ? "git" : synced ? "synced" : "disk", name));
            }
        }
    }
    bool Synced(string f) { var p = f.Replace('\\', '/').ToLowerInvariant(); return p.Contains("/onedrive") || p.Contains("/dropbox") || p.Contains("/google drive") || p.Contains("/my drive/") || p.Contains("/icloud drive") || p.Contains("/iclouddrive") || p.Contains("/library/mobile documents") || p.Contains("/library/cloudstorage"); }

    /// The files Git keeps, from its own list (.git/index). null: not a Git project, or a kind of list Triage can't read.
    public static HashSet<string>? Tracked(string folder)
    {
        try
        {
            var g = Path.Combine(folder, ".git");
            if (File.Exists(g) && File.ReadAllText(g).Trim() is var link && link.StartsWith("gitdir: ")) g = Path.GetFullPath(Path.Combine(folder, link[8..]));
            var b = File.ReadAllBytes(Path.Combine(g, "index")); int I(int at) => b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3];
            if (I(0) != 0x44495243) return null; var v = I(4); var n = I(8); if (v is < 2 or > 4) return null;
            var o = new HashSet<string>(StringComparer.OrdinalIgnoreCase); var at = 12; var last = Array.Empty<byte>();
            // ids are 20 letters long, or 32 in the newer kind
            var id = File.Exists(Path.Combine(g, "config")) && Regex.IsMatch(File.ReadAllText(Path.Combine(g, "config")), @"objectformat\s*=\s*sha256", RegexOptions.IgnoreCase) ? 32 : 20;
            for (var i = 0; i < n; i++)
            {
                var start = at; at += 40 + id; var flags = b[at] << 8 | b[at + 1]; at += 2; if (v >= 3 && (flags & 0x4000) != 0) at += 2;
                byte[] name;
                if (v == 4) { int cut = b[at] & 127; while ((b[at++] & 128) != 0) cut = (cut + 1 << 7) | (b[at] & 127); var e = Array.IndexOf(b, (byte)0, at); name = last[..(last.Length - cut)].Concat(b[at..e]).ToArray(); at = e + 1; }
                else { var e = Array.IndexOf(b, (byte)0, at); name = b[at..e]; at = start + ((e - start + 8) & ~7); }
                last = name; o.Add(Encoding.UTF8.GetString(name));
            }
            return o;
        }
        catch { return null; }
    }

    // MARK: Everywhere else

    public static IEnumerable<string> Histories(string home)
    {
        foreach (var f in new[] { ".zsh_history", ".bash_history", ".python_history", ".node_repl_history", ".psql_history", ".mysql_history" }) yield return Path.Combine(home, f);
        yield return Path.Combine(home, "AppData", "Roaming", "Microsoft", "Windows", "PowerShell", "PSReadLine", "ConsoleHost_history.txt");
    }
    public void Yours(CancellationToken stop)
    {
        Now("Command history"); foreach (var f in Histories(home)) if (Text(f, 20_000_000) is { } t) { Files++; foreach (var h in SecretRead.Text(t, true)) Add(h, new(f, h.Line, "history", "")); }
        foreach (var f in new[] { ".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile", ".git-credentials", ".npmrc", ".pypirc", ".netrc", Path.Combine("Documents", "PowerShell", "Microsoft.PowerShell_profile.ps1") }) if (Text(Path.Combine(home, f)) is { } t) { Files++; foreach (var h in SecretRead.Text(t, true)) Add(h, new(Path.Combine(home, f), h.Line, "disk", "")); }
        Now("Downloads"); try { foreach (var f in Directory.EnumerateFiles(Path.Combine(home, "Downloads"))) { if (stop.IsCancellationRequested) return; if (Not.Contains(Path.GetExtension(f)) || Text(f, 300_000) is not { } t) continue; Files++; foreach (var h in SecretRead.Text(t, Loose(f))) if (h.Sure) Add(h, new(f, h.Line, "download", "")); } } catch { }
    }
    /// What agents wrote down is what was sent to the company that runs them. Only keys with a shape of their own.
    public void Agents(double since, CancellationToken stop)
    {
        foreach (var r in GuardTrail.Runs(home, since, 400))
        {
            if (stop.IsCancellationRequested) return; Now(r.From + " sessions");
            try { using var s = new StreamReader(new FileStream(r.File, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)); Files++; while (s.ReadLine() is { } l) for (var i = 0; i < l.Length && i < 400_000; i += SecretRead.LongestLine - 300) foreach (var h in SecretRead.Text(l.Substring(i, Math.Min(SecretRead.LongestLine, l.Length - i)), false)) if (h.Sure && h.What is not ("Private key" or "Password in a web address")) Add(h, new(r.File, 0, "agent", $"{r.From} in {r.Project}")); } catch { }
        }
    }

    /// Takes the lines with this secret out of a command history, and leaves the rest. How many it took, or null when it couldn't.
    public int? Clear(string file, string print)
    {
        if (!Histories(home).Contains(file)) return null;
        try
        {
            var enc = new UTF8Encoding(false); var l = File.ReadAllText(file, enc).Split('\n'); var keep = l.Where(x => !SecretRead.Text(x, true).Any(h => Print(h.Secret) == print)).ToArray(); if (keep.Length == l.Length) return 0;
            File.WriteAllText(file + ".triage-new", string.Join("\n", keep), enc); File.Replace(file + ".triage-new", file, null);
            foreach (var f in found.Values.Where(f => f.Print == print).ToList()) { f.Places.RemoveAll(p => p.Path == file); if (f.Places.Count == 0) found.Remove(f.Print); }
            return l.Length - keep.Length;
        }
        catch { return null; }
    }
}
