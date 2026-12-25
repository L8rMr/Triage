import AppKit
import SwiftUI

// MARK: - Pictures of every theme for the website: `Triage --shots <folder>`
//
// Opens the real main window once per theme (Home and Heart pages), fed with made-up readings (no names, processes or
// addresses from the machine it runs on), saves each at 2x as mac-theme-<id>-<page>.png, then quits. CI runs it.

enum Shots {
    static var active = false
    /// The greeting's name in pictures.
    static var firstName: String? { active ? "Alex" : nil }

    /// A believable home folder for pictures of Files, instead of the CI runner's tool caches.
    static let sampleHome: URL = {
        let fm = FileManager.default
        // CI makes /Users/alex writable first, so the path bar reads Macintosh HD › Users › alex.
        let users = URL(fileURLWithPath: "/Users/alex")
        let home = fm.isWritableFile(atPath: users.path) ? users : fm.temporaryDirectory.appendingPathComponent("shots-home/alex")
        let layout: [String: [(String, Int)]] = [
            "Desktop": [("Screenshot 2026-12-18 at 9.41.12 PM.png", 2_400_000), ("Notes.txt", 4_000)],
            "Documents": [("Taxes 2026.pdf", 1_800_000), ("Lease.pdf", 900_000), ("Budget.numbers", 350_000)],
            "Downloads": [("Zoom.pkg", 48_000_000), ("Invoice-1042.pdf", 120_000), ("old-backup.zip", 3_200_000_000)],
            "Projects": [("README.md", 6_000)], "Music": [], "Pictures": [("Beach.heic", 3_100_000)], "Movies": [("Birthday.mov", 1_400_000_000)],
        ]
        for (dir, files) in layout {
            let d = home.appendingPathComponent(dir)
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            for (name, size) in files {
                let f = d.appendingPathComponent(name)
                if !fm.fileExists(atPath: f.path) {
                    fm.createFile(atPath: f.path, contents: nil)
                    if let h = try? FileHandle(forWritingTo: f) { try? h.truncate(atOffset: UInt64(size)); try? h.close() }   // sparse: the size shows, no disk used
                }
            }
        }
        return home
    }()

    static func run(_ dir: String) -> Int32 {
        active = true
        SystemMonitor.demo = true
        // no welcome sheet or tour over the pictures
        UserDefaults.standard.set(true, forKey: "tour.seen")
        UserDefaults.standard.set(true, forKey: "perm.onboarded")
        UserDefaults.standard.set(max(UserDefaults.standard.integer(forKey: "perm.version"), 2), forKey: "perm.version")
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        var code: Int32 = 0
        DispatchQueue.main.async {
            Task { @MainActor in
                code = await shoot(URL(fileURLWithPath: dir))
                app.stop(nil)
                // stop() only takes effect after an event: post one
                app.postEvent(NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
                                                 windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)!, atStart: true)
            }
        }
        app.run()
        return code
    }

    private static let sampleSessions = [UUID(), UUID()]
    /// Two made-up phones, with nobody's files on them.
    private static func samplePhones() {
        let home = "/storage/emulated/0", now = Date().timeIntervalSince1970
        func f(_ n: String, _ mb: Double, _ days: Double, dir: Bool = false) -> [String: Any] { ["name": n, "path": "\(home)/\(n)", "dir": dir, "size": Int(mb * 1e6), "modified": now - days * 86_400, "trashable": !dir] }
        func answer(_ s: UUID) -> (String, [String: Any]) -> Void {
            { _, b in
                let places = [("This phone", home, "iphone"), ("Downloads", home + "/Download", "arrow.down.circle"), ("Camera", home + "/DCIM", "photo.on.rectangle"), ("Movies", home + "/Movies", "film"), ("Documents", home + "/Documents", "doc")]
                let d: [String: Any] = b["op"] as? String == "favorites" ? ["places": places.map { ["name": $0.0, "path": $0.1, "symbol": $0.2] }]
                    : ["entries": [f("DCIM", 0, 1, dir: true), f("Download", 0, 2, dir: true), f("Movies", 0, 40, dir: true), f("Beach day.mp4", 412, 12), f("Boarding pass.pdf", 0.3, 3), f("Kitchen measurements.jpg", 4.1, 20), f("Voice memo.m4a", 7.7, 6)]]
                DispatchQueue.global().async { PhoneFiles.shared.answered(s, ["id": b["id"] ?? "", "ok": true, "data": d]) }
            }
        }
        PhoneFiles.shared.told(sampleSessions[0], phone: "A", name: "Pixel 11", android: true, outside: false, ["sharing": "full", "home": home], push: answer(sampleSessions[0]))
        PhoneFiles.shared.told(sampleSessions[1], phone: "B", name: "Kitchen iPad", android: false, outside: false, ["sharing": "off", "home": "/"], push: answer(sampleSessions[1]))
    }

    @MainActor private static func shoot(_ out: URL) async -> Int32 {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        setvbuf(stdout, nil, _IONBF, 0)   // progress shows in the CI log as it happens
        let monitor = SystemMonitor.shared
        for i in 0..<SystemMonitor.historyLength { monitor.feedDemo(i) }
        let model = AppModel()
        let store = ThemeStore.shared
        let saved = (store.themeID, store.mode)
        var failures = 0
        // TRIAGE_SHOTS_ONLY=phone: just the phone in Files, for a quick look
        let only = ProcessInfo.processInfo.environment["TRIAGE_SHOTS_ONLY"]
        for (id, name) in [("A", "phone"), ("B", "phone-off")] {
            samplePhones(); store.themeID = "apple"; store.mode = "light"
            try? await Task.sleep(for: .milliseconds(200))
            model.route = .files; PhoneFiles.shared.showing = id
            let root = RootView().environmentObject(monitor).environmentObject(model).environmentObject(UndoCenter.shared).frame(width: 1100, height: 800).themed()
            _ = await shoot(root, size: CGSize(width: 1100, height: 800), to: out.appendingPathComponent("mac-light-files-\(name).png"), monitor: monitor, settle: 8)
        }
        PhoneFiles.shared.showing = nil; for s in sampleSessions { PhoneFiles.shared.gone(s) }
        if only == "site" {
            var n = 0
            NSApplication.shared.activate(ignoringOtherApps: true)
            for hot in [false] {
                SystemMonitor.demoHot = hot
                for i in 0..<SystemMonitor.historyLength { monitor.feedDemo(i) }
                for (route, page, size, settle) in [(Route.heart, "heart", CGSize(width: 1100, height: 800), 4)] as [(Route, String, CGSize, Int)] + ([(.heart, "heart", CGSize(width: 1100, height: 800), 12), (.heart, "heart-tall", CGSize(width: 1000, height: 1240), 12),
                                            (.apps, "apps", CGSize(width: 1100, height: 800), 12), (.apps, "apps-tight", CGSize(width: 900, height: 660), 12), (.home, "home", CGSize(width: 1100, height: 800), 12),
                                            (.utilities, "tools", CGSize(width: 1100, height: 800), 10), (.utilities, "tools-tall", CGSize(width: 1240, height: 1500), 10),
                                            (.clean, "clean", CGSize(width: 1100, height: 800), 60), (.clean, "clean-tight", CGSize(width: 900, height: 660), 60),
                                            (.tool(.alerts), "alerts", CGSize(width: 1000, height: 760), 10), (.files, "files", CGSize(width: 1100, height: 800), 14)] as [(Route, String, CGSize, Int)]).prefix(0) {
                    if !hot && page.hasPrefix("clean") { continue }
                    model.route = route
                    let root = RootView().environmentObject(monitor).environmentObject(model).environmentObject(UndoCenter.shared).frame(width: size.width, height: size.height).themed()
                    if await shoot(root, size: size, to: out.appendingPathComponent("\(hot ? "hot" : "calm")-\(page).png"), monitor: monitor, settle: settle) { n += 1 }
                }
                for tab in ["vitals", "net", "sound"] {
                    UserDefaults.standard.set(tab, forKey: "panel.tab")
                    let panel = MenuPanel().environmentObject(monitor).themedPanel().themed().fixedSize()
                    _ = await shoot(panel, size: nil, to: out.appendingPathComponent("\(hot ? "hot" : "calm")-panel-\(tab).png"), monitor: monitor, settle: 8)
                }
            }
            AIConnect.shared.refresh()
            _ = await shoot(AISetupSheet().themed().fixedSize(), size: nil, to: out.appendingPathComponent("ai-setup.png"), monitor: monitor, settle: 8)
            for t in ToolID.allCases {
                model.route = .tool(t)
                let root = RootView().environmentObject(monitor).environmentObject(model).environmentObject(UndoCenter.shared).frame(width: 1100, height: 800).themed()
                _ = await shoot(root, size: CGSize(width: 1100, height: 800), to: out.appendingPathComponent("tool-\(t.rawValue).png"), monitor: monitor, settle: 14)
            }
            print("site pictures: \(n)"); return 0
        }
        if only == "phone" { store.themeID = saved.0; store.mode = saved.1; return 0 }
        var runs: [(id: String, mode: String, name: String)] = []
        for t in AppTheme.all {
            if t.scheme == nil { runs += [(t.id, "dark", "\(t.id)-dark"), (t.id, "light", "\(t.id)-light")] }
            else { runs.append((t.id, "auto", t.id)) }
        }
        for r in runs {
            store.themeID = r.id
            store.mode = r.mode
            for (route, page) in [(Route.home, "home"), (Route.heart, "heart")] {
                model.route = route
                let root = RootView()
                    .environmentObject(monitor)
                    .environmentObject(model)
                    .environmentObject(UndoCenter.shared)
                    .frame(width: 1100, height: 800)
                    .themed()
                let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 1100, height: 800),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                 backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false
                w.titlebarAppearsTransparent = true
                w.titleVisibility = .hidden
                let host = NSHostingView(rootView: root)
                w.contentView = host
                w.orderFrontRegardless()
                // let it lay out, load icons and settle its animations, with a few fresh readings on the way
                for k in 0..<6 {
                    try? await Task.sleep(for: .milliseconds(300))
                    monitor.feedDemo(SystemMonitor.historyLength + k)
                }
                let file = out.appendingPathComponent("mac-theme-\(r.name)-\(page).png")
                // the whole window as drawn (title bar buttons included), else just the content
                let frame = host.superview ?? host
                if let png = capture(frame) ?? capture(host) ?? render(root) {
                    try? png.write(to: file)
                    print("shot \(file.lastPathComponent)")
                } else {
                    print("FAILED \(file.lastPathComponent)")
                    failures += 1
                }
                w.orderOut(nil)
                w.close()
            }
        }
        // Every other page and tool, and the menu bar panel, in the default theme: pictures for the website's feature tour
        store.themeID = AppTheme.all.first?.id ?? store.themeID
        store.mode = AppTheme.all.first?.scheme == nil ? "dark" : "auto"
        var pages: [(Route, String)] = [(.apps, "apps"), (.files, "files"), (.clean, "clean"), (.utilities, "tools"), (.hardware, "hardware")]
        pages += ToolID.allCases.map { (Route.tool($0), "tool-\($0.rawValue)") }
        // The same tour in the Apple theme's light mode (mac-light-*): the website's bright look
        store.themeID = "apple"; store.mode = "light"
        for (route, page) in [(Route.home, "home"), (Route.heart, "heart")] + pages {
            model.route = route
            let root = RootView()
                .environmentObject(monitor)
                .environmentObject(model)
                .environmentObject(UndoCenter.shared)
                .frame(width: 1100, height: 800)
                .themed()
            _ = await shoot(root, size: CGSize(width: 1100, height: 800), to: out.appendingPathComponent("mac-light-\(page).png"), monitor: monitor, settle: 8)   // extras
        }
        let lightTab = UserDefaults.standard.string(forKey: "panel.tab")
        for (tab, name) in [("vitals", "mac-light-menubar-panel"), ("net", "mac-light-menubar-panel-net"), ("sound", "mac-light-menubar-panel-sound")] {
            UserDefaults.standard.set(tab, forKey: "panel.tab")
            let panel = MenuPanel().environmentObject(monitor).themedPanel().themed().fixedSize()
            _ = await shoot(panel, size: nil, to: out.appendingPathComponent("\(name).png"), monitor: monitor, settle: 6)   // extras
        }
        UserDefaults.standard.set(lightTab, forKey: "panel.tab")
        // AI alerts: the real setup sheet, on a Mac that has Claude Code (CI makes ~/.claude first)
        AIConnect.shared.refresh()
        _ = await shoot(AISetupSheet().themed().fixedSize(), size: nil, to: out.appendingPathComponent("mac-light-ai-setup.png"), monitor: monitor, settle: 6)   // extras
        store.themeID = AppTheme.all.first?.id ?? store.themeID
        store.mode = AppTheme.all.first?.scheme == nil ? "dark" : "auto"
        // the dark tour keeps only the main pages: the site's tools are pictured in light, and a second pass over them hung CI
        for (route, page) in pages.prefix(5) {
            model.route = route
            let root = RootView()
                .environmentObject(monitor)
                .environmentObject(model)
                .environmentObject(UndoCenter.shared)
                .frame(width: 1100, height: 800)
                .themed()
            _ = await shoot(root, size: CGSize(width: 1100, height: 800), to: out.appendingPathComponent("mac-page-\(page).png"), monitor: monitor, settle: 8)   // extras: a miss here does not fail the run
        }
        let savedTab = UserDefaults.standard.string(forKey: "panel.tab")
        for (tab, name) in [("vitals", "mac-menubar-panel"), ("net", "mac-menubar-panel-net"), ("sound", "mac-menubar-panel-sound")] {
            UserDefaults.standard.set(tab, forKey: "panel.tab")
            let panel = MenuPanel().environmentObject(monitor).themedPanel().themed().fixedSize()
            _ = await shoot(panel, size: nil, to: out.appendingPathComponent("\(name).png"), monitor: monitor, settle: 6)   // extras: a miss here does not fail the run
        }
        UserDefaults.standard.set(savedTab, forKey: "panel.tab")
        let label = MenuBarLabel(monitor: monitor).padding(.horizontal, 8).frame(height: 24).background(Color.black).themed().fixedSize()
        _ = await shoot(label, size: nil, to: out.appendingPathComponent("mac-menubar-label.png"), monitor: monitor, settle: 4)   // extras: a miss here does not fail the run
        store.themeID = saved.0
        store.mode = saved.1
        return failures == 0 ? 0 : 1
    }

    /// One view in its own borderless window, captured at 2x. size nil: the view's own fitting size.
    @MainActor private static func shoot<V: View>(_ view: V, size: CGSize?, to file: URL, monitor: SystemMonitor, settle: Int) async -> Bool {
        let host = NSHostingView(rootView: view)
        let s = size ?? host.fittingSize
        host.frame = NSRect(origin: .zero, size: s)
        let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: s.width, height: s.height),
                         styleMask: size == nil ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.contentView = host
        if ProcessInfo.processInfo.environment["TRIAGE_SHOTS_ONLY"] == "site" {
            if size == nil { w.backgroundColor = .white }
            NSApplication.shared.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
        }
        w.orderFrontRegardless()
        for k in 0..<settle {
            try? await Task.sleep(for: .milliseconds(300))
            monitor.feedDemo(SystemMonitor.historyLength + 100 + k)
        }
        let frame = size == nil ? host : (host.superview ?? host)
        defer { w.orderOut(nil); w.close() }
        if ProcessInfo.processInfo.environment["TRIAGE_SHOTS_ONLY"] == "site" {   // the window as the screen draws it, glass and all
            let t = Process(); t.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            t.arguments = ["-x", "-o", "-l\(w.windowNumber)", file.deletingPathExtension().path + ".screen.png"]
            try? t.run()
            for _ in 0..<40 where t.isRunning { try? await Task.sleep(for: .milliseconds(100)) }
        }
        if let png = capture(frame) ?? capture(host) ?? render(view) {
            try? png.write(to: file)
            print("shot \(file.lastPathComponent)")
            return true
        }
        print("FAILED \(file.lastPathComponent)")
        return false
    }

    /// The view as it sits in its window, at 2x. nil if it came out blank (some setups don't draw SwiftUI this way).
    @MainActor private static func capture(_ v: NSView) -> Data? {
        let b = v.bounds
        guard b.width > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(b.width * 2), pixelsHigh: Int(b.height * 2),
                                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = b.size
        v.cacheDisplay(in: b, to: rep)
        guard !blank(rep) else { print("(blank capture of \(type(of: v)), trying another way)"); return nil }
        return rep.representation(using: .png, properties: [:])
    }

    @MainActor private static func render<V: View>(_ v: V) -> Data? {
        let r = ImageRenderer(content: v)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        print("(drawn with ImageRenderer)")
        return rep.representation(using: .png, properties: [:])
    }

    /// Almost every sampled pixel the same colour: nothing was drawn.
    private static func blank(_ rep: NSBitmapImageRep) -> Bool {
        var seen = Set<UInt32>()
        let w = rep.pixelsWide, h = rep.pixelsHigh
        for y in stride(from: 0, to: h, by: max(h / 24, 1)) {
            for x in stride(from: 0, to: w, by: max(w / 24, 1)) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let v = UInt32(c.redComponent * 255) << 16 | UInt32(c.greenComponent * 255) << 8 | UInt32(c.blueComponent * 255)
                seen.insert(v / 8)
                if seen.count > 6 { return false }
            }
        }
        return true
    }
}
