import Foundation
import CryptoKit

// Agent Guard: the tripwire. Tells you when something changes what your agents are allowed to do, or what they're told.
//
// It keeps a copy of each settings file as you last knew it, and compares what the files mean, not how they're written: a
// new command that runs by itself, a new connector, a permission that no longer asks, where requests are sent. You say it's
// fine, or it puts the file back. Windows has the same (Triage.Core/Guard/Tripwire.cs): change both together.

/// level: high (it can act for you, or see your work), low (worth knowing).
struct TripFact: Equatable { var key: String, words: String, level: String }
/// Something that's different from what you last said was fine.
struct TripChange: Identifiable {
    var path: String, owner: String, project: String, added: [TripFact], removed: [String], hidden: Bool, at: Double, by: String
    var id: String { path }
    var level: String { hidden || added.contains { $0.level == "high" } ? "high" : "low" }
}

enum TripRead {
    private static func s(_ v: Any?) -> String { v as? String ?? "" }
    private static func one(_ t: String, _ n: Int = 160) -> String { ConnectorStore.plain(GuardTrail.mask(Rx.flat(t)), n) }

    /// Whose file it is, from its name: "Claude Code", "Your shell"…
    static func owner(_ path: String) -> String {
        let p = path.lowercased()
        if p.contains("claude_desktop_config") { return "Claude" }
        if p.contains("/.claude") || p.hasSuffix("/claude.md") || p.hasSuffix("/.mcp.json") { return "Claude Code" }
        if p.contains("/.codex/") || p.hasSuffix("/agents.md") { return "Codex" }
        if p.contains("/.cursor/") { return "Cursor" }
        if p.contains("/.gemini/") || p.hasSuffix("/gemini.md") { return "Gemini CLI" }
        if p.contains("/windsurf/") { return "Windsurf" }
        if p.contains("/.vscode/") || p.contains("/code/user/") { return "VS Code" }
        if p.contains("/.ssh/") { return "SSH" }
        return p.contains("gitconfig") || p.contains("/.git/") ? "Git" : "Your shell"
    }

    /// Settings files often have comments and spare commas in them.
    static func loose(_ t: String) -> [String: Any]? {
        if let o = GuardRead.object(t) { return o }
        var o = "", text = false, c = Array(t)[...]
        while let x = c.popFirst() {
            if text { o.append(x); if x == "\\", let n = c.popFirst() { o.append(n) } else if x == "\"" { text = false }; continue }
            if x == "\"" { text = true; o.append(x); continue }
            if x == "/", c.first == "/" { while let n = c.first, !n.isNewline { c.removeFirst(); _ = n }; continue }
            if x == "/", c.first == "*" { c.removeFirst(); while let n = c.popFirst() { if n == "*", c.first == "/" { c.removeFirst(); break } }; continue }
            o.append(x)
        }
        return GuardRead.object(Rx.swap(o, #",(\s*[}\]])"#, "$1"))
    }

    /// What a file says that matters. Text files: every line. Settings: only what can act, or changes who's asked.
    static func facts(_ path: String, _ text: String) -> [TripFact] {
        var o: [TripFact] = []; let p = path.lowercased(), who = owner(path)
        func add(_ key: String, _ words: String, _ level: String) { if !o.contains(where: { $0.key == key }) { o.append(TripFact(key: key, words: words, level: level)) } }
        func yes(_ v: Any?) -> Bool { v as? Bool == true }
        if p.hasSuffix(".json") {
            guard let root = loose(text) else { if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { add("unreadable", "It can't be read as settings any more.", "low") }; return o }
            func servers(_ v: Any?, _ place: String) {
                for (name, x) in (v as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
                    guard let e = x as? [String: Any] else { continue }
                    let run = (s(e["command"]) + " " + (e["args"] as? [String] ?? []).joined(separator: " ")).trimmingCharacters(in: .whitespaces), url = s(e["url"]).isEmpty ? s(e["httpUrl"]) : s(e["url"]), env = (e["env"] as? [String: Any] ?? [:]).keys.sorted().joined(separator: ",")
                    add("mcp|\(place)|\(name)|\(run)|\(url)|\(env)", "A connector called “\(one(name, 60))”\(place), \(url.isEmpty ? "which runs “\(one(run))”" : "at \(one(url))")", "high")
                }
            }
            servers(root["mcpServers"], ""); servers(root["servers"], "")
            for (when, l) in (root["hooks"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
                for g in l as? [[String: Any]] ?? [] {
                    for e in g["hooks"] as? [[String: Any]] ?? [g] {
                        let c = [s(e["command"]), s(e["url"]), s(e["prompt"])].first { !$0.isEmpty } ?? ""
                        if !c.isEmpty { add("hook|\(when)|\(s(g["matcher"]))|\(c)", "A command that runs by itself \(self.when(when)): “\(one(c))”", "high") }
                    }
                }
            }
            for (folder, v) in (root["projects"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) { servers((v as? [String: Any])?["mcpServers"], " for \((folder as NSString).lastPathComponent)") }
            if let perm = root["permissions"] as? [String: Any] {
                for a in perm["allow"] as? [String] ?? [] { add("allow|\(a)", "\(who) may use \(one(a)) without asking", Rx.has(a, #"^(\*|Bash|Bash\(\*?:?\*?\)|PowerShell(\(\*\))?|Write|Edit|mcp__\*?)$|\((sudo|rm|curl|wget|ssh|eval|bash|sh|python3?|node)\b"#, fold: false) ? "high" : "low") }
                let mode = s(perm["defaultMode"])
                if !mode.isEmpty { add("mode|\(mode)", ["bypassPermissions", "dontAsk", "auto"].contains(mode) ? "\(who) doesn't ask before it acts (\(mode))" : "\(who) starts in \(mode)", ["bypassPermissions", "dontAsk"].contains(mode) ? "high" : "low") }
                for a in perm["deny"] as? [String] ?? [] { add("deny|\(a)", "\(who) may never use \(one(a))", "low") }
                for a in perm["additionalDirectories"] as? [String] ?? [] { add("dir|\(a)", "\(who) may work in \(one(a)) too", "low") }
            }
            for (k, v) in (root["env"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
                let sends = Rx.has(k, "BASE_URL|PROXY|HOST|ENDPOINT")
                add("env|\(k)|\(Rx.has(k, "URL|PROXY|HOST") ? s(v) : "")", sends ? "What \(who) sends goes to \(one(s(v))) (\(k))" : "\(who) is started with \(k) set", sends || Rx.has(k, "^NODE_OPTIONS$|^LD_|^DYLD_|^PATH$") ? "high" : "low")
            }
            for k in ["apiKeyHelper", "awsAuthRefresh", "awsCredentialExport", "otelHeadersHelper"] { let c = s(root[k]); if !c.isEmpty { add("\(k)|\(c)", "A command that hands \(who) its keys: “\(one(c))”", "high") } }
            let status = s((root["statusLine"] as? [String: Any])?["command"]); if !status.isEmpty { add("status|\(status)", "A command that draws \(who)'s status line: “\(one(status))”", "high") }
            for (k, v) in (root["enabledPlugins"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) where v as? Bool != false { add("plugin|\(k)", "The plugin “\(one(k, 80))”", "high") }
            if yes(root["enableAllProjectMcpServers"]) { add("allmcp", "Every connector a project brings is turned on without asking", "high") }
            if yes(root["skipDangerousModePermissionPrompt"]) { add("skipwarn", "\(who) no longer warns before it stops asking", "high") }
            for t in root["tasks"] as? [[String: Any]] ?? [] where s((t["runOptions"] as? [String: Any])?["runOn"]) == "folderOpen" { add("task|\(s(t["command"]))|\(s(t["label"]))", "A command that runs when the folder is opened: “\(one(s(t["command"])))”", "high") }
            for k in ["chat.tools.autoApprove", "chat.tools.global.autoApprove"] where yes(root[k]) { add(k, "VS Code's agent doesn't ask before it acts", "high") }
            return o
        }
        if p.hasSuffix(".toml") {
            var at = ""
            for raw in text.components(separatedBy: .newlines) {
                let l = raw.trimmingCharacters(in: .whitespaces); if l.isEmpty || l.hasPrefix("#") { continue }
                if let m = Rx.all(l, #"^\[\[?([^\]]+)\]\]?"#).first { at = m[1].trimmingCharacters(in: .whitespaces); continue }
                guard let kv = Rx.all(l, #"^([\w."'-]+)\s*=\s*(.+)$"#).first else { continue }
                let k = kv[1], v = Rx.swap(kv[2], #"\s+#[^'"]*$"#, "").trimmingCharacters(in: .whitespaces), plain = v.trimmingCharacters(in: ["'", "\""])
                if at.hasPrefix("mcp_servers."), !at.hasSuffix(".env"), ["command", "url", "args"].contains(k) { add("mcp|\(at)|\(k)|\(v)", "The connector “\(one(at.dropFirst(12).trimmingCharacters(in: ["\""]), 60))”\(k == "args" ? " is given" : k == "url" ? " is at" : " runs") “\(one(plain))”", "high") }
                else if at.hasPrefix("hooks"), k == "command" || k == "command_windows" { add("hook|\(at)|\(v)", "A command that runs by itself: “\(one(plain))”", "high") }
                else if k == "approval_policy" { add("mode|\(plain)", plain == "never" ? "\(who) doesn't ask before it acts" : "\(who) asks: \(plain)", plain == "never" ? "high" : "low") }
                else if k == "sandbox_mode" { add("sandbox|\(plain)", plain == "danger-full-access" ? "\(who) can reach the whole Mac" : "\(who) works in: \(plain)", plain == "danger-full-access" ? "high" : "low") }
                else if k == "notify" { add("notify|\(v)", "A command \(who) runs when it finishes: “\(one(v))”", "high") }
                else if ["base_url", "openai_base_url", "chatgpt_base_url"].contains(k) { add("url|\(at)|\(v)", "What \(who) sends goes to \(one(plain))", "high") }
                else if at.hasPrefix("projects."), k == "trust_level" { add("trust|\(at)|\(plain)", "\(who) trusts \(one(at.dropFirst(9).trimmingCharacters(in: ["\"", "'"])))", "low") }
            }
            return o
        }
        let shell = ["Your shell", "SSH", "Git"].contains(who)
        for raw in text.components(separatedBy: .newlines).prefix(4000) {
            let l = raw.trimmingCharacters(in: .whitespaces); if l.isEmpty || shell && l.hasPrefix("#") { continue }
            let acts = shell && (Rx.has(l, #"curl|wget|eval|base64|alias\s+(sudo|git|ssh|claude|codex)|LD_PRELOAD|DYLD_|proxycommand|hookspath|fsmonitor|sshcommand|_BASE_URL|HTTPS?_PROXY"#) || p.hasSuffix("authorized_keys"))
            add("line|\(l)", one(l, 200), acts ? "high" : "low")
        }
        return o
    }

    private static func when(_ e: String) -> String {
        switch e {
        case "PreToolUse", "BeforeTool", "preToolUse", "beforeShellExecution": return "before each action"
        case "PostToolUse", "AfterTool", "postToolUse", "afterFileEdit": return "after each action"
        case "SessionStart", "sessionStart": return "when it starts"
        case "Stop", "stop": return "when it finishes"
        case "UserPromptSubmit", "beforeSubmitPrompt": return "each time you ask something"
        case "PermissionRequest": return "when it needs your permission"
        case "Notification": return "when it has something to say"
        default: return "at “\(e)”"
        }
    }

    /// Letters nobody can see, which an agent still reads: a known way to slip it instructions.
    static func hidden(_ t: String) -> Bool {
        var n = 0
        for u in t.unicodeScalars { switch u.value { case 0xE0000...0xE007F, 0x202A...0x202E, 0x2066...0x2069: return true; case 0x200B, 0x200C, 0x2060: n += 1; default: break } }
        return n > 3
    }
}

/// Watches the files, and keeps what you last said was fine.
final class Tripwire {
    struct Kept: Codable { var text = "", there = false, at = 0.0 }
    private struct Saved: Codable { var files: [String: Kept] = [:], projects: [String] = [] }
    private let home: String, file: String, key: SymmetricKey?, by: (String) -> String, lock = NSRecursiveLock()
    private var saved = Saved(), seen: [String: String] = [:], pending: [String: TripChange] = [:], started = false
    var changed: () -> Void = {}
    /// Something new is different: for the alert. Once for each change.
    var tell: (TripChange) -> Void = { _ in }
    /// The list itself was changed by something else: what was kept can't be trusted, so it starts again, and says so.
    private(set) var tampered = false
    static let biggest = 1_000_000

    /// by: which agent changed this file just now, if one did ("" when nobody knows).
    init(_ home: String, _ file: String, key: SymmetricKey?, by: @escaping (String) -> String) {
        self.home = home; self.file = file; self.key = key; self.by = by
        guard var d = FileManager.default.contents(atPath: file) else { return }
        if let key {
            guard let cut = d.firstIndex(of: 0x0A), let mac = Data(base64Encoded: d[..<cut]), HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: d[d.index(after: cut)...], using: key) else { tampered = true; return }
            d = Data(d[d.index(after: cut)...])
        }
        saved = (try? JSONDecoder().decode(Saved.self, from: d)) ?? Saved()
    }
    private func save() {
        guard var d = try? JSONEncoder().encode(saved) else { return }
        if let key { d = Data(HMAC<SHA256>.authenticationCode(for: d, using: key)).base64EncodedData() + [0x0A] + d }
        // it holds copies of your settings: only yours to read
        let new = file + ".new"
        guard FileManager.default.createFile(atPath: new, contents: d, attributes: [.posixPermissions: 0o600]) else { return }
        rename(new, file)
    }

    var open: [TripChange] { lock.withLock { pending.values.sorted { ($0.level == "high" ? 1 : 0, $0.at) > ($1.level == "high" ? 1 : 0, $1.at) } } }
    var watching: Int { lock.withLock { saved.files.values.filter(\.there).count } }

    private static let yours = [".claude/settings.json", ".claude/settings.local.json", ".claude.json", ".claude/CLAUDE.md", ".codex/config.toml", ".codex/hooks.json", ".codex/AGENTS.md", ".cursor/mcp.json", ".cursor/hooks.json", ".gemini/settings.json", ".gemini/GEMINI.md",
        ".codeium/windsurf/mcp_config.json", ".codeium/windsurf/hooks.json", ".gitconfig", ".ssh/config", ".ssh/authorized_keys", "Library/Application Support/Claude/claude_desktop_config.json", "Library/Application Support/Code/User/mcp.json", "Library/Application Support/Code/User/settings.json",
        ".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile"]
    private static let project = [".claude/settings.json", ".claude/settings.local.json", ".mcp.json", "CLAUDE.md", "AGENTS.md", ".codex/config.toml", ".codex/hooks.json", ".cursor/mcp.json", ".cursor/hooks.json", ".gemini/settings.json", ".vscode/tasks.json", ".vscode/mcp.json"]
    private func paths() -> [String] {
        let l = lock.withLock { saved.projects }; var o = Self.yours.map { home + "/" + $0 }, have = Set(o)
        for f in l { for p in Self.project where have.insert(f + "/" + p).inserted { o.append(f + "/" + p) } }
        return o
    }

    /// The folders agents have worked in lately. A new one's files are compared with nothing: what a project brings with it is news.
    func projects(_ folders: [String]) {
        lock.withLock {
            var have = Set<String>(); let isFolder = { (f: String) -> Bool in var d: ObjCBool = false; return FileManager.default.fileExists(atPath: f, isDirectory: &d) && d.boolValue }
            let l = Array((folders.filter { !$0.isEmpty && $0 != "/" && $0 != home && $0 != home + "/" && Self.looked($0, home) } + saved.projects).filter { have.insert($0).inserted && isFolder($0) }.prefix(60))
            if l == saved.projects { return }
            // the very first time, everything there is taken as known
            let first = saved.files.isEmpty; saved.projects = l; if !first { save() }
        }
    }
    /// macOS asks you before an app looks in these. A project kept in one isn't worth a question nobody expected.
    static func looked(_ f: String, _ home: String) -> Bool { !["/Desktop", "/Documents", "/Downloads", "/Library/Mobile Documents", "/Library/CloudStorage"].contains { GuardPaths.within(f, home + $0) } && !f.hasPrefix("/Volumes/") }

    /// Looks at every file that has changed since last time, or only at one. Cheap: a hundred or so times and sizes.
    func look(_ only: String? = nil) {
        var say: [TripChange] = [], any = false
        for p in only.map({ [$0] }) ?? paths() {
            var st = stat(); let there = stat(p, &st) == 0
            let now = there ? "\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec) \(st.st_size)" : "-"
            if lock.withLock({ seen[p] == now }) || there && st.st_size > Self.biggest { continue }
            guard let text = there ? FileManager.default.contents(atPath: p).map({ String(decoding: $0, as: UTF8.self) }) : "" else { continue }
            lock.withLock {
                seen[p] = now
                if saved.files[p] == nil {
                    if !started || !there { saved.files[p] = Kept(text: text, there: there, at: Date().timeIntervalSince1970); any = true; return }
                    saved.files[p] = Kept(at: Date().timeIntervalSince1970); any = true
                }
                if let c = compare(p, text, there) {
                    let old = pending[p]
                    if let old, old.hidden == c.hidden, old.added.map(\.key) == c.added.map(\.key), old.removed == c.removed { return }
                    pending[p] = c; any = true
                    if c.added.contains(where: { a in !(old?.added.contains { $0.key == a.key } ?? false) }) || c.hidden && old?.hidden != true { say.append(c) }
                } else if pending.removeValue(forKey: p) != nil { any = true }
            }
        }
        lock.withLock { if only == nil { started = true }; if any { save() } }
        say.forEach(tell)
        if any { changed() }
    }
    /// What's kept from last time counts, so a change made while Triage was closed is still found.
    func begin() { lock.withLock { started = !saved.files.isEmpty } }

    private func compare(_ p: String, _ text: String, _ there: Bool) -> TripChange? {
        let k = saved.files[p]!
        if text == k.text && there == k.there { return nil }
        let was = TripRead.facts(p, k.text), now = TripRead.facts(p, text)
        let added = now.filter { f in !was.contains { $0.key == f.key } }, gone = was.filter { f in !now.contains { $0.key == f.key } }.map(\.words), hidden = TripRead.hidden(text) && !TripRead.hidden(k.text)
        // the way it's written changed, or something that doesn't matter here: that's the new "as you know it"
        if added.isEmpty && gone.isEmpty && !hidden { saved.files[p] = Kept(text: text, there: there, at: k.at); return nil }
        let project = saved.projects.filter { GuardPaths.within(p, $0) }.max { $0.count < $1.count } ?? ""
        return TripChange(path: p, owner: TripRead.owner(p), project: (project as NSString).lastPathComponent, added: added, removed: gone, hidden: hidden, at: Date().timeIntervalSince1970, by: by(p))
    }

    /// "That's fine": this is how it should be from now on.
    func fine(_ p: String) {
        lock.withLock { pending[p] = nil; let d = FileManager.default.contents(atPath: p); saved.files[p] = Kept(text: d.map { String(decoding: $0, as: UTF8.self) } ?? "", there: d != nil, at: Date().timeIntervalSince1970); save() }
        changed()
    }
    /// Triage changed this file itself (you pressed Connect): only when nothing else in it is waiting for you.
    func mine(_ p: String) { if lock.withLock({ pending[p] == nil && saved.files[p] != nil }) { fine(p) } }

    /// "Put it back": the file as you last knew it. What's there now is kept beside it. nil when it worked.
    func back(_ p: String) -> String? {
        let fm = FileManager.default
        let why: String? = lock.withLock {
            guard let k = saved.files[p] else { return "Triage has no earlier copy of this one." }
            // through a shortcut to the real file (dotfiles kept elsewhere), keeping who may read it
            let real = URL(fileURLWithPath: p).resolvingSymlinksInPath().path, now = fm.contents(atPath: real), mode = (try? fm.attributesOfItem(atPath: real))?[.posixPermissions] ?? 0o600
            func put(_ d: Data) -> Bool { try? fm.createDirectory(atPath: (real as NSString).deletingLastPathComponent, withIntermediateDirectories: true); guard (try? d.write(to: URL(fileURLWithPath: real), options: .atomic)) != nil else { return false }; try? fm.setAttributes([.posixPermissions: mode], ofItemAtPath: real); return true }
            if let now { fm.createFile(atPath: p + ".changed", contents: now, attributes: [.posixPermissions: 0o600]) }
            var ok = true
            if !k.there { if now != nil { ok = (try? fm.removeItem(atPath: p)) != nil } }
            // Claude Code keeps its own notes in this one all day long: only the connectors in it go back
            else if (p as NSString).lastPathComponent == ".claude.json", let now, var cur = GuardRead.object(String(decoding: now, as: UTF8.self)), let old = GuardRead.object(k.text) {
                cur["mcpServers"] = old["mcpServers"]
                if var ps = cur["projects"] as? [String: Any] { for (f, v) in ps { if var e = v as? [String: Any] { e["mcpServers"] = ((old["projects"] as? [String: Any])?[f] as? [String: Any])?["mcpServers"]; ps[f] = e } }; cur["projects"] = ps }
                ok = (try? JSONSerialization.data(withJSONObject: cur, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])).map(put) ?? false
            } else { ok = put(Data(k.text.utf8)) }
            if !ok { return "macOS didn't let Triage write to it." }
            pending[p] = nil; seen[p] = nil; return nil
        }
        if why == nil { changed() }
        return why
    }
}
