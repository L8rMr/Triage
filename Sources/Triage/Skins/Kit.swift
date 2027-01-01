import SwiftUI
import AppKit

/// Themes/<id>: the icons, pictures, and tokens every one of our apps shares (Themes/README.md). Read once, the first
/// time a theme is worn; a theme you aren't wearing is never opened.
final class Kit {
    private static var all: [String: Kit] = [:]
    static func of(_ id: String) -> Kit {
        if let k = all[id] { return k }
        let k = Kit(id); all[id] = k
        return k
    }

    /// Inside the app, or the project's own folder when it runs from Xcode or `swift build`.
    static let root: URL? = {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let places = [Bundle.main.resourceURL?.appendingPathComponent("Themes"), here.appendingPathComponent("Themes")].compactMap { $0 }
        return places.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("names.json").path) }
    }()

    let id: String
    let folder: URL?
    let json: [String: Any]
    private var pictures: [String: NSImage?] = [:]

    private init(_ id: String) {
        self.id = id
        folder = Kit.root?.appendingPathComponent(id)
        let data = folder.flatMap { try? Data(contentsOf: $0.appendingPathComponent("theme.json")) }
        json = data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]
    }

    /// False until the kit has this theme: the skin then falls back to SF Symbols and its own colors.
    var exists: Bool { !json.isEmpty }
    /// Every icon has a `-dark` drawing beside it.
    lazy var darkIcons: Bool = value("more", "darkIcons") as? Bool ?? false
    var tinted: Bool { json["tint"] as? Bool ?? true }
    /// Above 0: true pixels, scaled only by whole numbers and never smoothed.
    var pixel: Int { (json["pixel"] as? NSNumber)?.intValue ?? 0 }

    // worked out once: every page asks for these all the time
    lazy var palette = Palette(self)
    lazy var metrics = Metrics(self)
    /// With Increase Contrast on: no second or third ink, and no faint lines.
    lazy var sharp: Palette = { var p = Palette(self); p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.edge; p.ruleRaised = p.edge; return p }()

    /// `value("more", "heights", "toolbar")`
    func value(_ path: String...) -> Any? { value(path) }
    private func value(_ path: [String]) -> Any? {
        var at: Any? = json
        for p in path { at = (at as? [String: Any])?[p] }
        return at
    }
    func number(_ path: String..., or fallback: CGFloat) -> CGFloat { (value(path) as? NSNumber).map { CGFloat($0.doubleValue) } ?? fallback }
    func text(_ path: String...) -> String? { value(path) as? String }

    // MARK: Colors

    /// A color by its name in theme.json (or in `more`), following light and dark when the theme has both.
    func color(_ name: String, _ fallback: Color = .gray) -> Color {
        func hex(_ mode: String) -> NSColor? { ((value([mode, name]) ?? value(["more", mode, name])) as? String).flatMap(NSColor.init(kit:)) }
        switch (hex("light"), hex("dark")) {
        case (nil, nil): return fallback
        // asked for when it's drawn, so a background you pick changes every one of them (Ground.swift)
        case (let l?, nil): return Color(nsColor: NSColor(name: nil) { _ in Ground.dress(l, name, self, dark: false) })
        case (nil, let d?): return Color(nsColor: NSColor(name: nil) { _ in Ground.dress(d, name, self, dark: true) })
        case (let l?, let d?): return Color(nsColor: NSColor(name: nil) { [self] in
            let dark = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return Ground.dress(dark ? d : l, name, self, dark: dark)
        })
        }
    }

    // MARK: Pictures

    /// `on`: the chosen look, when the theme has one. `small`: the 16-pixel drawing of a pixel theme.
    /// `dark`: the drawing for dark mode, in the themes that have one.
    func icon(_ name: String, on: Bool = false, small: Bool = false, dark: Bool = false) -> NSImage? {
        let tries = [on ? name + "-on" : nil, dark && darkIcons ? name + "-dark" : nil, small && pixel > 0 ? name + "-s" : nil, name].compactMap { $0 }
        for t in tries { if let i = picture("icons/\(t).png", template: tinted && name != "appmark") { return i } }
        return nil
    }
    func art(_ name: String) -> NSImage? { picture("art/\(name)", template: false) }

    private func picture(_ path: String, template: Bool) -> NSImage? {
        if let hit = pictures[path] { return hit }
        let img = folder.flatMap { NSImage(contentsOf: $0.appendingPathComponent(path)) }
        img?.isTemplate = template
        pictures[path] = .some(img)
        return img
    }
}

extension NSColor {
    /// "#RRGGBB" or "#RRGGBBAA", alpha last.
    convenience init?(kit s: String) {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard t.count == 6 || t.count == 8, var v = UInt64(t, radix: 16) else { return nil }
        if t.count == 6 { v = v << 8 | 0xFF }
        func part(_ shift: UInt64) -> CGFloat { CGFloat((v >> shift) & 0xFF) / 255 }
        self.init(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
    }
}

extension Color {
    /// One color for light and one for dark: it follows the window it's in.
    static func modes(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

// MARK: - Icon names

/// The app asks for icons by their SF Symbol name, as it always has. This is each one's name in the kit (Themes/names.json).
enum KitNames {
    static func of(_ symbol: String) -> String? {
        if let hit = table[symbol] { return hit }
        return symbol.hasSuffix(".fill") ? table[String(symbol.dropLast(5))] : nil
    }
    private static let table: [String: String] = [
        "house": "home", "heart": "heart", "heart.text.square": "heart", "waveform.path.ecg": "heart", "waveform.path.ecg.rectangle": "heart", "bolt.heart": "heart",
        "folder": "folder", "externaldrive.badge.minus": "space", "internaldrive": "storage", "externaldrive": "storage", "square.grid.2x2": "grid", "cpu": "processor",
        "wrench.and.screwdriver": "tools", "gearshape": "settings", "bell": "alerts", "bell.badge": "alerts", "questionmark.circle": "help", "questionmark": "help",
        "magnifyingglass": "search", "sparkle.magnifyingglass": "search", "square.grid.3x3.square": "diskmap", "doc.on.doc": "dupes", "clock.badge.questionmark": "forgotten",
        "trash.square": "uninstall", "globe": "browsers", "safari": "browsers", "power": "startup", "network": "network", "arrow.up.arrow.down": "network",
        "chart.xyaxis.line": "history", "clock.arrow.circlepath": "history", "clock": "forgotten", "doc.richtext": "pdf", "arrow.triangle.2.circlepath": "convert", "arrow.down.doc": "convert",
        "character.cursor.ibeam": "rename", "doc.on.clipboard": "clips", "tray.and.arrow.down": "tidy", "wand.and.stars": "autopilot", "slider.vertical.3": "sound",
        "wifi": "wifi", "fan": "sensors", "thermometer.medium": "sensors", "stethoscope": "drives", "server.rack": "ports", "video": "privacy", "exclamationmark.triangle": "warning",
        "moon.zzz": "sleep", "memorychip": "memory", "battery.100": "battery", "battery.25": "battery", "battery.100.bolt": "battery", "powerplug": "battery",
        "speedometer": "speedup", "flame": "speedup", "gauge.with.dots.needle.33percent": "speedup", "speaker.wave.2": "volume", "speaker": "volume",
        "arrow.uturn.backward": "undo", "chevron.left": "back", "chevron.right": "forward", "chevron.compact.right": "forward", "arrow.up": "up", "chevron.down": "down",
        "ellipsis": "more", "plus": "add", "plus.circle": "add", "xmark": "close", "xmark.circle": "close", "checkmark": "check", "line.3.horizontal.decrease": "filter",
        "line.3.horizontal.decrease.circle": "filter", "list.bullet": "list", "rectangle.split.2x1": "panes", "sidebar.right": "preview", "eye": "preview",
        "folder.badge.plus": "newfolder", "plus.rectangle.on.folder": "newfolder", "square.and.arrow.up": "send", "square.and.arrow.down": "download", "arrow.down.circle": "download",
        "trash": "trash", "keyboard": "keyboard", "command": "keyboard", "doc": "document", "doc.text": "document", "text.alignleft": "document", "note.text": "document",
        "photo": "picture", "film": "video", "waveform": "music", "doc.zipper": "archive", "archivebox": "archive", "shippingbox": "installer", "checkmark.circle": "ok",
        "checkmark.seal": "ok", "checkmark.shield": "ok", "info.circle": "info", "lightbulb": "info", "text.bubble": "ai", "message": "ai", "sparkles": "ok",
        "lock": "lock", "hand.raised": "lock", "laptopcomputer": "computer", "menubar.rectangle": "computer", "menubar.dock.rectangle": "computer", "macwindow": "computer",
        "iphone": "phone", "iphone.gen3": "phone", "iphone.radiowaves.left.and.right": "phone", "paintpalette": "appearance", "creditcard": "plan", "hourglass": "forgotten",
        "calendar.badge.clock": "forgotten", "calendar": "forgotten", "hammer": "tools", "mug": "tools", "chevron.left.forwardslash.chevron.right": "document", "arrow.clockwise": "convert",
        "questionmark.folder": "folder", "app": "apps", "tray": "tidy", "hare": "speedup", "tortoise": "awake", "leaf": "ok", "cross.case": "info", "trash.slash": "trash",
    ]
}
