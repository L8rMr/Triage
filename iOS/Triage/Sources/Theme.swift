import SwiftUI
import UIKit

/// Same names as ThemeKit.swift on the Mac.
enum CardStyle { case glass, flat, bevel, oneBit, aqua, xp, dashed }
enum Backdrop { case plain, pinstripe, scanlines }

/// The Mac's ten themes, translated for the phone. Same ids as ThemeKit.swift on the Mac so they can sync.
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
    /// Folders and files (the icon's glass folder); nil means the accent.
    var folder: Color? = nil

    static func hex(_ v: UInt32) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static let all: [Palette] = [
        Palette(id: "vitalos", name: "Triage", era: "Clinical dark", scheme: .dark,
                // the icon's night blue (Wada No. 155 Deep Indigo, No. 67 Dark Tyrian Blue) with No. 340's Sea Green and
                // Peach Red, No. 284's Apricot Yellow, and the icon's glass folder in Calamine Blue: same as the Mac
                bg: hex(0x051230), card: hex(0x0C1D3E), stroke: hex(0x1A2D52),
                accent: hex(0x00B49B), good: hex(0x00B49B), warn: hex(0xF15A30), heat: hex(0xFFDD00), glow: true,
                folder: hex(0x78CDD0)),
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
        Palette(id: "braun", name: "Braun", era: "Dieter Rams", scheme: .light,
                bg: hex(0xEDEAE3), card: hex(0xF6F4EF), stroke: hex(0xCFC9BC),
                accent: hex(0xF25C05), good: hex(0x3B7D3A), warn: hex(0xC8401A), heat: hex(0xC98A1A), radius: 6, font: "Space Grotesk"),
        Palette(id: "phosphor", name: "Phosphor", era: "CRT terminal", scheme: .dark,
                bg: hex(0x030703), card: hex(0x061206), stroke: hex(0x1E9A3E),
                accent: hex(0x33FF66), good: hex(0x33FF66), warn: hex(0xFF6B4A), heat: hex(0xFFD166), radius: 0, mono: true, glow: true,
                cardStyle: .dashed, font: "VT323", fontScale: 1.3, backdrop: .scanlines),
    ]
}

/// "Match Mac" follows whatever the Mac is wearing; picking a theme here keeps the phone on its own.
final class ThemeModel: ObservableObject {
    static let shared = ThemeModel()
    private let d = UserDefaults.standard

    @Published var macThemeID: String { didSet { d.set(macThemeID, forKey: "theme.mac"); Self.applyFonts(palette) } }
    @Published var choice: String { didSet { d.set(choice, forKey: "theme.choice"); Self.applyFonts(palette) } }

    private init() {
        macThemeID = d.string(forKey: "theme.mac") ?? "vitalos"
        choice = d.string(forKey: "theme.choice") ?? "mac"
        let saved = d.dictionary(forKey: "custom.colors") as? [String: String] ?? [:]
        colors = saved
        hidden = Set(d.stringArray(forKey: "custom.hidden") ?? [])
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
        didSet { d.set(colors, forKey: "custom.colors"); Self.applyAppearance(colors) }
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
