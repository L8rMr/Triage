import Foundation
import Darwin

// MARK: - Answering an AI agent from the phone
//
// Claude Code and Codex run `triage ask` when they need a person (their own PermissionRequest and Stop hooks). It waits
// for the phone's answer and prints it in the form the agent expects. Printing nothing means "ask at the computer", and
// that is what happens whenever anything is off: Triage closed, no phone, no answer, someone back at the keyboard.
// Nothing here can approve by itself: only an answer from a phone with Full control turns into an "allow".
// The PC has the same rules (Windows/Triage.Core/Remote/Asks.cs): change both together.

struct AskChoice {
    let question: String
    let many: Bool
    let options: [String]
}

/// What the phone is shown. The agent's own request stays with the `triage ask` that's waiting.
struct Ask: Identifiable {
    let id: String, from: String, kind: String, title: String, text: String, folder: String
    let session: String     // which of the agent's conversations: two can be open at once
    let choices: [AskChoice]
    let cut: Bool
    let blocks: Bool        // the agent shows nothing at the computer while it waits for us
    let about: String       // the agent's own few words for what a command does ("" when it gave none)
    let guarded: Bool       // one of your own rules is asking (Agent Guard): shown on this Mac straight away, and its words are Triage's

    init(from: String, kind: String, title: String, text: String, folder: String, session: String = "", choices: [AskChoice] = [], cut: Bool, blocks: Bool, about: String = "", guarded: Bool = false) {
        self.id = Self.newID(kind, text, cut)
        (self.from, self.kind, self.title, self.text, self.folder, self.session) = (from, kind, title, text, folder, session)
        (self.choices, self.cut, self.blocks) = (choices, cut, blocks)
        self.about = about; self.guarded = guarded
    }

    init?(_ o: [String: Any]?) {
        guard let o, let id = o["id"] as? String, id.hasPrefix("ask-"), let from = o["from"] as? String, let kind = o["kind"] as? String,
              let title = o["title"] as? String, let text = o["text"] as? String else { return nil }
        (self.id, self.from, self.kind, self.title, self.text) = (id, from, kind, title, text)
        folder = o["folder"] as? String ?? ""
        // only Triage itself can say a request's words are its own: one that comes in saying so is shown like any other
        session = (o["session"] as? String).flatMap { $0 == Connector.session ? nil : $0 } ?? ""
        cut = o["cut"] as? Bool ?? true
        blocks = o["blocks"] as? Bool ?? true
        about = o["about"] as? String ?? ""; guarded = false
        choices = (o["choices"] as? [[String: Any]] ?? []).map {
            AskChoice(question: $0["question"] as? String ?? "", many: $0["many"] as? Bool ?? false, options: $0["options"] as? [String] ?? [])
        }
    }

    /// The whole request fits in a notification, so it can be approved from there. Anything longer has to be opened and
    /// read first: nobody should approve the half of a command they can see.
    static func fits(_ kind: String, _ text: String, _ cut: Bool) -> Bool { !cut && kind == "permission" && text.count <= 160 && !text.contains("\n") }
    var short: Bool { Self.fits(kind, text, cut) }

    /// The kind is in the id, because an id is all that survives every way an alert can reach a phone: p can be approved
    /// from the notification, l has to be opened and read, c is a question to pick from, r takes a reply.
    static func newID(_ kind: String, _ text: String, _ cut: Bool) -> String {
        "ask-\(kind == "choice" ? "c" : kind == "reply" ? "r" : fits(kind, text, cut) ? "p" : "l")-\(UUID().uuidString)"
    }
    /// One line for the notification. Never passes for the whole when it isn't.
    var line: String { short ? text : AIAlerts.clip(text, 200) }

    var wire: [String: Any] {
        ["id": id, "from": from, "kind": kind, "title": title, "text": text, "folder": folder, "session": session, "cut": cut, "short": short, "blocks": blocks, "about": about, "connector": session == Connector.session || guarded, "guard": guarded,
         "choices": choices.map { ["question": $0.question, "many": $0.many, "options": $0.options] as [String: Any] }]
    }
}

/// The agents' hook formats, in and out. Pure, so every case is tested (`--ask-check`).
enum AskFormat {
    static let most = 8000

    /// nil: not something to send to a phone.
    static func read(_ from: String, _ hook: [String: Any], window: Bool = false) -> Ask? {
        // in a window it's like Codex: held only when nobody's there, so its own prompt is never kept from someone at the desk
        let codex = from == "Codex" || window
        let folder = ((hook["cwd"] as? String ?? "") as NSString).lastPathComponent, session = String((hook["session_id"] as? String ?? "").prefix(80))
        func clip(_ s: String) -> (String, Bool) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.count > most ? (String(t.prefix(most)), true) : (t, false)
        }
        if hook["hook_event_name"] as? String == "Stop" {
            let (said, cut) = clip(hook["last_assistant_message"] as? String ?? "")
            return said.isEmpty ? nil : Ask(from: from, kind: "reply", title: "\(from) is done", text: said, folder: folder, session: session, cut: cut, blocks: true)
        }
        guard hook["hook_event_name"] as? String == "PermissionRequest", let tool = hook["tool_name"] as? String, !tool.isEmpty else { return nil }
        let input = hook["tool_input"] as? [String: Any] ?? [:]
        func s(_ k: String) -> String? { (input[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        if tool == "AskUserQuestion" {
            let qs = (input["questions"] as? [[String: Any]] ?? []).map { q in
                AskChoice(question: q["question"] as? String ?? "", many: q["multiSelect"] as? Bool ?? false,
                          options: (q["options"] as? [[String: Any]] ?? []).compactMap { $0["label"] as? String }.filter { !$0.isEmpty })
            }
            guard !qs.isEmpty, !qs.contains(where: { $0.question.isEmpty }) else { return nil }
            let (t, cut) = clip(qs.map(\.question).joined(separator: "\n"))
            return Ask(from: from, kind: "choice", title: "\(from) has a question", text: t, folder: folder, session: session, choices: qs, cut: cut, blocks: codex)
        }
        // what it wants, in full: a command, a file and what goes in it, a plan, or the raw request for anything else
        let title: String, text: String
        if let c = s("command") { title = "\(from) wants to run"; text = c }
        else if let p = s("plan") { title = "\(from) has a plan"; text = p }
        else if let f = s("file_path") {
            title = tool == "Read" ? "\(from) wants to read a file" : "\(from) wants to change a file"
            text = (s("content") ?? s("new_string")).map { f + "\n\n" + $0 } ?? f
        } else if let u = s("url") { title = "\(from) wants to open"; text = u }
        else {
            title = "\(from) wants to use \(tool)"
            text = input.isEmpty ? tool : (try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? tool
        }
        let (t, cut) = clip(text)
        return Ask(from: from, kind: "permission", title: title, text: t, folder: folder, session: session, cut: cut, blocks: codex,
                   about: s("command") == nil ? "" : AIAlerts.clip(s("description") ?? "", 120))
    }

    /// What to print for the agent. nil (print nothing) unless the answer is one it was asked for.
    static func write(_ ask: Ask, _ hook: [String: Any], _ answer: [String: Any]) -> String? {
        let what = answer["answer"] as? String ?? ""
        let said = (answer["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let input = hook["tool_input"] as? [String: Any]
        var d: [String: Any]
        if ask.kind == "reply" {
            guard what == "reply", !said.isEmpty else { return nil }
            return json(["decision": "block", "reason": said])
        }
        let who = answer["here"] as? Bool == true ? "Denied" : "Denied from the phone"
        if what == "deny" { d = ["behavior": "deny", "message": said.isEmpty ? who : who + ": " + said] }
        else if what == "allow", ask.kind == "permission", !ask.cut {       // nobody could have read all of it
            d = ["behavior": "allow"]
            // Claude Code wants a plan handed back with its approval
            if hook["tool_name"] as? String == "ExitPlanMode", let input { d["updatedInput"] = input }
        } else if what == "choose", ask.kind == "choice", let picked = answer["answers"] as? [String: Any], var back = input {
            var a: [String: String] = [:]
            for c in ask.choices {
                let v = (picked[c.question] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !v.isEmpty else { return nil }         // half an answer isn't one
                a[c.question] = v
            }
            back["answers"] = a
            d = ["behavior": "allow", "updatedInput": back]
        } else { return nil }
        return json(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": d] as [String: Any]])
    }

    private static func json(_ o: [String: Any]) -> String? {
        (try? JSONSerialization.data(withJSONObject: o, options: [.withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Claude Code inside the Claude desktop app, VS Code, or another editor: started by a program, but with a person looking.
    static func inWindow(_ from: String, env: [String: String]) -> Bool {
        guard from != "Codex", let e = env["CLAUDE_CODE_ENTRYPOINT"] else { return false }
        return e.hasPrefix("claude-desktop") || e == "claude-vscode" || e == "claude-jetbrains"
    }

    /// Scripts and scheduled runs have nobody to ask and must never be held up.
    static func unattended(_ from: String, env: [String: String], parents: [[String]]) -> Bool {
        if from == "Codex" {
            return parents.contains { args in
                (args.first.map { ($0 as NSString).lastPathComponent.contains("codex") } == true || args.dropFirst().first?.contains("codex") == true)
                    && args.dropFirst().contains { ["exec", "e", "review"].contains($0) }
            }
        }
        if inWindow(from, env: env) { return false }
        if let a = env["CLAUDE_CODE_SESSION_ATTENDED"], !a.isEmpty { return a == "0" }
        if let e = env["CLAUDE_CODE_ENTRYPOINT"], !e.isEmpty { return e != "cli" }
        return false
    }

    /// Claude Code doesn't tell a waiting hook that you answered at the computer, but it writes the outcome to the
    /// session's log: true once the request that was open when we started has one.
    static func settled(_ log: String, _ hook: [String: Any]) -> Bool {
        let tool = hook["tool_name"] as? String, input = NSDictionary(dictionary: hook["tool_input"] as? [String: Any] ?? [:])
        var open = Set<String>(), seen = false
        for line in log.split(separator: "\n") where line.contains("tool_use") || line.contains("tool_result") {
            guard let o = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
                  let c = (o["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            for x in c {
                if x["type"] as? String == "tool_use", x["name"] as? String == tool, input.isEqual(to: x["input"] as? [String: Any] ?? [:]), let id = x["id"] as? String {
                    open.insert(id); seen = true
                }
                if x["type"] as? String == "tool_result", let id = x["tool_use_id"] as? String { open.remove(id) }
            }
        }
        return seen && open.isEmpty
    }
}

/// An agent stopped for you while you were still at the Mac, or had only just left. It isn't on your phone, but it isn't
/// forgotten either: if you don't touch the Mac again, your phone hears once you've really been away. The agent does
/// nothing for this. Pure: the clock and the keyboard come in from outside, so every case is tested. Windows: the same.
final class AskLater {
    struct Entry { var key: String, from: String, session: String, title: String, message: String, at: Double, grace: Double, hook: Bool }
    private let lock = NSLock()
    private var list: [Entry] = [], sent: [String: Double] = [:]
    static let keep = 3600.0
    var count: Int { lock.withLock { list.count } }

    /// From a hook that knows what it's about. The newest from the same conversation is the one that counts.
    func add(_ a: Ask, now: Double, machine: String) {
        let done = a.kind == "reply"
        // using the Mac right after a question means you saw it; a finished job is still news if you leave half a minute later
        let e = Entry(key: "\(a.from)|\(a.session.isEmpty ? a.folder : a.session)", from: a.from, session: a.session, title: a.title, message: done ? a.line : "Waiting at the \(machine): \(a.line)", at: now, grace: done ? 30 : 3, hook: true)
        lock.withLock { list.removeAll { $0.key == e.key || ($0.from == e.from && !$0.hook) }; list.append(e) }
    }

    /// From a tool's own "I've stopped", which says less: only when nothing better is there.
    func add(from: String, title: String, message: String, now: Double) {
        lock.withLock {
            guard !list.contains(where: { $0.from == from && $0.hook }) else { return }
            list.removeAll { $0.from == from }
            list.append(Entry(key: from, from: from, session: "", title: title, message: message, at: now, grace: 3, hook: false))
        }
    }

    /// What to send now. `idle`: seconds since the Mac was last touched. `holding`: already asking through the phone (agent, conversation).
    func due(now: Double, idle: Double, away: Double, holding: (String, String) -> Bool) -> [Entry] {
        lock.withLock {
            list.removeAll { now - $0.at > Self.keep || now - idle > $0.at + $0.grace || holding($0.from, $0.session) }
            guard idle >= away else { return [] }
            defer { list = [] }
            for e in list { sent[e.from] = now }
            return list
        }
    }

    /// Claude Code says "waiting for you" a minute after it's done, too: once is enough until you've touched the Mac.
    func told(_ from: String, now: Double, idle: Double) -> Bool { lock.withLock { sent[from].map { now >= $0 && now - idle <= $0 } ?? false } }
}

/// Everything waiting for an answer on this Mac.
final class Asks {
    static let shared = Asks()

    // what the rest of Triage tells it (the tests put their own in). Called from background threads.
    var on: () -> Bool = { false }
    var idle: () -> Double = { AIAlerts.idleSeconds() }
    var awaySeconds: () -> Double = { Double(AIPrefs.awaySeconds) }
    /// Sends it to the phones. False when there's no phone that could answer.
    var tell: (Ask) -> Bool = { _ in false }
    /// It's settled: phones take it down.
    var gone: (String) -> Void = { _ in }
    /// Nobody could be asked through the phone just now; it may still want telling later.
    var missed: (Ask) -> Void = { _ in }
    /// Sends an ordinary alert, no buttons.
    var plain: (AskLater.Entry) -> Void = { _ in }
    var longest: TimeInterval = 55 * 60

    private final class Waiting {
        let ask: Ask, at = Date()
        let ready = DispatchSemaphore(value: 0)
        var answer: [String: Any]?
        var told = false, done = false
        init(_ a: Ask) { ask = a }
    }
    private let lock = NSLock()
    private var open: [String: Waiting] = [:]

    /// Every question still open, for this Mac's own Alerts.
    var waiting: [Ask] { lock.withLock { open.values.filter { !$0.done }.map(\.ask) } }
    var pending: [Ask] { lock.withLock { open.values.filter { $0.told && !$0.done }.map(\.ask) } }
    /// This agent has a question open here, on the phone already or about to be. With a conversation, only that one's: a
    /// question waiting in one window mustn't swallow what another has to say.
    func holding(_ from: String, _ session: String = "") -> Bool {
        lock.withLock { open.values.contains { $0.ask.from == from && !$0.done && (session.isEmpty || $0.ask.session.isEmpty || $0.ask.session == session) } }
    }

    /// Blocks the calling thread until the phone answers. nil: ask at the computer. `hungUp` is the agent leaving
    /// (answered there, or Escape).
    func wait(_ ask: Ask, hungUp: () -> Bool) -> [String: Any]? {
        guard on() else { missed(ask); return nil }
        // Codex shows nothing while it waits for us, and a finished turn looks busy: only hold those when nobody's there
        if ask.blocks && idle() < awaySeconds() { missed(ask); return nil }
        let w = Waiting(ask)
        guard lock.withLock({ () -> Bool in if open.count >= 20 { return false }; open[ask.id] = w; return true }) else { return nil }
        defer {
            let told = lock.withLock { () -> Bool in open[ask.id] = nil; w.done = true; return w.told }
            if told { gone(ask.id) }
        }
        let until = Date().addingTimeInterval(longest)
        while Date() < until {
            if hungUp() || !on() { return nil }
            let i = idle()
            if ask.blocks && i < 3 { return nil }            // back at the keyboard: hand it straight back
            if !w.told && i >= awaySeconds() {
                lock.withLock { w.told = true }
                if !tell(ask) { missed(ask); return nil }
            }
            if w.ready.wait(timeout: .now() + 0.4) == .success { return lock.withLock { w.answer } }
        }
        return nil
    }

    /// Shows it on this Mac, and takes it down again.
    var show: (Ask) -> Void = { _ in }, hide: (String) -> Void = { _ in }

    /// For the connector, whose apps show nothing of their own: on this Mac straight away, and on the phone as well once
    /// you're away. Blocks the calling thread. nil: nobody answered in time.
    func hold(_ ask: Ask, for secs: TimeInterval, hungUp: () -> Bool = { false }) -> [String: Any]? {
        let w = Waiting(ask)
        guard lock.withLock({ () -> Bool in if open.count >= 20 { return false }; open[ask.id] = w; return true }) else { return nil }
        show(ask)
        defer {
            let told = lock.withLock { () -> Bool in open[ask.id] = nil; w.done = true; return w.told }
            hide(ask.id)
            if told { gone(ask.id) }
        }
        let until = Date().addingTimeInterval(secs)
        var next = Date()
        while Date() < until {
            if hungUp() { return nil }
            if !w.told, Date() >= next, on(), idle() >= awaySeconds() {
                lock.withLock { w.told = true }
                // no phone could be reached, or it's quiet hours: it's still here on the Mac, and worth another try in a minute
                if !tell(ask) { lock.withLock { w.told = false }; next = Date().addingTimeInterval(60) }
            }
            if w.ready.wait(timeout: .now() + 0.4) == .success { return lock.withLock { w.answer } }
        }
        return nil
    }

    /// The phone's answer. The first one counts; a second, or one that's too late, is told so (nil).
    func answer(_ id: String, _ a: [String: Any]) -> Ask? {
        lock.withLock {
            guard let w = open[id], !w.done else { return nil }
            w.done = true
            w.answer = a
            w.ready.signal()
            Tally.answered(a["answer"] as? String ?? "", Date().timeIntervalSince(w.at))
            return w.ask
        }
    }

    /// Holds a socket from `triage ask` open until there's an answer. On a thread of its own.
    func serve(_ c: Int32, _ ask: Ask) {
        // you said yes to exactly this a moment ago, on the guard's own card: once is enough
        let got = AgentGuard.shared.answered(ask) ? ["answer": "allow", "at": "pc"] : wait(ask) {
            var b: UInt8 = 0
            return recv(c, &b, 1, MSG_PEEK | MSG_DONTWAIT) == 0       // the other end closed
        }
        var nosig: Int32 = 1
        setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))
        if var d = try? JSONSerialization.data(withJSONObject: got.map { ["answer": $0] } ?? [:]) {
            d.append(0x0A)
            _ = d.withUnsafeBytes { Darwin.write(c, $0.baseAddress, d.count) }
        }
        close(c)
    }
}

/// `triage ask`, run by the agent. Always exits 0 with either a real answer or nothing: a problem here must never block
/// or approve anything.
enum AskCLI {
    static func run(_ a: [String]) -> Int32 {
        let from = a.firstIndex(of: "--from").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } ?? "Claude Code"
        guard isatty(0) == 0, let hook = (try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile())) as? [String: Any],
              !AskFormat.unattended(from, env: ProcessInfo.processInfo.environment, parents: Ancestry.above()),
              let ask = AskFormat.read(from, hook, window: AskFormat.inWindow(from, env: ProcessInfo.processInfo.environment)), let s = connect() else { return 0 }
        Thread.detachNewThread { Ancestry.hungUp(); exit(0) }
        if from != "Codex", ask.kind != "reply", let log = hook["transcript_path"] as? String {
            // answered at the computer: leave, which closes the line and clears the phone
            Thread.detachNewThread {
                var last: UInt64 = .max
                while true {
                    if let f = FileHandle(forReadingAtPath: log) {
                        let n = (try? f.seekToEnd()) ?? 0
                        if n != last {
                            last = n
                            try? f.seek(toOffset: n > 2_000_000 ? n - 2_000_000 : 0)       // the open request is always near the end
                            if let d = try? f.readToEnd(), AskFormat.settled(String(decoding: d, as: UTF8.self), hook) { exit(0) }
                        }
                        try? f.close()
                    }
                    usleep(500_000)
                }
            }
        }
        guard var d = try? JSONSerialization.data(withJSONObject: ["ask": ask.wire]) else { return 0 }
        d.append(0x0A)
        guard d.withUnsafeBytes({ Darwin.write(s, $0.baseAddress, d.count) }) == d.count else { return 0 }
        var out = Data(), buf = [UInt8](repeating: 0, count: 4096)
        while !out.contains(0x0A) {
            let n = read(s, &buf, buf.count)
            if n <= 0 { break }
            out.append(buf, count: n)
        }
        close(s)
        if let o = (try? JSONSerialization.jsonObject(with: out)) as? [String: Any], let got = o["answer"] as? [String: Any], let text = AskFormat.write(ask, hook, got) { print(text) }
        return 0
    }

    static func connect() -> Int32? {
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0, var addr = AIAlerts.address(AIAlerts.socketPath) else { return nil }
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } == 0
        guard ok else { close(s); return nil }
        var nosig: Int32 = 1
        setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))
        return s
    }
}

/// The command lines of whatever started this program, nearest first: how `triage ask` tells `codex exec` (a script,
/// nobody there) from Codex in a terminal.
enum Ancestry {
    static func above(_ most: Int = 5) -> [[String]] {
        var out: [[String]] = [], pid = getppid()
        for _ in 0..<most where pid > 1 {
            let a = args(pid)
            out.append(a)
            guard !shared(a), let p = look(pid) else { break }
            pid = p.parent
        }
        return out
    }

    /// Returns when one of the programs waiting on this one ends: closing the agent's window ends the agent, not what
    /// it was running, and nobody would be left to hear the answer.
    static func hungUp(_ most: Int = 3) {
        var up: [(pid: pid_t, began: UInt64)] = [], pid = getppid()
        while up.count < most, pid > 1, let p = look(pid) {
            up.append((pid, p.began))
            if shared(args(pid)) { break }
            pid = p.parent
        }
        guard !up.isEmpty else { return }                 // already gone
        while up.allSatisfy({ look($0.pid)?.began == $0.began }) { usleep(500_000) }
    }

    /// Codex works in a server of its own that every window shares. Whichever window or script happened to start it says
    /// nothing about this one, so looking stops there.
    static func shared(_ line: [String]) -> Bool { line.dropFirst().first == "app-server" }

    private static func look(_ pid: pid_t) -> (parent: pid_t, began: UInt64)? {
        var i = proc_bsdinfo()
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
        return (pid_t(i.pbi_ppid), i.pbi_start_tvsec * 1_000_000 + i.pbi_start_tvusec)
    }

    private static func args(_ pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var b = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &b, &size, nil, 0) == 0, size > 4 else { return [] }
        let n = Int(b.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        // the program's path, padding, then each argument, all ended by zeros
        var i = 4
        while i < size, b[i] != 0 { i += 1 }
        while i < size, b[i] == 0 { i += 1 }
        var out: [String] = []
        while i < size, out.count < n {
            let end = b[i..<size].firstIndex(of: 0) ?? size
            out.append(String(decoding: b[i..<end], as: UTF8.self))
            i = end + 1
        }
        return out
    }
}

extension AskFormat {
    static func selfCheck() -> Int32 {
        var bad: Int32 = 0
        func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
        func hook(_ tool: String, _ input: [String: Any]) -> [String: Any] { ["hook_event_name": "PermissionRequest", "tool_name": tool, "tool_input": input, "cwd": "/Users/me/shop"] }
        let sh = hook("Bash", ["command": "npm test", "description": "x"]), a = read("Claude Code", sh)!
        ok(a.text == "npm test" && a.folder == "shop" && a.short && a.id.hasPrefix("ask-p-") && !a.blocks, "a short command can be approved from the notification")
        ok(a.about == "x" && Ask(a.wire)?.about == "x" && read("Claude Code", hook("Bash", ["command": "npm test"]))!.about.isEmpty, "the agent's own words go along, when it gave some")
        ok(write(a, sh, ["answer": "allow"])?.contains(#""behavior":"allow""#) == true, "allow")
        ok(write(a, sh, ["answer": "deny", "message": "no"])?.contains("allow") == false, "deny")
        for x in [["answer": "Allow"], ["answer": "yes"], [:], ["answer": "choose"], ["answer": "reply", "message": "hi"]] as [[String: Any]] { ok(write(a, sh, x) == nil, "\(x) approves nothing") }
        ok(read("Claude Code", hook("Bash", ["command": "echo safe\nrm -rf ~"]))!.id.hasPrefix("ask-l-"), "two lines have to be opened")
        ok(read("Claude Code", hook("Bash", ["command": String(repeating: "x", count: 161)]))!.id.hasPrefix("ask-l-"), "so does a long one")
        let w = read("Claude Code", hook("Write", ["file_path": "/a/b.txt", "content": String(repeating: "y", count: 9000)]))!
        ok(w.cut && w.text.hasPrefix("/a/b.txt\n\nyyy") && w.line.hasSuffix("…"), "a big file says it was cut")
        ok(write(w, hook("Write", [:]), ["answer": "allow"]) == nil && write(w, hook("Write", [:]), ["answer": "deny"]) != nil, "and can't be approved unseen, only denied")
        let q = hook("AskUserQuestion", ["questions": [["question": "Which?", "header": "H", "multiSelect": false, "options": [["label": "Red"], ["label": "Blue"]]]]]), c = read("Claude Code", q)!
        ok(c.kind == "choice" && c.choices[0].options == ["Red", "Blue"], "a question's choices")
        ok(write(c, q, ["answer": "choose", "answers": ["Which?": "Blue"]])?.contains(#""answers":{"Which?":"Blue"}"#) == true, "picked")
        ok(write(c, q, ["answer": "allow"]) == nil && write(c, q, ["answer": "choose", "answers": [:] as [String: String]]) == nil, "a question can't be approved or half answered")
        let st: [String: Any] = ["hook_event_name": "Stop", "last_assistant_message": "All done"], r = read("Codex", st)!
        ok(r.blocks && write(r, st, ["answer": "reply", "message": "now test"])?.contains(#""reason":"now test""#) == true && write(r, st, ["answer": "allow"]) == nil, "a reply")
        ok(read("Claude Code", ["hook_event_name": "PreToolUse", "tool_name": "Bash"]) == nil, "other hooks aren't questions")
        ok(unattended("Claude Code", env: ["CLAUDE_CODE_SESSION_ATTENDED": "0"], parents: []) && !unattended("Claude Code", env: ["CLAUDE_CODE_SESSION_ATTENDED": "1"], parents: [])
           && unattended("Claude Code", env: ["CLAUDE_CODE_ENTRYPOINT": "sdk-cli"], parents: []), "unattended Claude")
        ok(["claude-desktop", "claude-desktop-3p", "claude-vscode"].allSatisfy { !unattended("Claude Code", env: ["CLAUDE_CODE_ENTRYPOINT": $0, "CLAUDE_CODE_SESSION_ATTENDED": "0"], parents: []) }
           && unattended("Claude Code", env: ["CLAUDE_CODE_ENTRYPOINT": "sdk-ts"], parents: []), "Claude Code in a window is somebody, a script isn't")
        ok(unattended("Codex", env: [:], parents: [["/bin/zsh"], ["/x/bin/codex", "exec", "hi"]]) && unattended("Codex", env: [:], parents: [["node", "/x/codex.js", "exec"]])
           && !unattended("Codex", env: [:], parents: [["/x/codex", "app-server"], ["zsh", "-c", "exec codex"]]), "unattended Codex")
        let use = #"{"message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"description":"x","command":"npm test"}}]}}"#
        ok(!settled(use, sh) && settled(use + "\n" + #"{"message":{"content":[{"type":"tool_result","tool_use_id":"t1"}]}}"#, sh) && !settled("", sh), "answered at the computer shows in the log")
        // the waiting itself
        let s = Asks(); var idle = 600.0, told = 0, gone = 0, on = true
        s.on = { on }; s.idle = { idle }; s.awaySeconds = { 120 }; s.tell = { _ in told += 1; return true }; s.gone = { _ in gone += 1 }
        func later(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.global().asyncAfter(deadline: .now() + t, execute: f) }
        later(0.6) { ok(s.pending.count == 1 && s.answer(a.id, ["answer": "allow"]) != nil && s.answer(a.id, ["answer": "deny"]) == nil, "the first answer counts, the second doesn't") }
        ok(s.wait(a, hungUp: { false })?["answer"] as? String == "allow" && told == 1 && gone == 1 && s.pending.isEmpty, "waits, answers, and clears")
        ok(s.answer(a.id, ["answer": "allow"]) == nil, "too late is too late")
        idle = 5
        ok(s.wait(r, hungUp: { false }) == nil && told == 1, "at the desk, Codex and finished turns aren't held")
        later(0.7) { idle = 130 }; later(1.6) { _ = s.answer(a.id, ["answer": "deny"]) }
        ok(s.wait(a, hungUp: { false })?["answer"] as? String == "deny" && told == 2, "walk away and it goes to the phone")
        idle = 600; later(0.7) { idle = 0 }
        ok(s.wait(r, hungUp: { false }) == nil && gone == 3, "back at the keyboard, let go at once")
        idle = 600; var left = false; later(0.7) { left = true }
        ok(s.wait(a, hungUp: { left }) == nil, "the agent hanging up ends it")
        s.longest = 0.5; ok(s.wait(a, hungUp: { false }) == nil, "no answer is no approval")
        on = false; ok(s.wait(a, hungUp: { false }) == nil, "turned off, it asks at the computer")
        // you'd only just left (the same cases as Windows)
        var missed = 0; s.missed = { _ in missed += 1 }
        on = true; idle = 5; _ = s.wait(r, hungUp: { false }); on = false; _ = s.wait(a, hungUp: { false }); ok(missed == 2, "what couldn't be asked is passed on, not dropped")
        let l = AskLater(), none: (String, String) -> Bool = { _, _ in false }
        func due(_ t: Double, idle: Double, _ h: (String, String) -> Bool = { _, _ in false }) -> [AskLater.Entry] { l.due(now: t, idle: idle, away: 120, holding: h) }
        l.add(r, now: 1000, machine: "Mac")
        ok(due(1060, idle: 70).isEmpty && l.count == 1, "a minute after you left, not yet")
        let d1 = due(1110, idle: 120); ok(d1.count == 1 && d1[0].title == "Codex is done" && due(1200, idle: 210).isEmpty, "two minutes after, once")
        ok(l.told("Codex", now: 1130, idle: 140) && !l.told("Codex", now: 1130, idle: 5) && !l.told("Claude Code", now: 1130, idle: 140), "\"still waiting\" right after isn't a second ping")
        ok(AIPrefs.awayClean(1) == 5 && AIPrefs.awayClean(-3) == 0 && AIPrefs.awayClean(99_999) == 7200 && AIPrefs.awayText(30) == "30 seconds" && AIPrefs.awayText(60) == "1 minute" && AIPrefs.awayText(90) == "90 seconds" && AIPrefs.awayChoices.contains(30), "the time away, in seconds")
        l.add(r, now: 1000, machine: "Mac"); ok(due(1100, idle: 80).count == 0 && due(1140, idle: 120).count == 1, "finished, and you left 20 seconds later")
        l.add(r, now: 1000, machine: "Mac"); ok(due(1100, idle: 5).isEmpty && l.count == 0, "still using the Mac: you've seen it")
        let p = Ask(from: "Codex", kind: "permission", title: "Codex wants to run", text: "npm test", folder: r.folder, cut: false, blocks: true); l.add(p, now: 1000, machine: "Mac"); ok(due(1100, idle: 90).isEmpty && l.count == 0, "answered at the desk, then left: nothing")
        l.add(p, now: 1000, machine: "Mac"); l.add(r, now: 1050, machine: "Mac"); l.add(from: "Codex", title: "x", message: "y", now: 1051)
        let d2 = due(1180, idle: 200); ok(d2.map(\.title) == ["Codex is done"], "only the newest from one agent, and the one that says most \(d2.map(\.title))")
        l.add(from: "Codex", title: "x", message: "y", now: 1000); l.add(p, now: 1001, machine: "Mac")
        let d3 = due(1130, idle: 200); ok(d3.count == 1 && d3[0].message == "Waiting at the Mac: npm test", "a question says it's waiting at the Mac")
        l.add(p, now: 1000, machine: "Mac"); ok(due(1130, idle: 200, { f, _ in f == "Codex" }).isEmpty && l.count == 0, "already asking through the phone: no second buzz")
        l.add(r, now: 1000, machine: "Mac"); ok(due(4700, idle: 3800, none).isEmpty, "an hour old isn't news")
        // two conversations with the same agent
        func said(_ s: String) -> Ask { read("Codex", ["hook_event_name": "Stop", "last_assistant_message": "Done in \(s)", "cwd": "/Users/me/shop", "session_id": s])! }
        l.add(said("one"), now: 1000, machine: "Mac"); l.add(said("two"), now: 1001, machine: "Mac")
        let d4 = due(1130, idle: 200, { _, c in c == "one" }); ok(d4.map(\.message) == ["Done in two"], "one conversation waiting on the phone doesn't silence another")
        on = true; idle = 600; s.longest = 5; s.tell = { _ in true }; var saw: [Bool] = []
        later(0.6) { saw = [s.holding("Codex", "one"), s.holding("Codex", "two"), s.holding("Codex"), s.holding("Claude Code")]; idle = 1 }
        _ = s.wait(said("one"), hungUp: { false }); ok(saw == [true, false, true, false], "and it knows which one is waiting \(saw)")
        ok(Ancestry.shared(["/x/codex", "app-server", "--listen"]) && !Ancestry.shared(["/x/codex", "exec", "app-server"]), "the server every Codex window shares belongs to none of them")
        ok(RemoteAPI.writeOps.contains("aiAnswer") && !RemoteAPI.allOps.contains("aiAnswer") && !License.freeOps.contains("aiAnswer") && !RemoteAPI.allOps.contains("aiAsks"), "answering needs Full control and Pro")
        return bad
    }
}
