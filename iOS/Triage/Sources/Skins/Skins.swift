import SwiftUI

// MARK: - The 16 looks
//
// One line each. A look lives in its own folder under Skins/; whoever builds one edits only that folder.

enum Skins {
    static let makers: [(id: String, make: @MainActor () -> any Skin)] = [
        ("vitalos", { TriageSkin() }),
        ("classic", { ClassicSkin() }),
        ("apple", { AppleSkin() }),
        ("aqua", { AquaSkin() }),
        ("win95", { Win95Skin() }),
        ("xp", { XPSkin() }),
        ("win11", { Win11Skin() }),
        ("mac1bit", { MacintoshSkin() }),
        ("gnome", { LinuxSkin() }),
        ("braun", { UlmSkin() }),
        ("phosphor", { PhosphorSkin() }),
        ("rpg", { SavePointSkin() }),
        ("rig", { RigSkin() }),
        ("daybook", { DaybookSkin() }),
        ("flip", { FlipSkin() }),
        ("slumber", { SlumberSkin() }),
    ]

    @MainActor static func make(_ id: String) -> any Skin { (makers.first { $0.id == id } ?? makers[0]).make() }

    /// nil: light and dark. Asked for often, so it's remembered.
    static func scheme(_ id: String) -> ColorScheme? {
        if let s = schemes[id] { return s }
        let s = MainActor.assumeIsolated { make(id).scheme }
        schemes[id] = .some(s)
        return s
    }
    private static var schemes: [String: ColorScheme?] = [:]

    /// The look being worn, made when it's first needed. Your own colors make a new one, so everything redraws.
    @MainActor static var current: any Skin {
        let m = ThemeModel.shared, key = "\(m.activeID) \(m.stamp)"
        if let w = worn, w.key == key { return w.skin }
        let s = make(m.activeID)
        worn = (key, s)
        return s
    }
    @MainActor private static var worn: (key: String, skin: any Skin)?

    /// Its colors and sizes, with the colors you picked laid over them.
    static var tokens: Tokens {
        let m = ThemeModel.shared
        if let c = cached, c.id == m.activeID, c.stamp == m.stamp { return c.tokens }
        var t = MainActor.assumeIsolated { make(m.activeID).makeTokens() }
        t.settle()
        if let c = m.color("highlights") ?? m.color("all") { t.accent = c; t.accentText = c }
        if let c = m.color("buttons") ?? m.color("all") { t.action = c; t.actionInk = nil }
        if let c = m.color("danger") { t.warn = c; t.warnInk = nil; t.warnText = c; t.danger = c; t.dangerInk = nil }
        cached = (m.activeID, m.stamp, t)
        return t
    }
    private static var cached: (id: String, stamp: Int, tokens: Tokens)?
}

/// What a look is made of. Every screen's color comes from here (Color.ink, Color.quiet, Color.phosphor…).
struct Tokens: Sendable {
    var bg = Color.white, surface = Color.white, sidebar = Color.white
    /// Text, second text, and the faintest that can still be read.
    var ink = Color.black, dim = Color.gray, hint = Color.gray
    /// Hairlines, the edge of a control, and the empty part of a bar.
    var line = Color.gray, edge = Color.gray, track = Color.gray
    var accent = Color.blue, accentInk: Color? = nil
    /// The main button. Usually the accent. A nil ink means whichever of black and white reads.
    var action = Color.blue, actionInk: Color? = nil
    var good = Color.green, busy = Color.orange, warn = Color.red, warnInk: Color? = nil
    /// The same four as words and small icons on the page: `settle()` fills in whatever a look leaves out. Some looks'
    /// colors are for a dark screen or a yellow key and can't be read on paper; those turn into ink.
    var accentText: Color! = nil, goodText: Color! = nil, busyText: Color! = nil, warnText: Color! = nil
    /// A page's headline, where it's brighter than the rest. `settle()` makes it ink.
    var headline: Color! = nil
    /// The button that deletes.
    var danger: Color! = nil, dangerInk: Color? = nil
    var selection = Color.gray, selectionInk = Color.black
    var field = Color.white, button = Color.white, buttonInk = Color.black
    var shade = Color.black.opacity(0.4), shadow = Color.black.opacity(0.2)
    var folder: Color? = nil
    /// A file's own icon, while it has no picture. nil: the quiet text's color.
    var file: Color? = nil
    /// How far left of its margin a line may run on Remote's page. nil: to the edge of the screen.
    var bleed: CGFloat? = nil

    var radius: CGFloat = 16, border: CGFloat = 1
    /// The page's side margin, the space between groups, and inside a group.
    var pad: CGFloat = 16, gap: CGFloat = 18, inset: CGFloat = 18
    var row: CGFloat = 44, buttonHeight: CGFloat = 50, field_: CGFloat = 46, tab: CGFloat = 64

    /// Point sizes, before the reader's own text size.
    var sizes = Sizes()
    struct Sizes: Sendable { var h1: CGFloat = 32, title: CGFloat = 20, h2: CGFloat = 17, body: CGFloat = 16, small: CGFloat = 13, number: CGFloat = 32 }
    /// Families: "system", "system-mono", or a name.
    var fonts = Fonts()
    struct Fonts: Sendable { var body = "system", bold = "system", title = "system", mono = "system-mono", number = "system" }
}

extension Tokens {
    mutating func settle() {
        let on = [bg, surface], red = Palette.duo(0xB3261E, 0xFF8A80)
        accentText = accentText ?? Readable.first([accent], on: on, or: ink)
        goodText = goodText ?? Readable.first([good], on: on, or: ink)
        busyText = busyText ?? Readable.first([busy], on: on, or: ink)
        warnText = warnText ?? Readable.first([warn], on: on, or: ink)
        headline = headline ?? ink
        if danger == nil { danger = Readable.first([warn], on: on, or: red); dangerInk = nil }
    }

    /// From Themes/<id>/theme.json, or the old Palette when the kit hasn't got this look yet.
    static func from(_ id: String) -> Tokens {
        let k = Kit.of(id), p = Palette.all.first { $0.id == id } ?? Palette.all[0]
        var t = Tokens()
        t.radius = k.number("metrics", "radius") ?? p.radius
        guard k.found else {
            t.bg = p.bg; t.surface = p.card; t.sidebar = p.bg; t.line = p.stroke; t.edge = p.stroke; t.track = Color.primary.opacity(0.12)
            t.ink = p.scheme == .dark && p.glow ? p.accent : .primary
            t.dim = id == "vitalos" ? Palette.duo(0x4A5954, 0xA9B4CC) : Color(uiColor: .secondaryLabel); t.hint = t.dim
            t.accent = p.accent; t.action = p.accent; t.good = p.good; t.busy = p.heat; t.warn = p.warn
            t.selection = p.accent.opacity(0.16); t.selectionInk = t.ink; t.field = p.card; t.button = p.card; t.buttonInk = t.ink; t.folder = p.folder
            let f = p.font ?? (p.mono ? "system-mono" : "system")
            t.fonts = Fonts(body: f, bold: f, title: f, mono: p.mono ? f : "system-mono", number: f)
            let s = p.fontScale; t.sizes = Sizes(h1: 32 * s, title: 20 * s, h2: 17 * s, body: 16 * s, small: 13 * s, number: 32 * s)
            return t
        }
        func c(_ key: String, _ or: Color) -> Color { k.color(key) ?? or }
        t.bg = c("bg", p.bg); t.surface = c("surface", p.card); t.sidebar = c("sidebar", t.bg)
        t.ink = c("ink", .primary); t.dim = c("dim", .secondary); t.hint = c("ink3", t.dim)
        t.line = c("lineOnSurface", c("line", p.stroke)); t.edge = c("edge", t.line); t.track = c("trackOnSurface", c("track", t.line))
        t.accent = c("accent", p.accent); t.accentInk = k.color("accentInk"); t.action = t.accent; t.actionInk = t.accentInk
        t.good = c("good", p.good); t.busy = c("busy", p.heat); t.warn = c("warn", p.warn); t.warnInk = k.color("warnInk")
        if t.warnInk != nil { t.danger = t.warn; t.dangerInk = t.warnInk }
        t.accentText = Readable.first([t.accent, k.color("orangeText"), k.color("link")].compactMap { $0 }, on: [t.bg, t.surface], or: t.ink)
        t.selection = c("selection", t.accent.opacity(0.16)); t.selectionInk = c("selectionInk", t.ink)
        t.field = c("field", t.surface); t.button = c("button", t.surface); t.buttonInk = c("buttonInk", t.ink)
        t.shade = c("shade", t.shade); t.shadow = c("shadow", t.shadow); t.folder = k.color("folder")
        func m(_ key: String, _ or: CGFloat) -> CGFloat { k.number("metrics", key) ?? or }
        t.border = m("border", 1); t.pad = m("pad", 16); t.gap = m("gap", 18); t.row = max(44, m("row", 44))
        t.buttonHeight = max(44, m("button", 50)); t.field_ = max(44, m("field", 46)); t.tab = max(48, m("tab", 64)); t.inset = t.pad >= 16 ? 18 : t.pad
        func s(_ key: String, _ or: CGFloat) -> CGFloat { k.number("sizes", key) ?? or }
        // a desktop's 11-point text is too small on a phone, whatever the year
        t.sizes = Sizes(h1: s("h1", 32), title: s("title", 20), h2: max(15, s("h2", 17)), body: max(15, s("body", 16)), small: max(12, s("small", 13)), number: s("number", 32))
        func f(_ key: String, _ or: String) -> String { let n = k.text("fonts", key) ?? or; return Kit.font(n, 12, .regular) == nil ? "system" : n }
        let body = f("body", "system")
        t.fonts = Fonts(body: body, bold: f("bold", body), title: f("title", body), mono: f("mono", "system-mono"), number: f("number", body))
        return t
    }
}
