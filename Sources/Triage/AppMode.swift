import AppKit
import ApplicationServices

// MARK: - App mode: one window on the phone, edge to edge
//
// The phone picks an open window. The Mac brings it forward, (with "Fit app to phone") sizes it to the phone's shape
// at a readable size, and streams just that part of the screen at the phone's own resolution. Taps map onto the
// window. The window's old frame comes back when the phone leaves App mode or picks another window.

/// The pure math, shared rule for rule with the PC (Windows/Triage.Core/Remote/AppFit.cs). All rects are screen
/// coordinates with the origin at the top left (CG on the Mac, physical pixels on the PC).
enum AppFit {
    /// How much bigger than the phone's points a fitted window is: big enough for a desktop app's layout, small
    /// enough that its text reads on the phone without zooming.
    static let macScale: CGFloat = 1.75

    /// The window size that suits the phone: its screen in points × `k`, the phone's shape, shrunk to fit `visible`.
    static func size(view: CGSize, k: CGFloat, visible: CGSize) -> CGSize {
        guard view.width > 0, view.height > 0, visible.width > 0, visible.height > 0 else { return visible }
        let w = view.width * k, h = view.height * k
        let s = min(1, visible.width / w, visible.height / h)
        return CGSize(width: (w * s).rounded(), height: (h * s).rounded())
    }

    /// That size, centred where the window was, kept inside `visible`.
    static func place(_ window: CGRect, size: CGSize, in visible: CGRect) -> CGRect {
        let w = min(size.width, visible.width), h = min(size.height, visible.height)
        let x = min(max((window.midX - w / 2).rounded(), visible.minX), visible.maxX - w)
        let y = min(max((window.midY - h / 2).rounded(), visible.minY), visible.maxY - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// What to capture: the window grown to the picture's shape (`aspect` = width / height), kept on its display.
    /// A window too big for that shape gets bars instead of being cut.
    static func crop(_ window: CGRect, display: CGRect, aspect: CGFloat) -> CGRect {
        let i = window.intersection(display)
        guard !i.isNull, i.width >= 1, i.height >= 1, aspect > 0 else { return display }
        var c = i
        if c.width / c.height < aspect {
            let w = c.height * aspect; c.origin.x -= (w - c.width) / 2; c.size.width = w
        } else {
            let h = c.width / aspect; c.origin.y -= (h - c.height) / 2; c.size.height = h
        }
        c.size.width = min(c.width, display.width); c.size.height = min(c.height, display.height)
        c.origin.x = min(max(c.minX, display.minX), display.maxX - c.width)
        c.origin.y = min(max(c.minY, display.minY), display.maxY - c.height)
        return c
    }

    /// Where the crop lands in a picture of `out` pixels: centred, its shape kept.
    static func content(_ crop: CGRect, out: CGSize) -> CGRect {
        guard crop.width > 0, crop.height > 0 else { return CGRect(origin: .zero, size: out) }
        let s = min(out.width / crop.width, out.height / crop.height)
        let w = crop.width * s, h = crop.height * s
        return CGRect(x: (out.width - w) / 2, y: (out.height - h) / 2, width: w, height: h)
    }

    /// A spot on the phone's picture (0…1) → the screen.
    static func map(_ n: CGPoint, crop: CGRect, out: CGSize) -> CGPoint {
        let c = content(crop, out: out)
        let fx = min(max((n.x * out.width - c.minX) / max(c.width, 1), 0), 1)
        let fy = min(max((n.y * out.height - c.minY) / max(c.height, 1), 0), 1)
        return CGPoint(x: crop.minX + fx * crop.width, y: crop.minY + fy * crop.height)
    }

    /// The screen → the phone's picture (0…1); nil outside what's shown.
    static func unmap(_ p: CGPoint, crop: CGRect, out: CGSize) -> CGPoint? {
        guard crop.contains(p), out.width > 0, out.height > 0 else { return nil }
        let c = content(crop, out: out)
        return CGPoint(x: (c.minX + (p.x - crop.minX) / crop.width * c.width) / out.width,
                       y: (c.minY + (p.y - crop.minY) / crop.height * c.height) / out.height)
    }

    /// The picture's size: the phone's screen in pixels, the long side capped, even numbers for the encoder.
    static func output(view: CGSize, scale: CGFloat, maxLong: Int) -> CGSize {
        let w = view.width * scale, h = view.height * scale
        let s = min(1, CGFloat(maxLong) / max(w, h, 1))
        func even(_ v: CGFloat) -> CGFloat { CGFloat(max(160, Int((v * s).rounded()) & ~1)) }
        return CGSize(width: even(w), height: even(h))
    }

    /// `Triage --appfit-check` (CI): the same cases as the PC's Smoke test. Exit code = failures.
    static func selfCheck() -> Int32 {
        var failures: Int32 = 0
        func check(_ ok: Bool, _ what: String) { print("appfit: \(what) \(ok ? "ok" : "FAIL")"); if !ok { failures += 1 } }
        func near(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) < 0.01 && abs(a.minY - b.minY) < 0.01 && abs(a.width - b.width) < 0.01 && abs(a.height - b.height) < 0.01
        }
        func nearP(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) < 0.01 && abs(a.y - b.y) < 0.01 }
        let phone = CGSize(width: 390, height: 844)
        let tall = size(view: phone, k: 1.75, visible: CGSize(width: 1440, height: 875))
        check(tall.height == 875 && abs(tall.width / tall.height - 390.0 / 844) < 0.01, "portrait phone: as tall as the screen, the phone's shape (\(tall))")
        let wide = size(view: CGSize(width: 844, height: 390), k: 1.75, visible: CGSize(width: 1440, height: 875))
        check(wide.width == 1440 && wide.height == 665, "sideways phone: as wide as the screen (\(wide))")
        let roomy = size(view: phone, k: 1.75, visible: CGSize(width: 3000, height: 2000))
        check(roomy == CGSize(width: 683, height: 1477), "a big screen: phone × 1.75 (\(roomy))")
        let placed = place(CGRect(x: 100, y: 100, width: 800, height: 600), size: CGSize(width: 404, height: 875),
                           in: CGRect(x: 0, y: 25, width: 1440, height: 875))
        check(near(placed, CGRect(x: 298, y: 25, width: 404, height: 875)), "centred where it was, kept under the menu bar (\(placed))")
        let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let grown = crop(CGRect(x: 100, y: 100, width: 300, height: 300), display: display, aspect: 0.5)
        check(near(grown, CGRect(x: 100, y: 0, width: 300, height: 600)), "crop grows to the phone's shape, stays on screen (\(grown))")
        let big = crop(CGRect(x: 200, y: 100, width: 600, height: 600), display: display, aspect: 0.5)
        check(near(big, CGRect(x: 200, y: 0, width: 600, height: 900)), "too big: bars, never cut (\(big))")
        let out = CGSize(width: 500, height: 1000)
        check(near(content(big, out: out), CGRect(x: 0, y: 125, width: 500, height: 750)), "bars split evenly")
        check(nearP(map(CGPoint(x: 0.5, y: 0.5), crop: grown, out: out), CGPoint(x: 250, y: 300)), "the middle of the phone is the middle of the crop")
        check(nearP(map(CGPoint(x: 0, y: 0), crop: grown, out: out), CGPoint(x: 100, y: 0)), "the corner is the corner")
        check(map(CGPoint(x: 0.5, y: 0.05), crop: big, out: out).y == 0, "a tap on a bar lands on the edge")
        let back = unmap(map(CGPoint(x: 0.3, y: 0.7), crop: big, out: out), crop: big, out: out) ?? .zero
        check(abs(back.x - 0.3) < 0.001 && abs(back.y - 0.7) < 0.001, "pointer maps back to the same spot")
        check(unmap(CGPoint(x: 50, y: 50), crop: big, out: out) == nil, "a pointer outside the window isn't drawn")
        let px = output(view: phone, scale: 3, maxLong: 2200)
        check(px == CGSize(width: 1016, height: 2200), "picture: the phone's pixels, long side capped, even (\(px))")
        return failures
    }
}

// MARK: - Open windows

enum AppWindows {
    struct Win { let id: CGWindowID; let pid: pid_t; let app: String; let title: String; let bounds: CGRect }

    private static func parse(_ w: [String: Any], me: pid_t) -> Win? {
        guard (w[kCGWindowLayer as String] as? Int) == 0,
              let id = w[kCGWindowNumber as String] as? Int,
              let pid = w[kCGWindowOwnerPID as String] as? Int, pid_t(pid) != me,
              let bd = w[kCGWindowBounds as String] as? NSDictionary,
              let b = CGRect(dictionaryRepresentation: bd as CFDictionary),
              b.width >= 120, b.height >= 80,
              (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 else { return nil }
        return Win(id: CGWindowID(id), pid: pid_t(pid), app: w[kCGWindowOwnerName as String] as? String ?? "App",
                   title: w[kCGWindowName as String] as? String ?? "", bounds: b)
    }

    /// Normal windows on screen, front to back, of apps with a Dock icon (no menu-bar extras, overlays or helpers).
    static func list() -> [Win] {
        guard let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        var regular: [pid_t: Bool] = [:]
        return raw.compactMap { parse($0, me: me) }.filter { w in
            if let r = regular[w.pid] { return r }
            let r = NSRunningApplication(processIdentifier: w.pid)?.activationPolicy == .regular
            regular[w.pid] = r
            return r
        }
    }

    /// One window, wherever it is; nil once it closed.
    static func find(_ id: CGWindowID) -> Win? {
        guard let raw = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]] else { return nil }
        return raw.lazy.compactMap { parse($0, me: -1) }.first { $0.id == id }
    }

    private static var icons: [pid_t: String] = [:]

    /// The app's icon, 64 px PNG (base64), made once per app. Main thread.
    static func icon(_ pid: pid_t) -> String? {
        if let c = icons[pid] { return c }
        guard let img = NSRunningApplication(processIdentifier: pid)?.icon,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(x: 0, y: 0, width: 64, height: 64))
        NSGraphicsContext.restoreGraphicsState()
        let s = rep.representation(using: .png, properties: [:])?.base64EncodedString()
        if icons.count > 200 { icons.removeAll() }
        icons[pid] = s
        return s
    }

    /// What the phone gets: the windows, and each app's icon once.
    static func wire(_ wins: [Win]) -> [String: Any] {
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var out: [String: String] = [:]
        let ws = wins.map { w -> [String: Any] in
            if out[String(w.pid)] == nil, let i = icon(w.pid) { out[String(w.pid)] = i }
            return ["id": Int(w.id), "pid": Int(w.pid), "app": w.app, "title": w.title, "front": w.pid == front]
        }
        return ["windows": ws, "icons": out]
    }

    /// Changes when a window opens, closes or is retitled (not when one moves).
    static func signature(_ wins: [Win]) -> String { wins.map { "\($0.id):\($0.title)" }.joined(separator: "|") }
}

// MARK: - Bringing a window forward and fitting it to the phone

final class AppFocus {
    static let shared = AppFocus()        // main thread only
    private var saved: (id: CGWindowID, el: AXUIElement, frame: CGRect)?

    /// Brings the window forward and, when asked (and Accessibility is allowed), sizes it to the phone.
    /// Answers its frame now; nil when it closed.
    func focus(_ id: CGWindowID, view: CGSize, fit: Bool) -> (frame: CGRect, fitted: Bool)? {
        guard let w = AppWindows.find(id) else { return nil }
        if let s = saved, s.id != id { restore() }
        NSRunningApplication(processIdentifier: w.pid)?.activate()
        guard AXIsProcessTrusted(), let el = Self.axWindow(pid: w.pid, matching: w) else { return (w.bounds, false) }
        AXUIElementPerformAction(el, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(el, kAXMainAttribute as CFString, kCFBooleanTrue)
        guard fit, let vis = Self.visibleFrame(containing: w.bounds) else { return (w.bounds, false) }
        if saved == nil { saved = (id, el, w.bounds) }         // a re-fit (the phone turned) keeps the first frame
        let r = AppFit.place(w.bounds, size: AppFit.size(view: view, k: AppFit.macScale, visible: vis.size), in: vis)
        Self.setFrame(el, r)
        return (Self.frame(el) ?? r, true)
    }

    /// The window goes back to where it was before the phone fitted it.
    func restore() {
        guard let s = saved else { return }
        saved = nil
        if AppWindows.find(s.id) != nil { Self.setFrame(s.el, s.frame) }
    }

    /// The display a window is (mostly) on.
    static func display(for r: CGRect) -> CGDirectDisplayID? {
        var id: CGDirectDisplayID = 0, n: UInt32 = 0
        guard CGGetDisplaysWithPoint(CGPoint(x: r.midX, y: r.midY), 1, &id, &n) == .success, n > 0 else { return nil }
        return id
    }

    /// The usable part (no menu bar or Dock) of the screen a window is on, top-left origin like CG.
    static func visibleFrame(containing r: CGRect) -> CGRect? {
        guard let primary = NSScreen.screens.first?.frame.height else { return nil }
        let mid = CGPoint(x: r.midX, y: r.midY)
        let all = NSScreen.screens.map { s -> (CGRect, CGRect) in
            let f = s.frame, v = s.visibleFrame
            return (CGRect(x: f.minX, y: primary - f.maxY, width: f.width, height: f.height),
                    CGRect(x: v.minX, y: primary - v.maxY, width: v.width, height: v.height))
        }
        return (all.first { $0.0.contains(mid) } ?? all.first)?.1
    }

    private static func axWindow(pid: pid_t, matching w: AppWindows.Win) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success,
              let wins = v as? [AXUIElement], !wins.isEmpty else { return nil }
        func near(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
        }
        if let hit = wins.first(where: { el in frame(el).map { f in near(f, w.bounds) } ?? false }) { return hit }
        if !w.title.isEmpty, let hit = wins.first(where: { title($0) == w.title }) { return hit }
        return wins.first
    }

    private static func title(_ el: AXUIElement) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &v) == .success else { return nil }
        return v as? String
    }

    private static func frame(_ el: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &s) == .success,
              let pv = p, let sv = s, CFGetTypeID(pv) == AXValueGetTypeID(), CFGetTypeID(sv) == AXValueGetTypeID() else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        guard AXValueGetValue(pv as! AXValue, .cgPoint, &pt), AXValueGetValue(sv as! AXValue, .cgSize, &sz) else { return nil }
        return CGRect(origin: pt, size: sz)
    }

    private static func setFrame(_ el: AXUIElement, _ r: CGRect) {
        var size = r.size, origin = r.origin
        if let s = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, s) }
        if let p = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, p) }
        // again: some apps won't grow past the screen edge until they've moved
        if let s = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, s) }
    }
}
