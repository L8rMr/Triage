import SwiftUI
import AppKit

/// Phosphor: a video terminal of 1987. One green in four strengths, one size of letter (and twice that for a headline), lines two
/// thick, and everything on cells ten wide. Everything has a key and everything can be clicked. The pulse is the only curve.
struct PhosphorSkin: Skin {
    let id = "phosphor"

    let metrics: Metrics = {
        var m = Metrics(Kit.of("phosphor"))
        m.row = 22; m.fileRow = 26; m.wholeRows = true; m.button = 22; m.field = 22; m.radius = 0; m.buttonRadius = 0; m.fieldRadius = 0; m.border = 2
        m.buttonPad = 0; m.pad = 20; m.gap = 14; m.top = 4; m.sidebar = 0; m.boxed = false; m.iconScale = 1; m.appRow = 26; m.groupRow = 50
        return m
    }()
    let mine: Palette = {
        var p = Palette(Kit.of("phosphor"))
        // reverse video belongs to what this theme draws itself; on anything shared, a dim ground its words still show on
        p.pick = Phos.quarter.opacity(0.6); p.pickInk = Phos.bold; p.hover = Phos.quarter.opacity(0.32)
        p.ink2 = Phos.half; p.ink3 = Phos.half; p.rule = Phos.quarter; p.edge = Phos.half; p.track = Phos.quarter
        p.ruleRaised = Phos.quarter; p.trackRaised = Phos.quarter; p.windowEdge = Phos.normal; p.shadow = .clear
        p.shade = Phos.glass.opacity(0.5); p.onStrain = Phos.glass
        p.series = [Phos.normal, Phos.half, Phos.bold, Phos.quarter]
        return p
    }()
    let sharp: Palette = {
        var p = Kit.of("phosphor").sharp
        p.pick = Phos.quarter; p.pickInk = Phos.bold; p.hover = Phos.quarter.opacity(0.5); p.edge = Phos.normal; p.track = Phos.half; p.trackRaised = Phos.half
        p.shade = Phos.glass.opacity(0.7); p.onStrain = Phos.glass; p.shadow = .clear
        return p
    }()
    var palette: Palette { ThemeStore.shared.contrast ? sharp : mine }

    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var glows: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 26, y: 26) }
    var showsPlaces: Bool { true }
    var leastScale: CGFloat { 0.5 }

    var extras: [Extra] { [Extra(id: "phos.scan", title: "Scan Lines", text: "The faint rows of a glass screen. They stay off the PDF Editor's pages.")] }
    var homeParts: [HomePart] {
        [HomePart(id: "actions", title: "Speed Up, Volume, and Sleep"), HomePart(id: "day", title: "Screen time, and the heart's last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")]
    }
    func worn(_ on: Bool) { PhosDeck.shared.listen(on) }

    /// One face, and two sizes: the grid's, and twice that.
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font { Phos.font(size >= 23 ? 2 : 1) }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.width = 2; s.speed = place == .panel ? 100 : place == .chip ? 56 : 140; s.gap = place == .panel ? 15 : 20
        s.old = 0.42; s.dot = 1.6; s.glow = ThemeStore.shared.glowOn && !ThemeStore.shared.contrast ? 4 : 0; s.base = 0.74; s.top = 0.08
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(PhosShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(PhosHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(PhosHeart())
        case .apps: return AnyView(PhosApps())
        case .utilities: return AnyView(PhosTools())
        default: return nil
        }
    }
    @MainActor func panelHead() -> AnyView? { AnyView(PhosPanelTop().padding(.horizontal, min(16, metrics.pad))) }
    @MainActor func backdrop() -> AnyView { AnyView(Phos.glass) }
    @MainActor func veil() -> AnyView? { extras[0].on && !ThemeStore.shared.contrast ? AnyView(PhosScan()) : nil }

    // MARK: Words with a job

    @MainActor func hero(_ p: HeroParts) -> AnyView { AnyView(PhosHeadline(text: p.title, one: Text(p.kicker), two: nil)) }
    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 20) {
                PhosTitle(text: p.title).frame(maxWidth: .infinity, alignment: .leading)
                if let t = p.trailing { t }
            }
            if let n = p.note, !n.isEmpty { Text(n).font(Phos.font()).foregroundStyle(Phos.half).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Phos.cw) {
                Text(text.uppercased()).foregroundStyle(Phos.half).lineLimit(1).layoutPriority(1).accessibilityLabel(text)
                Rectangle().fill(Phos.quarter).frame(height: 2).frame(minWidth: 0, maxWidth: .infinity)
            }
            .frame(height: Phos.ch)
            if let note { Text(note).foregroundStyle(Phos.half).fixedSize(horizontal: false, vertical: true) }
        }
        .font(Phos.font()))
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        AnyView(Text((p.tone == .heat || p.tone == .strain ? "! " : "") + p.text).font(Phos.font()).foregroundStyle(p.tone == .plain ? Phos.half : Phos.bold).lineLimit(1))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        if p.kind == .waiting { return AnyView(Text(p.title).font(Phos.font()).foregroundStyle(Phos.half)) }
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            Text((p.kind == .trouble ? "! " : "") + p.title).foregroundStyle(Phos.bold).fixedSize(horizontal: false, vertical: true)
            if !p.text.isEmpty { Text(p.text).foregroundStyle(p.kind == .trouble ? Phos.normal : Phos.half).fixedSize(horizontal: false, vertical: true) }
            if let a = p.action { a.padding(.top, 12) }
        }
        .font(Phos.font()).padding(.vertical, p.kind == .empty ? Phos.ch : 6).frame(maxWidth: .infinity, alignment: .leading))
    }
    /// It's said on the terminal's own message line.
    @MainActor func undo(_ p: UndoParts) -> AnyView { AnyView(EmptyView()) }

    // MARK: Surfaces

    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .group, .table, .tile: return AnyView(content.padding(.horizontal, -p.inset))
        case .row: return AnyView(content)
        case .pane: return AnyView(content.padding(.horizontal, Phos.cw).overlay(Rectangle().strokeBorder(Phos.half, lineWidth: 2)))
        case .cell: return AnyView(content.overlay(Rectangle().strokeBorder(Phos.half, lineWidth: 2)))
        case .need, .float: return AnyView(content.background(Phos.glass).overlay(Rectangle().strokeBorder(Phos.normal, lineWidth: 2)))
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.foregroundStyle(p.selected ? Phos.bold : Phos.normal).background(p.selected ? palette.pick : p.hover ? palette.hover : .clear)
            .overlay(alignment: .leading) { if p.selected { PhosArrow().foregroundStyle(Phos.bold) } })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 6) {
            Text(p.title).lineLimit(1)
            if p.sorted { PhosArrow(way: p.ascending ? .up : .down) }
        }
        .font(Phos.font()).foregroundStyle(p.sorted ? Phos.bold : Phos.half))
    }

    // MARK: Controls

    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(PhosButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        // In a table's narrow column three characters don't fit: one, in a box.
        guard let label = p.label else {
            return AnyView(Text(p.on ? (p.some ? "-" : "X") : " ").font(Phos.font()).foregroundStyle(p.enabled ? Phos.bold : Phos.half).minimumScaleFactor(1).fixedSize()
                .frame(width: 16, height: 18).overlay { Rectangle().strokeBorder(p.hover ? Phos.normal : Phos.half, lineWidth: 1) })
        }
        return AnyView(HStack(spacing: Phos.cw) {
            HStack(spacing: 0) {
                Text("[").foregroundStyle(p.hover ? Phos.normal : Phos.half)
                Text(p.on ? (p.some ? "-" : "X") : " ").foregroundStyle(p.enabled ? Phos.bold : Phos.half)
                Text("]").foregroundStyle(p.hover ? Phos.normal : Phos.half)
            }
            .fixedSize()
            label
        }
        .font(Phos.font()).frame(minHeight: Phos.ch))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        AnyView(HStack(spacing: Phos.cw) {
            if let l = p.label { l }
            HStack(spacing: 0) { side(" On ", p.on, p.enabled); side(" Off ", !p.on, p.enabled) }.fixedSize()
        }
        .font(Phos.font()))
    }
    @MainActor private func side(_ word: String, _ on: Bool, _ enabled: Bool) -> some View {
        Text(word).foregroundStyle(on ? (enabled ? Phos.onLit : Phos.glass) : Phos.half).frame(height: Phos.ch).background(on ? (enabled ? Phos.lit : Phos.half) : .clear)
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 2) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: o.on, size: 16) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).lineLimit(1).minimumScaleFactor(0.6) }
                    }
                    .foregroundStyle(o.on ? Phos.onLit : Phos.normal).padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: Phos.ch + 6)
                    .background(o.on ? Phos.lit : .clear).overlay(Rectangle().strokeBorder(o.on ? Phos.lit : Phos.half, lineWidth: 2)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .font(Phos.font()))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            Text("[").foregroundStyle(Phos.half)
            GeometryReader { g in
                PhosBar(value: p.value, ink: p.enabled ? Phos.lit : Phos.half).frame(maxHeight: .infinity).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(Double($0.location.x / max(g.size.width, 1))) })
            }
            .frame(minWidth: 40)
            Text("]").foregroundStyle(Phos.half)
        }
        .font(Phos.font()).frame(height: Phos.ch))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        AnyView(content.foregroundStyle(Phos.normal).frame(height: Phos.ch).padding(.bottom, 3).overlay(alignment: .bottom) { Rectangle().fill(focused ? Phos.normal : Phos.half).frame(height: 2).offset(y: 1) })
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(PhosBar(value: p.value, ink: p.tone == .heat || p.tone == .strain ? Phos.bold : Phos.normal, mark: p.mark)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(PhosReading(r: r)) }
    @MainActor func tile(_ p: TileParts) -> AnyView { AnyView(PhosTile(p: p)) }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(PhosDialog(q: q, close: close)) }
}

// MARK: - The tube

/// One hue, four strengths, and the size of a cell.
enum Phos {
    private static func c(_ name: String, _ or: UInt32) -> Color { Kit.of("phosphor").color(name, Color(hex6: or)) }
    static let glass = c("glass", 0x051009)
    /// Only decorates: bar tracks, and rules inside a box.
    static let quarter = c("quarter", 0x1F6B40)
    /// Labels, notes, and box lines.
    static let half = c("half", 0x36A864)
    static let normal = c("normal", 0x5CE592)
    /// Answers: values, headings, keys, and the pulse.
    static let bold = c("bold", 0xD2FFE1)
    /// Reverse video, in the person's own color when they've picked one.
    static var lit: Color { Theme.button }
    static var onLit: Color { Theme.onButton }

    /// Two sizes keep the letters' dots square: the regular cell, and the large one from 110%.
    static var large: Bool { Face.scale >= 1.1 }
    static var cw: CGFloat { large ? 12 : 10 }
    static var ch: CGFloat { large ? 26 : 22 }
    static func font(_ times: CGFloat = 1) -> Font {
        let size = (large ? 30 : 25) * times
        if let f = fonts[size] { return f }
        // every letter keeps its own cell: "fi" is never drawn as one
        let off: [NSFontDescriptor.FeatureKey: Int] = [.typeIdentifier: kLigaturesType, .selectorIdentifier: kCommonLigaturesOffSelector]
        let d = NSFontDescriptor(fontAttributes: [.family: "VT323", .featureSettings: [off]])
        let f: Font = NSFont(descriptor: d, size: size).map { Font($0 as CTFont) } ?? .custom("VT323", fixedSize: size)
        fonts[size] = f
        return f
    }
    private static var fonts: [CGFloat: Font] = [:]

    /// Words in one of the four strengths, to be put together with others.
    static func t(_ s: String, _ color: Color) -> Text { Text(s.replacingOccurrences(of: "\u{202F}", with: " ")).foregroundStyle(color) }

    private static func dots(_ side: CGFloat, _ color: Color, _ at: [CGRect]) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            NSColor(color).setFill(); at.forEach { $0.fill() }
            return true
        }
    }
    /// A checkerboard of dots two wide, and one row in two a little darker.
    static let checks = dots(4, quarter, [CGRect(x: 0, y: 0, width: 2, height: 2), CGRect(x: 2, y: 2, width: 2, height: 2)])
    static let scan = dots(2, c("scanLine", 0x030A06).opacity(1), [CGRect(x: 0, y: 1, width: 2, height: 1)])
}

/// One row clear, one row dimmer.
struct PhosScan: View {
    @ObservedObject private var deck = PhosDeck.shared
    var body: some View { if !deck.paper { Image(nsImage: Phos.scan).resizable(resizingMode: .tile).accessibilityHidden(true) } }
}

private struct PhosGlow: ViewModifier {
    func body(content: Content) -> some View {
        if ThemeStore.shared.glowOn && !ThemeStore.shared.contrast { content.shadow(color: Phos.normal.opacity(0.3), radius: 2.5) } else { content }
    }
}
extension View {
    func phosGlow() -> some View { modifier(PhosGlow()) }
    /// One row of the grid.
    func phosRow(_ a: Alignment = .leading) -> some View { lineLimit(1).frame(height: Phos.ch, alignment: a) }
}

struct PhosRule: View {
    var color: Color = Phos.quarter
    var body: some View { Rectangle().fill(color).frame(height: 2).frame(height: Phos.ch).accessibilityHidden(true) }
}

/// The arrows the typeface hasn't got, in its own dots.
struct PhosArrow: View {
    enum Way { case right, down, up }
    var way: Way = .right
    var body: some View { Dots(way: way).frame(width: way == .right ? 8 : 10, height: way == .right ? 14 : 10).accessibilityHidden(true) }
    private struct Dots: Shape {
        let way: Way
        func path(in r: CGRect) -> Path {
            let rows: [(x: Int, n: Int)]
            switch way {
            case .down: rows = [(0, 5), (0, 5), (1, 3), (1, 3), (2, 1)]
            case .up: rows = [(2, 1), (1, 3), (1, 3), (0, 5), (0, 5)]
            case .right: rows = [(0, 1), (0, 2), (0, 3), (0, 4), (0, 3), (0, 2), (0, 1)]
            }
            var p = Path()
            for (y, d) in rows.enumerated() { p.addRect(CGRect(x: d.x * 2, y: y * 2, width: d.n * 2, height: 2)) }
            return p
        }
    }
}

/// Filled in steps of half a cell; a checkerboard where it's empty; and a line where Triage speaks up.
struct PhosBar: View {
    let value: Double
    var ink: Color = Phos.normal
    var mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, part = CGFloat(min(max(value, 0), 1))
            let on = min((w * part / 5).rounded() * 5, w)
            ZStack(alignment: .leading) {
                Image(nsImage: Phos.checks).resizable(resizingMode: .tile)
                Rectangle().fill(ink).frame(width: on)
                if let k = mark {
                    let x = (w * CGFloat(min(max(k, 0), 1)) / 2).rounded() * 2
                    Rectangle().fill(Phos.glass).frame(width: 6).overlay { Rectangle().fill(Phos.bold).frame(width: 2) }.offset(x: min(x, w - 2) - 2)
                }
            }
        }
        .frame(height: 14).accessibilityHidden(true)
    }
}

/// A box with its name on the top line, and sometimes its answer at the right end of it.
struct PhosBox<C: View>: View {
    var key = ""
    let title: String
    var right: Text? = nil
    /// The one in use, or under the pointer.
    var lit = false
    var pad: CGFloat = 20
    var foot: CGFloat? = nil
    @ViewBuilder let content: C
    var body: some View {
        content.padding(.horizontal, pad).padding(.top, Phos.ch).padding(.bottom, foot ?? Phos.ch)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(alignment: .top) { Rectangle().strokeBorder(lit ? Phos.normal : Phos.half, lineWidth: 2).padding(.top, 10).padding(.bottom, foot == nil ? 10 : 0) }
            .overlay(alignment: .topLeading) {
                HStack(spacing: Phos.cw) {
                    if !key.isEmpty { Text(key).foregroundStyle(Phos.bold) }
                    Text(title.uppercased()).foregroundStyle(lit ? Phos.bold : Phos.half).accessibilityLabel(title)
                }
                .phosRow().padding(.horizontal, Phos.cw).background(Phos.glass).padding(.leading, 20)
            }
            .overlay(alignment: .topTrailing) { if let right { right.phosRow().padding(.horizontal, Phos.cw).background(Phos.glass).padding(.trailing, 14) } }
            .font(Phos.font())
    }
}

/// Lights up under the pointer, like everything here that can be pressed.
struct PhosPress<L: View>: View {
    let run: () -> Void
    @ViewBuilder let look: (_ lit: Bool) -> L
    @State private var hover = false
    init(_ run: @escaping () -> Void, @ViewBuilder look: @escaping (_ lit: Bool) -> L) { self.run = run; self.look = look }
    var body: some View {
        Button(action: run) { look(hover).background(hover ? Phos.lit : .clear).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 }
    }
}
/// "[S Speed Up]", with its key.
struct PhosCommand: View {
    let key: String, label: String
    var brackets = true
    let run: () -> Void
    var body: some View {
        PhosPress(run) { lit in
            let side: Color = lit ? Phos.onLit : Phos.half
            HStack(spacing: 0) {
                if brackets { Phos.t("[", side) }
                Phos.t(key, lit ? Phos.onLit : Phos.bold)
                Phos.t(" " + label, lit ? Phos.onLit : Phos.normal)
                if brackets { Phos.t("]", side) }
            }
            .phosRow().fixedSize()
        }
        .font(Phos.font()).accessibilityLabel(label)
    }
}

private struct PhosButton: View {
    let p: ButtonParts
    var body: some View {
        let quiet = p.kind == .quiet, lit = p.on && (p.hover || p.pressed || p.focused || p.kind == .main)
        let strong = p.pressed || (p.kind == .main && p.hover)
        let ground: Color = !lit ? .clear : strong ? Phos.bold : Phos.lit
        let ink: Color = lit ? (strong ? Phos.glass : Phos.onLit) : p.on ? Phos.normal : Phos.half
        HStack(spacing: 0) {
            if !quiet { Text("[").foregroundStyle(lit ? ink : Phos.half).accessibilityHidden(true) }
            p.label.lineLimit(1)
            if !quiet { Text("]").foregroundStyle(lit ? ink : Phos.half).accessibilityHidden(true) }
        }
        .font(Phos.font()).foregroundStyle(ink).frame(height: Phos.ch).background(ground)
        .overlay(alignment: .bottom) { if quiet && !lit { Rectangle().fill(Phos.half).frame(height: 1) } }
        .padding(.vertical, 2)
    }
}

/// The page's own name: twice the size where it fits.
struct PhosTitle: View {
    let text: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).font(Phos.font(2)).lineLimit(1).fixedSize().frame(height: Phos.ch * 2)
            Text(text).font(Phos.font()).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Phos.bold).phosGlow().accessibilityAddTraits(.isHeader)
    }
}
/// The headline at double size, with two lines of explanation beside it.
struct PhosHeadline: View {
    let text: String
    var one: Text? = nil
    var two: Text? = nil
    var small = false
    var body: some View {
        if small {
            HStack(spacing: Phos.cw * 2) {
                Text(text).foregroundStyle(Phos.bold).fixedSize().accessibilityAddTraits(.isHeader)
                if let one { one.foregroundStyle(Phos.normal) }
            }
            .phosRow().font(Phos.font())
        } else {
            HStack(alignment: .top, spacing: Phos.cw * 4) {
                PhosTitle(text: text)
                VStack(alignment: .leading, spacing: 0) {
                    if let one { one.foregroundStyle(Phos.normal).phosRow() }
                    if let two { two.foregroundStyle(Phos.half).phosRow() }
                }
            }
            .font(Phos.font()).frame(height: Phos.ch * 2, alignment: .topLeading)
        }
    }
}

/// Name, bar, amount, and who's behind it, on one row.
private struct PhosReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        let ink = hover ? Phos.onLit : Phos.normal
        HStack(spacing: 20) {
            Text((r.past == nil ? "" : "! ") + r.name).foregroundStyle(r.past == nil ? ink : hover ? ink : Phos.bold).frame(width: Phos.cw * 11, alignment: .leading)
            PhosBar(value: r.value, ink: hover ? Phos.glass : r.past == nil ? Phos.normal : Phos.bold, mark: r.mark).frame(minWidth: 100)
            amount(ink).frame(width: Phos.cw * 24, alignment: .trailing)
            if !narrow { Text(r.who).foregroundStyle(hover ? Phos.onLit : Phos.half).minimumScaleFactor(0.6).frame(width: Phos.cw * 36, alignment: .leading) }
        }
        .phosRow().font(Phos.font()).padding(.horizontal, 4).background(hover ? Phos.lit : .clear).padding(.horizontal, -4).onHover { hover = $0 }
    }
    private func amount(_ ink: Color) -> Text {
        let rest = (r.past.map { ", " + $0 } ?? "") + (r.rest.isEmpty ? "" : " " + r.rest)
        return Phos.t(r.amount, hover ? Phos.onLit : Phos.bold) + Phos.t(rest, ink)
    }
}

/// A tool on the Tools page, by its number.
private struct PhosTile: View {
    let p: TileParts
    /// Counted once: numbers never change once they've shipped.
    private static let numbers: [String: Int] = {
        var o: [String: Int] = [:], n = 0
        for i in ToolGroup.all.flatMap(\.items) { n += 1; if o[i.title] == nil { o[i.title] = n } }
        return o
    }()
    static func number(_ title: String) -> Int? { numbers[title] }
    var body: some View {
        let n = Self.number(p.title).map { "\($0)" } ?? ""
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Phos.cw) {
                Text(n).foregroundStyle(p.hover ? Phos.onLit : Phos.bold).frame(width: Phos.cw * 2, alignment: .trailing)
                Text(p.title).foregroundStyle(p.hover ? Phos.onLit : Phos.normal)
            }
            .phosRow()
            Text(p.text).foregroundStyle(p.hover ? Phos.onLit : Phos.half).minimumScaleFactor(0.6).phosRow().padding(.leading, Phos.cw * 3)
        }
        .font(Phos.font()).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).background(p.hover ? Phos.lit : .clear)
    }
}

/// Two lines, with the question's name on the outer one. The safe answer is the lit one: Return and Escape both mean No, and Yes has its own key.
private struct PhosDialog: View {
    let q: Question
    let close: () -> Void
    private var no: String { q.cancel == "Cancel" ? "No, go back" : q.cancel }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(q.rows) { r in
                HStack(alignment: .top, spacing: 20) {
                    Text(r.name).foregroundStyle(Phos.bold).frame(width: Phos.cw * 19, alignment: .leading)
                    Text(r.note).foregroundStyle(Phos.half).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Text(r.amount).foregroundStyle(Phos.bold).fixedSize()
                }
                .padding(.bottom, 6)
            }
            if !q.text.isEmpty { Text(q.text).foregroundStyle(Phos.normal).fixedSize(horizontal: false, vertical: true).padding(.top, q.rows.isEmpty ? 0 : 10) }
            if !q.list.isEmpty {
                ScrollView { Text(q.list).foregroundStyle(Phos.half).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: Phos.ch * 6).padding(.top, 10)
            }
            HStack(spacing: Phos.cw * 3) {
                ForEach(q.answers.indices, id: \.self) { i in
                    if i == q.answers.count - 1 {
                        Button(action: q.answers[i].run) { key("Y", q.answers[i].label) }.keyboardShortcut("y", modifiers: [])
                    } else { Button(q.answers[i].label, action: q.answers[i].run) }
                }
                Button(action: close) { key("N", no, lit: true) }.buttonStyle(.main).keyboardShortcut(.cancelAction)
            }
            .padding(.top, Phos.ch)
            .background {
                Group { Button("", action: close).keyboardShortcut(.defaultAction); Button("", action: close).keyboardShortcut("n", modifiers: []) }
                    .buttonStyle(.plain).opacity(0).accessibilityHidden(true)
            }
        }
        .font(Phos.font()).padding(.horizontal, 40).padding(.top, Phos.ch * 1.5).padding(.bottom, Phos.ch * 1.5)
        .frame(width: 680).fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack { Phos.glass; Rectangle().strokeBorder(Phos.normal, lineWidth: 2); Rectangle().strokeBorder(Phos.normal, lineWidth: 2).padding(4) }.padding(.top, 10)
        }
        .overlay(alignment: .topLeading) {
            Text(q.title.uppercased()).font(Phos.font()).foregroundStyle(Phos.bold).phosRow().padding(.horizontal, Phos.cw).background(Phos.glass).padding(.leading, 30).padding(.trailing, 30)
                .accessibilityLabel(q.title).accessibilityAddTraits(.isHeader)
        }
        .padding(Phos.cw).background(Phos.glass)
        .onAppear { PhosDeck.shared.asking += 1 }.onDisappear { PhosDeck.shared.asking -= 1 }
    }
    private func key(_ k: String, _ label: String, lit: Bool = false) -> Text { lit ? Text("\(k) \(label)") : Phos.t(k, Phos.bold) + Text(" " + label) }
}

/// The menu bar panel's top: the trace, with its number beside it.
private struct PhosPanelTop: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 14) {
            PulseLine(bpm: monitor.bpm, color: Phos.bold, place: .panel).frame(height: 58)
            VStack(alignment: .leading, spacing: 0) {
                (Phos.t("\(Int(monitor.bpm.rounded()))", Phos.bold) + Phos.t(" bpm", Phos.normal)).phosRow()
                Text(Beats.word(monitor.bpm)).foregroundStyle(Phos.half).phosRow()
            }
            .font(Phos.font()).fixedSize()
        }
    }
}
