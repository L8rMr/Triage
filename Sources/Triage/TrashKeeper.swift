import Foundation

/// What Free Up Space (and the menu bar's Clear caches) put in the Trash, so the space can actually come back:
/// empty just those now, or 7 days later, while Undo still works in between. The rest of the Trash is never touched.
enum TrashKeeper {
    struct Batch: Codable, Identifiable {
        var id = UUID()
        /// Where each item sits in the Trash now.
        let paths: [String]
        /// Each item's file number (inode) when it went in: a new file that lands on the same path later (you trashed
        /// another "Cache.db") isn't ours, and is never deleted. nil for batches from before this was kept.
        var inodes: [UInt64]? = nil
        let bytes: Int64
        let at: Date
        /// When Triage empties it. nil: it stays until you empty the Trash yourself.
        var due: Date?
    }

    private static let key = "clean.trashBatches"
    private static let d = UserDefaults.standard
    static let keepDays = 7

    /// Settings › Files: every clear empties itself 7 days later.
    static var autoEmpty: Bool {
        get { d.bool(forKey: "clean.autoEmpty") }
        set { d.set(newValue, forKey: "clean.autoEmpty") }
    }

    static var batches: [Batch] {
        get { (d.data(forKey: key)).flatMap { try? JSONDecoder().decode([Batch].self, from: $0) } ?? [] }
        set { d.set(try? JSONEncoder().encode(Array(newValue.suffix(200))), forKey: key) }
    }

    /// Call after a clear. Returns the batch, already scheduled if auto-empty is on.
    @discardableResult
    static func remember(_ moved: [Moved], bytes: Int64) -> Batch? {
        guard !moved.isEmpty else { return nil }
        let paths = moved.map(\.to.path)
        var b = Batch(paths: paths, inodes: paths.map { inode($0) ?? 0 }, bytes: bytes, at: Date())
        if autoEmpty { b.due = Date().addingTimeInterval(Double(keepDays) * 86_400) }
        batches.append(b)
        return b
    }

    static func schedule(_ id: UUID, days: Int = keepDays) -> Date {
        let due = Date().addingTimeInterval(Double(days) * 86_400)
        var all = batches
        if let i = all.firstIndex(where: { $0.id == id }) { all[i].due = due }
        batches = all
        return due
    }

    /// Undo put them back: nothing left to empty.
    static func forget(_ id: UUID) { batches = batches.filter { $0.id != id } }

    /// Deletes this batch's items from the Trash for good. Only what's still in the Trash; returns bytes removed.
    @discardableResult
    static func emptyNow(_ id: UUID) -> Int64 {
        guard let b = batches.first(where: { $0.id == id }) else { return 0 }
        forget(id)
        return remove(b)
    }

    /// Empties batches that are due, and drops ones whose items are gone (put back, or the Trash was emptied).
    static func sweep() {
        let now = Date()
        var keep: [Batch] = []
        for b in batches {
            let left = b.paths.filter { FileManager.default.fileExists(atPath: $0) }
            if left.isEmpty { continue }
            if let due = b.due, due <= now { remove(b); continue }
            keep.append(b)
        }
        batches = keep
    }

    private static var timer: Timer?
    static func start() {
        sweep()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in DispatchQueue.global(qos: .utility).async { sweep() } }
    }

    /// Deletes exactly these from the Trash, for good. Anything that isn't inside a Trash folder is left alone. Returns how many are still there.
    static func removeForGood(_ urls: [URL]) -> Int {
        let fm = FileManager.default
        guard let trash = fm.urls(for: .trashDirectory, in: .userDomainMask).first?.standardizedFileURL.path else { return urls.count }
        let before = Tally.shared == nil ? 0 : urls.reduce(Int64(0)) { $0 + FS.size(of: $1) }; var left: Int64 = 0
        defer { Tally.count("space.emptied", Double(before - left)) }
        return urls.filter { u in
            if u.standardizedFileURL.path.hasPrefix(trash + "/"), (try? fm.removeItem(at: u)) != nil { return false }
            guard fm.fileExists(atPath: u.path) else { return false }
            if before > 0 { left += FS.size(of: u) }; return true
        }.count
    }

    private static func inode(_ path: String) -> UInt64? {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.systemFileNumber] as? NSNumber)?.uint64Value
    }

    @discardableResult
    private static func remove(_ b: Batch) -> Int64 {
        let fm = FileManager.default
        let trash = fm.urls(for: .trashDirectory, in: .userDomainMask).first?.standardizedFileURL.path
        var gone: Int64 = 0
        for (i, p) in b.paths.enumerated() where fm.fileExists(atPath: p) {
            // only ever inside a Trash folder: never anything you put back or moved elsewhere
            let std = URL(fileURLWithPath: p).standardizedFileURL.path
            guard (trash.map { std.hasPrefix($0 + "/") } ?? false) || std.contains("/.Trashes/") else { continue }
            // and only the very item Triage put there: same file number, or (older batches) not changed since
            if let ids = b.inodes, i < ids.count, ids[i] != 0 {
                guard inode(p) == ids[i] else { continue }
            } else {
                let changed = ((try? fm.attributesOfItem(atPath: p))?[.modificationDate] as? Date) ?? .distantFuture
                guard changed <= b.at else { continue }
            }
            let size = FS.size(of: URL(fileURLWithPath: p))
            if (try? fm.removeItem(atPath: p)) != nil { gone += size }
        }
        Tally.count("space.emptied", Double(gone))
        return gone
    }
}
