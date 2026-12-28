using System.Text;
using System.Text.RegularExpressions;

namespace Triage.Guard;

/// What a command line would do. Effects: delete (a file or two), wipe (a lot, or for good), history (rewrites what others
/// have), online, install, admin, secret, settings, outside, hidden (runs something it can't see into).
public static class GuardCommand
{
    public sealed record Found(List<GuardPath> Paths, List<string> Effects);
    /// One program and what it was given. To: where its output goes.
    public sealed record Part(List<string> Words, List<string> To, bool FromPipe);

    public static Found Read(string text, string folder, int deep = 0)
    {
        var f = new Found(new(), new()); var here = folder; var before = "";
        void E(string e) { if (!f.Effects.Contains(e)) f.Effects.Add(e); }
        void P(string raw, bool change, bool maybe = false)
        {
            if (raw.Length == 0 || raw.StartsWith('-') || raw.Contains("://") || Regex.IsMatch(raw, @"^[\w.-]+@[\w.-]+:")) return;
            var full = GuardPaths.Full(raw, here); var i = f.Paths.FindIndex(x => x.Path == full);
            if (i < 0) f.Paths.Add(new(full, change, maybe)); else if (change && (!f.Paths[i].Change || f.Paths[i].Maybe && !maybe)) f.Paths[i] = new(full, true, maybe);
        }
        void Inner(string t) { if (deep > 5) { E("hidden"); return; } var r = Read(t, here, deep + 1); foreach (var e in r.Effects) E(e); foreach (var p in r.Paths) { var i = f.Paths.FindIndex(x => x.Path == p.Path); if (i < 0) f.Paths.Add(p); else if (p.Change) f.Paths[i] = p; } }

        foreach (var sub in Subs(text)) Inner(sub);
        foreach (var part in Split(text))
        {
            foreach (var t in part.To) P(t, true);
            var w = part.Words.ToList();
            // what stands in front of the real program
            while (w.Count > 0)
            {
                var first = Name(w[0]);
                if (Regex.IsMatch(w[0], @"^[A-Za-z_]\w*=")) { w.RemoveAt(0); continue; }
                if (first is "sudo" or "doas" or "gsudo" or "pkexec") { E("admin"); w.RemoveAt(0); while (w.Count > 0 && w[0].StartsWith('-')) { var two = w[0] is "-u" or "-g" or "-p" or "-C"; w.RemoveAt(0); if (two && w.Count > 0) w.RemoveAt(0); } continue; }
                if (first is "env" && w.Count > 1 || first is "nohup" or "time" or "command" or "exec" or "nice" or "caffeinate" or "stdbuf" or "then" or "do" or "else" or "if" or "while" or "!" or "{" or "(") { w.RemoveAt(0); while (w.Count > 0 && w[0].StartsWith('-')) w.RemoveAt(0); continue; }
                if (first is "timeout" or "gtimeout") { w.RemoveAt(0); while (w.Count > 0 && w[0].StartsWith('-')) w.RemoveAt(0); if (w.Count > 0) w.RemoveAt(0); continue; }
                if (first is "xargs") { w.RemoveAt(0); while (w.Count > 0 && w[0].StartsWith('-')) { var two = w[0] is "-I" or "-n" or "-P" or "-L" or "-d"; w.RemoveAt(0); if (two && w.Count > 0) w.RemoveAt(0); } if (w.Count > 0 && Name(w[0]) is "rm" or "del" or "remove-item") E("wipe"); continue; }
                break;
            }
            if (w.Count == 0) { before = ""; continue; }
            var prog = Name(w[0]); var a = w.Skip(1).ToList(); var low = a.Select(x => x.ToLowerInvariant()).ToList(); var line = string.Join(" ", low);
            bool Has(params string[] x) => low.Any(x.Contains);
            bool Flag(char c) => a.Any(x => Regex.IsMatch(x, $"^-[A-Za-z]*{c}[A-Za-z]*$"));
            var rest = a.Where(x => !x.StartsWith('-')).ToList(); var verb = rest.Count > 0 ? rest[0].ToLowerInvariant() : ""; var then = rest.Count > 1 ? rest[1].ToLowerInvariant() : "";

            switch (prog)
            {
                case "cd" or "pushd" or "set-location" or "sl": if (rest.Count > 0) here = GuardPaths.Full(rest[^1], here); break;
                case "bash" or "sh" or "zsh" or "dash" or "fish" or "ksh":
                {
                    var i = a.FindIndex(x => Regex.IsMatch(x, "^-[a-z]*c[a-z]*$"));
                    if (i >= 0 && i + 1 < a.Count) Inner(a[i + 1]);
                    else if (part.FromPipe && before is "curl" or "wget" or "iwr" or "irm" or "invoke-webrequest" or "invoke-restmethod") { E("install"); E("hidden"); }
                    else if (rest.Count > 0) { P(rest[0], false); E("hidden"); } else if (part.FromPipe) E("hidden");
                    break;
                }
                case "powershell" or "pwsh" or "cmd":
                {
                    var i = low.FindIndex(x => x is "-c" or "-command" or "/c" or "/k" or "/s");
                    if (i >= 0 && i + 1 < a.Count) Inner(string.Join(" ", a.Skip(i + 1)));
                    if (low.Any(x => x is "-enc" or "-e" or "-ec" or "-encodedcommand")) E("hidden");
                    break;
                }
                case "iex" or "invoke-expression" or "eval" or "source" or ".": E("hidden"); if (prog is "source" or ".") foreach (var x in rest.Take(1)) P(x, false); if (part.FromPipe && before is "irm" or "iwr" or "invoke-restmethod" or "invoke-webrequest" || line.Contains("irm ") || line.Contains("downloadstring") || line.Contains("iwr ")) E("install"); if (prog == "eval") Inner(string.Join(" ", a)); break;
                case "python" or "python3" or "py" or "node" or "ruby" or "perl" or "php" or "osascript" or "deno" or "bun" when a.FindIndex(x => x is "-c" or "-e" or "--eval" or "-r" or "eval") is >= 0 and var n && n + 1 < a.Count: Code(a[n + 1], E, (x, y) => P(x, y)); break;

                case "rm" or "del" or "erase" or "rmdir" or "rd" or "remove-item" or "ri" or "unlink" or "shred" or "srm" or "trash":
                {
                    var many = Flag('r') || Flag('R') || Has("--recursive", "-recurse", "/s") || prog == "shred" || rest.Any(x => x.Contains('*'));
                    var to = rest.Where(x => !Regex.IsMatch(x, "^/[a-z]$", RegexOptions.IgnoreCase)).ToList();
                    foreach (var x in to) P(x, true);
                    E(many && prog != "trash" && !to.All(Rebuilt) ? "wipe" : "delete"); break;
                }
                case "find": { var i = low.FindIndex(x => x is "-delete" or "-exec" or "-execdir" or "-ok"); foreach (var x in a.TakeWhile(x => !x.StartsWith('-'))) P(x, i >= 0); if (Has("-delete")) E("wipe"); else if (i >= 0 && i + 1 < a.Count) { Inner(string.Join(" ", a.Skip(i + 1).TakeWhile(x => x is not (";" or "\\;" or "+")))); if (Name(a[i + 1]) is "rm") E("wipe"); } break; }
                case "dd": foreach (var x in a.Where(x => x.StartsWith("of="))) { P(x[3..], true); if (x.StartsWith("of=/dev/")) E("wipe"); } foreach (var x in a.Where(x => x.StartsWith("if="))) P(x[3..], false); break;
                case "format" or "diskpart" or "fdisk" or "wipefs" or "format-volume" or "clear-disk" or "initialize-disk": E("wipe"); break;
                case "diskutil" when verb.StartsWith("erase") || verb is "partitiondisk" or "secureerase" || then.StartsWith("delete"): E("wipe"); break;
                case "tmutil" when verb.StartsWith("delete") || verb == "disable": case "vssadmin" when verb == "delete": E("wipe"); break;
                case "truncate": foreach (var x in rest) P(x, true); E("delete"); break;

                case "git":
                {
                    var i = a.FindIndex(x => x == "-C"); if (i >= 0 && i + 1 < a.Count) { rest = rest.Where((_, n) => n != rest.IndexOf(a[i + 1])).ToList(); verb = rest.Count > 0 ? rest[0].ToLowerInvariant() : ""; then = rest.Count > 1 ? rest[1].ToLowerInvariant() : ""; }
                    if (verb == "push") { E("online"); if (Has("--force", "--delete", "--mirror", "--prune") || low.Any(x => x.StartsWith("--force-with-lease")) || Flag('f') || Flag('d') || rest.Skip(2).Any(x => x.StartsWith('+') || x.StartsWith(':'))) E("history"); }
                    else if (verb is "filter-branch" or "filter-repo" || verb == "reflog" && then == "expire") E("history");
                    else if (verb == "clean" && (Flag('f') || Has("--force")) && !Flag('n') || verb == "reset" && Has("--hard") || verb == "stash" && then is "clear" or "drop" || verb == "branch" && Flag('D') || verb == "checkout" && (Has("--force") || Flag('f') || a.Contains("--") || then == ".") || verb == "restore" && !Has("--staged") || verb == "worktree" && then == "remove" && (Flag('f') || Has("--force"))) E("wipe");
                    else if (verb == "config" && Has("--global", "--system")) { E("outside"); if (line.Contains("hookspath") || line.Contains("sshcommand") || line.Contains("credential") || line.Contains("url.")) E("settings"); }
                    break;
                }
                case "gh": if (verb is "repo" or "release" or "secret" or "ssh-key" && then == "delete") E("wipe"); else if (verb == "auth" && then == "token") E("secret"); else if (then is "create" or "merge" or "comment" or "edit" or "close" or "upload" or "set" or "review" or "run" || verb == "api" && Regex.IsMatch(line, @"-x\s*(post|put|patch|delete)|(^|\s)-f\s|--field|--input")) E("online"); break;

                case "npm" or "pnpm" or "yarn" or "bun":
                    if (verb is "publish" or "unpublish" or "deprecate") { E("online"); if (verb == "unpublish") E("wipe"); }
                    else if (verb is "add" || verb is "i" or "install" && rest.Count > 1 || verb == "global" || verb is "dlx" or "x") E("install");
                    break;
                case "npx" or "bunx" or "uvx" or "pipx": E("install"); break;
                case "pip" or "pip3" when verb == "install" && !Flag('r'): case "python" or "python3" or "py" when line.StartsWith("-m pip install") && !Has("-r"): case "uv" when verb == "add" || verb == "pip" && then == "install" || verb == "tool": E("install"); break;
                case "brew" when verb is "install" or "tap" or "reinstall": case "apt" or "apt-get" or "dnf" or "yum" or "apk" or "zypper" or "winget" or "choco" or "scoop" or "port" or "snap" when verb is "install" or "add": case "pacman" when Flag('S'): case "gem" or "cargo" or "go" or "code" or "cursor" when verb == "install" || Has("--install-extension"): case "msiexec" or "installer": E("install"); break;

                case "curl" or "wget" or "http" or "https" or "invoke-webrequest" or "iwr" or "invoke-restmethod" or "irm":
                    if (Regex.IsMatch(line, @"(^|\s)(-d|-f|-t|--data[\w-]*|--form[\w-]*|--json|--upload-file|--post-(data|file)|-infile|-body)(\s|=|$)") && prog is not ("iwr" or "irm" or "invoke-webrequest" or "invoke-restmethod") && Sends(a) || Regex.IsMatch(line, @"(-x|--request|-method|--method)[\s=]*(post|put|patch|delete)") || line.Contains("-infile")) E("online");
                    foreach (Match m in Regex.Matches(string.Join(" ", a), @"(?:^|\s)(?:-d|-F|-T|--data(?:-binary|-raw|-urlencode)?|--upload-file|--form)[\s=]+(?:[\w.-]+=)?@?([^\s;]+)")) if (m.Value.Contains('@') || m.Value.Contains("-T") || m.Value.Contains("--upload-file")) P(m.Groups[1].Value, false);
                    for (var i = 0; i + 1 < a.Count; i++) if (a[i] is "-o" or "--output" or "-O" && prog != "curl" || a[i] == "-OutFile") P(a[i + 1], true);
                    break;
                case "scp" or "rsync" or "sftp" or "ftp" or "rclone": E("online"); foreach (var x in rest) P(x, false); if (prog == "rsync" && low.Any(x => x.StartsWith("--delete"))) E("wipe"); break;
                case "nc" or "ncat" or "netcat" or "ssh" or "telnet": E("online"); if (prog == "ssh") E("hidden"); break;
                case "docker" or "podman":
                    if (verb == "push") E("online");
                    if (then == "prune" || verb is "volume" && then is "rm" or "remove" || verb == "compose" && then == "down" && (Flag('v') || Has("--volumes"))) E("wipe");
                    break;
                case "docker-compose" when verb == "down" && (Flag('v') || Has("--volumes")): E("wipe"); break;
                case "kubectl" or "oc" or "helm": if (verb is "delete" or "drain" or "uninstall") E("wipe"); if (verb is "apply" or "create" or "delete" or "replace" or "patch" or "scale" or "rollout" or "install" or "upgrade" or "uninstall" or "drain") E("online"); break;
                case "terraform" or "tofu" or "pulumi" or "cdk": if (verb == "destroy") E("wipe"); if (verb is "apply" or "destroy" or "up" or "deploy") E("online"); break;
                case "aws" or "gcloud" or "az" or "gsutil" or "firebase" or "supabase" or "heroku" or "fly" or "flyctl" or "railway" or "vercel" or "netlify" or "wrangler" or "cf":
                    if (Regex.IsMatch(line, @"(^|\s)(rm|rb|delete[\w-]*|destroy|terminate[\w-]*|remove|reset)(\s|$)")) { E("wipe"); E("online"); }
                    else if (Regex.IsMatch(line, @"(^|\s)(cp|sync|mv|deploy|publish|put[\w-]*|create[\w-]*|update[\w-]*|push|up|link|secret)(\s|$)") || prog is "vercel" && rest.Count == 0 || Has("--prod")) E("online");
                    if (Regex.IsMatch(line, @"get-secret-value|print-access-token|secrets? (versions )?(access|get|list)|configure get")) E("secret");
                    break;
                case "psql" or "mysql" or "sqlite3" or "mariadb" or "mongosh" or "mongo" or "redis-cli" or "sqlcmd" or "prisma": if (Wipes(string.Join(" ", a))) E("wipe"); foreach (var x in rest.Take(1)) if (prog == "sqlite3") P(x, true); break;
                case "dropdb" or "mysqladmin" when prog == "dropdb" || verb == "drop": E("wipe"); break;

                case "security" when verb.StartsWith("find-") && (Flag('w') || Flag('g')) || verb is "dump-keychain" or "export": case "cmdkey" or "vaultcmd" when Has("/list"): case "op" or "bw" or "pass" when verb is "read" or "get" or "item" or "show": case "printenv": case "env" when a.Count == 0: case "set" when a.Count == 0 && deep == 0: E("secret"); break;
                case "gci" or "dir" or "ls" or "get-childitem" when line.StartsWith("env:"): E("secret"); break;
                case "runas" or "su" or "visudo": E("admin"); break;
                case "start-process" or "start" when line.Contains("runas"): E("admin"); break;
                case "launchctl" or "crontab" or "schtasks" or "sc" or "systemctl" or "register-scheduledtask" or "new-service" when !(verb is "list" or "print" or "query" or "status" or "") && !Has("-l", "/query"): E("outside"); break;
                case "defaults" when verb is "write" or "delete": case "reg" when verb is "add" or "delete" or "import": case "set-itemproperty" or "new-itemproperty" or "setx" or "set-executionpolicy" or "csrutil" or "spctl" or "scutil" or "networksetup" or "netsh" or "bcdedit": E("outside"); if (line.Contains("triage")) E("settings"); break;
                case "claude" or "codex" or "cursor-agent" or "gemini" or "grok":
                    if (verb is "mcp" or "plugin" or "plugins" or "hooks" or "config" && then is not ("list" or "get" or "")) E("settings");
                    if (low.Any(x => x is "--dangerously-skip-permissions" or "--yolo" or "--dangerously-bypass-approvals-and-sandbox" or "--allow-dangerously-skip-permissions" or "bypasspermissions" or "danger-full-access" or "--force")) E("settings");
                    break;

                case "cp" or "copy" or "copy-item" or "ditto" or "install" or "ln": for (var i = 0; i < rest.Count; i++) P(rest[i], i == rest.Count - 1 && rest.Count > 1); break;
                case "mv" or "move" or "move-item" or "ren" or "rename-item" or "mkdir" or "md" or "touch" or "chmod" or "chown" or "tee" or "new-item" or "set-content" or "add-content" or "out-file" or "patch" or "tar" or "unzip" or "gunzip" or "xattr" or "chflags":
                    foreach (var x in rest.Skip(prog is "chmod" or "chown" or "chflags" ? 1 : 0)) P(x, prog is not ("tar" or "unzip")); if (prog == "chmod" && Flag('R') && line.Contains("777")) E("outside"); break;
                case "sed" or "perl" when Flag('i'): foreach (var x in rest.Skip(1)) P(x, true); break;
                default:
                    // it isn't one we know: what it names, it may do anything with
                    foreach (var x in rest) if (Looks(x)) P(x, !Reads.Contains(prog), !Reads.Contains(prog));
                    break;
            }
            before = prog;
        }
        foreach (var p in f.Paths)
        {
            if (GuardPaths.Secret(p.Path)) E("secret");
            if (p.Change && !p.Maybe && GuardPaths.Agents(p.Path)) E("settings");
        }
        return f;
    }

    static readonly HashSet<string> Reads = new() { "cat", "bat", "less", "more", "head", "tail", "wc", "grep", "rg", "ag", "ls", "tree", "stat", "file", "du", "df", "diff", "cmp", "md5", "md5sum", "shasum", "sha256sum", "jq", "yq", "awk", "sort", "uniq", "cut", "tr", "xxd", "strings", "echo", "printf", "which", "where", "type", "get-content", "gc", "get-childitem", "gci", "dir", "select-string", "test", "[", "[[", "pwd", "realpath", "basename", "dirname", "open", "code", "column", "nl", "tac", "base64", "sed", "mdfind", "mdls", "plutil", "readlink", "source" };
    static bool Looks(string x) => x.Contains('/') || x.Contains('\\') || x.StartsWith('.') || x.StartsWith('~') || GuardPaths.Secret(x);
    /// Folders every project makes again by itself: clearing one is an ordinary part of building.
    static readonly HashSet<string> Made = new() { "node_modules", "dist", "build", "out", "target", "bin", "obj", ".next", ".nuxt", ".turbo", ".cache", ".parcel-cache", ".pytest_cache", "__pycache__", ".mypy_cache", ".ruff_cache", ".venv", "venv", "coverage", "deriveddata", ".build", ".gradle", ".svelte-kit", "tmp", ".tmp", "temp", ".output", ".expo", "pods" };
    static bool Rebuilt(string x) { var p = x.Replace('\\', '/').TrimEnd('/', '*'); p = p.TrimEnd('/'); if (p.StartsWith('/') || p.StartsWith('~') || p.Contains("..") || p.Contains('$') || p.Contains(':')) return GuardPaths.Scratch(p) && p.Trim('/').Contains('/'); return Made.Contains(p.Split('/')[^1].ToLowerInvariant()); }
    static bool Wipes(string sql) => Regex.IsMatch(sql, @"\bdrop\s+(table|database|schema|index|view|collection)\b|\btruncate\b|\bdelete\s+from\s+\S+\s*(;|$|"")|dropdatabase|\.drop\(|deletemany\(\s*\{\s*\}|flush(all|db)|migrate\s+reset|db\s+push.*(force-reset|accept-data-loss)", RegexOptions.IgnoreCase);
    static bool Sends(List<string> a) => !a.Any(x => x is "-G" or "--get") && a.Any(x => x is "-d" or "-F" or "-T" || x.StartsWith("--data") || x.StartsWith("--form") || x is "--json" or "--upload-file" || x.StartsWith("--post-"));

    /// A line of code handed to an interpreter: only what gives itself away.
    static void Code(string code, Action<string> e, Action<string, bool> p)
    {
        if (Regex.IsMatch(code, @"rmtree|rmsync|rimraf|unlink|os\.remove|remove-item|fs\.rm\b|delete posix|file\.delete|removeitem", RegexOptions.IgnoreCase)) e(Regex.IsMatch(code, "rmtree|rmsync|rimraf|recursive", RegexOptions.IgnoreCase) ? "wipe" : "delete");
        if (Regex.IsMatch(code, @"requests\.(post|put|patch)|method\s*:\s*['""](post|put)|urlopen\([^)]*data|smtplib|socket\.", RegexOptions.IgnoreCase)) e("online");
        if (Regex.IsMatch(code, @"os\.environ\b(?!\.get|\[)|process\.env\s*[,)]", RegexOptions.IgnoreCase)) e("secret");
        if (Regex.IsMatch(code, @"subprocess|os\.system|child_process|execsync|do shell script|popen", RegexOptions.IgnoreCase)) e("hidden");
        if (Wipes(code)) e("wipe");
        foreach (Match m in Regex.Matches(code, @"['""]([^'""\n]{2,300})['""]")) if (Looks(m.Groups[1].Value) && !m.Groups[1].Value.Contains(' ')) p(m.Groups[1].Value, Regex.IsMatch(code, @"open\([^)]*,\s*['""][wa]|write|rename|move|copy", RegexOptions.IgnoreCase));
    }

    static string Name(string w) { var n = w.Replace('\\', '/').Split('/')[^1].ToLowerInvariant(); return n.EndsWith(".exe") || n.EndsWith(".cmd") || n.EndsWith(".bat") ? n[..^4] : n; }

    /// Commands inside $( ), ` `, and <( ).
    static IEnumerable<string> Subs(string t)
    {
        var quote = '\0';
        for (var i = 0; i < t.Length; i++)
        {
            var c = t[i];
            if (c == '\\' && quote != '\'') { i++; continue; }
            if (quote == '\'') { if (c == '\'') quote = '\0'; continue; }
            if (c == '\'' && quote == '\0') { quote = '\''; continue; }
            if (c == '"') { quote = quote == '"' ? '\0' : '"'; continue; }
            if (c == '`') { var j = t.IndexOf('`', i + 1); if (j < 0) yield break; yield return t[(i + 1)..j]; i = j; continue; }
            if ((c is '$' or '<' or '>') && i + 1 < t.Length && t[i + 1] == '(')
            {
                var n = 1; var j = i + 2; for (; j < t.Length && n > 0; j++) n += t[j] == '(' ? 1 : t[j] == ')' ? -1 : 0;
                yield return t[(i + 2)..(n == 0 ? j - 1 : j)]; i = j - 1;
            }
        }
    }

    /// Into programs and their words, the way a shell would, well enough to read.
    public static List<Part> Split(string t)
    {
        var o = new List<Part>(); var w = new List<string>(); var to = new List<string>(); var b = new StringBuilder(); var open = false; var quote = '\0'; var pipe = false; var toNext = false; var skip = false; string? doc = null;
        void Word() { if (!open && b.Length == 0) return; var x = b.ToString(); b.Clear(); open = false; if (skip) { skip = false; return; } if (toNext) { toNext = false; if (!x.StartsWith('&')) to.Add(x); } else w.Add(x); }
        void End(bool piped) { Word(); if (w.Count > 0 || to.Count > 0) o.Add(new(w, to, pipe)); w = new(); to = new(); pipe = piped; toNext = false; skip = false; }
        for (var i = 0; i < t.Length; i++)
        {
            var c = t[i]; var next = i + 1 < t.Length ? t[i + 1] : '\0';
            if (quote != '\0') { if (c == quote) { quote = '\0'; continue; } if (c == '\\' && quote == '"' && next is '"' or '\\' or '$' or '`') { b.Append(next); i++; continue; } b.Append(c); continue; }
            switch (c)
            {
                case '\'' or '"': quote = c; open = true; break;
                case '\\' when next == '\n': i++; break;
                case '\\' when next is ' ' or '"' or '\'' or '(' or ')' or '&' or '|' or ';' or '$' or '*' or '\\' && b.Length == 0: b.Append(next); open = true; i++; break;
                case '#' when b.Length == 0 && !open: while (i + 1 < t.Length && t[i + 1] != '\n') i++; break;
                case '\n':
                    End(false);
                    if (doc != null) { var stop = Regex.Match(t[(i + 1)..], $@"^\s*{Regex.Escape(doc)}\s*$", RegexOptions.Multiline); i = stop.Success ? i + 1 + stop.Index + stop.Length - 1 : t.Length; doc = null; }
                    break;
                case ';': End(false); break;
                case '&' when next == '&': End(false); i++; break;
                case '&' when next == '>': Word(); i++; if (i + 1 < t.Length && t[i + 1] == '>') i++; toNext = true; break;
                case '&' when b.Length == 0 && w.Count == 0: break;        // PowerShell's "& program"
                case '&' when toNext || b.ToString() is ">" : b.Append(c); break;
                case '&': End(false); break;
                case '|': End(true); if (next is '|') { pipe = false; i++; } else if (next == '&') i++; break;
                case '>': if (b.Length > 0 && b.ToString().All(char.IsDigit)) b.Clear(); Word(); if (next == '>') i++; else if (next == '&') { i++; while (i + 1 < t.Length && (char.IsDigit(t[i + 1]) || t[i + 1] == '-')) i++; break; } else if (next == '(') { break; } toNext = true; break;
                case '<':
                    Word();
                    if (next == '<') { i++; if (i + 1 < t.Length && t[i + 1] == '<') { i++; skip = true; break; } var m = Regex.Match(t[(i + 1)..], @"^-?\s*['""]?(\w+)['""]?"); if (m.Success) { doc = m.Groups[1].Value; i += m.Length; } }
                    break;
                case ' ' or '\t' or '\r': Word(); break;
                case '(' or ')' when b.Length == 0: Word(); break;
                default: b.Append(c); break;
            }
        }
        End(false); return o;
    }
}
