import Foundation

/// `--tally-check`: Your Stats: counting, putting back, and days that add up to weeks, months, and years. Exit code = failures.
/// The PC's smoke test has the same cases (TallyTests.cs).
enum TallyCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0
        func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }
        func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 15) -> Date { Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
        let us = Locale(identifier: "en_US"), now = at(2026, 12, 30), s = Tally.named
        func p(_ k: String, _ b: Int) -> StatSpan { Tally.period(k, b, now, locale: us, monday: false) }
        func ago(_ n: Int) -> Date { Calendar(identifier: .gregorian).date(byAdding: .day, value: -n, to: now)! }
        ok(Set(Tally.all.map(\.id)).count == 32 && Tally.all.count == 32 && Set(Tally.all.map(\.group)) == Set(Tally.groups), "32 things to count, in 6 groups")
        ok(p("day", 0) == StatSpan(from: "2026-12-30", to: "2026-12-30", name: "Today", short: "30") && p("day", 1).name == "Yesterday" && p("day", 2).name == "Dec 28" && p("day", 400).name == "Nov 25, 2025", "days: " + p("day", 400).name)
        ok(p("week", 0).from == "2026-12-27" && p("week", 0).to == "2027-01-02" && p("week", 0).name == "This week" && p("week", 2).name == "Dec 13 to 19" && p("week", 4).name == "Nov 29 to Dec 5" && p("week", 52).name == "Dec 28, 2025 to Jan 3", "weeks, over a new year: " + p("week", 52).name)
        ok(Tally.period("week", 0, now, locale: us, monday: true).from == "2026-12-28", "a week starts on Monday where it does")
        ok(p("month", 0).to == "2026-12-31" && p("month", 10) == StatSpan(from: "2026-02-01", to: "2026-02-28", name: "February", short: "Feb") && p("month", 12).name == "December 2025", "months"); ok(p("year", 0).from == "2026-01-01" && p("year", 0).name == "This year" && p("year", 2).name == "2024", "years")
        let march = at(2026, 3, 31); ok(Tally.period("month", 1, march).from == "2026-02-01" && Set((0..<60).map { Tally.period("day", $0, march).from }).count == 60, "the end of March, and the clocks changing")

        let t = Tally(nil, now: now), q = s("apps.quit"); t.add("apps.quit", 2, at: now); t.add("apps.quit", 3, at: ago(1)); t.add("apps.quit", 5, at: ago(20)); t.add("apps.quit", 7, at: ago(200)); t.add("apps.quit", 11, at: ago(365))
        ok(t.sum(q, p("day", 0)) == 2 && t.sum(q, p("day", 1)) == 3 && t.sum(q, p("week", 0)) == 5 && t.sum(q, p("month", 0)) == 10 && t.sum(q, p("year", 0)) == 17 && t.sum(q, p("year", 1)) == 11 && t.sum(q, p("all", 0)) == 28, "days add up to weeks, months, years, and all of it")
        t.add("ai.secs", 10, at: now); t.add("ai.n", 1, at: now); t.add("ai.secs", 50, at: ago(1)); t.add("ai.n", 1, at: ago(1)); t.atLeast("space.biggest", 5, "2026-12-30"); t.atLeast("space.biggest", 9, "2026-12-29"); t.atLeast("space.biggest", 4, "2026-12-29"); t.add("x", .nan); t.add("space.deleted", -50, at: now)
        ok(t.sum(s("ai.secs"), p("week", 0)) == 30 && t.sum(s("space.biggest"), p("week", 0)) == 9 && t.sum(s("ai.secs"), p("year", 3)) == 0 && t.sum(s("space.deleted"), p("day", 0)) == 0, "an average, a record, and never below nothing")

        // the app's own way in, with real files in a folder of its own
        Tally.count("apps.quit"); ok(Tally.shared == nil, "nothing is counted until the app starts it")
        let fm = FileManager.default, den = fm.temporaryDirectory.appendingPathComponent("triage-tally-\(UUID().uuidString.prefix(8))"); try? fm.createDirectory(at: den.appendingPathComponent("b"), withIntermediateDirectories: true); defer { try? fm.removeItem(at: den); Tally.shared = nil }
        let a = Tally(nil), today = Tally.period("day", 0, Date()); Tally.shared = a; func v(_ id: String) -> Double { a.sum(s(id), today) }
        let one = den.appendingPathComponent("one.bin"), two = den.appendingPathComponent("two.bin"); try? Data(count: 300_000).write(to: one); try? Data(count: 90_000).write(to: two); let size = Double(FS.size(of: one)), other = Double(FS.size(of: two))
        let made = FileOps.transfer([one, two], to: den.appendingPathComponent("b"), move: false).done; ok(v("files.copied") == 2, "two files copied")
        let gone = FileOps.trash([one, two]); a.settle()
        if gone.count == 2 {
            ok(v("space.files") == 2 && v("space.deleted") == size + other && v("space.biggest") == size, "into the Trash: \(Int(v("space.deleted"))) bytes")
            FileOps.moveBack([gone[0]]); a.settle(); ok(v("space.files") == 1 && v("space.deleted") == other && fm.fileExists(atPath: one.path), "Undo takes back the same number")
            FileOps.moveBack([gone[1]]); a.settle(); _ = FileOps.trash(made.map(\.to), counted: false); a.settle(); ok(v("space.files") == 0 && v("space.deleted") == 0, "undoing a copy isn't deleting")
        } else { print("skip  no Trash here") }
        Tally.answered("allow", 12); Tally.answered("deny", 8); Tally.answered("choose", 99999); ok(v("ai.yes") == 1 && v("ai.no") == 1 && v("ai.other") == 1 && v("ai.secs") == 10, "answers, and how long they took")
        let file = den.appendingPathComponent("stats.json").path, k = Tally(file, now: now); k.add("apps.quit", 4, at: now); k.save(); let again = Tally(file); ok(k.fresh && !again.fresh && again.sum(q, p("day", 0)) == 4 && again.began == "2026-12-30", "remembered")
        try? "{broken".write(toFile: file, atomically: true, encoding: .utf8); ok(Tally(file).fresh && fm.fileExists(atPath: file + ".damaged"), "a damaged file is kept, not written over"); again.startOver(); ok(Tally(file).sum(q, p("all", 0)) == 0, "starting over")

        // the activity log
        let l = Tally(nil, now: now), n = now.timeIntervalSince1970
        for (what, d) in [("Connected", 0.0), ("Connected", 10), ("Disconnected", 60), ("Started remote desktop", 70), ("Picked up remote desktop on its new connection", 80), ("Ended remote desktop", 100), ("Disconnected", 600), ("Disconnected", 700), ("Sent ~/a.txt from the iPhone", 0), ("Opened ~/a.txt on the iPhone", 0), ("Opened Safari", 0)] { l.log("Phone", what, n + d) }
        ok(l.sum(s("phone.time"), p("day", 0)) == 600 && l.sum(s("desk.time"), p("day", 0)) == 30 && l.sum(s("desk.n"), p("day", 0)) == 1 && l.sum(s("phone.in"), p("day", 0)) == 1 && l.sum(s("phone.out"), p("day", 0)) == 1, "a phone's visit, once, over two connections")
        let o = Tally(nil, now: now); o.remember([("AI alert", "Done (push)", n - 90000), ("AI alert", "Done (through iCloud)", n - 89998), ("AI alert", "Next", n), ("Phone", "Sent ~/b from the iPhone (×3)", n), ("Phone", "Connected", n)]); o.log("Phone", "Disconnected", n + 50)
        ok(o.sum(s("ai.sent"), p("day", 0)) == 1 && o.sum(s("ai.sent"), p("day", 1)) == 1 && o.sum(s("phone.in"), p("day", 0)) == 3 && o.sum(s("phone.time"), p("day", 0)) == 0, "what the log still knew")
        func h(_ b: Double, _ d: Double) -> HealthSample { HealthSample(t: now.addingTimeInterval(d), bpm: b, cpu: 1, mem: 1, health: 90, top: nil) }
        for _ in 0..<2 { o.fill(health: [h(60, 0), h(80, 60)], screen: [("2026-12-30", 7200)], guarded: [(n, "stopped"), (n, "approved"), (n, "denied")], crashes: [now, ago(3)]) }
        ok(o.sum(s("heart.sum"), p("day", 0)) == 70 && o.sum(s("up.time"), p("day", 0)) == 120 && o.sum(s("apps.time"), p("day", 0)) == 7200 && o.sum(s("guard.stopped"), p("day", 0)) == 2 && o.sum(s("crashes"), p("month", 0)) == 2, "what the rest of Triage keeps, never twice")

        ok(Tally.time(0) == "0 min" && Tally.time(42) == "42 sec" && Tally.time(3599) == "1 hr" && Tally.time(5400) == "1 hr 30 min" && Tally.time(500 * 3600) == "500 hr", "times in words")
        let w = Tally(nil, now: now); ok(w.headline(p("day", 0)) == "Nothing to count today yet.", w.headline(p("day", 0))); w.add("apps.quit", 1, at: now); ok(w.headline(p("day", 0)) == "1 app quit today.", w.headline(p("day", 0))); w.add("space.deleted", 3e9, at: ago(17))
        ok(w.headline(p("week", 2)).hasSuffix("deleted from Dec 13 to 19.") && w.headline(p("day", 17)).hasSuffix("deleted on Dec 13.") && w.headline(p("month", 0)).hasSuffix("deleted this month.") && w.headline(p("all", 0)).hasSuffix("deleted so far."), w.headline(p("week", 2)))
        let m = Tally.sample(now); ok(Tally.all.allSatisfy { m.sum($0, p("year", 0)) > 0 }, "the made-up one has something for everything")
        let wi = m.wire("week", 1, now), gs = wi["groups"] as? [[String: Any]] ?? [], row = (gs.first?["rows"] as? [[String: Any]])?.first ?? [:], bars = row["bars"] as? [Double] ?? []
        ok(gs.count == 6 && gs.reduce(0) { $0 + (($1["rows"] as? [Any])?.count ?? 0) } == 32 && wi["name"] as? String == "Last week" && bars.count == 12 && bars[10] == m.sum(s("space.deleted"), Tally.period("week", 1, now)) && (wi["at"] as? [Int])?[10] == 1 && wi["more"] as? Bool == true && JSONSerialization.isValidJSONObject(wi), "what a phone is sent")
        ok(m.wire("all", 5, now)["more"] as? Bool == false && (m.wire("nonsense", -4, now)["back"] as? Int) == 0 && m.wire("week", 99999, now)["back"] as? Int == m.furthest("week", now) && Tally.page("day", 15).last == 14 && Tally.period("week", m.furthest("week", now), now).to >= m.first && Tally.period("week", m.furthest("week", now) + 1, now).to < m.first, "never past the first day, whatever it asks for")
        print(bad == 0 ? "all good" : "\(bad) bad"); return bad
    }
}
