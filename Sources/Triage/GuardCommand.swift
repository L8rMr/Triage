import Foundation

/// What a command line would do. Effects: delete (a file or two), wipe (a lot, or for good), history (rewrites what others
/// have), online, install, admin, secret, settings, outside, hidden (runs something it can't see into).
/// Windows has the same (Triage.Core/Guard/GuardCommand.cs): change both together.
enum GuardCommand {
    typealias Found = (paths: [GuardPath], effects: [String])
    /// One program and what it was given. to: where its output goes.
    struct Part { var words: [String], to: [String], fromPipe: Bool }

    static func read(_ text: String, _ folder: String, deep: Int = 0) -> Found {
        var r = Reader(here: folder, deep: deep)
        for x in subs(text) { r.inner(x) }
        for p in split(text) { r.part(p) }
        for p in r.paths {
            if GuardPaths.secret(p.path) { r.e("secret") }
            if p.change && !p.maybe && GuardPaths.agents(p.path) { r.e("settings") }
        }
        return (r.paths, r.effects)
    }

    private struct Reader {
        var here: String, deep: Int, before = "", paths: [GuardPath] = [], effects: [String] = []

        mutating func e(_ x: String) { if !effects.contains(x) { effects.append(x) } }
        mutating func p(_ raw: String, _ change: Bool, maybe: Bool = false) {
            if raw.isEmpty || raw.hasPrefix("-") || raw.contains("://") || Rx.has(raw, #"^[\w.-]+@[\w.-]+:"#) { return }
            let full = GuardPaths.full(raw, here)
            if let i = paths.firstIndex(where: { $0.path == full }) { if change && (!paths[i].change || paths[i].maybe && !maybe) { paths[i] = GuardPath(path: full, change: true, maybe: maybe) } }
            else { paths.append(GuardPath(path: full, change: change, maybe: maybe)) }
        }
        mutating func inner(_ t: String) {
            if deep > 5 { e("hidden"); return }
            let r = GuardCommand.read(t, here, deep: deep + 1)
            r.effects.forEach { e($0) }
            for x in r.paths { if let i = paths.firstIndex(where: { $0.path == x.path }) { if x.change { paths[i] = x } } else { paths.append(x) } }
        }

        mutating func part(_ part: Part) {
            part.to.forEach { p($0, true) }
            var w = part.words
            func dashes(_ two: Set<String> = []) { while let f = w.first, f.hasPrefix("-") { w.removeFirst(); if two.contains(f), !w.isEmpty { w.removeFirst() } } }
            // what stands in front of the real program
            front: while let head = w.first {
                let first = name(head)
                if Rx.has(head, #"^[A-Za-z_]\w*="#) { w.removeFirst(); continue }
                switch first {
                case "sudo", "doas", "gsudo", "pkexec": e("admin"); w.removeFirst(); dashes(["-u", "-g", "-p", "-C"])
                case "env" where w.count > 1: w.removeFirst(); dashes()
                case "nohup", "time", "command", "exec", "nice", "caffeinate", "stdbuf", "then", "do", "else", "if", "while", "!", "{", "(": w.removeFirst(); dashes()
                case "timeout", "gtimeout": w.removeFirst(); dashes(); if !w.isEmpty { w.removeFirst() }
                case "xargs": w.removeFirst(); dashes(["-I", "-n", "-P", "-L", "-d"]); if let n = w.first, ["rm", "del", "remove-item"].contains(name(n)) { e("wipe") }
                default: break front
                }
            }
            guard let head = w.first else { before = ""; return }
            let prog = name(head), a = Array(w.dropFirst())
            if !known(prog, a, part) {
                // it isn't one we know: what it names, it may do anything with
                let reads = GuardCommand.reads.contains(prog)
                for x in a where !x.hasPrefix("-") && looks(x) { p(x, !reads, maybe: !reads) }
            }
            before = prog
        }

        /// false: not one Triage knows, or not in a way that matters.
        mutating func known(_ prog: String, _ a: [String], _ part: Part) -> Bool {
            let low = a.map { $0.lowercased() }, line = low.joined(separator: " ")
            func has(_ x: String...) -> Bool { low.contains { x.contains($0) } }
            func flag(_ c: String) -> Bool { a.contains { Rx.has($0, "^-[A-Za-z]*\(c)[A-Za-z]*$", fold: false) } }
            var rest = a.filter { !$0.hasPrefix("-") }, verb = rest.first?.lowercased() ?? "", then = rest.count > 1 ? rest[1].lowercased() : ""
            let web = ["curl", "wget", "iwr", "irm", "invoke-webrequest", "invoke-restmethod"]

            switch prog {
            case "cd", "pushd", "set-location", "sl": if let to = rest.last { here = GuardPaths.full(to, here) }
            case "bash", "sh", "zsh", "dash", "fish", "ksh":
                if let i = a.firstIndex(where: { Rx.has($0, "^-[a-z]*c[a-z]*$", fold: false) }) { if i + 1 < a.count { inner(a[i + 1]) } }
                else if part.fromPipe && web.contains(before) { e("install"); e("hidden") }
                else if let f = rest.first { p(f, false); e("hidden") } else if part.fromPipe { e("hidden") }
            case "powershell", "pwsh", "cmd":
                if let i = low.firstIndex(where: { ["-c", "-command", "/c", "/k", "/s"].contains($0) }), i + 1 < a.count { inner(a[(i + 1)...].joined(separator: " ")) }
                if has("-enc", "-e", "-ec", "-encodedcommand") { e("hidden") }
            case "iex", "invoke-expression", "eval", "source", ".":
                e("hidden"); if prog == "source" || prog == ".", let f = rest.first { p(f, false) }
                if part.fromPipe && web.contains(before) || line.contains("irm ") || line.contains("downloadstring") || line.contains("iwr ") { e("install") }
                if prog == "eval" { inner(a.joined(separator: " ")) }
            case "python", "python3", "py", "node", "ruby", "perl", "php", "osascript", "deno", "bun":
                if let i = a.firstIndex(where: { ["-c", "-e", "--eval", "-r", "eval"].contains($0) }), i + 1 < a.count { code(a[i + 1]) }
                else if prog.hasPrefix("py"), line.hasPrefix("-m pip install"), !has("-r") { e("install") }
                else if prog == "bun" { return packages(verb, rest) }
                else if prog == "perl", flag("i") { rest.dropFirst().forEach { p($0, true) } }
                else { return false }

            case "rm", "del", "erase", "rmdir", "rd", "remove-item", "ri", "unlink", "shred", "srm", "trash":
                let many = flag("r") || flag("R") || has("--recursive", "-recurse", "/s") || prog == "shred" || rest.contains { $0.contains("*") }
                let to = rest.filter { !Rx.has($0, "^/[a-z]$") }
                to.forEach { p($0, true) }
                e(many && prog != "trash" && !to.allSatisfy(rebuilt) ? "wipe" : "delete")
            case "find":
                let i = low.firstIndex { ["-delete", "-exec", "-execdir", "-ok"].contains($0) }
                for x in a.prefix(while: { !$0.hasPrefix("-") }) { p(x, i != nil) }
                if has("-delete") { e("wipe") } else if let i, i + 1 < a.count { inner(a[(i + 1)...].prefix { ![";", "\\;", "+"].contains($0) }.joined(separator: " ")); if name(a[i + 1]) == "rm" { e("wipe") } }
            case "dd":
                for x in a where x.hasPrefix("of=") { p(String(x.dropFirst(3)), true); if x.hasPrefix("of=/dev/") { e("wipe") } }
                for x in a where x.hasPrefix("if=") { p(String(x.dropFirst(3)), false) }
            case "format", "diskpart", "fdisk", "wipefs", "format-volume", "clear-disk", "initialize-disk": e("wipe")
            case "diskutil": if verb.hasPrefix("erase") || ["partitiondisk", "secureerase"].contains(verb) || then.hasPrefix("delete") { e("wipe") } else { return false }
            case "tmutil": if verb.hasPrefix("delete") || verb == "disable" { e("wipe") } else { return false }
            case "vssadmin": if verb == "delete" { e("wipe") } else { return false }
            case "truncate": rest.forEach { p($0, true) }; e("delete")

            case "git":
                if let i = a.firstIndex(of: "-C"), i + 1 < a.count, let n = rest.firstIndex(of: a[i + 1]) { rest.remove(at: n); verb = rest.first?.lowercased() ?? ""; then = rest.count > 1 ? rest[1].lowercased() : "" }
                let force = flag("f") || has("--force")
                if verb == "push" { e("online"); if has("--force", "--delete", "--mirror", "--prune") || low.contains(where: { $0.hasPrefix("--force-with-lease") }) || flag("f") || flag("d") || rest.dropFirst(2).contains(where: { $0.hasPrefix("+") || $0.hasPrefix(":") }) { e("history") } }
                else if ["filter-branch", "filter-repo"].contains(verb) || verb == "reflog" && then == "expire" { e("history") }
                else if verb == "clean" && force && !flag("n") || verb == "reset" && has("--hard") || verb == "stash" && ["clear", "drop"].contains(then) { e("wipe") }
                else if verb == "branch" && flag("D") || verb == "checkout" && (force || a.contains("--") || then == ".") || verb == "restore" && !has("--staged") || verb == "worktree" && then == "remove" && force { e("wipe") }
                else if verb == "config" && has("--global", "--system") { e("outside"); if ["hookspath", "sshcommand", "credential", "url."].contains(where: line.contains) { e("settings") } }
            case "gh":
                if ["repo", "release", "secret", "ssh-key"].contains(verb) && then == "delete" { e("wipe") } else if verb == "auth" && then == "token" { e("secret") }
                else if ["create", "merge", "comment", "edit", "close", "upload", "set", "review", "run"].contains(then) || verb == "api" && Rx.has(line, #"-x\s*(post|put|patch|delete)|(^|\s)-f\s|--field|--input"#) { e("online") }

            case "npm", "pnpm", "yarn": return packages(verb, rest)
            case "npx", "bunx", "uvx", "pipx": e("install")
            case "pip", "pip3": if verb == "install" && !flag("r") { e("install") } else { return false }
            case "uv": if verb == "add" || verb == "pip" && then == "install" || verb == "tool" { e("install") } else { return false }
            case "brew": if ["install", "tap", "reinstall"].contains(verb) { e("install") } else { return false }
            case "apt", "apt-get", "dnf", "yum", "apk", "zypper", "winget", "choco", "scoop", "port", "snap": if ["install", "add"].contains(verb) { e("install") } else { return false }
            case "pacman": if flag("S") { e("install") } else { return false }
            case "gem", "cargo", "go", "code", "cursor": if verb == "install" || has("--install-extension") { e("install") } else { return false }
            case "msiexec", "installer": e("install")

            case "curl", "wget", "http", "https", "invoke-webrequest", "iwr", "invoke-restmethod", "irm":
                let sends = !a.contains { $0 == "-G" || $0 == "--get" } && a.contains { ["-d", "-F", "-T", "--json", "--upload-file"].contains($0) || $0.hasPrefix("--data") || $0.hasPrefix("--form") || $0.hasPrefix("--post-") }
                if sends && !["iwr", "irm", "invoke-webrequest", "invoke-restmethod"].contains(prog) || Rx.has(line, #"(-x|--request|-method|--method)[\s=]*(post|put|patch|delete)"#) || line.contains("-infile") { e("online") }
                for m in Rx.all(a.joined(separator: " "), #"(?:^|\s)(?:-d|-F|-T|--data(?:-binary|-raw|-urlencode)?|--upload-file|--form)[\s=]+(?:[\w.-]+=)?@?([^\s;]+)"#, fold: false) where m[0].contains("@") || m[0].contains("-T") || m[0].contains("--upload-file") { p(m[1], false) }
                for i in a.indices.dropLast() where ["-o", "--output", "-OutFile"].contains(a[i]) || a[i] == "-O" && prog != "curl" { p(a[i + 1], true) }
            case "scp", "rsync", "sftp", "ftp", "rclone": e("online"); rest.forEach { p($0, false) }; if prog == "rsync" && low.contains(where: { $0.hasPrefix("--delete") }) { e("wipe") }
            case "nc", "ncat", "netcat", "ssh", "telnet": e("online"); if prog == "ssh" { e("hidden") }
            case "docker", "podman":
                if verb == "push" { e("online") }
                if then == "prune" || verb == "volume" && ["rm", "remove"].contains(then) || verb == "compose" && then == "down" && (flag("v") || has("--volumes")) { e("wipe") }
            case "docker-compose": if verb == "down" && (flag("v") || has("--volumes")) { e("wipe") } else { return false }
            case "kubectl", "oc", "helm":
                if ["delete", "drain", "uninstall"].contains(verb) { e("wipe") }
                if ["apply", "create", "delete", "replace", "patch", "scale", "rollout", "install", "upgrade", "uninstall", "drain"].contains(verb) { e("online") }
            case "terraform", "tofu", "pulumi", "cdk": if verb == "destroy" { e("wipe") }; if ["apply", "destroy", "up", "deploy"].contains(verb) { e("online") }
            case "aws", "gcloud", "az", "gsutil", "firebase", "supabase", "heroku", "fly", "flyctl", "railway", "vercel", "netlify", "wrangler", "cf":
                if Rx.has(line, #"(^|\s)(rm|rb|delete[\w-]*|destroy|terminate[\w-]*|remove|reset)(\s|$)"#) { e("wipe"); e("online") }
                else if Rx.has(line, #"(^|\s)(cp|sync|mv|deploy|publish|put[\w-]*|create[\w-]*|update[\w-]*|push|up|link|secret)(\s|$)"#) || prog == "vercel" && rest.isEmpty || has("--prod") { e("online") }
                if Rx.has(line, "get-secret-value|print-access-token|secrets? (versions )?(access|get|list)|configure get") { e("secret") }
            case "psql", "mysql", "sqlite3", "mariadb", "mongosh", "mongo", "redis-cli", "sqlcmd", "prisma": if wipes(a.joined(separator: " ")) { e("wipe") }; if prog == "sqlite3", let f = rest.first { p(f, true) }
            case "dropdb": e("wipe")
            case "mysqladmin": if verb == "drop" { e("wipe") } else { return false }

            case "security": if verb.hasPrefix("find-") && (flag("w") || flag("g")) || ["dump-keychain", "export"].contains(verb) { e("secret") } else { return false }
            case "cmdkey", "vaultcmd": if has("/list") { e("secret") } else { return false }
            case "op", "bw", "pass": if ["read", "get", "item", "show"].contains(verb) { e("secret") } else { return false }
            case "printenv": e("secret")
            case "env": if a.isEmpty { e("secret") } else { return false }
            case "set": if a.isEmpty && deep == 0 { e("secret") } else { return false }
            case "gci", "dir", "ls", "get-childitem": if line.hasPrefix("env:") { e("secret") } else { return false }
            case "runas", "su", "visudo": e("admin")
            case "start-process", "start": if line.contains("runas") { e("admin") } else { return false }
            case "launchctl", "crontab", "schtasks", "sc", "systemctl", "register-scheduledtask", "new-service": if !["list", "print", "query", "status", ""].contains(verb) && !has("-l", "/query") { e("outside") } else { return false }
            case "defaults": if ["write", "delete"].contains(verb) { e("outside"); if line.contains("triage") { e("settings") } } else { return false }
            case "reg": if ["add", "delete", "import"].contains(verb) { e("outside"); if line.contains("triage") { e("settings") } } else { return false }
            case "set-itemproperty", "new-itemproperty", "setx", "set-executionpolicy", "csrutil", "spctl", "scutil", "networksetup", "netsh", "bcdedit": e("outside"); if line.contains("triage") { e("settings") }
            case "claude", "codex", "cursor-agent", "gemini", "grok":
                if ["mcp", "plugin", "plugins", "hooks"].contains(verb) && !["list", "get", ""].contains(then) || verb == "config" && !["list", "get", ""].contains(then) { e("settings") }
                if has("--dangerously-skip-permissions", "--yolo", "--dangerously-bypass-approvals-and-sandbox", "--allow-dangerously-skip-permissions", "bypasspermissions", "danger-full-access", "--force") { e("settings") }

            case "cp", "copy", "copy-item", "ditto", "install", "ln": for (i, x) in rest.enumerated() { p(x, i == rest.count - 1 && rest.count > 1) }
            case "mv", "move", "move-item", "ren", "rename-item", "mkdir", "md", "touch", "chmod", "chown", "tee", "new-item", "set-content", "add-content", "out-file", "patch", "tar", "unzip", "gunzip", "xattr", "chflags":
                for x in rest.dropFirst(["chmod", "chown", "chflags"].contains(prog) ? 1 : 0) { p(x, prog != "tar" && prog != "unzip") }
                if prog == "chmod" && flag("R") && line.contains("777") { e("outside") }
            case "sed": if flag("i") { rest.dropFirst().forEach { p($0, true) } } else { return false }
            default: return false
            }
            return true
        }

        mutating func packages(_ verb: String, _ rest: [String]) -> Bool {
            if ["publish", "unpublish", "deprecate"].contains(verb) { e("online"); if verb == "unpublish" { e("wipe") } }
            else if verb == "add" || ["i", "install"].contains(verb) && rest.count > 1 || ["global", "dlx", "x"].contains(verb) { e("install") }
            return true
        }

        /// A line of code handed to an interpreter: only what gives itself away.
        mutating func code(_ c: String) {
            if Rx.has(c, #"rmtree|rmsync|rimraf|unlink|os\.remove|remove-item|fs\.rm\b|delete posix|file\.delete|removeitem"#) { e(Rx.has(c, "rmtree|rmsync|rimraf|recursive") ? "wipe" : "delete") }
            if Rx.has(c, #"requests\.(post|put|patch)|method\s*:\s*['"](post|put)|urlopen\([^)]*data|smtplib|socket\."#) { e("online") }
            if Rx.has(c, #"os\.environ\b(?!\.get|\[)|process\.env\s*[,)]"#) { e("secret") }
            if Rx.has(c, #"subprocess|os\.system|child_process|execsync|do shell script|popen"#) { e("hidden") }
            if wipes(c) { e("wipe") }
            let writes = Rx.has(c, #"open\([^)]*,\s*['"][wa]|write|rename|move|copy"#)
            for m in Rx.all(c, #"['"]([^'"\n]{2,300})['"]"#) where looks(m[1]) && !m[1].contains(" ") { p(m[1], writes) }
        }
    }

    static let reads: Set<String> = ["cat", "bat", "less", "more", "head", "tail", "wc", "grep", "rg", "ag", "ls", "tree", "stat", "file", "du", "df", "diff", "cmp", "md5", "md5sum", "shasum", "sha256sum", "jq", "yq", "awk", "sort", "uniq", "cut", "tr", "xxd", "strings", "echo", "printf", "which", "where", "type", "get-content", "gc", "get-childitem", "gci", "dir", "select-string", "test", "[", "[[", "pwd", "realpath", "basename", "dirname", "open", "code", "column", "nl", "tac", "base64", "sed", "mdfind", "mdls", "plutil", "readlink", "source"]
    static func looks(_ x: String) -> Bool { x.contains("/") || x.contains("\\") || x.hasPrefix(".") || x.hasPrefix("~") || GuardPaths.secret(x) }
    /// Folders every project makes again by itself: clearing one is an ordinary part of building.
    private static let made: Set<String> = ["node_modules", "dist", "build", "out", "target", "bin", "obj", ".next", ".nuxt", ".turbo", ".cache", ".parcel-cache", ".pytest_cache", "__pycache__", ".mypy_cache", ".ruff_cache", ".venv", "venv", "coverage", "deriveddata", ".build", ".gradle", ".svelte-kit", "tmp", ".tmp", "temp", ".output", ".expo", "pods"]
    static func rebuilt(_ x: String) -> Bool {
        var p = x.replacingOccurrences(of: "\\", with: "/"); while let l = p.last, l == "/" || l == "*" { p.removeLast() }
        if p.hasPrefix("/") || p.hasPrefix("~") || p.contains("..") || p.contains("$") || p.contains(":") { return GuardPaths.scratch(p) && p.trimmingCharacters(in: ["/"]).contains("/") }
        return made.contains((p.split(separator: "/").last.map(String.init) ?? "").lowercased())
    }
    static func wipes(_ sql: String) -> Bool { Rx.has(sql, #"\bdrop\s+(table|database|schema|index|view|collection)\b|\btruncate\b|\bdelete\s+from\s+\S+\s*(;|$|")|dropdatabase|\.drop\(|deletemany\(\s*\{\s*\}|flush(all|db)|migrate\s+reset|db\s+push.*(force-reset|accept-data-loss)"#) }
    static func name(_ w: String) -> String {
        let n = (w.replacingOccurrences(of: "\\", with: "/").split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? "").lowercased()
        return n.hasSuffix(".exe") || n.hasSuffix(".cmd") || n.hasSuffix(".bat") ? String(n.dropLast(4)) : n
    }

    /// Commands inside $( ), ` `, and <( ).
    private static func subs(_ text: String) -> [String] {
        let t = Array(text); var o: [String] = [], quote: Character?, i = 0
        while i < t.count {
            let c = t[i]
            if c == "\\" && quote != "'" { i += 2; continue }
            if quote == "'" { if c == "'" { quote = nil }; i += 1; continue }
            if c == "'" && quote == nil { quote = "'"; i += 1; continue }
            if c == "\"" { quote = quote == "\"" ? nil : "\""; i += 1; continue }
            if c == "`" { guard let j = t[(i + 1)...].firstIndex(of: "`") else { return o }; o.append(String(t[(i + 1)..<j])); i = j + 1; continue }
            if (c == "$" || c == "<" || c == ">") && i + 1 < t.count && t[i + 1] == "(" {
                var n = 1, j = i + 2
                while j < t.count && n > 0 { n += t[j] == "(" ? 1 : t[j] == ")" ? -1 : 0; j += 1 }
                o.append(String(t[(i + 2)..<max(i + 2, n == 0 ? j - 1 : j)])); i = j; continue
            }
            i += 1
        }
        return o
    }

    /// Into programs and their words, the way a shell would, well enough to read.
    static func split(_ text: String) -> [Part] {
        // "\r\n" is one Character in Swift
        let t = Array(text.replacingOccurrences(of: "\r\n", with: "\n")); var o: [Part] = [], w: [String] = [], to: [String] = [], b = "", held = false, quote: Character?, pipe = false, toNext = false, skip = false, doc: String?
        func word() {
            if !held && b.isEmpty { return }
            let x = b; b = ""; held = false
            if skip { skip = false; return }
            if toNext { toNext = false; if !x.hasPrefix("&") { to.append(x) } } else { w.append(x) }
        }
        func end(_ piped: Bool) { word(); if !w.isEmpty || !to.isEmpty { o.append(Part(words: w, to: to, fromPipe: pipe)) }; w = []; to = []; pipe = piped; toNext = false; skip = false }
        var i = 0
        while i < t.count {
            let c = t[i], next: Character? = i + 1 < t.count ? t[i + 1] : nil; defer { i += 1 }
            if let q = quote {
                if c == q { quote = nil } else if c == "\\", q == "\"", let n = next, "\"\\$`".contains(n) { b.append(n); i += 1 } else { b.append(c) }
                continue
            }
            switch c {
            case "'", "\"": quote = c; held = true
            case "\\" where next == "\n": i += 1
            case "\\" where next.map { " \"'()&|;$*".contains($0) || $0 == "\\" && b.isEmpty } ?? false: b.append(next!); held = true; i += 1
            case "#" where b.isEmpty && !held: while i + 1 < t.count && t[i + 1] != "\n" { i += 1 }
            case "\n":
                end(false)
                if let d = doc {
                    doc = nil; var at = i + 1, done = false
                    while at < t.count && !done { let stop = t[at...].firstIndex(of: "\n") ?? t.count; done = String(t[at..<stop]).trimmingCharacters(in: .whitespaces) == d; at = done ? stop : stop + 1 }
                    i = min(at, t.count) - 1
                }
            case ";": end(false)
            case "&" where next == "&": end(false); i += 1
            case "&" where next == ">": word(); i += 1; if i + 1 < t.count && t[i + 1] == ">" { i += 1 }; toNext = true
            case "&" where b.isEmpty && w.isEmpty: break        // PowerShell's "& program"
            case "&" where toNext: b.append(c)
            case "&": end(false)
            case "|": end(true); if next == "|" { pipe = false; i += 1 } else if next == "&" { i += 1 }
            case ">":
                if !b.isEmpty && b.allSatisfy(\.isNumber) { b = "" }
                word()
                if next == ">" { i += 1 } else if next == "&" { i += 1; while i + 1 < t.count && (t[i + 1].isNumber || t[i + 1] == "-") { i += 1 }; continue } else if next == "(" { continue }
                toNext = true
            case "<":
                word()
                if next == "<" {
                    i += 1; if i + 1 < t.count && t[i + 1] == "<" { i += 1; skip = true; continue }
                    if let m = Rx.all(String(t[min(i + 1, t.count)...].prefix(80)), #"^-?\s*['"]?(\w+)['"]?"#).first { doc = m[1]; i += m[0].count }
                }
            case " ", "\t", "\r": word()
            case "(" where b.isEmpty, ")" where b.isEmpty: word()
            default: b.append(c)
            }
        }
        end(false); return o
    }
}
