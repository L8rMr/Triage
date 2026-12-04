import Foundation
import AppKit
import Darwin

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

    var body: [String: Any] {
        ["id": id, "title": title, "message": message, "computer": Host.current().localizedName ?? "Mac",
         "macID": RemoteServer.macID, "os": "mac", "at": Date().timeIntervalSince1970]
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
        q.async { self.listen() }
        autoInstall()
        sweep()
        sweeper = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            self?.sweep()
            AIConnect.shared.askIfNeeded()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { AIConnect.shared.askIfNeeded() }
    }

    /// The `triage` command is there from the first launch, no button to find. Once only: if the person removes it,
    /// it stays removed. A link left pointing at an old copy of the app (moved, or a second build) is refreshed.
    private func autoInstall() {
        let key = "ai.autoInstalled"
        if let p = installedAt, let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: p),
           dest != Bundle.main.executablePath, !FileManager.default.fileExists(atPath: dest) {
            _ = install(); return
        }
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
        while data.count < 16_384 {
            let n = read(c, &buf, buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
            if data.contains(0x0A) { break }
        }
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            Self.reply(c, ["ok": false, "error": "Triage didn't understand that"])
            return
        }
        let msg = Self.clip(o["message"] as? String ?? "", 240)
        let from = (o["from"] as? String).map { Self.clip($0, 40) }.flatMap { $0.isEmpty ? nil : $0 }
        let title = Self.clip((o["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "\(from ?? "Your AI") needs you", 80)
        guard !msg.isEmpty else { Self.reply(c, ["ok": false, "error": "Nothing to send: add a message"]); return }
        if let why = flooded(msg) { Self.reply(c, ["ok": false, "error": why]); return }
        DispatchQueue.main.async {
            self.send(AIAlert(id: "alert-" + UUID().uuidString, title: title, message: msg, from: from)) { r in
                self.q.async { Self.reply(c, r) }
            }
        }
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
    func send(_ a: AIAlert, done: @escaping ([String: Any]) -> Void) {
        RemoteServer.shared.pushAlert(a.body) { n in
            if n > 0 {
                self.noted("Sent to your iPhone: \(a.message)")
                RemoteServer.shared.record("AI alert", a.message)
                done(["ok": true, "via": "link", "note": "Sent to your iPhone"])
                return
            }
            guard CloudPresence.shared.canAlert else {
                let why = CloudPresence.entitled ? "No iPhone is connected and iCloud isn't available on this Mac"
                    : "No iPhone is connected, and this build of Triage isn't signed for iCloud"
                self.noted("Not sent: \(why)")
                done(["ok": false, "error": why])
                return
            }
            Task {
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
                    done(["ok": false, "error": why])
                }
            }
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
        let old = d.filter { Date().timeIntervalSince1970 - $0.value > 15 * 60 }.map(\.key)
        guard !old.isEmpty, CloudPresence.shared.canAlert else { return }
        Task {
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
        ["/usr/local/bin", NSHomeDirectory() + "/.local/bin"]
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
        if let p = installedAt { return p.hasPrefix("/usr/local/bin") ? "triage" : p.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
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
            if dir.hasPrefix("/usr/local") && !fm.isWritableFile(atPath: dir) { continue }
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
                return dir.hasPrefix("/usr/local") ? "Installed. Type triage in any Terminal window."
                    : "Installed at \(p.replacingOccurrences(of: NSHomeDirectory(), with: "~")). If Terminal says “command not found”, add ~/.local/bin to your PATH (below)."
            } catch { continue }
        }
        return "Couldn't install the command. You can still use the full path shown below."
    }

    func uninstall() {
        if let p = installedAt { try? FileManager.default.removeItem(atPath: p) }
        installedAt = Self.findInstalled()
    }
}

// MARK: - The command line side (runs instead of the app when called as `triage notify …`)

enum TriageCLI {
    /// nil: not a command, start the app as usual.
    static func run(_ args: [String]) -> Int32? {
        guard args.count >= 2 else { return nil }
        switch args[1] {
        case "notify": return notify(Array(args.dropFirst(2)))
        case "help", "--help", "-h": print(usage); return 0
        default: return nil          // -psn_…, --open-pdf and friends belong to the app
        }
    }

    static let usage = """
    triage notify "message" [--title "Title"] [--from "Claude Code"]
      Sends the message to your paired iPhone. Tapping it opens this Mac's screen in Triage.
      With no message, reads it from standard input (plain text, or a hook's JSON with a "message" field).
    """

    private static func notify(_ a: [String]) -> Int32 {
        var title: String?, from: String?, words: [String] = []
        var i = 0
        while i < a.count {
            switch a[i] {
            case "--title", "-t": i += 1; if i < a.count { title = a[i] }
            case "--from", "-f": i += 1; if i < a.count { from = a[i] }
            case "--help", "-h": print(usage); return 0
            default: words.append(a[i])
            }
            i += 1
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
        if let title { req["title"] = title }
        if let from { req["from"] = from }

        var answer = ask(req)
        if answer == nil {
            // Triage isn't running: open it in the background and try again for a few seconds.
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-g", "-b", "com.alenlvovich.triage"]
            try? p.run(); p.waitUntilExit()
            for _ in 0..<30 where answer == nil {
                usleep(500_000)
                answer = ask(req)
            }
        }
        guard let o = answer else {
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
