import Foundation

// The iPhone's file rules on a real disk (Android: PhoneDriveTest.kt). Runs on Linux in CI, and again on a Mac.
var bad = 0
func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
let fm = FileManager.default, day = 86_400.0
final class Rig {
    let top = fm.temporaryDirectory.appendingPathComponent("drive-\(UUID().uuidString)").resolvingSymlinksInPath(), d: PhoneDrive
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    init() {
        for n in ["Triage", "Work folder", "outside"] { try! fm.createDirectory(at: top.appendingPathComponent(n), withIntermediateDirectories: true) }
        d = PhoneDrive(roots: [.init(key: "Triage", url: top.appendingPathComponent("Triage"), symbol: "folder"), .init(key: "Work", url: top.appendingPathComponent("Work folder"), symbol: "folder")], bin: top.appendingPathComponent("bin"))
        d.now = { [unowned self] in self.clock }
    }
    @discardableResult func put(_ p: String, _ b: Data? = nil, ago: Double = 1) -> URL {
        let u = top.appendingPathComponent(p); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! (b ?? Data(p.utf8)).write(to: u); try! fm.setAttributes([.modificationDate: clock - ago * day], ofItemAtPath: u.path); return u
    }
    func ask(_ op: String, _ a: [String: Any] = [:]) -> [String: Any] { do { return try d.answer(op, a) } catch { return ["no": error.localizedDescription] } }
    func no(_ op: String, _ a: [String: Any]) -> Bool { ask(op, a)["no"] != nil }
    func names(_ p: String, hidden: Bool = false) -> Set<String> { Set((ask("list", ["path": p, "hidden": hidden])["entries"] as? [[String: Any]] ?? []).map { $0["name"] as! String }) }
    func found(_ q: String) -> [String] { (ask("search", ["q": q])["hits"] as? [[String: Any]] ?? []).map { $0["name"] as! String } }
    func text(_ p: String) -> String? { try? String(contentsOf: top.appendingPathComponent(p), encoding: .utf8) }
    func scan(_ k: String, _ a: [String: Any]) -> [String: Any] {
        _ = ask("toolScan", ["kind": k, "action": "start"].merging(a) { $1 })
        for _ in 0..<400 { let r = ask("toolScan", ["kind": k, "action": "state"]); if r["running"] as? Bool != true { return r }; usleep(20_000) }
        return [:]
    }
}

do { // nothing outside
    let r = Rig(), secret = r.put("outside/secret.txt", Data("no".utf8)); r.put("Triage/a.txt")
    try! fm.createSymbolicLink(at: r.top.appendingPathComponent("Triage/link"), withDestinationURL: secret)
    try! fm.createSymbolicLink(at: r.top.appendingPathComponent("Triage/dirlink"), withDestinationURL: r.top.appendingPathComponent("outside"))
    for p in [secret.path, "/Triage/../outside/secret.txt", "/Triage/link", "/Triage/dirlink/secret.txt", "/etc/passwd", "/outside/secret.txt", "", "/Triage/./a.txt"] {
        ok(["fetch", "thumb", "rename"].allSatisfy { r.no($0, ["path": p, "name": "z.txt"]) }, "refuses “\(p.replacingOccurrences(of: r.top.path, with: "…"))”")
    }
    ok(["move", "copy", "trash"].allSatisfy { r.no($0, ["paths": ["/Triage/dirlink/secret.txt"], "dir": "/Work"]) } && r.no("copy", ["paths": ["/Triage/a.txt"], "dir": "/Triage/dirlink"]) && r.no("upload", ["dir": "/Triage/dirlink", "name": "x", "data": "", "last": true]), "nor through a link, either way")
    ok(["../x", "a/b", "..", "", "a\0b", "a:b"].allSatisfy { r.no("rename", ["path": "/Triage/a.txt", "name": $0]) }, "no names that lead somewhere else")
    ok((try? String(contentsOf: secret, encoding: .utf8)) == "no" && r.text("Triage/a.txt") != nil, "and nothing was touched")
}
do { // looking
    let r = Rig(); r.put("Triage/a.pdf"); r.put("Triage/.hidden"); r.put("Work folder/b/c.txt")
    ok(r.names("/") == ["Triage", "Work"] && r.names("/Triage") == ["a.pdf"] && r.names("/Triage", hidden: true) == ["a.pdf", ".hidden"] && r.names("/Work") == ["b"], "lists its places and what's in them")
    let e = (r.ask("list", ["path": "/Work/b"])["entries"] as! [[String: Any]])[0]; ok(e["path"] as? String == "/Work/b/c.txt" && e["size"] as? Int == 19 && e["trashable"] as? Bool == true, "says where, how big, and what can go")
    ok(r.no("list", ["path": "/Work/nope"]) && r.no("list", ["path": "/Photos"]), "a folder that isn't there, or Photos without permission: a reason, not an empty list")
}
do { // pieces
    let r = Rig(), big = Data((0..<(PhoneDrive.piece + 1234)).map { UInt8(truncatingIfNeeded: $0 &* 31) }); r.put("Triage/big.bin", big); r.put("Triage/empty", Data())
    let a = r.ask("fetch", ["path": "/Triage/big.bin", "offset": 0]), b = r.ask("fetch", ["path": "/Triage/big.bin", "offset": PhoneDrive.piece])
    ok(Data(base64Encoded: a["data"] as! String)! + Data(base64Encoded: b["data"] as! String)! == big && a["done"] as? Bool == false && b["done"] as? Bool == true && r.ask("fetch", ["path": "/Triage/empty"])["done"] as? Bool == true, "reads a big file in pieces, whole")
    ok(Data(base64Encoded: r.ask("fetch", ["path": "/Triage/big.bin", "offset": 0, "max": 100])["data"] as! String)!.count == 100, "smaller pieces when asked")
}
do { // trash
    let r = Rig(); r.put("Triage/a.pdf", Data("old".utf8)); r.put("Work folder/x/y.txt")
    ok(r.ask("trash", ["paths": ["/Triage/a.pdf"]])["trashed"] as? [String] == ["/Triage/a.pdf"] && r.names("/Triage").isEmpty && r.names("/Trash") == ["a.pdf"], "goes to the Trash")
    r.put("Triage/a.pdf", Data("newer".utf8)); let p = (r.ask("list", ["path": "/Trash"])["entries"] as! [[String: Any]])[0]["path"] as! String
    ok(r.ask("untrash", ["paths": [p]])["done"] as? [String] == ["/Triage/a 2.pdf"] && r.text("Triage/a 2.pdf") == "old" && r.text("Triage/a.pdf") == "newer", "put back next to a newer one, not over it")
    ok(r.no("trash", ["paths": ["/Work"]]) && r.no("trash", ["paths": ["/"]]) && r.no("move", ["paths": ["/Work"], "dir": "/Triage"]), "the places themselves stay")
    _ = r.ask("trash", ["paths": ["/Work/x"]]); _ = fm; let q = (r.ask("list", ["path": "/Trash"])["entries"] as! [[String: Any]])[0]["path"] as! String
    _ = r.ask("trash", ["paths": [q]]); ok(r.names("/Trash").isEmpty, "thrown away twice is gone")
    _ = r.ask("trash", ["paths": ["/Triage/a.pdf"]]); r.d.sweep(); let kept = r.names("/Trash").count; r.clock += 31 * day; r.d.sweep(); ok(kept == 1 && r.names("/Trash").isEmpty, "emptied after 30 days, not before")
}
do { // moving
    let r = Rig(); r.put("Triage/a.txt", Data("one".utf8)); r.put("Work folder/a.txt", Data("two".utf8)); r.put("Triage/dir/x.txt")
    ok(r.ask("copy", ["paths": ["/Triage/a.txt"], "dir": "/Work"])["done"] as? [String] == ["/Work/a 2.txt"] && r.text("Work folder/a.txt") == "two" && r.text("Triage/a.txt") == "one", "copies without writing over anything")
    _ = r.ask("move", ["paths": ["/Triage/a.txt", "/Triage/dir"], "dir": "/Work"]); ok(r.text("Triage/a.txt") == nil && r.text("Work folder/a 3.txt") == "one" && r.text("Work folder/dir/x.txt") != nil, "moves files and folders")
    ok(r.no("move", ["paths": ["/Work/dir"], "dir": "/Work/dir"]) && r.no("copy", ["paths": ["/Work"], "dir": "/Work/dir"]), "never inside itself")
    ok(r.no("rename", ["path": "/Work/a.txt", "name": "a 2.txt"]) && r.ask("rename", ["path": "/Work/a.txt", "name": "b.txt"])["path"] as? String == "/Work/b.txt" && r.text("Work folder/b.txt") == "two", "renames, but not onto another")
    ok(r.ask("mkdir", ["dir": "/Work", "name": "New"])["path"] as? String == "/Work/New" && r.no("mkdir", ["dir": "/", "name": "New"]), "makes folders")
    ok(try! fm.contentsOfDirectory(atPath: r.top.appendingPathComponent("Work folder").path).allSatisfy { !$0.hasSuffix(".part") }, "nothing half-done left")
}
do { // uploads
    let r = Rig(), id = r.ask("upload", ["dir": "/Work", "name": "v.mp4", "data": Data("abc".utf8).base64EncodedString(), "last": false])["upload"] as! String
    ok(r.names("/Work", hidden: true).isEmpty, "not shown until it's whole")
    ok(r.ask("upload", ["upload": id, "data": Data("def".utf8).base64EncodedString(), "last": true])["target"] as? String == "/Work/v.mp4" && r.text("Work folder/v.mp4") == "abcdef" && r.no("upload", ["upload": id, "data": "", "last": true]), "arrives whole, once")
    ok(r.ask("upload", ["dir": "/", "name": "w.txt", "data": "", "last": true])["target"] as? String == "/Triage/w.txt", "with nowhere picked, to Triage's own folder")
    _ = r.ask("upload", ["dir": "/Work", "name": "z", "data": "", "last": false]); r.clock += 7200; r.d.sweep(); ok(try! fm.contentsOfDirectory(atPath: r.top.appendingPathComponent("bin").path).isEmpty, "one stopped halfway doesn't stay")
}
do { // duplicates
    let r = Rig(), x = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0) }); var y = x; y[150_000] = 9
    r.put("Triage/one.jpg", x, ago: 9); r.put("Work folder/one.jpg", x, ago: 3); r.put("Work folder/two.jpg", y); r.put("Triage/three.jpg", x, ago: 1); r.put("Triage/.h.jpg", x)
    func g(_ mb: Double) -> [[String]] { (r.scan("dupes", ["minMB": mb])["groups"] as? [[[String: Any]]] ?? []).map { $0.map { $0["path"] as! String } } }
    ok(g(0.2) == [["/Triage/one.jpg", "/Work/one.jpg", "/Triage/three.jpg"]], "only files that match byte for byte, oldest first")
    _ = r.ask("trash", ["paths": ["/Work/one.jpg", "/Triage/three.jpg"]]); ok(g(0.2).isEmpty, "what's in the Trash isn't a copy")
    r.put("Triage/old.mov", Data(count: 2_000_000), ago: 800); r.put("Triage/new.mov", Data(count: 2_000_000), ago: 9)
    ok((r.scan("forgotten", ["months": 12, "minMB": 1])["items"] as? [[String: Any]])?.map { $0["path"] as! String } == ["/Triage/old.mov"], "big files nobody's changed in a year")
}
do { // the same folder picked twice, one inside another, and one by another name: each file is met once
    let r = Rig(), x = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0) })
    r.put("Work folder/only.jpg", x, ago: 800); r.put("Work folder/in/deep.jpg", Data(count: 400_000), ago: 800)
    try! fm.createSymbolicLink(at: r.top.appendingPathComponent("alias"), withDestinationURL: r.top.appendingPathComponent("Work folder"))
    func root(_ k: String, _ p: String) -> PhoneDrive.Root { .init(key: k, url: r.top.appendingPathComponent(p), symbol: "folder") }
    func dupes(_ root: String = "/") -> [[String]] { (r.scan("dupes", ["minMB": 0.1, "root": root])["groups"] as? [[[String: Any]]] ?? []).map { $0.map { $0["path"] as! String } } }
    for (w, more) in [("twice", [root("Work 2", "Work folder")]), ("inside another", [root("in", "Work folder/in")]), ("by another name", [root("alias", "alias")])] {
        for all in [[root("Triage", "Triage"), root("Work", "Work folder")] + more, more + [root("Triage", "Triage"), root("Work", "Work folder")]] {
            r.d.roots = all
            ok(dupes().isEmpty, "a folder picked \(w): no file is its own duplicate")
            ok(r.found("only").count == 1 && r.found("deep").count == 1 && (r.scan("forgotten", ["months": 12, "minMB": 0.1])["items"] as? [Any])?.count == 2, "… and searches and clean-up show each file once")
            ok((r.ask("phoneSpace")["kinds"] as? [[String: Any]])?.first?["count"] as? Int == 2, "… and count it once")
        }
    }
    r.put("Work folder/in/copy.jpg", x, ago: 3); r.d.roots = [root("Triage", "Triage"), root("in", "Work folder/in"), root("Work", "Work folder")]
    ok(dupes() == [["/Work/only.jpg", "/Work/in/copy.jpg"]], "a real copy is still found")
    try! fm.linkItem(at: r.top.appendingPathComponent("Work folder/only.jpg"), to: r.top.appendingPathComponent("Work folder/second name.jpg"))
    ok(dupes().map(\.count) == [2], "one file under two names is one file")
}
do { // plain words
    let r = Rig(); r.put("Triage/trip.mp4", Data(count: 3000), ago: 2); r.put("Work folder/film.mkv", Data(count: 9000), ago: 60); r.put("Triage/tax.pdf", ago: 20); r.put("Triage/Screenshots/Screenshot_1.png", ago: 3); r.put("Work folder/beach.jpg", ago: 40)
    ok(r.found("largest videos") == ["film.mkv", "trip.mp4"] && r.found("videos in Work") == ["film.mkv"] && r.found("screenshots this week") == ["Screenshot_1.png"] && r.found("pdfs from last month") == ["tax.pdf"], "“largest videos”, “videos in Work”, “screenshots this week”, “pdfs from last month”")
    ok(r.found("tax") == ["tax.pdf"] && r.found("videos over 5 kb") == ["film.mkv"] && r.found("big videos").isEmpty && r.found("files older than 1 month") == ["beach.jpg", "film.mkv"], "“tax”, “videos over 5 kb”, “files older than 1 month”")
}
print("failed \(bad)"); exit(bad == 0 ? 0 : 1)
