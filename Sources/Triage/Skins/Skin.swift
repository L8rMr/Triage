import SwiftUI
import AppKit

// MARK: - What a theme is made of
//
// A page says what it's made of (a heading, a meter, a main button) and never asks which theme is on. The skin draws each
// piece, puts the window together around the page, and arranges Home. One folder per theme under Skins/. The guide for
// writing one: /tmp/era/tools/mac-SKINS.md while the themes are being built.

/// Every color, by its job.
struct Palette {
    var bg: Color, side: Color, raised: Color
    var ink: Color, ink2: Color, ink3: Color
    var rule: Color, edge: Color, track: Color, hover: Color
    var pick: Color, pickInk: Color
    var accent: Color, onAccent: Color
    var good: Color, heat: Color, strain: Color, onStrain: Color
    var field: Color, button: Color, buttonInk: Color
    var shade: Color, windowEdge: Color, shadow: Color
    /// Hairlines and empty bars on a raised surface, where the page's own would vanish.
    var ruleRaised: Color, trackRaised: Color
    /// Things a chart has to tell apart, in order.
    var series: [Color]
    /// What main buttons, ticks, and switches are filled with, in a theme whose icons and links have another color. nil: the accent.
    var fill: Color? = nil
    /// A folder in a list. nil: the accent.
    var folder: Color? = nil

    /// Straight from the kit. A skin changes what it wants afterward.
    init(_ k: Kit) {
        bg = k.color("bg", .white); side = k.color("sidebar", .white); raised = k.color("surface", .white)
        ink = k.color("ink", .black); ink2 = k.color("dim", .gray); ink3 = k.color("ink3", ink2)
        rule = k.color("line", .gray); edge = k.color("edge", rule); track = k.color("track", rule); hover = k.color("hover", k.color("selection").opacity(0.5))
        pick = k.color("selection"); pickInk = k.color("selectionInk", ink)
        accent = k.color("accent", .blue); onAccent = k.color("accentInk", .white)
        good = k.color("good", .green); heat = k.color("busy", .orange); strain = k.color("warn", .red); onStrain = k.color("warnInk", .white)
        field = k.color("field", bg); button = k.color("button", bg); buttonInk = k.color("buttonInk", ink)
        shade = k.color("shade", .black.opacity(0.4)); windowEdge = k.color("windowEdge", edge); shadow = k.color("shadow", .black.opacity(0.3))
        ruleRaised = k.color("lineOnSurface", rule); trackRaised = k.color("trackOnSurface", track)
        series = [accent, ink2, heat, good, strain]
    }

    /// The colors a theme had before it got a skin of its own.
    init(_ t: AppTheme) {
        bg = t.bg; side = t.sidebar; raised = t.card
        ink = .primary; ink2 = .secondary; ink3 = Color(nsColor: .tertiaryLabelColor)
        rule = t.stroke; edge = t.stroke; track = Color.primary.opacity(0.08); hover = Color.primary.opacity(0.05)
        pick = t.selection; pickInk = t.selectionText
        accent = t.accent; onAccent = .white
        good = t.good; heat = t.net; strain = t.warn; onStrain = .white
        field = Color.primary.opacity(0.06); button = t.card; buttonInk = .primary
        shade = .black.opacity(0.35); windowEdge = t.stroke; shadow = .black.opacity(0.3)
        ruleRaised = t.stroke; trackRaised = Color.primary.opacity(0.08)
        series = [t.cpu, t.mem, t.net, t.good, t.heat]
    }
}

struct Metrics {
    var row: CGFloat = 44, fileRow: CGFloat = 30, button: CGFloat = 28, field: CGFloat = 28
    var radius: CGFloat = 8, buttonRadius: CGFloat = 8, fieldRadius: CGFloat = 8, border: CGFloat = 1
    var buttonPad: CGFloat = 14
    var pad: CGFloat = 28, gap: CGFloat = 16, top: CGFloat = 24, sidebar: CGFloat = 212
    /// Pages stop growing here and stay at the left. Files and Disk Map use the full width.
    var widest: CGFloat = .infinity
    /// Lists and groups sit in boxes. False: rules inside them stop at the page's margin.
    var boxed = true
    /// An app on Apps, and a group on Free Up Space.
    var appRow: CGFloat = 48, groupRow: CGFloat = 62
    /// Files and Apps show whole rows only: what doesn't fit at the foot waits for a scroll.
    var wholeRows = false
    /// Kit icons beside text, against the text's own size.
    var iconScale: CGFloat = 1.25
    /// The Tools page: its groups one under another, in tiles at least this wide. 0: four columns of short lines.
    var toolTile: CGFloat = 0
    /// Settings' sections across the top, drawn as a `choice`. False: down the side.
    var settingsTabs = false
    /// The columns after a file's name. An alphabet of another width may want more or less.
    var fileDate: CGFloat = 128, fileSize: CGFloat = 104, fileKind: CGFloat = 100
    /// The menu bar panel's column of names, and the narrowest a box of facts in Hardware may be.
    var panelName: CGFloat = 76, factBox: CGFloat = 200
    /// The picture of a file in its preview. `drawn`: how big the theme's own icon is there, when a pixel theme has one that suits.
    var preview: CGFloat = 164, drawn: CGFloat?
    /// Files' heading takes two lines: the name and its tools, then the path and the filter.
    var tallFilesHead = false
    /// With two folders open, both fit in the window: the preview waits over the list until a file is picked, "Delete?" goes, and in a
    /// narrow window so does the list of folders.
    var snugPanes = false
    /// With two folders open, the list still says when each file changed. False: the names take that room.
    var snugDates = true

    init() {}
    init(_ k: Kit) {
        row = k.number("metrics", "row", or: 44); button = k.number("metrics", "button", or: 28); field = k.number("metrics", "field", or: 28)
        radius = k.number("metrics", "radius", or: 8); buttonRadius = radius; fieldRadius = radius; border = k.number("metrics", "border", or: 1)
        pad = k.number("metrics", "pad", or: 28); gap = k.number("metrics", "gap", or: 16); sidebar = k.number("metrics", "sidebar", or: 212)
    }
}

/// How the pulse is drawn. When and how high it beats is never up to a skin (PulseTrace.swift).
struct PulseStyle {
    enum Place { case home, heart, strip, panel, chip }
    var width: CGFloat = 1.6
    /// Points a second. The line then holds whole beats, evenly spaced. nil: three seconds across, as before.
    var speed: CGFloat? = nil
    var gap: CGFloat = 20
    /// How strong the oldest part is, 0 to 1. It fades evenly from the tip.
    var old: Double = 0.45
    var dot: CGFloat = 1.5                 // against the line's width; 0: none
    var halo = false
    var glow: CGFloat = 0
    var endFade: CGFloat = 0
    /// Where the flat line sits, and how near the top the spike comes, as parts of the height.
    var base: CGFloat = 0.62, top: CGFloat = 0.07
    var grid: Color? = nil
    /// Pixels: the line is laid in squares of this many points, and nothing is smoothed.
    var snap: CGFloat = 0
    /// Behind the line in the menu bar panel, for a heart that's a light in the dark.
    var back: Color? = nil
}

// MARK: - The pieces, as a page hands them over

enum ButtonKind { case main, normal, quiet, danger }
struct ButtonParts {
    let label: AnyView
    let kind: ButtonKind
    let pressed: Bool, hover: Bool, on: Bool, focused: Bool
    let small: Bool, large: Bool
}
struct CheckParts { let on: Bool, some: Bool, enabled: Bool, hover: Bool, label: AnyView? }
struct SwitchParts { let on: Bool, enabled: Bool, small: Bool, label: AnyView? }
struct ChoiceParts {
    struct Option: Identifiable { let id: Int, label: String, symbol: String?, on: Bool, pick: () -> Void }
    let options: [Option]
    let iconOnly: Bool
}
/// `move` takes 0 to 1.
struct SlideParts { let value: Double, enabled: Bool, small: Bool, move: (Double) -> Void }
struct MeterParts {
    enum Tone { case reading, progress, heat, strain }
    let value: Double, mark: Double?, tone: Tone, raised: Bool
    /// Which reading it is ("memory"), where the page knows, for a look with a color for each.
    var id: String? = nil
}
struct HeadParts {
    /// The page's name, small, when `title` is a sentence about what it found.
    let kicker: String?
    let title: String
    let note: String?
    /// Home and Heart speak louder.
    let big: Bool
    let icon: String?
    let trailing: AnyView?
}
/// What a surface is for. Most eras draw a group as a box; Triage draws one as two hairlines.
/// `table`: a list with its headings. `row`: one line in it. `pane`: one of two halves side by side. `tile`: one of a few facts next to
/// each other. `cell`: one of many. `need`: something waiting for you. `float`: over the page.
enum CardKind { case group, table, pane, tile, row, cell, need, float }
/// `inset`: how much room the content already leaves at its sides. A look without boxes takes it back, so words line up with the page;
/// a look with boxes adds its own where it's 0.
struct CardParts { let kind: CardKind, radius: CGFloat, inset: CGFloat }
struct RowParts { let selected: Bool, hover: Bool, odd: Bool, inset: CGFloat }
struct ColumnParts { let title: String, sorted: Bool, ascending: Bool, right: Bool }
struct NoteParts {
    enum Kind { case empty, trouble, info, waiting }
    let kind: Kind, icon: String?, title: String, text: String, action: AnyView?
}
struct UndoParts { let text: String, undo: (() -> Void)?, close: () -> Void }
struct TileParts { let title: String, text: String, icon: String, symbol: String, pinned: Bool, hover: Bool }
/// A line in the list of folders: a group's name, a place, or a way to add one. `inline`: it's under Files in the skin's own sidebar.
struct PlaceParts {
    enum Kind { case heading, place, add }
    let kind: Kind, name: String, symbol: String, note: String?, dot: Color?, on: Bool, inline: Bool, eject: (() -> Void)?
}
/// Free Up Space, for a skin that lays the page out itself: what could go, what's ticked, and every action the page has.
struct SpaceParts {
    let list: [CleanTarget], measuring: Bool, total: Int64, picked: Int64, working: String?
    let on: (CleanTarget) -> Bool, some: (CleanTarget) -> Bool, bytes: (CleanTarget) -> Int64, partOn: (CleanTarget, CleanPart) -> Bool
    let toggle: (CleanTarget) -> Void, togglePart: (CleanTarget, CleanPart) -> Void, setAll: (CleanTarget, Bool) -> Void
    /// The question, about everything ticked or about one group.
    let ask: () -> Void, askOne: (CleanTarget) -> Void, measure: () -> Void
    /// What the last clear did, with Undo.
    let result: AnyView?
}
struct TagParts { enum Tone { case plain, good, heat, strain }; let text: String, tone: Tone }

/// A question with named answers. Cancel is added by itself, first; the last answer is the main one.
struct Question {
    struct Row: Identifiable { var id: String { name }; let name: String, amount: String, note: String }
    struct Answer { let label: String; var danger = false; let run: () -> Void }
    var title: String
    var rows: [Row] = []
    var text = ""
    /// Too long to say in one breath (every file by name): it scrolls.
    var list = ""
    var answers: [Answer]
    var cancel = "Cancel"
}

/// Free Up Space, worked out: a skin that arranges the page itself lays these out and calls them.
struct SpaceFacts {
    struct Group: Identifiable {
        let id: String, title: String, detail: String, symbol: String
        /// nil: still being measured.
        let size: Int64?
        /// What's ticked of it, in bytes and in words when it's only some.
        let ticked: Int64, some: String?
        let on: Bool, safe: Bool
        let parts: [CleanPart]
        let toggle: () -> Void
        let has: (CleanPart) -> Bool, flip: (CleanPart) -> Void
        /// Tick everything in it, or nothing.
        let all: (Bool) -> Void
        /// Asks about just this one.
        let ask: () -> Void
    }
    let groups: [Group]
    let total: Int64, ticked: Int64, measuring: Bool
    /// "Clearing…" while it is.
    let working: String?
    let clear: () -> Void, again: () -> Void
    /// What the last clear did, with its buttons.
    let result: AnyView?
}
/// Settings: its list of sections, and the one that's open, for a skin that puts them in places of its own. `page` doesn't scroll by itself.
struct SettingsParts {
    struct Line: Identifiable { let id: String, title: String, icon: String, symbol: String, on: Bool, pick: () -> Void }
    let lines: [Line]
    let title: String
    let page: AnyView
}

/// An era's own extra: a switch in Settings, Appearance, and whatever the skin does with it.
struct Extra: Identifiable {
    let id: String, title: String, text: String
    var on: Bool { UserDefaults.standard.object(forKey: "extra.\(id)") as? Bool ?? true }
}

struct HomePart: Identifiable { let id: String, title: String }
enum ExtraPlace { case home, heart, history, files, space, panel }
/// The top of Home and Heart: a sentence, the bpm, and the big pulse.
struct HeroParts { let kicker: String, title: String, place: PulseStyle.Place, height: CGFloat, between: AnyView? }

/// How full the disk is and what could go, on Free Up Space: `ticked` is what a clear would move.
struct DiskParts {
    struct Group: Identifiable { let id: String, title: String, bytes: Int64, on: Bool }
    let groups: [Group], free: Int64, total: Int64
    let tick: (String) -> Void
    var ticked: Int64 { groups.filter(\.on).reduce(0) { $0 + $1.bytes } }
    var untouched: Int64 { max(0, groups.filter { !$0.on }.reduce(0) { $0 + $1.bytes }) }
}

/// The finished page with the undo message and the tour over it. A shell puts the window around it.
struct ShellParts { let page: AnyView }

// MARK: - The skin

protocol Skin {
    var id: String { get }

    // Tokens
    var palette: Palette { get }
    var metrics: Metrics { get }
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font
    func pulse(_ place: PulseStyle.Place) -> PulseStyle
    /// The color of the heart: by default it follows the word. An era with one ink, or one light, says so here.
    func beat(_ bpm: Double) -> Color
    /// Its word, where the skin draws it itself. By default the one every app of ours says.
    func beatWord(_ bpm: Double) -> String
    /// Controls drawn by macOS (the looks from before skins). Skins draw their own.
    var native: Bool { get }
    /// The ways from before skins where no piece says otherwise: SF Symbols for icons, each file's own icon, column filters always in
    /// sight, and the menu bar panel with its tabs on top.
    var asBefore: Bool { get }
    /// macOS's own three window buttons stay. False: the shell draws the window's frame and its buttons.
    var systemFrame: Bool { get }
    /// It can draw its own window frame, so Settings offers to turn that off (`ThemeStore.shared.chromeOn`: honor it in `systemFrame`).
    var ownFrame: Bool { get }
    /// It has a glow, so Settings offers to turn that off (`ThemeStore.shared.glowOn`).
    var glows: Bool { get }
    /// A chosen line is filled with a strong color, so all its words turn to `pickInk`.
    var solidPick: Bool { get }
    /// Where macOS's three buttons go: the first one's left edge, and the middle of the bar. nil: where macOS puts them.
    var windowButtons: CGPoint? { get }
    /// The shell is a shape of its own, and the desktop shows around it: nothing is laid behind it.
    var ownShape: Bool { get }
    var extras: [Extra] { get }
    /// A folder in a list: its name in the kit.
    var folderIcon: String { get }
    /// The shell lists the folders itself (in its own sidebar, a tree…), so the Files page doesn't.
    var showsPlaces: Bool { get }
    /// After every reading, about every second and a half: for an extra that keeps count of something. Keep it quick.
    func heard(_ m: SystemMonitor)
    /// Put on (at launch too), taken off, or one of its extras was switched: start or stop whatever it keeps going, such as a shortcut.
    func worn(_ on: Bool)
    /// What Settings, Appearance offers to hide on this skin's Home. The skin asks `ThemeStore.shared.shown("home.<id>")`.
    var homeParts: [HomePart] { get }
    /// How far a word on one line may shrink before it's cut, 0 to 1. 1: not at all.
    var leastScale: CGFloat { get }

    // The window, and the pages a skin arranges itself
    @MainActor func shell(_ s: ShellParts) -> AnyView
    @MainActor func home() -> AnyView
    /// A page the era has its own way with. nil: the shared one.
    @MainActor func page(_ r: Route) -> AnyView?
    /// Free Up Space and Settings in the skin's own arrangement. nil: the shared one, drawn from the pieces.
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView?
    @MainActor func settings(_ p: SettingsParts) -> AnyView?
    /// What only this era lets you choose (a faceplate, a cover): shown in Settings, Appearance, under the themes. When it changes
    /// what's drawn, count `ThemeStore.shared.looks` up.
    @MainActor func choices() -> AnyView?
    @MainActor func panel() -> AnyView?
    /// Only the top of the shared panel: the pulse and its bpm. nil: the shared one.
    @MainActor func panelHead() -> AnyView?
    /// Free Up Space, laid out by the skin. nil: the shared page.
    @MainActor func space(_ p: SpaceParts) -> AnyView?
    /// The way into an extra, where a page has room for one.
    @MainActor func extra(_ place: ExtraPlace) -> AnyView?
    @MainActor func backdrop() -> AnyView
    /// Laid over everything, never clicked: scan lines, paper grain.
    @MainActor func veil() -> AnyView?

    // The pieces
    @MainActor func hero(_ p: HeroParts) -> AnyView
    @MainActor func head(_ p: HeadParts) -> AnyView
    @MainActor func heading(_ text: String, note: String?) -> AnyView
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView
    @MainActor func column(_ p: ColumnParts) -> AnyView
    @MainActor func button(_ p: ButtonParts) -> AnyView
    @MainActor func check(_ p: CheckParts) -> AnyView
    @MainActor func toggle(_ p: SwitchParts) -> AnyView
    @MainActor func choice(_ p: ChoiceParts) -> AnyView
    @MainActor func slide(_ p: SlideParts) -> AnyView
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView
    @MainActor func meter(_ p: MeterParts) -> AnyView
    @MainActor func reading(_ r: Reading) -> AnyView
    @MainActor func note(_ p: NoteParts) -> AnyView
    @MainActor func tag(_ p: TagParts) -> AnyView
    @MainActor func tile(_ p: TileParts) -> AnyView
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView
    @MainActor func undo(_ p: UndoParts) -> AnyView
    /// Only the picture of the disk on the shared Free Up Space. nil: the strip of groups.
    @MainActor func disk(_ p: DiskParts) -> AnyView?
    /// The name of something in a list, for looks that light only the words when it's chosen.
    @MainActor func picked(_ name: AnyView, _ on: Bool) -> AnyView
    /// A file or folder in its own colors, where the kit's drawings are one color. nil: the kit's.
    @MainActor func fileIcon(_ kind: String, size: CGFloat) -> AnyView?
    /// nil: the shared line.
    @MainActor func place(_ p: PlaceParts) -> AnyView?
}

// MARK: - Which one is on

enum Skins {
    /// One line per theme, each with a folder of its own, so nobody's work touches anybody else's.
    private static func make(_ id: String) -> any Skin {
        switch id {
        case "classic": return ClassicSkin()
        case "apple": return AppleSkin()
        case "aqua": return AquaSkin()
        case "win95": return Win95Skin()
        case "xp": return XPSkin()
        case "win11": return Win11Skin()
        case "mac1bit": return Mac1BitSkin()
        case "gnome": return GnomeSkin()
        case "braun": return UlmSkin()
        case "phosphor": return PhosphorSkin()
        case "rpg": return SavePointSkin()
        case "rig": return RigSkin()
        case "daybook": return DaybookSkin()
        case "flip": return FlipSkin()
        case "slumber": return SlumberSkin()
        default: return TriageSkin()
        }
    }
    private static var made: [String: any Skin] = [:]
    static func of(_ id: String) -> any Skin {
        if let s = made[id] { return s }
        let s = make(id); made[id] = s
        return s
    }
    static var current: any Skin { of(ThemeStore.shared.current.id) }
}
