import SwiftUI

/// "Try it without a computer": a pretend Mac with lifelike vitals, apps, and files, answered right here on the phone.
/// For people who haven't installed Triage on a computer yet, for App Review, and for the App Store screenshots.
/// Nothing in it touches the network, and nothing it shows is real; the banner says so on every screen.
enum Demo {
    /// Screenshot runs (-shot) show a believable computer; everyone else sees it's a sample.
    static var shooting: Bool { ProcessInfo.processInfo.arguments.contains("-shot") }
    static var name: String { shooting ? "MacBook Pro" : "Sample Mac" }
    static var user: String { shooting ? "Alex" : "" }

    /// Launched with -demo (screenshot runs): start straight in the sample.
    static var autostart: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static var info: [String: Any] { [
        "name": name, "model": "MacBook Pro", "chip": "Apple M3 Pro", "os": "macOS 27",
        "memTotal": 36.0 * 1_073_741_824, "home": "/Users/alex", "user": user,
        "boot": Date().addingTimeInterval(-3 * 86400 - 7200).timeIntervalSince1970,
    ] }

    /// Made-up answers for every tool (Tools/sample/make.py), with their times moved to now.
    static let file: [String: Any] = {
        guard let u = Bundle.main.url(forResource: "sample", withExtension: "json"), let d = try? Data(contentsOf: u),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let made = j["_now"] as? Double else { return [:] }
        return shift(j, by: Date().timeIntervalSince1970 - made) as? [String: Any] ?? [:]
    }()
    private static let times: Set<String> = ["t", "modified", "used", "date", "boot", "setup", "lastRun", "added"]
    static func shift(_ v: Any, by s: Double) -> Any {
        if let d = v as? [String: Any] {
            return d.reduce(into: [String: Any]()) { o, e in
                if times.contains(e.key), let n = e.value as? Double, n > 1e9 { o[e.key] = n + s } else { o[e.key] = shift(e.value, by: s) }
            }
        }
        if let a = v as? [Any] { return a.map { shift($0, by: s) } }
        return v
    }
    static var ops: Set<String> {
        if let o = file["_ops"] as? [String] { return Set(o + (shooting ? ["screenStart", "clipSync", "input", "keyframe"] : [])) }
        var o: Set<String> = ["vitals", "info", "apps", "list", "search", "glance", "space", "favorites",
                              "quitApp", "thumb", "clean", "aiAsks", "aiAnswer", "keepAwake", "renameDevice", "alertSeen", "displays"]
        if shooting { o.formUnion(["screenStart", "clipSync", "input", "keyframe"]) }   // screenshot runs: the real remote screen, fed a real Mac picture
        return o
    }

    // MARK: Apps (memory in bytes, cpu in percent)

    private static let gb = 1_073_741_824.0
    private static let mb = 1_048_576.0
    private static var quit: Set<String> = []

    private static let baseApps: [(id: String, name: String, cpu: Double, mem: Double, procs: Int, system: Bool)] = [
        ("com.google.Chrome", "Google Chrome", 38, 6.4 * gb, 31, false),
        ("com.docker.docker", "Docker", 22, 4.1 * gb, 14, false),
        ("com.apple.dt.Xcode", "Xcode", 9, 3.2 * gb, 6, false),
        ("com.tinyspeck.slackmacgap", "Slack", 4, 1.3 * gb, 9, false),
        ("com.figma.Desktop", "Figma", 6, 1.1 * gb, 5, false),
        ("com.spotify.client", "Spotify", 2, 612 * mb, 4, false),
        ("com.apple.Photos", "Photos", 1, 540 * mb, 2, false),
        ("com.apple.mail", "Mail", 0.6, 410 * mb, 2, false),
        ("com.apple.Music", "Music", 0.3, 260 * mb, 1, false),
        ("com.apple.finder", "Finder", 0.4, 220 * mb, 1, true),
        ("com.apple.WindowServer", "WindowServer", 7, 890 * mb, 1, true),
        ("com.apple.kernel_task", "kernel_task", 5, 2.1 * gb, 1, true),
    ]

    /// A little drift so the numbers breathe like a real computer's.
    private static func wobble(_ x: Double, _ t: Double, _ seed: Double) -> Double {
        max(0, x * (1 + 0.18 * sin(t / 3 + seed) + 0.07 * sin(t * 1.7 + seed * 2)))
    }

    static func apps(_ t: Double = Date().timeIntervalSince1970) -> [[String: Any]] {
        baseApps.enumerated().filter { !quit.contains($0.element.id) }.map { i, a in
            ["id": a.id, "name": a.name, "cpu": wobble(a.cpu, t, Double(i)), "memory": wobble(a.mem, t / 4, Double(i)) ,
             "processes": a.procs, "system": a.system, "bundle": a.id]
        }
    }

    // MARK: Vitals

    static func vitals(_ t: Double = Date().timeIntervalSince1970) -> [String: Any] {
        let list = apps(t)
        let cpu = min(100, list.reduce(0) { $0 + ($1["cpu"] as? Double ?? 0) } / 3.2)
        let memUsed = min(34 * gb, list.reduce(0) { $0 + ($1["memory"] as? Double ?? 0) } + 3 * gb)
        let asked = UserDefaults.standard.double(forKey: "shot.bpm")          // pictures of a busy computer
        let bpm: Double = asked > 0 ? asked : 62 + cpu * 0.55 + 3 * sin(t / 5)
        let hist = (0..<60).map { (i: Int) -> Double in 66 + 8 * sin((t - Double(60 - i)) / 6) + 3 * sin(Double(i) * 0.9) }
        let cpuHist = (0..<60).map { (i: Int) -> Double in 28 + 10 * sin((t - Double(60 - i)) / 7) }
        let top = list.sorted { ($0["cpu"] as? Double ?? 0) > ($1["cpu"] as? Double ?? 0) }.prefix(5).map { $0 }
        let leader = top.first?["name"] as? String ?? "Google Chrome"
        let factors: [[String: Any]] = [
            ["id": "cpu", "channel": "HR", "label": "Processor", "stress": cpu / 100, "reading": String(format: "%.0f%%", cpu), "cause": leader],
            ["id": "mem", "channel": "BP", "label": "Memory", "stress": memUsed / (36 * gb), "reading": String(format: "%.0f of 36 GB", memUsed / gb), "cause": "Google Chrome"],
            ["id": "disk", "channel": "SpO₂", "label": "Storage", "stress": 0.73, "reading": "268 GB free", "cause": NSNull()],
        ]
        let netIn: Double = 1.8 * mb * (1 + sin(t / 4)), netOut: Double = 240_000 * (1 + sin(t / 3))
        return [
            "t": t, "bpm": bpm, "bpmHistory": hist, "cpu": cpu, "cpuHistory": cpuHist,
            "memUsed": memUsed, "memTotal": 36 * gb, "swap": 0.4 * gb, "pressure": 1,
            "netIn": netIn, "netOut": netOut,
            "diskFree": UserDefaults.standard.bool(forKey: "low") ? 9e9 : 268e9, "diskTotal": 994.7e9, "thermal": 0, "uptime": 266_400.0,
            "keepAwake": false, "top": top, "health": 89, "status": "Resting",
            "factors": factors,
            "battery": ["percent": 82, "charging": false, "onAC": false, "minutesLeft": 312, "cycles": 141, "health": 94],
        ]
    }

    // MARK: Files

    private static var home: String { "/Users/alex" }
    private static func f(_ dir: String, _ name: String, _ size: Double? = nil, folder: Bool = false, daysAgo: Double = 2) -> [String: Any] {
        var e: [String: Any] = ["name": name, "path": "\(dir)/\(name)", "dir": folder,
                                "modified": Date().addingTimeInterval(-daysAgo * 86400).timeIntervalSince1970, "trashable": true]
        if let size { e["size"] = size }
        return e
    }

    static func entries(_ path: String) -> [[String: Any]] {
        let path = path.contains(":") ? "\(home)/Downloads" : path
        switch path {
        case home, "~", "":
            return ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Projects"].map { f(home, $0, folder: true, daysAgo: 0.2) }
        case "\(home)/Downloads":
            let d = "\(home)/Downloads"
            return [f(d, "Xcode_16.2.xip", 3.4 * gb, daysAgo: 41), f(d, "Q4 budget.xlsx", 380_000, daysAgo: 1),
                    f(d, "Screen Recording 2026-12-03.mov", 1.2 * gb, daysAgo: 5), f(d, "boarding-pass.pdf", 210_000, daysAgo: 9),
                    f(d, "Docker.dmg", 610 * mb, daysAgo: 63), f(d, "IMG_4821.HEIC", 3.1 * mb, daysAgo: 0.5),
                    f(d, "Client photos", folder: true, daysAgo: 0.4), f(d, "Invoices 2026", folder: true, daysAgo: 6),
                    f(d, "Keynote draft.key", 48 * mb, daysAgo: 2), f(d, "Lease signed.pdf", 1.4 * mb, daysAgo: 3),
                    f(d, "Logo final.png", 820_000, daysAgo: 4), f(d, "Podcast ep 12.wav", 412 * mb, daysAgo: 7)]
        case "\(home)/Documents":
            let d = "\(home)/Documents"
            return [f(d, "Taxes", folder: true, daysAgo: 30), f(d, "Recipes", folder: true, daysAgo: 12),
                    f(d, "Resume.pdf", 140_000, daysAgo: 20), f(d, "Notes.md", 12_000, daysAgo: 0.1)]
        case "\(home)/Projects":
            let d = "\(home)/Projects"
            return [f(d, "website", folder: true, daysAgo: 0.3), f(d, "ios-app", folder: true, daysAgo: 1), f(d, "README.md", 4_000, daysAgo: 3)]
        default:
            return [f(path, "Notes.md", 8_000, daysAgo: 1), f(path, "photo.jpg", 2.2 * mb, daysAgo: 4)]
        }
    }

    // MARK: Glance (Home's day at a glance)

    static func glance() -> [String: Any] {
        let now = Date().timeIntervalSince1970
        let hours: [Double] = [7.2, 2.1, 3.4, 7.8, 8.1, 5.5, 6.5], days = ["Fri", "Sat", "Sun", "Mon", "Tue", "Wed", "Today"]
        let week: [[String: Any]] = zip(days, hours).map { d, h in ["label": d, "secs": h * 3600] }
        let heart: [[String: Any]] = (0..<48).map { (i: Int) -> [String: Any] in
            let bpm: Double = 64 + 14 * max(0, sin(Double(i) / 5))
            return ["t": now - Double(48 - i) * 1800, "bpm": bpm]
        }
        let today: [[String: Any]] = [["id": "chrome", "name": "Google Chrome", "secs": 9360.0], ["id": "xcode", "name": "Xcode", "secs": 6840.0],
                                      ["id": "slack", "name": "Slack", "secs": 3960.0], ["id": "figma", "name": "Figma", "secs": 3240.0]]
        let hungry: [[String: Any]] = [["name": "Google Chrome", "share": 0.34], ["name": "Docker", "share": 0.21], ["name": "Xcode", "share": 0.12]]
        return [
            "todayTotal": 23_400.0,
            "today": today, "week": week, "heart": heart, "hungry": hungry,
            "heartAvg": 71, "heartPeak": 104, "beats": 98_400,
            "boot": info["boot"] ?? now, "model": "MacBook Pro", "chip": "Apple M3 Pro", "os": "macOS 27", "memTotal": 36 * gb,
        ]
    }

    // MARK: Terminal: what it says is made up, and it says so when you type

    private static var said: [String: Data] = [:], running: [[String: Any]] = []
    private static func term(_ a: [String: Any]) throws -> [String: Any] {
        let words = file["toolTerm:said"] as? [String: Any] ?? [:], id = a["id"] as? String ?? ""
        func text(_ k: String) -> Data { Data((words[k] as? String ?? "").utf8) }
        var home = file["toolTerm:home"] as? [String: Any] ?? [:]
        switch a["do"] as? String {
        case "docker": return file["toolTerm:docker"] as? [String: Any] ?? [:]
        case "open":
            let kind = a["kind"] as? String ?? "shell", new = "t\(running.count + 1)", logs = kind == "logs" || a["verb"] as? String == "logs"
            let t: [String: Any] = ["id": new, "name": logs ? "shop-web logs" : kind == "shell" ? "zsh" : a["project"] as? String ?? "shop-web", "kind": logs ? "logs" : kind, "began": Date().timeIntervalSince1970]
            running.append(t); said[new] = text(logs ? "logs" : "prompt"); return t
        case "read":
            let d = said[id] ?? text("shell"), from = min(a["from"] as? Int ?? 0, d.count); said[id] = d
            return ["from": from, "to": d.count, "end": d.count, "data": d.subdata(in: from..<d.count).base64EncodedString()]
        case "write":
            var d = said[id] ?? text("shell"); let t = (a["data"] as? String).flatMap { Data(base64Encoded: $0) }.map { String(decoding: $0, as: UTF8.self) } ?? ""
            for c in t { if c == "\r" { d += Data("\r\n".utf8) + text("no") + Data("\r\n".utf8) + text("prompt") } else if c == "\u{7f}" { d += Data("\u{8} \u{8}".utf8) } else if c >= " " { d += Data(String(c).utf8) } }
            said[id] = d; return [:]
        case "close": running.removeAll { $0["id"] as? String == id }; closed.insert(id); return [:]
        case "size", "lock": return [:]
        default:
            home["terminals"] = ((home["terminals"] as? [[String: Any]] ?? []) + running).filter { !closed.contains($0["id"] as? String ?? "") }
            return home
        }
    }
    private static var closed: Set<String> = []

    // MARK: Answers

    static func respond(_ op: String, _ a: [String: Any]) throws -> [String: Any] {
        if op == "toolStats", let r = file["toolStats:\(a["span"] as? String ?? "week")"] as? [String: Any] { return r }
        if op == "toolTerm" { return try term(a) }
        if op == "toolReport", let r = file["toolReport:\(a["id"] as? String ?? "")"] as? [String: Any] { return r }
        if !["vitals", "info", "apps", "list", "glance", "aiAsks"].contains(op), let r = file[op] as? [String: Any] { return r }
        if op == "thumb" { let r = UIGraphicsImageRenderer(size: CGSize(width: 45, height: 80)); let i = r.image { c in UIColor(hue: CGFloat(abs((a["path"] as? String ?? "").count * 37 % 100)) / 100, saturation: 0.7, brightness: 0.8, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 45, height: 80)); UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 10, y: 28, width: 24, height: 24)) }; return ["jpg": i.jpegData(compressionQuality: 0.8)!.base64EncodedString()] }
        switch op {
        case "vitals": return vitals()
        case "info": return info
        case "apps": return ["apps": apps()]
        case "quitApp":
            if let id = a["id"] as? String { quit.insert(id) }
            return ["ok": true]
        case "list": return ["entries": entries(a["path"] as? String ?? home)]
        case "search":
            let q = (a["q"] as? String ?? a["query"] as? String ?? "").lowercased()
            let all = entries("\(home)/Downloads") + entries("\(home)/Documents"), w = PhoneDrive.understand(q)
            return ["hits": all.filter { e in
                let n = (e["name"] as? String ?? "").lowercased(), x = (n as NSString).pathExtension
                return w.words.allSatisfy(n.contains) && (w.kinds.isEmpty || w.kinds.contains(PhoneDrive.kind(n))) && (w.exts.isEmpty || w.exts.contains(x)) && (e["size"] as? NSNumber)?.intValue ?? 0 >= w.minBytes
            }]
        case "favorites":
            return ["places": [["name": "Home", "path": home, "symbol": "house"], ["name": "Desktop", "path": "\(home)/Desktop", "symbol": "menubar.dock.rectangle"],
                               ["name": "Documents", "path": "\(home)/Documents", "symbol": "doc"], ["name": "Downloads", "path": "\(home)/Downloads", "symbol": "arrow.down.circle"]]]
        case "glance": return glance()
        case "space": return ["targets": space]
        case "aiAsks": return ["asks": shooting && !UserDefaults.standard.bool(forKey: "asks") && shot != "ask" ? [] : asks]
        case "keepAwake", "renameDevice", "alertSeen", "aiAnswer": return ["ok": true]
        case "clean":
            let want = Set(a["paths"] as? [String] ?? [])
            let parts = space.flatMap { $0["parts"] as? [[String: Any]] ?? [] }
            return ["freed": parts.filter { want.contains($0["path"] as? String ?? "") }.reduce(0.0) { $0 + ($1["size"] as? Double ?? Double($1["size"] as? Int ?? 0)) }]
        case "clipSync" where shooting: return ["ok": true]
        case "undoList" where shooting: return ["changes": [["id": "u1", "t": Date().timeIntervalSince1970 - 600, "title": "Moved 17.8 GB to the Trash", "count": 3]]]
        case "screenStart" where shooting:
            // `-remoteFrame /path.jpg`: a real screenshot of Triage on a Mac, shown as the streamed screen
            if let p = UserDefaults.standard.string(forKey: "remoteFrame"), let jpg = FileManager.default.contents(atPath: p) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { RemoteFrames.shared.receive(Data([0x4A, 0, 0, 0, 0]) + jpg) }
            }
            return ["display": 1, "input": true]
        default:
            throw LinkError("The sample Mac can't do that. Pair your own computer to try it.")
        }
    }

    private static func t(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ safe: Bool, _ parts: [(String, Double)]) -> [String: Any] {
        ["id": id, "title": title, "detail": detail, "symbol": symbol, "safe": safe, "size": parts.reduce(0) { $0 + $1.1 }, "count": parts.count,
         "parts": parts.map { ["path": "/\(id)/\($0.0)", "name": $0.0, "size": $0.1] as [String: Any] }]
    }
    private static let space: [[String: Any]] = [
        t("derived", "Xcode DerivedData", "Build products. Xcode rebuilds them next time.", "hammer", true, [("website-app", 9.4e9), ("Notes-sample", 6.1e9)]),
        t("npm", "npm cache", "Downloaded packages npm can fetch again.", "shippingbox", true, [("content-v2", 2.3e9)]),
        t("logs", "App logs", "Diagnostic logs apps write and rarely read.", "doc.text", true, [("DiagnosticReports", 0.94e9)]),
        t("olddl", "Downloads older than 90 days", "Things you grabbed a season ago.", "calendar.badge.clock", false, [("Old installers.zip", 4.2e9)]),
        t("bigdl", "Large recent downloads", "Files over 500 MB from the last 90 days.", "externaldrive.badge.exclamationmark", false, [("Screen Recording 2026-12-03.mov", 1.2e9), ("Docker.dmg", 0.61e9)]),
    ]
    private static let asks: [[String: Any]] = [["id": "ask-p-1", "from": "Claude Code", "kind": "permission", "title": "Claude Code wants to run",
                                                 "text": "git commit -am \"Fix tax rounding at checkout\"\ngit push origin main\nnpm run deploy", "folder": "~/Projects/website", "about": "Put the new website online"]]

    static func reset() {
        quit = []
        guard shooting else { return }
        let h = Date().addingTimeInterval(-86400), d: [(String, String, Double, String?)] = [("ask-p-c1", "Codex asked a question", -3600, "timeout"), ("watch-disk-1", "Storage was low", -9000, nil), ("ask-p-c2", "Claude Code wants to run a command", -20000, "approved")]
        let said = ["id": "alert-1", "t": Date().timeIntervalSince1970 - 240, "title": "Claude Code needs you", "body": "The checkout tests pass now. Do you want the new prices on the website today, or after the weekend?", "computer": name] as [String: Any]
        UserDefaults(suiteName: SnapStore.group)?.set([said] + d.map { i, t, ago, end in var e: [String: Any] = ["id": i, "t": h.addingTimeInterval(ago).timeIntervalSince1970, "title": t, "body": "", "computer": name]; e["end"] = end; return e }, forKey: AlertLog.key)
        AlertLog.shared.reload()
    }

    /// The tab a screenshot belongs to, so the right one is lit.
    static var pane: Pane {
        guard let shot else { return .home }
        if shot.hasPrefix("t-") || ["tools", "space"].contains(shot) { return .tools }
        if shot.hasPrefix("remote") { return .remote }
        if shot.hasPrefix("files") { return .files }
        if shot.hasPrefix("settings") || ["howto", "log", "appearance"].contains(shot) { return .settings }
        return .home
    }

    /// Screenshot runs: `-demo -shot apps` opens straight on that screen (launch arguments land in UserDefaults).
    static var shot: String? {
        guard autostart, let s = UserDefaults.standard.string(forKey: "shot"), s != "home" else { return nil }
        return s
    }

    @MainActor @ViewBuilder static func screen(_ shot: String) -> some View {
        switch shot {
        case "apps", "quit": AppsScreen(sort: "mem")
        case "heart": HeartScreen()
        case "files": FilesScreen(path: "\(home)/Downloads")
        case "tools": ToolsScreen()
        case "filesroot": FilesScreen(path: nil)
        case "filespc": FolderScreen(path: "C:\\Users\\alex\\Downloads")
        case "settings", "appearance": SettingsScreen()
        case "howto": HowToScreen()
        case "tour", "tournews", "tourlast": HomeScreen().task { @MainActor in try? await Task.sleep(for: .seconds(1)); if shot == "tournews" { GuideWalk.shared.news(Guide.new(since: "1.1.19", upTo: "9")) } else { GuideWalk.shared.quick(); if shot == "tourlast" { GuideWalk.shared.step(4) } } }
        case "log": ConnectionLogScreen()
        case "homefull": HomeScreen()
        case "t-diskmap": DiskMapScreen()
        case "t-dupes": WhoseDuplicates()
        case "t-forgotten": ForgottenScreen()
        case "t-uninstall": UninstallerScreen()
        case "t-startup": StartupScreen()
        case "t-network": NetworkScreen()
        case "t-ports": PortsScreen()
        case "t-drives": DrivesScreen()
        case "t-history": HistoryScreen()
        case "t-wifi": WiFiScreen()
        case "t-sound": SoundScreen()
        case "t-tidy": TidyScreen()
        case "t-autopilot": AutopilotScreen()
        case "t-convert": ConverterScreen()
        case "t-rename": RenameScreen()
        case "t-pdf": PDFEditorScreen()
        case "t-clips": ClipsScreen()
        case "t-alerts": AlertsScreen()
        case "computers": HomeScreen().skinSheet(isPresented: .constant(true)) { ComputersSheet {} }
        case "beat": FirstBeat(name: "MacBook Pro") {}
        case "locked": ScrollView { ProLocked(feature: "Remote screen").padding(20) }.themeBackdrop()
        case "t-sensors": ReportScreen.sensors
        case "t-exposure": ReportScreen(id: "exposure", title: "Exposure Map", help: "")
        case "t-terminal": TerminalScreen()
        case "terminal": TerminalScreen(start: "shell")
        case "termlogs": TerminalScreen(start: "logs")
        case "t-privacy": ReportScreen(id: "privacy", title: "Camera and Mic", help: "")
        case "t-stats": StatsScreen()
        case "t-crashes": ReportScreen(id: "crashes", title: "Crash History", help: "")
        case "t-browsers": ReportScreen(id: "browsers", title: "Browser Cleanup", help: "")
        case "space": SpaceScreen()
        case "ask": HomeScreen().task { @MainActor in try? await Task.sleep(for: .seconds(1)); AskCenter.shared.open = .init(id: "ask-p-1", computer: name) }
        case "alert": HomeScreen().task { @MainActor in try? await Task.sleep(for: .seconds(1)); AskCenter.shared.open = .init(id: "alert-1", computer: name) }
        case "alertlost": HomeScreen().task { @MainActor in try? await Task.sleep(for: .seconds(1)); AskCenter.shared.open = .init(id: "alert-2", computer: "Lich") }
        case "remoteup": RemoteScreen(exit: {})
        case "remoteprompt": RemoteScreen(exit: {}).task { @MainActor in try? await Task.sleep(for: .seconds(2)); RemoteFrames.shared.prompt = "macOS is asking for your password, Touch ID, or a passkey. macOS only takes the real keyboard and mouse there, so answer it at the Mac." }
        case "remote", "remotebare":
            // the remote screen is pictured the way it's used: the phone on its side, the Mac's screen filling it
            RemoteScreen(exit: {}).onAppear {
                if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
                }
            }
        default: HomeScreen()
        }
    }
}
