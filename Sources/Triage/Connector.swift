import Foundation
import AppKit
import SwiftUI

// MARK: - The connector's other end: deciding, asking you, and doing
//
// Looking goes through the same list a View-only phone uses, and changes through the one a phone with Full control uses, so
// protected places, undo, and the log are the same. On top of that: what you allowed this AI app (ConnectorStore), and
// your yes for anything set to ask. Only a person can give that yes, here or on a paired phone: no request that comes in
// through this door can answer another one, or change a switch. The PC has the same (Windows/Triage.Core/Remote/
// Connector.cs): change both together.

final class Connector {
    static let shared = Connector()
    typealias Answer = [String: Any]
    private var store: ConnectorStore { .shared }

    static func no(_ s: String) -> Answer { ["ok": false, "error": s] }
    static func yes(_ d: [String: Any]) -> Answer { ["ok": true, "data": d] }

    /// Holds a socket from `triage mcp` open until there's an answer. On a thread of its own.
    func serve(_ c: Int32, _ o: [String: Any]) {
        let who = ConnectorStore.who(as: o["as"] as? String ?? "", client: o["client"] as? String ?? "")
        let r = run(who, o["tool"] as? String ?? "", o["args"] as? [String: Any] ?? [:]) {
            var b: UInt8 = 0
            return recv(c, &b, 1, MSG_PEEK | MSG_DONTWAIT) == 0
        }
        if var d = try? JSONSerialization.data(withJSONObject: RemoteAPI.jsonSafe(r)) {
            d.append(0x0A)
            d.withUnsafeBytes { b in var at = 0; while at < b.count { let n = Darwin.write(c, b.baseAddress! + at, b.count - at); if n <= 0 { break }; at += n } }
        }
        close(c)
    }

    private let lock = NSLock()
    private var calls: [String: [Date]] = [:], noted: [String: Date] = [:]

    private func run(_ who: (id: String, name: String), _ tool: String, _ a: [String: Any], left: @escaping () -> Bool) -> Answer {
        guard let t = ConnectorTool.named(tool) else { return Self.no("Triage has no tool called \(tool)") }
        if let p = t.problem(a) { return Self.no(p) }
        let script = who.id == ConnectorStore.script
        guard Pro.isUnlocked else { return Self.no(script ? "The triage command is part of the full version of Triage. Unlock it in Triage › Settings › Plan." : "The connector is part of the full version of Triage. The person can unlock it in Triage › Settings › Plan.") }
        let (on, c) = DispatchQueue.main.sync { () -> (Bool, ConnectorClient?) in store.lets(who.id) ? (true, store.met(who.id, who.name)) : (false, nil) }
        guard on, let c else { return Self.no(script ? "Scripts are turned off. Turn them on in Triage › Settings › AI." : "The connector is turned off. The person can turn it on in Triage › Settings › AI.") }
        guard !c.blocked else { return Self.no("This person cut off \(c.name) in Triage. Don't try again unless they say they've changed that.") }
        let busy = lock.withLock { () -> Bool in
            let now = Date(), l = (calls[c.id] ?? []).filter { now.timeIntervalSince($0) < 60 } + [now]
            calls[c.id] = l
            return l.count > 90
        }
        if busy { return Self.no("That's more than 90 requests in a minute. Wait a little, then carry on with what you already know.") }
        if t.cat == "always" { return check(c, a["id"] as? String ?? "", left) }
        if t.cat == "contents" { if c.folders.isEmpty { return off(c, t.cat) } }
        else if c.level(t.cat) == .off { return off(c, t.cat) }
        Tally.count("ai.used")
        return use(c, t, a, left)
    }

    private func off(_ c: ConnectorClient, _ cat: String) -> Answer {
        Self.no(c.id == ConnectorStore.script ? "“\(ConnectorKind.title(cat))” is off for scripts. Turn it on in Triage › Settings › AI, under Scripts." : "Turned off for \(c.name): “\(ConnectorKind.title(cat))”. The person can change that in Triage › Settings › AI. Tell them, and carry on without it.")
    }

    // MARK: Asking

    private final class Request {
        let id = "req-" + UUID().uuidString.prefix(8).lowercased(), client: String, key: String, at = Date()
        var result: Answer?, over: Date?, refused = false
        init(_ c: String, _ k: String) { client = c; key = k }
    }
    private var requests: [Request] = []

    /// Does it now when that's allowed; otherwise asks first. `what` is shown in full, so it has to say everything.
    private func change(_ c: ConnectorClient, _ cat: String, _ title: String, _ what: String, always: Bool = false, _ left: @escaping () -> Bool, _ go: @escaping () -> Answer) -> Answer {
        if c.level(cat) == .allow, !always { return go() }
        let ask = Ask(from: c.name, kind: "permission", title: "\(c.name) wants to \(title)", text: what, folder: "", session: Self.session, cut: what.count > AskFormat.most, blocks: false)
        if ask.cut { return Self.no("That's too much to approve at once. Ask in smaller lots.") }
        return start(c, cat, ask, left) { a in
            guard a["answer"] as? String == "allow" else { return nil }
            // (a phone's yes is already in the log, under that phone's name)
            if a["here"] as? Bool == true { RemoteServer.shared.record("This Mac", "Approved for \(c.name): \(ConnectorStore.plain(what, 160))") }
            return go()
        }
    }
    /// Marks an Ask as the connector's: nothing in it is a shell command to pick apart.
    static let session = "triage-connector"

    private func start(_ c: ConnectorClient, _ cat: String, _ ask: Ask, _ left: @escaping () -> Bool, _ done: @escaping ([String: Any]) -> Answer?) -> Answer {
        let key = ask.kind + ask.title + ask.text
        enum Go { case wait(Request), stop(String), new(Request) }
        let go = lock.withLock { () -> Go in
            let now = Date()
            requests.removeAll { r in r.over.map { now.timeIntervalSince($0) > 1800 } ?? false }
            let mine = requests.filter { $0.client == c.id }
            if let r = mine.first(where: { $0.key == key && $0.over == nil }) { return .wait(r) }
            if mine.contains(where: { $0.key == key && $0.refused && now.timeIntervalSince($0.over ?? .distantPast) < 600 }) { return .stop("They said no to this a few minutes ago. Don't ask again unless they bring it up.") }
            if mine.filter({ $0.over == nil }).count >= 3 { return .stop("Three requests are already waiting for this person. Wait for those first.") }
            let r = Request(c.id, key)
            requests.append(r)
            return .new(r)
        }
        switch go {
        case .stop(let s): return Self.no(s)
        case .wait(let r): return wait(r, left)
        case .new(let r):
            Thread.detachNewThread { [self] in
                let a = Asks.shared.hold(ask, for: 600)
                var out: Answer
                if let a {
                    // a switch turned off while it waited wins over a yes that came later
                    let still = DispatchQueue.main.sync { () -> Bool in store.lets(c.id) && (store.clients.first { $0.id == c.id }.map { !$0.blocked && $0.level(cat) != .off } ?? false) }
                    if !still { out = off(c, cat) }
                    else if let did = done(a) { out = did }
                    else {
                        let why = ConnectorStore.plain(a["message"] as? String ?? "", 400)
                        out = Self.no("They said no." + (why.isEmpty ? "" : " “\(why)”") + " Don't ask again unless they bring it up.")
                        lock.withLock { r.refused = true }
                    }
                } else { out = Self.no("Nobody answered within 10 minutes, so nothing was changed.") }
                lock.withLock { r.result = out; r.over = Date() }
            }
            return wait(r, left)
        }
    }

    /// Up to 40 seconds: most AI apps give up on a call after a minute.
    private func wait(_ r: Request, _ left: () -> Bool) -> Answer {
        let until = Date().addingTimeInterval(40)
        while Date() < until {
            if let a = lock.withLock({ r.result }) { return a }
            if left() { return Self.no("Let go") }          // the request stays open: they may still answer, and check_request finds it
            usleep(200_000)
        }
        return Self.yes(["status": "waiting", "request_id": r.id, "note": "It's waiting for this person's answer, on this Mac and on their phone. Nothing has been changed yet. Carry on with something else, and look once a minute with check_request."])
    }

    private func check(_ c: ConnectorClient, _ id: String, _ left: () -> Bool) -> Answer {
        guard let r = lock.withLock({ requests.first { $0.id == id && $0.client == c.id } }) else { return Self.no("No request called \(id). They're kept for half an hour after they're answered.") }
        return lock.withLock { r.result } ?? Self.yes(["status": "waiting", "request_id": r.id, "asked": Self.time(r.at)])
    }

    // MARK: Doing it, through what the phone uses

    /// Not a phone: only its name counts, for the log. Never connected, never on the list of sessions.
    private func session(_ c: ConnectorClient) -> RemoteSession {
        let s = RemoteSession(conn: NWConnectionStub.make(), server: .shared)
        s.deviceName = c.name
        return s
    }

    private func op(_ c: ConnectorClient, _ op: String, _ a: [String: Any] = [:], change: Bool = false, secs: Double = 30) -> Result<[String: Any], RemoteError> {
        let s = session(c), sem = DispatchSemaphore(value: 0)
        var r: Result<[String: Any], RemoteError>?
        RemoteAPI.perform(op, a, session: s, mode: change ? .full : .view) { x in self.lock.withLock { if r == nil { r = x } }; sem.signal() }
        _ = sem.wait(timeout: .now() + secs)
        withExtendedLifetime(s) {}
        return (lock.withLock { r } ?? .failure(RemoteError(message: "That took too long. Try again in a moment."))).mapError { RemoteError(message: ConnectorShape.said($0.message)) }
    }
    private func did(_ c: ConnectorClient, _ name: String, _ a: [String: Any], _ said: (([String: Any]) -> [String: Any])? = nil) -> Answer {
        switch op(c, name, a, change: true) {
        case .success(let d): return Self.yes(said?(d) ?? ["done": true])
        case .failure(let e): return Self.no(e.message)
        }
    }

    private func looked(_ c: ConnectorClient, _ what: String) {
        let first = lock.withLock { () -> Bool in
            let k = c.id + what, now = Date()
            if let t = noted[k], now.timeIntervalSince(t) < 600 { return false }
            noted[k] = now
            return true
        }
        if first { RemoteServer.shared.record(c.name, what) }
    }

    // MARK: The tools

    private func use(_ c: ConnectorClient, _ t: ConnectorTool, _ a: [String: Any], _ left: @escaping () -> Bool) -> Answer {
        func s(_ k: String) -> String { a[k] as? String ?? "" }
        func n(_ k: String) -> Int? { (a[k] as? NSNumber)?.intValue }
        func look(_ name: String, _ x: [String: Any] = [:], _ shape: ([String: Any]) -> [String: Any]) -> Answer {
            switch op(c, name, x) { case .success(let d): return Self.yes(shape(d)); case .failure(let e): return Self.no(e.message) }
        }
        let p = ConnectorStore.plain
        switch t.name {
        case "overview":
            looked(c, "Looked at how this Mac is doing")
            SystemMonitor.shared.fresh()
            guard case .success(let i) = op(c, "info") else { return Self.no("Triage is still starting. Try again in a moment.") }
            return look("vitals") { ConnectorShape.overview($0, i) }
        case "list_apps":
            looked(c, "Looked at what's running")
            SystemMonitor.shared.fresh()
            guard case .success(let d) = op(c, "apps"), let apps = d["apps"] as? [[String: Any]] else { return Self.no("Triage is still starting. Try again in a moment.") }
            if a["app"] != nil {
                switch ConnectorShape.pick(s("app"), apps) {
                case .failure(let e): return Self.no(e.message)
                case .success(let x): return look("appProcesses", ["id": x["id"] ?? ""]) { ConnectorShape.processes($0) }
                }
            }
            return Self.yes(ConnectorShape.apps(apps, memory: s("sort") == "memory", n("limit") ?? 20))
        case "history":
            looked(c, "Looked at what happened earlier")
            let now = Date(); var from = now.addingTimeInterval(-Double(n("hours") ?? 24) * 3600), to = now
            if a["around"] != nil {
                guard let at = ConnectorShape.date(s("around")) else { return Self.no("`around` has to be a date and time like 2026-12-28T03:00, in this Mac's own time.") }
                let half = Double(n("minutes") ?? 30) * 60
                from = at.addingTimeInterval(-half); to = at.addingTimeInterval(half)
            }
            let all = DispatchQueue.main.sync { HealthLog.shared.samples.filter { $0.t >= from && $0.t <= to } }
            return Self.yes(ConnectorShape.history(all.map { ($0.t, $0.cpu, $0.mem, $0.top) }, from, to))
        case "network", "servers":
            let name = t.name == "network" ? "toolNetwork" : "toolPorts"
            looked(c, t.name == "network" ? "Looked at network use" : "Looked at servers and containers")
            _ = op(c, name)                 // both need a moment of watching before there's anything to say
            Thread.sleep(forTimeInterval: 3)
            return look(name) { t.name == "network" ? ConnectorShape.network($0) : ConnectorShape.servers($0) }
        case "storage":
            looked(c, "Looked at storage")
            guard case .success(let sp) = op(c, "space", secs: 50) else { return Self.no("Triage couldn't measure the disk just now. Try again in a moment.") }
            var drives: [String: Any] = [:]
            if case .success(let d) = op(c, "toolDrives") { drives = d }
            return Self.yes(ConnectorShape.storage(sp, drives))
        case "report":
            looked(c, "Looked at a report")
            if s("kind") == "startup" { return look("toolStartup", ["quiet": true]) { ConnectorShape.startup($0) } }
            return look("toolReport", ["id": s("kind") == "camera_mic" ? "privacy" : s("kind")]) { ConnectorShape.report($0) }

        case "find_files":
            looked(c, "Looked for files")
            var x: [String: Any] = ["q": s("query"), "limit": n("limit") ?? 30]
            if a["folder"] != nil { x["scope"] = s("folder") }
            return look("search", x) { ["files": ($0["hits"] as? [[String: Any]] ?? []).map(ConnectorShape.file)] }
        case "list_folder":
            looked(c, "Looked in folders")
            return look("list", ["path": s("path")]) { d in
                let e = d["entries"] as? [[String: Any]] ?? []
                return ["folder": d["path"] ?? "", "items": e.prefix(300).map(ConnectorShape.file), "more": max(0, e.count - 300)]
            }
        case "read_file": return read(c, s("path"), n("offset") ?? 0)

        case "quit_app":
            SystemMonitor.shared.fresh()
            guard case .success(let d) = op(c, "apps"), let apps = d["apps"] as? [[String: Any]] else { return Self.no("Triage is still starting. Try again in a moment.") }
            switch ConnectorShape.pick(s("app"), apps) {
            case .failure(let e): return Self.no(e.message)
            case .success(let x):
                let name = p(x["name"] as? String ?? "", 80), id = x["id"] as? String ?? "", force = a["force"] as? Bool ?? false
                if x["system"] as? Bool == true { return Self.no("\(name) is part of the system, or belongs to another account, so Triage won't quit it.") }
                let count = x["processes"] as? Int ?? 1, mem = ConnectorShape.size(x["memory"])
                return change(c, "apps", force ? "force quit an app" : "quit an app", force ? "Force quit \(name) (using \(mem)). Unsaved work in it is lost." : "Quit \(name) (using \(mem)\(count > 1 ? ", \(count) processes" : ""))", always: force, left) {
                    self.did(c, "quitApp", ["id": id, "force": force]) { _ in ["done": true, "note": force ? "\(name) was ended." : "\(name) was asked to quit. It may stop to ask about unsaved work."] }
                }
            }
        case "end_process":
            let pid = n("pid") ?? 0, force = a["force"] as? Bool ?? false
            guard let was = ProcLook.at(pid) else { return Self.no("Process \(pid) isn't running.") }
            return change(c, "apps", force ? "force end a process" : "end a process", "\(force ? "Force end" : "End") \(p(was.name, 80)), process \(pid)" + (force ? ". Unsaved work in it is lost." : ""), always: force, left) {
                // numbers get used again: make sure it's still the one that was approved
                guard ProcLook.at(pid) == was else { return Self.no("That process already ended.") }
                return self.did(c, "endProcess", ["pid": pid, "force": force])
            }
        case "container", "stop_server":
            _ = op(c, "toolPorts"); Thread.sleep(forTimeInterval: 3)
            guard case .success(let d) = op(c, "toolPorts") else { return Self.no("Triage couldn't look at the servers just now.") }
            if t.name == "container" {
                let all = d["containers"] as? [[String: Any]] ?? [], act = s("action")
                guard d["docker"] as? Bool == true else { return Self.no("Docker isn't on this Mac, or Triage can't find it.") }
                guard let x = all.first(where: { $0["name"] as? String == s("name") }) else { return Self.no("No container called \(p(s("name"), 80)). There \(all.isEmpty ? "aren't any" : "are: " + all.prefix(40).compactMap { $0["name"] as? String }.joined(separator: ", ")).") }
                return change(c, "servers", "\(act) a container", "\(act.prefix(1).uppercased() + act.dropFirst()) the container \(p(s("name"), 80)) (\(p(x["image"] as? String ?? "", 80)))", left) {
                    self.did(c, "docker", ["id": x["id"] ?? "", "verb": act]) { _ in ["done": true, "note": "Asked Docker to \(act) it. Look with servers in a few seconds to see how it went."] }
                }
            }
            let port = n("port") ?? 0
            guard let x = (d["listeners"] as? [[String: Any]] ?? []).first(where: { ($0["port"] as? NSNumber)?.intValue == port || $0["port"] as? String == "\(port)" }), let pid = x["pid"] as? Int, let was = ProcLook.at(pid) else { return Self.no("Nothing that Triage can see is listening on port \(port).") }
            return change(c, "servers", "stop a server", "Stop \(p(x["app"] as? String ?? was.name, 80)) on port \(port) (process \(pid))", left) {
                guard ProcLook.at(pid) == was else { return Self.no("That server already stopped.") }
                return self.did(c, "portKill", ["pid": pid])
            }

        case "clear_space":
            let ids = Set(a["ids"] as? [String] ?? []), found = Cleaner.targets().filter { ids.contains($0.id) && $0.id != "trash" }.map(Cleaner.measure)
            guard found.count == ids.count else { return Self.no("Only ids from storage can be cleared, and the Trash itself is the person's to empty.") }
            let paths = found.flatMap { Cleaner.resolve($0.source) }.map(\.path)
            guard !paths.isEmpty else { return Self.no("There's nothing in those right now.") }
            let what = found.map { "\($0.title), \(ConnectorShape.size(Double($0.size ?? 0))): \($0.detail)" }.joined(separator: "\n")
            return change(c, "tidy", "clear space", "Move to the Trash:\n" + what, left) {
                self.did(c, "clean", ["paths": paths]) { ["moved": $0["moved"] ?? 0, "size": ConnectorShape.size($0["freed"]), "couldnt_move": ($0["failed"] as? [String])?.count ?? 0, "note": "It's in the Trash. The space comes back when the person empties it."] }
            }
        case "move_to_trash":
            let paths = a["paths"] as? [String] ?? []
            if let bad = cant(paths) { return Self.no(bad) }
            return change(c, "tidy", paths.count == 1 ? "move something to the Trash" : "move \(paths.count) things to the Trash", "Move to the Trash:\n" + shown(paths), left) {
                self.did(c, "trash", ["paths": paths]) { ["moved": $0["trashed"] ?? [], "couldnt_move": $0["failed"] ?? []] }
            }
        case "move_files":
            let paths = a["paths"] as? [String] ?? [], to = s("to")
            if let bad = cant(paths) { return Self.no(bad) }
            guard RemoteAPI.writableDir(to) else { return Self.no("Triage can't put things in \(p(to, 200)). It has to be a folder that exists, inside this person's own folders.") }
            return change(c, "tidy", paths.count == 1 ? "move a file" : "move \(paths.count) files", "Move into \(p(RemoteAPI.tilde(to), 400)):\n" + shown(paths), left) {
                self.did(c, "move", ["paths": paths, "dir": to]) { ["moved_to": $0["done"] ?? [], "couldnt_move": $0["failed"] ?? []] }
            }
        case "rename_file":
            if let bad = cant([s("path")]) { return Self.no(bad) }
            guard let name = RemoteAPI.cleanName(s("name")), p(name, 255) == name else { return Self.no("That name can't be used.") }
            return change(c, "tidy", "rename a file", "Rename \(p(RemoteAPI.tilde(s("path")), 400)) to \(name)", left) {
                self.did(c, "rename", ["path": s("path"), "name": name]) { ["path": ($0["entry"] as? [String: Any])?["path"] ?? ""] }
            }
        case "make_folder":
            guard RemoteAPI.writableDir(s("in")), let name = RemoteAPI.cleanName(s("name")), p(name, 255) == name else { return Self.no("Triage can't make that folder there.") }
            return change(c, "tidy", "make a folder", "Make the folder \(name) in \(p(RemoteAPI.tilde(s("in")), 400))", left) {
                self.did(c, "mkdir", ["dir": s("in"), "name": name]) { ["path": ($0["entry"] as? [String: Any])?["path"] ?? ""] }
            }

        case "control_computer":
            let act = s("action"), v = n("value")
            if act == "volume", v == nil { return Self.no("volume needs `value`, 0 to 100.") }
            let (o, x, words): (String, [String: Any], String)
            switch act {
            case "volume": (o, x, words) = ("soundSet", ["master": Double(v ?? 0) / 100], "Set the volume to \(v ?? 0)%")
            case "mute", "unmute": (o, x, words) = ("soundSet", ["muted": act == "mute"], act == "mute" ? "Mute this Mac" : "Unmute this Mac")
            case "keep_awake", "allow_sleep": (o, x, words) = ("keepAwake", ["on": act == "keep_awake"], act == "keep_awake" ? "Keep this Mac awake" : "Let this Mac sleep again")
            case "screen_off": (o, x, words) = ("sleepDisplay", [:], "Turn the screen off")
            default: (o, x, words) = ("sleepMac", [:], "Put this Mac to sleep")
            }
            return change(c, "computer", words.lowercasedFirst, words, left) {
                if o == "soundSet" { _ = self.op(c, "toolSound"); RemoteServer.shared.record(c.name, words) }
                return self.did(c, o, x)
            }

        case "notify_phone":
            let sem = DispatchSemaphore(value: 0); var r: Answer = Self.no("It took too long to send.")
            var o: [String: Any] = ["message": s("message"), "from": c.name]
            if a["title"] != nil { o["title"] = s("title") }
            AIAlerts.shared.relay(o) { x in self.lock.withLock { r = x["ok"] as? Bool == true ? Self.yes(["sent": true, "note": x["note"] ?? "Sent"]) : Self.no(x["error"] as? String ?? "Not sent") }; sem.signal() }
            _ = sem.wait(timeout: .now() + 35)
            return lock.withLock { r }
        case "ask_person":
            let q = String(s("question").trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000)), options = (a["options"] as? [String] ?? []).map { p($0, 80) }
            guard !q.isEmpty, options.count >= 2, !options.contains(""), Set(options).count == options.count else { return Self.no("Give a question and 2 to 6 different answers.") }
            let ask = Ask(from: c.name, kind: "choice", title: "\(c.name) has a question", text: q, folder: "", session: Self.session, choices: [AskChoice(question: q, many: false, options: options)], cut: false, blocks: false)
            return start(c, "phone", ask, left) { r in
                guard r["answer"] as? String == "choose", let v = (r["answers"] as? [String: Any])?[q] as? String, !v.isEmpty else { return nil }
                return Self.yes(["answer": ConnectorStore.plain(v, 1000)])
            }
        default: return Self.no("Triage can't do that yet")
        }
    }

    private func shown(_ paths: [String]) -> String { paths.map { ConnectorStore.plain(RemoteAPI.tilde($0), 600) }.joined(separator: "\n") }
    private func cant(_ paths: [String]) -> String? {
        guard !paths.isEmpty else { return "Which files?" }
        for f in paths {
            guard f.hasPrefix("/"), FileManager.default.fileExists(atPath: f) else { return "\(ConnectorStore.plain(f)) isn't there. Give full paths, as find_files shows them." }
            guard RemoteAPI.trashable(f) else { return "\(ConnectorStore.plain(f)) is a protected place, so Triage leaves it alone." }
        }
        return nil
    }

    private func read(_ c: ConnectorClient, _ raw: String, _ offset: Int) -> Answer {
        let path = (raw as NSString).expandingTildeInPath
        guard path.hasPrefix("/"), ConnectorFiles.inside(path, c.folders) else {
            return Self.no("That isn't in a folder \(c.name) can read. The person picked: \(c.folders.map(RemoteAPI.tilde).joined(separator: ", ")). They can add one in Triage › Settings › AI.")
        }
        let real = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        guard !ConnectorFiles.secret(path), !ConnectorFiles.secret(real), RemoteAPI.viewable(real) else { return Self.no("Triage never opens keys, passwords, or hidden files for an AI app, whatever folder they're in.") }
        guard let at = try? FileManager.default.attributesOfItem(atPath: real), at[.type] as? FileAttributeType == .typeRegular, let size = (at[.size] as? NSNumber)?.intValue,
              let h = FileHandle(forReadingAtPath: real) else { return Self.no("That file can't be read. Folders and apps can't be opened this way.") }
        defer { try? h.close() }
        guard offset <= size else { return Self.no("The file is only \(size) bytes long.") }
        guard (try? h.seek(toOffset: UInt64(offset))) != nil, let d = try? h.read(upToCount: ConnectorFiles.part) ?? Data(), let (text, used) = ConnectorFiles.text(d) else {
            return Self.no("That isn't a plain text file, so Triage can't read it out.")
        }
        if offset == 0 { RemoteServer.shared.record(c.name, "Read \(RemoteAPI.tilde(real))") }
        var o: [String: Any] = ["path": real, "size": size, "text": text]
        if offset + used < size, used > 0 { o["next_offset"] = offset + used }
        return Self.yes(o)
    }

    static func time(_ d: Date) -> String { ConnectorShape.time(d) }
}

/// A process, and when it began: its number alone can be handed to another one.
struct ProcLook: Equatable {
    let name: String, began: UInt64
    static func at(_ pid: Int) -> ProcLook? {
        var i = proc_bsdinfo()
        guard let pid = pid_t(exactly: pid), pid > 1, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
        var b = [CChar](repeating: 0, count: 256)
        proc_name(pid, &b, 256)
        return ProcLook(name: String(cString: b), began: i.pbi_start_tvsec * 1_000_000 + i.pbi_start_tvusec)
    }
}
