import Foundation

// This iPhone's own files, answering the same questions a Mac or PC does ("list", "search", "toolScan", "trash"…) in the
// same words. So the Files screens work on the phone as they are, and a computer can ask the phone just as the phone
// asks a computer. Android: core/files/PhoneDrive.kt. No screens and no Photos in here, so it's tested on its own.
//
// Apple lets an app see its own folder, folders the person picks, and Photos. Each is one place under "/": "/Triage",
// "/Work", "/Photos". Nothing outside those is ever read or touched, whoever asks and however the path is written.

struct PhoneRefusal: LocalizedError { let message: String; init(_ m: String) { message = m }; var errorDescription: String? { message } }

/// The photo library, which isn't a folder (PhotoShelf.swift). Paths are "/Photos/…".
protocol PhonePhotos: AnyObject {
    func list(_ path: String) throws -> [[String: Any]]
    func search(_ w: PhoneDrive.Wanted, limit: Int) throws -> [[String: Any]]
    func thumb(_ path: String, _ size: Int) -> Data?
    func fetch(_ path: String, _ offset: Int, _ max: Int) throws -> [String: Any]
    /// iOS asks the person itself, every time.
    func trash(_ paths: [String]) throws -> [String]
    func add(_ file: URL) throws -> String
    func dupes(over: Int, say: (String) -> Void, stop: () -> Bool) -> [[[String: Any]]]
    func big(over: Int, before: Date) -> [[String: Any]]
    func kinds() -> [(kind: String, count: Int)]
}

final class PhoneDrive {
    struct Root { let key: String, url: URL, symbol: String }
    struct Wanted { var words: [String] = [], kinds = Set<String>(), exts = Set<String>(), minBytes = 0, since: Date?, until: Date?, folder: String?, bySize = false, byDate = false }

    static let read: Set<String> = ["favorites", "list", "search", "thumb", "fetch", "toolScan", "phoneSpace"]
    static let write: Set<String> = ["rename", "mkdir", "move", "copy", "trash", "untrash", "upload"]
    static let keepDays = 30, piece = 4 << 20, most = 20_000

    /// Changes when the person picks another folder.
    var roots: [Root] { get { lock.withLock { _roots } } set { lock.withLock { _roots = newValue } } }
    private var _roots: [Root]
    private let bin: URL
    weak var photos: PhonePhotos?
    var thumbs: (URL, Int) -> Data? = { _, _ in nil }
    var now: () -> Date = Date.init
    private let lock = NSLock()
    private var fm: FileManager { .default }

    /// `bin`: where thrown-away files wait, in Triage's own storage.
    init(roots: [Root], bin: URL) { _roots = roots; self.bin = bin }

    // MARK: Asking

    /// Throws a PhoneRefusal with words a person can read. Never on the main thread.
    func answer(_ op: String, _ a: [String: Any]) throws -> [String: Any] {
        let path = a["path"] as? String, paths = a["paths"] as? [String] ?? [], dir = a["dir"] as? String
        switch op {
        case "favorites": return ["places": places()]
        case "list": return ["entries": try list(path ?? "/", hidden: a["hidden"] as? Bool ?? false)]
        case "search": return ["hits": try search(a["q"] as? String ?? "", scope: a["scope"] as? String, limit: (a["limit"] as? NSNumber)?.intValue ?? 200)]
        case "thumb":
            let size = min(max((a["size"] as? NSNumber)?.intValue ?? 80, 32), 1024)
            let d = Self.inPhotos(path) ? photos?.thumb(path!, size) : thumbs(try at(path), size)
            return d.map { ["jpg": $0.base64EncodedString()] } ?? [:]
        case "fetch":
            let off = max((a["offset"] as? NSNumber)?.intValue ?? 0, 0), most = min(max((a["max"] as? NSNumber)?.intValue ?? Self.piece, 1), Self.piece)
            return Self.inPhotos(path) ? try shelf().fetch(path!, off, most) : try fetch(at(path), off, most)
        case "rename": return ["path": try rename(path, a["name"] as? String ?? "")]
        case "mkdir":
            let d = free(try folder(dir), try clean(a["name"] as? String ?? ""))
            do { try fm.createDirectory(at: d, withIntermediateDirectories: false) } catch { throw PhoneRefusal("Couldn't make that folder") }
            return ["path": name(of: d)]
        case "move", "copy": return ["done": try carry(paths, to: dir, move: op == "move")]
        case "trash": return ["trashed": try trash(paths)]
        case "untrash": return ["done": try untrash(paths)]
        case "upload": return try upload(a)
        case "toolScan": return try scan(a)
        case "phoneSpace": return ["kinds": space()]
        default: throw PhoneRefusal("This iPhone can't do that yet. Update Triage on it.")
        }
    }

    // MARK: Where things may be

    static func inPhotos(_ p: String?) -> Bool { p == "/Photos" || p?.hasPrefix("/Photos/") == true }
    private func shelf() throws -> PhonePhotos { if let photos { return photos }; throw PhoneRefusal("Triage isn't allowed to see Photos on this iPhone. Allow it in Settings › Privacy & Security › Photos.") }
    static func inTrash(_ p: String?) -> Bool { p == "/Trash" || p?.hasPrefix("/Trash/") == true }

    /// The file a path means, if it's really inside one of the places (links are followed first; ".." is never taken).
    func at(_ path: String?) throws -> URL {
        let parts = (path ?? "").split(separator: "/").map(String.init)
        guard let first = parts.first, !parts.contains(".."), !parts.contains("."), !(path ?? "").contains("\0") else { throw PhoneRefusal("That isn't a file on this iPhone") }
        let base: URL
        if first == "Trash" { base = bin } else if let r = roots.first(where: { $0.key == first }) { base = r.url } else { throw PhoneRefusal("That's outside what Triage can see on this iPhone") }
        let u = parts.dropFirst().reduce(base) { $0.appendingPathComponent($1) }
        guard Self.inside(u, base) else { throw PhoneRefusal("That's outside what Triage can see on this iPhone") }
        return u
    }

    private static func real(_ u: URL) -> String { u.resolvingSymlinksInPath().standardizedFileURL.path }
    private static func inside(_ u: URL, _ base: URL) -> Bool {
        let b = real(base)
        // a file that isn't there yet can't be a link, but its folder can
        let p = FileManager.default.fileExists(atPath: u.path) ? real(u) : real(u.deletingLastPathComponent())
        return p == b || p.hasPrefix(b + "/")
    }

    /// Whether `b` is the folder `a`, or somewhere in it.
    static func covers(_ a: URL, _ b: URL) -> Bool { let x = real(a), y = real(b); return y == x || y.hasPrefix(x + "/") }
    static func samePlace(_ a: URL, _ b: URL) -> Bool { real(a) == real(b) }

    /// The places to look through, each file once: one picked twice, or inside another that's picked too, is left out.
    /// Without this a file would turn up twice and be taken for its own duplicate.
    private func apart() -> [(URL, String)] {
        let all = roots
        return all.indices.filter { i in !all.indices.contains { j in j != i && Self.covers(all[j].url, all[i].url) && (j < i || !Self.samePlace(all[j].url, all[i].url)) } }.map { (all[$0].url, "/" + all[$0].key) }
    }

    /// A folder things can be put in.
    private func folder(_ path: String?) throws -> URL {
        guard !Self.inTrash(path), !Self.inPhotos(path), path != "/" else { throw PhoneRefusal("Pick one of the folders on this iPhone") }
        let u = try at(path)
        var d: ObjCBool = false
        guard fm.fileExists(atPath: u.path, isDirectory: &d), d.boolValue else { throw PhoneRefusal("That folder isn't there any more") }
        return u
    }

    /// The other way round: "/Work/plan.pdf" for a file inside the folder picked as Work.
    private func name(of u: URL) -> String {
        for (key, base) in [("Trash", bin)] + roots.map({ ($0.key, $0.url) }) {
            let b = base.standardizedFileURL.path, p = u.standardizedFileURL.path
            if p == b { return "/" + key }
            if p.hasPrefix(b + "/") { return "/" + key + p.dropFirst(b.count) }
        }
        return "/"
    }

    /// The places themselves can't be moved, renamed, or thrown away.
    private func fixed(_ path: String) -> Bool { path.split(separator: "/").count < 2 }

    private func clean(_ name: String) throws -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, n != ".", n != "..", !n.contains("/"), !n.contains(":"), !n.contains("\\"), n.unicodeScalars.allSatisfy({ $0.value >= 32 }), n.utf8.count <= 240 else { throw PhoneRefusal("That name can't be used") }
        return n
    }

    /// A name nobody has yet: "photo.jpg", then "photo 2.jpg".
    private func free(_ dir: URL, _ name: String) -> URL {
        var u = dir.appendingPathComponent(name), n = 2
        let e = (name as NSString).pathExtension, b = (name as NSString).deletingPathExtension
        while fm.fileExists(atPath: u.path) { u = dir.appendingPathComponent(e.isEmpty ? "\(b) \(n)" : "\(b) \(n).\(e)"); n += 1 }
        return u
    }

    // MARK: Looking

    private func entry(_ u: URL, _ path: String) -> [String: Any]? {
        guard let a = try? fm.attributesOfItem(atPath: u.path) else { return nil }
        let dir = a[.type] as? FileAttributeType == .typeDirectory
        var o: [String: Any] = ["name": u.lastPathComponent, "path": path, "dir": dir, "modified": (a[.modificationDate] as? Date ?? Date(timeIntervalSince1970: 0)).timeIntervalSince1970,
                                "trashable": !fixed(path) && !Self.inTrash(path)]
        if !dir { o["size"] = (a[.size] as? NSNumber)?.intValue ?? 0 }
        return o
    }

    private func places() -> [[String: Any]] {
        var o: [[String: Any]] = photos == nil ? [] : [["name": "Photos", "path": "/Photos", "symbol": "photo.on.rectangle"]]
        o += roots.map { ["name": $0.key, "path": "/" + $0.key, "symbol": $0.symbol] }
        if !slots().isEmpty { o.append(["name": "Trash", "path": "/Trash", "symbol": "trash"]) }
        return o
    }

    private func slots() -> [URL] { ((try? fm.contentsOfDirectory(at: bin, includingPropertiesForKeys: nil)) ?? []).filter { Double($0.lastPathComponent.split(separator: "-").first ?? "") != nil } }
    private func thing(in slot: URL) -> URL? { (try? fm.contentsOfDirectory(at: slot, includingPropertiesForKeys: nil))?.first { $0.lastPathComponent != ".from" } }

    private func list(_ path: String, hidden: Bool) throws -> [[String: Any]] {
        if path == "/" || path == "~" { return places().map { ["name": $0["name"]!, "path": $0["path"]!, "dir": true, "trashable": false] } }
        if Self.inPhotos(path) { return try shelf().list(path) }
        // the Trash shows what was thrown away, not how it's kept
        if path == "/Trash" { return slots().compactMap { s in thing(in: s).flatMap { entry($0, "/Trash/\(s.lastPathComponent)/\($0.lastPathComponent)") } } }
        let u = try at(path)
        guard let names = try? fm.contentsOfDirectory(atPath: u.path) else { throw PhoneRefusal("That folder isn't there any more") }
        let base = path.hasSuffix("/") ? String(path.dropLast()) : path
        return names.filter { hidden || !$0.hasPrefix(".") }.prefix(Self.most).compactMap { entry(u.appendingPathComponent($0), base + "/" + $0) }
    }

    /// Every file in a folder and below, never following links. Things still in iCloud aren't pulled down just to look.
    private func walk(_ from: URL, _ path: String, _ each: (URL, String, Int, Date) -> Bool) {
        var stack = [(from, path)]
        while let (d, p) = stack.popLast() {
            for n in (try? fm.contentsOfDirectory(atPath: d.path)) ?? [] where !n.hasPrefix(".") {
                let u = d.appendingPathComponent(n)
                guard let a = try? fm.attributesOfItem(atPath: u.path), let t = a[.type] as? FileAttributeType else { continue }
                if t == .typeDirectory { stack.append((u, p + "/" + n)) }
                else if t == .typeRegular, !Self.onlyInCloud(u), !each(u, p + "/" + n, (a[.size] as? NSNumber)?.intValue ?? 0, a[.modificationDate] as? Date ?? Date(timeIntervalSince1970: 0)) { return }
            }
        }
    }

    private static func onlyInCloud(_ u: URL) -> Bool {
        #if canImport(Darwin)
        guard let v = try? u.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]), v.isUbiquitousItem == true else { return false }
        return v.ubiquitousItemDownloadingStatus == .notDownloaded
        #else
        return false
        #endif
    }

    // MARK: Search in plain words (the same as Android's)

    static func kind(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp", "dng", "raw", "avif", "tiff": return "photos"
        case "mp4", "mov", "mkv", "avi", "webm", "3gp", "m4v": return "videos"
        case "mp3", "m4a", "wav", "flac", "ogg", "opus", "aac", "amr": return "audio"
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "csv", "rtf", "epub", "pages", "numbers", "key": return "documents"
        case "zip", "rar", "7z", "tar", "gz", "xz", "bz2": return "archives"
        default: return "other"
        }
    }

    static func understand(_ q: String, at n: Date = Date()) -> Wanted {
        var t = " " + q.lowercased().replacingOccurrences(of: "[?!,.]+(\\s|$)", with: " ", options: .regularExpression) + " ", w = Wanted()
        func take(_ r: String) -> [String]? {
            guard let x = try? NSRegularExpression(pattern: r), let m = x.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let all = Range(m.range, in: t) else { return nil }
            let g = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
            t.replaceSubrange(all, with: " ")
            return g
        }
        let day = 86_400.0
        if let g = take(" (?:over|bigger than|larger than|more than|above) (\\d+(?:\\.\\d+)?) ?(kb|mb|gb)\\b") { w.minBytes = Int((Double(g[1]) ?? 0) * (g[2] == "kb" ? 1e3 : g[2] == "mb" ? 1e6 : 1e9)); w.bySize = true }
        if take(" (?:largest|biggest)\\b") != nil { w.bySize = true }
        if take(" (?:big|large|huge)\\b") != nil { w.bySize = true; if w.minBytes == 0 { w.minBytes = 50_000_000 } }
        if take(" (?:newest|latest|recent)\\b") != nil { w.byDate = true }
        let f = " (?:from |modified |taken )?", any = "(?:this|last|past|the past|the last)"
        if take(f + "today\\b") != nil { w.since = n - day }
        else if take(f + "yesterday\\b") != nil { w.since = n - 2 * day; w.until = n - day }
        else if take(f + any + " week\\b") != nil { w.since = n - 7 * day }
        else if take(f + any + " month\\b") != nil { w.since = n - 31 * day }
        else if take(f + any + " year\\b") != nil { w.since = n - 366 * day }
        else if let g = take(" older than (\\d+|a|one) (day|week|month|year)s?\\b") { w.until = n - (Double(g[1]) ?? 1) * ["day": 1, "week": 7, "month": 31, "year": 366][g[2], default: 1] * day }
        if take(" screen ?shots?\\b") != nil { w.kinds.insert("photos"); w.words.append("screenshot") }
        for (r, k) in [("photos?|pictures?|images?|pics?", "photos"), ("videos?|movies?|clips?", "videos"), ("songs?|audio|music|recordings?", "audio"), ("documents?|docs?", "documents"), ("zips?|archives?", "archives")] {
            while take(" (?:\(r))\\b") != nil { w.kinds.insert(k) }
        }
        if let g = take(" (pdf|csv|txt|docx?|xlsx?|pptx?|heic|gif|png|jpe?g)s?\\b") { w.exts.insert(g[1] == "jpeg" ? "jpg" : g[1]) }
        w.folder = take(" in (?:my |the )?([\\p{L}\\d _-]+?)(?: folder)? *$")?[1].trimmingCharacters(in: .whitespaces)
        let stop: Set<String> = ["the", "a", "an", "my", "all", "of", "from", "files", "file", "find", "show", "me", "any", "with", "named", "called", "and", "that", "are", "is", "on", "phone", "iphone"]
        w.words += t.split(separator: " ").map(String.init).filter { !stop.contains($0) }
        return w
    }

    private func search(_ q: String, scope: String?, limit: Int) throws -> [[String: Any]] {
        var w = Self.understand(q, at: now())
        let limit = min(max(limit, 1), 1000)
        var from: [(URL, String)] = [], lookInPhotos = photos != nil
        if let scope, scope != "/" {
            if Self.inPhotos(scope) { return try shelf().search(w, limit: limit) }
            from = [(try at(scope), scope)]; lookInPhotos = false
        } else {
            from = apart()
            if let f = w.folder {
                if f == "photos" || f == "camera" || f == "camera roll" { from = [] }
                else if let r = roots.first(where: { $0.key.lowercased() == f }) { from = [(r.url, "/" + r.key)]; lookInPhotos = false }
                else { w.words += f.split(separator: " ").map(String.init) }
            }
        }
        var hits: [(u: URL, p: String, size: Int, at: Date)] = []
        for (u, p) in from { walk(u, p) { u, p, size, at in
            let low = u.lastPathComponent.lowercased(), e = (low as NSString).pathExtension
            if w.words.allSatisfy({ low.contains($0) || ($0 == "screenshot" && p.lowercased().contains($0)) }), w.kinds.isEmpty || w.kinds.contains(Self.kind(low)), w.exts.isEmpty || w.exts.contains(e == "jpeg" ? "jpg" : e),
               size >= w.minBytes, w.since.map({ at >= $0 }) ?? true, w.until.map({ at < $0 }) ?? true { hits.append((u, p, size, at)) }
            return hits.count < Self.most
        } }
        var out = hits.sorted { w.bySize ? $0.size > $1.size : $0.at > $1.at }.prefix(limit).compactMap { entry($0.u, $0.p) }
        if lookInPhotos, w.kinds.isEmpty || !w.kinds.isDisjoint(with: ["photos", "videos"]) {
            out += (try? photos?.search(w, limit: limit)) ?? []
            func n(_ o: [String: Any], _ k: String) -> Double { (o[k] as? NSNumber)?.doubleValue ?? 0 }
            let k = w.bySize ? "size" : "modified"
            out.sort { n($0, k) > n($1, k) }
        }
        return Array(out.prefix(limit))
    }

    // MARK: Changing

    private func fetch(_ u: URL, _ offset: Int, _ most: Int) throws -> [String: Any] {
        guard let h = try? FileHandle(forReadingFrom: u), let size = (try? fm.attributesOfItem(atPath: u.path))?[.size] as? NSNumber else { throw PhoneRefusal("That file isn't there any more") }
        defer { try? h.close() }
        try h.seek(toOffset: UInt64(min(offset, size.intValue)))
        let d = try h.read(upToCount: most) ?? Data()
        return ["data": d.base64EncodedString(), "size": size.intValue, "done": offset + d.count >= size.intValue]
    }

    private func rename(_ path: String?, _ name: String) throws -> String {
        guard let path, !fixed(path), !Self.inTrash(path), !Self.inPhotos(path) else { throw PhoneRefusal(Self.inPhotos(path) ? "Photos keeps its own names" : "That has to keep its name") }
        let u = try at(path), to = u.deletingLastPathComponent().appendingPathComponent(try clean(name))
        // only the capitals changed: it's the same file to the phone's storage
        if fm.fileExists(atPath: to.path), to.path.lowercased() != u.path.lowercased() { throw PhoneRefusal("There's already a “\(to.lastPathComponent)” here") }
        do { try fm.moveItem(at: u, to: to) } catch { throw PhoneRefusal("Couldn't rename “\(u.lastPathComponent)”") }
        return self.name(of: to)
    }

    private func carry(_ paths: [String], to dir: String?, move: Bool) throws -> [String] {
        var done: [String] = [], why: Error?
        for p in paths {
            do {
                if Self.inPhotos(p) {
                    guard !move else { throw PhoneRefusal("Photos can be copied out, not moved") }
                    let d = try folder(dir), to = free(d, (p as NSString).lastPathComponent), part = d.appendingPathComponent(".\(UUID().uuidString).part")
                    defer { try? fm.removeItem(at: part) }
                    fm.createFile(atPath: part.path, contents: nil)
                    let h = try FileHandle(forWritingTo: part); var off = 0
                    while true {
                        let o = try shelf().fetch(p, off, Self.piece), b = Data(base64Encoded: o["data"] as? String ?? "") ?? Data()
                        try h.write(contentsOf: b); off += b.count
                        if o["done"] as? Bool == true { break }
                        if b.isEmpty { throw PhoneRefusal("Couldn't read “\(to.lastPathComponent)” from Photos") }
                    }
                    try h.close(); try fm.moveItem(at: part, to: to); done.append(name(of: to)); continue
                }
                let u = try at(p)
                if Self.inPhotos(dir) { guard !move else { throw PhoneRefusal("Copy it to Photos instead") }; done.append(try shelf().add(u)); continue }
                let d = try folder(dir)
                if move && fixed(p) { throw PhoneRefusal("“\(u.lastPathComponent)” has to stay where it is") }
                if Self.real(d) == Self.real(u) || Self.real(d).hasPrefix(Self.real(u) + "/") { throw PhoneRefusal("“\(u.lastPathComponent)” can't go inside itself") }
                if move, Self.real(u.deletingLastPathComponent()) == Self.real(d) { done.append(p); continue }
                let to = free(d, u.lastPathComponent)
                if move { try fm.moveItem(at: u, to: to) } else {
                    // all of it or none of it: a copy cut short is never left looking whole
                    let part = d.appendingPathComponent(".\(UUID().uuidString).part")
                    defer { try? fm.removeItem(at: part) }
                    try fm.copyItem(at: u, to: part); try fm.moveItem(at: part, to: to)
                }
                done.append(name(of: to))
            } catch { why = error is PhoneRefusal ? error : PhoneRefusal("Couldn't \(move ? "move" : "copy") “\((p as NSString).lastPathComponent)”") }
        }
        if done.isEmpty, let why { throw why }
        return done
    }

    private func trash(_ paths: [String]) throws -> [String] {
        let ph = paths.filter { Self.inPhotos($0) }
        var done = ph.isEmpty ? [] : try shelf().trash(ph), why: Error?
        for p in paths where !Self.inPhotos(p) {
            do {
                let u = try at(p)
                guard fm.fileExists(atPath: u.path) else { throw PhoneRefusal("“\(u.lastPathComponent)” isn't there any more") }
                // thrown away a second time, from the Trash itself: gone for good
                if Self.inTrash(p) { guard let s = slot(p) else { throw PhoneRefusal("Couldn't delete that") }; try fm.removeItem(at: s); done.append(p); continue }
                if fixed(p) { throw PhoneRefusal("“\(u.lastPathComponent)” has to stay") }
                #if canImport(Darwin)
                // iCloud Drive keeps its own Recently Deleted, on every device
                if (try? u.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true, (try? fm.trashItem(at: u, resultingItemURL: nil)) != nil { done.append(p); continue }
                #endif
                let s = bin.appendingPathComponent("\(Int(now().timeIntervalSince1970))-\(UUID().uuidString.prefix(8))")
                try fm.createDirectory(at: s, withIntermediateDirectories: true)
                do { try Data(p.utf8).write(to: s.appendingPathComponent(".from")); try fm.moveItem(at: u, to: s.appendingPathComponent(u.lastPathComponent)) }
                catch { try? fm.removeItem(at: s); throw error }
                done.append(p)
            } catch { why = error is PhoneRefusal ? error : PhoneRefusal("Couldn't move “\((p as NSString).lastPathComponent)” to the Trash") }
        }
        if done.isEmpty, let why { throw why }
        return done
    }

    private func slot(_ p: String) -> URL? { let x = p.split(separator: "/").map(String.init); return x.count >= 2 && slots().contains { $0.lastPathComponent == x[1] } ? bin.appendingPathComponent(x[1]) : nil }

    /// Back to where each came from. If that folder isn't one Triage can see any more, to Triage's own.
    private func untrash(_ paths: [String]) throws -> [String] {
        var done: [String] = []
        for p in paths {
            guard Self.inTrash(p), let s = slot(p), let it = thing(in: s) else { throw PhoneRefusal("That isn't in the Trash") }
            let was = (try? String(contentsOf: s.appendingPathComponent(".from"), encoding: .utf8)) ?? ""
            let home = (try? at(was)) ?? roots.first?.url.appendingPathComponent(it.lastPathComponent)
            guard let home else { throw PhoneRefusal("There's nowhere to put “\(it.lastPathComponent)” back") }
            let d = home.deletingLastPathComponent()
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            let to = free(d, it.lastPathComponent)
            do { try fm.moveItem(at: it, to: to) } catch { throw PhoneRefusal("Couldn't put “\(it.lastPathComponent)” back") }
            try? fm.removeItem(at: s); done.append(name(of: to))
        }
        return done
    }

    /// What's been in the Trash for 30 days goes, and so do files a computer stopped sending halfway.
    func sweep() {
        for s in slots() where (Double(s.lastPathComponent.split(separator: "-").first ?? "") ?? .infinity) < now().timeIntervalSince1970 - Double(Self.keepDays) * 86_400 { try? fm.removeItem(at: s) }
        let old = lock.withLock { () -> [Upload] in let o = uploads.values.filter { now().timeIntervalSince($0.at) > 3600 }; for u in o { uploads[u.id] = nil }; return o }
        for u in old { try? fm.removeItem(at: u.part) }
    }

    private struct Upload { let id: String, part: URL, dir: String, name: String; var at: Date }
    private var uploads: [String: Upload] = [:]

    private func upload(_ a: [String: Any]) throws -> [String: Any] {
        guard let data = Data(base64Encoded: a["data"] as? String ?? "") else { throw PhoneRefusal("That piece arrived damaged") }
        var u: Upload
        if let id = a["upload"] as? String { guard let x = lock.withLock({ uploads[id] }) else { throw PhoneRefusal("That upload stopped. Start it again.") }; u = x }
        else {
            // the top of the phone, or Photos for anything that isn't a picture: Triage's own folder
            var dir = a["dir"] as? String ?? "/"; let n = try clean(a["name"] as? String ?? ""), id = UUID().uuidString
            if dir == "/" || (Self.inPhotos(dir) && !["photos", "videos"].contains(Self.kind(n))) { dir = "/" + (roots.first?.key ?? "Triage") }
            if !Self.inPhotos(dir) { _ = try folder(dir) }
            try? fm.createDirectory(at: bin, withIntermediateDirectories: true)
            u = Upload(id: id, part: bin.appendingPathComponent(".\(id).part"), dir: dir, name: n, at: now())
            fm.createFile(atPath: u.part.path, contents: nil)
        }
        u.at = now()
        do { let h = try FileHandle(forWritingTo: u.part); defer { try? h.close() }; try h.seekToEnd(); try h.write(contentsOf: data) }
        catch { try? fm.removeItem(at: u.part); lock.withLock { uploads[u.id] = nil }; throw PhoneRefusal("Couldn't save it. This iPhone may be out of space.") }
        guard a["last"] as? Bool == true else { lock.withLock { uploads[u.id] = u }; return ["upload": u.id] }
        lock.withLock { uploads[u.id] = nil }
        defer { try? fm.removeItem(at: u.part) }
        if Self.inPhotos(u.dir) {
            // Photos goes by the file's ending
            let named = bin.appendingPathComponent(".\(u.id).\((u.name as NSString).pathExtension)"); defer { try? fm.removeItem(at: named) }
            try fm.moveItem(at: u.part, to: named)
            return ["target": try shelf().add(named)]
        }
        let to = free(try folder(u.dir), u.name)
        do { try fm.moveItem(at: u.part, to: to) } catch { throw PhoneRefusal("Couldn't save “\(u.name)”") }
        return ["target": name(of: to)]
    }

    // MARK: Duplicates and forgotten files

    private final class Scan { var running = false, stop = false, status = "", groups: [[[String: Any]]] = [], items: [[String: Any]] = [] }
    private let scans = ["dupes": Scan(), "forgotten": Scan()]

    private func scan(_ a: [String: Any]) throws -> [String: Any] {
        guard let kind = a["kind"] as? String, let s = scans[kind] else { throw PhoneRefusal("This iPhone can't look for that") }
        let action = a["action"] as? String
        if action == "stop" { lock.withLock { s.stop = true } }
        if action == "start" {
            let root = a["root"] as? String, min = Int(((a["minMB"] as? NSNumber)?.doubleValue ?? 1) * 1e6), months = (a["months"] as? NSNumber)?.doubleValue ?? 12
            let from = root == nil || root == "/" ? apart() : Self.inPhotos(root) ? [] : [(try at(root), root!)]
            let withPhotos = root == nil || root == "/" || Self.inPhotos(root)
            let go = lock.withLock { () -> Bool in if s.running { return false }; s.running = true; s.stop = false; s.status = "Looking…"; s.groups = []; s.items = []; return true }
            if go { Thread.detachNewThread { [self] in
                kind == "dupes" ? dupes(s, from, min, withPhotos) : forgotten(s, from, min, now() - months * 2_629_746, withPhotos)
                lock.withLock { s.running = false }
            } }
        }
        return lock.withLock { kind == "dupes" ? ["running": s.running, "status": s.status, "groups": s.groups] : ["running": s.running, "status": s.status, "items": s.items] }
    }

    /// Same size first, then the same start and end, then the whole thing: only files that match byte for byte count.
    private func dupes(_ s: Scan, _ from: [(URL, String)], _ min: Int, _ withPhotos: Bool) {
        struct F { let u: URL, p: String, size: Int, at: Date }
        func stopped() -> Bool { lock.withLock { s.stop } }
        func say(_ t: String) { lock.withLock { s.status = t } }
        var bySize: [Int: [F]] = [:], seen = 0, met = Set<String>()
        for (u, p) in from { walk(u, p) { u, p, size, at in
            // one file met by two ways in is still one file: never its own duplicate, or throwing the "copy" away would lose it
            if size >= max(min, 1), Self.identity(u).map({ met.insert($0).inserted }) ?? true { bySize[size, default: []].append(F(u: u, p: p, size: size, at: at)) }
            seen += 1; if seen % 200 == 0 { say("Looked at \(seen) files…") }
            return !stopped()
        } }
        var out: [[[String: Any]]] = []
        for g in bySize.values.filter({ $0.count > 1 }).sorted(by: { $0[0].size > $1[0].size }) {
            var left = g.sorted { $0.at < $1.at }
            while left.count > 1, !stopped() {
                let one = left.removeFirst()
                say("Comparing \(one.u.lastPathComponent)…")
                let same = left.filter { Self.same(one.u, $0.u, one.size, stopped) }
                guard !same.isEmpty else { continue }
                left.removeAll { f in same.contains { $0.p == f.p } }
                out.append(([one] + same).map { ["path": $0.p, "size": $0.size, "modified": $0.at.timeIntervalSince1970] })
                let now = out; lock.withLock { s.groups = now }
            }
        }
        if withPhotos, !stopped(), let photos {
            out += photos.dupes(over: min, say: say, stop: stopped)
            out.sort { (($0[0]["size"] as? NSNumber)?.intValue ?? 0) > (($1[0]["size"] as? NSNumber)?.intValue ?? 0) }
        }
        let all = out; lock.withLock { s.groups = all; s.status = s.stop ? "Stopped" : "" }
    }

    /// Which file on which disk, whatever path led to it. Nil if the disk doesn't say.
    private static func identity(_ u: URL) -> String? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: u.path), let n = (a[.systemFileNumber] as? NSNumber)?.uint64Value, n != 0, let d = a[.systemNumber] as? NSNumber else { return nil }
        return "\(d)-\(n)"
    }

    static func same(_ a: URL, _ b: URL, _ size: Int, _ stop: () -> Bool) -> Bool {
        guard let x = try? FileHandle(forReadingFrom: a), let y = try? FileHandle(forReadingFrom: b) else { return false }
        defer { try? x.close(); try? y.close() }
        func piece(_ at: Int, _ n: Int) -> Bool {
            guard (try? x.seek(toOffset: UInt64(at))) != nil, (try? y.seek(toOffset: UInt64(at))) != nil, let p = try? x.read(upToCount: n), let q = try? y.read(upToCount: n) else { return false }
            return p == q
        }
        // the end differs most often, and costs one read to find out
        if size > 65_536, !piece(size - 65_536, 65_536) { return false }
        var at = 0
        while at < size { if stop() || !autoreleased({ piece(at, 1 << 20) }) { return false }; at += 1 << 20 }
        return true
    }
    private static func autoreleased(_ f: () -> Bool) -> Bool {
        #if canImport(Darwin)
        return autoreleasepool(invoking: f)
        #else
        return f()
        #endif
    }

    /// iOS doesn't say when a file was last opened, so this goes by when it was last changed (or taken).
    private func forgotten(_ s: Scan, _ from: [(URL, String)], _ min: Int, _ before: Date, _ withPhotos: Bool) {
        var out: [[String: Any]] = []
        for (u, p) in from { walk(u, p) { _, p, size, at in if size >= min, at < before { out.append(["path": p, "size": size, "used": at.timeIntervalSince1970]) }; return !self.lock.withLock { s.stop } } }
        if withPhotos { out += photos?.big(over: min, before: before) ?? [] }
        out.sort { (($0["size"] as? NSNumber)?.intValue ?? 0) > (($1["size"] as? NSNumber)?.intValue ?? 0) }
        let all = Array(out.prefix(500)); lock.withLock { s.items = all; s.status = "" }
    }

    private func space() -> [[String: Any]] {
        var by: [String: (Int, Int)] = [:]
        for (u, p) in apart() { walk(u, p) { u, _, size, _ in let k = Self.kind(u.lastPathComponent), v = by[k] ?? (0, 0); by[k] = (v.0 + size, v.1 + 1); return true } }
        return by.sorted { $0.value.0 > $1.value.0 }.map { ["kind": $0.key, "bytes": $0.value.0, "count": $0.value.1] }
    }
}
