import SwiftUI

// MARK: - A look
//
// Screens say what they are made of; a Skin draws it. Every function has a plain drawing already (SkinDefaults.swift),
// built only from the look's own colors, sizes, and icons, so a new look starts with nothing but an id and takes over
// one piece at a time. The guide is /tmp/era/tools/ios-SKINS.md. A screen never asks which look is worn.

@MainActor protocol Skin: AnyObject, Sendable {
    var id: String { get }

    // What it's made of
    func makeTokens() -> Tokens
    /// nil: light and dark, following the phone. Otherwise the only one there is.
    var scheme: ColorScheme? { get }
    /// Point size and weight for each kind of text.
    func type(_ t: T.Role) -> (size: CGFloat, weight: UIFont.Weight)
    /// The font file for a family at a size: a look whose letters are drawn for exact sizes, or come one weight to a file, picks it here.
    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat)
    /// An icon, `side` points square. `name` is a kit name; nil when only `symbol` is known.
    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView?

    // The shell
    func backdrop() -> AnyView
    /// Everything around the pages: where the tabs, the sidebar, and any bars of the look's own go.
    func shell(_ s: Shell) -> AnyView
    func tabBar(_ tabs: [TabItem]) -> AnyView
    func sidebar(_ s: Sidebar) -> AnyView
    /// The top of every page and sheet.
    func topBar(_ b: TopBar) -> AnyView
    /// The computer's name in the top bar (tapping and swiping it are already wired).
    func computerName(_ c: ComputerName) -> AnyView
    /// The page's title or sentence, with the pulse.
    func header(_ h: Header) -> AnyView
    /// The pulse along the bottom of every page that doesn't draw its own (BarPulse), or nil.
    func beatBar() -> AnyView?

    /// How wide the look's own scroll bar is, and the bar. nil: the phone's.
    var railWidth: CGFloat? { get }
    func rail(_ r: RailLook) -> AnyView

    // The pulse
    func pulse(_ size: PulseSize) -> PulseLook

    // Groups and rows
    func panel(_ p: Panel) -> AnyView
    /// One row's place in a group: its padding and the line under it.
    func row(_ content: AnyView, _ place: RowPlace) -> AnyView
    /// The name of a row: Settings, places, and readings.
    var rowTitle: T { get }
    /// What's kept at the foot of a page, above the tabs: its main button. `answer`: an AI's question is answered here.
    func foot(_ content: AnyView, answer: Bool) -> AnyView
    /// A surface with nothing else to it.
    func card(_ content: AnyView) -> AnyView
    /// A surface around a few words that bring their own padding (a tile, a note). The same as `card` unless a look has none behind its lists.
    func box(_ content: AnyView) -> AnyView
    /// A group's name, where the group isn't a Section.
    func heading(_ text: String) -> AnyView
    /// Under a finger.
    func pressedRow() -> AnyView

    // Controls
    func button(_ b: ButtonLook) -> AnyView
    func toggle(_ on: Bool, enabled: Bool) -> AnyView?
    /// The switch goes before its words, like a tick box.
    var toggleLeads: Bool { get }
    func check(_ s: CheckState, enabled: Bool) -> AnyView
    func choice(_ c: ChoiceLook) -> AnyView
    func menuLabel(_ text: String) -> AnyView
    func slider(_ s: SliderLook) -> AnyView
    func field(_ f: FieldLook) -> AnyView
    func meter(_ m: Meter) -> AnyView
    func progress(_ fraction: Double?) -> AnyView

    // Bigger pieces
    func round(_ a: RoundLook) -> AnyView
    func toolTile(_ t: ToolTile) -> AnyView
    func need(_ n: Need) -> AnyView
    /// One bar in pieces, each as wide as its share. What's ticked is filled.
    func shares(_ parts: [Share]) -> AnyView
    func fileRow(_ f: FileLook) -> AnyView
    func fileCell(_ f: FileLook) -> AnyView
    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView
    func empty(_ e: EmptyLook) -> AnyView
    /// Plain facts under a name (what Triage can see in an AI's request). nil: words with an icon each.
    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView?
    func strip(_ s: Strip) -> AnyView
    func dialog(_ d: DialogLook) -> AnyView
    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView
    func pad(_ hint: String) -> AnyView

    // Whole pages, when the era calls for it. nil: the shared arrangement.
    func home(_ m: HomeModel) -> AnyView?
    func heart(_ m: HeartModel) -> AnyView?
    func space(_ m: SpaceModel) -> AnyView?
    func apps(_ m: AppsModel) -> AnyView?
    func tools(_ m: ToolsModel) -> AnyView?

    // Extras
    var extras: [Extra] { get }
    /// One of an extra's few to choose from, in Settings.
    func swatch(_ colors: [Color], on: Bool) -> AnyView
    /// Over the whole app, never in the way of a tap unless it says so itself.
    func overlay() -> AnyView?
    /// The same, over a sheet.
    func sheetOverlay() -> AnyView?
    /// Below Home's readings, and below Heart's.
    func homeExtra(_ m: HomeModel) -> AnyView?
    func heartExtra(_ m: HeartModel) -> AnyView?
    /// Something happened that a look might want to mark.
    func happened(_ e: SkinEvent)
}

// MARK: - What each piece is given

/// The tabs (phone) or the sidebar's pages (iPad).
struct TabItem: Identifiable {
    let pane: Pane
    let on: Bool
    let badge: Int
    let go: () -> Void
    var id: String { pane.rawValue }
    var title: String { pane.title }
    /// Its icon's name in the kit.
    var icon: String { pane.icon }
}

struct Shell {
    /// Room for a sidebar: iPad, or the open Duo.
    let wide: Bool
    let tabs: [TabItem]
    let sidebar: Sidebar
    /// Remote is up and wants the whole screen: no tabs, no sidebar.
    let full: Bool
    /// The keyboard is up: tabs step aside for it.
    let typing: Bool
    /// The computer's pulse, for a look that keeps it around the pages: the living line at a height, and what opens Heart (a sheet).
    var pulse = PulseReading()
    var line: (_ height: CGFloat) -> AnyView = { _ in AnyView(EmptyView()) }
    var openHeart: () -> Void = {}
    /// The pages, with real navigation inside. `under`: how many points of its bottom are covered by a floating bar.
    let page: (_ under: CGFloat) -> AnyView
}

struct Sidebar {
    struct Computer: Identifiable { let id: String; let name: String; let on: Bool; let pc: Bool; let live: Bool; let bpm: Double?; let show: () -> Void; let close: () -> Void }
    let computers: [Computer]
    /// "Switch or pair…"
    let more: () -> Void
    let pages: [TabItem]
}

struct TopBar {
    let title: String
    /// Which computer this page is about; nil when the name is already up here.
    let whose: String?
    /// One of the tabs' own pages: it shows the computer's name, Alerts, and Help.
    let root: Bool
    /// The computer's name, ready to use. Only on a tab's own page, on a phone.
    let computer: AnyView?
    let back: (() -> Void)?
    /// A sheet's way out ("Not Now", "Cancel", "Done"), and its button that finishes.
    let close: BarButton?
    let done: BarButton?
    let alerts: (() -> Void)?
    let waiting: Int
    let help: (() -> Void)?
    /// The page's own buttons.
    let items: AnyView?
    /// The pulse goes with this page and the page doesn't draw it: a look may keep it up here (BarPulse).
    var pulse = false
}
struct BarButton { let title: String; var enabled = true; let go: () -> Void }

struct ComputerName { let name: String; let live: Bool; let index: Int; let count: Int }

struct PulseReading {
    var bpm = 60.0
    /// False: no reading yet, or the computer isn't connected. The line is flat and the number is a dash.
    var live = false
    /// Calm, Busy, or Working hard. The same words everywhere.
    var word: String { live ? HomeWords.pulse(bpm) : "No reading" }
    var number: String { live ? "\(Int(bpm.rounded()))" : "–" }
    var color: Color { live ? .pulse(bpm) : .quiet }
}

struct Header {
    /// A sentence that starts with the page's own name ("Downloads on MacBook Pro"): a look with both says it once, as the title.
    private var whole: Bool { sentence?.hasPrefix(title + " on ") == true }
    var bigTitle: String { whole ? sentence ?? title : title }
    var underTitle: String? { whole ? nil : sentence }
    let title: String
    /// The finding, when the page has one: it leads, and the title goes small above it.
    let sentence: String?
    /// Above the title: Home's greeting.
    let over: String?
    let note: String?
    let home: Bool
    /// A tab's own page. A page further in has its name in the bar already.
    let root: Bool
    let pulse: PulseReading?
    /// The living line itself, at a height, already wired to open Heart (and to be felt).
    let line: (_ height: CGFloat) -> AnyView
    /// The page opens with a headline of its own, so its name needn't be said big.
    var quiet = false
}

/// Where a long page is: how far down its top is, and how much of it shows, both 0 to 1.
struct RailLook: Equatable { var from: Double, part: Double }

enum PulseSize { case home, small, heart }
struct PulseLook {
    var width: CGFloat = 2.25
    /// nil: green, amber, or red by how hard it's working.
    var color: Color? = nil
    /// Calm, Busy, and Working hard, for a line on a ground of its own, where the page's word colors wouldn't show.
    var states: [Color]? = nil
    /// The dot at the pen. nil: the line's color.
    var tip: Color? = nil
    var grid: Color? = nil
    var glow: CGFloat = 0
    /// Points left clear ahead of the pen.
    var gap: CGFloat = 20
    /// How strong the oldest part of the line is.
    var old = 0.45
    /// Points of travel a second.
    var speed: CGFloat = 105
    var dot: CGFloat = 1.5
    /// Points at each end that fade to nothing.
    var ends: CGFloat = 16
    /// Snap the line to a grid of this many points, square-cornered (one-bit and pixel looks). 0: smooth.
    var snap: CGFloat = 0
    /// A screen of its own behind the line, wherever it is. The grid is then drawn once, not with every beat.
    var paper: Color? = nil
    /// The grid's squares in points, instead of a fifth of a second, and whether its lines are dotted. For `paper`.
    var cell: CGFloat = 12
    var dotted = false
    /// Where the line rests and where a spike ends, as parts of the height. nil: the usual place.
    var base: CGFloat? = nil
    var top: CGFloat = 0.06
    /// The pen stands still, `penInset` from the end, and the paper slides under it (a recorder, a system monitor). No gap,
    /// and `ends` fades only the oldest.
    var flow = false
    var penInset: CGFloat = 0
    /// With `flow`: finer lines between the grid's, twenty-five to a second.
    var fine: Color? = nil
    var gridWidth: CGFloat = 1
    /// With `flow`: the ground under the line, from this at the top to almost nothing.
    var fill: Color? = nil
    /// The last pass, ahead of the pen, all in this color, and this pass all in its own: nothing fades.
    var ahead: Color? = nil
    /// With `ahead`: a soft light around this pass, drawn as two wide faint lines, so there's no blur to pay for.
    var halo: Color? = nil
    /// A soft light around the whole line in its own color, 0 to 1, only in the dark: three wide faint lines, so there's no blur to pay for.
    var soft = 0.0
    /// `soft` in the light too, in finer steps.
    var softByDay = false
    /// The pen is a ring in the line's color with this inside it.
    var ring: Color? = nil
    /// A small mark along the bottom for every second.
    var ticks: Color? = nil
}

struct Panel {
    let title: AnyView?
    let note: AnyView?
    let content: AnyView
    /// The page's own words or a strip of buttons: no surface behind it.
    var clear = false
}
/// `flush`: the row fills its space, with none of the skin's padding. `bare`: no line under it.
struct RowPlace { var first = true, last = true, flush = false, bare = false }

/// `main`: the page's one main button. `soft`: any other. `danger`: something that can't be taken back. `text`: a verb,
/// like a link. `small`: in a row or a bar.
enum ButtonKind { case main, soft, danger, text, small }
struct ButtonLook { let label: AnyView; let kind: ButtonKind; let wide: Bool; let pressed: Bool; let enabled: Bool; let destructive: Bool
    /// One of the two answers to an AI that asks permission: true lets it, false doesn't.
    var answer: Bool? = nil
}

enum CheckState { case off, some, on }
struct ChoiceLook {
    struct Option: Identifiable { let id: Int; let title: String; let icon: String?; let on: Bool; let spoken: String?; let go: () -> Void }
    let options: [Option]
}
struct SliderLook { let fraction: Double; let enabled: Bool; let width: CGFloat }
struct FieldLook { let content: AnyView; var icon: String? = nil; let focused: Bool; var trouble = false }

struct Meter {
    /// 0 to 1.
    let fraction: Double
    /// Where Triage speaks up, 0 to 1.
    var mark: Double? = nil
    enum Tone { case plain, accent, good, busy, warn }
    var tone: Tone = .plain
    @MainActor var color: Color { switch tone { case .plain: .ink; case .accent: .phosphor; case .good: .healthy; case .busy: .amber; case .warn: .coral } }
}

struct RoundLook { let title: String; let icon: String; var on = false; var pinned = false }
struct ToolTile { let title: String; let brief: String; let icon: String; let on: Bool; var wide = false }
struct Need: Identifiable { let id: String; let icon: String; let title: String; let line: String; let warm: Bool; let actions: AnyView }
struct Share: Identifiable { let id: String; let part: Double; let state: CheckState }
struct FileLook { let name: String; let detail: String; let size: String; let when: String; let folder: Bool; let icon: String; let thumb: AnyView?; let picked: Bool; let picking: Bool }
struct EmptyLook { let icon: String; let title: String; var line = ""; var action: AnyView? = nil }
/// A message that floats: undo, a toast, "reconnecting", a question waiting.
struct Strip { let text: String; var icon: String? = nil; var action: (title: String, go: () -> Void)? = nil; var tap: (() -> Void)? = nil; var warm = false }

struct DialogLook {
    let title: String
    let message: AnyView?
    /// Text fields, when it asks for words.
    let fields: AnyView?
    /// Every button, ready to use, the main one last.
    let buttons: [AnyView]
    let close: () -> Void
}

// MARK: - Extras

/// Something only this look has. Never the only way to do anything, and off with one switch in Settings, Appearance.
struct Extra: Identifiable {
    let id: String, title: String, what: String
    var starts = true
    /// One of a few, instead of a switch: each has a name and what it looks like. The first is the one it starts with.
    struct Choice: Identifiable { let id: String; let colors: [Color] }
    var choices: [Choice] = []
    @MainActor static func pick(_ skin: String, _ e: Extra) -> String {
        let saved = UserDefaults.standard.string(forKey: key(skin, e.id))
        return e.choices.first { $0.id == saved }?.id ?? e.choices.first?.id ?? ""
    }
    @MainActor static func on(_ skin: String, _ e: Extra) -> Bool { UserDefaults.standard.object(forKey: key(skin, e.id)) as? Bool ?? e.starts }
    static func key(_ skin: String, _ id: String) -> String { "extra.\(skin).\(id)" }
}
extension Skin {
    /// Whether one of this look's extras is switched on.
    func extraOn(_ id: String) -> Bool { extras.first { $0.id == id }.map { Extra.on(self.id, $0) } ?? false }
    /// Which of an extra's few is picked.
    func extraPick(_ id: String) -> String { extras.first { $0.id == id }.map { Extra.pick(self.id, $0) } ?? "" }
}
enum SkinEvent { case opened(Pane), cleared(bytes: Double), undone, emptied, quit(app: String), asked, approved, denied, connected, lost }

// MARK: - Wearing it

private struct SkinKey: EnvironmentKey { static let defaultValue: (any Skin)? = nil }
private struct StackRootKey: EnvironmentKey { static let defaultValue = false }
private struct TabRootKey: EnvironmentKey { static let defaultValue = false }
private struct UnderKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private struct WideKey: EnvironmentKey { static let defaultValue = false }
private struct PageWidthKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private struct PageSidesKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private struct PageTitleKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    var worn: (any Skin)? { get { self[SkinKey.self] } set { self[SkinKey.self] = newValue } }
    /// The first page of a stack: nothing to go back to.
    var stackRoot: Bool { get { self[StackRootKey.self] } set { self[StackRootKey.self] = newValue } }
    /// One of the tabs' own pages.
    var tabRoot: Bool { get { self[TabRootKey.self] } set { self[TabRootKey.self] = newValue } }
    /// Points at the bottom covered by a floating tab bar.
    var under: CGFloat { get { self[UnderKey.self] } set { self[UnderKey.self] = newValue } }
    /// The sidebar is up, so the computer's name doesn't need to be at the top.
    var wideShell: Bool { get { self[WideKey.self] } set { self[WideKey.self] = newValue } }
    /// Room the phone keeps clear at each side when it's on its side (the camera). A backdrop runs under it, so anything it lines up with the page starts here.
    var pageSides: CGFloat { get { self[PageSidesKey.self] } set { self[PageSidesKey.self] = newValue } }
    /// How wide the page itself is, beside a sidebar or not. Count columns by this, never by the size class: the open Duo is "regular", and with
    /// its sidebar up a page has no more room than a phone's. 0 until it's measured.
    var pageWidth: CGFloat { get { self[PageWidthKey.self] } set { self[PageWidthKey.self] = newValue } }
    /// The page a backdrop is behind, by its title. nil: it isn't behind a page of its own (a small sheet, the connect screen).
    var pageTitle: String? { get { self[PageTitleKey.self] } set { self[PageTitleKey.self] = newValue } }
}

extension CGFloat {
    /// As many columns as fit with each at least `each` wide.
    func columns(of each: CGFloat, _ least: Int, _ most: Int) -> Int { Swift.min(most, Swift.max(least, Int(self / each))) }
}

/// `Worn { s in s.meter(m) }`: the look being worn, redrawn when it or its colors change.
struct Worn<V: View>: View {
    @Environment(\.worn) private var skin
    let draw: (any Skin) -> V
    init(@ViewBuilder _ draw: @escaping (any Skin) -> V) { self.draw = draw }
    var body: some View { draw(skin ?? Skins.current) }
}

// MARK: - Text

/// A kind of text, spelled like SwiftUI's own: `.type(.subheadline.weight(.semibold))`.
struct T {
    enum Role: CaseIterable { case largeTitle, title, title2, title3, headline, body, callout, subheadline, footnote, caption, caption2 }
    var role: Role, heavy: UIFont.Weight? = nil, digits = false, mono = false
    static let largeTitle = T(role: .largeTitle), title = T(role: .title), title2 = T(role: .title2), title3 = T(role: .title3), headline = T(role: .headline)
    static let body = T(role: .body), callout = T(role: .callout), subheadline = T(role: .subheadline), footnote = T(role: .footnote), caption = T(role: .caption), caption2 = T(role: .caption2)
    func weight(_ w: UIFont.Weight) -> T { var t = self; t.heavy = w; return t }
    func monospacedDigit() -> T { var t = self; t.digits = true; return t }
    func monospaced() -> T { var t = self; t.mono = true; return t }

    @MainActor func font(_ skin: any Skin, _ size: DynamicTypeSize) -> Font {
        let k = Skins.tokens.fonts, a = skin.type(role), w = heavy ?? a.weight
        let big = role == .largeTitle || role == .title || role == .title2 || role == .title3
        let family = mono ? k.mono : big ? k.title : w.rawValue >= UIFont.Weight.semibold.rawValue ? k.bold : k.body
        let pts = UIFontMetrics(forTextStyle: style).scaledValue(for: a.size, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size)))
        let cut = skin.cut(family, pts, w)
        return Font((Kit.font(cut.family, cut.points, w, digits: digits) ?? .systemFont(ofSize: pts, weight: w)) as CTFont)
    }
    private var style: UIFont.TextStyle {
        switch role {
        case .largeTitle: .largeTitle; case .title: .title1; case .title2: .title2; case .title3: .title3; case .headline: .headline; case .body: .body
        case .callout: .callout; case .subheadline: .subheadline; case .footnote: .footnote; case .caption: .caption1; case .caption2: .caption2
        }
    }
}
private struct Typed: ViewModifier {
    let t: T
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.worn) private var skin
    func body(content: Content) -> some View { content.font(t.font(skin ?? Skins.current, size)) }
}
extension View {
    /// The look's own typeface, in a size that follows the reader's.
    func type(_ t: T) -> some View { modifier(Typed(t: t)) }
}

// MARK: - Icons

/// An icon by its kit name ("space") or its SF Symbol ("trash"), in the look's own drawing, as big as the text around it.
struct Icon: View {
    let name: String
    var on = false
    var label: String? = nil
    @Environment(\.worn) private var worn
    @Environment(\.colorScheme) private var scheme
    init(_ name: String, on: Bool = false, label: String? = nil) { self.name = name; self.on = on; self.label = label }

    var body: some View {
        let skin = worn ?? Skins.current, n = IconNames.find(name)
        Group {
            if skin.icon(n.kit, symbol: n.symbol, on: on, side: 24, dark: scheme == .dark) != nil {
                // a plain square symbol holds the space, so every icon is the same size and follows the text's
                Image(systemName: "square").opacity(0).overlay {
                    GeometryReader { g in
                        skin.icon(n.kit, symbol: n.symbol, on: on, side: g.size.width * 1.2, dark: scheme == .dark)
                            .position(x: g.size.width / 2, y: g.size.height / 2)
                    }
                }
            } else { Image(systemName: n.symbol) }
        }
        .accessibilityHidden(label == nil)
        .accessibilityLabel(label ?? "")
    }
}
extension Label where Title == Text, Icon == Triage.Icon {
    init(_ title: String, symbol: String) { self.init { Text(title) } icon: { Triage.Icon(symbol) } }
}
