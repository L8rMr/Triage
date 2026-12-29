import Foundation

/// `--rewind-check`: Rewind: the words, the stretches people ask about, what Triage writes down, what macOS prints, and this Mac's
/// own. Exit code = failures. The PC's smoke test has the same cases (PastTests.cs).
enum RewindCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0; func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }
        func b(_ t: Double, _ kind: String, _ title: String, _ detail: String = "") -> Beat { Beat(t: t, kind: kind, title: title, detail: detail) }
        let fold = PastSay.fold([b(0, "app", "Chrome opened"), b(60, "app", "Slack opened"), b(120, "app", "Chrome opened"), b(300, "app", "Chrome opened"), b(5000, "app", "Chrome opened")])
        ok(fold.count == 3 && fold[0].detail == "3 times." && fold[1].detail.isEmpty && fold[2].detail.isEmpty, "the same thing over and over is one line")
        ok(PastSay.headline([]) == "Nothing much happened." && PastSay.headline([b(2, "crash", "Chrome crashed")]) == "Chrome crashed.", "nothing, and one thing")
        let head = PastSay.headline([b(1, "app", "Chrome opened"), b(2, "power", "The Mac woke up"), b(3, "change", "macOS 27.3 was installed"), b(4, "power", "The Mac went to sleep")]); ok(head == "The Mac woke up, macOS 27.3 was installed, then the Mac went to sleep.", head)
        ok(PastSay.headline([b(1, "crash", "nsattributedstringagent crashed"), b(2, "change", "Slack was installed")]) == "nsattributedstringagent crashed, then Slack was installed." && b(1, "crash", "nsattributedstringagent crashed").weight == 1 && b(1, "crash", "iTerm crashed").weight == 7 && b(1, "crash", "Google Chrome crashed").weight == 7, "a background helper that crashed is a small thing")
        ok(["XProtectPlistConfigData", "XProtectPayloads", "Gatekeeper Compatibility Data", "MRTConfigData"].allSatisfy { b(1, "change", "\($0) was installed").weight == 1 } && b(1, "change", "macOS 27.3 was installed").weight == 6, "so are macOS's own quiet updates")
        ok(PastSay.asks([b(1, "crash", "syspolicyd crashed")], Date(timeIntervalSince1970: 1_800_000_000)).allSatisfy { $0.id != "crash" }, "and isn't the last crash")
        let night = PastSay.headline(RewindDemo.beats.filter { $0.t < Calendar.current.startOfDay(for: Clock.now).timeIntervalSince1970 + 6 * 3600 }); ok(night == "Your phone got an alert, macOS 27.3 was installed, then the Mac restarted.", "down and up again is a restart: \(night)")
        ok(PastSay.headline([b(1, "power", "The Mac shut down"), b(30_000, "power", "The Mac started up")]) == "The Mac shut down, then the Mac started up.", "but not hours later")
        ok(PastSay.lasted(40) == "a minute" && PastSay.lasted(1500) == "25 minutes" && PastSay.lasted(3 * 3600) == "3 hours" && PastSay.lasted(3 * 86400) == "3 days", "how long")

        let cal = Calendar.current, now = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 30))!, n = now.timeIntervalSince1970
        let asks = PastSay.asks([b(n - 9 * 3600, "away", PastSay.left), b(n - 3600, "away", PastSay.back), b(n - 2 * 86400, "crash", "Chrome crashed")], now)
        ok(asks.map(\.id) == ["away", "night", "crash", "hour"] && asks[0].from == n - 9 * 3600 && cal.component(.hour, from: Date(timeIntervalSince1970: asks[1].from)) == 22 && cal.component(.hour, from: Date(timeIntervalSince1970: asks[1].to)) == 6, "what people ask about")
        let two = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 2))!; ok(Date(timeIntervalSince1970: PastSay.asks([], two)[0].to) == cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 6)), "at two in the morning, last night is the one before")

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("triage-past-\(UUID().uuidString.prefix(8))"), log = PastLog(file), t0 = 1_800_000_000.0
        func a(_ l: String...) -> [(id: String, name: String)] { l.map { (id: $0, name: $0) } }
        log.take(a("Chrome"), idle: 1, now: t0); log.take(a("Chrome", "Slack"), idle: 1, now: t0 + 5); log.take(a("Slack"), idle: 1, now: t0 + 10); log.take(a("Chrome", "Slack"), idle: 1, now: t0 + 15); log.take(a("Slack"), idle: 1, now: t0 + 20); log.take(a("Slack"), idle: 1, now: t0 + 25)
        ok(log.since(0).map(\.title) == ["Slack opened", "Chrome closed"], "opened and closed, and not when one reading missed it: \(log.since(0).map(\.title))")
        for i in stride(from: 30.0, through: 700, by: 5) { log.take(a("Slack"), idle: i - 25, now: t0 + i) }; log.take(a("Slack"), idle: 2, now: t0 + 705)
        let l = log.since(0); ok(l.first { $0.title == PastSay.left }.map { abs($0.t - (t0 + 25)) < 6 } == true && l.last?.title == PastSay.back && l.last?.detail == "After 11 minutes.", "stepped away, and came back: \(l.last?.detail ?? "")")
        log.take(a("Word"), idle: 1, now: t0 + 9000); ok(log.since(t0 + 8000).isEmpty, "after a sleep nothing is guessed"); ok(PastLog(file).since(0) == l, "kept"); log.forget(); ok(log.since(0).isEmpty, "and forgotten")
        func h(_ t: Double, _ bpm: Double, _ top: String?) -> HealthSample { HealthSample(t: Date(timeIntervalSince1970: t), bpm: bpm, cpu: 1, mem: 1, health: 90, top: top) }
        let busy = PastReader.busy([h(1, 70, "A"), h(2, 130, "Chrome"), h(3, 140, "B"), h(4, 80, "B"), h(5, 125, nil)]); ok(busy.map(\.t) == [2, 5] && busy[0].detail == "130 bpm. Chrome was using the most." && busy[1].detail == "125 bpm.", "each busy stretch once")
        ok(PastReader.phone(RemoteEvent(t: now, device: "Alex's iPhone", action: "Connected")).title == "Alex's iPhone connected" && PastReader.phone(RemoteEvent(t: now, device: "AI alert", action: "Done")).kind == "agent", "phones")

        // what macOS prints
        let pm = """
        Total Sleep/Wakes since boot at 2026-12-20 08:00:00 -0500 :12
        2026-12-28 22:40:05 -0500 Sleep               \tEntering Sleep state due to 'Idle Sleep':TCPKeepAlive=active Using AC (Charge:100%) 900 secs
        2026-12-28 22:55:05 -0500 DarkWake            \tDarkWake from Deep Idle [CDNP] : due to rtc/Maintenance Using AC (Charge:100%) 45 secs
        2026-12-28 22:55:50 -0500 Sleep               \tEntering Sleep state due to 'Maintenance Sleep':TCPKeepAlive=active Using AC (Charge:100%) 29000 secs
        2026-12-29 07:05:02 -0500 Assertions          \tPID 88(powerd) Created InternalPreventSleep "com.apple.powermanagement" 00:00:00
        2026-12-29 07:05:02 -0500 Wake                \tDarkWake to FullWake from Deep Idle [CDNVA] : due to HID Activity Using AC (Charge:100%)
        2026-12-29 08:00:00 -0500 Sleep               \tEntering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:90%) 60 secs
        2026-12-29 08:01:00 -0500 Wake                \tWake from Deep Idle [CDNVA] : due to SMC.OutboxNotEmpty smc.70070000 lid SMC.OutboxNotEmpty/UserActivity Assertion Using BATT (Charge:90%)
        """
        let p = PastReader.power(pm); ok(p.map(\.title) == ["The Mac went to sleep", "The Mac woke up", "The Mac went to sleep", "The Mac woke up"] && p.map(\.detail) == ["Nobody had used it for a while.", "Somebody used the keyboard, mouse, or trackpad.", "The lid was closed.", "The lid was opened."], "slept and woke, without the short wakes in the night: \(p.map { $0.title + " " + $0.detail })")
        ok(p.first?.t == 1_798_515_605, "when: \(p.first?.t ?? 0)"); ok(PastReader.power(pm, p[2].t - 1).count == 2 && PastReader.power("").isEmpty && PastReader.power("nonsense\n2026").isEmpty, "only the stretch asked for, nothing, and nonsense")
        let last = "alen       ttys002  192.168.1.9            Mon Dec 28 21:14 - 21:20  (00:06)\nalen       ttys001                         Mon Dec 28 10:12   still logged in\nalen       console                         Mon Dec 28 10:11   still logged in\nreboot    time                                Mon Dec 28 10:10\nshutdown  time                                Sun Dec 27 23:02\nsomebody   ttys009  10.0.0.4               Wed Dec 30 21:14 - 21:20  (00:06)\n\nwtmp begins Mon Dec  1 09:00:00 EST 2025"
        let s = PastReader.signIns(last, now); ok(s.map(\.title) == ["Somebody signed in from 192.168.1.9", "The Mac started up", "The Mac shut down", "Somebody signed in from 10.0.0.4"] && s[0].kind == "in" && s[0].detail == "As alen, with Remote Login.", "who came in, and starts: \(s.map(\.title))"); ok(s.count == 4 && s[0].t == cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 21, minute: 14))!.timeIntervalSince1970 && cal.component(.year, from: Date(timeIntervalSince1970: s[3].t)) == 2025, "no year in it: the last one that fits")
        let i = PastReader.installs([["date": now, "displayName": "macOS 27.3", "displayVersion": "27.3", "processName": "softwareupdated"], ["date": now, "displayName": "Slack", "displayVersion": "4.1", "processName": "appstoreagent"], ["displayName": "no date"]]); ok(i.map(\.title) == ["macOS 27.3 was installed", "Slack was installed"] && i.map(\.detail) == ["By Software Update.", "Version 4.1. From the App Store."], "installs: \(i.map(\.detail))")

        // this Mac's own
        let began = Date(), to = Date().timeIntervalSince1970, real = PastReader.read(to - 14 * 86_400, to, health: []); print("      \(real.count) in \(Int(Date().timeIntervalSince(began) * 1000)) ms: \(Dictionary(grouping: real, by: \.kind).map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", "))")
        let twice = Date(); _ = PastReader.read(to - 86_400, to, health: []); let ms = Int(Date().timeIntervalSince(twice) * 1000); ok(ms < 2500, "looking at another time is quick: \(ms) ms"); for c in real where c.kind == "crash" { print("      \(c.title): \(c.weight)") }
        ok(real.contains { $0.kind == "power" && $0.title == "The Mac started up" } || MacFacts.uptime > 13 * 86_400, "it started up at some point"); ok(zip(real, real.dropFirst()).allSatisfy { $0.t <= $1.t }, "in order"); print("      " + PastSay.headline(real))
        for l in Shell.run("/usr/bin/pmset", ["-g", "log"], timeout: 30).split(whereSeparator: \.isNewline).filter({ $0.contains(" Sleep ") || $0.contains(" Wake ") || $0.contains(" Start ") }).suffix(4) { print("      \(l.prefix(150))") }
        print(bad == 0 ? "all good" : "\(bad) bad"); return bad
    }
}
