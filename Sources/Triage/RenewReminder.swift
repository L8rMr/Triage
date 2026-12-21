import Foundation

/// A heads-up before a key's 12 months of updates run out: at 30, 7 and 1 days left, one reminder each (a
/// notification, and a card on Home until it's closed). Each fires once per key and expiry date, so renewing (a new
/// key with a later date) starts fresh. Same rules as Windows (Windows/Triage.Core/Core/RenewReminder.cs).
/// Foundation only, so `--renew-check` (and CI on Linux) can test it on its own.
enum RenewReminder {
    static let thresholds = [30, 7, 1]
    static let renewBase = "https://triage.fyi/renew/"

    private static var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

    /// Whole days from today (UTC) to the last day of updates. 0 or less: they've run out.
    static func daysLeft(_ until: Date, now: Date) -> Int {
        utc.dateComponents([.day], from: utc.startOfDay(for: now), to: utc.startOfDay(for: until)).day ?? 0
    }

    /// The reminder due with this many days left: the tightest threshold reached (1, else 7, else 30), or nil.
    /// Missing one (Triage was closed at 30) never stacks up: at 5 days left only the 7-day one is due.
    static func threshold(_ daysLeft: Int) -> Int? {
        guard daysLeft > 0 else { return nil }
        return thresholds.sorted().first { daysLeft <= $0 }
    }

    /// Only keys that run out and cover this build: not Founder's Lifetime, not 14-day test keys, not ones already ended.
    static func applies(plan: String, licensed: Bool) -> Bool { licensed && plan != "lifetime" && plan != "test" && plan != "beta" }

    /// What "once" is counted by: this key, this expiry date, this threshold.
    static func tag(id: String, until: Date, _ t: Int) -> String {
        let d = utc.dateComponents([.year, .month, .day], from: until)
        func two(_ n: Int?) -> String { let v = n ?? 0; return v < 10 ? "0\(v)" : "\(v)" }
        return "\(id):\(d.year ?? 0)-\(two(d.month))-\(two(d.day)):\(t)"
    }

    /// The threshold to notify about now, or nil. `fired` holds the tags already notified.
    static func due(plan: String, id: String, until: Date, licensed: Bool, now: Date, fired: Set<String>) -> Int? {
        guard applies(plan: plan, licensed: licensed), utc.component(.year, from: until) < 2200, let t = threshold(daysLeft(until, now: now)) else { return nil }
        return fired.contains(tag(id: id, until: until, t)) ? nil : t
    }

    /// The Home card to show, or nil: the current threshold, until it's closed. Same rule, its own list.
    static func banner(plan: String, id: String, until: Date, licensed: Bool, now: Date, dismissed: Set<String>) -> Int? {
        due(plan: plan, id: id, until: until, licensed: licensed, now: now, fired: dismissed)
    }

    static func when(_ daysLeft: Int) -> String { daysLeft == 1 ? "tomorrow" : "in \(daysLeft) days" }
    static func title(_ daysLeft: Int) -> String { "Your Triage updates run out \(when(daysLeft))" }
    /// What renewing does. A Store copy can't stay on an older version, so it says what happens instead.
    static func detail(store: Bool = false) -> String {
        "Write to hello@triage.fyi for a free updates-forever key" +
            (store ? ". After that, new updates will switch this computer to Free until you renew." : " — your current version keeps working either way.")
    }
    static func message(_ daysLeft: Int, store: Bool = false) -> String { "\(title(daysLeft)). \(detail(store: store))" }

    /// The start of a key and nothing more ("TRIAGE-ABCDEFGH"), for the renew page to recognize. Never the whole key.
    static func keyPrefix(_ key: String?) -> String? {
        guard let key else { return nil }
        var s = String(key.uppercased().unicodeScalars.filter { (65...90).contains($0.value) || (48...57).contains($0.value) }.map(Character.init))
        if s.hasPrefix("TRIAGE") { s.removeFirst(6) }
        return s.count >= 8 ? "TRIAGE-" + String(s.prefix(8)) : nil
    }

    /// The one renew link (reminders and every Renew button): the whole key rides after the #, which browsers never send
    /// to a server, so triage.fyi/renew/ can hand it to the checkout (a renewal is only ever for a key you already have).
    static func renewLink(_ key: String?) -> URL {
        let k = (key ?? "").uppercased().unicodeScalars.filter { (65...90).contains($0.value) || (48...57).contains($0.value) || $0 == "-" }.map { String($0) }.joined()
        return URL(string: k.count >= 16 ? renewBase + "#" + k : renewBase)!
    }

    /// `--renew-check`: the threshold rules (CI). 0 when every check passes.
    static func selfCheck() -> Int32 {
        var failures: Int32 = 0
        func check(_ ok: Bool, _ what: String) { print("renew: \(what) \(ok ? "ok" : "FAIL")"); if !ok { failures += 1 } }
        let now = ISO8601DateFormatter().date(from: "2027-03-01T15:00:00Z")!
        let today = utc.startOfDay(for: now)
        func until(_ days: Int) -> Date { today.addingTimeInterval(Double(days) * 86400) }
        let id = "00aa11bb22cc33dd"
        func due(_ days: Int, plan: String = "pro", licensed: Bool = true, fired: Set<String> = []) -> Int? {
            RenewReminder.due(plan: plan, id: id, until: until(days), licensed: licensed, now: now, fired: fired)
        }
        check(due(31) == nil, "31 days: nothing yet")
        check(due(30) == 30, "30 days: the 30-day one")
        check(due(8) == 30, "8 days: still the 30-day one")
        check(due(7) == 7, "7 days: the 7-day one")
        check(due(2) == 7, "2 days: still the 7-day one")
        check(due(1) == 1, "1 day: the last one")
        check(due(0) == nil && due(-5) == nil, "0 days: nothing (updates have run out)")
        let fired: Set<String> = [tag(id: id, until: until(7), 7)]
        check(due(7, fired: fired) == nil, "the 7-day one fires once")
        check(RenewReminder.due(plan: "pro", id: id, until: until(7), licensed: true, now: now.addingTimeInterval(2 * 86400), fired: fired) == nil,
              "and not again two days later")
        check(RenewReminder.due(plan: "pro", id: id, until: until(7), licensed: true, now: now.addingTimeInterval(6 * 86400), fired: fired) == 1,
              "the 1-day one still comes")
        check(banner(plan: "pro", id: id, until: until(7), licensed: true, now: now, dismissed: []) == 7, "Home card shows")
        check(banner(plan: "pro", id: id, until: until(7), licensed: true, now: now, dismissed: fired) == nil, "a closed card stays closed")
        check(due(372, fired: fired) == nil, "renewed mid-window: nothing (a year left)")
        check(tag(id: id, until: until(372), 7) != tag(id: id, until: until(7), 7), "a renewed key counts its reminders afresh")
        check(due(7, plan: "lifetime") == nil && due(7, plan: "test") == nil, "Lifetime and test keys: never")
        check(due(7, licensed: false) == nil, "ended, free or trial: never")
        check(daysLeft(until(1), now: today.addingTimeInterval(60)) == 1 && daysLeft(until(7), now: today.addingTimeInterval(86000)) == 7, "counts whole days")
        let key = "TRIAGE-ABCDEFGH-IJKLMNOP-QRSTUVWX"
        check(keyPrefix(key) == "TRIAGE-ABCDEFGH" && keyPrefix("abcdefghijkl") == "TRIAGE-ABCDEFGH", "key prefix: the first 8 only")
        check(renewLink(key).absoluteString == "https://triage.fyi/renew/#TRIAGE-ABCDEFGH-IJKLMNOP-QRSTUVWX" && renewLink(key).query == nil,
              "renew link: the whole key, after the # only")
        check(renewLink(" triage-abcdefgh-ijklmnop-qrstuvwx\n").absoluteString == "https://triage.fyi/renew/#TRIAGE-ABCDEFGH-IJKLMNOP-QRSTUVWX", "tidied up")
        check(renewLink(nil).absoluteString == renewBase, "renew link without a key")
        check(message(7).contains("in 7 days") && message(7).contains("keeps working either way"), "desktop words")
        check(message(1, store: true).contains("tomorrow") && message(1, store: true).contains("switch this computer to Free"), "Store words")
        print(failures == 0 ? "renew: all good" : "renew: \(failures) failed")
        return failures
    }
}
