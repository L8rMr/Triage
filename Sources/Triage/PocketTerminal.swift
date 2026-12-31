import Foundation
import CryptoKit
import Darwin

// MARK: - Pocket Terminal: this Mac's shell, on your phone
//
// Off until it's switched on here, for each phone by name, and only with Full control. The phone keeps a key its Secure
// Enclave won't use without Face ID (or its passcode), and this Mac checks a fresh signature from it every time the
// terminal is opened: a paired phone alone isn't enough. What's typed is never written down; that one was opened is.
//
// A terminal keeps running when the phone goes away, and the phone picks up where it left off.

/// Which phones may, and the key each one signs with.
enum TermAccess {
    struct Phone: Codable { var key: String?; var since: Double }
    private static let store = "terminal.phones"
    private static let lock = NSLock()

    static var all: [String: Phone] {
        get { (UserDefaults.standard.data(forKey: store)).flatMap { try? JSONDecoder().decode([String: Phone].self, from: $0) } ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: store) }
    }
    static func on(_ id: String?) -> Bool { lock.withLock { id.map { all[$0] != nil } ?? false } }
    static func waiting(_ id: String) -> Bool { lock.withLock { all[id].map { $0.key == nil } ?? false } }
    static func set(_ id: String, _ on: Bool) {
        lock.withLock { var a = all; a[id] = on ? Phone(key: nil, since: Date().timeIntervalSince1970) : nil; all = a }
        if !on { PocketTerminal.shared.end(phone: id) }
    }
    /// The first key after it was switched on here is the phone's; after that only that one counts.
    static func enroll(_ id: String, _ key: String) -> Bool {
        lock.withLock {
            var a = all
            guard var p = a[id] else { return false }
            if let k = p.key { return k == key }
            guard let d = Data(base64Encoded: key), (try? P256.Signing.PublicKey(x963Representation: d)) != nil else { return false }
            p.key = key; a[id] = p; all = a; return true
        }
    }
    static func says(_ phone: String, _ nonce: String) -> Data { Data("triage-terminal-v1|\(phone)|\(nonce)".utf8) }
    static func check(_ id: String, _ nonce: String, _ sig: String) -> Bool {
        guard let k = lock.withLock({ all[id]?.key }).flatMap({ Data(base64Encoded: $0) }), let key = try? P256.Signing.PublicKey(x963Representation: k),
              let s = Data(base64Encoded: sig), let e = try? P256.Signing.ECDSASignature(derRepresentation: s) else { return false }
        return key.isValidSignature(e, for: says(id, nonce))
    }
}

/// One connection's pass: a question to sign, and how long the last right answer lasts.
struct TermGate {
    var nonce: String?
    var good: Date?
    static let lasts: TimeInterval = 600
    var open: Bool { good.map { Date().timeIntervalSince($0) < Self.lasts } ?? false }
}

/// A program with a terminal of its own.
final class TermSession {
    let id: String, name: String, kind: String, phone: String, began = Date()
    private let q: DispatchQueue
    private var fd: Int32 = -1
    private(set) var pid: pid_t = 0
    private var source: DispatchSourceRead?, exits: DispatchSourceProcess?
    private var held = Data(), base = 0            // what it said lately, and how much came before that
    private var read = 0, readAt = Date.distantPast, paused = false
    private(set) var code: Int32?
    private var waiting: [(from: Int, done: ([String: Any]) -> Void)] = []
    static let most = 1 << 20

    init?(name: String, kind: String, phone: String, argv: [String], login: Bool, env: [String: String], cwd: String, cols: Int, rows: Int) {
        id = String(UUID().uuidString.prefix(8)).lowercased(); self.name = name; self.kind = kind; self.phone = phone
        q = DispatchQueue(label: "triage.term.\(id)")
        var m: Int32 = -1, s: Int32 = -1, path = [CChar](repeating: 0, count: 128)
        var size = winsize(ws_row: UInt16(clamping: rows), ws_col: UInt16(clamping: cols), ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&m, &s, &path, nil, &size) == 0 else { return nil }
        var act: posix_spawn_file_actions_t?, attr: posix_spawnattr_t?
        posix_spawn_file_actions_init(&act); posix_spawnattr_init(&attr)
        defer { posix_spawn_file_actions_destroy(&act); posix_spawnattr_destroy(&attr); close(s) }
        // a session of its own, then the terminal opened by name: that makes it the program's controlling terminal, so ⌃C reaches it
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))
        var every = sigset_t(), none = sigset_t(); sigfillset(&every); sigemptyset(&none)
        posix_spawnattr_setsigdefault(&attr, &every); posix_spawnattr_setsigmask(&attr, &none)
        posix_spawn_file_actions_addopen(&act, 0, path, O_RDWR, 0)
        posix_spawn_file_actions_adddup2(&act, 0, 1); posix_spawn_file_actions_adddup2(&act, 0, 2)
        posix_spawn_file_actions_addchdir_np(&act, cwd)
        var full = env; full["TERM"] = "xterm-256color"; full["COLORTERM"] = "truecolor"; full["TERM_PROGRAM"] = "Triage"
        if full["LANG"] == nil { full["LANG"] = "en_US.UTF-8" }
        let file = argv[0], args = login ? ["-" + (file as NSString).lastPathComponent] + argv.dropFirst() : argv
        var a = args.map { strdup($0) } + [nil], e = full.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { a.forEach { free($0) }; e.forEach { free($0) } }
        guard posix_spawn(&pid, file, &act, &attr, &a, &e) == 0 else { close(m); return nil }
        fd = m; _ = fcntl(m, F_SETFL, fcntl(m, F_GETFL) | O_NONBLOCK); _ = fcntl(m, F_SETFD, FD_CLOEXEC)
        let r = DispatchSource.makeReadSource(fileDescriptor: m, queue: q); source = r
        r.setEventHandler { [weak self] in self?.pull() }
        r.setCancelHandler { close(m) }
        r.resume()
        let x = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: q); exits = x
        x.setEventHandler { [weak self] in self?.ended() }
        x.resume()
    }

    private func pull() {
        var b = [UInt8](repeating: 0, count: 65536)
        let n = Darwin.read(fd, &b, b.count)
        if n > 0 { said(Data(b[0..<n])) } else if n == 0 || (errno != EAGAIN && errno != EINTR) { source?.cancel(); source = nil; if paused { paused = false } }
    }
    private func said(_ d: Data) {
        held.append(d)
        // someone is reading and can't keep up: let the program wait, like a slow screen would. Nobody reading: keep the end of it.
        if base + held.count - read > Self.most, Date().timeIntervalSince(readAt) < 15 { if !paused { paused = true; source?.suspend() } }
        else if held.count > Self.most + 65536 { let k = held.count - Self.most; held.removeFirst(k); base += k; held = Data(held) }
        answer()
    }
    private func ended() {
        // what it said last may still be on its way
        if paused { paused = false; source?.resume() }
        while fd >= 0, source != nil { let before = held.count; pull(); if held.count == before { break } }
        var st: Int32 = 0; waitpid(pid, &st, WNOHANG)
        code = st & 0x7f == 0 ? (st >> 8) & 0xff : 128 + (st & 0x7f)
        exits?.cancel(); exits = nil; source?.cancel(); source = nil
        answer(); PocketTerminal.shared.changed()
    }

    private func piece(_ from: Int) -> [String: Any] {
        let at = max(from, base), end = base + held.count, to = min(end, at + 49152)
        let d = at < to ? held.subdata(in: (held.startIndex + at - base)..<(held.startIndex + to - base)) : Data()
        read = max(read, to); readAt = Date()
        if paused, end - read < Self.most / 2 { paused = false; source?.resume() }
        var o: [String: Any] = ["from": min(at, end), "to": max(to, min(at, end)), "end": end, "data": d.base64EncodedString()]
        if let code, to >= end { o["code"] = Int(code) }
        return o
    }
    private func answer() {
        let w = waiting; waiting = []
        for x in w { if base + held.count > x.from || code != nil { x.done(piece(x.from)) } else { waiting.append(x) } }
    }
    /// What came after `from`. With nothing new, the answer waits for something, or for `wait` seconds.
    func after(_ from: Int, wait: Double, _ done: @escaping ([String: Any]) -> Void) {
        q.async {
            self.readAt = Date()
            if self.base + self.held.count > from || self.code != nil || wait <= 0 { done(self.piece(from)); return }
            var gone = false
            let once: ([String: Any]) -> Void = { d in if !gone { gone = true; done(d) } }
            self.waiting.append((from, once))
            self.q.asyncAfter(deadline: .now() + min(wait, 20)) { if !gone { self.waiting.removeAll { $0.from == from && gone }; once(self.piece(from)) } }
        }
    }
    func write(_ d: Data, _ done: @escaping (Bool) -> Void) {
        q.async {
            var rest = d, tries = 0
            while !rest.isEmpty, self.code == nil, tries < 400 {
                let n = rest.withUnsafeBytes { Darwin.write(self.fd, $0.baseAddress, $0.count) }
                if n > 0 { rest.removeFirst(n); rest = Data(rest); tries = 0 } else if errno == EAGAIN { tries += 1; self.pull(); usleep(5000) } else if errno != EINTR { break }
            }
            done(rest.isEmpty)
        }
    }
    func size(_ cols: Int, _ rows: Int) {
        q.async { guard self.fd >= 0, self.code == nil else { return }; var w = winsize(ws_row: UInt16(clamping: max(1, rows)), ws_col: UInt16(clamping: max(2, cols)), ws_xpixel: 0, ws_ypixel: 0); _ = ioctl(self.fd, TIOCSWINSZ, &w) }
    }
    /// Closing the window, like in Terminal: a hangup first, and a firm end for what ignores it.
    func end() {
        q.async {
            guard self.code == nil, self.pid > 0 else { return }
            let p = self.pid; kill(-p, SIGHUP); kill(p, SIGHUP)
            self.q.asyncAfter(deadline: .now() + 2) { if self.code == nil { kill(-p, SIGKILL); kill(p, SIGKILL) } }
        }
    }
    var wire: [String: Any] {
        var d: [String: Any] = ["id": id, "name": name, "kind": kind, "began": began.timeIntervalSince1970]
        q.sync { if let code { d["code"] = Int(code) } }
        return d
    }
}

final class PocketTerminal: ObservableObject {
    static let shared = PocketTerminal()
    typealias Done = RemoteAPI.Done
    @Published private(set) var running = 0
    private let lock = NSLock()
    private var open: [TermSession] = []
    static let most = 8

    static var docker: String? { Shell.which(["/usr/local/bin/docker", "/opt/homebrew/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker", NSHomeDirectory() + "/.orbstack/bin/docker"]) }

    func changed() { let n = lock.withLock { open.filter { $0.code == nil }.count }; DispatchQueue.main.async { self.running = n } }
    func end(phone: String? = nil) {
        let gone = lock.withLock { () -> [TermSession] in let g = open.filter { phone == nil || $0.phone == phone }; open.removeAll { x in g.contains { $0 === x } }; return g }
        gone.forEach { $0.end() }; changed()
    }

    /// Everything the phone's Terminal page asks, behind one op, so there's one door to guard. The caller has checked Full control.
    func handle(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        func no(_ m: String) { done(.failure(RemoteError(message: m))) }
        guard let me = s.deviceID else { no("Pair this phone first"); return }
        let what = a["do"] as? String ?? "state"
        guard TermAccess.on(me) else {
            if what == "state" { done(.success(["on": false, "open": false])) } else { no("Terminal is off for this phone. Turn it on in Triage on this Mac: Settings › Phone.") }
            return
        }
        switch what {
        case "state": done(.success(["on": true, "open": s.term.open, "running": lock.withLock { open.filter { $0.phone == me && $0.code == nil }.count }])); return
        case "ask":        // the phone's key, and a question to sign
            guard let key = a["key"] as? String, TermAccess.enroll(me, key) else { no("This phone's key has changed. Turn Terminal off and on again for it on this Mac: Settings › Phone."); return }
            let n = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
            s.term.nonce = n; done(.success(["nonce": n, "phone": me])); return
        case "unlock":
            guard let n = s.term.nonce, let sig = a["sig"] as? String else { no("Try again"); return }
            s.term.nonce = nil                        // one question, one try
            guard TermAccess.check(me, n, sig) else { RemoteServer.shared.record(s.deviceName, "Terminal: the phone's signature was wrong"); no("That didn't match this phone's key. Try again."); return }
            s.term.good = Date(); done(.success(home(me))); return
        case "lock": s.term = TermGate(); done(.success([:])); return
        default: break
        }
        guard s.term.open else { no("Terminal is locked"); return }
        s.term.good = Date()
        let cols = min(500, max(2, a["cols"] as? Int ?? 80)), rows = min(300, max(1, a["rows"] as? Int ?? 24))
        func mine() -> TermSession? { let id = a["id"] as? String; return lock.withLock { open.first { $0.id == id && $0.phone == me } } }
        switch what {
        case "home": done(.success(home(me)))
        case "docker": DispatchQueue.global(qos: .userInitiated).async { done(.success(self.containers())) }
        case "open":
            guard lock.withLock({ open.filter { $0.code == nil }.count }) < Self.most else { no("\(Self.most) terminals are already open. Close one first."); return }
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let p = try self.plan(a)
                    guard let t = TermSession(name: p.name, kind: p.kind, phone: me, argv: p.argv, login: p.login, env: p.env, cwd: p.cwd, cols: cols, rows: rows) else { throw RemoteError(message: "macOS didn't let Triage start it") }
                    self.lock.withLock { self.open.append(t) }
                    self.changed()
                    DispatchQueue.main.async { RemoteServer.shared.record(s.deviceName, p.kind == "shell" ? "Opened a terminal" : "Terminal: \(p.name)") }
                    done(.success(t.wire))
                } catch let e as RemoteError { done(.failure(e)) } catch { no(error.localizedDescription) }
            }
        case "read":
            guard let t = mine() else { no("That terminal has closed"); return }
            t.after(a["from"] as? Int ?? 0, wait: a["wait"] as? Double ?? 0) { done(.success($0)) }
        case "write":
            guard let t = mine(), let d = (a["data"] as? String).flatMap({ Data(base64Encoded: $0) }), d.count <= 1 << 20 else { no("That terminal has closed"); return }
            t.write(d) { ok in ok ? done(.success([:])) : no("It isn't taking what you type") }
        case "size": mine()?.size(cols, rows); done(.success([:]))
        case "close":
            if let t = mine() { t.end(); lock.withLock { open.removeAll { $0 === t } }; changed() }
            done(.success([:]))
        default: no("This Mac doesn't know that yet. Update Triage on it.")
        }
    }

    private func home(_ me: String) -> [String: Any] {
        let l = lock.withLock { open.filter { $0.phone == me } }
        return ["terminals": l.map(\.wire), "shells": [["id": "login", "name": (Self.shell as NSString).lastPathComponent]], "docker": Self.docker != nil]
    }

    // MARK: What to run

    static var shell: String { if let p = getpwuid(getuid()), let s = p.pointee.pw_shell { let x = String(cString: s); if FileManager.default.isExecutableFile(atPath: x) { return x } }; return "/bin/zsh" }
    static var env: [String: String] {
        let all = ProcessInfo.processInfo.environment
        var e = all.filter { ["USER", "LOGNAME", "HOME", "TMPDIR", "SSH_AUTH_SOCK", "LANG", "LC_ALL", "LC_CTYPE", "PATH"].contains($0.key) }
        e["SHELL"] = shell; e["HOME"] = NSHomeDirectory()
        var path = (e["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":").map(String.init)
        for p in ["/usr/local/bin", "/opt/homebrew/bin"] where !path.contains(p) { path.append(p) }       // Docker's helpers live there
        e["PATH"] = path.joined(separator: ":")
        return e
    }
    struct Plan { var name: String, kind: String, argv: [String], login = false, env = PocketTerminal.env, cwd = NSHomeDirectory() }

    /// Docker runs by name with its own words, never through a shell, so a container's name can't be a command.
    func plan(_ a: [String: Any]) throws -> Plan {
        let kind = a["kind"] as? String ?? "shell"
        if kind == "shell" { return Plan(name: (Self.shell as NSString).lastPathComponent, kind: kind, argv: [Self.shell], login: true) }
        guard let d = Self.docker else { throw RemoteError(message: "Docker isn't on this Mac, or Triage can't find it.") }
        switch kind {
        case "logs", "exec":
            let id = a["container"] as? String ?? ""
            guard let c = Self.list(d).first(where: { $0["id"] as? String == id }) else { throw RemoteError(message: "That container is gone") }
            let name = c["name"] as? String ?? id
            if kind == "logs" { return Plan(name: "\(name) logs", kind: kind, argv: [d, "logs", "--follow", "--tail", "500", id]) }
            // the nicest shell it has
            return Plan(name: name, kind: kind, argv: [d, "exec", "-it", id, "sh", "-c", "command -v bash >/dev/null 2>&1 && exec bash || exec sh"])
        case "compose":
            let n = a["project"] as? String ?? "", verb = a["verb"] as? String ?? ""
            guard let p = Self.projects(d).first(where: { $0["name"] as? String == n }), let v = Self.verbs[verb] else { throw RemoteError(message: "That project is gone") }
            let files = (p["files"] as? [String] ?? []).flatMap { ["-f", $0] }
            let cwd = (p["files"] as? [String])?.first.map { ($0 as NSString).deletingLastPathComponent } ?? NSHomeDirectory()
            return Plan(name: "\(n) \(verb)", kind: kind, argv: [d, "compose", "-p", n] + files + v, cwd: FileManager.default.fileExists(atPath: cwd) ? cwd : NSHomeDirectory())
        default: throw RemoteError(message: "This Mac doesn't know that yet. Update Triage on it.")
        }
    }
    static let verbs = ["up": ["up", "-d"], "down": ["down"], "restart": ["restart"], "pull": ["pull"], "stop": ["stop"], "logs": ["logs", "--follow", "--tail", "300"]]

    private func containers() -> [String: Any] {
        guard let d = Self.docker else { return ["docker": false, "containers": [], "projects": []] }
        let up = Shell.run(d, ["version", "--format", "{{.Server.Version}}"], timeout: 6).trimmingCharacters(in: .whitespacesAndNewlines)
        guard up.first?.isNumber == true else { return ["docker": true, "running": false, "containers": [], "projects": []] }
        return ["docker": true, "running": true, "containers": Self.list(d), "projects": Self.projects(d)]
    }
    static func list(_ d: String) -> [[String: Any]] {
        containers(from: Shell.run(d, ["ps", "-a", "--format", "{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Label \"com.docker.compose.project\"}}"], timeout: 8))
    }
    static func containers(from out: String) -> [[String: Any]] {
        out.split(separator: "\n").compactMap { l in
            let f = l.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            return f.count >= 4 ? ["id": f[0], "name": f[1], "image": f[2], "status": f[3], "running": f[3].hasPrefix("Up"), "project": f.count > 4 ? f[4] : ""] : nil
        }
    }
    static func projects(_ d: String) -> [[String: Any]] { projects(from: Shell.run(d, ["compose", "ls", "-a", "--format", "json"], timeout: 8)) }
    static func projects(from out: String) -> [[String: Any]] {
        guard let a = out.firstIndex(of: "["), let l = (try? JSONSerialization.jsonObject(with: Data(out[a...].utf8))) as? [[String: Any]] else { return [] }
        return l.compactMap { p in (p["Name"] as? String).map { ["name": $0, "status": p["Status"] as? String ?? "", "files": (p["ConfigFiles"] as? String ?? "").split(separator: ",").map(String.init)] } }
    }
}
