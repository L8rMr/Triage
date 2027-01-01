import Foundation

// MARK: - Undo, from the phone
//
// The Mac's own Undo is a toast that's gone in nine seconds, on a screen the person holding the phone can't see. So what
// a phone moves, renames, or puts in the Trash is also written down here for a day, and the phone can put it back.

final class RemoteUndo {
    static let shared = RemoteUndo(key: "remote.undo")

    /// `file`: which file it was (its number on the disk), for what went to the Trash. The Trash gets emptied and names get
    /// used again, so the same path there can be somebody else's file by the time Undo is tapped.
    struct Move: Codable, Equatable { let from: String, to: String; var file: UInt64? = nil }
    struct Entry: Codable, Equatable { let id: String, t: Double, title: String; var moves: [Move] }

    static let keep: TimeInterval = 24 * 3600
    private static let most = 40, mostMoves = 1000

    private let key: String
    private let lock = NSLock()
    private var entries: [Entry]
    /// What was put back on purpose (path: when it was last changed). Autopilot leaves these alone, or its rule would only
    /// move them again a few minutes later.
    private var resting: [String: Double]

    init(key: String) {
        self.key = key
        entries = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        resting = UserDefaults.standard.dictionary(forKey: key + ".resting") as? [String: Double] ?? [:]
    }

    private static func number(_ path: String) -> UInt64? { (try? FileManager.default.attributesOfItem(atPath: path)[.systemFileNumber]) as? UInt64 }
    private static func changed(_ path: String) -> Double? { ((try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate]) as? Date)?.timeIntervalSince1970 }
    private static func there(_ m: Move) -> Bool { FileManager.default.fileExists(atPath: m.to) && (m.file == nil || m.file == number(m.to)) }

    /// On a drive that isn't here right now.
    private static func unplugged(_ p: String) -> Bool {
        let c = p.split(separator: "/", omittingEmptySubsequences: true)
        return c.count > 2 && c[0] == "Volumes" && !FileManager.default.fileExists(atPath: "/Volumes/\(c[1])")
    }

    /// Put back by hand: rules skip it until it changes.
    func rest(_ paths: [String]) {
        lock.withLock {
            for p in paths { if let t = Self.changed(p) { resting[p] = t } }
            if resting.count > 2000 { resting = resting.filter { Self.changed($0.key) == $0.value } }
            UserDefaults.standard.set(resting, forKey: key + ".resting")
        }
    }
    func isResting(_ path: String) -> Bool { lock.withLock { resting[path] }.map { $0 == Self.changed(path) } ?? false }

    /// Writes down what just moved. Returns the id the phone sends back to undo it; nil when there's nothing to put back.
    @discardableResult func add(_ title: String, _ moves: [Moved], now: Date = Date()) -> String? {
        guard !moves.isEmpty, moves.count <= Self.mostMoves else { return nil }
        let e = Entry(id: UUID().uuidString, t: now.timeIntervalSince1970, title: title, moves: moves.map { Move(from: $0.from.path, to: $0.to.path, file: $0.to.path.contains("/.Trash") ? Self.number($0.to.path) : nil) })
        lock.withLock { entries.insert(e, at: 0); trim(now); save() }
        return e.id
    }

    /// Newest first: only what's from the last day and still where it was put.
    func list(now: Date = Date()) -> [Entry] {
        lock.withLock { trim(now); return entries }.filter { e in e.moves.contains(where: Self.there) }
    }

    /// Puts everything back, last move first. Never on top of something that's there now: that one stays put and is counted.
    func undo(_ id: String) -> (title: String, back: Int, stuck: Int)? {
        guard let e = lock.withLock({ entries.first { $0.id == id } }) else { return nil }
        let fm = FileManager.default
        var left: [Move] = []
        for m in e.moves.reversed() {
            let sameFile = m.from.compare(m.to, options: .caseInsensitive) == .orderedSame       // only the capitals changed
            guard Self.there(m), sameFile || !fm.fileExists(atPath: m.from) else { left.append(m); continue }
            do {
                try fm.createDirectory(atPath: (m.from as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
                try fm.moveItem(atPath: m.to, toPath: m.from)
            } catch { left.append(m) }
        }
        // what couldn't go back yet (its drive is unplugged, the name is taken) can be tried again; what's gone is gone
        let again = left.filter { Self.there($0) || Self.unplugged($0.to) }
        lock.withLock {
            if again.isEmpty { entries.removeAll { $0.id == id } }
            else if let i = entries.firstIndex(where: { $0.id == id }) { entries[i].moves = again.reversed() }
            save()
        }
        rest(e.moves.filter { !left.contains($0) }.map(\.from))
        Tally.putBack(e.moves.filter { !left.contains($0) }.map { Moved(from: URL(fileURLWithPath: $0.from), to: URL(fileURLWithPath: $0.to)) })
        return (e.title, e.moves.count - left.count, left.count)
    }

    private func trim(_ now: Date) {
        entries.removeAll { now.timeIntervalSince1970 - $0.t > Self.keep }
        if entries.count > Self.most { entries.removeLast(entries.count - Self.most) }
    }
    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: key) }

    /// `--undo-check`: moves real files in a scratch folder and puts them back (CI).
    static func selfCheck() -> Int32 {
        let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent("undo-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir); UserDefaults.standard.removeObject(forKey: "undo.check"); UserDefaults.standard.removeObject(forKey: "undo.check.resting") }
        var bad = 0
        func ok(_ c: Bool, _ what: String) { if !c { bad += 1; print("FAIL", what) } }
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let a = dir.appendingPathComponent("a.txt"), b = dir.appendingPathComponent("b.txt"), c = dir.appendingPathComponent("c.txt")
            try Data("one".utf8).write(to: a); try Data("two".utf8).write(to: b)
            let u = RemoteUndo(key: "undo.check")
            // a chain: b became c, then a became b
            try fm.moveItem(at: b, to: c); try fm.moveItem(at: a, to: b)
            let id = u.add("Renamed 2 files", [Moved(from: b, to: c), Moved(from: a, to: b)])
            ok(id != nil && u.list().count == 1, "written down")
            ok(RemoteUndo(key: "undo.check").list().first?.id == id, "still there after Triage restarts")
            let r = u.undo(id ?? "")
            ok(r?.back == 2 && r?.stuck == 0, "both back")
            ok((try? String(contentsOf: a, encoding: .utf8)) == "one" && (try? String(contentsOf: b, encoding: .utf8)) == "two", "the right words in each")
            ok(u.undo(id ?? "") == nil && u.list().isEmpty, "only once")
            // something new is in the way: it isn't written over
            try fm.moveItem(at: a, to: c); try Data("new".utf8).write(to: a)
            let r2 = u.undo(u.add("Moved", [Moved(from: a, to: c)]) ?? "")
            ok(r2?.back == 0 && r2?.stuck == 1 && (try? String(contentsOf: a, encoding: .utf8)) == "new", "never on top of a newer file")
            // …and once the name is free again, a second try works
            ok(u.list().count == 1, "a stuck one can be tried again")
            try fm.removeItem(at: a)
            ok(u.undo(u.list().first?.id ?? "")?.back == 1 && u.list().isEmpty, "the second try puts it back")
            ok(u.isResting(a.path), "Autopilot leaves it alone")
            // emptied, and the name used again: that's somebody else's file
            let bin = dir.appendingPathComponent(".Trash"); try fm.createDirectory(at: bin, withIntermediateDirectories: true)
            let t = bin.appendingPathComponent("a.txt"); try fm.moveItem(at: a, to: t)
            let tid = u.add("Trashed", [Moved(from: a, to: t)]) ?? ""
            let other = dir.appendingPathComponent("other.txt"); try Data("other".utf8).write(to: other)
            try fm.removeItem(at: t); try fm.moveItem(at: other, to: t)
            ok(u.undo(tid)?.back == 0 && fm.fileExists(atPath: t.path) && !fm.fileExists(atPath: a.path), "never a different file with the same name")
            try fm.moveItem(at: t, to: c)
            // a day later it's gone
            _ = u.add("Old", [Moved(from: a, to: c)], now: Date().addingTimeInterval(-keep - 5))
            ok(u.list().isEmpty, "gone after a day")
            ok(u.add("Nothing", []) == nil, "nothing to undo")
        } catch { bad += 1; print("FAIL", error) }
        print(bad == 0 ? "undo: all good" : "undo: \(bad) wrong")
        return bad == 0 ? 0 : 1
    }
}

extension RemoteAPI {
    /// What the phone shows after a change: `undo` only when it can be put back from there.
    static func undoable(_ d: [String: Any], _ title: String, _ moves: [Moved]) -> [String: Any] {
        guard let id = RemoteUndo.shared.add(title, moves) else { return d }
        return d.merging(["undo": id, "undoTitle": title]) { _, b in b }
    }

    static func undoOps(_ op: String, _ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) -> Bool {
        switch op {
        case "undoList":
            done(.success(["changes": RemoteUndo.shared.list().map { ["id": $0.id, "t": $0.t, "title": $0.title, "count": $0.moves.count] as [String: Any] }]))
        case "undoRun":
            guard let id = a["id"] as? String else { done(.failure(RemoteError(message: "Nothing to undo"))); break }
            DispatchQueue.global(qos: .userInitiated).async {
                let r = RemoteUndo.shared.undo(id)
                DispatchQueue.main.async {
                    guard let r else { done(.failure(RemoteError(message: "That change is more than a day old, or it was already undone."))); return }
                    RemoteServer.shared.record(s.deviceName, "Undid “\(r.title)” (\(r.back) put back)")
                    done(.success(["back": r.back, "stuck": r.stuck]))
                }
            }
        default: return false
        }
        return true
    }
}
