import AppKit
import ApplicationServices
import SwiftUI

/// Tells a watching phone whether the pointer is over something that scrolls (a web page, a list), so Finger mode
/// can scroll with one finger there. Checked when the front app changes and at most 5 times a second while the
/// pointer moves; sent only when the answer changes. Without Accessibility it goes by the front app alone.
final class ScrollContext {
    struct Ctx: Equatable { var scrollable: Bool; var app: String; var browser: Bool }

    private let q = DispatchQueue(label: "triage.scrollctx", qos: .utility)
    private var last: Ctx?
    private var lastCheck = Date.distantPast
    private var lastPID: pid_t = 0
    private var busy = false

    /// Bundle IDs of browsers, and the short name the phone shows.
    static let browsers: [String: String] = [
        "com.apple.Safari": "Safari", "com.apple.SafariTechnologyPreview": "Safari",
        "com.google.Chrome": "Chrome", "com.google.Chrome.beta": "Chrome", "com.google.Chrome.canary": "Chrome",
        "com.microsoft.edgemac": "Edge", "com.microsoft.edgemac.Beta": "Edge", "com.microsoft.edgemac.Dev": "Edge",
        "org.mozilla.firefox": "Firefox", "org.mozilla.firefoxdeveloperedition": "Firefox", "org.mozilla.nightly": "Firefox",
        "company.thebrowser.Browser": "Arc", "com.brave.Browser": "Brave", "com.operasoftware.Opera": "Opera",
        "com.vivaldi.Vivaldi": "Vivaldi", "org.chromium.Chromium": "Chromium", "app.zen-browser.zen": "Zen",
        "com.kagi.kagimacOS": "Orion", "ai.perplexity.comet": "Comet", "com.openai.atlas": "Atlas",
    ]

    /// Accessibility roles that scroll.
    static let scrollRoles: Set<String> = ["AXScrollArea", "AXWebArea", "AXTable", "AXOutline", "AXList", "AXBrowser"]

    /// Forget what was sent, so a phone that starts watching gets the answer. On the main thread.
    func reset() {
        lastPID = 0; lastCheck = .distantPast
        q.async { self.last = nil }
    }

    /// Called from the pointer timer (main thread) with whether the pointer moved; `send` pushes to the phone.
    func tick(moved: Bool, at p: CGPoint, send: @escaping ([String: Any]) -> Void) {
        let front = NSWorkspace.shared.frontmostApplication
        let pid = front?.processIdentifier ?? 0
        let now = Date()
        guard pid != lastPID || (moved && now.timeIntervalSince(lastCheck) >= 0.2) else { return }
        guard !busy else { return }
        lastPID = pid; lastCheck = now; busy = true
        let bundle = front?.bundleIdentifier ?? "", name = front?.localizedName ?? ""
        let at = Self.place(p)
        q.async {
            defer { DispatchQueue.main.async { self.busy = false } }
            let c = Self.detect(bundle: bundle, name: name, at: p, in: at)
            guard c != self.last else { return }
            self.last = c
            send(["scrollable": c.scrollable, "app": c.app, "browser": c.browser])
        }
    }

    /// Whose window the pointer is over. Accessibility must never be asked about our own windows from another thread: macOS
    /// answers that inside this app, right there on that thread, and SwiftUI redrawing off the main thread locks Triage up
    /// for good (Dec 2026: frozen until force quit, twice, a few seconds into a remote session with the pointer over Triage).
    enum Place: Equatable { case ours(Bool), window(Int), nowhere }

    /// On the main thread. Ours are looked at directly, without Accessibility.
    static func place(_ p: CGPoint) -> Place {
        guard let top = NSScreen.screens.first?.frame.maxY else { return .nowhere }
        let at = NSPoint(x: p.x, y: top - p.y)
        let n = NSWindow.windowNumber(at: at, belowWindowWithWindowNumber: 0)
        guard n > 0 else { return .nowhere }
        guard let w = NSApp?.window(withWindowNumber: n) else { return .window(n) }
        guard let v = w.contentView, let hit = v.hitTest(v.superview?.convert(w.convertPoint(fromScreen: at), from: nil) ?? .zero) else { return .ours(false) }
        return .ours(hit is NSScrollView || hit.enclosingScrollView != nil)
    }

    private static func owner(_ window: Int) -> pid_t? {
        let w = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(window)) as? [[String: Any]])?.first
        return (w?[kCGWindowOwnerPID as String] as? Int).map { pid_t($0) }
    }

    static func detect(bundle: String, name: String, at p: CGPoint, in place: Place) -> Ctx {
        let browser = browsers[bundle]
        var ctx = Ctx(scrollable: browser != nil, app: browser ?? name, browser: browser != nil)
        // with Accessibility: what's actually under the pointer (a browser's toolbar doesn't scroll; a Finder list does)
        switch place {
        case .ours(let scrolls): ctx.scrollable = scrolls
        case .window(let n): if AXIsProcessTrusted(), let pid = owner(n), let over = underPointer(p, in: pid) { ctx.scrollable = over }
        case .nowhere: break
        }
        return ctx
    }

    /// Whether the element under the pointer sits inside something that scrolls; nil when Accessibility can't say.
    /// Asks that one app and never the whole system, so a window of ours that has just come forward can't answer instead.
    static func underPointer(_ p: CGPoint, in pid: pid_t) -> Bool? {
        guard pid != getpid() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(p.x), Float(p.y), &hit) == .success, var el = hit else { return nil }
        for _ in 0..<25 {
            var role: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &role) == .success,
               let r = role as? String, scrollRoles.contains(r) { return true }
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parent) == .success,
                  let next = parent, CFGetTypeID(next) == AXUIElementGetTypeID() else { return false }
            el = next as! AXUIElement
        }
        return false
    }

    // MARK: The build's checks

    /// `--scroll-check`: over our own window it's answered here, and Accessibility is never asked about us.
    @MainActor static func selfCheck() -> Int32 {
        var bad: Int32 = 0
        func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
        // the lock screen is above every window, so on a locked Mac (our own, when nobody's at it) there's nothing to point at
        if (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true { print("skipped: this Mac is locked"); return 0 }
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        w.level = .screenSaver
        w.contentView = NSHostingView(rootView: HStack(spacing: 0) {
            ScrollView { VStack { ForEach(0..<80, id: \.self) { Text("Row \($0)").frame(maxWidth: .infinity) } } }.frame(width: 300)
            Color.gray.frame(width: 300)
        }.frame(width: 600, height: 400))
        w.orderFrontRegardless(); RunLoop.main.run(until: Date().addingTimeInterval(1))
        let top = NSScreen.screens.first?.frame.maxY ?? 0, f = w.frame
        func cg(_ x: CGFloat) -> CGPoint { CGPoint(x: f.minX + x, y: top - (f.minY + 200)) }
        ok(place(cg(150)) == .ours(true), "our list scrolls (\(place(cg(150))))")
        ok(place(cg(450)) == .ours(false), "our blank part doesn't (\(place(cg(450))))")
        ok(underPointer(cg(150), in: getpid()) == nil, "Accessibility isn't asked about our own windows")
        ok(detect(bundle: "x", name: "Triage", at: cg(150), in: .ours(true)) == Ctx(scrollable: true, app: "Triage", browser: false), "and the phone hears it scrolls")
        w.orderOut(nil); RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        if case .ours = place(cg(150)) { ok(false, "closed, it isn't ours any more") } else { ok(true, "closed, it isn't ours any more") }
        return bad
    }
}
