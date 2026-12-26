import SwiftUI
import AppKit

/// Ulm: a hi-fi receiver of about 1970. Off-white case, charcoal glass, a paper recorder. Square keys stay down and round keys
/// spring back; the answer is yellow, at the lower right; the only orange thing is the needle.
struct UlmSkin: Skin {
    let id = "braun"

    /// The panel's own margin. A small window's pages are set in by the shell instead, so they know how narrow they are.
    static var small = false
    var metrics: Metrics { Self.small ? tight : roomy }
    let tight: Metrics = { var m = UlmSkin.measures(); m.pad = 12; return m }()
    let roomy: Metrics = UlmSkin.measures()
    static func measures() -> Metrics {
        var m = Metrics(Kit.of("braun"))
        m.row = 40; m.fileRow = 28; m.button = 28; m.field = 28; m.radius = 3; m.buttonRadius = 3; m.fieldRadius = 3; m.buttonPad = 12
        m.pad = 32; m.gap = 16; m.top = 20; m.sidebar = 200; m.widest = 1328; m.boxed = false; m.wholeRows = true; m.appRow = 40; m.groupRow = 54
        return m
    }
    static func paint(_ from: Palette) -> Palette {
        var p = from
        // everything you read is ink; the yellow belongs to one key, and the orange to one needle
        p.accent = Ulm.ink; p.onAccent = Ulm.bg; p.good = Ulm.duo(0x2E7548, 0x6BB587); p.heat = Ulm.ink; p.strain = Ulm.duo(0xB4291D, 0xF08A7E); p.onStrain = Ulm.duo(0xFFFFFF, 0x23211E)
        p.edge = Ulm.edge; p.track = Ulm.hole; p.trackRaised = Ulm.hole; p.hover = Ulm.recess.opacity(0.6)
        // a chosen row turns dark, which only this theme can draw; on anything shared, the recess its words still show on
        p.pick = Ulm.recess; p.pickInk = Ulm.ink; p.field = p.raised; p.button = Ulm.keyBottom; p.buttonInk = Ulm.ink
        p.shade = Kit.of("braun").color("veil"); p.windowEdge = Ulm.edge; p.shadow = Color.black.opacity(0.25)
        p.series = [Ulm.ink, Ulm.edge, Ulm.line, Ulm.dim, Ulm.recess]
        return p
    }
    let mine = UlmSkin.paint(Palette(Kit.of("braun")))
    let sharp = UlmSkin.paint(Kit.of("braun").sharp)
    var palette: Palette { ThemeStore.shared.contrast ? sharp : mine }

    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 18, y: 24) }
    var leastScale: CGFloat { 0.88 }
    var homeParts: [HomePart] {
        [HomePart(id: "actions", title: "Speed Up, Sleep, and Volume"), HomePart(id: "day", title: "Screen time, and the heart's last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")]
    }

    /// Pages ask in their own sizes; these are the panel's. What's big is light, and what's bold is small.
    static func size(_ s: CGFloat) -> CGFloat {
        switch s {
        case ..<13: return 12
        case 13, 14: return s
        case 15, 16: return 14
        case 17: return 17
        case 18..<28: return 24
        case 28...30: return 32
        default: return s
        }
    }
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let s = Self.size(size), bold = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight) && s < 20
        if design == .monospaced { return .custom("TeX Gyre Cursor", fixedSize: s * Face.scale) }
        return Ulm.font(s, bold: bold)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.width = 1.5; s.speed = 100; s.gap = 14; s.old = 0.4; s.dot = 1.67; s.base = 0.68; s.top = 0.14; s.grid = Ulm.grid5
        switch place {
        case .heart: s.width = 1.75; s.speed = 160; s.gap = 20; s.top = 0.1
        case .chip: s.grid = nil; s.speed = 60; s.gap = 8
        case .panel: s.speed = 90
        default: break
        }
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(UlmShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(UlmHome()) }
    @MainActor func page(_ r: Route) -> AnyView? { r == .heart ? AnyView(UlmHeart()) : nil }
    @MainActor func panelHead() -> AnyView? { AnyView(UlmPanelTop().padding(.horizontal, min(16, metrics.pad))) }
    @MainActor func backdrop() -> AnyView { AnyView(Ulm.bg) }

    // MARK: Words with a job

    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                if let k = p.kicker { Text(k).font(Ulm.font(13)).foregroundStyle(Ulm.dim) }
                Text(p.title).font(Ulm.font(24)).tracking(-0.2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let n = p.note, !n.isEmpty { Text(n).font(Ulm.font(14)).foregroundStyle(Ulm.dim).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t }
        })
    }
    /// A group starts with a line of ink and its name.
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            UlmLine()
            Text(Ulm.small(text)).font(Ulm.font(13, bold: true)).foregroundStyle(Ulm.ink).lineLimit(1).padding(.top, 8).accessibilityLabel(text)
            if let note { Text(note).font(Ulm.font(12)).foregroundStyle(Ulm.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading))
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        AnyView(Text(Ulm.small(p.text)).font(Ulm.font(12, bold: p.tone == .strain || p.tone == .heat)).foregroundStyle(p.tone == .strain ? palette.strain : p.tone == .heat ? Ulm.ink : Ulm.dim).lineLimit(1))
    }
    /// One sentence where the first row would be. No drawing.
    @MainActor func note(_ p: NoteParts) -> AnyView {
        if p.kind == .waiting { return AnyView(Text(p.title).font(Ulm.font(13)).foregroundStyle(Ulm.dim)) }
        let big = p.kind == .empty
        return AnyView(HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(p.title).font(Ulm.font(big ? 17 : 13, bold: p.kind == .trouble)).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(Ulm.font(13)).foregroundStyle(Ulm.dim).fixedSize(horizontal: false, vertical: true) }
                if big, let a = p.action { a.padding(.top, 8) }
            }
            if !big, let a = p.action { Spacer(minLength: 8); a }
        }
        .padding(.vertical, big ? 20 : 4).frame(maxWidth: .infinity, alignment: .leading))
    }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 16) {
            Text(p.text).font(Ulm.font(13)).foregroundStyle(Ulm.ink).lineLimit(2)
            if let u = p.undo { UlmBeside(label: "Undo", glyph: "undo", size: 22, run: u) }
        }
        .padding(.leading, 16).padding(.trailing, p.undo == nil ? 16 : 10).frame(minHeight: 40).background(palette.raised, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Ulm.edge)).shadow(color: palette.shadow, radius: 6, y: 4))
    }

    // MARK: Surfaces

    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .group, .table, .tile: return AnyView(content.padding(.horizontal, -p.inset))
        case .pane: return AnyView(content.overlay(alignment: .top) { UlmLine() })
        case .row: return AnyView(content.overlay(alignment: .bottom) { UlmPale() })
        case .cell: return AnyView(content.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Ulm.line)))
        case .need: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .top) { UlmLine() })
        case .float:
            let shape = RoundedRectangle(cornerRadius: 3)
            return AnyView(content.environment(\.onRaised, true).background(palette.raised, in: shape).overlay(shape.strokeBorder(Ulm.edge)).shadow(color: palette.shadow, radius: 12, y: 6))
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView { AnyView(UlmChosen(content: content, on: p.selected, hover: p.hover)) }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text(Ulm.small(p.title)).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { UlmGlyph(p.ascending ? "up" : "down", 10) }
        }
        .font(Ulm.font(12, bold: p.sorted)).foregroundStyle(p.sorted ? Ulm.ink : Ulm.dim).accessibilityLabel(p.title))
    }

    // MARK: Controls

    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(UlmButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        AnyView(HStack(spacing: 10) {
            ZStack {
                if p.some && p.on { Rectangle().fill(Ulm.onDown).frame(width: 10, height: 1.5) } else if p.on { UlmGlyph("check", 14).foregroundStyle(p.enabled ? Ulm.onDown : Ulm.dim) }
            }
            .frame(width: 20, height: 20).ulmSquare(down: p.on, hover: p.hover, enabled: p.enabled)
            if let l = p.label { l }
        }
        .frame(minHeight: 26))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        AnyView(HStack(spacing: 12) { if let l = p.label { l }; UlmSwitch(on: p.on, enabled: p.enabled) })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        let last = p.options.last?.id
        return AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: o.on, size: 16) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Ulm.font(13)).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .foregroundStyle(o.on ? Ulm.onDown : Ulm.ink).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 28.d)
                    .ulmSquare(down: o.on, first: o.id == p.options.first?.id, last: o.id == last).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(.bottom, 1))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 14, 1)
            ZStack(alignment: .leading) {
                Rectangle().fill(p.enabled ? Ulm.ink : Ulm.dim).frame(height: p.small ? 2 : 3)
                Rectangle().fill(Ulm.ink).frame(width: 1.5, height: 10).frame(width: 14, height: 20).ulmSquare(down: false, enabled: p.enabled).offset(x: w * CGFloat(p.value))
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(Double(($0.location.x - 7) / w)) })
        }
        .frame(height: 24))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 3)
        return AnyView(content.foregroundStyle(Ulm.ink).padding(.horizontal, 10).frame(minHeight: 28.d).background(palette.field, in: shape)
            .overlay(alignment: .top) { Rectangle().fill(Color.black.opacity(0.08)).frame(height: 2).padding(.horizontal, 2).padding(.top, 1) }
            .overlay(shape.strokeBorder(focused ? Ulm.ink : Ulm.edge, lineWidth: focused ? 2 : 1)))
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(UlmRow(value: p.value, mark: p.mark)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(UlmReading(r: r)) }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            UlmCap(dome: UlmDome.of(p.icon), size: 28, glyph: p.icon, hover: p.hover).padding(3)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).font(Ulm.font(13, bold: true)).foregroundStyle(Ulm.ink).lineLimit(1).minimumScaleFactor(0.8)
                Text(p.text.lowercasedFirst).font(Ulm.font(12)).foregroundStyle(Ulm.dim).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 41))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(UlmPlate(q: q, close: close)) }
}

/// A chosen row is a key that's down: dark, with everything on it lit. In the black edition it's the other way around.
private struct UlmChosen: View {
    let content: AnyView, on: Bool, hover: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        content.environment(\.colorScheme, on ? (scheme == .dark ? .light : .dark) : scheme)
            .background(on ? Ulm.down : hover ? Ulm.recess.opacity(0.6) : Color.clear)
    }
}

private struct UlmButton: View {
    let p: ButtonParts
    @Environment(\.opensList) private var list
    /// How wide its words are. A picture alone goes on the key itself.
    @State private var wide: CGFloat = 100
    var body: some View {
        let ink: Color = p.on ? Ulm.ink : Ulm.dim
        Group {
            if p.kind == .quiet {
                p.label.font(Ulm.font(p.small ? 12 : 13)).foregroundStyle(ink).lineLimit(1).padding(.vertical, 3)
                    .overlay(alignment: .bottom) { Rectangle().fill(p.hover ? Ulm.ink : Ulm.edge).frame(height: 1) }
            } else if list {
                p.label.font(Ulm.font(13)).foregroundStyle(ink).lineLimit(1).padding(.horizontal, 12).frame(minHeight: 28.d).ulmSquare(down: p.pressed, hover: p.hover, enabled: p.on)
            } else if wide <= 21, p.kind != .main {
                ZStack {
                    UlmCap(dome: p.kind == .danger ? .red : .black, size: 24, glyph: "", pressed: p.pressed, hover: p.hover, enabled: p.on, focused: p.focused)
                    p.label.font(Ulm.font(12)).foregroundStyle(p.on ? Color.white : Ulm.dim).background { measure }
                }
                .padding(3)
            } else {
                let short = wide < 34 && p.kind != .main  // "Quit" at the end of a row
                HStack(spacing: short ? 5 : 10) {
                    p.label.font(Ulm.font(13, bold: p.kind == .main)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8).background { measure }
                    UlmCap(dome: p.kind == .main ? .yellow : p.kind == .danger ? .red : .black, size: p.small || short ? 18 : p.kind == .main ? 28 : 22, glyph: p.kind == .danger ? "trash" : p.kind == .main ? "check" : "forward",
                           pressed: p.pressed, hover: p.hover, enabled: p.on, focused: p.focused).padding(3)
                }
                .padding(.vertical, 2)
            }
        }
        .contentShape(Rectangle())
    }
    private var measure: some View { GeometryReader { g in Color.clear.onChange(of: g.size.width, initial: true) { _, w in if w > 1 { wide = w } } } }
}

/// Name, holes, amount, and who's behind it.
private struct UlmReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        HStack(spacing: 20) {
            Text(Ulm.small(r.name)).font(Ulm.font(13, bold: true)).frame(width: 84, alignment: .leading)
            UlmRow(value: r.value, mark: r.mark).frame(minWidth: 100)
            (Text(r.amount).fontWeight(r.past == nil ? .regular : .bold) + Text((r.past.map { ", " + $0 } ?? "") + (r.rest.isEmpty ? "" : " " + r.rest)))
                .font(Ulm.font(13)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(width: 180, alignment: .leading)
            if !narrow { Text(r.who).font(Ulm.font(12)).foregroundStyle(Ulm.dim).lineLimit(1).minimumScaleFactor(0.8).frame(width: 250, alignment: .leading) }
            UlmGlyph("forward", 14)
        }
        .foregroundStyle(Ulm.ink).frame(minHeight: 40.d).background(hover ? Ulm.recess.opacity(0.6) : Color.clear).overlay(alignment: .bottom) { UlmPale() }.onHover { hover = $0 }
    }
}

/// It rises over the keys, so its answer is where the page's was. Its keys wait half a second, so a double press can't confirm.
private struct UlmPlate: View {
    let q: Question
    let close: () -> Void
    @State private var ready = Shots.active
    @State private var wide: CGFloat = 1000
    var body: some View {
        let roomy = wide > 760, cols = Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: roomy ? 3 : 1)
        VStack(alignment: .leading, spacing: 0) {
            Text(q.title).font(Ulm.font(28)).tracking(-0.3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !q.rows.isEmpty {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 12) {
                    ForEach(q.rows) { r in
                        VStack(alignment: .leading, spacing: 10) {
                            UlmLine()
                            HStack(alignment: .top, spacing: 16) {
                                Text(r.amount).font(Ulm.font(20)).monospacedDigit().fixedSize()
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.name).font(Ulm.font(13, bold: true))
                                    if !r.note.isEmpty { Text(r.note).font(Ulm.font(13)).foregroundStyle(Ulm.dim).fixedSize(horizontal: false, vertical: true) }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 14)
            }
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    if !q.text.isEmpty { Text(q.text).font(Ulm.font(14)).fixedSize(horizontal: false, vertical: true) }
                    if !q.list.isEmpty { ScrollView { Text(q.list).font(Ulm.font(12)).foregroundStyle(Ulm.dim).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 88) }
                }
                .frame(maxWidth: 620, alignment: .leading).padding(.bottom, roomy ? 30 : 0)
                Spacer(minLength: 16)
                keys
            }
            .padding(.top, 14)
        }
        .foregroundStyle(Ulm.ink, Ulm.dim, Ulm.dim).padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 14).frame(maxWidth: 1392, alignment: .leading)
        .frame(maxWidth: .infinity).background(Ulm.bg).overlay(alignment: .top) { UlmLine() }
        .background { GeometryReader { g in Color.clear.onChange(of: g.size.width, initial: true) { _, w in wide = w } } }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .task { try? await Task.sleep(for: .milliseconds(500)); ready = true }
    }
    private var keys: some View {
        HStack(alignment: .top, spacing: 0) {
            UlmUnder(label: q.cancel, glyph: "close", run: close).keyboardShortcut(.cancelAction)
            ForEach(q.answers.indices, id: \.self) { i in
                let a = q.answers[i], main = i == q.answers.count - 1
                if main { UlmUnder(label: a.label, glyph: a.danger ? "trash" : "check", dome: a.danger ? .red : .yellow, focused: true, run: a.run).keyboardShortcut(.defaultAction) }
                else { UlmUnder(label: a.label, glyph: "forward", run: a.run) }
            }
        }
        .disabled(!ready).fixedSize()
    }
}

/// The menu bar panel's top: the same glass, folded.
private struct UlmPanelTop: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                UlmBpm(bpm: monitor.bpm, size: 40)
                Spacer(minLength: 8)
                Text(Clock.computer).font(Ulm.font(13)).foregroundStyle(Ulm.litDim).lineLimit(1)
            }
            .padding(.horizontal, 6)
            UlmScale(bpm: monitor.bpm, zones: false)
            PulseLine(bpm: monitor.bpm, color: Ulm.pen, place: .panel).frame(height: 56).ulmPaper()
        }
        .padding(8).ulmGlass()
    }
}
