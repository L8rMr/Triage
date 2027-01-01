import SwiftUI
import UIKit

/// Same names as ThemeKit.swift on the Mac.
enum CardStyle { case quiet, glass, flat, bevel, oneBit, aqua, xp, dashed }
enum Backdrop { case plain, pinstripe, scanlines }

/// Each look's name and first colors: the widgets', Settings' swatches, and what a look falls back on when the kit has no
/// theme.json for it. Same ids as ThemeKit.swift on the Mac so they can sync. How the app itself looks is in Skins/.
struct Palette: Identifiable {
    let id: String
    let name: String
    let era: String
    let scheme: ColorScheme?          // nil: follow the phone
    let bg: Color, card: Color, stroke: Color
    var accent: Color, good: Color, warn: Color, heat: Color
    var radius: CGFloat = 16
    var mono = false
    var glow = false
    var cardStyle: CardStyle = .flat
    /// A bundled typeface (VT323, Ubuntu, Space Grotesk); nil keeps San Francisco.
    var font: String? = nil
    var fontScale: CGFloat = 1
    /// Win95 and XP: Tahoma isn't on the phone, so San Francisco narrowed to feel like it.
    var condensed = false
    var backdrop: Backdrop = .plain

    /// One bit: black and white only, so levels are drawn as dither patterns instead of colors.
    var oneBit: Bool { cardStyle == .oneBit }
    /// What's around its page, on its swatch in Settings; nil: nothing is.
    var rim: Color? = nil
    /// Folders and files (the icon's glass folder); nil means the accent.
    var folder: Color? = nil
    /// Which of light and dark a look that has both starts in, until someone picks. nil: the phone's.
    var starts: ColorScheme? = nil

    static func hex(_ v: UInt32) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static let all: [Palette] = [
        Palette(id: "vitalos", name: "Triage", era: "An instrument, light or dark", scheme: nil,
                // deep indigo and sea green; every pair here reads at 4.5:1 or better
                bg: duo(0xF4F6F5, 0x051230), card: duo(0xFFFFFF, 0x0F2048), stroke: duo(0xD9DFDC, 0x2A3B6B),
                accent: duo(0x0B7A5C, 0x00B49B), good: duo(0x0B7A5C, 0x00B49B), warn: duo(0xB83A14, 0xF15A30), heat: duo(0x9A4F0C, 0xF68C50),
                radius: 22, cardStyle: .quiet),
        Palette(id: "classic", name: "Triage Classic", era: "Triage, December 2026", scheme: nil,
                // the icon's night blue with sea green, peach red, and apricot yellow, and its glass folder in calamine blue
                bg: duo(0xF4F6F8, 0x051230), card: duo(0xFFFFFF, 0x0C1D3E), stroke: duo(0xD9DEE5, 0x1A2D52),
                accent: duo(0x0A7A54, 0x00B49B), good: duo(0x0A7A54, 0x00B49B), warn: duo(0xC5353B, 0xF15A30), heat: duo(0x9A4F0C, 0xFFDD00),
                folder: duo(0x23788E, 0x78CDD0), starts: .dark),
        Palette(id: "apple", name: "Apple Pro", era: "First-party, today", scheme: nil,
                bg: Color(.systemGroupedBackground), card: Color(.secondarySystemGroupedBackground), stroke: Color(.separator),
                accent: .blue, good: .green, warn: .red, heat: .orange, radius: 14, cardStyle: .glass),
        Palette(id: "aqua", name: "Aqua", era: "Mac OS X · 2001–2007", scheme: .light,
                bg: hex(0xECECEC), card: .white, stroke: hex(0xA5A5A5),
                accent: hex(0x2F7FE0), good: hex(0x2E9E3A), warn: hex(0xD8382E), heat: hex(0xD9A400), radius: 8,
                cardStyle: .aqua, backdrop: .pinstripe),
        Palette(id: "win95", name: "Windows 95", era: "1995 · beveled gray", scheme: .light,
                bg: hex(0xC0C0C0), card: hex(0xD4D0C8), stroke: hex(0x808080),
                accent: hex(0x000080), good: hex(0x008000), warn: hex(0x800000), heat: hex(0x808000), radius: 0,
                cardStyle: .bevel, fontScale: 0.95, condensed: true),
        Palette(id: "xp", name: "Windows XP", era: "2001 · Luna", scheme: .light,
                bg: hex(0xECE9D8), card: .white, stroke: hex(0xACA899),
                accent: hex(0x316AC5), good: hex(0x3C9A3C), warn: hex(0xC83C14), heat: hex(0xD9A400), radius: 3,
                cardStyle: .xp, condensed: true),
        Palette(id: "win11", name: "Windows 11", era: "2021 · Fluent", scheme: .light,
                bg: hex(0xF3F3F3), card: hex(0xFBFBFB), stroke: hex(0xE0E0E0),
                accent: hex(0x0067C0), good: hex(0x0F7B0F), warn: hex(0xC42B1C), heat: hex(0xC19C00), radius: 8),
        Palette(id: "mac1bit", name: "Macintosh", era: "1984–1991 · System 7", scheme: .light,
                bg: .white, card: .white, stroke: .black,
                accent: .black, good: .black, warn: .black, heat: .black, radius: 0, cardStyle: .oneBit),
        Palette(id: "gnome", name: "Linux", era: "Ubuntu · GNOME", scheme: .light,
                bg: hex(0xFAFAFA), card: .white, stroke: hex(0xD5D5D5),
                accent: hex(0xE95420), good: hex(0x26A269), warn: hex(0xC01C28), heat: hex(0xE5A50A), radius: 12, font: "Ubuntu"),
        Palette(id: "braun", name: "Ulm", era: "After the Ulm school · about 1970", scheme: .light,
                bg: hex(0xEDEAE3), card: hex(0xF6F4EF), stroke: hex(0xCFC9BC),
                accent: hex(0xF25C05), good: hex(0x3B7D3A), warn: hex(0xC8401A), heat: hex(0xC98A1A), radius: 6, font: "Space Grotesk"),
        Palette(id: "phosphor", name: "Phosphor", era: "CRT terminal", scheme: .dark,
                bg: hex(0x030703), card: hex(0x061206), stroke: hex(0x1E9A3E),
                accent: hex(0x33FF66), good: hex(0x33FF66), warn: hex(0xFF6B4A), heat: hex(0xFFD166), radius: 0, mono: true, glow: true,
                cardStyle: .dashed, font: "VT323", fontScale: 1.3, backdrop: .scanlines),
        Palette(id: "rpg", name: "Save Point", era: "A 16-bit adventure · 1994", scheme: .dark,
                bg: hex(0x100829), card: hex(0x2A2F8C), stroke: hex(0xFFF7D6),
                accent: hex(0xFFCE52), good: hex(0x73FFCE), warn: hex(0xFFBDCE), heat: hex(0xFFCE52), radius: 6),
        Palette(id: "rig", name: "Rig", era: "For people who play · today", scheme: .dark,
                bg: hex(0x202327), card: hex(0x30343A), stroke: hex(0x5A626A),
                accent: hex(0xFFC04A), good: hex(0xFFC04A), warn: hex(0xF6F3EC), heat: hex(0xF6F3EC), radius: 2),
        Palette(id: "daybook", name: "Daybook", era: "A paper planner · today", scheme: nil,
                bg: duo(0xFBF6EA, 0x17304A), card: duo(0xFFFDF6, 0x1F3B57), stroke: duo(0xE3D8C2, 0x2C4965),
                accent: duo(0x2B4C7E, 0xF3D79A), good: duo(0x7A3B5E, 0xEFB6CC), warn: duo(0xB1451B, 0xF3A07A), heat: duo(0xB1451B, 0xF3A07A), radius: 8),
        Palette(id: "flip", name: "Flip", era: "Clear plastic · about 2001", scheme: .light,
                bg: hex(0xF8F6FF), card: .white, stroke: hex(0xCDC0EE),
                accent: hex(0x574782), good: hex(0x3F857C), warn: hex(0xB3261E), heat: hex(0xB0664C), radius: 10),
        Palette(id: "slumber", name: "Slumber Party", era: "Vanity case · 1998", scheme: nil,
                bg: duo(0xFFF7FB, 0x2B0A20), card: duo(0xFFFFFF, 0x3A112C), stroke: duo(0xF3BCD8, 0x6B2A50),
                accent: duo(0xC80F72, 0xFF6DB4), good: duo(0xC80F72, 0xFF6DB4), warn: duo(0x6B2FC4, 0xC9A2FF), heat: duo(0xA84A00, 0xFFB05C), radius: 20,
                rim: duo(0xFF8DC5, 0x7E225B), starts: .light),
    ]
}

/// "Match Mac" follows whatever the Mac is wearing; picking a theme here keeps the phone on its own.
final class ThemeModel: ObservableObject {
    static let shared = ThemeModel()
    private let d = UserDefaults.standard

    @Published var macThemeID: String { didSet { stamp += 1; d.set(macThemeID, forKey: "theme.mac"); Self.applyFonts(palette) } }
    @Published var choice: String { didSet { stamp += 1; d.set(choice, forKey: "theme.choice"); Self.applyFonts(palette) } }

    /// Goes up whenever a color or the look changes, so what's drawn from them knows to redraw.
    private(set) var stamp = 0

    /// Something a look draws from changed: redraw it.
    func touched() { stamp += 1; objectWillChange.send() }

    private init() {
        macThemeID = d.string(forKey: "theme.mac") ?? "vitalos"
        choice = d.string(forKey: "theme.choice") ?? "mac"
        mode = d.string(forKey: "theme.mode") ?? "auto"
        let saved = d.dictionary(forKey: "custom.colors") as? [String: String] ?? [:]
        colors = saved
        backHex = d.string(forKey: "theme.background") ?? ""
        paper = d.string(forKey: "theme.wallpaper") ?? ""
        paperStrength = d.object(forKey: "theme.wallpaperStrength") as? Double ?? 0.7
        invert = d.string(forKey: "theme.invert") ?? ""
        // tools were hidden by their titles; now by a name that never changes, so a renamed tool stays hidden
        hidden = ToolIDs.fixed(Set(d.stringArray(forKey: "custom.hidden") ?? []))
        pinned = d.stringArray(forKey: "tools.pinned") ?? ToolIDs.firstPins
        Self.applyAppearance(saved)          // a local: self isn't fully set up yet here
        Self.applyFonts(palette)
    }

    /// Titles and tab labels are UIKit's, so they don't take SwiftUI's font: give them the theme's face too
    /// (VT323 on Phosphor), set before the screens rebuild for the new theme.
    static func applyFonts(_ p: Palette) {
        func face(_ size: CGFloat, _ w: UIFont.Weight) -> UIFont {
            if let f = p.font, let u = UIFont(name: f, size: size * p.fontScale) { return u }
            let sys = UIFont.systemFont(ofSize: size * (p.condensed ? p.fontScale : 1), weight: w)
            if p.condensed, let d = sys.fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.width: -0.2, .weight: w]]) as UIFontDescriptor? {
                return UIFont(descriptor: d, size: 0)
            }
            return sys
        }
        let nav = UINavigationBar.appearance()
        if p.font == nil && !p.condensed {
            nav.titleTextAttributes = nil; nav.largeTitleTextAttributes = nil
            UITabBarItem.appearance().setTitleTextAttributes(nil, for: .normal)
            return
        }
        nav.titleTextAttributes = [.font: face(17, .semibold)]
        nav.largeTitleTextAttributes = [.font: face(34, .bold)]
        UITabBarItem.appearance().setTitleTextAttributes([.font: face(10, .medium)], for: .normal)
    }

    /// Settings › Background, this phone only: your own color under everything ("" is the theme's), a wallpaper ("" for none, one of ours, or
    /// "own") and how strong it is, and colors turned over: "", "smart" (light and dark swap), or "full". Ground.swift draws them.
    @Published var backHex: String { didSet { Self.picked(backHex); stamp += 1; d.set(backHex, forKey: "theme.background") } }
    @Published var paper: String { didSet { d.set(paper, forKey: "theme.wallpaper") } }
    @Published var paperStrength: Double { didSet { d.set(paperStrength, forKey: "theme.wallpaperStrength") } }
    @Published var invert: String { didSet { if !invert.isEmpty || !oldValue.isEmpty { turnedOnce = true }; d.set(invert, forKey: "theme.invert") } }
    /// Counted up when your own picture is replaced by another.
    @Published var ownStamp = 0
    private(set) var turnedOnce = false
    /// The computer's own screen is up: nothing is turned over.
    @Published var upright = false
    /// In a look with both, your background says whether it's light or dark. (Set by the app: the widgets don't know the kits.)
    static var ground: (String) -> ColorScheme? = { _ in nil }
    static var picked: (String) -> Void = { _ in }

    /// "auto" (follow the phone), "light", or "dark", for the themes that come in both.
    @Published var mode: String { didSet { d.set(mode, forKey: "theme.mode") } }
    /// What's worn now: `mode` once someone has picked one, and until then the look's own start.
    var wornMode: String { start(palette) == .dark ? "dark" : start(palette) == .light ? "light" : mode }
    /// How this look starts, while nobody has picked light or dark.
    func start(_ p: Palette) -> ColorScheme? { d.string(forKey: "theme.mode") == nil ? p.starts : nil }
    /// What the look allows, then what you picked. The look says (Skins sets it): the widgets don't know the skins.
    static var allows: (String) -> ColorScheme? = { id in Palette.all.first { $0.id == id }?.scheme }
    var fixed: ColorScheme? { Self.allows(activeID) }
    var scheme: ColorScheme? { fixed ?? Self.ground(activeID) ?? (wornMode == "light" ? .light : wornMode == "dark" ? .dark : nil) }

    var followsMac: Bool { choice == "mac" }
    var activeID: String { followsMac ? macThemeID : choice }
    /// The theme with your colors laid over it (Settings › Colors).
    var palette: Palette {
        var p = Palette.all.first { $0.id == activeID } ?? Palette.all[0]
        if let c = color("highlights") ?? color("all") { p.accent = c }
        if let c = color("danger") { p.warn = c }       // warnings stay red unless you pick their own color
        return p
    }

    // Settings › Colors: "all" colors every kind; a kind's own color wins over it. Hex RGB strings.
    @Published var colors: [String: String] {
        didSet { stamp += 1; d.set(colors, forKey: "custom.colors"); Self.applyAppearance(colors) }
    }
    func color(_ kind: String) -> Color? { colors[kind].flatMap(UInt32.init(hexString:)).map(Palette.hex) }
    /// The tint for buttons and switches: their own color, or All buttons, or the theme's.
    var buttonTint: Color { color("buttons") ?? color("all") ?? palette.accent }
    func setColor(_ kind: String, _ hex: String?) {
        var m = colors
        m[kind] = hex
        if kind == "all", hex != nil { for k in ColorKind.allCases where k != .all { m[k.rawValue] = nil } }   // "all" means all, again
        colors = m
    }
    /// Segmented pickers (the selected choice) follow UIKit's appearance, not SwiftUI's tint.
    static func applyAppearance(_ c: [String: String]) {
        let hex = c["choices"] ?? c["all"]
        UISegmentedControl.appearance().selectedSegmentTintColor = hex.flatMap(UInt32.init(hexString:)).map { UIColor(Palette.hex($0)) }
    }

    // Settings › Show and hide: ids of Home tiles and Tools that are hidden
    @Published var hidden: Set<String> { didSet { d.set(Array(hidden), forKey: "custom.hidden") } }
    /// Up to four tools at the top of Tools, in order.
    @Published var pinned: [String] { didSet { d.set(pinned, forKey: "tools.pinned") } }
    func setPinned(_ id: String, _ on: Bool) {
        if !on { pinned.removeAll { $0 == id } } else if !pinned.contains(id) { pinned = Array((pinned + [id]).suffix(4)) }
    }
    func shown(_ id: String) -> Bool { !hidden.contains(id) }
    func setShown(_ id: String, _ on: Bool) { if on { hidden.remove(id) } else { hidden.insert(id) } }
    var macPalette: Palette { Palette.all.first { $0.id == macThemeID } ?? Palette.all[0] }

    static var current: Palette { shared.palette }
}


/// What Settings › Colors can recolor, in the order it lists them.
enum ColorKind: String, CaseIterable, Identifiable {
    case all, buttons, choices, danger, highlights
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: "All buttons"
        case .buttons: "Buttons and switches"
        case .choices: "Selected choices"
        case .danger: "Warnings"
        case .highlights: "Highlights"
        }
    }
    var blurb: String {
        switch self {
        case .all: "Every kind below at once (warnings keep their red unless you set them)"
        case .buttons: "Buttons, links, switches, and sliders"
        case .choices: "The selected segment in pickers like Day, Week"
        case .danger: "Warning text and red highlights (iOS keeps its own red on Delete buttons)"
        case .highlights: "Icons, checkmarks, and chart lines"
        }
    }
}

/// The color choices, picked to look right on dark and light themes.
let swatchHexes = ["0A84FF", "5E5CE6", "BF5AF2", "FF375F", "FF453A", "FF9F0A", "FFD60A", "30D158", "64D2FF", "8E8E93", "F2F2F7", "1C1C1E"]

extension UInt32 {
    init?(hexString: String) { guard let v = UInt32(hexString, radix: 16) else { return nil }; self = v }
}

extension Palette {
    /// One color for a light phone, one for a dark one.
    static func duo(_ light: UInt32, _ dark: UInt32) -> Color {
        func ui(_ v: UInt32) -> UIColor {
            UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
}

/// Tools by the names that never change (the widgets share this file, so the list itself is in ToolsScreen).
enum ToolIDs {
    static let firstPins = ["space", "apps", "sound", "pdf"]
    /// Until 1.1.15 a hidden tool was remembered by its title.
    private static let byTitle = [
        "Free Up Space": "space",
        "Disk Map": "diskmap",
        "Duplicate Finder": "dupes",
        "Forgotten Files": "forgotten",
        "App Uninstaller": "uninstall",
        "Browser Cleanup": "browsers",
        "Empty Trash": "emptytrash",
        "Running Apps": "apps",
        "Startup Items": "startup",
        "Network by App": "network",
        "Heart Monitor": "heart",
        "Health History": "history",
        "Game Stats": "game",
        "PDF Editor": "pdf",
        "Converter": "convert",
        "Batch Rename": "rename",
        "Clipboard": "clips",
        "Tidy Downloads": "tidy",
        "Folder Autopilot": "autopilot",
        "Volume": "sound",
        "Wi-Fi": "wifi",
        "Temperatures and Fans": "sensors",
        "Drive Health": "drives",
        "Servers and Ports": "ports",
        "Camera and Mic": "privacy",
        "Crash History": "crashes",
        "Your Stats": "stats",
        "Alerts": "alerts",
        "Keep Awake": "awake",
        "Display Off": "displayoff",
        "Sleep": "sleep",
        "Sound Mixer": "sound",
        "Apps": "apps",
        "Heart monitor": "heart",
        "Servers & Ports": "ports",
        "GPU, Fans, and Sensors": "sensors",
    ]
    static func fixed(_ hidden: Set<String>) -> Set<String> {
        Set(hidden.map { h in h.hasPrefix("tool.") ? "tool." + (byTitle[String(h.dropFirst(5))] ?? String(h.dropFirst(5))) : h })
    }
}
