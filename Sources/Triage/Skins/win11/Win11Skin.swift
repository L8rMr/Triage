import SwiftUI
import AppKit

/// The colors of this look by their names in the kit. Most are black or white at some strength, so they sit right on what's under them.
enum W11 {
    private static func k(_ n: String) -> Color { Kit.of("win11").color(n) }
    static let ink = k("ink"), dim = k("dim"), line = k("line"), accent = k("accent"), mica = k("bg"), solid = k("surface"), row = k("selection")
    static let layer = k("layer"), card = k("card"), card2 = k("card2"), solidBase = k("solidBase"), flyout = k("flyout"), hint = k("hint"), off = k("disabled"), hover = k("buttonHover"), down = k("buttonDown"), rowDown = k("rowDown")
    static let cardLine = k("cardLine"), buttonLine = k("buttonLine"), buttonEdge = k("buttonEdge"), strong = k("strong"), link = k("link"), goodBg = k("goodBg"), busyBg = k("busyBg"), warnBg = k("warnBg"), infoBg = k("infoBg"), smoke = k("smoke")
    static let grid = k("grid"), track = k("track"), heart = k("heart"), field = k("field"), button = k("button")
    /// The page's sheet, laid on the window's base.
    static let sheet = Color.modes(NSColor(kit: "#F8F9FC")!, NSColor(kit: "#272727")!)
    /// What a graph sits on.
    static let plot = Color.modes(.white, NSColor(white: 0, alpha: 0.18))
    /// The window's base: the wallpaper's light through frosted glass, held still.
    static let glow = LinearGradient(colors: [.modes(NSColor(kit: "#E9F1FA")!, NSColor(kit: "#202124")!), .modes(NSColor(kit: "#EEF1F9")!, NSColor(kit: "#202020")!), .modes(NSColor(kit: "#F2EFF8")!, NSColor(kit: "#222024")!)], startPoint: .topLeading, endPoint: .bottomTrailing)

    static func hue(_ id: String) -> Color { hues[id] ?? heart }
    private static let hues: [String: Color] = ["processor": k("processor"), "memory": k("memory"), "storage": k("storage"), "heat": k("heat"), "battery": k("battery")]
    static func beat(_ bpm: Double) -> Color {
        let b = Int(bpm.rounded()), p = Skins.current.palette
        return b >= 140 ? p.strain : b >= 100 ? p.heat : ThemeStore.shared.highlightHex.isEmpty && ThemeStore.shared.accentHex.isEmpty ? heart : Theme.accent
    }

    private static var made: [String: Font] = [:]
    static func font(_ size: CGFloat = 14, bold: Bool = false) -> Font {
        let s = size * Face.scale, key = "\(s)\(bold)"
        if let f = made[key] { return f }
        let f = Font((NSFont(name: bold ? "Selawik-Semibold" : "Selawik-Regular", size: s) ?? .systemFont(ofSize: s, weight: bold ? .semibold : .regular)) as CTFont)
        made[key] = f
        return f
    }
}

struct Win11Skin: Skin {
    let id = "win11"
    let metrics: Metrics = {
        var m = Metrics(Kit.of("win11"))
        m.row = 44; m.fileRow = 32; m.button = 32; m.field = 32; m.pad = 32; m.top = 22; m.gap = 12; m.radius = 4; m.buttonRadius = 4; m.fieldRadius = 4; m.buttonPad = 11; m.widest = 1120; m.toolTile = 250; m.sidebar = 240
        return m
    }()
    private static let colors: Palette = {
        var p = Palette(Kit.of("win11"))
        p.bg = W11.sheet; p.side = W11.mica; p.raised = W11.solid; p.ink3 = W11.hint; p.rule = W11.line; p.ruleRaised = W11.line; p.edge = W11.strong
        p.track = W11.track; p.trackRaised = W11.track; p.hover = W11.rowDown; p.pick = W11.row; p.pickInk = W11.ink; p.shade = W11.smoke; p.onStrain = .modes(.white, .black)
        p.windowEdge = Color(nsColor: NSColor(white: 0.46, alpha: 0.4)); p.shadow = .black.opacity(0.2)
        p.series = [W11.hue("processor"), W11.hue("memory"), W11.hue("storage"), W11.hue("battery"), W11.hue("heat")]
        return p
    }()
    private static let sharp: Palette = { var p = colors; p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.edge; p.ruleRaised = p.edge; return p }()
    var palette: Palette { ThemeStore.shared.contrast ? Self.sharp : Self.colors }
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 18, y: 24) }
    var showsPlaces: Bool { true }
    var homeParts: [HomePart] {
        [HomePart(id: "vitals", title: "Vitals"), HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")]
    }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        if design == .monospaced { return .system(size: (size < 13 ? 12 : 13) * Face.scale, weight: weight, design: .monospaced) }
        let heavy = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        return W11.font(size <= 12 ? 12 : size < 18 ? 14 : size < 23 ? 20 : size <= 30 ? 28 : 68, bold: heavy)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.width = 1.5; s.old = 0.45; s.base = 0.76; s.top = 0.08
        switch place {
        case .home, .heart: s.speed = 118; s.gap = 18; s.dot = 2
        case .panel: s.speed = 111; s.gap = 14; s.dot = 1.7; s.endFade = 8
        default: s.speed = 40; s.gap = 8; s.dot = 1.4; s.endFade = 8
        }
        return s
    }

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(W11Shell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(W11Home()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(W11HeartPage())
        case .files, .place: return AnyView(W11FilesPage())
        case .clean: return AnyView(CleanView().environment(\.w11Cards, true))
        default: return nil
        }
    }
    @MainActor func backdrop() -> AnyView { AnyView(W11.sheet) }

    // MARK: Pieces

    @MainActor func panelHead() -> AnyView? { AnyView(W11PanelHead()) }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(W11Disk(p: p)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(W11ReadingRow(r: r)) }

    @MainActor func head(_ p: HeadParts) -> AnyView {
        // the page's name is its title; what it found is the line below
        let title = p.kicker ?? p.title, under = [p.kicker == nil ? nil : p.title, p.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return AnyView(W11Title(title: title, under: under, trailing: p.trailing))
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            Text(text).font(W11.font(14, bold: true)).foregroundStyle(palette.ink)
            if let note { Text(note).font(W11.font(12)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.top, 4))
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(W11RowCard(content: content))
        case .table: return AnyView(W11TableCard(content: content.environment(\.onRaised, true), side: p.inset == 0 ? 16 : 0))
        case .need: return AnyView(content.background { W11Card(fill: W11.infoBg) })
        case .float:
            let shape = RoundedRectangle(cornerRadius: 8)
            return AnyView(content.environment(\.onRaised, true).background(W11.flyout, in: shape).overlay { shape.strokeBorder(palette.windowEdge, lineWidth: 1) }.compositingGroup().shadow(color: .black.opacity(0.18), radius: 10, y: 6))
        default: return AnyView(content.environment(\.onRaised, true).background { W11Card() })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView { AnyView(content.background { W11RowBack(on: p.selected, hover: p.hover) }) }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text(p.title).lineLimit(1)
            if p.sorted { Image(systemName: p.ascending ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .medium)) }
        }
        .font(W11.font(12)).foregroundStyle(palette.ink2))
    }

    @MainActor func button(_ p: ButtonParts) -> AnyView {
        let ring = AnyView(Group { if p.focused { RoundedRectangle(cornerRadius: 7).strokeBorder(palette.ink, lineWidth: 2).padding(-3) } })
        if p.kind == .quiet {
            return AnyView(p.label.font(W11.font(p.small ? 12 : 14)).lineLimit(1).foregroundStyle(p.on ? W11.link : W11.off)
                .padding(.horizontal, 6).frame(minHeight: p.small ? 24 : 28).background { if p.hover || p.pressed { RoundedRectangle(cornerRadius: 4).fill(p.pressed ? W11.rowDown : W11.row) } }.overlay { ring })
        }
        let main = p.kind == .main && p.on
        return AnyView(p.label.font(W11.font(p.small ? 12 : 14)).lineLimit(1).foregroundStyle(!p.on ? W11.off : main ? Theme.onButton : p.pressed ? palette.ink2 : palette.ink)
            .padding(.horizontal, p.small ? 9 : 11).frame(minHeight: (p.small ? 26 : 32).d).background { W11Face(main: main, down: p.pressed, hover: p.hover, on: p.on) }.overlay { ring })
    }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 4), lit = p.on || p.some
        return AnyView(HStack(spacing: 8) {
            ZStack {
                shape.fill(lit ? (p.enabled ? Theme.button : palette.track) : p.hover ? W11.row : W11.rowDown)
                if !lit { shape.strokeBorder(p.enabled ? W11.strong : W11.off, lineWidth: 1) }
                if p.some { Capsule().fill(Theme.onButton).frame(width: 8, height: 1.5) }
                else if p.on { CheckMark().stroke(Theme.onButton, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: 10, height: 9) }
            }
            .frame(width: 20, height: 20)
            if let l = p.label { l.font(W11.font()).foregroundStyle(p.enabled ? palette.ink : W11.off) }
        }
        .frame(minHeight: 28))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if let l = p.label { l }
            if !p.small { Text(p.on ? "On" : "Off").font(W11.font()).foregroundStyle(p.enabled ? palette.ink : W11.off) }
            ZStack(alignment: p.on ? .trailing : .leading) {
                if p.on { Capsule().fill(p.enabled ? Theme.button : palette.track) } else { Capsule().fill(W11.rowDown); Capsule().strokeBorder(p.enabled ? W11.strong : W11.off, lineWidth: 1) }
                Circle().fill(p.on ? Theme.onButton : p.enabled ? palette.ink2 : W11.off).frame(width: 12, height: 12).padding(4)
            }
            .frame(width: 40, height: 20)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, size: 16) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(W11.font()).lineLimit(1).minimumScaleFactor(0.85) }
                    }
                    .foregroundStyle(palette.ink).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 30.d)
                    .background { if o.on { RoundedRectangle(cornerRadius: 4).fill(W11.button).overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(W11.buttonLine, lineWidth: 1) } } }
                    .overlay(alignment: .bottom) { if o.on { Capsule().fill(Theme.accent).frame(width: 16, height: 3) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(1).background { RoundedRectangle(cornerRadius: 5).fill(W11.rowDown).overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(W11.buttonLine, lineWidth: 1) } })
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 20, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(W11.strong).frame(height: 4)
                Capsule().fill(p.enabled ? Theme.button : W11.off).frame(width: x + 10, height: 4)
                Circle().fill(W11.solid).overlay { Circle().strokeBorder(W11.buttonEdge, lineWidth: 1) }.overlay { Circle().fill(p.enabled ? Theme.button : W11.off).frame(width: 12, height: 12) }.frame(width: 20, height: 20).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 10) / w) })
        }
        .frame(height: 24))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(W11Field(content: content, focused: focused)) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let fill: Color = p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : Theme.accent
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(W11.track).frame(height: 3)
                Capsule().fill(fill).frame(width: p.value > 0 ? max(3, g.size.width * p.value) : 0, height: 3)
                if let m = p.mark { Capsule().fill(palette.ink2).frame(width: 2, height: 9).offset(x: g.size.width * min(max(m, 0), 1) - 1) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 10))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(W11.font()).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(spacing: 4) {
                Icon(p.icon ?? "checkmark.circle", size: 32).foregroundStyle(palette.ink2).padding(.bottom, 6)
                Text(p.title).font(W11.font(14, bold: true)).multilineTextAlignment(.center)
                if !p.text.isEmpty { Text(p.text).font(W11.font(12)).foregroundStyle(palette.ink2).multilineTextAlignment(.center) }
                if let a = p.action { a.padding(.top, 8) }
            }
            .fixedSize(horizontal: false, vertical: true).padding(24).frame(maxWidth: .infinity))
        case .trouble, .info:
            return AnyView(HStack(alignment: .center, spacing: 14) {
                Icon(p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle" : "info.circle"), size: 16).foregroundStyle(p.kind == .trouble ? palette.strain : Theme.accent)
                (Text(p.title).font(W11.font(14, bold: !p.text.isEmpty)) + Text(p.text.isEmpty ? "" : "  " + p.text).font(W11.font())).foregroundStyle(palette.ink).fixedSize(horizontal: false, vertical: true)
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        let (ink, back): (Color, Color) = p.tone == .good ? (palette.good, W11.goodBg) : p.tone == .strain ? (palette.strain, W11.warnBg) : p.tone == .heat ? (palette.heat, W11.busyBg) : (palette.ink2, W11.row)
        return AnyView(Text(p.text).font(W11.font(12)).foregroundStyle(ink).lineLimit(1).padding(.horizontal, 8).frame(height: 20).background(back, in: RoundedRectangle(cornerRadius: 4)))
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            Icon(kit: p.icon, p.symbol, size: 20).foregroundStyle(palette.ink)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(W11.font()).foregroundStyle(palette.ink).lineLimit(1)
                Text(p.text).font(W11.font(12)).foregroundStyle(palette.ink2).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).frame(minHeight: 62.d).background { W11Card(fill: p.hover ? W11.hover : W11.card) })
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(W11Dialog(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 4)
        return AnyView(HStack(spacing: 12) {
            Icon("checkmark.circle", size: 16).foregroundStyle(palette.good)
            Text(p.text).font(W11.font()).foregroundStyle(palette.ink)
            if let u = p.undo { Button("Undo", action: u) }
            Button(action: p.close) { Icon("xmark", size: 12) }.buttonStyle(.plain).foregroundStyle(palette.ink2).iconHelp("Hide this")
        }
        .padding(.leading, 14).padding(.trailing, 12).frame(minHeight: 48).background { shape.fill(W11.solid); shape.fill(W11.goodBg) }.overlay { shape.strokeBorder(W11.cardLine, lineWidth: 1) }.compositingGroup().shadow(color: .black.opacity(0.14), radius: 6, y: 4))
    }
}

private struct W11CardsKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Each row is a card of its own, a little apart, instead of a line in a table.
    var w11Cards: Bool { get { self[W11CardsKey.self] } set { self[W11CardsKey.self] = newValue } }
}

struct W11Card: View {
    var fill = W11.card
    var body: some View { RoundedRectangle(cornerRadius: 4).fill(fill).overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(W11.cardLine, lineWidth: 1) }.accessibilityHidden(true) }
}
private struct W11RowCard: View {
    let content: AnyView
    @Environment(\.w11Cards) private var cards
    var body: some View {
        if cards { content.padding(.horizontal, 16).background { W11Card() }.padding(.bottom, 4) } else { content.overlay(alignment: .bottom) { W11.line.frame(height: 1) } }
    }
}
private struct W11TableCard<C: View>: View {
    let content: C, side: CGFloat
    @Environment(\.w11Cards) private var cards
    var body: some View { if cards { content } else { content.padding(.horizontal, side).background { W11Card() } } }
}
struct W11RowBack: View {
    let on: Bool, hover: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 4).fill(on ? W11.row : hover ? W11.rowDown : .clear)
            .overlay(alignment: .leading) { if on { Capsule().fill(Theme.accent).frame(width: 3, height: 16) } }
    }
}
/// A button's body: a hair raised, by one edge that's a little stronger, below in light and above in dark.
struct W11Face: View {
    var main = false, down = false, hover = false, on = true
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        ZStack {
            if main {
                shape.fill(Theme.button).opacity(down ? 0.84 : hover ? 0.9 : 1)
                shape.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0.08), location: 0.9), .init(color: .black.opacity(scheme == .dark ? 0.14 : 0.4), location: 0.96)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            } else {
                shape.fill(!on || down ? W11.down : hover ? W11.hover : W11.button)
                if down || !on { shape.strokeBorder(W11.buttonLine, lineWidth: 1) }
                else if scheme == .dark { shape.strokeBorder(LinearGradient(stops: [.init(color: W11.buttonEdge, location: 0.04), .init(color: W11.buttonLine, location: 0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                else { shape.strokeBorder(LinearGradient(stops: [.init(color: W11.buttonLine, location: 0.9), .init(color: W11.buttonEdge, location: 0.96)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
            }
        }
        .accessibilityHidden(true)
    }
}
struct W11Field: View {
    let content: AnyView, focused: Bool
    var soft = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        content.padding(.horizontal, 11).frame(minHeight: 32.d)
            .background { ZStack(alignment: .bottom) { W11.field; (focused ? Theme.accent : soft ? W11.buttonEdge : W11.strong).frame(height: focused ? 2 : 1) }.clipShape(shape) }
            .overlay { shape.strokeBorder(W11.buttonLine, lineWidth: 1) }
    }
}
struct W11Title: View {
    let title: String
    var under = ""
    var trailing: AnyView? = nil
    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(W11.font(28, bold: true)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !under.isEmpty { Text(under).font(W11.font()).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

/// What a reading says in few words, as this look writes it.
enum W11Say {
    static func icon(_ id: String) -> String { ["processor": "processor", "memory": "memory", "heat": "sensors", "storage": "storage", "battery": "battery"][id] ?? "info" }
    static func dot(_ s: String) -> String { s.isEmpty || s.hasSuffix(".") ? s : s + "." }
    /// The reading's last minute and a half, 0 to 1. What Triage keeps no list of is a level line at where it is.
    static func past(_ r: Reading, _ m: SystemMonitor) -> [Double] {
        switch r.id {
        case "processor": return m.cpuHistory.map { min(max($0 / 100, 0), 1) }
        case "memory": return m.memHistory.map { min(max($0 / 100, 0), 1) }
        default: return [r.value, r.value]
        }
    }
}
struct W11ReadingRow: View {
    let r: Reading
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        HStack(spacing: 16) {
            Icon(kit: W11Say.icon(r.id), "circle", size: 20).foregroundStyle(Theme.ink)
            VStack(alignment: .leading, spacing: 0) {
                Text(r.name).font(W11.font()).foregroundStyle(Theme.ink)
                Text(W11Say.dot(r.who)).font(W11.font(12)).foregroundStyle(Theme.ink2).lineLimit(1)
            }
            Spacer(minLength: 8)
            W11Trend(values: W11Say.past(r, monitor), color: W11.hue(r.id)).equatable().frame(width: narrow ? 90 : 140, height: 30)
            Text(r.amount + (r.past.map { ", \($0)" } ?? "")).font(W11.font()).monospacedDigit().foregroundStyle(r.past == nil ? Theme.ink : Theme.warn).lineLimit(1).frame(width: 104, alignment: .trailing)
            Icon("chevron.right", size: 12).foregroundStyle(Theme.ink2)
        }
        .frame(minHeight: 60.d).background { if hover { W11.rowDown.padding(.horizontal, -16) } }.overlay(alignment: .bottom) { W11.line.frame(height: 1).padding(.horizontal, -16) }.onHover { hover = $0 }
    }
}
struct W11Trend: View, Equatable {
    let values: [Double], color: Color
    var line: CGFloat = 1.3
    var body: some View {
        Canvas { g, s in
            guard values.count > 1 else { return }
            func at(_ i: Int) -> CGPoint { CGPoint(x: s.width * CGFloat(i) / CGFloat(values.count - 1), y: 1 + (s.height - 2) * (1 - CGFloat(values[i]))) }
            var p = Path(); p.move(to: at(0))
            for i in 1..<values.count { p.addLine(to: at(i)) }
            var a = p; a.addLine(to: CGPoint(x: s.width, y: s.height)); a.addLine(to: CGPoint(x: 0, y: s.height)); a.closeSubpath()
            g.fill(a, with: .color(color.opacity(0.13))); g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
/// A graph's frame in its own color, over a grid of ten by four that never moves.
struct W11Plot<C: View>: View {
    let color: Color
    @ViewBuilder let content: C
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        content
            .background {
                Canvas { g, s in
                    var p = Path()
                    for i in 1..<10 { p.addRect(CGRect(x: (s.width * CGFloat(i) / 10).rounded(), y: 0, width: 1, height: s.height)) }
                    for i in 1..<4 { p.addRect(CGRect(x: 0, y: (s.height * CGFloat(i) / 4).rounded(), width: s.width, height: 1)) }
                    g.fill(p, with: .color(W11.grid))
                }
                .accessibilityHidden(true)
            }
            .background(W11.plot).clipShape(shape).overlay { shape.strokeBorder(color, lineWidth: 1) }
    }
}

/// A question: its text on one sheet, its answers the same size on another.
struct W11Dialog: View {
    let q: Question
    let close: () -> Void
    private var danger: Bool { q.answers.last?.danger ?? false }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text(q.title).font(W11.font(20, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !q.text.isEmpty { Text(q.text).font(W11.font()).fixedSize(horizontal: false, vertical: true) }
                if !q.rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(q.rows) { r in
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(r.name).font(W11.font())
                                    if !r.note.isEmpty { Text(r.note).font(W11.font(12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                                }
                                Spacer(minLength: 8)
                                Text(r.amount).font(W11.font()).monospacedDigit()
                            }
                            .padding(.vertical, 8).overlay(alignment: .bottom) { W11.line.frame(height: 1) }
                        }
                    }
                }
                if !q.list.isEmpty {
                    ScrollView { Text(q.list).font(W11.font(12)).foregroundStyle(Theme.ink2).frame(maxWidth: .infinity, alignment: .leading).padding(8) }
                        .frame(height: min(100, CGFloat(q.list.split(separator: "\n").count) * 17 * Face.scale + 18)).background(W11.rowDown, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .foregroundStyle(Theme.ink).padding(24).frame(maxWidth: .infinity, alignment: .leading).background(W11.solid)
            W11.line.frame(height: 1)
            HStack(spacing: 8) {
                ForEach(q.answers.indices.reversed(), id: \.self) { i in
                    let main = i == q.answers.count - 1 && !danger
                    if main { Button(action: q.answers[i].run) { Text(q.answers[i].label).frame(maxWidth: .infinity) }.buttonStyle(.main).keyboardShortcut(.defaultAction) }
                    else { Button(action: q.answers[i].run) { Text(q.answers[i].label).frame(maxWidth: .infinity) }.buttonStyle(.normal) }
                }
                if danger { Button(action: close) { Text(q.cancel).frame(maxWidth: .infinity) }.buttonStyle(.normal).keyboardShortcut(.defaultAction).background { Button("", action: close).keyboardShortcut(.cancelAction).buttonStyle(.plain).opacity(0).accessibilityHidden(true) } }
                else { Button(action: close) { Text(q.cancel).frame(maxWidth: .infinity) }.buttonStyle(.normal).keyboardShortcut(.cancelAction) }
            }
            .padding(24).background(W11.solidBase)
        }
        .clipShape(shape).overlay { shape.strokeBorder(Skins.current.palette.windowEdge, lineWidth: 1) }
        .background { shape.fill(W11.solid).shadow(color: .black.opacity(0.25), radius: 26, y: 20) }
        .frame(width: 460)
    }
}
