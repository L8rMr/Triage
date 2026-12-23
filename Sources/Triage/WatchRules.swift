import Foundation

// MARK: - Alerts you pick yourself, the pure half
//
// What can be watched, when a reading is worth telling you about, and what the alert says. No clock, no settings, no
// machine in here, so the build tests every rule (`--watch-check`). Windows: Triage.Core/Core/WatchRules.cs, the same
// rules with the same tests: change both together.

/// One thing Triage can watch. `under`: tells you when it falls below the limit instead of when it goes over.
/// `slack`: how far back it has to come before it can tell you again. `smooth`: a short dip doesn't start the count over.
struct WatchKind {
    var id: String, title: String, what: String
    var limits: [Int], limit: Int, minutes: [Int], mins: Int
    var under = false, slack = 5.0, smooth = false

    static let all: [WatchKind] = [
        .init(id: "cpu", title: "The processor is busy", what: "Over", limits: [50, 60, 70, 80, 90, 95], limit: 90, minutes: [1, 2, 5, 10, 15, 30], mins: 5, smooth: true),
        .init(id: "mem", title: "Memory is full", what: "Over", limits: [70, 80, 85, 90, 95], limit: 90, minutes: [1, 2, 5, 10, 15, 30], mins: 5, smooth: true),
        .init(id: "hot", title: "It's running hot", what: "At", limits: [2, 3], limit: 2, minutes: [1, 2, 5, 10, 15, 30], mins: 2, slack: 1),
        .init(id: "heart", title: "The heart rate is high", what: "Over", limits: [100, 110, 120, 130, 140, 150, 160], limit: 120, minutes: [1, 2, 5, 10, 15, 30], mins: 5, slack: 10, smooth: true),
        .init(id: "disk", title: "Running out of space", what: "Under", limits: [2, 5, 10, 20, 50, 100, 200], limit: 10, minutes: [], mins: 0, under: true, slack: 2),
        .init(id: "battery", title: "The battery is low", what: "Under", limits: [5, 10, 15, 20, 30, 40, 50], limit: 20, minutes: [], mins: 0, under: true),
        .init(id: "net", title: "The internet is down", what: "", limits: [], limit: 1, minutes: [1, 2, 5, 10, 15, 30], mins: 2, slack: 1),
    ]
    static func of(_ id: String) -> WatchKind? { all.first { $0.id == id } }

    func limitText(_ v: Int) -> String {
        switch id { case "heart": return "\(v) bpm"; case "disk": return "\(v) GB"; case "hot": return v >= 3 ? "Very hot" : "Hot"; case "net": return ""; default: return "\(v)%" }
    }
    static func forText(_ m: Int) -> String { m == 1 ? "1 minute" : "\(m) minutes" }
    private var level: Bool { id == "hot" || id == "net" }
    func bad(_ v: Double, _ limit: Int) -> Bool { level ? v >= Double(limit) : under ? v < Double(limit) : v > Double(limit) }
    func fine(_ v: Double, _ limit: Int) -> Bool { level ? v <= Double(limit) - slack : under ? v >= Double(limit) + slack : v <= Double(limit) - slack }
}

/// How one rule is doing. `told`: it already told you about this stretch, and stays quiet until things have been fine again.
struct WatchState {
    var since: Double?, lastAt: Double?, eased: Double?
    var toldAt = 0.0, told = false

    static let again = 1800.0      // never twice within half an hour, however often it comes and goes
    static let asleep = 150.0      // no readings for this long: the Mac slept, so the count starts over
    static let ease = 20.0

    /// A reading (nil: it can't be read, or doesn't apply, like a battery while it's plugged in). True: tell them, now.
    mutating func step(_ now: Double, _ value: Double?, _ k: WatchKind, limit: Int, minutes: Int) -> Bool {
        let gap = lastAt.map { now - $0 } ?? 0
        lastAt = now
        if gap > Self.asleep || gap < 0 { since = nil; eased = nil }
        guard var x = value, x.isFinite else { since = nil; eased = nil; told = false; return false }
        if k.smooth { let e = eased.map { $0 + (x - $0) * (1 - exp(-max(gap, 0) / Self.ease)) } ?? x; eased = e; x = e }
        if k.fine(x, limit) { told = false }
        guard k.bad(x, limit) else { since = nil; return false }
        let from = since ?? now
        since = from
        if told || now - from < Double(minutes * 60) || (toldAt > 0 && now >= toldAt && now - toldAt < Self.again) { return false }
        told = true; toldAt = now
        return true
    }
}

/// The app behind it: its name, and how much it's using, already in words.
struct WatchBlame { var name: String, amount: String }

enum WatchWords {
    static func clock(_ t: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mm a"; return f.string(from: t) }

    static func alert(_ k: WatchKind, _ value: Double, limit: Int, minutes: Int, app: WatchBlame?, machine: String, minutesLeft: Int? = nil) -> (title: String, message: String) {
        let stretch = "for \(WatchKind.forText(minutes))"
        let most = app.map { "\($0.name) is using the most, \($0.amount)." } ?? "No single app stands out: it's spread across many."
        switch k.id {
        case "cpu": return ("Processor over \(limit)% \(stretch)", most)
        case "mem": return ("Memory over \(limit)% \(stretch)", most)
        case "heart": return ("Heart rate over \(limit) bpm \(stretch)", most)
        case "hot": return ("Running \(limit >= 3 ? "very hot" : "hot") \(stretch)", app.map { "\($0.name) is working it hardest, \($0.amount)." } ?? "Give it some air: check that nothing covers its vents.")
        case "disk":
            var s = String(format: value < 10 ? "%.1f" : "%.0f", value); if s.hasSuffix(".0") { s.removeLast(2) }
            return ("Only \(s) GB of space left", "Free Up Space can find things on this \(machine) that are safe to clear.")
        case "battery":
            let left = minutesLeft.flatMap { $0 > 0 && $0 < 1000 ? "About \(Self.left($0)) left, and it isn't plugged in." : nil }
            return ("Battery at \(Int(value.rounded(.down)))%", left ?? "It isn't plugged in.")
        default: return ("The internet has been down \(stretch)", "This \(machine) is still on, but nothing on the internet answers it.")
        }
    }

    static func left(_ m: Int) -> String {
        m < 60 ? "\(m) minute\(m == 1 ? "" : "s")" : m % 60 == 0 ? "\(m / 60) hour\(m == 60 ? "" : "s")" : "\(m / 60) hour\(m < 120 ? "" : "s") and \(m % 60) minute\(m % 60 == 1 ? "" : "s")"
    }

    static func back(_ seconds: Double, since: Date) -> (title: String, message: String) {
        ("The internet is back", "It was down for \(left(max(1, Int((seconds / 60).rounded())))), from \(clock(since)).")
    }

    /// An alert that couldn't leave the computer when it happened says when that was.
    static func late(_ message: String, at: Double, now: Double, when: Date) -> String { now - at < 180 ? message : "At \(clock(when)): \(message)" }
}

/// An alert that hasn't reached every phone yet, because the Mac had no way out. Each way out is tried until it works once.
struct WatchPost: Codable {
    var id: String, title: String, message: String, at: Double
    var link = false, push = false, cloud = false, kept = false, note = false      // which ways have taken it
    static let keep = 12 * 3600.0, most = 10

    /// What's still worth sending: nothing older than 12 hours, and the newest ten.
    static func fresh(_ l: [WatchPost], _ now: Double) -> [WatchPost] {
        Array(l.filter { now - $0.at < keep && $0.at <= now + 60 }.sorted { $0.at > $1.at }.prefix(most)).sorted { $0.at < $1.at }
    }
}

extension WatchState {
    /// The same cases as Windows' WatchTests.cs, then the page itself.
    static func selfCheck() -> Int32 {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { print("\(ok ? "ok  " : "FAIL") alerts: \(what)"); if !ok { bad += 1 } }
        func k(_ id: String) -> WatchKind { WatchKind.of(id)! }
        func feed(_ s: inout WatchState, _ k: WatchKind, _ limit: Int, _ mins: Int, _ t: inout Double, _ secs: Double, _ every: Double, _ v: (Double) -> Double?) -> [Double] {
            var told: [Double] = []; let from = t
            while t < from + secs { if s.step(t, v(t - from), k, limit: limit, minutes: mins) { told.append(t - from) }; t += every }
            return told
        }
        for every in [1.5, 5, 30] {
            var t = 1_000_000.0, s = WatchState()
            let a = feed(&s, k("cpu"), 90, 5, &t, 3600, every) { _ in 97 }
            check(a.count == 1 && (300...331).contains(a[0]), "busy for an hour, read every \(every) s: told once, at \(a.first ?? -1) s")
            check(feed(&s, k("cpu"), 90, 5, &t, 600, every) { _ in 10 }.isEmpty, "quiet while it's calm")
            let b = feed(&s, k("cpu"), 90, 5, &t, 1200, every) { _ in 97 }
            check(b.count == 1 && (295...400).contains(b[0]), "busy again after a calm stretch: told again")
        }
        do {
            var t = 1_000_000.0, s = WatchState()
            check(feed(&s, k("cpu"), 90, 5, &t, 290, 5) { _ in 100 }.isEmpty, "4 minutes 50 isn't 5")
            check(feed(&s, k("cpu"), 90, 5, &t, 200, 5) { _ in 5 }.isEmpty && s.since == nil, "calm in between starts the count over")
            s = .init(); t = 2_000_000
            check(feed(&s, k("cpu"), 90, 5, &t, 420, 1.5) { $0.truncatingRemainder(dividingBy: 60) < 1.5 ? 80 : 100 }.count == 1, "one lower reading a minute doesn't hide a busy processor")
            s = .init(); t = 3_000_000
            check(feed(&s, k("cpu"), 90, 5, &t, 3600, 5) { $0.truncatingRemainder(dividingBy: 120) < 60 ? 100 : 20 }.isEmpty, "a minute on, a minute off isn't 5 minutes over")
            s = .init(); t = 4_000_000
            _ = feed(&s, k("cpu"), 90, 1, &t, 70, 5) { _ in 100 }; _ = feed(&s, k("cpu"), 90, 1, &t, 120, 5) { _ in 0 }
            let again = feed(&s, k("cpu"), 90, 1, &t, 3600, 5) { $0.truncatingRemainder(dividingBy: 300) < 150 ? 100 : 0 }
            check((1...2).contains(again.count) && again[0] >= 1600, "coming and going: never twice in half an hour \(again)")
            s = .init(); t = 5_000_000
            _ = feed(&s, k("cpu"), 90, 5, &t, 200, 5) { _ in 100 }; t += 8 * 3600
            check(feed(&s, k("cpu"), 90, 5, &t, 200, 5) { _ in 100 }.isEmpty, "a night asleep doesn't count as busy")
            t -= 7200
            let first = feed(&s, k("cpu"), 90, 5, &t, 200, 5) { _ in 100 }, second = feed(&s, k("cpu"), 90, 5, &t, 200, 5) { _ in 100 }
            check(first.isEmpty && second.count == 1, "the clock going back only starts the count over")
        }
        do {
            var t = 1_000_000.0, s = WatchState()
            check(feed(&s, k("disk"), 10, 0, &t, 5, 5) { _ in 9.4 }.count == 1, "under 10 GB: told at once")
            check(feed(&s, k("disk"), 10, 0, &t, 86_400, 60) { _ in 9.1 }.isEmpty, "still under a day later: not again")
            _ = feed(&s, k("disk"), 10, 0, &t, 60, 5) { _ in 11 }; check(feed(&s, k("disk"), 10, 0, &t, 60, 5) { _ in 9.9 }.isEmpty, "hovering around 10 GB isn't news")
            _ = feed(&s, k("disk"), 10, 0, &t, 60, 5) { _ in 30 }; check(feed(&s, k("disk"), 10, 0, &t, 60, 5) { _ in 8 }.count == 1, "freed up, then full again: told again")
            var after = WatchState(); after.told = true; after.toldAt = t; t += 3600
            check(feed(&after, k("disk"), 10, 0, &t, 60, 5) { _ in 8 }.isEmpty, "restarting Triage doesn't repeat it")
            s = .init()
            let plugged = feed(&s, k("battery"), 20, 0, &t, 60, 5) { _ in nil }, low = feed(&s, k("battery"), 20, 0, &t, 60, 5) { _ in 19.6 }
            check(plugged.isEmpty && low.count == 1, "battery: only when it isn't plugged in")
            _ = feed(&s, k("battery"), 20, 0, &t, 7200, 5) { _ in nil }; check(feed(&s, k("battery"), 20, 0, &t, 60, 5) { _ in 12 }.count == 1, "charged a while, then low again: told again")
            s = .init()
            let warm = feed(&s, k("hot"), 2, 2, &t, 300, 5) { _ in 1 }, hot = feed(&s, k("hot"), 2, 2, &t, 300, 5) { _ in 3 }
            check(warm.isEmpty && hot.count == 1, "warm isn't hot, very hot is")
            s = .init()
            let down = feed(&s, k("net"), 1, 2, &t, 600, 30) { _ in 1 }, up = feed(&s, k("net"), 1, 2, &t, 60, 30) { _ in 0 }
            check(down.count == 1 && up.isEmpty && !s.told, "internet down for 2 minutes, then back")
            s = .init(); check(!s.step(1, .nan, k("cpu"), limit: 90, minutes: 0) && !s.step(2, .infinity, k("cpu"), limit: 90, minutes: 0), "nonsense readings say nothing")
        }
        for k in WatchKind.all {
            check((k.limits.isEmpty || k.limits.contains(k.limit)) && (k.minutes.isEmpty || k.minutes.contains(k.mins)), "\(k.id): starts on a choice it offers")
            let a = WatchWords.alert(k, Double(k.limit) + 1, limit: k.limit, minutes: k.mins, app: .init(name: "Google Chrome", amount: "62%"), machine: "Mac")
            check((1...80).contains(a.title.count) && (1...240).contains(a.message.count) && !a.message.contains("  "), "\(k.id): “\(a.title)” “\(a.message)”")
        }
        check(WatchWords.alert(k("cpu"), 95, limit: 90, minutes: 1, app: nil, machine: "Mac") == ("Processor over 90% for 1 minute", "No single app stands out: it's spread across many."), "one minute, no app")
        check(WatchWords.alert(k("battery"), 19.6, limit: 20, minutes: 0, app: nil, machine: "Mac", minutesLeft: 95) == ("Battery at 19%", "About 1 hour and 35 minutes left, and it isn't plugged in."), "battery time left")
        check(WatchWords.alert(k("disk"), 9.44, limit: 10, minutes: 0, app: nil, machine: "Mac").title == "Only 9.4 GB of space left", "disk")
        let at = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 15, minute: 2))!
        check(WatchWords.back(730, since: at) == ("The internet is back", "It was down for 12 minutes, from 3:02 PM."), "back again")
        check(WatchWords.late("x", at: 0, now: 60, when: at) == "x" && WatchWords.late("x", at: 0, now: 600, when: at) == "At 3:02 PM: x", "a late alert says when it happened")
        let l = (0..<15).map { WatchPost(id: "\($0)", title: "", message: "", at: 100_000 - Double($0) * 3600) }
        let f = WatchPost.fresh(l, 100_000)
        check(f.count == 10 && f.last?.id == "0" && WatchPost.fresh(l, 100_000 + 13 * 3600).isEmpty, "waiting alerts: the newest ten, nothing older than 12 hours")
        bad += Watch.selfCheck()
        return bad == 0 ? 0 : 1
    }
}
