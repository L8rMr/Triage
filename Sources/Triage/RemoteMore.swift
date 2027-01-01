import Foundation
import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

// MARK: - Everything else the phone can ask for: dashboard, space, clipboard, file manager, Mac controls, theme

extension RemoteAPI {
    /// Requests that change something on the Mac. View-only phones get a polite no.
    /// (keepAwake holds the Mac awake and clips can hold copied secrets, so they need Full control too.)
    static let writeOps: Set<String> = Set(["quitApp", "trash", "emptyTrash", "clean", "open", "reveal", "sleepDisplay", "sleepMac",
                                        "rename", "mkdir", "move", "copy", "upload", "setClipboard", "keepAwake", "clips",
                                        "endProcess",
                                        "undoList", "undoRun",          // the last day's changes from a phone, and putting one back
                                        "aiAsks", "aiAnswer"])      // what an AI agent wants to do, and saying yes to it: Full control only
                                        .union(toolWriteOps)

    /// `renameDevice` is the phone naming itself; `rename` (with a path) renames a file and needs Full control.
    static let allOps = ["vitals", "info", "apps", "appProcesses", "list", "search", "renameDevice", "glance", "space", "thumb", "fetch",
                         "favorites", "setTheme", "aiAlerts", "alertSeen", "pushRegister",
                         "phoneFiles", "phoneAnswer",      // the phone offering its own files: nothing here changes
                         "license", "wake"] + toolReadOps     // a key from the phone only ever unlocks Pro: allowed with View only too

    /// Handled here: returns false when the op isn't one of ours.
    static func more(_ op: String, _ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) -> Bool {
        switch op {
        case "glance": done(.success(glance()))
        case "space": space(done)
        case "clean": clean(a, s, done)
        // the phone saying whether this Mac may see its files, and answering when it's asked (PhoneFiles)
        case "phoneFiles": PhoneFiles.shared.told(s, a); done(.success([:]))
        case "phoneAnswer": PhoneFiles.shared.answered(s.id, a); done(.success([:]))
        case "aiAsks": done(.success(["asks": Asks.shared.pending.map(\.wire)]))
        case "aiAnswer":
            guard let ask = Asks.shared.answer(a["id"] as? String ?? "", a) else {
                done(.failure(RemoteError(message: "That was already answered, or the agent moved on. Nothing was changed."))); break
            }
            let what = AIAlerts.clip(ask.text, 160)
            switch a["answer"] as? String {
            case "allow": RemoteServer.shared.record(s.deviceName, "Approved for \(ask.from): \(what)")
            case "deny": RemoteServer.shared.record(s.deviceName, "Denied for \(ask.from): \(what)")
            case "reply": RemoteServer.shared.record(s.deviceName, "Replied to \(ask.from)")
            default: RemoteServer.shared.record(s.deviceName, "Answered \(ask.from)'s question")
            }
            done(.success(["from": ask.from]))
        case "clips": done(.success(["clips": clips()]))
        case "setClipboard":
            guard let t = a["text"] as? String, !t.isEmpty else { done(.failure(RemoteError(message: "Nothing to copy"))); break }
            ClipboardStore.shared.copyText(t)
            RemoteServer.shared.record(s.deviceName, "Put text on the Mac's clipboard")
            done(.success([:]))
        case "thumb": thumb(a, done)
        case "fetch": fetch(a, s, done)
        case "favorites": done(.success(["places": favorites(full: RemoteServer.shared.access(for: s.deviceID) == .full)]))
        case "open", "reveal":
            guard let p = a["path"] as? String, FileManager.default.fileExists(atPath: p) else { done(.failure(RemoteError(message: "That file is gone"))); break }
            let u = URL(fileURLWithPath: p)
            if op == "open" { NSWorkspace.shared.open(u) } else { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            RemoteServer.shared.record(s.deviceName, (op == "open" ? "Opened " : "Showed in Finder: ") + tilde(p))
            done(.success([:]))
        case "sleepDisplay", "sleepMac":
            RemoteServer.shared.record(s.deviceName, op == "sleepMac" ? "Put the Mac to sleep" : "Turned the display off")
            done(.success([:]))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {   // answer first, then sleep
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
                p.arguments = [op == "sleepMac" ? "sleepnow" : "displaysleepnow"]
                try? p.run()
            }
        case "setTheme":
            guard let id = a["id"] as? String, AppTheme.all.contains(where: { $0.id == id }) else { done(.failure(RemoteError(message: "Unknown theme"))); break }
            ThemeStore.shared.themeID = id
            RemoteServer.shared.record(s.deviceName, "Changed the Mac's theme to \(ThemeStore.shared.current.name)")
            done(.success(["theme": id]))
        case "alertSeen":
            if let id = a["id"] as? String { AlertReceipts.shared.seen(id) }
            done(.success([:]))
        case "pushRegister":            // a phone without iCloud (Android): its push token, and keep alerts for it
            Relay.shared.register(device: s.deviceID, token: a["token"] as? String, session: s)
            done(.success(["relay": true]))
        case "rename": rename(a, s, done)
        case "mkdir": mkdir(a, s, done)
        case "move", "copy": moveCopy(op, a, s, done)
        case "upload": upload(a, s, done)
        default: return false
        }
        return true
    }

    static func tilde(_ p: String) -> String { p.replacingOccurrences(of: NSHomeDirectory(), with: "~") }

    // MARK: Home dashboard

    static func glance() -> [String: Any] {
        let t = AppTime.shared
        let today = t.top(t.today, 6).map { ["id": $0.id, "name": $0.name, "secs": $0.secs] as [String: Any] }
        let todayTotal = t.today?.seconds.values.reduce(0, +) ?? 0
        let week = t.week.map { ["label": $0.label, "secs": $0.secs] as [String: Any] }

        let samples = HealthLog.shared.samples
        let dayAgo = Date().addingTimeInterval(-86_400)
        var buckets: [Int: [Double]] = [:]
        for s in samples where s.t >= dayAgo { buckets[Int(s.t.timeIntervalSince1970 / 900), default: []].append(s.bpm) }
        let heart = buckets.keys.sorted().map { k -> [String: Any] in
            let v = buckets[k]!
            return ["t": Double(k * 900), "bpm": v.reduce(0, +) / Double(v.count)]
        }
        let day = samples.filter { $0.t >= dayAgo }.map(\.bpm)

        let weekAgo = Date().addingTimeInterval(-7 * 86_400)
        let wk = samples.filter { $0.t >= weekAgo }
        var counts: [String: Int] = [:]
        for s in wk { if let n = s.top { counts[n == "VitalOS" ? "Triage" : n, default: 0] += 1 } }
        let total = Double(max(wk.count, 1))
        let hungry = counts.sorted { $0.value > $1.value }.prefix(6).map {
            ["name": $0.key, "share": Double($0.value) / total, "system": MacFacts.isSystem($0.key)] as [String: Any]
        }

        var d: [String: Any] = ["todayTotal": todayTotal, "today": today, "week": week, "heart": heart,
                                "heartAvg": day.isEmpty ? 0 : day.reduce(0, +) / Double(day.count), "heartPeak": day.max() ?? 0,
                                "beats": MacFacts.uptime / 60 * (day.isEmpty ? 70 : day.reduce(0, +) / Double(day.count)),
                                "hungry": hungry]
        d.merge(info()) { a, _ in a }
        return d
    }

    // MARK: Free Up Space

    static func space(_ done: @escaping Done) {
        DispatchQueue.global(qos: .userInitiated).async {
            let targets = Cleaner.targets().map(Cleaner.measure)
            let out = targets.map { t -> [String: Any] in
                ["id": t.id, "title": t.title, "detail": t.detail, "symbol": t.symbol, "safe": t.safe,
                 "size": t.size ?? 0, "count": t.count,
                 "parts": t.parts.prefix(80).map { ["path": $0.url.path, "name": $0.name, "size": $0.size] as [String: Any] }]
            }
            done(.success(["targets": out]))
        }
    }

    /// Only items a Free Up Space suggestion lists right now can be cleaned this way.
    static func clean(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        let want = Set((a["paths"] as? [String]) ?? [])
        guard !want.isEmpty else { done(.failure(RemoteError(message: "Pick something to clear"))); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let allowed = Set(Cleaner.targets().filter { $0.id != "trash" }.flatMap { Cleaner.resolve($0.source) }.map(\.path))
            var freed: Int64 = 0, moved = 0, failed: [String] = [], moves: [Moved] = []
            for p in want {
                guard allowed.contains(p) else { failed.append(p); continue }
                let u = URL(fileURLWithPath: p)
                let size = FS.size(of: u)
                do {
                    var at: NSURL?
                    try FileManager.default.trashItem(at: u, resultingItemURL: &at); freed += size; moved += 1
                    if let at { moves.append(Moved(from: u, to: at as URL)) }
                } catch { failed.append(p) }
            }
            Tally.trashed(moves)
            let size = ByteCountFormatter.string(fromByteCount: freed, countStyle: .file)
            RemoteServer.shared.record(s.deviceName, "Moved \(size) to the Trash (\(moved) items)")
            // "freed" is what emptying the Trash will give back: the phone says so
            done(.success(undoable(["freed": freed, "moved": moved, "failed": failed], "Moved \(size) to the Trash", moves)))
        }
    }

    // MARK: Clipboard

    static func clips() -> [[String: Any]] {
        ClipboardStore.shared.clips.prefix(50).compactMap { c in
            guard let t = c.text ?? c.files?.joined(separator: "\n") else { return nil }
            return ["id": c.id.uuidString, "kind": c.kind, "text": String(t.prefix(4000)), "date": c.date.timeIntervalSince1970,
                    "source": c.source ?? "", "pinned": c.pinned]
        }
    }

    // MARK: File manager

    static func favorites(full: Bool) -> [[String: Any]] {
        let all = allFavorites()
        return full ? all : all.filter { viewable($0["path"] as? String ?? "") }
    }

    private static func allFavorites() -> [[String: Any]] {
        let h = NSHomeDirectory()
        var out: [[String: Any]] = [["name": "Home", "path": h, "symbol": "house.fill"]]
        for (n, sym) in [("Desktop", "menubar.dock.rectangle"), ("Documents", "doc.fill"), ("Downloads", "arrow.down.circle.fill"),
                         ("Projects", "hammer.fill"), ("Pictures", "photo.fill"), ("Movies", "film.fill"), ("Music", "music.note")] {
            let p = h + "/" + n
            if FileManager.default.fileExists(atPath: p) { out.append(["name": n, "path": p, "symbol": sym]) }
        }
        let icloud = h + "/Library/Mobile Documents/com~apple~CloudDocs"
        if FileManager.default.fileExists(atPath: icloud) { out.append(["name": "iCloud Drive", "path": icloud, "symbol": "icloud.fill"]) }
        out.append(["name": "Applications", "path": "/Applications", "symbol": "square.grid.2x2.fill"])
        return out
    }

    /// Where the phone may create, move or copy things: inside your home folder, not in Library or hidden folders.
    static func writableDir(_ raw: String) -> Bool {
        let home = NSHomeDirectory()
        let p = URL(fileURLWithPath: raw).resolvingSymlinksInPath().path
        guard p == home || p.hasPrefix(home + "/") else { return false }
        let parts = p.dropFirst(home.count).split(separator: "/").map(String.init)
        if parts.contains(where: { $0.hasPrefix(".") }) { return false }
        if parts.first == "Library" && !(parts.count >= 3 && parts[1] == "Mobile Documents") { return false }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: p, isDirectory: &isDir) && isDir.boolValue
    }

    static func cleanName(_ n: String) -> String? {
        let t = n.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        return t.isEmpty || t.hasPrefix(".") || t.count > 255 ? nil : t
    }

    static func uniqueURL(_ u: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: u.path) else { return u }
        let base = u.deletingPathExtension().lastPathComponent, ext = u.pathExtension, dir = u.deletingLastPathComponent()
        for i in 2...999 {
            let c = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)")
            if !fm.fileExists(atPath: c.path) { return c }
        }
        return u
    }

    static func rename(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        guard let p = a["path"] as? String, let n = (a["name"] as? String).flatMap(cleanName), trashable(p) else {
            done(.failure(RemoteError(message: "That can't be renamed from the phone"))); return
        }
        let u = URL(fileURLWithPath: p)
        let dest = u.deletingLastPathComponent().appendingPathComponent(n)
        guard !FileManager.default.fileExists(atPath: dest.path) else { done(.failure(RemoteError(message: "Something called \(n) is already there"))); return }
        do {
            try FileManager.default.moveItem(at: u, to: dest)
            RemoteServer.shared.record(s.deviceName, "Renamed \(u.lastPathComponent) to \(n)"); Tally.count("files.renamed")
            done(.success(["entry": entry(dest)]))
        } catch { done(.failure(RemoteError(message: error.localizedDescription))) }
    }

    static func mkdir(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        guard let dir = a["dir"] as? String, writableDir(dir), let n = (a["name"] as? String).flatMap(cleanName) else {
            done(.failure(RemoteError(message: "Can't make a folder there"))); return
        }
        let u = uniqueURL(URL(fileURLWithPath: dir).appendingPathComponent(n, isDirectory: true))
        do {
            try FileManager.default.createDirectory(at: u, withIntermediateDirectories: false)
            RemoteServer.shared.record(s.deviceName, "Made folder \(tilde(u.path))")
            done(.success(["entry": entry(u)]))
        } catch { done(.failure(RemoteError(message: error.localizedDescription))) }
    }

    static func moveCopy(_ op: String, _ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        let paths = (a["paths"] as? [String]) ?? []
        guard let dir = a["dir"] as? String, writableDir(dir), !paths.isEmpty, paths.count <= 500 else {
            done(.failure(RemoteError(message: "Can't put things there"))); return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var ok: [String] = [], failed: [[String: String]] = []
            let fm = FileManager.default
            for p in paths {
                // moving takes it out of where it was, so it must be somewhere the phone may change; copying only reads
                if op == "move" && !trashable(p) { failed.append(["path": p, "error": "Protected location"]); continue }
                let src = URL(fileURLWithPath: p)
                if dir.hasPrefix(p + "/") || dir == p { failed.append(["path": p, "error": "Can't put a folder inside itself"]); continue }
                let dest = uniqueURL(URL(fileURLWithPath: dir).appendingPathComponent(src.lastPathComponent))
                do {
                    if op == "move" { try fm.moveItem(at: src, to: dest) } else { try fm.copyItem(at: src, to: dest) }
                    ok.append(dest.path)
                } catch { failed.append(["path": p, "error": error.localizedDescription]) }
            }
            Tally.count(op == "move" ? "files.moved" : "files.copied", ok.count)
            if !ok.isEmpty { RemoteServer.shared.record(s.deviceName, "\(op == "move" ? "Moved" : "Copied") \(ok.count) item\(ok.count == 1 ? "" : "s") to \(tilde(dir))") }
            done(.success(["done": ok, "failed": failed]))
        }
    }

    /// Phone → Mac, in chunks: first chunk creates the file (uniquely named) and answers an upload id; later chunks
    /// send that id and append. Only files this connection created can be appended to.
    static func upload(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        guard let b64 = a["data"] as? String, let data = Data(base64Encoded: b64) else { done(.failure(RemoteError(message: "No data"))); return }
        let fm = FileManager.default
        let last = (a["last"] as? Bool) == true
        // a later chunk: by id, or (older phones) by the exact path this connection's first chunk created
        var known: (id: String, url: URL)?
        if let id = a["upload"] as? String, let u = s.uploads[id] { known = (id: id, url: u) }
        else if let t = a["target"] as? String, let hit = s.uploads.first(where: { $0.value.path == t }) { known = (id: hit.key, url: hit.value) }
        if a["upload"] != nil || a["target"] != nil {
            guard let known, let h = FileHandle(forWritingAtPath: known.url.path) else {
                done(.failure(RemoteError(message: "Lost track of that upload"))); return
            }
            // the throwing calls: the old ones raise an exception (a crash) on a full disk or a vanished file
            do { try h.seekToEnd(); try h.write(contentsOf: data); try h.close() }
            catch { try? h.close(); s.uploads[known.id] = nil; done(.failure(RemoteError(message: "Couldn't save the rest (\(error.localizedDescription))"))); return }
            if last { s.uploads[known.id] = nil; RemoteServer.shared.record(s.deviceName, "Sent \(tilde(known.url.path)) from the iPhone") }
            done(.success(["target": known.url.path, "upload": known.id]))
            return
        }
        guard let dir = a["dir"] as? String, writableDir(dir), let n = (a["name"] as? String).flatMap(cleanName) else {
            done(.failure(RemoteError(message: "Can't save there"))); return
        }
        let u = uniqueURL(URL(fileURLWithPath: dir).appendingPathComponent(n))
        guard fm.createFile(atPath: u.path, contents: data) else { done(.failure(RemoteError(message: "Couldn't save \(n)"))); return }
        let id = UUID().uuidString
        if last { RemoteServer.shared.record(s.deviceName, "Sent \(tilde(u.path)) from the iPhone") } else { s.uploads[id] = u }
        done(.success(["target": u.path, "upload": id]))
    }

    /// Mac → phone, 4 MB at a time, so any size works without one giant message.
    static func fetch(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        guard let p = a["path"] as? String else { done(.failure(RemoteError(message: "Which file?"))); return }
        let offset = max(0, (a["offset"] as? Int) ?? 0)
        let chunk = 4 << 20
        DispatchQueue.global(qos: .userInitiated).async {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: p), (attrs[.type] as? FileAttributeType) == .typeRegular,
                  let size = (attrs[.size] as? NSNumber)?.intValue, let h = FileHandle(forReadingAtPath: p) else {
                done(.failure(RemoteError(message: "Can't read that file (folders and apps can't be sent)"))); return
            }
            guard size <= 2 << 30 else { done(.failure(RemoteError(message: "That file is over 2 GB"))); return }
            guard offset <= size else { try? h.close(); done(.failure(RemoteError(message: "That's past the end of the file"))); return }
            let data: Data
            do { try h.seek(toOffset: UInt64(offset)); data = try h.read(upToCount: chunk) ?? Data(); try h.close() }
            catch { try? h.close(); done(.failure(RemoteError(message: "Can't read that file (\(error.localizedDescription))"))); return }
            if offset == 0 { RemoteServer.shared.record(s.deviceName, "Opened \(tilde(p)) on the iPhone") }
            done(.success(["size": size, "offset": offset, "data": data.base64EncodedString(), "done": offset + data.count >= size]))
        }
    }

    static func thumb(_ a: [String: Any], _ done: @escaping Done) {
        guard let p = a["path"] as? String, FileManager.default.fileExists(atPath: p) else { done(.success([:])); return }
        let px = CGFloat(min(max((a["size"] as? Int) ?? 160, 16), 600))
        let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: p), size: CGSize(width: px, height: px), scale: 2,
                                               representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
            guard let cg = rep?.cgImage else { done(.success([:])); return }
            let bmp = NSBitmapImageRep(cgImage: cg)
            let jpg = bmp.representation(using: .jpeg, properties: [.compressionFactor: 0.72]) ?? Data()
            done(.success(["jpg": jpg.base64EncodedString()]))
        }
    }
}
