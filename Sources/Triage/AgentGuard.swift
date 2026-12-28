import Foundation
import AppKit
import Combine

// Agent Guard at work. The agents run `triage guard` before each action (their own hooks). It reads what's about to happen,
// checks your rules, and either says nothing (go on, and ask as you usually would), says no, or asks you: on this Mac, and
// on your phone once you're away. It's a seat belt, not a wall: an agent that means harm could find another way, and one
// that's only wrong is stopped. Windows has the same (Triage.Core/Guard/AgentGuard.cs).

/// What `triage guard` prints, in each agent's own words. Pure.
enum GuardSay {
    static let agents: [(id: String, name: String)] = [("claude", "Claude Code"), ("codex", "Codex"), ("cursor", "Cursor"), ("gemini", "Gemini CLI")]
    static func name(_ id: String) -> String { agents.first { $0.id == id }?.name ?? "Claude Code" }

    /// Nothing to say against it. Never "allow": that would skip the agent's own questions.
    static func go(_ from: String) -> String? { from == "Cursor" || from == "Gemini CLI" ? "{}" : nil }
    static func no(_ from: String, _ why: String) -> String {
        switch from {
        case "Cursor": return GuardRead.text(["permission": "deny", "user_message": "Stopped by Triage: \(why.components(separatedBy: ". ")[0]).", "agent_message": why])
        case "Gemini CLI": return GuardRead.text(["decision": "deny", "reason": why])
        default: return GuardRead.text(["hookSpecificOutput": ["hookEventName": "PreToolUse", "permissionDecision": "deny", "permissionDecisionReason": why]])
        }
    }

    static let longest = 8000
    /// What you're shown: the action itself, then which rule it met, and where. raw: the same words the agent's own question would have.
    static func question(_ from: String, _ hook: [String: Any], _ a: GuardAct, _ v: GuardVerdict) -> (ask: Ask, raw: String)? {
        var h = hook; h["hook_event_name"] = "PermissionRequest"; if h["tool_name"] == nil { h["tool_name"] = a.tool }; if h["tool_input"] == nil { h["tool_input"] = ["command": a.what] }
        let raw = AskFormat.read(from, h)?.text ?? a.what; var text: String
        func more(_ s: String, _ n: Int) -> String { s.count > n ? s.prefix(n) + "\n… and \((s.count - n).formatted()) more characters" : s }
        if a.kind == "run" { if a.what.count > longest { return nil }; text = a.what }        // nobody should say yes to the half they can see
        else if a.kind == "write" {
            let names = String(a.paths.map(\.path).joined(separator: "\n").prefix(2000)), body = !a.what.isEmpty && raw.hasPrefix(a.what) ? raw.dropFirst(a.what.count).trimmingCharacters(in: .whitespacesAndNewlines) : a.tool == "apply_patch" ? raw : ""
            text = names + (body.isEmpty ? "" : "\n\n" + more(body, 2500))
        } else { text = more(a.kind == "tool" ? a.tool + "\n" + a.what : a.what, 3000) }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\nYour rule: \(v.rule)"
        return (Ask(from: from, kind: "permission", title: "\(from) wants to \(v.why)", text: text, folder: (a.folder as NSString).lastPathComponent, session: a.session, cut: false, blocks: false, guarded: true), raw)
    }
}

final class AgentGuard: ObservableObject {
    static let shared = AgentGuard()
    private let lock = NSLock()
    private var yes: [String: Double] = [:]        // what you said yes to, and when: the same thing again isn't a new question
    private var once: [String: Double] = [:]       // …and the agent's own question about it, which that yes answers too
    var rules: () -> GuardSet = { GuardStore.shared.rules }
    var log = GuardLog.shared
    static let again = 600.0
    static let tooLong = "Triage asks the person before this kind of command, and it's too long for them to read. Split it into shorter commands, or write the long part to a file first, and try again."
    static let closed = "Triage asks the person before this kind of thing, and it isn't running, so nobody could be asked. Don't do it another way. Tell them, and try again when Triage is open."

    private static func key(_ from: String, _ session: String, _ raw: String) -> String { "\(from)\n\(session)\n\(raw)" }
    private static var now: Double { Date().timeIntervalSince1970 }

    /// The agent's own question, straight after you said yes to the very same thing here. Good once, for a minute.
    func answered(_ ask: Ask) -> Bool {
        if ask.kind != "permission" || ask.cut { return false }
        return lock.withLock { once.removeValue(forKey: Self.key(ask.from, ask.session, ask.text)).map { Self.now - $0 < 60 } ?? false }
    }

    /// Blocks the calling thread. nil: go on. Otherwise why not. Everything is worked out again here: what `triage guard` thought isn't taken on trust.
    func decide(_ from: String, _ hook: [String: Any], alone: Bool, hungUp: () -> Bool = { false }) -> String? {
        let set = rules()
        guard set.on, let a = GuardRead.hook(from, hook) else { return nil }
        let v = GuardRules.decide(a, set)
        if v.level == "go" { return nil }
        if v.level == "never" { log.add(a, "stopped", v.rule); return GuardRules.told(v, person: false) }
        guard let q = GuardSay.question(from, hook, a, v) else { log.add(a, "stopped", v.rule); return Self.tooLong }
        let key = Self.key(from, a.session, q.raw)
        if lock.withLock({ () -> Bool in guard let at = yes[key], Self.now - at < Self.again else { return false }; once[key] = Self.now; return true }) { return nil }
        // a script with nobody watching isn't held up for an hour
        let got = Asks.shared.hold(q.ask, for: alone ? 300 : 3300, hungUp: hungUp)
        if got == nil, hungUp() { log.add(a, "gone", v.rule); return "Stopped" }
        let said = got?["answer"] as? String ?? "", words = (got?["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if said == "allow" {
            lock.withLock { yes = yes.filter { Self.now - $0.value <= Self.again }; yes[key] = Self.now; once[key] = Self.now }
            log.add(a, "approved", v.rule); return nil
        }
        log.add(a, said == "deny" ? "denied" : "nobody", v.rule)
        return said == "deny" ? GuardRules.told(v, person: true, why: words) : "Nobody answered in time, so it wasn't done. Carry on without it, or ask the person when they're back."
    }

    /// Holds a socket from `triage guard` open until there's an answer. On a thread of its own.
    func serve(_ c: Int32, _ g: [String: Any]) {
        let why = (g["hook"] as? [String: Any]).flatMap { decide(g["from"] as? String ?? "", $0, alone: g["alone"] as? Bool ?? false) { var b: UInt8 = 0; return recv(c, &b, 1, MSG_PEEK | MSG_DONTWAIT) == 0 } }
        if var d = try? JSONSerialization.data(withJSONObject: why.map { ["say": "no", "why": $0] } ?? ["say": "go"]) { d.append(0x0A); _ = d.withUnsafeBytes { Darwin.write(c, $0.baseAddress, d.count) } }
        close(c)
    }

    // MARK: Watching, in the running Triage

    private(set) var wire: Tripwire?
    @Published private(set) var changes: [TripChange] = []
    private var timer: DispatchSourceTimer?, projects = 0.0
    private let q = DispatchQueue(label: "triage.guard", qos: .utility)
    /// This Mac's own notification, and the phone's. Set by the app.
    var tell: (String, String) -> Void = { _, _ in }

    private var plan: AnyCancellable?
    func start() {
        sync(unlocked: License.isUnlocked)
        plan = License.shared.objectWillChange.debounce(for: .seconds(1), scheduler: DispatchQueue.main).map { License.isUnlocked }.removeDuplicates().sink { [weak self] in self?.sync(unlocked: $0) }
    }

    /// Main thread. After Triage's settings are read, and again after a change of plan or of the switch.
    func sync(unlocked: Bool, then: @escaping () -> Void = {}) {
        let set = GuardStore.shared.rules, on = unlocked && set.on
        q.async {
            // started first: what Triage writes itself has to be known as Triage's
            if on, self.timer == nil {
                let w = Tripwire(NSHomeDirectory(), (GuardLog.folder as NSString).appendingPathComponent("guard-files"), key: GuardStore.keychain(), by: Self.by)
                w.tell = { [weak self] c in self?.tell(Self.title(c), Self.words(c)) }
                w.changed = { [weak self, weak w] in let l = w?.open ?? []; DispatchQueue.main.async { self?.changes = l } }
                w.begin(); self.wire = w
                if w.tampered { self.tell("Agent Guard's list was changed", "Something other than Triage changed the list of files it watches, so it's starting again from how they are now. Look over your agents' settings.") }
                AIConnect.before = { w.look($0) }; AIConnect.after = { w.mine($0) }
                self.beat()
                let t = DispatchSource.makeTimerSource(queue: self.q); t.schedule(deadline: .now() + 5, repeating: 5, leeway: .seconds(1)); t.setEventHandler { [weak self] in self?.beat() }; t.resume(); self.timer = t
            }
            GuardSetup.apply(on ? set : nil)
            if !on, let t = self.timer { t.cancel(); self.timer = nil; self.wire = nil; AIConnect.before = { _ in }; AIConnect.after = { _ in }; DispatchQueue.main.async { self.changes = [] } }
            DispatchQueue.main.async { self.objectWillChange.send(); then() }
        }
    }
    private func beat() {
        guard let w = wire else { return }
        if Self.now - projects > 60 { projects = Self.now; let since = Self.now - 30 * 86400; w.projects(GuardTrail.runs(NSHomeDirectory(), since: since).map(\.folder) + log.since(since).map(\.folder)) }
        w.look()
    }
    /// Which agent did it, if one's own record says so in the last few minutes.
    private static func by(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent, since = now - 180
        return GuardTrail.runs(NSHomeDirectory(), since: since, most: 12).first { r in
            GuardTrail.acts(r).contains { a in a.at >= since && (a.paths.contains { $0.change && $0.path.lowercased() == path.lowercased() } || a.kind == "run" && a.what.contains(name)) }
        }?.from ?? ""
    }
    static func title(_ c: TripChange) -> String {
        if c.hidden { return "Hidden text in \((c.path as NSString).lastPathComponent)" }
        if !c.project.isEmpty { return "\(c.project): \(c.owner)'s settings changed" }
        return c.owner == "Your shell" ? "Your shell's startup file changed" : "\(c.owner)'s settings changed"
    }
    static func words(_ c: TripChange) -> String {
        func end(_ s: String) -> String { s.hasSuffix(".") ? s : s + "." }
        let top = c.added.first { $0.level == "high" } ?? c.added.first, more = c.added.count + c.removed.count - 1
        return (c.hidden ? "It has letters nobody can see, which an agent still reads." : top.map { end($0.words) } ?? "Taken out: " + end(c.removed.first ?? "")) + (more > 0 && !c.hidden ? " And \(more) more." : "") + (c.by.isEmpty ? "" : " \(c.by) did it.")
    }
}

/// `triage guard`, run by the agent. Always exits 0: a problem of Triage's own never stops an agent's ordinary work.
enum GuardCLI {
    static func run(_ a: [String]) -> Int32 {
        let from = GuardSay.name(a.firstIndex(of: "--from").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } ?? "claude")
        guard isatty(0) == 0 else { return 0 }
        if let t = answer(from, FileHandle.standardInput.readDataToEndOfFile(), GuardStore.reading().rules, .shared) { print(t) }
        return 0
    }

    /// The tests bring their own rules, and a stand-in for the running Triage.
    static func answer(_ from: String, _ input: Data, _ set: GuardSet, _ log: GuardLog, ask: (([String: Any]) -> [String: Any]?) = GuardCLI.ask) -> String? {
        guard set.on, let hook = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any], let act = GuardRead.hook(from, hook) else { return GuardSay.go(from) }
        let v = GuardRules.decide(act, set), keepsNone = from == "Cursor" || from == "Gemini CLI"      // no record Triage could read later
        if v.level == "go" { if keepsNone { log.add(act, "", "") }; return GuardSay.go(from) }
        if v.level == "never" { log.add(act, "stopped", v.rule); return GuardSay.no(from, GuardRules.told(v, person: false)) }
        // a whole file's worth of text isn't needed to ask about it
        var h = hook; h["content"] = nil
        if var i = h["tool_input"] as? [String: Any] { for (k, x) in i { if let s = x as? String, s.count > 20_000 { i[k] = String(s.prefix(20_000)) } }; h["tool_input"] = i }
        guard let r = ask(["from": from, "hook": h]) else { log.add(act, "nobody", v.rule); return GuardSay.no(from, AgentGuard.closed) }
        if r["say"] as? String == "go" { if keepsNone { log.add(act, "", "") }; return GuardSay.go(from) }
        return GuardSay.no(from, r["why"] as? String ?? GuardRules.told(v, person: false))
    }

    /// Asks the running Triage, opening it first when it isn't. nil: it couldn't be reached, or it closed before an answer.
    static func ask(_ g: [String: Any]) -> [String: Any]? {
        var g = g; g["alone"] = AskFormat.unattended(g["from"] as? String ?? "", env: ProcessInfo.processInfo.environment, parents: Ancestry.above())
        Thread.detachNewThread { Ancestry.hungUp(); exit(0) }
        let until = Date().addingTimeInterval(25); var s = AskCLI.connect(), opened = false
        while s == nil {
            if Date() > until { return nil }
            if !opened { opened = true; ConnectorCLI.openTriage() }
            usleep(400_000); s = AskCLI.connect()
        }
        guard let s, var d = try? JSONSerialization.data(withJSONObject: ["guard": g]) else { return nil }
        defer { close(s) }
        d.append(0x0A)
        var sent = 0
        while sent < d.count { let n = d.withUnsafeBytes { Darwin.write(s, $0.baseAddress! + sent, d.count - sent) }; if n <= 0 { return nil }; sent += n }
        var out = Data(), buf = [UInt8](repeating: 0, count: 4096)
        while !out.contains(0x0A) { let n = read(s, &buf, buf.count); if n <= 0 { return nil }; out.append(buf, count: n) }
        return (try? JSONSerialization.jsonObject(with: out)) as? [String: Any]
    }
}

/// Puts `triage guard` into each agent's own hooks, and takes exactly that back out. Everything else in the file stays.
enum GuardSetup {
    /// The tests bring their own folder and command.
    static var home = NSHomeDirectory(), command = { AIAlerts.shared.hookCommand }
    static func file(_ id: String) -> String { home + (["claude": "/.claude/settings.json", "codex": "/.codex/hooks.json", "cursor": "/.cursor/hooks.json"][id] ?? "/.gemini/settings.json") }
    static var found: [(id: String, name: String)] { GuardSay.agents.filter { FileManager.default.fileExists(atPath: (file($0.id) as NSString).deletingLastPathComponent) } }

    private static let lock = NSLock()
    private static var trouble: [String: String] = [:]
    /// Why this agent couldn't be set up.
    static func why(_ id: String) -> String? { lock.withLock { trouble[id] } }

    /// set: on for all but the ones you skipped. nil: off everywhere.
    static func apply(_ set: GuardSet?) {
        for (id, _) in found { let s = set.flatMap { !$0.skip.contains(id) && $0.anything ? $0 : nil }, why = put(id, s); lock.withLock { trouble[id] = why } }
    }
    static func on(_ id: String) -> Bool {
        let hooks = FileManager.default.contents(atPath: file(id)).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }?["hooks"] as? [String: Any] ?? [:]
        return ["PreToolUse", "BeforeTool", "beforeShellExecution"].contains { (hooks[$0] as? [[String: Any]] ?? []).contains(where: ours) }
    }
    static func ours(_ e: [String: Any]) -> Bool { (e["hooks"] as? [[String: Any]] ?? [e]).contains { let c = $0["command"] as? String ?? ""; return c.contains(" guard --from ") && c.lowercased().contains("triage") } }

    private static func put(_ id: String, _ s: GuardSet?) -> String? {
        let f = file(id), fm = FileManager.default, old = fm.contents(atPath: f), blank = old?.allSatisfy { [0x20, 0x09, 0x0A, 0x0D].contains($0) } ?? true
        if blank && s == nil { return nil }
        guard var root = blank ? [:] : (try? JSONSerialization.jsonObject(with: old!)) as? [String: Any] else {
            return s == nil ? nil : "Its settings file couldn't be read, so Triage left it alone: \(GuardPaths.tilde(f))"
        }
        var hooks = root["hooks"] as? [String: Any] ?? [:]; let cmd = "\"\(command())\" guard --from \(id)"
        func set(_ name: String, _ e: [String: Any]?) { var l = (hooks[name] as? [[String: Any]] ?? []).filter { !ours($0) }; if let e { l.append(e) }; hooks[name] = l.isEmpty ? nil : l }
        func nested(_ matcher: String?, _ timeout: Int) -> [String: Any]? { if s == nil { return nil }; var o: [String: Any] = ["hooks": [["type": "command", "command": cmd, "timeout": timeout] as [String: Any]]]; if let matcher { o["matcher"] = matcher }; return o }
        func flat(_ matcher: String? = nil) -> [String: Any] { var o: [String: Any] = ["command": cmd, "timeout": 3600]; if let matcher { o["matcher"] = matcher }; return o }
        switch id {
        // looking at files is most of what agents do: Claude Code only stops for it when a rule is about reading
        case "claude": set("PreToolUse", nested("Bash|PowerShell|Write|Edit|MultiEdit|NotebookEdit|mcp__.*" + (s?.reads == true ? "|Read|Grep|Glob" : "") + (s?.words.isEmpty == false ? "|WebFetch" : ""), 3600))
        case "codex": set("PreToolUse", nested(nil, 3600))        // one that never changes: Codex asks you to trust it again each time it does
        case "gemini": set("BeforeTool", nested(nil, 3_600_000))
        default:
            if s != nil, root["version"] == nil { root["version"] = 1 }
            set("beforeShellExecution", s == nil ? nil : flat()); set("beforeMCPExecution", s == nil ? nil : flat())
            set("beforeReadFile", s?.reads == true ? flat() : nil); set("preToolUse", s == nil ? nil : flat("Write|Delete"))
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        // the order in the file isn't a change
        if let old, let was = try? JSONSerialization.jsonObject(with: old) as? NSDictionary, was.isEqual(to: root) { return nil }
        AIConnect.before(f); defer { AIConnect.after(f) }
        if s == nil, root.isEmpty || id == "cursor" && root.count == 1 && root["version"] != nil { try? fm.removeItem(atPath: f); return nil }
        guard let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return "Triage couldn't write its settings." }
        if let old, !old.isEmpty, !fm.fileExists(atPath: f + ".before-triage") { fm.createFile(atPath: f + ".before-triage", contents: old, attributes: [.posixPermissions: 0o600]) }
        let real = URL(fileURLWithPath: f).resolvingSymlinksInPath(), mode = (try? fm.attributesOfItem(atPath: real.path))?[.posixPermissions] ?? 0o644
        guard (try? out.write(to: real, options: .atomic)) != nil else { return "macOS didn't let Triage write to \(GuardPaths.tilde(f))." }
        try? fm.setAttributes([.posixPermissions: mode], ofItemAtPath: real.path)
        return nil
    }
}
