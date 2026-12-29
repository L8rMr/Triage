import AppKit
import Carbon.HIToolbox

// MARK: - A password box or an admin prompt is waiting and nobody's there
//
// Your phone hears, whichever AI (or app) brought it up, and without that AI having to say so. Triage sees that a box is
// there and which app it's in. It never reads what's in the box, and the name of the page stays here. The PC has the
// same rules (Windows/Triage.Core/Remote/SignInWatch.cs): change both together.

/// What's waiting. Kind: "admin" (macOS wants an administrator, a keychain password, or Touch ID), "allow" (a privacy
/// prompt), "password" (a password box), "page" (a browser page whose name says it's a sign-in or a code).
struct SignIn: Equatable {
    let kind: String, app: String
    var system: Bool { kind == "admin" || kind == "allow" }
}

/// When to say so. Pure: the clock, the keyboard, and what's on screen come in from outside, so every case is tested.
struct SignInRule {
    private var key: String?, since = 0.0, seen = 0.0, before = false, told = false, looking = false
    /// Nobody's looked for this long: from here on it's worth checking the screen at all.
    static let still = 5.0
    /// It has to stay: an AI that signs in by itself, or a page passing through, isn't waiting for you.
    static let stays = 12.0
    /// A box that was already there when you left is probably one you opened yourself, so it gets longer.
    static let yours = 120.0
    /// macOS' own prompt covers the screen, so anyone there would have touched something by now.
    static let prompts = 15.0

    /// The one to tell the phone about now, once each.
    mutating func tick(now: Double, idle: Double, away: Double, at: SignIn?) -> SignIn? {
        guard idle >= Self.still else { key = nil; looking = false; return nil }
        let first = !looking; looking = true
        guard let at else { if key != nil, now - seen > 10 { key = nil }; return nil }
        // a page and then its password box, in the same app, are one sign-in
        let k = at.system ? at.kind : at.app
        if k != key { key = k; since = now; before = first; told = false }
        seen = now
        guard !told, now - since >= Self.stays, idle >= (at.system ? Self.prompts : before ? max(away, Self.yours) : max(away, Self.still)) else { return nil }
        told = true
        return at
    }

    /// It didn't go out: say it again in a minute if it's still there.
    mutating func failed(now: Double) { told = false; since = now + 60 - Self.stays }

    static func words(_ s: SignIn, _ machine: String) -> (title: String, message: String) {
        switch s.kind {
        case "admin": return ("A password is needed", "The \(machine) is asking for its password or an administrator's OK.")
        case "allow": return ("A permission prompt is waiting", "The \(machine) is asking whether an app may do something.")
        case "password": return ("A password is needed", "\(s.app) is waiting for a password on the \(machine).")
        default: return ("A sign-in is waiting", "\(s.app) is on what looks like a sign-in page on the \(machine).")
        }
    }

    private static let asks = "(sign[ -]?in|log[ -]?in|log[ -]?on)", sep = " ?[-|–—:·•] "
    private static let starts = "^(\(asks)( (to|with|or|using) .{1,40}?| page)?|verify (it['’]?s you|your .{1,30}|you are human)|(two|2)[ -](factor|step) (authentication|verification)|(enter|check) (your |the )?(code|password|passkey|email|phone)|(email |phone |account )?verification( code)?|authentication required|security (check|code)|just a moment(\\.{3}|…)?)(\(sep).*)?$"
    private static let ends = "^.{1,40}?(\(sep)| )\(asks)( or sign up| page)?$"

    /// A browser page's name that says somebody has to sign in or enter a code: "Sign in to GitHub", "Amazon Sign-In". An
    /// article about it ("How to log in to…") doesn't count.
    static func signInPage(_ page: String) -> Bool {
        let t = page.trimmingCharacters(in: .whitespacesAndNewlines)
        func m(_ p: String) -> Bool { t.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        return m(starts) || (m(ends) && !m("^(how|why|what|can['’]?t|unable|fix|the|a) "))
    }

    /// The page's own name, without what the browser adds.
    static func page(_ title: String) -> String {
        title.replacingOccurrences(of: "( [-–—] (Google Chrome|Chromium|Brave|Vivaldi|Microsoft.{0,3}Edge)( [-–—] .*)?| [-–—] (Mozilla Firefox|Opera))$", with: "", options: .regularExpression)
    }
}

final class SignInWatch {
    static let shared = SignInWatch()
    /// Settings › AI.
    static var on: Bool {
        get { UserDefaults.standard.object(forKey: "ai.signinWatch") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "ai.signinWatch") }
    }

    private var rule = SignInRule()
    private var timer: Timer?
    private let q = DispatchQueue(label: "triage.signin-watch", qos: .utility)
    /// Somebody was using this Mac from a phone. (On main.)
    private var remoteAt = 0.0
    /// The alert that's on the phone now: it comes off once there's nothing to answer. (On q.)
    private var out: String?

    func start() {     // on main
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in self?.look() }
        timer?.tolerance = 1
    }

    private func look() {
        guard Self.on, Pro.isUnlocked, !RemoteServer.shared.devices.isEmpty else { return }
        let idle = idleNow(), front = NSWorkspace.shared.frontmostApplication, away = Double(AIPrefs.awaySeconds)
        q.async {
            let now = Date().timeIntervalSince1970, at = idle < SignInRule.still ? nil : Self.waiting(front)
            if at == nil, let id = self.out { self.out = nil; RemoteServer.shared.pushAlertGone(id) }
            guard let s = self.rule.tick(now: now, idle: idle, away: away, at: at) else { return }
            let w = SignInRule.words(s, "Mac")
            AIAlerts.shared.waiting(w.title, w.message, still: { self.idleNow() >= SignInRule.still && Self.waiting(NSWorkspace.shared.frontmostApplication) != nil }) { ok, id in
                self.q.async { if ok { self.out = id } else { self.rule.failed(now: Date().timeIntervalSince1970) } }
            }
        }
    }

    /// Seconds since anybody used this Mac, here or from a phone: whoever has its screen on their phone sees the box already.
    private func idleNow() -> Double {     // on main
        let now = Date().timeIntervalSince1970; if RemoteServer.shared.watcher != nil { remoteAt = now }
        return min(AIAlerts.idleSeconds(), now - remoteAt)
    }

    // MARK: What's on screen

    /// Terminals keep "secure keyboard entry" on for hours when it's ticked in their menu, so it says nothing there. (An
    /// agent stopped at a password in a terminal has its own way to reach you.)
    private static let terminals: Set<String> = ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "dev.warp.Warp-Stable", "org.alacritty", "com.github.wez.wezterm"]

    static func waiting(_ front: NSRunningApplication?) -> SignIn? {
        // a locked Mac's own password box isn't news
        guard (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool != true else { return nil }
        // macOS draws its own prompts from programs of their own, there only while the prompt is
        for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] {
            guard let owner = w[kCGWindowOwnerName as String] as? String, let b = w[kCGWindowBounds as String] as? [String: Double],
                  (b["Width"] ?? 0) > 150, (b["Height"] ?? 0) > 80 else { continue }
            if ["SecurityAgent", "coreautha", "LocalAuthenticationRemoteService"].contains(owner) { return SignIn(kind: "admin", app: "macOS") }
            if owner == "UserNotificationCenter" { return SignIn(kind: "allow", app: "macOS") }
        }
        guard let front, front.processIdentifier != getpid() else { return nil }
        let bundle = front.bundleIdentifier ?? "", browser = ScrollContext.browsers[bundle]
        let app = browser ?? AIAlerts.clip(front.localizedName ?? "An app", 40)
        // macOS turns this on while a password box anywhere has the cursor in it, so no other app can read the typing
        if IsSecureEventInputEnabled(), !terminals.contains(bundle) { return SignIn(kind: "password", app: app) }
        if browser != nil, AXIsProcessTrusted(), let t = title(front.processIdentifier), SignInRule.signInPage(SignInRule.page(t)) { return SignIn(kind: "page", app: app) }
        return nil
    }

    private static func title(_ pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var w: CFTypeRef?, t: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &w) == .success, let w, CFGetTypeID(w) == AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success else { return nil }
        return t as? String
    }

    // MARK: Tests (the same cases as Windows/Triage.Smoke/SignInTests.cs)

    static func selfCheck() -> Int32 {
        var bad: Int32 = 0
        func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
        let box = SignIn(kind: "password", app: "Chrome"), page = SignIn(kind: "page", app: "Chrome"), admin = SignIn(kind: "admin", app: "macOS")
        func heard(_ away: Double, _ until: Double = 600, idle: (Double) -> Double = { $0 }, _ at: (Double) -> SignIn?) -> [Double] {
            var r = SignInRule()
            return stride(from: 0.0, through: until, by: 4).filter { r.tick(now: 1000 + $0, idle: idle($0), away: away, at: at($0)) != nil }
        }
        ok(heard(30) { $0 >= 60 ? box : nil } == [72], "an AI reaches a password box while you're out: once, after it's stayed a moment")
        ok(heard(30) { $0 >= 12 ? box : nil } == [32], "not before you count as away")
        ok(heard(30) { _ in box } == [120], "a sign-in you left open yourself gets two minutes")
        ok(heard(300) { _ in box } == [300], "or your own time, if that's longer")
        ok(heard(30) { _ in admin } == [20] && heard(300) { _ in admin } == [20], "an admin prompt doesn't wait for you to count as away")
        ok(heard(30) { $0 >= 60 && $0 < 70 ? box : nil } == [], "gone in ten seconds: nothing")
        ok(heard(30) { $0 >= 60 ? ($0 < 100 ? page : box) : nil } == [72], "the page and then its password box are one sign-in")
        ok(heard(30) { ($0 >= 60 && $0 < 100) || $0 >= 200 ? box : nil } == [72, 212], "a second one later is news again")
        ok(heard(30, idle: { _ in 2 }) { $0 >= 60 ? box : nil } == [], "someone's there: never")
        ok(heard(30, idle: { $0 < 300 ? $0 : $0 - 300 }) { $0 >= 60 ? box : nil } == [72, 420], "you came back, used it, and left it there")
        var f = SignInRule(); _ = f.tick(now: 1000, idle: 40, away: 30, at: nil); _ = f.tick(now: 1004, idle: 44, away: 30, at: box)
        let one = f.tick(now: 1016, idle: 56, away: 30, at: box); f.failed(now: 1016)
        let early = f.tick(now: 1040, idle: 80, away: 30, at: box), again = f.tick(now: 1080, idle: 120, away: 30, at: box)
        ok(one != nil && early == nil && again != nil, "couldn't send: again a minute later")
        for t in ["Sign in - Google Accounts", "Sign in to GitHub · GitHub", "Amazon Sign-In", "Log in | Facebook", "Facebook - log in or sign up", "Login", "Sign in to your account", "Verify it's you", "Just a moment...", "Two-factor authentication · GitHub", "Enter your password", "Okta - Sign In", "Verification code"] {
            ok(SignInRule.signInPage(t), "“\(t)” is a sign-in")
        }
        for t in ["How to log in to your router", "Why can't I sign in", "Login page design ideas for 2026", "Inbox (3) - Gmail", "The history of the password", "Signal vs. noise", "Blog in", "Sign in sheet template free download", ""] {
            ok(!SignInRule.signInPage(t), "“\(t)” isn't")
        }
        ok(SignInRule.page("Sign in - Google Accounts - Google Chrome - Alex") == "Sign in - Google Accounts" && SignInRule.page("Log in — Mozilla Firefox") == "Log in" && SignInRule.page("Sign in - Google Accounts") == "Sign in - Google Accounts", "the page's name, without the browser's")
        ok(SignInRule.words(box, "Mac").message == "Chrome is waiting for a password on the Mac.", "says which app, and nothing else")
        return bad
    }

    /// `--signin-look`: what's waiting on this screen right now, for the test with real windows.
    static func printNow() -> Never {
        let s = waiting(NSWorkspace.shared.frontmostApplication)
        print("waiting: \(s.map { "\($0.kind) in \($0.app)" } ?? "nothing") (front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"))")
        exit(0)
    }
}
