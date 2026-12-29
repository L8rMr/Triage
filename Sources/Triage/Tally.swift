import Foundation

// Your Stats: what Triage did, counted by day and kept for good. Numbers only: never a name, a path, or a word of anything,
// and it stays on this Mac. Windows has the same (Triage.Core/Core/Tally.cs): change both together.

/// One thing that's counted. how: "sum", "max" (the biggest of its days), or "avg" (id divided by per). kind: "bytes", "count", "time", "bpm".
struct Stat: Identifiable { var id: String, group: String, name: String, kind = "count", how = "sum", per = "" }
/// One day, week, month, or year.
struct StatSpan: Equatable { var from: String, to: String, name: String, short: String }

final class Tally: ObservableObject {
    static let all: [Stat] = [
        Stat(id: "space.deleted", group: "Space", name: "Deleted", kind: "bytes"), Stat(id: "space.files", group: "Space", name: "Files and folders deleted"), Stat(id: "space.copies", group: "Space", name: "Duplicates deleted"),
        Stat(id: "space.biggest", group: "Space", name: "Biggest thing deleted", kind: "bytes", how: "max"), Stat(id: "space.emptied", group: "Space", name: "Emptied from the Trash", kind: "bytes"),
        Stat(id: "apps.quit", group: "Apps", name: "Quit"), Stat(id: "apps.forced", group: "Apps", name: "Force quit"), Stat(id: "apps.gone", group: "Apps", name: "Uninstalled"), Stat(id: "apps.time", group: "Apps", name: "Screen time", kind: "time"),
        Stat(id: "files.copied", group: "Files", name: "Copied"), Stat(id: "files.moved", group: "Files", name: "Moved"), Stat(id: "files.renamed", group: "Files", name: "Renamed"), Stat(id: "files.tidied", group: "Files", name: "Downloads tidied"),
        Stat(id: "files.made", group: "Files", name: "Converted"), Stat(id: "pdf.saved", group: "Files", name: "PDFs saved"), Stat(id: "clips", group: "Files", name: "Copies kept in Clipboard"),
        Stat(id: "ai.sent", group: "AI agents", name: "Notifications sent to your phone"), Stat(id: "ai.yes", group: "AI agents", name: "Requests you approved"), Stat(id: "ai.no", group: "AI agents", name: "Requests you denied"), Stat(id: "ai.other", group: "AI agents", name: "Questions you answered"),
        Stat(id: "ai.secs", group: "AI agents", name: "How long you took to answer", kind: "time", how: "avg", per: "ai.n"), Stat(id: "guard.stopped", group: "AI agents", name: "Stopped by Agent Guard"), Stat(id: "ai.used", group: "AI agents", name: "Times an AI used Triage"),
        Stat(id: "phone.time", group: "Phone", name: "Time connected", kind: "time"), Stat(id: "desk.n", group: "Phone", name: "Remote Desktop sessions"), Stat(id: "desk.time", group: "Phone", name: "Time in Remote Desktop", kind: "time"),
        Stat(id: "phone.in", group: "Phone", name: "Files sent from your phone"), Stat(id: "phone.out", group: "Phone", name: "Files opened on your phone"),
        Stat(id: "heart.sum", group: "This Mac", name: "Average heart rate", kind: "bpm", how: "avg", per: "heart.n"), Stat(id: "up.time", group: "This Mac", name: "Time Triage was running", kind: "time"), Stat(id: "alerts", group: "This Mac", name: "Alerts"), Stat(id: "crashes", group: "This Mac", name: "Crashes"),
    ]
    static let groups = ["Space", "Apps", "Files", "AI agents", "Phone", "This Mac"]
    static func named(_ id: String) -> Stat { all.first { $0.id == id }! }

    private struct Kept: Codable { var began = "", days: [String: [String: Double]] = [:] }
    private let file: String?, lock = NSRecursiveLock(), late = DispatchQueue(label: "triage.tally", qos: .utility)
    private var kept = Kept(), dirty = false, waiting = false, open: [String: (at: Double, deep: Int)] = [:], sizes: [String: Double] = [:]
    /// The first time there was anything to keep.
    private(set) var fresh = false
    /// Nothing is counted until the app starts it, so checks and pictures never add to yours.
    static var shared: Tally?
    /// Goes up when something was counted, about once a second at most.
    @Published private(set) var turns = 0
    var began: String { lock.withLock { kept.began } }

    /// file: nil keeps it in memory (checks, pictures).
    init(_ file: String?, now: Date = Date()) {
        self.file = file
        if let file, let d = FileManager.default.contents(atPath: file) {
            // a file that can't be read is kept beside the new one, never written over
            if let k = try? JSONDecoder().decode(Kept.self, from: d) { kept = k } else { try? FileManager.default.removeItem(atPath: file + ".damaged"); try? FileManager.default.copyItem(atPath: file, toPath: file + ".damaged") }
        }
        if kept.began.isEmpty { kept.began = Self.day(now); fresh = true; dirty = true }
    }
    private static var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; c.firstWeekday = Calendar.current.firstWeekday; return c }
    static func day(_ d: Date) -> String { let c = cal.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0) }

    // MARK: Counting, from any thread

    static func count(_ id: String, _ n: Double = 1) { shared?.add(id, n) }
    static func count(_ id: String, _ n: Int) { shared?.add(id, Double(n)) }
    func add(_ id: String, _ n: Double = 1, at: Date = Date()) {
        guard n != 0, n.isFinite else { return }
        lock.withLock { kept.days[Self.day(at), default: [:]][id, default: 0] += n; later() }
    }
    /// The bigger of the two: for records, and for what's worked out again from somewhere else.
    func atLeast(_ id: String, _ n: Double, _ day: String) { lock.withLock { guard n > 0, (kept.days[day]?[id] ?? -1) < n else { return }; kept.days[day, default: [:]][id] = n; later() } }

    /// Into the Trash. Sizes are added up off the main thread, and remembered so Undo takes back the same number.
    static func trashed(_ moved: [Moved]) {
        guard let t = shared, !moved.isEmpty else { return }
        let when = Date()
        t.late.async {
            for m in moved {
                let there = FileManager.default.fileExists(atPath: m.to.path) ? m.to : m.from, n = Double(FS.size(of: there))
                t.lock.withLock { if t.sizes.count > 20_000 { t.sizes = [:] }; t.sizes[m.to.path] = n }
                t.add("space.files", 1, at: when); t.add("space.deleted", n, at: when); t.atLeast("space.biggest", n, day(when))
            }
        }
    }
    /// Undo: only what came out of the Trash.
    static func putBack(_ moved: [Moved]) {
        guard let t = shared else { return }
        t.late.async { for m in moved where FileManager.default.fileExists(atPath: m.from.path) { if let n = t.lock.withLock({ t.sizes.removeValue(forKey: m.to.path) }) { t.add("space.files", -1); t.add("space.deleted", -n) } } }
    }
    static func gone(_ bytes: Double) { guard let t = shared, bytes > 0 else { return }; t.add("space.files"); t.add("space.deleted", bytes); t.atLeast("space.biggest", bytes, day(Date())) }
    static func answered(_ answer: String, _ secs: Double) {
        guard let t = shared else { return }
        t.add(answer == "allow" ? "ai.yes" : answer == "deny" ? "ai.no" : "ai.other"); if secs > 0, secs < 7200 { t.add("ai.secs", secs); t.add("ai.n") }
    }

    /// Everything a phone does here is already written in the activity log, so that's where it's counted.
    func log(_ device: String, _ action: String, _ at: Double) {
        let when = Date(timeIntervalSince1970: at)
        func begin(_ k: String) { lock.withLock { let o = open[k]; open[k] = (o?.at ?? at, (o?.deep ?? 0) + 1) } }
        func end(_ k: String, _ id: String) {
            let secs: Double? = lock.withLock { guard let o = open[k] else { return nil }; if o.deep > 1 { open[k] = (o.at, o.deep - 1); return nil }; open[k] = nil; return at - o.at }
            if let secs, secs > 0, secs < 86400 { add(id, secs, at: when) }
        }
        if action == "Connected" { begin("p" + device) }
        else if action.hasPrefix("Disconnected") { end("p" + device, "phone.time") }
        else if action == "Started remote desktop" { add("desk.n", at: when); lock.withLock { open["desk"] = (at, 1) } }
        else if action == "Ended remote desktop" || action.hasPrefix("Remote desktop stopped") { end("desk", "desk.time") }
        else if action.hasPrefix("Sent "), action.hasSuffix(" from the iPhone") { add("phone.in", at: when) }
        else if action.hasPrefix("Opened "), action.hasSuffix(" on the iPhone") { add("phone.out", at: when) }
    }
    /// The first time only: what the log still remembers from before there were stats. Oldest first.
    func remember(_ log: [(device: String, action: String, at: Double)]) {
        var told = ("", 0.0)
        for e in log {
            var a = e.action, n = 1
            if let m = Rx.all(a, #"^(.*) \(×(\d+)\)$"#, fold: false).first, m.count > 2 { a = m[1]; n = Int(m[2]) ?? 1 }
            if e.device == "AI alert" {
                // one alert that went two ways is two lines there
                for s in [" (push)", " (kept for your phone)", " (through iCloud)"] where a.hasSuffix(s) { a.removeLast(s.count) }
                if a != told.0 || e.at - told.1 > 30 { add("ai.sent", at: Date(timeIntervalSince1970: e.at)) }; told = (a, e.at)
            } else if e.device != "Alert" { for _ in 0..<min(n, 100) { self.log(e.device, a, e.at) } }
        }
        lock.withLock { open = [:] }
    }
    /// What other parts of Triage keep for a while. Worked out again each time, so nothing is counted twice.
    func fill(health: [HealthSample], screen: [(day: String, secs: Double)], guarded: [(at: Double, said: String)], crashes: [Date]) {
        for (d, l) in Dictionary(grouping: health, by: { Self.day($0.t) }) { atLeast("heart.n", Double(l.count), d); atLeast("heart.sum", l.reduce(0) { $0 + $1.bpm }, d); atLeast("up.time", Double(l.count * 60), d) }
        for s in screen { atLeast("apps.time", s.secs, s.day) }
        for (d, l) in Dictionary(grouping: guarded.filter { ["stopped", "denied", "nobody"].contains($0.said) }, by: { Self.day(Date(timeIntervalSince1970: $0.at)) }) { atLeast("guard.stopped", Double(l.count), d) }
        for (d, l) in Dictionary(grouping: crashes, by: Self.day) { atLeast("crashes", Double(l.count), d) }
    }

    // MARK: The app

    private static var crashAt = Date.distantPast, crashDates: [Date] = [], timer: Timer?
    /// On the main thread, before anything that's counted.
    static func start() {
        let t = Tally(GuardLog.folder + "/stats.json")
        if t.fresh { t.remember(RemoteServer.keptLog().sorted { $0.at < $1.at }) }
        shared = t
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in bringIn() }; timer?.tolerance = 60
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { bringIn() }
        NotificationCenter.default.addObserver(forName: Notification.Name("NSApplicationWillTerminateNotification"), object: nil, queue: nil) { _ in t.save() }
    }
    /// On the main thread. Reading the Mac's crash reports takes a moment, so that's at most once an hour, and never on this thread.
    static func bringIn() {
        guard let t = shared else { return }
        let health = HealthLog.shared.samples, screen = AppTime.shared.days.map { (day: $0.date, secs: $0.seconds.values.reduce(0, +)) }
        t.late.async {
            if Date().timeIntervalSince(crashAt) > 3600 { crashAt = Date(); crashDates = Crashes.read().map(\.when) }
            t.fill(health: health, screen: screen, guarded: GuardLog.shared.since(Date().timeIntervalSince1970 - 14 * 86400).map { ($0.at, $0.said) }, crashes: crashDates)
        }
    }

    // MARK: Keeping

    private func later() {      // under the lock
        dirty = true; guard !waiting else { return }; waiting = true
        late.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }; lock.withLock { self.waiting = false }; save(); DispatchQueue.main.async { self.turns += 1 }
        }
    }
    func save() {
        lock.withLock {
            guard let file, dirty, let d = try? JSONEncoder().encode(kept) else { return }
            if (try? d.write(to: URL(fileURLWithPath: file), options: .atomic)) != nil { dirty = false }
        }
    }
    func startOver() { lock.withLock { kept = Kept(began: Self.day(Date())); dirty = true }; save(); turns += 1 }
    /// Checks only: everything asked for so far has been added up.
    func settle() { late.sync {} }

    // MARK: Reading

    func sum(_ s: Stat, _ p: StatSpan) -> Double {
        lock.withLock {
            var a = 0.0, b = 0.0
            for (d, v) in kept.days where d >= p.from && d <= p.to { let x = v[s.id] ?? 0; if s.how == "max" { a = max(a, x) } else { a += x }; if s.how == "avg" { b += v[s.per] ?? 0 } }
            return s.how == "avg" ? (b > 0 ? a / b : 0) : max(0, a)
        }
    }
    var first: String { lock.withLock { kept.days.keys.min() ?? kept.began } }

    /// span: "day", "week", "month", "year", or "all".
    static func period(_ span: String, _ back: Int, _ now: Date, locale: Locale = .current, monday: Bool? = nil) -> StatSpan {
        var c = cal; if let monday { c.firstWeekday = monday ? 2 : 1 }
        let t = c.startOfDay(for: now), year = c.component(.year, from: t)
        func say(_ d: Date, _ f: String) -> String { let x = DateFormatter(); x.calendar = c; x.locale = locale; x.dateFormat = f; return x.string(from: d) }
        func md(_ d: Date) -> String { say(d, c.component(.year, from: d) == year ? "MMM d" : "MMM d, yyyy") }
        func move(_ k: Calendar.Component, _ n: Int, _ d: Date) -> Date { c.date(byAdding: k, value: n, to: d) ?? d }
        switch span {
        case "day": let d = move(.day, -back, t); return StatSpan(from: day(d), to: day(d), name: back == 0 ? "Today" : back == 1 ? "Yesterday" : md(d), short: say(d, "d"))
        case "week":
            let w = move(.day, -((c.component(.weekday, from: t) - c.firstWeekday + 7) % 7) - 7 * back, t), e = move(.day, 6, w), same = c.component(.month, from: w) == c.component(.month, from: e) && c.component(.year, from: e) == year
            return StatSpan(from: day(w), to: day(e), name: back == 0 ? "This week" : back == 1 ? "Last week" : same ? "\(say(w, "MMM d")) to \(c.component(.day, from: e))" : "\(md(w)) to \(md(e))", short: say(w, "M/d"))
        case "month":
            let m = move(.month, -back, c.date(from: c.dateComponents([.year, .month], from: t)) ?? t)
            return StatSpan(from: day(m), to: day(move(.day, -1, move(.month, 1, m))), name: back == 0 ? "This month" : back == 1 ? "Last month" : say(m, c.component(.year, from: m) == year ? "MMMM" : "MMMM yyyy"), short: say(m, "MMM"))
        case "year": let y = year - back; return StatSpan(from: String(format: "%04d-01-01", y), to: String(format: "%04d-12-31", y), name: back == 0 ? "This year" : back == 1 ? "Last year" : String(y), short: String(y))
        default: return StatSpan(from: "0000-00-00", to: "9999-99-99", name: "All time", short: "")
        }
    }
    static func bars(_ span: String) -> Int { span == "day" ? 14 : span == "year" ? 5 : 12 }

    static func say(_ s: Stat, _ v: Double) -> String { switch s.kind { case "bytes": return v < 1 ? "0 bytes" : Fmt.bytes(Int64(v)); case "time": return time(v); case "bpm": return v < 1 ? "None yet" : "\(Int(v.rounded())) bpm"; default: return Int(v).formatted() } }
    static func time(_ s: Double) -> String {
        if s < 1 { return "0 min" }; if s < 60 { return "\(Int(s.rounded())) sec" }; let m = Int((s / 60).rounded()); if m < 60 { return "\(m) min" }
        return m % 60 == 0 || m >= 6000 ? "\((m / 60).formatted()) hr" : "\(m / 60) hr \(m % 60) min"
    }
    /// The one thing worth saying about it.
    func headline(_ p: StatSpan) -> String {
        let word = ["Today", "Yesterday", "This ", "Last "].contains { p.name.hasPrefix($0) }
        let when = word ? p.name.lowercased() : p.name == "All time" ? "so far" : p.name.contains(" to ") ? "from " + p.name : (p.from == p.to ? "on " : "in ") + p.name
        func v(_ id: String) -> Double { sum(Self.named(id), p) }
        if v("space.deleted") >= 1_000_000 { return "\(Fmt.bytes(Int64(v("space.deleted")))) deleted \(when)." }
        for (id, one, many) in [("ai.sent", "notification from your AI", "notifications from your AI"), ("files.copied", "file copied", "files copied"), ("apps.quit", "app quit", "apps quit"), ("clips", "copy kept", "copies kept")] { let n = Int(v(id)); if n > 0 { return "\(n.formatted()) \(n == 1 ? one : many) \(when)." } }
        return v("apps.time") >= 60 ? "\(Self.time(v("apps.time"))) of screen time \(when)." : "Nothing to count \(when) yet."
    }

    /// "Quit" says enough under Apps, and not above a chart.
    static func title(_ s: Stat) -> String { ["apps.quit": "Apps quit", "apps.forced": "Apps force quit", "apps.gone": "Apps uninstalled", "files.copied": "Files copied", "files.moved": "Files moved", "files.renamed": "Files renamed", "files.made": "Files converted", "phone.time": "Time a phone was connected"][s.id] ?? s.name }
    /// How far back there's anything.
    func furthest(_ span: String, _ now: Date) -> Int {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let days = f.date(from: first).map { max(0, Int(now.timeIntervalSince($0) / 86400)) } ?? 0
        var b = ["day": days + 1, "week": days / 7 + 2, "month": days / 28 + 2, "year": days / 365 + 2][span] ?? 0
        while b > 0, Self.period(span, b, now).to < first { b -= 1 }
        return b
    }
    /// The bars on the chart around one period, oldest first. It turns a whole page at a time, so they don't slide about.
    static func page(_ span: String, _ back: Int) -> [Int] { let n = bars(span), end = back - back % n; return (0..<n).map { end + n - 1 - $0 } }

    // MARK: For the phone

    /// Everything one page shows, ready to draw. The PC sends the same.
    func wire(_ span: String, _ back: Int, _ now: Date) -> [String: Any] {
        let span = ["day", "week", "month", "year", "all"].contains(span) ? span : "week", all = span == "all", most = furthest(span, now), back = min(max(back, 0), most)
        let p = Self.period(span, back, now), was = Self.period(span, back + 1, now), at = all ? [] : Self.page(span, back), bars = at.map { Self.period(span, $0, now) }
        var d: [String: Any] = ["span": span, "back": back, "name": p.name, "headline": headline(p), "began": began, "more": !all && back < most, "labels": bars.map(\.short), "names": bars.map(\.name), "at": at]
        d["groups"] = Self.groups.map { g -> [String: Any] in
            ["title": g, "rows": Self.all.filter { $0.group == g }.map { s -> [String: Any] in
                let v = sum(s, p), before = all ? 0 : sum(s, was), l = bars.map { sum(s, $0) }
                return ["id": s.id, "name": s.name, "title": Self.title(s), "value": Self.say(s, v), "some": v > 0, "was": before > 0 ? "\(was.name): \(Self.say(s, before))" : "", "bars": l, "says": l.map { Self.say(s, $0) }, "most": Self.say(s, l.max() ?? 0)]
            }]
        }
        return d
    }

    // MARK: Pictures

    /// Made up, for the website's pictures.
    static func sample(_ now: Date) -> Tally {
        let t = Tally(nil, now: now.addingTimeInterval(-400 * 86400)); var seed: UInt64 = 7
        func r() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40) / Double(1 << 24) }
        for i in stride(from: 400, through: 0, by: -1) {
            let d = now.addingTimeInterval(Double(-i) * 86400), k = day(d), end = cal.isDateInWeekend(d), busy = end ? 0.5 : 1.0
            func a(_ id: String, _ most: Double) { t.add(id, (r() * most * busy).rounded(.down), at: d) }
            if r() > 0.33 || i == 0 { a("space.deleted", 6e9); a("space.files", 60); t.atLeast("space.biggest", 1e9 + r() * 2e9, k) }; if r() < 0.17 { a("space.copies", 30); a("space.emptied", 9e9) }
            a("apps.quit", 9); if r() < 0.2 { a("apps.forced", 3) }; if r() < 0.05 { t.add("apps.gone", at: d) }; t.add("apps.time", (3 + r() * 5) * 3600 * busy, at: d)
            for (id, n) in [("files.copied", 40.0), ("files.moved", 25), ("files.renamed", 12), ("files.tidied", 14), ("files.made", 5), ("pdf.saved", 3), ("clips", 60), ("ai.sent", 22), ("ai.yes", 14), ("ai.no", 3), ("ai.other", 4), ("guard.stopped", 3), ("ai.used", 18), ("phone.time", 5400), ("desk.n", 4), ("desk.time", 2400), ("phone.in", 5), ("phone.out", 9), ("alerts", 2)] { a(id, n) }
            t.add("ai.secs", 200 + r() * 300, at: d); t.add("ai.n", 10, at: d); t.add("heart.sum", (66 + r() * 14) * 600, at: d); t.add("heart.n", 600, at: d); t.add("up.time", 36000 * busy, at: d); if r() < 0.11 { t.add("crashes", at: d) }
        }
        return t
    }
}
