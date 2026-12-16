import AppKit
import ApplicationServices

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
        q.async {
            defer { DispatchQueue.main.async { self.busy = false } }
            let c = Self.detect(bundle: bundle, name: name, at: p)
            guard c != self.last else { return }
            self.last = c
            send(["scrollable": c.scrollable, "app": c.app, "browser": c.browser])
        }
    }

    static func detect(bundle: String, name: String, at p: CGPoint) -> Ctx {
        let browser = browsers[bundle]
        var ctx = Ctx(scrollable: browser != nil, app: browser ?? name, browser: browser != nil)
        // with Accessibility: what's actually under the pointer (a browser's toolbar doesn't scroll; a Finder list does)
        if AXIsProcessTrusted(), let over = underPointer(p) { ctx.scrollable = over }
        return ctx
    }

    /// Whether the element under the pointer sits inside something that scrolls; nil when Accessibility can't say.
    static func underPointer(_ p: CGPoint) -> Bool? {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.15)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(sys, Float(p.x), Float(p.y), &hit) == .success, var el = hit else { return nil }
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
}
