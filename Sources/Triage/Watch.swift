import Foundation
import Network

// MARK: - Alerts you pick yourself
//
// Watches this Mac with the rules in WatchRules.swift, shows an alert here, and sends it to every paired phone. Health
// History's old "Tell me when my Mac is strained" is the heart rate row here. Windows: Triage.Core/Core/Watch.cs.
// Main thread only, except where it says so.

final class Watch {
    static let shared = Watch()
    private var states: [String: WatchState] = [:]
    private var now: [String: Double] = [:]          // the last reading of each, for the page
    private var waiting: [WatchPost] = []
    private var recent: [Told] = []
    /// What it told you about, newest first.
    var lately: [Told] { recent }
    private var posting = false, nextPost = 0.0, nextNet = 0.0
    private var online: Bool?, downSince: Double?, toldDown = false, probing = false
    private let d: UserDefaults
    private let folder: URL

    struct Told: Codable { var t: Double, title: String, text: String }

    /// Shows an alert on this Mac. Swapped in tests, like the three below.
    var local: (String, String) -> Void = { HealthLog.shared.notify(title: $0, body: $1) }
    /// Sends one to the phones; answers whether every way out has taken it, and which ones did.
    var deliver: (WatchPost, @escaping (WatchPost, Bool) -> Void) -> Void = { AIAlerts.shared.sendEverywhere($0, done: $1) }
    /// And to the addresses you added (Webhooks.swift).
    var hook: (String, String, String, Double) -> Void = { Webhooks.shared.tell($0, $1, $2, at: $3) }
    var probe: (@escaping (Bool) -> Void) -> Void = Watch.reach
    var phones: () -> Bool = { !RemoteServer.shared.devices.isEmpty && Pro.isUnlocked }

    private init() { d = .standard; folder = Shell.supportDir; begin() }
    /// For tests: its own settings and folder.
    init(test: UserDefaults, folder: URL) { d = test; self.folder = folder; begin() }

    private func begin() {
        let dec = JSONDecoder()
        waiting = (try? Data(contentsOf: folder.appendingPathComponent("alerts-waiting.json"))).flatMap { try? dec.decode([WatchPost].self, from: $0) } ?? []
        recent = (try? Data(contentsOf: folder.appendingPathComponent("alerts-recent.json"))).flatMap { try? dec.decode([Told].self, from: $0) } ?? []
        // the old strain alert was on from the start, at 140 bpm for 5 minutes: whatever it was set to carries over
        if d.object(forKey: "watch.heart.on") == nil {
            d.set(d.object(forKey: "alert.enabled") as? Bool ?? true, forKey: "watch.heart.on")
            func nearest(_ l: [Int], _ v: Double) -> Int { l.min { abs(Double($0) - v) < abs(Double($1) - v) }! }
            let k = WatchKind.of("heart")!
            d.set(nearest(k.limits, d.object(forKey: "alert.bpm") as? Double ?? 140), forKey: "watch.heart.limit")
            d.set(nearest(k.minutes, d.object(forKey: "alert.minutes") as? Double ?? 5), forKey: "watch.heart.for")
        }
        for k in WatchKind.all {
            var s = WatchState(); s.toldAt = d.double(forKey: "watch.\(k.id).at"); s.told = d.bool(forKey: "watch.\(k.id).told")
            states[k.id] = s
        }
    }

    // MARK: Settings

    func on(_ id: String) -> Bool { d.bool(forKey: "watch.\(id).on") }
    func limit(_ k: WatchKind) -> Int { d.object(forKey: "watch.\(k.id).limit") as? Int ?? k.limit }
    func mins(_ k: WatchKind) -> Int { d.object(forKey: "watch.\(k.id).for") as? Int ?? k.mins }
    var toPhones: Bool { d.object(forKey: "watch.phones") as? Bool ?? true }

    // MARK: Readings

    /// After every reading of the Mac, whether or not a window is open.
    func read(_ m: SystemMonitor) {
        let t = Date().timeIntervalSince1970, s = m.snap
        if on("net"), t >= nextNet { nextNet = t + 30; checkNet() }
        let heat: Double = s.thermal == .critical ? 3 : s.thermal == .serious ? 2 : s.thermal == .fair ? 1 : 0
        var v: [String: Double] = ["cpu": s.cpu, "mem": s.memFraction * 100, "heart": m.bpm, "hot": heat]
        if s.diskTotal > 0 { v["disk"] = Double(s.diskFree) / 1e9 }
        if let b = s.battery, !b.onAC, !b.charging { v["battery"] = b.percent }
        if let online { v["net"] = online ? 0 : 1 }
        step(t, v, m.apps, minutesLeft: s.battery?.minutesLeft)
        if t >= nextPost { nextPost = t + 60; post() }
    }

    func step(_ t: Double, _ values: [String: Double], _ apps: [AppUsage], minutesLeft: Int? = nil) {
        now = values
        for k in WatchKind.all {
            guard on(k.id) else { if states[k.id]?.since != nil { let at = states[k.id]!.toldAt; states[k.id] = WatchState(); states[k.id]!.toldAt = at }; continue }
            let v = values[k.id]
            var s = states[k.id] ?? WatchState(); let was = s.told
            if k.id == "net", v == 1, downSince == nil { downSince = t }
            let yes = s.step(t, v, k, limit: limit(k), minutes: mins(k))
            states[k.id] = s
            if s.told != was { d.set(s.told, forKey: "watch.\(k.id).told"); d.set(s.toldAt, forKey: "watch.\(k.id).at") }
            if yes {
                let a = WatchWords.alert(k, v ?? 0, limit: limit(k), minutes: mins(k), app: ["disk", "battery", "net"].contains(k.id) ? nil : Self.behind(k.id, apps), machine: "Mac", minutesLeft: minutesLeft)
                if k.id == "net" { toldDown = true }
                tell(k.id, a.title, a.message, t)
            }
            if k.id == "net", v == 0 {
                if toldDown, let from = downSince {
                    let a = WatchWords.back(t - from, since: Date(timeIntervalSince1970: from))
                    waiting.removeAll { $0.id.hasPrefix("watch-net-") }      // "it's back" says it all
                    tell(k.id, a.title, a.message, t)
                }
                downSince = nil; toldDown = false
            }
        }
    }

    /// The app using the most of it.
    private static func behind(_ id: String, _ apps: [AppUsage]) -> WatchBlame? {
        if id == "mem" { return apps.filter { !$0.isSystem }.max { $0.memory < $1.memory }.flatMap { $0.memory > 500_000_000 ? WatchBlame(name: $0.name, amount: Fmt.mem($0.memory)) : nil } }
        return apps.max { $0.cpu < $1.cpu }.flatMap { $0.cpu >= 5 ? WatchBlame(name: $0.name, amount: Fmt.pct($0.cpu)) : nil }
    }

    // MARK: The internet

    private func checkNet() {
        guard !probing else { return }
        probing = true
        probe { up in DispatchQueue.main.async { self.online = up; self.probing = false } }
    }

    /// Up if any of three well-known addresses answers. Two are plain numbers, so a broken DNS server isn't "down" by itself.
    static func reach(_ done: @escaping (Bool) -> Void) {
        let q = DispatchQueue(label: "triage.watch.net")
        func attempt(_ hosts: [String]) {
            guard let h = hosts.first else { done(false); return }
            let c = NWConnection(host: .init(h), port: 443, using: .tcp)
            var over = false
            func end(_ ok: Bool) { guard !over else { return }; over = true; c.cancel(); if ok { done(true) } else { attempt(Array(hosts.dropFirst())) } }
            c.stateUpdateHandler = { if case .ready = $0 { end(true) } else if case .failed = $0 { end(false) } }
            c.start(queue: q)
            q.asyncAfter(deadline: .now() + 3) { end(false) }
        }
        q.async { attempt(["1.1.1.1", "8.8.8.8", "www.apple.com"]) }
    }

    // MARK: Telling

    private func tell(_ kind: String, _ title: String, _ message: String, _ t: Double) {
        local(title, message); if kind != "test" { Tally.count("alerts"); hook(kind, title, message, t) }
        recent.insert(.init(t: t, title: title, text: message), at: 0)
        recent = Array(recent.prefix(20))
        save("alerts-recent.json", recent)
        guard toPhones, phones() else { return }
        waiting = WatchPost.fresh(waiting + [WatchPost(id: "watch-\(kind)-\(UUID().uuidString.lowercased())", title: title, message: message, at: t)], t)
        save("alerts-waiting.json", waiting)
        post()
    }

    private func save<T: Encodable>(_ name: String, _ v: T) { if let x = try? JSONEncoder().encode(v) { try? x.write(to: folder.appendingPathComponent(name), options: .atomic) } }

    /// Sends what's waiting, oldest first. What can't get out stays, and is tried again every minute.
    func post() {
        guard !posting else { return }
        let fresh = WatchPost.fresh(waiting, Date().timeIntervalSince1970)
        if fresh.count != waiting.count { waiting = fresh; save("alerts-waiting.json", waiting) }
        guard !fresh.isEmpty else { return }
        posting = true
        var tried = Set<String>()
        func next() {
            guard let p = waiting.first(where: { !tried.contains($0.id) }) else { posting = false; return }
            tried.insert(p.id)
            deliver(p) { after, done in
                DispatchQueue.main.async {
                    if done { self.waiting.removeAll { $0.id == p.id } }
                    else if let i = self.waiting.firstIndex(where: { $0.id == p.id }) { self.waiting[i] = after }
                    self.save("alerts-waiting.json", self.waiting)
                    next()
                }
            }
        }
        next()
    }

    var waitingCount: Int { waiting.count }

    // MARK: The page, here and on the phones

    func report() -> Report {
        let count = WatchKind.all.filter { on($0.id) }.count
        var r = Report(headline: count == 0 ? "Nothing is being watched yet. Turn on what you want to hear about" : "Watching \(count) thing\(count == 1 ? "" : "s")", tone: count == 0 ? .plain : .ok, live: 5)
        r.sections.append(.init(title: "Tell me when", note: "You hear about it once, then not again until it has calmed down, and never twice in half an hour.", rows: WatchKind.all.map { k in
            Report.Row(id: k.id, title: k.title, sub: reading(k), on: on(k.id), flip: "on:\(k.id):\(on(k.id) ? 0 : 1)", picks: on(k.id) ? picks(k) : [])
        }))
        var rows = [Report.Row(id: "phones", title: "Send to my phones too", sub: !Pro.isUnlocked ? "Part of the full version. Alerts still show on this Mac." : RemoteServer.shared.devices.isEmpty ? "No phone is paired yet. Alerts still show on this Mac."
            : "iPhone, iPad, and Android, even with Triage closed.", on: toPhones, flip: "phones:\(toPhones ? 0 : 1)")]
        if !waiting.isEmpty {
            rows.append(.init(id: "stuck", title: "\(waiting.count) alert\(waiting.count == 1 ? "" : "s") waiting to go out", sub: AIPrefs.quietNow() ? "Held until your quiet hours end." : "This Mac couldn't reach your phones. It keeps trying for 12 hours.", tone: .warn))
        }
        rows.append(.init(id: "test", title: "Try it", sub: "Shows an alert here and on every phone.", act: .init(id: "test", label: "Send a Test", ask: "")))
        r.sections.append(.init(title: "Where they go", note: "Quiet hours in Settings › AI hold these for your phones too. If the internet is down, your phones hear about it once it's back.", rows: rows))
        if !recent.isEmpty {
            r.sections.append(.init(title: "Lately", rows: recent.prefix(8).enumerated().map { i, p in
                Report.Row(id: "past\(i)", title: p.title, sub: "\(p.text) \(Date(timeIntervalSince1970: p.t).formatted(date: .abbreviated, time: .shortened))")
            }))
        }
        return r
    }

    private func reading(_ k: WatchKind) -> String {
        let v = now[k.id]
        switch k.id {
        case "net": return v == 1 ? "It's down right now" : v == 0 ? "It's up right now" : "Checked every 30 seconds"
        case "hot": return v.map { $0 >= 3 ? "Very hot right now" : $0 >= 2 ? "Hot right now" : $0 >= 1 ? "Warm right now" : "Cool right now" } ?? ""
        case "battery": return v.map { "\(Int($0))% right now" } ?? "Only when it isn't plugged in"
        case "disk": return v.map { String(format: "%.0f GB free right now", $0) } ?? ""
        case "heart": return v.map { "\(Int($0)) bpm right now" } ?? ""
        default: return v.map { "\(Int($0))% right now" } ?? ""
        }
    }

    private func picks(_ k: WatchKind) -> [Report.Pick] {
        var l: [Report.Pick] = []
        if !k.limits.isEmpty { l.append(.init(label: k.what, value: k.limitText(limit(k)), options: k.limits.map { .init(id: "limit:\(k.id):\($0)", label: k.limitText($0)) })) }
        if !k.minutes.isEmpty { l.append(.init(label: "For", value: WatchKind.forText(mins(k)), options: k.minutes.map { .init(id: "for:\(k.id):\($0)", label: WatchKind.forText($0)) })) }
        return l
    }

    /// A switch, a choice, or the test button, from here or from a phone. Only what the page offers is taken.
    func act(_ id: String) throws -> String {
        if id == "test" { tell("test", "Test alert", "This is how Triage will let you know.", Date().timeIntervalSince1970); return phones() ? "Test sent" : "Shown on this Mac" }
        if id == "phones:0" || id == "phones:1" { d.set(id == "phones:1", forKey: "watch.phones"); return id == "phones:1" ? "Alerts go to your phones too" : "Alerts stay on this Mac" }
        let p = id.components(separatedBy: ":")
        if p.count == 3, let k = WatchKind.of(p[1]), let n = Int(p[2]) {
            func fresh() { states[k.id] = WatchState(); d.set(false, forKey: "watch.\(k.id).told") }
            if p[0] == "on", n == 0 || n == 1 { d.set(n == 1, forKey: "watch.\(k.id).on"); fresh(); return n == 1 ? "Watching: \(k.title)" : "Stopped watching: \(k.title)" }
            if (p[0] == "limit" && k.limits.contains(n)) || (p[0] == "for" && k.minutes.contains(n)) {
                d.set(n, forKey: "watch.\(k.id).\(p[0])"); fresh()
                let parts = [k.limits.isEmpty ? nil : "\(k.what.lowercased()) \(k.limitText(limit(k)))", k.minutes.isEmpty ? nil : "for \(WatchKind.forText(mins(k)))"].compactMap { $0 }
                return "\(k.title): \(parts.joined(separator: " "))"
            }
        }
        throw ReportError(errorDescription: "That isn't something Triage can do")
    }

    // MARK: The build's checks

    static func selfCheck() -> Int {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { print("\(ok ? "ok  " : "FAIL") alerts: \(what)"); if !ok { bad += 1 } }
        func settle(_ s: Double = 0.2) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        let suite = "triage.watch-check", dir = FileManager.default.temporaryDirectory.appendingPathComponent("watch-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let d = UserDefaults(suiteName: suite)!; d.removePersistentDomain(forName: suite)
        defer { d.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
        d.set(133.0, forKey: "alert.bpm"); d.set(7.0, forKey: "alert.minutes")
        let w = Watch(test: d, folder: dir)
        var popped: [String] = [], sent: [WatchPost] = [], open = true
        w.local = { a, _ in popped.append(a) }; w.phones = { true }
        w.deliver = { p, done in if open { sent.append(p) }; var q = p; q.kept = true; done(q, open) }
        check(w.on("heart") && w.limit(.of("heart")!) == 130 && [5, 10].contains(w.mins(.of("heart")!)), "the old strain alert carries over")
        _ = try? w.act("on:heart:0")
        check(w.report().sections[0].rows.count == 7 && w.report().sections[0].rows.allSatisfy { $0.on == false && $0.picks.isEmpty }, "seven things to watch, all off")
        check((try? w.act("on:cpu:1")) == "Watching: The processor is busy" && (try? w.act("limit:cpu:50")) != nil && (try? w.act("for:cpu:1")) == "The processor is busy: over 50% for 1 minute", "turned on and set")
        for b in ["limit:cpu:51", "on:cpu:2", "limit:nope:50", "for:disk:5", "", "on:cpu", "phones:2"] { check((try? w.act(b)) == nil, "refused: “\(b)”") }
        check(JSONSerialization.isValidJSONObject(w.report().wire), "the page goes over the wire")
        let apps = [AppUsage(id: "v", name: "Video Exporter", bundlePath: nil, cpu: 88, memory: 2_000_000_000, processes: [])]
        let t0 = Date().timeIntervalSince1970
        for s in stride(from: 0.0, through: 65, by: 5) { w.step(t0 - 65 + s, ["cpu": 97], apps) }
        settle()
        check(popped == ["Processor over 50% for 1 minute"] && sent.count == 1 && sent[0].message == "Video Exporter is using the most, 88%." && sent[0].id.hasPrefix("watch-cpu-") && w.waitingCount == 0, "told here and sent once: \(sent.first?.message ?? "nothing")")
        open = false; _ = try? w.act("on:disk:1"); w.step(t0, ["disk": 4.2], apps); settle(); w.post(); settle()
        check(w.waitingCount == 1 && Watch(test: d, folder: dir).waitingCount == 1, "with no way out it's kept, through a restart too")
        open = true; w.post(); settle()
        check(w.waitingCount == 0 && sent.last?.title == "Only 4.2 GB of space left" && sent.last?.kept == true, "then it gets through, once")
        _ = try? w.act("on:net:1"); _ = try? w.act("for:net:1"); popped = []; open = false
        for s in stride(from: 0.0, through: 120, by: 30) { w.step(t0 - 240 + s, ["net": 1], apps) }
        settle(); w.step(t0 - 60, ["net": 0], apps); settle()
        check(popped == ["The internet has been down for 1 minute", "The internet is back"] && w.waitingCount == 1, "the internet: down, then back, and only “it's back” is left to send")
        var up: Bool?; Watch.reach { up = $0 }; for _ in 0..<50 where up == nil { settle() }
        check(up == true, "and this machine's own internet is up")
        return bad
    }
}
