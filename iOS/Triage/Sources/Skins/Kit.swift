import SwiftUI
import UIKit
import CoreText

// MARK: - The kit: a theme's icons, fonts, and colors, read from Themes/ in the app
//
// Themes/README.md says what's in it. Nothing here is read until a theme is worn, and then only that theme's files.

final class Kit {
    let id: String
    /// Whether Themes/<id>/theme.json is really there. Without it, the look falls back to its Palette.
    let found: Bool
    let tint: Bool
    /// Pixel art: how many points one of its pixels takes at 1x. 0 for the rest.
    let pixel: Int
    private let all: [String: Any], phone: [String: Any]
    private var pictures: [String: UIImage?] = [:]

    static let folder: URL? = Bundle.main.url(forResource: "Themes", withExtension: nil)
    private static var kits: [String: Kit] = [:]
    static func of(_ id: String) -> Kit {
        if let k = kits[id] { return k }
        let k = Kit(id); kits[id] = k; return k
    }

    private init(_ id: String) {
        self.id = id
        var j: [String: Any] = [:]
        if let u = Self.folder?.appendingPathComponent("\(id)/theme.json"), let d = try? Data(contentsOf: u),
           let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], o["id"] as? String == id { j = o }
        all = j; found = !j.isEmpty
        phone = j["phone"] as? [String: Any] ?? [:]
        tint = j["tint"] as? Bool ?? true
        pixel = (phone["pixel"] ?? j["pixel"]) as? Int ?? 0
        registerFonts()
    }

    // MARK: Values

    /// "metrics", "row": the phone's own value first, then the shared one.
    func number(_ group: String, _ key: String) -> CGFloat? {
        let v = (phone[group] as? [String: Any])?[key] ?? (all[group] as? [String: Any])?[key]
        return (v as? NSNumber).map { CGFloat($0.doubleValue) }
    }
    func text(_ group: String, _ key: String) -> String? { (phone[group] as? [String: Any])?[key] as? String ?? (all[group] as? [String: Any])?[key] as? String }
    /// Anything only this theme has.
    var more: [String: Any] { all["more"] as? [String: Any] ?? [:] }
    var both: Bool { all["scheme"] as? String == "both" }
    var scheme: ColorScheme? { both ? nil : all["scheme"] as? String == "dark" ? .dark : .light }

    private func raw(_ mode: String, _ key: String) -> UInt32? {
        for g in [phone[mode], all[mode], more[mode]] {
            if let s = (g as? [String: Any])?[key] as? String, let v = Self.rgba(s) { return v }
        }
        return nil
    }
    /// A color by its name in theme.json, light and dark in one.
    func color(_ key: String) -> Color? {
        let first = scheme == .dark ? "dark" : "light"
        guard let l = raw(first, key) ?? raw("light", key) ?? raw("dark", key) else { return nil }
        let d = both ? raw("dark", key) ?? l : l, one = scheme == .dark
        // asked for when it's drawn, so a background you pick changes every one of them (Ground.swift)
        return Color(UIColor { [self] t in
            let dark = both ? t.userInterfaceStyle == .dark : one
            return Self.ui(Ground.dress(dark ? d : l, key, self, dark: dark))
        })
    }
    /// A color as the theme has it, whatever background you picked.
    func plain(_ key: String, dark: Bool) -> UInt32? { raw(dark ? "dark" : "light", key) ?? raw(dark ? "light" : "dark", key) }
    /// "#RRGGBB" or "#RRGGBBAA".
    static func rgba(_ s: String) -> UInt32? {
        let h = s.hasPrefix("#") ? String(s.dropFirst()) : s
        guard h.count == 6 || h.count == 8, let v = UInt32(h, radix: 16) else { return nil }
        return h.count == 6 ? v << 8 | 0xFF : v
    }
    static func ui(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat(v >> 24 & 0xFF) / 255, green: CGFloat(v >> 16 & 0xFF) / 255, blue: CGFloat(v >> 8 & 0xFF) / 255, alpha: CGFloat(v & 0xFF) / 255)
    }
    static func make(_ v: UInt32) -> Color { Color(ui(v)) }

    // MARK: Pictures

    /// An icon by its name in names.json. `on`: how it looks chosen. `small`: a pixel theme's 16x16.
    func icon(_ name: String, on: Bool = false, small: Bool = false, dark: Bool = false) -> UIImage? {
        let own = name == "appmark"
        var tries: [String] = []
        if dark { if on { tries.append(name + "-on-dark") }; tries.append(name + "-dark") }
        if on { tries.insert(name + "-on", at: dark ? 1 : 0) }
        if small { tries.insert(name + "-s", at: 0) }
        tries.append(name)
        for t in tries { if let i = picture("icons/\(t)", template: tint && !own) { return i } }
        return nil
    }
    /// Themes/<id>/art/<name>.png.
    func art(_ name: String) -> UIImage? { picture("art/\(name)", template: false) }

    private func picture(_ path: String, template: Bool) -> UIImage? {
        if let i = pictures[path] { return i }
        let i = found ? Self.folder.flatMap { UIImage(contentsOfFile: $0.appendingPathComponent("\(id)/\(path).png").path) }?
            .withRenderingMode(template ? .alwaysTemplate : .alwaysOriginal) : nil
        pictures[path] = .some(i)
        return i
    }

    // MARK: Fonts

    private static var registered: Set<String> = []
    /// Font file to family, from Themes/fonts/fonts.json.
    private static let files: [String: String] = {
        guard let u = folder?.appendingPathComponent("fonts/fonts.json"), let d = try? Data(contentsOf: u),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: [String: Any]] else { return [:] }
        return j.compactMapValues { $0["family"] as? String }
    }()
    /// Every font file the theme names (more.files), and every file of a family it names, once.
    private func registerFonts() {
        func names(_ v: Any?) -> [String] {
            if let s = v as? String { return [s] }
            if let a = v as? [Any] { return a.flatMap(names) }
            if let d = v as? [String: Any] { return d.values.flatMap(names) }
            return []
        }
        let families = Set(names(all["fonts"]) + names(phone["fonts"]) + names(more))
        let own = Self.files.filter { families.contains($0.value) }.map(\.key)
        for f in names(more["files"]) + own where !Self.registered.contains(f) {
            Self.registered.insert(f)
            guard let u = Self.folder?.appendingPathComponent("fonts/\((f as NSString).lastPathComponent)"), FileManager.default.fileExists(atPath: u.path) else { continue }
            CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)          // already there is fine
        }
    }

    /// A font that lacks some alphabets, and the one that steps in for them, so a name in Cyrillic still looks like its page.
    private static let steppingIn = ["Sniglet-ExtraBold": "Nunito-ExtraBold"]

    /// "system", "system-mono", or a family's name, in a weight. Nil when that family isn't here.
    static func font(_ family: String, _ size: CGFloat, _ w: UIFont.Weight, digits: Bool = false) -> UIFont? {
        guard let other = steppingIn[family] else { return plain(family, size, w, digits) }
        guard let f = plain(family, size, w, digits) else { return nil }
        return UIFont(descriptor: f.fontDescriptor.addingAttributes([.cascadeList: [UIFontDescriptor(name: other, size: size)]]), size: size)
    }
    private static func plain(_ family: String, _ size: CGFloat, _ w: UIFont.Weight, _ digits: Bool) -> UIFont? {
        switch family {
        case "system": return digits ? .monospacedDigitSystemFont(ofSize: size, weight: w) : .systemFont(ofSize: size, weight: w)
        case "system-mono": return .monospacedSystemFont(ofSize: size, weight: w)
        default:
            guard !UIFont.fontNames(forFamilyName: family).isEmpty else { return UIFont(name: family, size: size) }
            let d = UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: w]])
            guard digits else { return UIFont(descriptor: d, size: size) }
            let same: [[UIFontDescriptor.FeatureKey: Int]] = [[.type: kNumberSpacingType, .selector: kMonospacedNumbersSelector]]
            return UIFont(descriptor: d.addingAttributes([.featureSettings: same]), size: size)
        }
    }
}

// MARK: - Icon names

/// The screens say what they mean with an SF Symbol's name; the kit has its own names. One table between them.
enum IconNames {
    /// SF Symbol to kit icon.
    static let kit: [String: String] = [
        "house": "home", "house.fill": "home", "waveform.path.ecg": "heart", "heart": "heart", "heart.fill": "heart", "folder.fill": "folder", "folder": "folder",
        "display": "displayoff", "wrench.and.screwdriver": "tools", "wrench.and.screwdriver.fill": "tools", "gearshape": "settings", "gearshape.fill": "settings",
        "questionmark.circle": "help", "questionmark.circle.fill": "help", "bell": "alerts", "bell.badge": "alerts", "magnifyingglass": "search",
        "internaldrive": "storage", "internaldrive.fill": "storage", "externaldrive.fill": "storage", "externaldrive.badge.exclamationmark": "storage",
        "square.grid.3x3.square": "diskmap", "doc.on.doc": "dupes", "plus.square.on.square": "dupes", "clock": "forgotten", "clock.arrow.circlepath": "history",
        "calendar.badge.clock": "forgotten", "minus.square": "uninstall", "globe": "browsers", "trash": "trash", "square.stack.3d.up": "apps", "square.stack.3d.up.fill": "apps",
        "power": "startup", "arrow.up.arrow.down": "network", "chart.xyaxis.line": "history", "gamecontroller": "game", "signature": "pdf", "doc.richtext": "pdf",
        "arrow.triangle.2.circlepath": "convert", "arrow.clockwise": "convert", "character.cursor.ibeam": "rename", "pencil": "rename", "doc.on.clipboard": "clips",
        "tray.and.arrow.down": "tidy", "wand.and.stars": "autopilot", "slider.horizontal.3": "sound", "wifi": "wifi", "wifi.exclamationmark": "wifi",
        "thermometer.medium": "sensors", "stethoscope": "drives", "server.rack": "ports", "terminal": "terminal", "video": "privacy", "exclamationmark.triangle": "warning",
        "exclamationmark.triangle.fill": "warning", "display.trianglebadge.exclamationmark": "warning", "cup.and.saucer": "awake", "moon": "sleep", "cpu": "processor",
        "memorychip": "memory", "battery.100percent.bolt": "battery", "battery.25percent": "battery", "battery.75percent": "battery",
        "gauge.with.dots.needle.67percent": "speedup", "speaker.wave.2": "volume", "speaker.wave.2.fill": "volume", "arrow.uturn.backward": "undo",
        "chevron.left": "back", "arrow.left": "back", "chevron.right": "forward", "arrow.right": "forward", "arrow.up": "up", "arrow.turn.left.up": "up",
        "chevron.down": "down", "arrow.down": "down", "ellipsis": "more", "ellipsis.circle": "more", "plus": "add", "plus.circle": "add", "plus.app": "add",
        "xmark": "close", "xmark.circle": "close", "xmark.circle.fill": "close", "checkmark": "check", "checkmark.circle": "ok", "checkmark.circle.fill": "ok",
        "checkmark.seal.fill": "plan", "seal": "plan", "line.3.horizontal.decrease": "filter", "list.bullet": "list", "square.grid.2x2": "grid", "eye": "preview",
        "folder.badge.plus": "newfolder", "square.and.arrow.up": "send", "iphone.and.arrow.forward": "phone", "arrow.down.circle": "download",
        "doc.badge.arrow.up": "send", "photo.badge.arrow.down": "picture", "keyboard": "keyboard", "rectangle.and.hand.point.up.left": "trackpad", "doc": "document",
        "doc.text": "document", "photo": "picture", "photo.on.rectangle": "picture", "waveform": "music", "film": "video", "shippingbox": "installer",
        "app.dashed": "installer", "info.circle": "info", "info.circle.fill": "info", "sparkles": "ai", "lock.fill": "lock", "lock.shield": "lock",
        "lock.shield.fill": "lock", "lock.open.fill": "lock", "laptopcomputer": "computer", "pc": "computer", "laptopcomputer.and.arrow.down": "computer",
        "iphone": "phone", "iphone.gen3": "phone", "paintpalette": "appearance", "menubar.dock.rectangle": "displayoff",
    ]
    /// Kit icon to the SF Symbol that stands in for it when a theme's picture is missing.
    static let symbol: [String: String] = [
        "home": "house", "heart": "heart", "files": "folder", "space": "internaldrive", "apps": "square.stack.3d.up", "hardware": "cpu", "tools": "wrench.and.screwdriver",
        "remote": "display", "settings": "gearshape", "alerts": "bell", "help": "questionmark.circle", "search": "magnifyingglass", "diskmap": "square.grid.3x3.square",
        "dupes": "doc.on.doc", "forgotten": "clock", "uninstall": "minus.square", "browsers": "globe", "emptytrash": "trash", "startup": "power",
        "network": "arrow.up.arrow.down", "history": "chart.xyaxis.line", "game": "gamecontroller", "pdf": "signature", "convert": "arrow.triangle.2.circlepath",
        "rename": "character.cursor.ibeam", "clips": "doc.on.clipboard", "tidy": "tray.and.arrow.down", "autopilot": "wand.and.stars", "sound": "slider.horizontal.3",
        "wifi": "wifi", "sensors": "thermometer.medium", "drives": "stethoscope", "ports": "server.rack", "terminal": "terminal", "privacy": "video", "crashes": "exclamationmark.triangle",
        "stats": "gauge.with.dots.needle.67percent", "awake": "cup.and.saucer", "displayoff": "display", "sleep": "moon", "processor": "cpu", "memory": "memorychip", "storage": "internaldrive",
        "battery": "battery.75percent", "speedup": "gauge.with.dots.needle.67percent", "volume": "speaker.wave.2", "undo": "arrow.uturn.backward", "back": "chevron.left",
        "forward": "chevron.right", "chevron": "chevron.right", "up": "arrow.up", "down": "chevron.down", "more": "ellipsis", "add": "plus", "close": "xmark", "check": "checkmark",
        "filter": "line.3.horizontal.decrease", "list": "list.bullet", "grid": "square.grid.2x2", "panes": "rectangle.split.2x1", "preview": "eye",
        "newfolder": "folder.badge.plus", "send": "square.and.arrow.up", "download": "arrow.down.circle", "trash": "trash", "keyboard": "keyboard",
        "trackpad": "rectangle.and.hand.point.up.left", "folder": "folder", "document": "doc", "picture": "photo", "music": "waveform", "video": "film",
        "archive": "shippingbox", "sheet": "tablecells", "installer": "shippingbox", "ok": "checkmark.circle", "warning": "exclamationmark.triangle", "info": "info.circle",
        "ai": "sparkles", "lock": "lock", "computer": "laptopcomputer", "phone": "iphone", "appearance": "paintpalette", "plan": "seal", "appmark": "waveform.path.ecg",
    ]
    /// What to look for in the kit, and the symbol to fall back on. Takes either kind of name.
    static func find(_ n: String) -> (kit: String?, symbol: String) {
        if let s = symbol[n] { return (n, s) }
        return (kit[n], n)
    }
}
