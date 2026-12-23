import Foundation

// MARK: - The files on a paired phone, seen from this Mac
//
// The phone decides: its own switch (off, look, look and change) is on the phone and only there, and it checks every
// question itself. It's asked over the connection it already holds, in the same words it uses to ask this Mac, and only
// while Triage is open on it. The PC has the same (Windows/Triage.Core/Remote/PhoneFiles.cs): change both together.

final class PhoneFiles: ObservableObject {
    static let shared = PhoneFiles()

    /// sharing: "off", "look", or "full". home: where its storage starts.
    struct Phone: Identifiable, Equatable { let id: String, name: String, android: Bool, sharing: String, home: String; var canChange: Bool { sharing == "full" } }

    /// Phones with Triage open right now, sharing or not (so Files can say how to turn it on). On main.
    @Published private(set) var phones: [Phone] = []
    /// The phone whose files are on screen in Files, instead of this Mac's.
    @Published var showing: String?

    private struct Way { let phone: Phone, at: Date, outside: Bool, push: (String, [String: Any]) -> Void }
    private struct Asked { let session: UUID, done: CheckedContinuation<[String: Any], Error> }
    private let lock = NSLock()
    private var open: [UUID: Way] = [:]
    private var asked: [String: Asked] = [:]

    // MARK: What the phone says

    func told(_ s: RemoteSession, _ a: [String: Any]) {
        guard let id = s.deviceID else { return }
        told(s.id, phone: id, name: s.deviceName, android: s.deviceOS == "android", outside: s.fromOutside, a) { [weak s] t, b in RemoteServer.shared.queue.async { s?.push(t, b) } }
    }

    func told(_ session: UUID, phone: String, name: String, android: Bool, outside: Bool, _ a: [String: Any], push: @escaping (String, [String: Any]) -> Void) {
        let sharing = (a["sharing"] as? String).flatMap { ["look", "full"].contains($0) ? $0 : nil } ?? "off"
        lock.withLock { open[session] = Way(phone: Phone(id: phone, name: name, android: android, sharing: sharing, home: a["home"] as? String ?? "~"), at: Date(), outside: outside, push: push) }
        changed()
    }

    func gone(_ session: UUID) {
        let (was, left) = lock.withLock { () -> (Way?, [Asked]) in
            let mine = asked.filter { $0.value.session == session }
            for k in mine.keys { asked[k] = nil }
            return (open.removeValue(forKey: session), Array(mine.values))
        }
        for w in left { w.done.resume(throwing: RemoteError(message: "\(was?.phone.name ?? "The phone") disconnected. Open Triage on it and try again.")) }
        if was != nil { changed() }
    }

    /// Only the phone that was asked can answer.
    func answered(_ session: UUID, _ a: [String: Any]) {
        guard let id = a["id"] as? String, let w = lock.withLock({ () -> Asked? in
            guard asked[id]?.session == session else { return nil }
            return asked.removeValue(forKey: id)
        }) else { return }
        if a["ok"] as? Bool == true { w.done.resume(returning: a["data"] as? [String: Any] ?? [:]) }
        else { w.done.resume(throwing: RemoteError(message: AIAlerts.clip((a["error"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "The phone couldn't do that", 300))) }
    }

    private func changed() {
        let now = list()
        DispatchQueue.main.async { if self.phones != now { self.phones = now } }
    }

    func list() -> [Phone] {
        let all = lock.withLock { open.values.sorted { $0.at > $1.at }.map(\.phone) }
        var seen = Set<String>()
        return all.filter { seen.insert($0.id).inserted }.sorted { $0.name < $1.name }
    }

    // MARK: Asking

    func ask(_ phone: String, _ op: String, _ args: [String: Any] = [:], seconds: Double = 30) async throws -> [String: Any] {
        guard let (session, way) = lock.withLock({ open.filter { $0.value.phone.id == phone }.max { $0.value.at < $1.value.at } }) else {
            throw RemoteError(message: "That phone isn't connected. Open Triage on it and try again.")
        }
        let id = UUID().uuidString
        return try await withCheckedThrowingContinuation { c in
            lock.withLock { asked[id] = Asked(session: session, done: c) }
            way.push("phoneAsk", ["id": id, "op": op, "args": args])
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                guard let w = self.lock.withLock({ self.asked.removeValue(forKey: id) }) else { return }
                w.done.resume(throwing: RemoteError(message: "\(way.phone.name) took too long to answer. Is Triage open on it?"))
            }
        }
    }

    /// Smaller pieces when the phone is out and about.
    private func piece(_ phone: String) -> Int { lock.withLock { open.values.contains { $0.phone.id == phone && $0.outside } } ? 1 << 20 : 4 << 20 }

    /// Phone → this Mac. Lands under a name nothing has yet, and only once it's whole.
    func pull(_ phone: String, path: String, name: String, to dir: URL, progress: @escaping (Double) -> Void = { _ in }) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let part = dir.appendingPathComponent(".\(UUID().uuidString).part")
        guard fm.createFile(atPath: part.path, contents: nil) else { throw RemoteError(message: "Couldn't write in “\(dir.lastPathComponent)”") }
        defer { try? fm.removeItem(at: part) }
        let f = try FileHandle(forWritingTo: part)
        defer { try? f.close() }
        var at = 0
        let max = piece(phone)
        while true {
            try Task.checkCancellation()
            let d = try await ask(phone, "fetch", ["path": path, "offset": at, "max": max], seconds: 120)
            guard let b = Data(base64Encoded: d["data"] as? String ?? "") else { throw RemoteError(message: "The phone sent something unreadable") }
            try f.write(contentsOf: b)
            at += b.count
            progress(min(1, Double(at) / Double(Swift.max((d["size"] as? NSNumber)?.intValue ?? 1, 1))))
            if d["done"] as? Bool == true { break }
            if b.isEmpty { throw RemoteError(message: "“\(name)” changed while it was being copied. Try again.") }
        }
        try f.close()
        let to = FileOps.unique(dir.appendingPathComponent(Self.safe(name)))
        try fm.moveItem(at: part, to: to)
        return to
    }

    /// This Mac → phone. The phone names it, so nothing there is ever written over.
    @discardableResult func send(_ phone: String, file: URL, to dir: String, progress: @escaping (Double) -> Void = { _ in }) async throws -> String {
        let f = try FileHandle(forReadingFrom: file)
        defer { try? f.close() }
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0, max = piece(phone)
        var upload: String?, at = 0
        while true {
            try Task.checkCancellation()
            let b = try f.read(upToCount: max) ?? Data()
            at += b.count
            let last = b.count < max || at == size
            var a: [String: Any] = ["data": b.base64EncodedString(), "last": last]
            if let upload { a["upload"] = upload } else { a["dir"] = dir; a["name"] = file.lastPathComponent }
            let d = try await ask(phone, "upload", a, seconds: 120)
            progress(size == 0 ? 1 : min(1, Double(at) / Double(size)))
            if last { return d["target"] as? String ?? dir }
            guard let u = d["upload"] as? String else { throw RemoteError(message: "The phone stopped the copy") }
            upload = u
        }
    }

    /// A phone's file name as one of this Mac's: no folders in it, and never hidden.
    static func safe(_ name: String) -> String {
        var n = (name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? "").filter { $0.unicodeScalars.allSatisfy { $0.value >= 32 } }.replacingOccurrences(of: ":", with: "_")
        while n.hasPrefix(".") { n.removeFirst() }
        n = n.trimmingCharacters(in: .whitespaces)
        while n.utf8.count > 240 { let e = (n as NSString).pathExtension, b = (n as NSString).deletingPathExtension; n = b.count > 1 ? String(b.dropLast()) + (e.isEmpty ? "" : ".\(e)") : String(n.dropLast()) }
        return n.isEmpty ? "file" : n
    }

    // MARK: Tests (`--phone-check`; the same cases as Windows/Triage.Smoke)

    static func selfCheck() async -> Int32 {
        var bad: Int32 = 0
        func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
        let p = PhoneFiles(), session = UUID(), big = Data((0..<((4 << 20) + 777)).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 9) })
        var got = Data(), named: String?, sharing = "look", quiet = false
        // the phone's side
        func push(_ t: String, _ b: [String: Any]) {
            guard t == "phoneAsk", !quiet, let id = b["id"], let op = b["op"] as? String, let a = b["args"] as? [String: Any] else { return }
            var say: [String: Any] = ["id": id, "ok": true]
            if sharing == "off" || (sharing == "look" && op == "upload") { say["ok"] = false; say["error"] = "This phone only lets computers look." }
            else if op == "list" { say["data"] = ["entries": [["name": "a.jpg", "path": "/s/a.jpg"]]] }
            else if op == "fetch" { let at = a["offset"] as! Int, n = min(a["max"] as! Int, big.count - at); say["data"] = ["data": big[at..<(at + n)].base64EncodedString(), "size": big.count, "done": at + n >= big.count] as [String: Any] }
            else { named = named ?? a["name"] as? String; got.append(Data(base64Encoded: a["data"] as! String)!); say["data"] = a["last"] as! Bool ? ["target": "/s/x"] : ["upload": "u1"] }
            DispatchQueue.global().async { p.answered(session, say) }
        }
        func offer(_ how: String) { sharing = how; p.told(session, phone: "P", name: "Pixel", android: true, outside: false, ["sharing": how, "home": "/s"], push: push) }
        ok(p.list().isEmpty, "a phone that hasn't offered isn't there")
        offer("look"); ok(p.list().first?.sharing == "look" && p.list().first?.canChange == false && p.list().first?.home == "/s", "offered: it's in Files")
        let l = try? await p.ask("P", "list", ["path": "~"]); ok((l?["entries"] as? [Any])?.count == 1, "lists a folder on the phone")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("phone-check-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: dir) }
        let one = try? await p.pull("P", path: "/s/a.jpg", name: "../../a:b.jpg", to: dir), two = try? await p.pull("P", path: "/s/a.jpg", name: "../../a:b.jpg", to: dir)
        ok(one.flatMap { try? Data(contentsOf: $0) } == big && one?.deletingLastPathComponent().path == dir.path && one?.lastPathComponent == "a_b.jpg", "copies a big file here, whole, and only into the folder picked")
        ok(two?.lastPathComponent == "a_b 2.jpg" && (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.count == 2, "a second one doesn't write over the first, and nothing half-done is left")
        guard let one else { return bad + 1 }
        var no = false; do { try await p.send("P", file: one, to: "~") } catch { no = true }; ok(no && got.isEmpty, "look only: the phone says no to a change")
        offer("full"); _ = try? await p.send("P", file: one, to: "~/Download"); ok(got == big && named == "a_b.jpg", "copies a big file to the phone, whole")
        p.answered(UUID(), ["id": "made-up", "ok": true]); quiet = true
        async let slow = p.ask("P", "list", [:], seconds: 0.4); var late = false; do { _ = try await slow } catch { late = true }; ok(late, "a phone that never answers doesn't hang Files")
        async let cut = p.ask("P", "list"); try? await Task.sleep(nanoseconds: 100_000_000); p.gone(session); var ended = false; do { _ = try await cut } catch { ended = true }
        ok(ended && p.list().isEmpty, "the phone leaves: it says so at once")
        for (a, b) in [("a/b/c.txt", "c.txt"), ("..", "file"), (".hidden", "hidden"), ("ok name (1).jpg", "ok name (1).jpg"), ("", "file")] { ok(safe(a) == b, "the name “\(a)” lands as “\(safe(a))”") }
        return bad
    }
}
