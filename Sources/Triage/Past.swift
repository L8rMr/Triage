import Foundation

// Rewind: what happened on this Mac, and when. macOS keeps some of it (sleep, starts, installs, crashes, who signed in from
// elsewhere) and Triage writes down the rest as it goes. It all stays on this Mac. Windows has the same
// (Triage.Core/Past/Past.cs): change both together.

/// Something that happened. kind: "power", "away", "app", "crash", "change" (installed or updated), "in" (somebody signed in from
/// elsewhere), "phone", "agent", "busy", "file" (turned up in Downloads).
struct Beat: Codable, Equatable {
    var t: Double, kind: String, title: String, detail = ""
    /// How much it says about a moment: the most telling one makes the headline.
    /// A background helper that crashed ("nsattributedstringagent") is a small thing: macOS starts it again and nobody notices.
    var helper: Bool { kind == "crash" && title.split(separator: " ").first.map { $0.count > 3 && $0 == $0.lowercased() } == true }
    /// So is what macOS quietly keeps up to date by itself: its lists of known malware.
    var quiet: Bool { kind == "change" && (["XProtect", "Gatekeeper", "MRT", "Core Suggestions", "RosettaUpdate"].contains { title.hasPrefix($0) } || title.contains("ConfigData")) }
    var weight: Int { helper || quiet ? 1 : ["alarm": 9, "in": 8, "crash": 7, "change": 6, "power": title.hasSuffix("woke up") || title.hasSuffix("went to sleep") ? 3 : 5, "agent": 4, "away": 3, "phone": 3, "busy": 2, "file": 2, "net": 1, "app": 1][kind] ?? 0 }
}
struct PastWindow: Equatable { var id: String, name: String, from: Double, to: Double }

/// Words for a stretch of time. Pure, so every case is tested.
enum PastSay {
    static let left = "You stepped away", back = "You came back"
    private static func n(_ n: Int, _ one: String) -> String { "\(n.formatted()) \(one)\(n == 1 ? "" : "s")" }
    static func lasted(_ s: Double) -> String { s < 90 ? "a minute" : s < 5400 ? n(Int((s / 60).rounded()), "minute") : s < 36 * 3600 ? n(Int((s / 3600).rounded()), "hour") : n(Int((s / 86400).rounded()), "day") }

    /// The same thing over and over is one line that says how often.
    static func fold(_ beats: [Beat], gap: Double = 600) -> [Beat] {
        var o: [Beat] = [], times: [String: (at: Int, last: Double, n: Int)] = [:]
        func often(_ h: (at: Int, last: Double, n: Int)) { if h.n > 1 { o[h.at].detail = "\(n(h.n, "time")). \(o[h.at].detail)".trimmingCharacters(in: .whitespaces) } }
        for b in beats.sorted(by: { $0.t < $1.t }) {
            let k = b.kind + "\n" + b.title
            if let h = times[k] { if b.t - h.last <= gap { times[k] = (h.at, b.t, h.n + 1); continue }; often(h) }
            times[k] = (o.count, b.t, 1); o.append(b)
        }
        times.values.forEach(often); return o
    }

    /// The two or three things that say the most, in the order they happened.
    static func headline(_ beats: [Beat], _ nothing: String = "Nothing much happened.") -> String {
        var had = Set<String>(); let first = restarts(beats).filter { $0.weight > 0 && had.insert($0.kind + $0.title).inserted }
        let top = first.sorted { ($0.weight, $0.t) > ($1.weight, $1.t) }.prefix(3).sorted { $0.t < $1.t }.map(\.title)
        func low(_ s: String) -> String { ["The Mac", "You ", "Your ", "Somebody", "An app ", "A new "].contains { s.hasPrefix($0) } ? s.prefix(1).lowercased() + s.dropFirst() : s }
        switch top.count { case 0: return nothing; case 1: return top[0] + "."; case 2: return "\(top[0]), then \(low(top[1]))."; default: return "\(top[0]), \(low(top[1])), then \(low(top[2]))." }
    }

    /// Down and up again within a quarter of an hour is a restart, and that's what people call it.
    private static func restarts(_ beats: [Beat]) -> [Beat] {
        var o: [Beat] = []
        for b in beats.sorted(by: { $0.t < $1.t }) {
            func down(_ x: Beat) -> Bool { x.kind == "power" && b.t - x.t < 900 && x.title.hasSuffix("shut down") }
            if b.kind == "power", b.title.hasSuffix("started up"), o.contains(where: down) { o.removeAll(where: down); o.append(Beat(t: b.t, kind: b.kind, title: b.title.replacingOccurrences(of: "started up", with: "restarted"), detail: b.detail)) } else { o.append(b) }
        }
        return o
    }

    /// The stretches people ask about: while you were away, last night, right before it went down.
    static func asks(_ beats: [Beat], _ now: Date) -> [PastWindow] {
        var o: [PastWindow] = []; let t = now.timeIntervalSince1970, cal = Calendar.current
        if let b = beats.filter({ $0.kind == "away" && $0.title == back && $0.t <= t }).max(by: { $0.t < $1.t }), let l = beats.filter({ $0.kind == "away" && $0.title == left && $0.t < b.t }).max(by: { $0.t < $1.t }) { o.append(PastWindow(id: "away", name: "While you were away", from: l.t, to: b.t + 60)) }
        var day = cal.startOfDay(for: now); if now < cal.date(bySettingHour: 6, minute: 0, second: 0, of: day)! { day = cal.date(byAdding: .day, value: -1, to: day)! }
        let six = cal.date(bySettingHour: 6, minute: 0, second: 0, of: day)!, ten = cal.date(bySettingHour: 22, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -1, to: day)!)!
        o.append(PastWindow(id: "night", name: "Last night", from: ten.timeIntervalSince1970, to: six.timeIntervalSince1970))
        if let d = beats.filter({ $0.kind == "crash" && !$0.helper && $0.t <= t }).max(by: { $0.t < $1.t }) { o.append(PastWindow(id: "crash", name: d.title.hasPrefix("The Mac") ? "Before it went down" : "Before the last crash", from: d.t - 1200, to: d.t + 60)) }
        o.append(PastWindow(id: "hour", name: "The last hour", from: t - 3600, to: t)); return o
    }
    static func text(_ beats: [Beat]) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return beats.sorted { $0.t < $1.t }.map { "\(f.string(from: Date(timeIntervalSince1970: $0.t)))\t\($0.title)\($0.detail.isEmpty ? "" : "\t" + $0.detail)" }.joined(separator: "\n")
    }
}

/// What Triage writes down as it goes, for what macOS doesn't: apps opening and closing, and coming and going. Two weeks, on this Mac only.
final class PastLog {
    static let shared = PastLog(Shell.supportDir.appendingPathComponent("past.jsonl")), q = DispatchQueue(label: "triage.past", qos: .utility)
    static let keep = 14 * 86_400.0, gone = 300.0
    /// Tools › Rewind.
    static var on: Bool { get { UserDefaults.standard.object(forKey: "past.keep") as? Bool ?? true } set { UserDefaults.standard.set(newValue, forKey: "past.keep") } }
    private let file: URL, lock = NSRecursiveLock(); private var here: [String: (name: String, missed: Bool)]?, leftAt: Double?, lastAt = 0.0, adds = 0
    init(_ file: URL) { self.file = file }

    /// Each reading of the running apps. idle: seconds since anybody touched it.
    func take(_ apps: [(id: String, name: String)], idle: Double, now: Double) {
        lock.withLock {
            // asleep, or readings were off: what changed in between can't be timed, so start over
            if lastAt > 0, now - lastAt > 180 { here = nil }; lastAt = now
            if var h = here {
                let ids = Set(apps.map(\.id))
                for a in apps { if h[a.id] == nil { add(Beat(t: now, kind: "app", title: "\(a.name) opened")) }; h[a.id] = (a.name, false) }
                // one reading can miss an app: gone twice is closed
                for (id, a) in h where !ids.contains(id) { if a.missed { h[id] = nil; add(Beat(t: now, kind: "app", title: "\(a.name) closed")) } else { h[id] = (a.name, true) } }
                here = h
            } else { here = Dictionary(apps.map { ($0.id, ($0.name, false)) }, uniquingKeysWith: { a, _ in a }) }
            if leftAt == nil, idle >= Self.gone { leftAt = now - idle; add(Beat(t: now - idle, kind: "away", title: PastSay.left)) }
            else if let l = leftAt, idle < 60 { leftAt = nil; add(Beat(t: now - idle, kind: "away", title: PastSay.back, detail: "After \(PastSay.lasted(now - idle - l)).")) }
        }
    }
    private func add(_ b: Beat) {
        guard var d = try? JSONEncoder().encode(b) else { return }; d.append(0x0A)
        let f = open(file.path, O_WRONLY | O_APPEND | O_CREAT, 0o600); guard f >= 0 else { return }
        _ = d.withUnsafeBytes { Darwin.write(f, $0.baseAddress, d.count) }; close(f); adds += 1
        guard adds % 400 == 1 else { return }; var all = Data(); for x in since(b.t - Self.keep) { if let e = try? JSONEncoder().encode(x) { all += e + [0x0A] } }
        try? all.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    func since(_ t: Double) -> [Beat] { lock.withLock { ((try? Data(contentsOf: file)) ?? Data()).split(separator: 0x0A).compactMap { try? JSONDecoder().decode(Beat.self, from: $0) }.filter { $0.t >= t } } }
    func forget() { lock.withLock { try? FileManager.default.removeItem(at: file) } }
}

enum PastReader {
    /// Everything between two times, from what macOS keeps and what Triage has. A few seconds: never on the main thread.
    static func read(_ from: Double, _ to: Double, health: [HealthSample]) -> [Beat] {
        let home = Places.home.path, fm = FileManager.default
        var o = PastLog.shared.since(from) + busy(health)
        if let d = try? Data(contentsOf: Shell.supportDir.appendingPathComponent("remote-log.json")), let l = try? JSONDecoder().decode([RemoteEvent].self, from: d) { o += l.map(phone) }
        for r in GuardTrail.all(home, GuardLog.shared, since: from) { o.append(Beat(t: r.began, kind: "agent", title: "\(r.from) started in \(r.project)", detail: clip(r.title))) }
        for e in GuardLog.shared.since(from) where ["stopped", "denied"].contains(e.said) { o.append(Beat(t: e.at, kind: "agent", title: "\(e.from) was stopped", detail: clip(e.what))) }
        for c in Crashes.read(days: 14) { o.append(Beat(t: c.when.timeIntervalSince1970, kind: "crash", title: c.bad ? "The Mac went down" : "\(c.app) \(c.kind == "Froze" ? "froze" : "crashed")", detail: c.why)) }
        if let d = fm.contents(atPath: "/Library/Receipts/InstallHistory.plist"), let l = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [[String: Any]] { o += installs(l) }
        // asking for Downloads makes macOS ask you once, the same as opening it in Files
        for f in (try? fm.contentsOfDirectory(at: Places.home.appendingPathComponent("Downloads"), includingPropertiesForKeys: [.addedToDirectoryDateKey, .creationDateKey], options: .skipsHiddenFiles)) ?? [] {
            let v = try? f.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey]); if let d = v?.addedToDirectoryDate ?? v?.creationDate { o.append(Beat(t: d.timeIntervalSince1970, kind: "file", title: "\(f.lastPathComponent) arrived in Downloads")) }
        }
        o += system()
        var had = Set<String>(); return o.filter { $0.t >= from && $0.t <= to }.sorted { $0.t < $1.t }.filter { had.insert("\(Int($0.t.rounded()))\($0.kind)\($0.title)").inserted }
    }
    /// macOS takes several seconds to print its power log, all of it each time, so it's kept for a few minutes while somebody looks around.
    private static let lock = NSLock()
    private static var kept: (at: Date, beats: [Beat])?
    private static func system() -> [Beat] {
        lock.withLock {
            if let k = kept, Date().timeIntervalSince(k.at) < 300 { return k.beats }
            let b = power(Shell.run("/usr/bin/pmset", ["-g", "log"], timeout: 30)) + signIns(Shell.run("/usr/bin/last", ["-200"], timeout: 10), Date()); kept = (Date(), b); return b
        }
    }
    private static func clip(_ s: String) -> String { s.count > 160 ? s.prefix(160) + "…" : s }

    /// When the heart jumped, and who was behind it: the start of each busy stretch.
    static func busy(_ l: [HealthSample]) -> [Beat] {
        var up = false, o: [Beat] = []
        for s in l { if !up, s.bpm >= 120 { up = true; o.append(Beat(t: s.t.timeIntervalSince1970, kind: "busy", title: "The Mac was working hard", detail: "\(Int(s.bpm.rounded())) bpm.\(s.top.map { $0.isEmpty ? "" : " \($0) was using the most." } ?? "")")) } else if up, s.bpm < 100 { up = false } }
        return o
    }
    static func phone(_ e: RemoteEvent) -> Beat {
        let t = e.t.timeIntervalSince1970; if e.device == "AI alert" { return Beat(t: t, kind: "agent", title: "Your phone got an alert", detail: e.action) }
        return Beat(t: t, kind: "phone", title: e.action == "Connected" ? "\(e.device) connected" : e.action == "Disconnected" ? "\(e.device) disconnected" : "\(e.device): \(e.action)")
    }
    /// What the installer wrote down: apps, updates, and macOS itself.
    static func installs(_ l: [[String: Any]]) -> [Beat] {
        l.compactMap { e in
            guard let d = e["date"] as? Date, let n = e["displayName"] as? String, !n.isEmpty else { return nil }
            let v = e["displayVersion"] as? String ?? "", by = e["processName"] as? String ?? ""
            return Beat(t: d.timeIntervalSince1970, kind: "change", title: "\(n) was installed", detail: [v.isEmpty || n.contains(v) ? "" : "Version \(v).", by == "softwareupdated" ? "By Software Update." : by.contains("appstore") ? "From the App Store." : ""].filter { !$0.isEmpty }.joined(separator: " "))
        }
    }

    /// `pmset -g log`: when it slept and woke, and why. The short wakes in the night, when the screen stays off, are left out. Pure.
    static func power(_ out: String, _ from: Double = 0, _ to: Double = .infinity) -> [Beat] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        var o: [Beat] = [], asleep: Bool?
        for line in out.split(whereSeparator: \.isNewline) where line.count > 30 && line.first?.isNumber == true {
            let rest = line.dropFirst(25).drop { $0 == " " }, kind = rest.prefix { $0 != " " && $0 != "\t" }; guard ["Sleep", "Wake", "Start"].contains(kind) else { continue }
            guard let d = f.date(from: String(line.prefix(25)))?.timeIntervalSince1970 else { continue }; let say = String(rest.dropFirst(kind.count))
            switch kind {
            case "Sleep":
                // going back to sleep after one of those short wakes isn't news
                guard asleep != true, say.contains("Entering") || say.contains("Sleep") else { continue }; asleep = true
                if d >= from, d <= to { o.append(Beat(t: d, kind: "power", title: "The Mac went to sleep", detail: say.contains("Clamshell") ? "The lid was closed." : say.contains("Idle Sleep") ? "Nobody had used it for a while." : say.contains("Low Power") ? "The battery was low." : say.contains("Software Sleep") ? "Somebody, or an app, asked it to." : "")) }
            case "Wake":
                guard asleep != false else { continue }; asleep = false
                let why = say.components(separatedBy: "due to").dropFirst().joined().lowercased()
                if d >= from, d <= to { o.append(Beat(t: d, kind: "power", title: "The Mac woke up", detail: why.contains("lid") ? "The lid was opened." : why.contains("hid") || why.contains("useractivity") || why.contains("trackpad") || why.contains("keyboard") ? "Somebody used the keyboard, mouse, or trackpad." : why.contains("power button") || why.contains("pwrbtn") ? "The power button." : why.contains("rtc") || why.contains("alarm") ? "A timer." : why.contains("network") || why.contains("wifi") || why.contains("enet") ? "Something on the network." : "")) }
            default: asleep = false     // it started up
            }
        }
        return o
    }

    /// `last`: starts, shutdowns, and anybody who signed in from another computer. Its lines have no year. Pure.
    static func signIns(_ out: String, _ now: Date) -> [Beat] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy MMM d HH:mm"; let year = Calendar.current.component(.year, from: now)
        return out.split(whereSeparator: \.isNewline).compactMap { line in
            guard let r = line.range(of: #"(Mon|Tue|Wed|Thu|Fri|Sat|Sun) ([A-Z][a-z]{2}) +(\d{1,2}) (\d\d:\d\d)"#, options: .regularExpression) else { return nil }
            let w = line[r].split(separator: " ").dropFirst().joined(separator: " "); guard var d = f.date(from: "\(year) \(w)") else { return nil }
            if d > now.addingTimeInterval(86_400) { guard let e = f.date(from: "\(year - 1) \(w)") else { return nil }; d = e }
            let left = line[..<r.lowerBound].split(separator: " ").map(String.init), t = d.timeIntervalSince1970; guard let who = left.first else { return nil }
            if who == "reboot" { return Beat(t: t, kind: "power", title: "The Mac started up") }
            if who == "shutdown" { return Beat(t: t, kind: "power", title: "The Mac shut down") }
            guard left.count >= 3, left[1] != "console", !left[2].isEmpty else { return nil }
            return Beat(t: t, kind: "in", title: "Somebody signed in from \(left[2])", detail: "As \(who), with Remote Login.")
        }
    }
}
