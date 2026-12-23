import CryptoKit
import Photos
import UIKit

/// The photo library as a place in This iPhone: "/Photos/Videos/.<id>/IMG_1.MOV". Photos keeps its own names and its own
/// Recently Deleted, and iOS asks the person before anything is deleted. Never on the main thread.
final class PhotoShelf: PhonePhotos {
    static var allowed: Bool { [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }
    private static let albums = ["All", "Videos", "Screenshots", "Favorites"]
    /// The newest this many are listed; asking in plain words finds the rest.
    private static let most = 3000

    private func assets(_ album: String = "All", _ more: NSPredicate? = nil, limit: Int = 0) -> [PHAsset] {
        let o = PHFetchOptions()
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        o.fetchLimit = limit
        var p = more.map { [$0] } ?? []
        switch album {
        case "Videos": p.append(NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue))
        case "Screenshots": p.append(NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue))
        case "Favorites": p.append(NSPredicate(format: "isFavorite == YES"))
        default: break
        }
        if !p.isEmpty { o.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: p) }
        let r = PHAsset.fetchAssets(with: o)
        var out: [PHAsset] = []; out.reserveCapacity(r.count)
        r.enumerateObjects { a, _, _ in if a.mediaType == .image || a.mediaType == .video { out.append(a) } }
        return out
    }

    /// The file behind a picture as the person sees it (an edited one if there is one).
    private func resource(_ a: PHAsset) -> PHAssetResource? {
        let r = PHAssetResource.assetResources(for: a)
        return a.mediaType == .video ? r.first { $0.type == .fullSizeVideo } ?? r.first { $0.type == .video } : r.first { $0.type == .fullSizePhoto } ?? r.first { $0.type == .photo }
    }
    private func original(_ a: PHAsset) -> PHAssetResource? { PHAssetResource.assetResources(for: a).first { $0.type == .photo || $0.type == .video } }
    private func size(_ r: PHAssetResource?) -> Int { r.flatMap { $0.responds(to: NSSelectorFromString("fileSize")) ? ($0.value(forKey: "fileSize") as? NSNumber)?.intValue : nil } ?? 0 }

    private func entry(_ a: PHAsset, _ album: String) -> [String: Any]? {
        guard let r = resource(a) else { return nil }
        var name = original(a)?.originalFilename ?? r.originalFilename
        let e = (r.originalFilename as NSString).pathExtension        // an edited HEIC can really be a JPEG
        if !e.isEmpty, (name as NSString).pathExtension.lowercased() != e.lowercased() { name = (name as NSString).deletingPathExtension + "." + e }
        name = name.replacingOccurrences(of: "/", with: "-")
        return ["name": name, "path": "/Photos/\(album)/.\(a.localIdentifier.replacingOccurrences(of: "/", with: "~"))/\(name)", "dir": false, "size": size(r),
                "modified": (a.creationDate ?? .distantPast).timeIntervalSince1970, "trashable": a.canPerform(.delete)]
    }

    private func asset(_ path: String) throws -> PHAsset {
        guard let id = path.split(separator: "/").first(where: { $0.hasPrefix(".") }).map({ String($0.dropFirst()).replacingOccurrences(of: "~", with: "/") }),
              let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { throw PhoneRefusal("That isn't in Photos any more") }
        return a
    }

    func list(_ path: String) throws -> [[String: Any]] {
        let p = path.split(separator: "/").map(String.init)
        guard p.count > 1 else { return Self.albums.map { ["name": $0, "path": "/Photos/\($0)", "dir": true, "trashable": false] } }
        guard Self.albums.contains(p[1]) else { throw PhoneRefusal("That album isn't there any more") }
        return assets(p[1], limit: Self.most).compactMap { entry($0, p[1]) }
    }

    func search(_ w: PhoneDrive.Wanted, limit: Int) throws -> [[String: Any]] {
        guard w.kinds.isEmpty || !w.kinds.isDisjoint(with: ["photos", "videos"]) else { return [] }
        var p: [NSPredicate] = []
        if let s = w.since { p.append(NSPredicate(format: "creationDate >= %@", s as NSDate)) }
        if let u = w.until { p.append(NSPredicate(format: "creationDate < %@", u as NSDate)) }
        if w.kinds == ["photos"] { p.append(NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)) }
        if w.kinds == ["videos"] { p.append(NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)) }
        let shots = w.words.contains("screenshot"), words = w.words.filter { $0 != "screenshot" }
        var out: [[String: Any]] = [], looked = 0
        for a in assets(shots ? "Screenshots" : "All", p.isEmpty ? nil : NSCompoundPredicate(andPredicateWithSubpredicates: p)) {
            looked += 1
            // a name or a size means asking about each one: 20,000 is a few seconds
            if looked > PhoneDrive.most || (!w.bySize && w.minBytes == 0 && out.count >= limit) { break }
            guard let e = entry(a, "All"), let name = (e["name"] as? String)?.lowercased() else { continue }
            let x = (name as NSString).pathExtension
            if words.allSatisfy({ name.contains($0) }), w.exts.isEmpty || w.exts.contains(x == "jpeg" ? "jpg" : x), (e["size"] as? Int ?? 0) >= w.minBytes { out.append(e) }
        }
        if w.bySize { out.sort { ($0["size"] as? Int ?? 0) > ($1["size"] as? Int ?? 0) } }
        return Array(out.prefix(limit))
    }

    func thumb(_ path: String, _ size: Int) -> Data? {
        guard let a = try? asset(path) else { return nil }
        let o = PHImageRequestOptions(); o.isSynchronous = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = true
        var d: Data?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: size, height: size), contentMode: .aspectFill, options: o) { i, _ in d = i?.jpegData(compressionQuality: 0.8) }
        return d
    }

    // MARK: Reading

    private let gate = NSLock()
    private var out: [String: URL] = [:]
    private static let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("From Photos", isDirectory: true)

    /// The picture or video as a file (from iCloud, if that's where it is). Kept until it's been read to the end.
    func file(_ path: String) throws -> URL {
        if let u = gate.withLock({ out[path] }), FileManager.default.fileExists(atPath: u.path) { return u }
        let a = try asset(path)
        guard let r = resource(a) else { throw PhoneRefusal("Photos couldn't hand that over") }
        let dir = Self.tmp.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = dir.appendingPathComponent((path as NSString).lastPathComponent), o = PHAssetResourceRequestOptions(); o.isNetworkAccessAllowed = true
        let done = DispatchSemaphore(value: 0); var why: Error?
        PHAssetResourceManager.default().writeData(for: r, toFile: u, options: o) { why = $0; done.signal() }
        done.wait()
        if why != nil { try? FileManager.default.removeItem(at: dir); throw PhoneRefusal("Couldn't get that from iCloud. Check the iPhone's connection.") }
        gate.withLock { out[path] = u }
        return u
    }

    func fetch(_ path: String, _ offset: Int, _ max: Int) throws -> [String: Any] {
        let u = try file(path), h = try FileHandle(forReadingFrom: u); defer { try? h.close() }
        let size = Int(try h.seekToEnd()); try h.seek(toOffset: UInt64(min(offset, size)))
        let d = try h.read(upToCount: max) ?? Data(), done = offset + d.count >= size
        if done { gate.withLock { out[path] = nil }; try? FileManager.default.removeItem(at: u.deletingLastPathComponent()) }
        return ["data": d.base64EncodedString(), "size": size, "done": done]
    }

    static func sweep() { try? FileManager.default.removeItem(at: tmp) }

    // MARK: Changing

    func trash(_ paths: [String]) throws -> [String] {
        let a = paths.compactMap { p in (try? asset(p)).map { (p, $0) } }
        guard !a.isEmpty else { throw PhoneRefusal("Those aren't in Photos any more") }
        do { try PHPhotoLibrary.shared().performChangesAndWait { PHAssetChangeRequest.deleteAssets(a.map(\.1) as NSArray) } }
        catch { throw PhoneRefusal("Nothing was deleted: iOS asks on the iPhone, and it wasn't allowed there.") }
        return a.map(\.0)
    }

    func add(_ file: URL) throws -> String {
        var id: String?
        do {
            try PHPhotoLibrary.shared().performChangesAndWait {
                let r = PhoneDrive.kind(file.lastPathComponent) == "videos" ? PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file) : PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: file)
                id = r?.placeholderForCreatedAsset?.localIdentifier
            }
        } catch { throw PhoneRefusal("Photos couldn't take “\(file.lastPathComponent)”") }
        guard let id, let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject, let e = entry(a, "All") else { return "/Photos/All" }
        return e["path"] as? String ?? "/Photos/All"
    }

    // MARK: Looking for what can go

    /// The same shape and size first, then every byte. Pictures still in iCloud aren't pulled down just to compare.
    func dupes(over: Int, say: (String) -> Void, stop: () -> Bool) -> [[[String: Any]]] {
        say("Looking through Photos…")
        let like = Dictionary(grouping: assets()) { "\($0.mediaType.rawValue)-\($0.pixelWidth)x\($0.pixelHeight)-\(Int($0.duration * 10))" }.values.filter { $0.count > 1 }
        var by: [String: [PHAsset]] = [:], n = 0
        for g in like { for a in g { if stop() { return [] }; n += 1; if n % 100 == 0 { say("Looked at \(n) photos and videos…") }
            let s = size(original(a)); if s >= over { by["\(a.pixelWidth)x\(a.pixelHeight)-\(s)", default: []].append(a) } } }
        var out: [[[String: Any]]] = []
        for g in by.values where g.count > 1 {
            var same: [String: [PHAsset]] = [:]
            for a in g { if stop() { return out }; say("Comparing \(original(a)?.originalFilename ?? "photos")…"); if let h = hash(original(a)) { same[h, default: []].append(a) } }
            for s in same.values where s.count > 1 { out.append(s.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }.compactMap { entry($0, "All") }) }
        }
        return out.filter { $0.count > 1 }
    }

    private func hash(_ r: PHAssetResource?) -> String? {
        guard let r else { return nil }
        let o = PHAssetResourceRequestOptions(), done = DispatchSemaphore(value: 0); o.isNetworkAccessAllowed = false
        var h = SHA256(), bad = false
        PHAssetResourceManager.default().requestData(for: r, options: o, dataReceivedHandler: { h.update(data: $0) }, completionHandler: { bad = $0 != nil; done.signal() })
        done.wait()
        return bad ? nil : Data(h.finalize()).base64EncodedString()
    }

    func big(over: Int, before: Date) -> [[String: Any]] {
        assets("All", NSPredicate(format: "creationDate < %@", before as NSDate)).prefix(PhoneDrive.most).compactMap { a in
            guard let e = entry(a, "All"), let s = e["size"] as? Int, s >= over else { return nil }
            return ["path": e["path"]!, "size": s, "used": e["modified"]!]
        }
    }

    func kinds() -> [(kind: String, count: Int)] {
        [("photos", PHAsset.fetchAssets(with: .image, options: nil).count), ("videos", PHAsset.fetchAssets(with: .video, options: nil).count)]
    }
}
