import Foundation

// Agent Guard: the flight recorder. What each agent did, session by session.
//
// Claude Code and Codex already write down everything they do, on this Mac, so there's nothing to set up and last week is
// there too. This reads those files and never changes them. Cursor and Gemini CLI are recorded as they go, once the guard is
// on for them, in Triage's own file. Nothing here leaves the Mac. Windows has the same (Triage.Core/Guard/GuardTrail.cs).

/// One session of one agent. file: where its own record is ("" when it's in Triage's).
struct GuardRun: Identifiable, Equatable {
    var id: String, from: String, folder: String, title: String, began: Double, last: Double, file: String
    var project: String { let n = (folder as NSString).lastPathComponent; return n.isEmpty ? "Somewhere" : n }
}

enum GuardTrail {
    private static let lock = NSLock()
    private static var heads: [String: GuardRun] = [:], read: [String: (size: UInt64, acts: [GuardAct])] = [:]
    private static func s(_ v: Any?) -> String { v as? String ?? "" }
    private static let fine: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }(), plain = ISO8601DateFormatter()
    private static func time(_ v: Any?) -> Double { let t = s(v); return t.isEmpty ? 0 : (fine.date(from: t) ?? plain.date(from: t))?.timeIntervalSince1970 ?? 0 }

    /// Line by line, without holding a big file in memory. `each` says whether to go on.
    private static func lines(_ file: String, _ each: (Data) -> Bool) {
        guard let f = fopen(file, "r") else { return }
        defer { fclose(f) }
        var b: UnsafeMutablePointer<CChar>?, n = 0
        defer { free(b) }
        while case let k = getline(&b, &n, f), k > 0 { if !autoreleasepool(invoking: { each(Data(bytes: b!, count: k)) }) { return } }
    }
    private static func object(_ d: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }

    // MARK: Which sessions there are

    /// The newest first. `home` is where the agents keep their files (the tests bring their own).
    static func runs(_ home: String, since: Double, most: Int = 200) -> [GuardRun] {
        let fm = FileManager.default; var found: [(file: String, from: String, at: Double)] = []
        func look(_ f: String, _ from: String) { if let at = ((try? fm.attributesOfItem(atPath: f))?[.modificationDate] as? Date)?.timeIntervalSince1970, at >= since { found.append((f, from, at)) } }
        let projects = home + "/.claude/projects"
        for d in (try? fm.contentsOfDirectory(atPath: projects)) ?? [] { for f in (try? fm.contentsOfDirectory(atPath: projects + "/" + d)) ?? [] where f.hasSuffix(".jsonl") { look("\(projects)/\(d)/\(f)", "Claude Code") } }
        let codex = home + "/.codex/sessions"
        if let e = fm.enumerator(atPath: codex) { while let f = e.nextObject() as? String { let n = (f as NSString).lastPathComponent; if n.hasPrefix("rollout-"), n.hasSuffix(".jsonl") { look(codex + "/" + f, "Codex") } } }
        return found.sorted { $0.at > $1.at }.prefix(most).compactMap { head($0.file, $0.from, $0.at) }
    }

    private static func head(_ file: String, _ from: String, _ last: Double) -> GuardRun? {
        if var h = lock.withLock({ heads[file] }) { h.last = max(h.began, last); return h }
        var id = ((file as NSString).lastPathComponent as NSString).deletingPathExtension, folder = "", title = "", began = 0.0, n = 0, acts = false
        lines(file) { l in
            n += 1; if n > 400 || !folder.isEmpty && !title.isEmpty && began > 0 { return false }
            guard let o = object(l) else { return true }
            let p = o["payload"] as? [String: Any], type = s(o["type"])
            if began == 0 { began = time(o["timestamp"]) }
            if folder.isEmpty { folder = s(o["cwd"]).isEmpty ? s(p?["cwd"]) : s(o["cwd"]) }
            if type == "session_meta", !s(p?["id"]).isEmpty { id = s(p?["id"]) }
            if title.isEmpty { title = asked(o, p) }
            acts = acts || type == "assistant" || type == "response_item"
            return true
        }
        if folder.isEmpty || !acts && title.isEmpty { return nil }
        let run = GuardRun(id: id, from: from, folder: folder, title: title, began: began > 0 ? began : last, last: max(began, last), file: file)
        if !title.isEmpty { lock.withLock { if heads.count > 2000 { heads = [:] }; heads[file] = run } }
        return run
    }
    /// The first thing you asked it, on one line. What the tools add around it is left out.
    private static func asked(_ o: [String: Any], _ p: [String: Any]?) -> String {
        let content: Any? = s(o["type"]) == "user" && o["isMeta"] == nil ? (o["message"] as? [String: Any])?["content"] : s(p?["type"]) == "message" && s(p?["role"]) == "user" ? p?["content"] : nil
        var t = s(content)
        if t.isEmpty, let a = content as? [[String: Any]] { t = a.map { s($0["text"]) }.first { !$0.isEmpty && !$0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") && !$0.hasPrefix("# AGENTS.md") } ?? "" }
        if t.count > 20_000 { t = String(t.prefix(20_000)) }
        t = Rx.swap(t, #"(?s)<([\w-]+)>.*?</\1>"#, " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("<") || t.hasPrefix("Caveat:") || t.hasPrefix("# AGENTS.md") ? "" : ConnectorStore.plain(Rx.flat(t), 120)
    }

    // MARK: What one did

    static func acts(_ r: GuardRun) -> [GuardAct] {
        let fm = FileManager.default
        guard let size = (try? fm.attributesOfItem(atPath: r.file))?[.size] as? UInt64 else { return [] }
        if let hit = lock.withLock({ read[r.file] }), hit.size == size { return hit.acts }
        var l = parse(r, r.file)
        // a session's helpers write in a folder of their own beside it
        let sub = (r.file as NSString).deletingPathExtension + "/subagents"
        if let e = fm.enumerator(atPath: sub) { while let f = e.nextObject() as? String { if f.hasSuffix(".jsonl") { l += parse(r, sub + "/" + f) } } }
        l = l.enumerated().sorted { $0.element.at == $1.element.at ? $0.offset < $1.offset : $0.element.at < $1.element.at }.map(\.element)
        lock.withLock { if read.count > 12 { read = [:] }; read[r.file] = (size, l) }
        return l
    }

    private static let marks = ["tool_use", "tool_result", "_call", "turn_context"].map { Data($0.utf8) }
    private static func parse(_ r: GuardRun, _ file: String) -> [GuardAct] {
        var o: [(id: String, act: GuardAct)] = [], how: [String: Bool] = [:], seen = Set<String>(), folder = r.folder
        lines(file) { line in
            guard marks.contains(where: { line.range(of: $0) != nil }), let d = object(line) else { return true }
            let at = time(d["timestamp"]), type = s(d["type"]); if !s(d["cwd"]).isEmpty { folder = s(d["cwd"]) }
            func add(_ id: String, _ tool: String, _ a: [String: Any]) { o.append((id, GuardRead.tool(r.from, r.id, folder, tool, a, at: at))) }
            if type == "assistant" || type == "user", let parts = (d["message"] as? [String: Any])?["content"] as? [[String: Any]] {      // it keeps copies of what it sent, too
                for p in parts {
                    if s(p["type"]) == "tool_use", seen.insert(s(p["id"])).inserted { add(s(p["id"]), s(p["name"]), p["input"] as? [String: Any] ?? [:]) }
                    else if s(p["type"]) == "tool_result" { how[s(p["tool_use_id"])] = p["is_error"] as? Bool != true }
                }
            }
            guard let q = d["payload"] as? [String: Any] else { return true }
            if type == "turn_context", !s(q["cwd"]).isEmpty { folder = s(q["cwd"]) }
            let id = s(q["call_id"])
            switch s(q["type"]) {
            case "function_call": add(id, s(q["name"]), GuardRead.object(s(q["arguments"])) ?? [:])
            case "custom_tool_call": add(id, s(q["name"]), ["input": s(q["input"]), "command": s(q["input"])])
            case "local_shell_call": add(id, "local_shell", ["command": (q["action"] as? [String: Any])?["command"] ?? ""])
            case "web_search_call": add("", "web_search", ["query": s((q["action"] as? [String: Any])?["query"])])
            case "function_call_output", "custom_tool_call_output":
                let said = String((s(q["output"]).isEmpty ? q["output"].map { JSONSerialization.isValidJSONObject($0) ? GuardRead.text($0) : "" } ?? "" : s(q["output"])).prefix(4000))
                if let m = Rx.all(said, #"exit(?:ed with)?[_ ]code"?:?\s*(-?\d+)"#).first { how[id] = m[1] == "0" } else if said.hasPrefix("Command blocked by") { how[id] = false }
            default: break
            }
            return true
        }
        return o.map { x in var a = x.act; if let w = how[x.id] { a.went = w }; return a }
    }

    /// These, and the ones only Triage has written down (Cursor, Gemini CLI).
    static func all(_ home: String, _ log: GuardLog, since: Double) -> [GuardRun] {
        let mine = Dictionary(grouping: log.since(since).filter { ["Cursor", "Gemini CLI"].contains($0.from) }) { $0.from + "\n" + $0.session }.values
            .map { g in GuardRun(id: g[0].session, from: g[0].from, folder: g[0].folder, title: "", began: g[0].at, last: g.last!.at, file: "") }
        return (runs(home, since: since, most: 400) + mine).sorted { $0.last > $1.last }
    }
    static func acts(_ r: GuardRun, _ log: GuardLog) -> [GuardAct] {
        if !r.file.isEmpty { return acts(r) }
        return log.since(r.began).filter { $0.from == r.from && $0.session == r.id }.map { e in
            GuardAct(from: e.from, session: e.session, folder: e.folder, kind: e.kind, tool: e.tool, what: e.what, paths: ["write", "read"].contains(e.kind) ? [GuardPath(path: GuardPaths.full(e.what, e.folder), change: e.kind == "write")] : [], effects: e.effects, at: e.at)
        }
    }

    /// A session as plain text, to keep or send to someone.
    static func text(_ r: GuardRun, _ acts: [GuardAct]) -> String {
        func at(_ t: Double, _ d: DateFormatter.Style, _ c: DateFormatter.Style) -> String { DateFormatter.localizedString(from: Date(timeIntervalSince1970: t), dateStyle: d, timeStyle: c) }
        var o = "\(r.from) in \(r.folder)\n\(at(r.began, .full, .short)) to \(at(r.last, .full, .short))\n" + (r.title.isEmpty ? "" : "Asked: \(r.title)\n") + "\n"
        for a in acts { o += "\(a.at > 0 ? at(a.at, .none, .medium) : "")  \(a.kind == "run" ? "$ " + mask(a.what.trimmingCharacters(in: .whitespacesAndNewlines)) : line(a))\(a.effects.isEmpty ? "" : "  [\(a.effects.map(word).joined(separator: ", "))]")\(a.went == false ? "  (didn't work)" : "")\n" }
        return o
    }

    // MARK: In words

    static func line(_ a: GuardAct) -> String {
        switch a.kind {
        case "run": return mask(Rx.flat(a.what))
        case "write": return (a.has("delete") ? "Deleted " : "Changed ") + short(a)
        case "read": return "Looked at " + (a.paths.isEmpty ? a.what : short(a))
        case "web": return "Opened " + a.what
        case "agent": return "Started a helper: " + a.what
        case "tool": return "Used " + Rx.swap(a.tool, "^(mcp__|mcp_|MCP:)", "", fold: false).replacingOccurrences(of: "__", with: ", ")
        default: return a.tool
        }
    }
    private static func short(_ a: GuardAct) -> String {
        guard let f = a.paths.first else { return a.what }
        let one = !a.folder.isEmpty && GuardPaths.within(f.path, a.folder) && f.path.count > a.folder.count ? f.path.dropFirst(a.folder.count).trimmingCharacters(in: ["/"]) : GuardPaths.tilde(f.path)
        return a.paths.count == 1 ? one : "\(one) and \(a.paths.count - 1) more"
    }
    /// What an effect is called, on a label.
    static func word(_ e: String) -> String {
        ["wipe": "Deletes a lot", "delete": "Deletes", "secret": "Passwords or keys", "settings": "Agent settings", "history": "Shared history", "online": "Online", "install": "Installs", "admin": "Administrator", "outside": "Outside the project", "hidden": "Runs a script"][e] ?? e
    }

    private static let keys = #"\b(sk-[A-Za-z0-9_-]{12,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}|xox[abprs]-[\w-]{10,}|AKIA[A-Z0-9]{16}|AIza[\w-]{30,}|eyJ[\w-]{10,}\.[\w-]{10,}\.[\w-]*|glpat-[\w-]{16,}|npm_[A-Za-z0-9]{30,})|((?:password|passwd|secret|token|api[_-]?key|authorization|bearer)["']?\s*[:= ]\s*["']?(?:bearer\s+)?)([^\s"'&|;,]{8,})"#
    /// Keys that give themselves away are never shown, or kept.
    static func mask(_ t: String) -> String {
        var o = "", at = t.startIndex
        for m in Rx.of(keys).matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            guard let r = Range(m.range, in: t) else { continue }
            o += t[at..<r.lowerBound]; at = r.upperBound
            if let two = Range(m.range(at: 2), in: t), let three = Range(m.range(at: 3), in: t) { o += t[three].hasPrefix("$") ? String(t[r]) : t[two] + "••••" } else { o += t[r].prefix(4) + "••••" }
        }
        return o + t[at...]
    }
}

/// What the guard itself saw: everything it stopped or asked about, and for agents that keep no record of their own,
/// everything they did.
final class GuardLog {
    struct Entry: Codable { var at = 0.0, from = "", session = "", folder = "", tool = "", kind = "", what = "", effects: [String] = [], said = "", rule = "" }
    static let folder: String = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Triage").path
        try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
        return d
    }()
    static let shared = GuardLog(folder + "/guard-log.jsonl")
    private let file: String, lock = NSLock(); private var all: [Entry]?, size: UInt64 = .max
    init(_ file: String) { self.file = file }

    private func entries() -> [Entry] {
        // `triage guard` writes here too, from its own process
        let n = (try? FileManager.default.attributesOfItem(atPath: file))?[.size] as? UInt64 ?? 0
        if let all, n == size { return all }
        size = n
        var l = (FileManager.default.contents(atPath: file) ?? Data()).split(separator: 0x0A).compactMap { try? JSONDecoder().decode(Entry.self, from: $0) }
        if l.count > 6000 {
            l = Array(l.suffix(4000)); var d = Data(); for e in l { if let x = try? JSONEncoder().encode(e) { d += x + [0x0A] } }
            try? d.write(to: URL(fileURLWithPath: file), options: .atomic); size = UInt64(d.count)
        }
        all = l; return l
    }
    /// said: "stopped", "approved", "denied", "nobody" (no answer), "gone" (the agent moved on), or "" for something only noted.
    func add(_ a: GuardAct, _ said: String, _ rule: String) {
        let e = Entry(at: Date().timeIntervalSince1970, from: a.from, session: a.session, folder: a.folder, tool: a.tool, kind: a.kind, what: GuardTrail.mask(Self.clip(a.what)), effects: a.effects, said: said, rule: rule)
        guard var d = try? JSONEncoder().encode(e) else { return }
        d.append(0x0A)
        lock.withLock {
            let f = open(file, O_WRONLY | O_APPEND | O_CREAT, 0o600); guard f >= 0 else { return }
            _ = d.withUnsafeBytes { Darwin.write(f, $0.baseAddress, d.count) }; close(f)
        }
    }
    static func clip(_ s: String) -> String { s.count > 600 ? s.prefix(600) + "…" : s }
    func since(_ t: Double) -> [Entry] { lock.withLock { entries().filter { $0.at >= t } } }
}
