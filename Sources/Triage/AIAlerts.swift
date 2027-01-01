import Foundation
import AppKit
import Darwin
import CoreGraphics

// MARK: - "Your AI needs you"
//
// An AI agent (Claude Code, ChatGPT, Cursor, any script) runs `triage notify "Waiting at a sign-in"` when it needs a
// person. The command hands the message to this app over a Unix socket only this user can open, and the app sends it to
// the paired iPhone: over the encrypted link when the phone app is open, otherwise as a tiny iCloud record the phone is
// subscribed to, so Apple's own push wakes it. No server of ours anywhere.

struct AIAlert {
    let id: String
    let title: String
    let message: String
    let from: String?
    var ask: Ask? = nil

    var body: [String: Any] {
        var b: [String: Any] = ["id": id, "title": title, "message": message, "computer": Host.current().localizedName ?? "Mac",
         "macID": RemoteServer.macID, "os": "mac", "at": Date().timeIntervalSince1970]
        // the whole question goes along where it can: to a phone on the link (Full control only), and through the push when
        // it's small enough. Otherwise the phone asks for it (aiAsks) when it's opened.
        if let ask, let d = try? JSONSerialization.data(withJSONObject: ask.wire), d.count < 1500 { b["ask"] = ask.wire }
        return b
    }
}

/// Receipts from the phone app ("alertSeen"): proof an alert handed over the link was really shown.
final class AlertReceipts {
    static let shared = AlertReceipts()
    private var waiting: [String: (Bool) -> Void] = [:]      // on main

    func wait(for id: String, seconds: Double, _ done: @escaping (Bool) -> Void) {
        waiting[id] = done
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.waiting.removeValue(forKey: id)?(false) }
    }

    func seen(_ id: String) {
        DispatchQueue.main.async { self.waiting.removeValue(forKey: id)?(true) }
    }
}

final class AIAlerts: ObservableObject {
    static let shared = AIAlerts()

    /// What happened to the last alert, for Settings.
    @Published private(set) var last: String?
    @Published private(set) var installedAt: String? = AIAlerts.findInstalled()

    static var socketPath: String { Shell.supportDir.appendingPathComponent("ai.sock").path }

    private let q = DispatchQueue(label: "triage.ai-alerts")
    private var fd: Int32 = -1
    private var source: DispatchSourceRead?
    private var recent: [(Date, String)] = []        // for the flood guard
    private var sweeper: Timer?

    private init() {}

    func start() {
        let asks = Asks.shared
        asks.on = { AIPrefs.answer && Pro.isUnlocked && RemoteServer.shared.canControl }
        asks.tell = { self.tellPhones($0) }
        asks.gone = { self.settled($0) }
        asks.show = { a in DispatchQueue.main.async { ConnectorHUD.shared.add(a) } }
        asks.hide = { id in DispatchQueue.main.async { ConnectorHUD.shared.drop(id) } }
        asks.missed = { if AIPrefs.answer { self.later.add($0, now: Date().timeIntervalSince1970, machine: "Mac") } }
        asks.plain = { e in if Pro.isUnlocked { self.alert(e.message, e.title, e.from) { _ in } } }
        SignInWatch.shared.start()
        laterTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.sendLater() }
        q.async { self.listen(); self.watchDrops() }
        autoInstall()
        sweep()
        sweeper = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            self?.sweep()
            self?.releaseHeld()
            AIConnect.shared.askIfNeeded()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { AIConnect.shared.upgrade(); AIAlerts.shared.releaseHeld() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { AIConnect.shared.askIfNeeded() }
    }

    // MARK: You'd only just left

    private let later = AskLater()
    private var laterTimer: Timer?
    private func sendLater() {
        guard later.count > 0 else { return }
        let asks = Asks.shared
        for e in later.due(now: Date().timeIntervalSince1970, idle: asks.idle(), away: asks.awaySeconds(), holding: { asks.holding($0, $1) }) { asks.plain(e) }
    }

    private func alert(_ msg: String, _ title: String, _ from: String?, answer: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async {
            self.send(AIAlert(id: "alert-" + UUID().uuidString, title: title, message: Self.clip(msg, 240), from: from)) { r in
                let via = r["via"] as? String
                AIPrefs.noteLast(from, r["ok"] as? Bool == true ? (via == "held" ? "held for quiet hours" : "sent") : "not sent, " + ((r["error"] as? String) ?? "").lowercased())
                self.q.async { answer(r) }
            }
        }
    }

    /// The `triage` command is there from the first launch, no button to find. Once only: if the person removes it,
    /// it stays removed. A link left pointing at an old copy of the app (moved, or a second build) is refreshed.
    private func autoInstall() {
        let key = "ai.autoInstalled"
        if let p = installedAt, let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: p),
           dest != Bundle.main.executablePath, !FileManager.default.fileExists(atPath: dest) {
            _ = install(); return
        }
        if let p = installedAt, p.hasPrefix(NSHomeDirectory()) { Self.addToPath() }    // installs from before this was automatic
        guard installedAt == nil, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        _ = install()
    }

    // MARK: The local door (this user only)

    private func listen() {
        let path = Self.socketPath
        unlink(path)
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0 else { return }
        guard var addr = Self.address(path) else { close(s); return }
        let old = umask(0o177)                       // the socket file is born rw------- for this user only
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            Darwin.bind(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } == 0
        umask(old)
        guard ok, Darwin.listen(s, 8) == 0 else { close(s); return }
        chmod(path, 0o600)
        fd = s
        let src = DispatchSource.makeReadSource(fileDescriptor: s, queue: q)
        src.setEventHandler { [weak self] in self?.acceptOne() }
        src.resume()
        source = src
    }

    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (i, b) in bytes.enumerated() { buf[i] = b }
            buf[bytes.count] = 0
        }
        return addr
    }

    private func acceptOne() {
        let c = Darwin.accept(fd, nil, nil)
        guard c >= 0 else { return }
        // Only the person logged in here: the socket's file mode already says so; check the caller's user id too.
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(c, &uid, &gid) == 0, uid == getuid() else { close(c); return }
        var tv = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var nosig: Int32 = 1
        setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while data.count < 1_000_000 {      // a question to answer carries the whole command
            let n = read(c, &buf, buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
            if data.contains(0x0A) { break }
        }
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            Self.reply(c, ["ok": false, "error": "Triage didn't understand that"])
            return
        }
        if let k = o["connector"] as? [String: Any] {
            Thread.detachNewThread { Connector.shared.serve(c, k) }     // another AI app asking about this Mac
            return
        }
        if let g = o["guard"] as? [String: Any] {
            Thread.detachNewThread { AgentGuard.shared.serve(c, g) }    // an agent about to do something (Agent Guard)
            return
        }
        if let ask = Ask(o["ask"] as? [String: Any]) {
            Thread.detachNewThread { Asks.shared.serve(c, ask) }       // held open until the phone answers
            return
        }
        handle(o) { r in Self.reply(c, r) }
    }

    // MARK: Questions you can answer from the phone (Asks has the rules)

    private var asked: [Date] = []

    /// Not on main. Waits until the question is on its way.
    private func tellPhones(_ ask: Ask) -> Bool {
        if ask.kind == "reply" && !AIPrefs.reply { return false }
        if AIPrefs.quietNow() { return false }               // it waits at the computer; the usual alert is held till morning
        let ok = q.sync { () -> Bool in                       // an agent in a loop
            asked = asked.filter { Date().timeIntervalSince($0) < 600 }
            asked.append(Date())
            return asked.count <= 60
        }
        guard ok else { return false }
        let sem = DispatchSemaphore(value: 0); var sent = false
        DispatchQueue.main.async {
            self.send(AIAlert(id: ask.id, title: ask.title, message: ask.line, from: ask.from, ask: ask)) { r in sent = r["ok"] as? Bool == true; sem.signal() }
        }
        let done = sem.wait(timeout: .now() + 30) == .success && sent
        AIPrefs.noteLast(ask.from, done ? "asked your phone" : "couldn't ask your phone, so it's asking here")
        return done
    }

    /// Answered, or over: phones take it down, and it doesn't wait in iCloud.
    private func settled(_ id: String) {
        RemoteServer.shared.pushAlertGone(id)
        if CloudPresence.shared.canAlert { Task { await CloudPresence.shared.deleteAlerts([id]) } }
    }

    /// From Agent Guard: something changed what an agent may do.
    func guardAlert(_ title: String, _ words: String) {
        guard Pro.isUnlocked else { return }
        send(AIAlert(id: "alert-" + UUID().uuidString, title: Self.clip(title, 80), message: Self.clip(words, 240), from: "Agent Guard")) { _ in }
    }
    /// From the connector: the same rules as `triage notify`.
    func relay(_ o: [String: Any], answer: @escaping ([String: Any]) -> Void) { q.async { self.handle(o, answer: answer) } }

    /// On q. One request from `triage notify`, however it arrived (the socket, or the drop folder).
    private func handle(_ o: [String: Any], answer: @escaping ([String: Any]) -> Void) {
        let msg = Self.clip(o["message"] as? String ?? "", 240)
        let from = (o["from"] as? String).map { Self.clip($0, 40) }.flatMap { $0.isEmpty ? nil : $0 }
        let title = Self.clip((o["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "\(from ?? "Your AI") needs you", 80)
        guard !msg.isEmpty else { answer(["ok": false, "error": "Nothing to send: add a message"]); return }
        guard Pro.isUnlocked else { answer(["ok": false, "error": "AI alerts are part of the full version. Open Triage › Settings › Plan."]); return }
        // it's already on the phone as a question with buttons: Claude Code's own "needs your permission" would be a second buzz
        if o["auto"] as? Bool == true, let from, Asks.shared.holding(from) {
            answer(["ok": true, "via": "skipped", "note": "Already waiting for your answer"]); return
        }
        if o["auto"] as? Bool == true, let from, later.told(from, now: Date().timeIntervalSince1970, idle: Asks.shared.idle()) {
            answer(["ok": true, "via": "skipped", "note": "Your phone already heard"]); return
        }
        // A tool's own hook fires every time the agent stops for you. Only buzz the phone if you've stepped away.
        if o["auto"] as? Bool == true {
            let idle = Asks.shared.idle(), away = Asks.shared.awaySeconds()
            if away > 0, idle < away {
                later.add(from: from ?? "Your AI", title: title, message: msg, now: Date().timeIntervalSince1970)
                AIPrefs.noteLast(from, "skipped — you were at the Mac")
                answer(["ok": true, "via": "skipped", "note": "Not sent: you're at this Mac (used it \(Int(idle)) s ago). It goes to the phone if you leave without touching it."])
                return
            }
        }
        if let why = flooded(msg) { AIPrefs.noteLast(from, "not sent, " + why.lowercased()); answer(["ok": false, "error": why]); return }
        alert(msg, title, from, answer: answer)
    }

    /// Seconds since the last keyboard, mouse or trackpad input on this Mac.
    static func idleSeconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }

    // MARK: The drop folder (for agents in a sandbox)
    //
    // Some agents run commands in a sandbox that can't open the socket (Codex on a Mac does). They can still write to
    // this user's own temporary folder, so `triage notify` leaves the request there as a file and Triage picks it up
    // within a second. Only files owned by this user, in folders only this user can open, are read.

    static var dropDirs: [String] {
        let tmp = (ProcessInfo.processInfo.environment["TMPDIR"] ?? NSTemporaryDirectory())
        return [(tmp as NSString).appendingPathComponent("triage-alerts"), "/tmp/triage-alerts-\(getuid())"]
    }

    private var dropTimer: DispatchSourceTimer?

    private func watchDrops() {     // on q
        for d in Self.dropDirs {
            let old = umask(0o077)
            try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            umask(old)
        }
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now() + 1, repeating: 0.75)
        t.setEventHandler { [weak self] in self?.sweepDrops() }
        t.resume()
        dropTimer = t
    }

    static func privateDir(_ d: String) -> Bool {
        var st = stat()
        return lstat(d, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR && st.st_uid == getuid() && (st.st_mode & 0o077) == 0
    }

    private func sweepDrops() {     // on q
        let fm = FileManager.default
        for d in Self.dropDirs where Self.privateDir(d) {
            guard let names = try? fm.contentsOfDirectory(atPath: d) else { continue }
            for n in names where n.hasSuffix(".json") {
                let p = (d as NSString).appendingPathComponent(n)
                var st = stat()
                guard lstat(p, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_uid == getuid(), st.st_size < 16_384 else {
                    try? fm.removeItem(atPath: p); continue
                }
                let data = fm.contents(atPath: p)
                try? fm.removeItem(atPath: p)
                let reply = (d as NSString).appendingPathComponent(String(n.dropLast(5)) + ".reply")
                guard let data, let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    Self.writeReply(reply, ["ok": false, "error": "Triage didn't understand that"]); continue
                }
                handle(o) { r in Self.writeReply(reply, r) }
            }
            // replies nobody collected
            for n in names where n.hasSuffix(".reply") {
                let p = (d as NSString).appendingPathComponent(n)
                if let a = try? fm.attributesOfItem(atPath: p), let m = a[.modificationDate] as? Date, Date().timeIntervalSince(m) > 120 { try? fm.removeItem(atPath: p) }
            }
        }
    }

    private static func writeReply(_ path: String, _ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        FileManager.default.createFile(atPath: path, contents: d, attributes: [.posixPermissions: 0o600])
    }

    private static func reply(_ c: Int32, _ o: [String: Any]) {
        if var d = try? JSONSerialization.data(withJSONObject: o) {
            d.append(0x0A)
            _ = d.withUnsafeBytes { write(c, $0.baseAddress, d.count) }
        }
        close(c)
    }

    static func clip(_ s: String, _ n: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        return t.count > n ? String(t.prefix(n - 1)) + "…" : t
    }

    /// From SignInWatch. An agent that has just said it needs you has said it already.
    /// still: is it waiting now? Asked (on main) before each step, so a box you've just answered isn't news a minute later.
    func waiting(_ title: String, _ msg: String, still: @escaping () -> Bool, _ done: @escaping (Bool, String?) -> Void) {
        q.async {
            if self.recent.contains(where: { Date().timeIntervalSince($0.0) < 60 }) { done(true, nil); return }
            if self.flooded(msg) != nil { done(false, nil); return }
            DispatchQueue.main.async {
                // nobody needs to hear about a password box when quiet hours end
                if AIPrefs.quietNow() || !still() { done(true, nil); return }
                let id = "alert-" + UUID().uuidString
                self.send(AIAlert(id: id, title: title, message: Self.clip(msg, 240), from: nil), still: still) { r in done(r["ok"] as? Bool == true, r["via"] as? String == "gone" ? nil : id) }
            }
        }
    }

    /// An agent stuck in a loop shouldn't buzz the phone forever: the same message once a minute, and 20 in 10 minutes.
    private func flooded(_ msg: String) -> String? {     // on q
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0.0) < 600 }
        if recent.contains(where: { $0.1 == msg && now.timeIntervalSince($0.0) < 60 }) { return "Already sent that a moment ago" }
        if recent.count >= 20 { return "Too many alerts in 10 minutes: try again later" }
        recent.append((now, msg))
        return nil
    }

    // MARK: Delivery

    /// On main. Over the link to every phone that's open right now; otherwise through iCloud.
    func send(_ a: AIAlert, still: (() -> Bool)? = nil, done: @escaping ([String: Any]) -> Void) {
        deliver(a, still) { r in
            if r["ok"] as? Bool == true, !["held", "gone"].contains(r["via"] as? String), !a.title.hasPrefix("Test from Triage") { Tally.count("ai.sent") }
            done(r)
        }
    }
    private func deliver(_ a: AIAlert, _ still: (() -> Bool)?, done: @escaping ([String: Any]) -> Void) {
        // Quiet hours: Triage holds it and sends it when they end, whatever the agent was told.
        if AIPrefs.quietNow(), !a.title.hasPrefix("Test from Triage") {
            hold(a)
            let until = AIPrefs.hhmm(AIPrefs.quietEnd)
            noted("Held for quiet hours (until \(until)): \(a.message)")
            done(["ok": true, "via": "held", "note": "Held: it's your quiet hours. Triage sends it to your iPhone at \(until)."])
            return
        }
        // A link can look open while iOS has the phone app asleep in the background, so "handed over" isn't "seen".
        // The phone answers with a receipt; with none within a few seconds, the alert goes through iCloud as well.
        RemoteServer.shared.pushAlert(a.body) { n in
            guard n > 0 else { self.viaCloud(a, done: done); return }
            AlertReceipts.shared.wait(for: a.id, seconds: 4) { seen in
                if seen {
                    self.noted("Sent to your iPhone: \(a.message)")
                    RemoteServer.shared.record("AI alert", a.message)
                    done(["ok": true, "via": "link", "note": "Sent to your iPhone"])
                } else if still?() == false {
                    RemoteServer.shared.pushAlertGone(a.id); done(["ok": true, "via": "gone"])
                } else {
                    self.viaCloud(a, done: done)
                }
            }
        }
    }

    /// On main. Phones without iCloud (Android) get a push through the Triage relay and the alert kept for their next
    /// connection; iPhones get the iCloud record as before. Sent if either way took it.
    private func viaCloud(_ a: AIAlert, done: @escaping ([String: Any]) -> Void) {
        let cloud = CloudPresence.shared.canAlert
        Task {
            let r = await Relay.shared.deliver(a.body)      // nothing to do without phones on the relay
            if r.pushed > 0 || r.kept > 0 {
                await MainActor.run {
                    self.noted(r.pushed > 0 ? "Sent to your phone through Triage push: \(a.message)" : "Kept for your phone until it connects: \(a.message)")
                    RemoteServer.shared.record("AI alert", a.message + (r.pushed > 0 ? " (push)" : " (kept for your phone)"))
                }
            }
            guard cloud else {
                if r.pushed > 0 || r.kept > 0 {
                    done(["ok": true, "via": r.pushed > 0 ? "push" : "kept",
                          "note": r.pushed > 0 ? "Sent to your phone" : "Your phone gets it as soon as it connects"])
                    return
                }
                let why = CloudPresence.entitled ? "No iPhone is connected and iCloud isn't available on this Mac"
                    : "No iPhone is connected, and this build of Triage isn't signed for iCloud"
                await MainActor.run { self.noted("Not sent: \(why)") }
                done(["ok": false, "error": why])
                return
            }
            do {
                try await CloudPresence.shared.postAlert(id: a.id, title: a.title, message: a.message)
                self.remember(a.id)
                await MainActor.run {
                    self.noted("Sent through iCloud: \(a.message)")
                    RemoteServer.shared.record("AI alert", a.message + " (through iCloud)")
                }
                done(["ok": true, "via": "icloud", "note": "Sent to your iPhone through iCloud"])
            } catch {
                let why = "iCloud didn't take it: \(error.localizedDescription)"
                await MainActor.run { self.noted("Not sent: \(why)") }
                if r.pushed > 0 || r.kept > 0 { done(["ok": true, "via": "push", "note": "Sent to your phone (iCloud didn't take it)"]) }
                else { done(["ok": false, "error": why]) }
            }
        }
    }

    // MARK: Quiet hours: held alerts, kept across restarts, sent when quiet hours end

    private static let heldKey = "ai.held"

    private func hold(_ a: AIAlert) {
        var list = UserDefaults.standard.array(forKey: Self.heldKey) as? [[String: String]] ?? []
        list.append(["title": a.title, "message": a.message, "from": a.from ?? ""])
        UserDefaults.standard.set(Array(list.suffix(20)), forKey: Self.heldKey)
    }

    /// On main. Called every couple of minutes and at start.
    func releaseHeld() {
        guard !AIPrefs.quietNow() else { return }
        let list = UserDefaults.standard.array(forKey: Self.heldKey) as? [[String: String]] ?? []
        guard !list.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: Self.heldKey)
        for h in list {
            send(AIAlert(id: "alert-" + UUID().uuidString, title: h["title"] ?? "Your AI needs you",
                         message: "(held during quiet hours) " + (h["message"] ?? ""), from: h["from"].flatMap { $0.isEmpty ? nil : $0 })) { _ in }
        }
    }

    /// On main. One of your own alerts (Watch.swift): to every phone, every way there is, not just the first that works. Each
    /// way takes it once; the id is the same on all of them, so a phone reached twice shows it once. `done` false: some way
    /// is still to go (no internet, or quiet hours), and Watch tries again in a minute.
    func sendEverywhere(_ post: WatchPost, done: @escaping (WatchPost, Bool) -> Void) {
        if AIPrefs.quietNow(), !post.id.hasPrefix("watch-test-") { done(post, false); return }
        let when = Date(timeIntervalSince1970: post.at)
        let message = WatchWords.late(post.message, at: post.at, now: Date().timeIntervalSince1970, when: when)
        var body = AIAlert(id: post.id, title: post.title, message: message, from: nil).body
        body["at"] = post.at
        func rest(_ linked: Bool) {
            let cloud = CloudPresence.shared.canAlert
            Task {
                var p = post, ok = true
                p.link = linked
                if !p.push {
                    let r = await Relay.shared.deliverAll(body, keep: !p.kept)
                    if r.kept > 0 { p.kept = true }
                    if r.pushed > 0, r.left == 0 { p.push = true } else if r.left > 0 { ok = false }
                }
                if !p.cloud, cloud {
                    do { try await CloudPresence.shared.postAlert(id: p.id, title: p.title, message: message); p.cloud = true; self.remember(p.id) }
                    catch { ok = false }
                }
                let took = p.link || p.push || p.cloud || p.kept
                if took, !p.note { p.note = true; await MainActor.run { RemoteServer.shared.record("Alert", p.title) } }
                done(p, ok && took)
            }
        }
        if post.link { rest(true); return }
        RemoteServer.shared.pushAlert(body) { n in
            guard n > 0 else { rest(false); return }
            AlertReceipts.shared.wait(for: post.id, seconds: 4) { rest($0) }
        }
    }

    func sendTest() {
        send(AIAlert(id: "alert-" + UUID().uuidString, title: "Test from Triage", message: "This is what it looks like when your AI needs you.", from: nil)) { _ in }
    }

    private func noted(_ s: String) {
        DispatchQueue.main.async { self.last = "\(s) · \(Date().formatted(date: .omitted, time: .shortened))" }
    }

    // MARK: Tidying iCloud: alerts are deleted a few minutes after they were sent, read or not

    private static let sentKey = "ai.sentAlerts"
    private func remember(_ id: String) {
        var d = UserDefaults.standard.dictionary(forKey: Self.sentKey) as? [String: Double] ?? [:]
        d[id] = Date().timeIntervalSince1970
        UserDefaults.standard.set(d, forKey: Self.sentKey)
    }

    private func sweep() {
        let d = UserDefaults.standard.dictionary(forKey: Self.sentKey) as? [String: Double] ?? [:]
        let old = d.filter { Date().timeIntervalSince1970 - $0.value > 30 * 60 }.map(\.key)
        guard !old.isEmpty, CloudPresence.shared.canAlert else { return }
        Task {
            // The phone clears an alert when it lands; this catches the ones it never saw, so the words don't sit in
            // iCloud. One batch, after the phone's own 30-minute window, and the phone stays quiet for a clean-up.
            await CloudPresence.shared.deleteAlerts(old)
            var now = UserDefaults.standard.dictionary(forKey: Self.sentKey) as? [String: Double] ?? [:]
            old.forEach { now[$0] = nil }
            UserDefaults.standard.set(now, forKey: Self.sentKey)
        }
    }

    // MARK: The `triage` command

    /// Where the command can live without asking for an admin password: /usr/local/bin when it's yours to write
    /// (it's on every Mac's PATH), otherwise ~/.local/bin.
    static var linkDirs: [String] {
        ["/usr/local/bin", "/opt/homebrew/bin", NSHomeDirectory() + "/.local/bin"]
    }

    /// ~/.local/bin isn't on a Mac's PATH out of the box: add it for new Terminal windows with one marked line in
    /// ~/.zprofile (zsh, the Mac's shell), which Remove takes back out.
    static let pathMark = "# added by Triage: the triage command"
    static func addToPath() {
        let f = NSHomeDirectory() + "/.zprofile"
        var s = (try? String(contentsOfFile: f, encoding: .utf8)) ?? ""
        guard !s.contains(pathMark) else { return }
        if !s.isEmpty && !s.hasSuffix("\n") { s += "\n" }
        s += "export PATH=\"$HOME/.local/bin:$PATH\"  \(pathMark)\n"
        try? s.write(toFile: f, atomically: true, encoding: .utf8)
    }
    static func removeFromPath() {
        let f = NSHomeDirectory() + "/.zprofile"
        guard let s = try? String(contentsOfFile: f, encoding: .utf8), s.contains(pathMark) else { return }
        let out = s.components(separatedBy: "\n").filter { !$0.contains(pathMark) }.joined(separator: "\n")
        try? out.write(toFile: f, atomically: true, encoding: .utf8)
    }

    static func findInstalled() -> String? {
        let fm = FileManager.default
        for dir in linkDirs {
            let p = dir + "/triage"
            if let dest = try? fm.destinationOfSymbolicLink(atPath: p), dest.hasSuffix("/Contents/MacOS/Triage") || dest == Bundle.main.executablePath { return p }
        }
        return nil
    }

    /// The command to show and paste into hooks: the short name once it's installed, the full path otherwise.
    var command: String {
        if let p = installedAt { return p.hasPrefix(NSHomeDirectory()) ? p.replacingOccurrences(of: NSHomeDirectory(), with: "~") : "triage" }
        return "\"\(Bundle.main.executablePath ?? "/Applications/Triage.app/Contents/MacOS/Triage")\""
    }

    /// Hooks run without your shell's PATH: give them the full path.
    var hookCommand: String {
        if let p = installedAt { return p }
        return Bundle.main.executablePath ?? "/Applications/Triage.app/Contents/MacOS/Triage"
    }

    func install() -> String {
        let fm = FileManager.default
        guard let exe = Bundle.main.executablePath else { return "Couldn't find Triage's own program file" }
        for dir in Self.linkDirs {
            if !dir.hasPrefix(NSHomeDirectory()) && !fm.isWritableFile(atPath: dir) { continue }
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let p = dir + "/triage"
            if let attrs = try? fm.attributesOfItem(atPath: p) {
                // only ever replace our own link, never somebody else's `triage`
                guard attrs[.type] as? FileAttributeType == .typeSymbolicLink,
                      (try? fm.destinationOfSymbolicLink(atPath: p))?.hasSuffix("/MacOS/Triage") == true else { continue }
                try? fm.removeItem(atPath: p)
            }
            do {
                try fm.createSymbolicLink(atPath: p, withDestinationPath: exe)
                installedAt = p
                if dir.hasPrefix(NSHomeDirectory()) { Self.addToPath() }
                return dir.hasPrefix(NSHomeDirectory()) ? "Installed. Open a new Terminal window and type triage." : "Installed. Type triage in any Terminal window."
            } catch { continue }
        }
        return "Couldn't install the command. You can still use the full path shown below."
    }

    func uninstall() {
        if let p = installedAt { try? FileManager.default.removeItem(atPath: p) }
        Self.removeFromPath()
        installedAt = Self.findInstalled()
    }
}

// MARK: - The command line side (runs instead of the app when called as `triage notify …`)

enum TriageCLI {
    /// nil: not a command, start the app as usual.
    static func run(_ args: [String]) -> Int32? {
        guard args.count >= 2 else { return nil }
        switch args[1] {
        case "ask": return AskCLI.run(Array(args.dropFirst(2)))       // Claude Code's or Codex's own hook, waiting for the phone
        case "notify": return notify(Array(args.dropFirst(2)))
        case "guard": return GuardCLI.run(Array(args.dropFirst(2)))   // an agent about to do something (Agent Guard)
        case "mcp": return ConnectorCLI.run(Array(args.dropFirst(2)))       // an AI app that uses Triage as a connector
        case "help", "--help", "-h": print(usage); return 0
        default:
            // Triage from a script: `triage overview`, `triage quit-app Safari` (ScriptCLI.swift)
            if let code = ScriptCLI.run(Array(args.dropFirst()), ask: { ConnectorCLI.ask($0) },
                                        out: { FileHandle.standardOutput.write(Data(($0 + "\n").utf8)) }, err: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }) { return code }
            // typed as a command (the link is called triage, the app Triage): a mistake, not a way to open the app
            if (args[0] as NSString).lastPathComponent == "triage", !args[1].hasPrefix("-") {
                FileHandle.standardError.write(Data("triage: there's no “\(args[1])”.\n\n\(usage)\n".utf8)); return 64
            }
            return nil          // -psn_…, --open-pdf and friends belong to the app
        }
    }

    static let usage = """
    triage notify "message" [--title "Title"] [--from "Claude Code"]
      Sends the message to your paired iPhone. Tapping it opens this Mac's screen in Triage.
      With no message, reads it from standard input (plain text, or a hook's JSON with a "message" field).
    triage tools
      Everything else a script can ask for or do, such as `triage overview --json` or `triage quit-app Safari`.
      Turn it on in Triage › Settings › AI, under Scripts.
    triage mcp [--as claude]
      The connector: run by an AI app, not by you. Set it up in Triage › Settings › AI.
    """

    private static func notify(_ a: [String]) -> Int32 {
        var title: String?, from: String?, words: [String] = [], auto = false
        var i = 0
        while i < a.count {
            switch a[i] {
            case "--title", "-t": i += 1; if i < a.count { title = a[i] }
            case "--from", "-f": i += 1; if i < a.count { from = a[i] }
            case "--auto": auto = true          // run by a tool's own hook, not by the model: only pings when you're away
            case "--help", "-h": print(usage); return 0
            default: words.append(a[i])
            }
            i += 1
        }
        // Codex runs its notify program with a JSON description of the turn as the last argument.
        if let last = words.last, last.hasPrefix("{"), let o = (try? JSONSerialization.jsonObject(with: Data(last.utf8))) as? [String: Any], o["type"] != nil {
            words.removeLast()
            if words.isEmpty {
                let said = AIAlerts.clip((o["last-assistant-message"] as? String) ?? "", 140)
                words = [said.isEmpty ? "Finished its turn and is waiting for you" : "Waiting for you: " + said]
            }
        }
        var message = words.joined(separator: " ")
        if message.isEmpty || message == "-", isatty(0) == 0 {
            let input = FileHandle.standardInput.readDataToEndOfFile()
            if let o = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any] {
                message = o["message"] as? String ?? ""
                if title == nil, let t = o["title"] as? String, !t.isEmpty { title = t }
            } else {
                message = String(decoding: input, as: UTF8.self)
            }
        }
        message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { FileHandle.standardError.write(Data((usage + "\n").utf8)); return 64 }
        var req: [String: Any] = ["message": message]
        if auto { req["auto"] = true }
        if let title { req["title"] = title }
        if let from { req["from"] = from }

        var answer = ask(req)
        if answer == nil { answer = drop(req) }
        if answer == nil {
            // Triage isn't running: open it in the background, then wait for it to answer (or pick up the dropped file).
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-g", "-b", "com.alenlvovich.triage"]
            try? p.run(); p.waitUntilExit()
            for _ in 0..<30 where answer == nil {
                usleep(500_000)
                if let f = dropped {
                    let reply = String(f.dropLast(5)) + ".reply"
                    if let r = FileManager.default.contents(atPath: reply) {
                        try? FileManager.default.removeItem(atPath: reply)
                        answer = (try? JSONSerialization.jsonObject(with: r)) as? [String: Any] ?? ["ok": true, "note": "Sent"]
                    }
                } else {
                    answer = ask(req)
                }
            }
        }
        guard let o = answer else {
            if dropped != nil {
                // Left in the drop folder: Triage sends it the moment it's open.
                print("Queued: Triage will send it to your iPhone as soon as it's open on this Mac.")
                return 0
            }
            FileHandle.standardError.write(Data("triage: Triage isn't running. Open it and try again.\n".utf8))
            return 69
        }
        if o["ok"] as? Bool == true {
            print(o["note"] as? String ?? "Sent")
            return 0
        }
        FileHandle.standardError.write(Data("triage: \(o["error"] as? String ?? "Not sent")\n".utf8))
        return 75
    }

    /// The request file left in the drop folder when the socket couldn't be reached (nil if none could be written).
    private static var dropped: String?

    /// For sandboxed agents: write the request where Triage looks, then wait a few seconds for its answer.
    private static func drop(_ req: [String: Any]) -> [String: Any]? {
        guard let d = try? JSONSerialization.data(withJSONObject: req) else { return nil }
        let fm = FileManager.default
        let id = UUID().uuidString
        for dir in AIAlerts.dropDirs {
            let old = umask(0o077)
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            umask(old)
            guard AIAlerts.privateDir(dir) else { continue }
            let part = (dir as NSString).appendingPathComponent(id + ".part")
            let file = (dir as NSString).appendingPathComponent(id + ".json")
            guard fm.createFile(atPath: part, contents: d, attributes: [.posixPermissions: 0o600]),
                  rename(part, file) == 0 else { try? fm.removeItem(atPath: part); continue }
            dropped = file
            let reply = (dir as NSString).appendingPathComponent(id + ".reply")
            for _ in 0..<64 {                       // up to 16 s for Triage to pick it up and answer
                usleep(250_000)
                if let r = fm.contents(atPath: reply) {
                    try? fm.removeItem(atPath: reply)
                    return (try? JSONSerialization.jsonObject(with: r)) as? [String: Any] ?? ["ok": true, "note": "Sent"]
                }
            }
            return nil                              // still queued; Triage may be closed (the launch below may fail in a sandbox too)
        }
        return nil
    }

    /// One round trip over the app's socket. nil when nobody's listening.
    private static func ask(_ req: [String: Any]) -> [String: Any]? {
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0 else { return nil }
        defer { close(s) }
        guard var addr = AIAlerts.address(AIAlerts.socketPath) else { return nil }
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            Darwin.connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } == 0
        guard ok, var d = try? JSONSerialization.data(withJSONObject: req) else { return nil }
        var nosig: Int32 = 1
        setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: 20, tv_usec: 0)
        setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        d.append(0x0A)
        _ = d.withUnsafeBytes { write(s, $0.baseAddress, d.count) }
        var out = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = read(s, &buf, buf.count)
            if n <= 0 { break }
            out.append(buf, count: n)
        }
        return (try? JSONSerialization.jsonObject(with: out)) as? [String: Any] ?? ["ok": false, "error": "Triage didn't answer in time"]
    }
}
