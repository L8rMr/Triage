import XCTest
import UserNotifications
import Photos
import SwiftUI
import UIKit
@testable import Triage

/// Run inside the real app in the simulator (CI: "iPhone app compiles"), so the app opening at all is part of the test.
final class TriageTests: XCTestCase {
    @MainActor func testAppOpensAndStaysOpen() async throws {
        try await Task.sleep(for: .seconds(3))
        XCTAssertFalse(UIApplication.shared.connectedScenes.isEmpty)
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        XCTAssertNotNil(windows.first?.rootViewController)
    }

    // MARK: Pairing, against the vectors the Mac, the PC, and Android use

    func testPairingMath() { XCTAssertEqual(Cpace.selfCheck(), 0) }

    // MARK: Files: whose they are, and narrowing them down

    func testPathsOnAPC() {
        XCTAssertEqual(FilePath.name(#"C:\Users\alex\Downloads"#), "Downloads"); XCTAssertEqual(FilePath.up(#"C:\Users\alex\Downloads\a.zip"#), #"C:\Users\alex\Downloads"#)
        XCTAssertEqual(FilePath.name(#"C:\"#), "C:"); XCTAssertEqual(FilePath.up(#"C:\Users"#), #"C:\"#); XCTAssertEqual(FilePath.up(#"C:\"#), #"C:\"#)
        XCTAssertEqual(FilePath.name("/Users/alex/Downloads"), "Downloads"); XCTAssertEqual(FilePath.up("/Users/alex/a.txt"), "/Users/alex"); XCTAssertEqual(FilePath.name("/Users/alex/a\\b.txt"), "a\\b.txt")
    }
    func testFilters() {
        XCTAssertEqual(FileFilter().asked(" plan "), "plan")
        let f = FileFilter(kind: "video", when: "this week", size: "over 100 mb", order: "largest"); XCTAssertEqual(f.asked("beach in downloads"), "largest video over 100 mb this week beach in downloads")
        let w = PhoneDrive.understand(f.asked("beach")); XCTAssertEqual(w.kinds, ["videos"]); XCTAssertEqual(w.minBytes, 100_000_000); XCTAssertEqual(w.words, ["beach"]); XCTAssertNotNil(w.since); XCTAssertTrue(w.bySize)
        // every one of them means something to this phone: nothing is left over as a word to look for
        for (k, _) in FileFilter.kinds(phone: true) + FileFilter.whens(phone: true) + FileFilter.sizes + FileFilter.orders { let w = PhoneDrive.understand(k); XCTAssertEqual(w.words, k == "screenshot" ? ["screenshot"] : [], k) }
    }

    // MARK: This iPhone's files (the folder rules are in Tools/phone-drive; this is the real photo library)

    func testPhotos() async throws {
        try XCTSkipUnless(PhotoShelf.allowed, "Photos isn't allowed in this simulator")
        let top = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), own = top.appendingPathComponent("own")
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: top) }
        let d = PhoneDrive(roots: [.init(key: "Triage", url: own, symbol: "folder")], bin: top.appendingPathComponent("bin")), shelf = PhotoShelf()
        d.photos = shelf
        // a picture nobody else has, bigger than the smallest that counts
        let img = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 700)).image { c in for i in 0..<4000 { UIColor(hue: .random(in: 0...1), saturation: 1, brightness: 1, alpha: 1).setFill(); c.fill(CGRect(x: (i * 37) % 900, y: (i * 91) % 700, width: 23, height: 17)) } }
        let png = img.pngData()!, half = png.count / 2
        func ask(_ op: String, _ a: [String: Any] = [:]) async throws -> [String: Any] {
            try await withCheckedThrowingContinuation { k in DispatchQueue.global().async { do { k.resume(returning: try d.answer(op, a)) } catch { k.resume(throwing: error) } } }
        }
        func names(_ p: String) async throws -> [[String: Any]] { try await ask("list", ["path": p])["entries"] as? [[String: Any]] ?? [] }
        let before = try await names("/Photos/All").count
        var at: [String] = []
        for _ in 0..<2 {      // sent the way a computer sends one, in two pieces, twice over
            let u = try await ask("upload", ["dir": "/Photos/All", "name": "triage test.png", "data": png[..<half].base64EncodedString(), "last": false])["upload"] as! String
            at.append(try await ask("upload", ["upload": u, "data": png[half...].base64EncodedString(), "last": true])["target"] as! String)
        }
        let now = try await names("/Photos/All")
        XCTAssertEqual(now.count, before + 2); XCTAssertTrue(now.contains { $0["path"] as? String == at[0] && ($0["size"] as? Int) == png.count }, "listed, with its size")
        var got = Data(), done = false
        while !done { let r = try await ask("fetch", ["path": at[0], "offset": got.count, "max": 100_000]); got += Data(base64Encoded: r["data"] as! String)!; done = r["done"] as! Bool }
        XCTAssertEqual(got, png, "comes back byte for byte")
        let small = try await ask("thumb", ["path": at[0], "size": 80])["jpg"] as? String ?? ""
        XCTAssertNotNil(UIImage(data: Data(base64Encoded: small) ?? Data()), "has a small picture")
        let hits = try await ask("search", ["q": "photos from today"])["hits"] as? [Any] ?? []
        XCTAssertFalse(hits.isEmpty)
        let copied = try await ask("copy", ["paths": [at[0]], "dir": "/Triage"])["done"] as? [String]
        XCTAssertEqual(try Data(contentsOf: own.appendingPathComponent((copied![0] as NSString).lastPathComponent)), png, "copies out of Photos whole")
        _ = try await ask("toolScan", ["kind": "dupes", "action": "start", "minMB": 0.01, "root": "/Photos"])
        var s: [String: Any] = ["running": true]
        for _ in 0..<150 where s["running"] as? Bool == true { try await Task.sleep(for: .milliseconds(200)); s = try await ask("toolScan", ["kind": "dupes", "action": "state"]) }
        let groups = s["groups"] as? [[[String: Any]]] ?? []
        XCTAssertTrue(groups.contains { Set($0.compactMap { $0["path"] as? String }).isSuperset(of: at) }, "the two are duplicates: \(groups.count) groups")
        for g in groups { XCTAssertEqual(Set(g.compactMap { $0["size"] as? Int }).count, 1) }
        for (op, a) in [("move", ["paths": [at[0]], "dir": "/Triage"] as [String: Any]), ("rename", ["path": at[0], "name": "x.png"]), ("fetch", ["path": "/Photos/All/.nope/x.jpg"])] { do { _ = try await ask(op, a); XCTFail("\(op) should say no") } catch {} }
    }

    /// Adding the same folder again says so, and a folder can be taken off the list without touching what's in it.
    func testPickedFolders() throws {
        let s = PhoneShare.shared, was = s.folders.map(\.name), top = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), a = top.appendingPathComponent("Receipts"), b = top.appendingPathComponent("more/Receipts")
        for d in [a, b] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); try Data("x".utf8).write(to: d.appendingPathComponent("a.txt")) }
        defer { for n in s.folders.map(\.name) where !was.contains(n) { s.remove(n) }; try? FileManager.default.removeItem(at: top) }
        XCTAssertNil(s.add(a)); XCTAssertEqual(s.folders.map(\.name), was + ["Receipts"]); XCTAssertNotNil(s.picked("/Receipts"))
        XCTAssertEqual(s.add(a), "“Receipts” is already here."); XCTAssertEqual(s.add(PhoneShare.own), "“Triage” is already here.")
        XCTAssertEqual(s.folders.count, was.count + 1, "not added twice")
        XCTAssertNil(s.add(b)); XCTAssertEqual(s.folders.last?.name, "Receipts 2", "another folder with the same name is fine")
        XCTAssertNotNil(try s.drive.answer("list", ["path": "/Receipts"])["entries"])
        s.remove("Receipts"); XCTAssertEqual(s.folders.map(\.name), was + ["Receipts 2"])
        XCTAssertThrowsError(try s.drive.answer("list", ["path": "/Receipts"]), "gone from the list, gone from reach")
        XCTAssertEqual(try String(contentsOf: a.appendingPathComponent("a.txt"), encoding: .utf8), "x", "its files stay")
        let saved = try JSONDecoder().decode([PhoneShare.Folder].self, from: XCTUnwrap(UserDefaults.standard.data(forKey: "phone.folders")))
        XCTAssertEqual(saved.map(\.name), was + ["Receipts 2"], "and stays gone next time")
        XCTAssertNil(s.picked("/Triage")); XCTAssertNil(s.picked("/Photos"))
    }

    func testSharingIsThePhonesChoice() {
        XCTAssertFalse(Sharing.off.allows("list")); XCTAssertTrue(Sharing.look.allows("fetch")); XCTAssertFalse(Sharing.look.allows("trash")); XCTAssertFalse(Sharing.look.allows("upload"))
        XCTAssertTrue(Sharing.full.allows("trash")); XCTAssertFalse(Sharing.full.allows("quitApp"))
        XCTAssertEqual(PhoneShare.shared.sharing, .off, "off until it's turned on here")
    }

    // MARK: Wording

    func testConnectionStepsArePlain() {
        for s in ["Trying a fast internet link (QUIC) to 1.2.3.4", "Asking Triage's introducer to knock on the computer's door",
                  "Asking the computer through iCloud to open a door", "Something new"] {
            for bad in ["QUIC", "door", "knock", "introducer", "iCloud", "1.2.3.4"] {
                XCTAssertFalse(ConnWords.step(s, "Lich").contains(bad), "\(s) says \(bad)")
            }
        }
        XCTAssertEqual(ConnWords.step("Looking on this Wi-Fi", "Lich"), "Looking for Lich on this Wi-Fi")
    }

    func testConnectionLogIsPlain() {
        XCTAssertEqual(ConnWords.log("Connected over Internet (QUIC)"), "Connected over the internet")
        XCTAssertEqual(ConnWords.log("Internet (QUIC): No answer from 1.2.3.4"), "No answer over the internet")
        XCTAssertEqual(ConnWords.log("Disconnected"), "Disconnected")
    }

    // MARK: App lock

    func testLockAsksAfterAMinuteAway() {
        XCTAssertFalse(LockRule.ask(on: false, away: nil))
        XCTAssertTrue(LockRule.ask(on: true, away: nil))
        XCTAssertFalse(LockRule.ask(on: true, away: 5))
        XCTAssertTrue(LockRule.ask(on: true, away: 60))
        XCTAssertTrue(LockRule.ask(on: true, away: -1))
    }

    // MARK: Home

    func testHomeSaysItInOneSentence() {
        func s(_ needs: Int = 0, on: Bool = true, read: Bool = true, busy: String? = nil) -> String { HomeWords.sentence(name: "Lich", needs: needs, connected: on, reading: read, busy: busy) }
        XCTAssertEqual(s(), "Lich is on and doing well.")
        XCTAssertEqual(s(1), "1 thing needs you."); XCTAssertEqual(s(2, on: false), "2 things need you.")
        XCTAssertEqual(s(on: false), "Lich isn't connected right now."); XCTAssertEqual(s(read: false), "Checking on Lich…")
        XCTAssertEqual(s(busy: "Chrome"), "Lich is busy with Chrome."); XCTAssertEqual(s(busy: ""), "Lich is on and busy.")
        XCTAssertEqual(HomeWords.memory(23.48 * 1_073_741_824, 36 * 1_073_741_824), "23 of 36 GB")
        XCTAssertEqual(HomeWords.pulse(77), "Calm"); XCTAssertEqual(HomeWords.pulse(180), "Working hard")
    }

    /// A tool hidden before it was renamed stays hidden, and people's own words find tools.
    func testToolsKeepTheirNames() {
        XCTAssertEqual(ToolIDs.fixed(["tool.Sound Mixer", "tool.PDF Editor", "home.battery", "tool.dupes", "tool.GPU, Fans, and Sensors"]),
                       ["tool.sound", "tool.pdf", "home.battery", "tool.dupes", "tool.sensors"])
        XCTAssertEqual(Set(ToolDef.all.map(\.id)).count, ToolDef.all.count, "no two tools share a name")
        for g in ToolDef.groups { XCTAssertFalse(ToolDef.all.filter { $0.group == g }.isEmpty) }
        XCTAssertTrue(ToolDef.all.allSatisfy { ToolDef.groups.contains($0.group) })
        for (q, id) in [("sign", "pdf"), ("slow", "apps"), ("full", "space"), ("hot", "sensors"), ("mute", "sound"), ("copies", "dupes"), ("wi-fi", "wifi")] {
            XCTAssertTrue(ToolDef.find(q, in: ToolDef.all).contains { $0.id == id }, "“\(q)” should find \(id)")
        }
        XCTAssertEqual(ToolDef.find("volume", in: ToolDef.all).first?.id, "sound")
    }

    func testDuplicatesNeverLoseTheLastCopy() {
        XCTAssertTrue(DupRule.canMark("a", group: ["a", "b"], marked: []))
        XCTAssertFalse(DupRule.canMark("a", group: ["a", "b"], marked: ["b"]))
        XCTAssertFalse(DupRule.canMark("c", group: ["a", "b", "c"], marked: ["a", "b"]))
    }

    func testAlertsAreWrittenDown() throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "alerts.test")); d.removePersistentDomain(forName: "alerts.test"); defer { d.removePersistentDomain(forName: "alerts.test") }
        let l = AlertLog(store: d), now = Date()
        l.add(id: "ask-p-1", title: "Claude Code wants to run a command", body: "", computer: "Lich", at: now.addingTimeInterval(-56 * 60))
        l.add(id: "ask-p-2", title: "Codex asked", body: "", computer: "Lich", at: now)
        l.add(id: "ask-p-3", title: "Codex asked", body: "", computer: "Lich", at: now)
        l.add(id: "ask-p-3", title: "again", body: "", computer: "Lich", at: now)
        l.add(id: "watch-disk-1", title: "Low on space", body: "", computer: "Lich", at: now.addingTimeInterval(-10))
        XCTAssertEqual(l.all.count, 4, "one line for each")
        l.settle("ask-p-2", "approved"); l.over("ask-p-2")
        XCTAssertEqual(l.all.first { $0.id == "ask-p-2" }?.end, "approved", "how you answered stays")
        l.still(["ask-p-3"], on: "Lich", now: now)
        XCTAssertEqual(l.all.first { $0.id == "ask-p-1" }?.end, "over"); XCTAssertNil(l.all.first { $0.id == "ask-p-3" }?.end)
        XCTAssertEqual(AlertLog(store: d).all, l.all, "still there next time")
        l.clear(); XCTAssertEqual(l.all.map(\.id), ["ask-p-3"], "a question still waiting isn't cleared")
    }

    /// A tapped notification always opens something, whatever it knows about itself.
    func testATappedNotificationAlwaysOpensSomething() {
        let now = Date(), t = now.timeIntervalSince1970
        func a(_ id: String, _ ago: Double, _ end: String? = nil, _ computer: String = "Lich") -> LoggedAlert { .init(id: id, t: t - ago, title: "Claude Code needs you", body: "Which one?", computer: computer, end: end) }
        func open(_ id: String, _ c: String?, _ log: [LoggedAlert]) -> [String] { let o = AlertCenter.target(id: id, computer: c, log: log, now: now); return [o.id, o.computer] }
        XCTAssertEqual(open("alert-1", "Lich", []), ["alert-1", "Lich"], "it knows what it is")
        XCTAssertEqual(open("x", nil, [a("watch-disk-1", 10), a("ask-p-1", 20, "approved"), a("alert-2", 30), a("alert-3", 40)]), ["alert-2", "Lich"], "iCloud's own words: the newest one still open")
        XCTAssertEqual(open("x", "", [a("alert-2", 7200)]), [AskCenter.Open.list, ""], "too old to be the one tapped")
        XCTAssertEqual(open("x", nil, []), [AskCenter.Open.list, ""], "nothing known: the Alerts page")
    }

    func testPlansInWords() {
        XCTAssertEqual(PlanWords.title(.trial(1, on: nil)), "Free trial, 1 day left"); XCTAssertTrue(PlanWords.Plan.trial(3, on: "Lich").sells)
        XCTAssertFalse(PlanWords.Plan.full(nil).sells); XCTAssertFalse(PlanWords.Plan.over(on: "Lich").unlocked)
        XCTAssertEqual(UndoWords.result(back: 3, stuck: 0), "Put back 3 files"); XCTAssertTrue(UndoWords.result(back: 0, stuck: 2).hasPrefix("Nothing put back. 2 couldn't be"))
    }

    /// White or near-black on a button, whichever reads: the look's own greens, and any color picked in Settings.
    func testButtonWordsCanBeRead() {
        func white(_ v: UInt32) -> Bool { Readable.whiteReads(on: Readable.luminance(Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)) }
        XCTAssertTrue(white(0x0A7357)); XCTAssertFalse(white(0x2CCB9B)); XCTAssertFalse(white(0xFFD60A)); XCTAssertTrue(white(0x1C1C1E)); XCTAssertTrue(white(0xB93A1C)); XCTAssertFalse(white(0xFF7A5C))
    }

    func testAttentionPicksOneThing() {
        XCTAssertNil(Attention.pick(diskUsed: 0.5, memUsed: 0.5, topApp: "Chrome", battery: 80, onPower: false))
        XCTAssertEqual(Attention.pick(diskUsed: 0.95, memUsed: 0.95, topApp: nil, battery: 8, onPower: false), .battery(percent: 8))
        XCTAssertEqual(Attention.pick(diskUsed: 0.95, memUsed: 0.95, topApp: nil, battery: 8, onPower: true), .disk(usedPercent: 95))
        XCTAssertEqual(Attention.pick(diskUsed: 0.5, memUsed: 0.93, topApp: "Chrome", battery: nil, onPower: true), .memory(app: "Chrome"))
    }

    func testMemoryIsCountedInTwentyFours() {
        XCTAssertEqual(Fmt.mem(17_179_869_184), "16 GB")
    }

    // MARK: What the computer sends

    func testReadingFromAnOlderComputerStillDecodes() throws {
        let j = #"{"t":1,"bpm":72,"cpu":12,"memUsed":8589934592,"memTotal":17179869184,"diskFree":1000,"diskTotal":4000}"#
        let v = try JSONDecoder().decode(Vitals.self, from: Data(j.utf8))
        XCTAssertEqual(v.memFraction, 0.5, accuracy: 0.001)
        XCTAssertEqual(v.diskFreeFraction, 0.25, accuracy: 0.001)
        XCTAssertNil(v.battery)
    }
}

extension TriageTests {
    func testAReportFromTheComputerDecodes() {
        let r: ReportR? = decode(["headline": "Running fine", "tone": "ok", "live": 2.0, "sections": [["title": "Fans", "note": "", "rows": [
            ["id": "f", "title": "Fan", "sub": "", "value": "1420 rpm", "tone": "plain", "bar": 0.1],
            ["id": "c", "title": "Cache", "act": ["id": "cache:chrome", "label": "Clear", "ask": "Clear it?", "danger": false]]] as [[String: Any]]] as [String: Any]]] as [String: Any])
        XCTAssertEqual(r?.sections.first?.rows.count, 2)
        XCTAssertEqual(r?.sections.first?.rows.last?.act?.id, "cache:chrome")
    }

    func testTheComputersSound() { XCTAssertEqual(SoundCheck.run(), []) }

    func testAlertsYouPick() {
        let r: ReportR? = decode(["headline": "Watching 1 thing", "tone": "ok", "live": 5.0, "sections": [["title": "Tell me when", "note": "", "rows": [
            ["id": "cpu", "title": "The processor is busy", "sub": "12% right now", "value": "", "tone": "plain", "on": true, "flip": "on:cpu:0",
             "picks": [["label": "Over", "value": "90%", "options": [["id": "limit:cpu:90", "label": "90%"]]]] as [[String: Any]]]] as [[String: Any]]] as [String: Any]]] as [String: Any])
        XCTAssertEqual(r?.sections.first?.rows.first?.on, true)
        XCTAssertEqual(r?.sections.first?.rows.first?.picks?.first?.options.first?.id, "limit:cpu:90")
        XCTAssertEqual(AlertPage.of("watch-cpu-1f"), .apps)
        XCTAssertEqual(AlertPage.of("watch-disk-1f"), .space)
        XCTAssertEqual(AlertPage.of("watch-net-1f"), .alerts)
        XCTAssertNil(AlertPage.of("alert-1"))
        XCTAssertNil(AlertPage.of("ask-p-1"))
    }

    // MARK: Answering an AI agent

    func testOnlyAShortRequestCanBeApprovedFromTheNotification() {
        XCTAssertEqual(AskRule.category("ask-p-1"), "TRIAGE_ASK_P")
        XCTAssertEqual(AskRule.category("ask-l-1"), "TRIAGE_ASK_L")
        XCTAssertEqual(AskRule.category("ask-c-1"), "TRIAGE_ASK_L")
        XCTAssertEqual(AskRule.category("ask-zzz"), "TRIAGE_ASK_L")          // anything new or odd has to be opened
        XCTAssertNil(AskRule.category("alert-1"))
        XCTAssertEqual(AskRule.payload(AskRule.approve, id: "ask-p-1", text: nil)?["answer"] as? String, "allow")
        for id in ["ask-l-1", "ask-c-1", "ask-r-1", "alert-1"] { XCTAssertNil(AskRule.payload(AskRule.approve, id: id, text: nil), id) }
        XCTAssertNil(AskRule.payload(UNNotificationDefaultActionIdentifier, id: "ask-p-1", text: nil))      // tapping it isn't approving it
        XCTAssertNil(AskRule.payload(UNNotificationDismissActionIdentifier, id: "ask-p-1", text: nil))
        XCTAssertNil(AskRule.payload(AskRule.reply, id: "ask-r-1", text: "  "))
        XCTAssertEqual(AskRule.payload(AskRule.reply, id: "ask-r-1", text: " run the tests ")?["message"] as? String, "run the tests")
    }

    func testApprovingNeedsThePhoneUnlocked() {
        let c = AskRule.categories
        for a in c.flatMap(\.actions) where a.identifier == AskRule.approve || a.identifier == AskRule.reply { XCTAssertTrue(a.options.contains(.authenticationRequired)) }
        XCTAssertEqual(c.first { $0.identifier == "TRIAGE_ASK_L" }?.actions.map(\.identifier), [AskRule.open])
    }

    /// iOS closes an app that says it's done with a tapped notification from any thread but the main one (it did, in 1.1.14).
    func testDoneWithANotificationIsSaidOnTheMainThread() async {
        for off in [true, false] {
            let main: Bool = await withCheckedContinuation { c in
                DispatchQueue.global().async {
                    AlertCenter.finish({ if off { await Task.detached { try? await Task.sleep(for: .milliseconds(20)) }.value } }) { c.resume(returning: Thread.isMainThread) }
                }
            }
            XCTAssertTrue(main)
        }
        // and iOS is given these, not ones Swift makes out of an async function
        let c = AlertCenter.shared as UNUserNotificationCenterDelegate
        XCTAssertNotNil(c.userNotificationCenter(_:didReceive:withCompletionHandler:)); XCTAssertNotNil(c.userNotificationCenter(_:willPresent:withCompletionHandler:))
    }

    /// Half folded, the controls have their own strip: a 16:9 picture isn't made smaller for it, and nothing covers it.
    @MainActor func testLaptopStrip() async throws {
        let half: CGFloat = 455, w: CGFloat = 670
        for (p, whole) in [(CGSize(width: 2560, height: 1440), true), (CGSize(width: 3440, height: 1440), true), (CGSize(width: 2560, height: 1664), false)] {
            let s = RemoteScreen.strip(half: half, width: w, picture: p), pic = RemoteScreen.fit(p, in: CGSize(width: w, height: half - s))
            XCTAssertGreaterThanOrEqual(s, 54); XCTAssertLessThanOrEqual(s, 72)
            if whole { XCTAssertEqual(pic.width, w, accuracy: 0.5) } else { XCTAssertGreaterThan(pic.width, w * 0.9) }
        }
        #if targetEnvironment(simulator)
        // and a picture of it, which the build check prints
        let img = UIGraphicsImageRenderer(size: CGSize(width: 1280, height: 720)).image { c in UIColor(red: 0.1, green: 0.25, blue: 0.45, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1280, height: 720)); UIColor.white.setStroke(); c.stroke(CGRect(x: 4, y: 4, width: 1272, height: 712)); ("tabs you could not reach" as NSString).draw(at: CGPoint(x: 40, y: 12), withAttributes: [.font: UIFont.systemFont(ofSize: 34), .foregroundColor: UIColor.white]) }
        let was = Shots.laptop; Shots.laptop = true; defer { Shots.laptop = was }
        Links.shared.sample("user's MacBook Air", "WIN-ACCLAQKB6HH")
        RemoteFrames.shared.receive(Data(count: 5) + img.jpegData(compressionQuality: 0.9)!)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let win = UIWindow(windowScene: scene); win.frame = CGRect(x: 0, y: 0, width: 670, height: 953); win.traitOverrides.horizontalSizeClass = .regular
        let host = UIHostingController(rootView: RemoteScreen(exit: {}).environmentObject(Links.shared.active)); win.rootViewController = host; win.isHidden = false
        try await Task.sleep(for: .seconds(3))
        let shot = UIGraphicsImageRenderer(size: win.bounds.size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { _ in win.drawHierarchy(in: win.bounds, afterScreenUpdates: true) }
        win.isHidden = true; win.rootViewController = nil; Links.shared.sample()
        try? shot.jpegData(compressionQuality: 0.6)?.write(to: URL(fileURLWithPath: "/tmp/triage-laptop.jpg"))
        #endif
    }

    func testAQuestionsAnswers() {
        let one = PhoneAsk.Choice(question: "Color?", many: false, options: ["Red", "Blue"]), two = PhoneAsk.Choice(question: "Sizes?", many: true, options: ["S", "M", "L"])
        XCTAssertEqual(AskSheet.answers([one, two], picked: ["Color?": ["Blue"], "Sizes?": ["L", "S"]], other: ["Sizes?": "XL"]), ["Color?": "Blue", "Sizes?": "S, L, XL"])
        XCTAssertEqual(AskSheet.answers([one, two], picked: ["Color?": ["Blue"]], other: [:]), ["Color?": "Blue"])      // unanswered stays out, so Send stays off
    }

    func testAnAskFromTheComputerDecodes() {
        let a: [PhoneAsk]? = decode([["id": "ask-p-1", "from": "Codex", "kind": "permission", "title": "Codex wants to run", "text": "npm test", "folder": "shop", "cut": false, "short": true, "blocks": true, "choices": []] as [String: Any]])
        XCTAssertEqual(a?.first?.text, "npm test")
    }

    func testARequestInPlainWords() {
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to run", text: "rm -rf build"), ["It can delete things."])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to run", text: "ls -la && git status"), ["It only reads. Nothing changes."])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to run", text: "cat notes.txt > all.txt"), [AskPlain.unknown])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to run", text: "find . -name x -exec touch {} +"), [AskPlain.unknown])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to run", text: "python3 fix.py"), [AskPlain.unknown])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to read a file", text: "/Users/a/site/index.html"), ["It reads one file, index.html, and changes nothing."])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to use Browser", text: "{}"), [AskPlain.unknown])
        XCTAssertEqual(AskPlain.notes(title: "Codex wants to run", text: "git commit -am x\ngit push origin main\nnpm run deploy"), ["It sends work online.", "It changes the project's saved history.", "It runs the project's own scripts."])
    }

    func testTheHeartLineIsTheComputersRate() {
        for bpm in [48.0, 72.0, 131.0] {
            let e = ECGEngine(); var beats = 0; e.onBeat = { _ in beats += 1 }
            for _ in 0..<3600 { e.step(1.0 / 60, bpm: bpm, flat: false) }
            XCTAssertEqual(Double(beats), bpm, accuracy: 1.6)
            let tips = e.beats.map(\.t).filter { $0 > e.now - 4 && $0 < e.now }, line = e.line(e.now - 4, e.now, every: 0.01)
            XCTAssertTrue(tips.allSatisfy { t in line.contains { $0.t == t && (0.68...1.03).contains($0.v) } })        // every spike to its tip, and none past the top
            // no two beats are quite alike, in height or in spacing
            let past = e.beats.map(\.t).filter { $0 < e.now }, tall = past.map { e.signal($0) }, gaps = zip(past, past.dropFirst()).map { $1 - $0 }
            XCTAssertGreaterThan(tall.max()! - tall.min()!, 0.08); XCTAssertGreaterThan(gaps.max()! - gaps.min()!, 0.02)
        }
    }
}

// MARK: - The looks

extension TriageTests {
    @MainActor func testEveryLookIsThere() {
        let ids = ["vitalos", "classic", "apple", "aqua", "win95", "xp", "win11", "mac1bit", "gnome", "braun", "phosphor", "rpg", "rig", "daybook", "flip", "slumber"]
        XCTAssertEqual(Set(Skins.makers.map(\.id)), Set(ids)); XCTAssertEqual(Skins.makers.count, 16)
        XCTAssertEqual(Set(Palette.all.map(\.id)), Set(ids), "a look has a name and a swatch"); XCTAssertEqual(Palette.all.count, 16)
        for m in Skins.makers {
            XCTAssertEqual(m.make().id, m.id, "each look answers to its own id")
            XCTAssertEqual(Set(m.make().extras.map(\.id)).count, m.make().extras.count)
        }
        XCTAssertEqual(Skins.make("something newer").id, "vitalos", "a look this phone doesn't know is Triage")
        XCTAssertEqual(Palette.all.first { $0.id == "braun" }?.name, "Ulm")
        XCTAssertEqual(Palette.all.prefix(3).map(\.name), ["Triage", "Triage Classic", "Apple Pro"])
        for p in Palette.all { for bad in ["Braun", "Rams"] { XCTAssertFalse((p.name + p.era).contains(bad)) } }
    }

    /// Triage Classic starts dark. Picking light, dark, or automatic wins, in every look that has both.
    @MainActor func testClassicStartsDark() {
        let m = ThemeModel.shared, d = UserDefaults.standard, was = (choice: m.choice, mode: m.mode, saved: d.string(forKey: "theme.mode"))
        defer { m.choice = was.choice; m.mode = was.mode; if was.saved == nil { d.removeObject(forKey: "theme.mode") } }
        m.mode = "auto"; d.removeObject(forKey: "theme.mode"); m.choice = "classic"
        XCTAssertEqual(m.scheme, .dark); XCTAssertEqual(m.wornMode, "dark")
        m.choice = "vitalos"; XCTAssertNil(m.scheme, "and Triage still follows the phone")
        m.choice = "classic"; m.mode = "light"; XCTAssertEqual(m.scheme, .light)
        m.mode = "auto"; XCTAssertNil(m.scheme)
    }

    /// Slumber Party is last, starts light, and its extras work: four case colors, and a switch each for glitter, beads, and clips.
    @MainActor func testSlumberPartysExtras() throws {
        let m = ThemeModel.shared, d = UserDefaults.standard, was = m.choice
        defer { m.choice = was }
        XCTAssertEqual(Palette.all.last?.id, "slumber"); XCTAssertEqual(Palette.all.last?.starts, .light); XCTAssertEqual(Palette.all.last?.name, "Slumber Party")
        m.choice = "slumber"
        let s = Skins.current, color = try XCTUnwrap(s.extras.first)
        XCTAssertEqual(s.extras.map(\.id), ["case", "glitter", "beads", "clips"]); XCTAssertEqual(color.choices.map(\.id), ["Bubblegum", "Grape Soda", "Tangerine", "Pool Party"])
        for c in color.choices { XCTAssertEqual(c.colors.count, 2, "\(c.id) has no colors in the kit") }
        let key = Extra.key("slumber", "case"), saved = d.string(forKey: key)
        defer { d.set(saved, forKey: key) }
        d.removeObject(forKey: key); XCTAssertEqual(s.extraPick("case"), "Bubblegum")
        d.set("Pool Party", forKey: key); XCTAssertEqual(s.extraPick("case"), "Pool Party")
        d.set("Something newer", forKey: key); XCTAssertEqual(s.extraPick("case"), "Bubblegum")
        XCTAssertNotNil(Kit.font("Sniglet-ExtraBold", 20, .heavy)); XCTAssertNotNil(Kit.font("Nunito-SemiBold", 20, .regular)); XCTAssertNotNil(Kit.font("Nunito-Bold", 20, .bold))
        XCTAssertNotNil(Vanity.picture(CGSize(width: 390, height: 844), dark: false, color: "Tangerine", glitter: true))
        m.choice = "vitalos"
        XCTAssertEqual(Skins.current.id, "vitalos"); XCTAssertEqual(Skins.tokens.fonts.title, Skins.make("vitalos").makeTokens().fonts.title, "and nothing of it stays")
    }

    /// Every icon a screen can ask for has a name in the kit, and a symbol to fall back on.
    @MainActor func testIconsAllHaveSomethingToShow() throws {
        let u = try XCTUnwrap(Kit.folder).appendingPathComponent("names.json")
        let names = try XCTUnwrap((JSONSerialization.jsonObject(with: Data(contentsOf: u)) as? [String: Any])?["names"] as? [String: Any])
        for n in names.keys {
            XCTAssertNotNil(IconNames.symbol[n], "\(n) has no symbol"); XCTAssertNotNil(Kit.of("vitalos").icon(n), "Triage has no \(n)")
        }
        for (n, s) in IconNames.symbol { XCTAssertNotNil(names[n], "\(n) isn't in the kit"); XCTAssertNotNil(UIImage(systemName: s), "\(s) isn't a symbol") }
        for (s, n) in IconNames.kit { XCTAssertNotNil(names[n], "\(n) isn't in the kit"); XCTAssertNotNil(UIImage(systemName: s), "\(s) isn't a symbol") }
        for t in ToolDef.all where t.id != "alerts" { XCTAssertNotNil(names[t.kit], "\(t.title)'s icon") }
        for p in Pane.allCases { XCTAssertNotNil(names[p.icon]) }
    }

    /// Text reads on the page and on a card, in every look, light and dark.
    @MainActor func testTextCanBeReadInEveryLook() {
        func light(_ c: Color, _ dark: Bool) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(c).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
            return Readable.luminance(r, g, b)
        }
        for m in Skins.makers {
            let s = m.make(); var t = s.makeTokens(); t.settle()
            for dark in s.scheme == nil ? [false, true] : [s.scheme == .dark] {
                for (name, c) in [("ink", t.ink), ("dim", t.dim), ("accent", t.accentText!), ("good", t.goodText!), ("busy", t.busyText!), ("warn", t.warnText!)] {
                    let x = light(c, dark), y = light(t.bg, dark), k = (max(x, y) + 0.05) / (min(x, y) + 0.05)
                    XCTAssertGreaterThanOrEqual(k, name == "dim" ? 3 : 4.4, "\(m.id) \(name) on its page, \(dark ? "dark" : "light")")
                }
            }
        }
    }

    /// Pressing an answer in a question does its thing and closes the question. Runs only where accessibility is on; otherwise it's skipped.
    @MainActor func testAnAnswerClosesTheQuestion() async throws {
        let host = DialogHost(), scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var ran = false
        let win = UIWindow(windowScene: scene)
        win.rootViewController = UIHostingController(rootView: Color.clear.overlay { DialogLayer(host: host) }.modifier(Dressed())); win.isHidden = false
        defer { win.isHidden = true; win.rootViewController = nil }
        host.show(DialogHost.Item(id: UUID(), title: "Quit it?", message: nil, content: AnyView(Button("Quit It Now") { ran = true }), cancel: "Cancel", closed: {}))
        try await Task.sleep(for: .seconds(1))
        func find(_ o: NSObject, _ deep: Int = 0) -> NSObject? {
            if o.accessibilityLabel == "Quit It Now" { return o }
            guard deep < 40 else { return nil }
            var kids: [NSObject] = (o.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            if let v = o as? UIView { for x in v.subviews { kids.append(x) } }
            return kids.lazy.compactMap { find($0, deep + 1) }.first
        }
        guard let b = find(win), b.accessibilityActivate() || ran else { throw XCTSkip("this simulator doesn't offer the button to a test") }
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(ran)
        XCTAssertTrue(host.items.isEmpty, "the question goes away once it's answered")
    }

    /// Going back by swiping from the edge still works with the look's own bar in place of iOS's.
    @MainActor func testSwipingBackStays() async throws {
        struct Two: View {
            @State private var path = [1]
            var body: some View {
                NavigationStack(path: $path) {
                    Page("One") { Section { Text("One") } }.environment(\.stackRoot, true).navigationDestination(for: Int.self) { _ in Page("Two") { Section { Text("Two") } } }
                }
            }
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let win = UIWindow(windowScene: scene)
        win.rootViewController = UIHostingController(rootView: Two().environmentObject(Links.shared.active).environmentObject(MacBrowser())); win.isHidden = false
        defer { win.isHidden = true; win.rootViewController = nil }
        try await Task.sleep(for: .seconds(2))
        func find(_ v: UIViewController) -> UINavigationController? { v as? UINavigationController ?? v.children.lazy.compactMap(find).first }
        let nav = try XCTUnwrap(win.rootViewController.flatMap(find))
        XCTAssertEqual(nav.viewControllers.count, 2); XCTAssertTrue(nav.isNavigationBarHidden)
        let g = try XCTUnwrap(nav.interactivePopGestureRecognizer)
        XCTAssertTrue(g.isEnabled); XCTAssertEqual(g.delegate?.gestureRecognizerShouldBegin?(g), true)
        nav.popViewController(animated: false)
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(g.delegate?.gestureRecognizerShouldBegin?(g), false, "nothing to go back to on the first page")
    }

    func testYourStatsFromTheSampleMac() throws {
        for (span, n) in [("day", 14), ("week", 12), ("month", 12), ("year", 5), ("all", 0)] {
            let s: StatsR = try XCTUnwrap(decode(try Demo.respond("toolStats", ["span": span, "back": 0])))
            XCTAssertEqual(s.span, span); XCTAssertEqual(s.at.count, n); XCTAssertEqual(s.labels.count, n); XCTAssertEqual(s.groups.flatMap(\.rows).count, 32)
            XCTAssertTrue(s.groups.flatMap(\.rows).allSatisfy { $0.bars.count == n && $0.says.count == n && !$0.name.isEmpty })
        }
    }
    func testAQuestionsTitleReadsAsASentence() {
        func t(_ about: String?) -> String { AskWords.title(PhoneAsk(id: "ask-p-1", from: "Claude Code", kind: "permission", title: "Claude Code wants to run", text: "a\nb", about: about)) }
        XCTAssertEqual(t("Put the new website online"), "Claude Code wants to put the new website online"); XCTAssertEqual(t("API keys get renewed"), "Claude Code wants to API keys get renewed")
        XCTAssertEqual(t(nil), "Claude Code wants to run 2 commands")
    }

    /// A long line typed on the Remote page once pushed the whole page wider than the phone.
    @MainActor func testTypingALotDoesntWidenThePage() throws {
        let host = UIHostingController(rootView: VStack { Color.gray.frame(height: 40); SwipeTyper(active: .constant(true), send: { _ in }, mods: { [] }) }.padding(16))
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 377, height: 700)); w.rootViewController = host; w.makeKeyAndVisible(); defer { w.isHidden = true }
        func field(_ v: UIView) -> MirrorField? { v as? MirrorField ?? v.subviews.lazy.compactMap(field).first }
        host.view.layoutIfNeeded(); let f = try XCTUnwrap(field(host.view)); let before = f.convert(f.bounds, to: w)
        f.text = String(repeating: "a long line of words ", count: 12); f.invalidateIntrinsicContentSize(); host.view.setNeedsLayout(); host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3)); host.view.layoutIfNeeded(); let after = f.convert(f.bounds, to: w)
        XCTAssertEqual(before.width, after.width, accuracy: 0.5); XCTAssertGreaterThanOrEqual(after.minX, 0); XCTAssertLessThanOrEqual(after.maxX, 377); XCTAssertLessThan(host.sizeThatFits(in: CGSize(width: 377, height: 700)).width, 378)
    }
    /// The message about a password box goes away when it's told to, and the next one still shows.
    @MainActor func testAReadPromptStaysAwayUntilTheNextOne() {
        let f = RemoteFrames(); f.prompt = "one"; f.promptRead = true; f.prompt = "one"; XCTAssertTrue(f.promptRead); f.prompt = nil; XCTAssertFalse(f.promptRead); f.prompt = "two"; XCTAssertFalse(f.promptRead)
    }

    func testBeatsAreNeverCutInHalf() {
        let e = ECGEngine(); for _ in 0..<600 { e.step(1.0 / 30, bpm: 78, flat: false) }
        let s = Sweep()
        for _ in 0..<900 {
            e.step(1.0 / 60, bpm: 78, flat: false); s.follow(e, width: 390, speed: 105)
            XCTAssertLessThanOrEqual(s.start, e.now + 0.02); XCTAssertGreaterThan(s.start + s.span, e.now - 0.02)
            XCTAssertFalse(e.beats.contains { abs($0.t - s.start) < 0.12 }, "a spike on the edge of the page")
        }
    }
}

/// The terminal's screen, against recordings of vim, tmux, less, and others. The right answers came from xterm.js.
@MainActor final class TerminalTests: XCTestCase {
    func testRecordings() throws {
        let u = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "vt-vectors", withExtension: "json"))
        let all = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: u)) as? [[String: Any]]); XCTAssertGreaterThan(all.count, 200)
        for c in all {
            let name = c["name"] as? String ?? "", v = Vt(cols: c["cols"] as? Int ?? 80, rows: c["rows"] as? Int ?? 24); v.feed(Data(base64Encoded: c["data"] as? String ?? "") ?? Data())
            let text = v.screen.map { r -> String in var t = r.cells.map { v.text($0.ch) }.joined(); while t.last == " " { t.removeLast() }; return t }
            let style = v.screen.map { r -> String in
                var o: [(Int, String)] = []
                for x in r.cells { let k = x.ch == VtRow.blank && x.fl & (VtRow.line | VtRow.inverse | VtRow.strike) == 0 ? "-1,\(x.bg),0" : "\(x.fg),\(x.bg),\(x.fl)"; if o.last?.1 == k { o[o.count - 1].0 += 1 } else { o.append((1, k)) } }
                return o.count == 1 && o[0].1 == "-1,-1,0" ? "" : o.map { "\($0.0)*\($0.1)" }.joined(separator: " ")
            }
            XCTAssertEqual(text, c["text"] as? [String], name); XCTAssertEqual(style, c["style"] as? [String], name)
            XCTAssertEqual([v.x, v.y], [c["x"] as? Int, c["y"] as? Int], name); XCTAssertEqual(v.replies, c["reply"] as? String, name)
        }
    }
    /// Turning the phone wraps long lines again and loses nothing.
    func testTurning() {
        let v = Vt(cols: 40, rows: 8); v.feed(Data("one long line of words that goes on past the edge of the screen 日本語 \u{1b}[31mred\u{1b}[0m\r\nshort\r\n$ ls".utf8)); let was = v.allText
        for (c, r) in [(17, 20), (90, 5), (23, 3), (40, 8)] { v.resize(c, r); XCTAssertEqual(v.allText, was, "\(c) by \(r)") }
        v.feed(Data(" -la".utf8)); XCTAssertEqual(v.allText, was + " -la")
    }
    func testKeys() { XCTAssertEqual(TermGrid.control("c"), "\u{3}"); XCTAssertEqual(TermGrid.control("["), "\u{1b}"); XCTAssertEqual(TermGrid.control(" "), "\0"); XCTAssertNil(TermGrid.control("é")) }
    /// A program can't put anything on the clipboard, and what's pasted can't leave its brackets.
    func testKeepsOut() {
        let v = Vt(cols: 40, rows: 4); v.feed(Data("\u{1b}]52;c;aGk=\u{7}\u{1b}]0;my title\u{7}ok".utf8)); XCTAssertEqual(v.title, "my title"); XCTAssertEqual(v.allText, "ok")
    }
}

/// Your own background, in every theme: the same cases on all four apps (Themes/ground.json).
@MainActor final class GroundTests: XCTestCase {
    func testRules() throws {
        let u = try XCTUnwrap(Kit.folder?.appendingPathComponent("ground.json")), r = GroundMath.check(try Data(contentsOf: u))
        XCTAssertGreaterThan(r.ran, 100); XCTAssertEqual(r.wrong.prefix(5).joined(separator: ", "), "")
    }
    func testWallpapers() {
        for p in Ground.papers { for wide in [true, false] { for dark in [true, false] { XCTAssertNotNil(Ground.image(p.id, wide: wide, dark: dark, small: true), p.id) } } }
        XCTAssertNotNil(Ground.keep(Data("not a picture".utf8)))
    }
    func testBackground() {
        let t = ThemeModel.shared, was = (t.backHex, t.choice); defer { t.backHex = was.0; t.choice = was.1 }
        t.choice = "vitalos"; t.backHex = ""; XCTAssertNil(Ground.scheme("vitalos"))
        t.backHex = "0A2A6B"; XCTAssertEqual(t.scheme, .dark); XCTAssertEqual(Ground.color(Kit.of("vitalos"), dark: true)?.hex, "0A2A6B")
        t.backHex = "FFD60A"; XCTAssertEqual(t.scheme, .light)
        t.choice = "win95"; XCTAssertEqual(t.scheme, .light)          // it comes in one, whatever you pick
        let c = RGB(200, 40, 90), h = ColorWheel.hsv(c); XCTAssertEqual(ColorWheel.rgb(h.h, h.s, h.v), c)
    }
}

/// Every place in the guide is a real page here. The Mac and the PC have the same cases.
@MainActor final class GuideTests: XCTestCase {
    func testPlaces() {
        XCTAssertGreaterThan(Guide.all.count, 40)
        for e in Guide.all where e.opens { XCTAssertNotNil(Guide.place(e.place!), "\(e.id): \(e.place!)") }
        for s in Guide.tour { XCTAssertNotNil(Guide.named(s.id)?.place, s.id) }
        let told = Set(Guide.all.compactMap(\.place).map { $0 == "alerts" ? "tool:alerts" : $0 == "heart" ? "tool:heart" : $0 })
        for t in ToolDef.all where !["emptytrash", "sleep", "displayoff", "awake"].contains(t.id) { XCTAssertTrue(told.contains("tool:" + t.id), "\(t.id) isn't in the guide") }
        XCTAssertFalse(Guide.all.contains { Guide.words($0.title + $0.what + ($0.how ?? []).joined()).contains("{") })
    }
    func testLinks() {
        XCTAssertEqual(Guide.asked(URL(string: "triage://go/exposure")!), "exposure")
        XCTAssertEqual(Guide.asked(URL(string: "TRIAGE://GO/Rewind/")!), "rewind")
        XCTAssertNil(Guide.asked(URL(string: "triage://license?key=x")!)); XCTAssertNil(Guide.asked(URL(string: "https://triage.fyi/go/x")!)); XCTAssertNil(Guide.asked(URL(string: "triage://home")!))
    }
    func testNew() {
        XCTAssertEqual(Guide.new(since: "1.1.24", upTo: "1.1.25").map(\.id), ["exposure"])
        XCTAssertTrue(Guide.new(since: "1.1.9", upTo: "1.1.10").isEmpty); XCTAssertTrue(Guide.after("1.1.10", "1.1.9"))
        XCTAssertFalse(Guide.new(since: "1.1.13", upTo: "1.1.26").contains { $0.new == "1.1.27" })
    }
}
