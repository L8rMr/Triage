import SwiftUI
import AppKit

/// Triage as one well-made Windows program of August 1995: a tree that holds every page, gray dialogs, charts in sunken wells, and a
/// map of the disk where each square is a gigabyte or two.
struct Win95Skin: Skin {
    let id = "win95"
    let metrics: Metrics = {
        var m = Metrics(Kit.of("win95"))
        m.row = 23; m.fileRow = 17; m.pad = 12; m.top = 12; m.gap = 10; m.radius = 0; m.buttonRadius = 0; m.fieldRadius = 0; m.buttonPad = 10
        m.toolTile = 112; m.settingsTabs = true
        return m
    }()
    /// Words are black here; only the trace is green.
    private static let colors: Palette = {
        var p = Palette(Kit.of("win95"))
        p.bg = W95.face; p.raised = W95.face; p.side = .white; p.ink = .black; p.ink2 = .black; p.ink3 = W95.shadow
        p.rule = W95.shadow; p.ruleRaised = W95.face; p.edge = W95.shadow; p.track = W95.face; p.trackRaised = W95.face; p.hover = .clear
        p.good = W95.green; p.heat = W95.maroon; p.strain = W95.maroon; p.onStrain = .white; p.shade = .clear; p.windowEdge = .black
        p.series = [W95.blue, W95.teal, W95.purple, W95.green, W95.maroon]
        return p
    }()
    var palette: Palette { Self.colors }
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var windowButtons: CGPoint? { nil }
    var showsPlaces: Bool { true }
    var homeParts: [HomePart] {
        [HomePart(id: "storage", title: "Storage"), HomePart(id: "memory", title: "Memory"), HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")]
    }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let heavy = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        if design == .monospaced, size < 20 { return W95.font(13, fixed: true) }
        return W95.font(size >= 28 ? 24 : size >= 18 ? 19 : 11, bold: heavy && size >= 15)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 1; s.dot = 0; s.base = 0.74; s.top = 0.12
        switch place {
        case .home, .panel: s.width = 1.5; s.speed = 104; s.gap = 12
        case .heart: s.width = 1.75; s.speed = 156; s.gap = 14
        default: s.width = 1.25; s.speed = 60; s.gap = 7; s.top = 0.08
        }
        return s
    }

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(W95Shell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(W95Home()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(W95HeartPage())
        case .files, .place: return AnyView(W95FilesPage())
        case .apps: return AnyView(W95AppsPage())
        case .utilities: return AnyView(UtilitiesView().background { Color.white })
        default: return nil
        }
    }
    @MainActor func backdrop() -> AnyView { AnyView(W95.face) }

    // MARK: Pieces

    @MainActor func panelHead() -> AnyView? { AnyView(W95PanelHead()) }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(W95DiskMap(p: p)) }
    @MainActor func picked(_ name: AnyView, _ on: Bool) -> AnyView { AnyView(W95Name(view: name, on: on)) }

    @MainActor func head(_ p: HeadParts) -> AnyView {
        // the page's name is its title; what it found goes on the line below
        let name = p.kicker ?? p.title, said = [p.kicker == nil ? nil : p.title, p.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return AnyView(W95Title(icon: p.icon ?? WinPlace.icon(name) ?? "appmark", title: name, under: said, trailing: p.trailing))
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 2) {
            Text(text).font(W95.font(bold: true)).foregroundStyle(Color.black)
            if let note { Text(note).font(W95.font()).foregroundStyle(Color.black).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        let side: CGFloat = p.inset == 0 ? 8 : 0
        switch p.kind {
        case .table where p.inset == 16:
            // a table with headings of its own: they stand on one raised strip
            return AnyView(content.environment(\.onRaised, true).padding(2).background {
                ZStack(alignment: .top) { W95Bevel(.field, fill: .white); W95Bevel(.button).frame(height: 30 + W95.grow).padding(2) }
            })
        case .table, .pane: return AnyView(content.environment(\.onRaised, true).padding(.horizontal, side).padding(2).background { W95Bevel(.field, fill: .white) })
        case .row: return AnyView(content.overlay(alignment: .bottom) { W95.face.frame(height: 1) })
        case .float: return AnyView(content.padding(2).background { W95Bevel(.button) })
        default: return AnyView(content.padding(.horizontal, side).padding(2).background { W95Etched() })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.overlay { if p.selected { W95DottedBox() } })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 6) {
            Text(p.title).lineLimit(1)
            if p.sorted { W95Glyph(p.ascending ? .up : .down).drawn(W95.shadow) }
        }
        .font(W95.font()).foregroundStyle(Color.black).frame(height: 18 + W95.grow))
    }

    @MainActor func button(_ p: ButtonParts) -> AnyView {
        if p.kind == .quiet {
            return AnyView(p.label.font(W95.font()).lineLimit(1).foregroundStyle(p.on ? W95.navy : W95.shadow).underline(p.on).padding(2).overlay { if p.focused { W95DottedBox() } })
        }
        let by: CGFloat = p.pressed ? 1 : 0
        return AnyView(p.label.font(W95.font()).lineLimit(1).modifier(W95Words(on: p.on)).offset(x: by, y: by)
            .padding(.horizontal, p.small ? 8 : 10).frame(minWidth: p.small ? 0 : 75, minHeight: 23 + W95.grow)
            .background { W95Face(down: p.pressed, main: p.kind == .main && p.on) }
            .overlay { if p.focused { W95DottedBox().padding(4) } })
    }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        AnyView(HStack(spacing: 6) {
            W95Tick(on: p.on, some: p.some, enabled: p.enabled)
            if let l = p.label { l.font(W95.font()).modifier(W95Words(on: p.enabled)) }
        }
        .frame(minHeight: 18 + W95.grow))
    }
    /// There were none: a check box that says what is on.
    @MainActor func toggle(_ p: SwitchParts) -> AnyView { check(CheckParts(on: p.on, some: false, enabled: p.enabled, hover: false, label: p.label)) }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        if p.iconOnly {
            return AnyView(HStack(spacing: 0) { ForEach(p.options) { o in W95Tool(icon: o.symbol.flatMap(KitNames.of) ?? "info", on: o.on, help: o.label, run: o.pick) } })
        }
        // pages of one sheet get tabs; a choice in a form gets round buttons
        if p.options.count > 5 || p.options.first?.label == "Vitals" { return AnyView(W95Tabs(options: p.options)) }
        return AnyView(HStack(spacing: 12) {
            ForEach(p.options) { o in
                Button(action: o.pick) { HStack(spacing: 5) { W95Radio(on: o.on); Text(o.label).font(W95.font()).foregroundStyle(Color.black).lineLimit(1).fixedSize() }.frame(minHeight: 18 + W95.grow).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        })
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 11, 1)
            ZStack(alignment: .leading) {
                W95Bevel(.field, fill: .black).frame(height: 4)
                W95Thumb().offset(x: (w * p.value).rounded())
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 5.5) / w) })
        }
        .frame(height: 23).opacity(p.enabled ? 1 : 0.5))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        AnyView(content.padding(.horizontal, 5).frame(minHeight: 21 + W95.grow).background { W95Bevel(.field, fill: .white) })
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(W95Blocks(value: p.value, mark: p.mark)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(W95ReadingRow(r: r)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(W95.font()))
        case .empty:
            return AnyView(VStack(spacing: 9) {
                Text([p.title, p.text].filter { !$0.isEmpty }.joined(separator: " ")).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if let a = p.action { a }
            }
            .font(W95.font()).foregroundStyle(Color.black).padding(18).frame(maxWidth: .infinity, minHeight: 60).background { W95Bevel(.field, fill: .white) })
        case .trouble, .info:
            return AnyView(HStack(alignment: .center, spacing: 12) {
                W95Pix(p.icon.flatMap(KitNames.of) ?? (p.kind == .trouble ? "warning" : "info"), 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.title).font(W95.font(bold: !p.text.isEmpty)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(W95.font()).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(W95.font()).foregroundStyle(Color.black).lineLimit(1)) }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(VStack(spacing: 4) {
            W95Pix(p.icon, 32)
            Text(p.title).font(W95.font()).multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, 2).padding(.vertical, 1)
                .foregroundStyle(p.hover ? Color.white : Color.black).background { if p.hover { W95.navy } }
        }
        .padding(.vertical, 5).frame(maxWidth: .infinity))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(W95Dialog(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 12) {
            Text(p.text)
            if let u = p.undo { Button("Undo", action: u).buttonStyle(W95Press(pad: 10)).frame(height: 20) }
        }
        .font(W95.font()).foregroundStyle(Color.black).padding(.horizontal, 8).frame(minHeight: 26 + W95.grow).background { W95.tip }.overlay { Rectangle().strokeBorder(Color.black, lineWidth: 1) })
    }
}

struct W95Tick: View {
    let on: Bool, some: Bool, enabled: Bool
    var body: some View {
        ZStack {
            W95Bevel(.field, fill: enabled ? .white : W95.face)
            if some { W95Tile(image: W95.dither).padding(2) }
            if on || some { W95Glyph(.tick).drawn(some || !enabled ? W95.shadow : .black) }
        }
        .frame(width: 13, height: 13)
    }
}

/// The chosen tab is taller, wider, and covers the edge of the page under it.
struct W95Tabs: View {
    let options: [ChoiceParts.Option]
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(options) { o in
                Button(action: o.pick) {
                    Text(o.label).font(W95.font()).foregroundStyle(Color.black).lineLimit(1).fixedSize().padding(.horizontal, o.on ? 10 : 8).padding(.bottom, o.on ? 3 : 0)
                        .frame(height: (o.on ? 24 : 20) + W95.grow).background { W95TabFace() }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.horizontal, o.on ? -2 : 0).padding(.bottom, o.on ? -2 : 0).zIndex(o.on ? 1 : 0)
                .accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(.leading, 4).frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) { Color.white.frame(height: 1).offset(y: 1) }
    }
}
private struct W95TabFace: View {
    var body: some View {
        Canvas { g, s in
            func put(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            let w = s.width, h = s.height
            put(W95.face, 1, 2, w - 2, h - 2); put(W95.face, 2, 1, w - 4, 1)
            put(.white, 0, 2, 1, h - 2); put(.white, 1, 1, 1, 1); put(.white, 2, 0, w - 4, 1)
            put(W95.lit, 1, 2, 1, h - 2); put(W95.lit, 2, 1, w - 4, 1)
            put(.black, w - 1, 2, 1, h - 2); put(.black, w - 2, 1, 1, 1); put(W95.shadow, w - 2, 2, 1, h - 2)
        }
    }
}

/// A page's top: its picture, its name, and one line about it.
struct W95Title: View {
    let icon: String, title: String, under: String
    var trailing: AnyView? = nil
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            W95Pix(icon, 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(W95.font(19, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !under.isEmpty { Text(under).font(W95.font()).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
        .foregroundStyle(Color.black)
    }
}

/// A reading as a line of a list: picture, name, blocks, amount, and who's behind it.
struct W95ReadingRow: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    static func icon(_ id: String) -> String { ["processor": "processor", "memory": "memory", "heat": "sensors", "storage": "storage", "battery": "battery"][id] ?? "info" }
    static func now(_ r: Reading) -> String { r.amount + (r.rest.isEmpty ? "" : " " + r.rest) + (r.past.map { ", \($0)" } ?? "") }
    var body: some View {
        HStack(spacing: 6) {
            W95Pix(Self.icon(r.id))
            Text(r.name).frame(width: 70, alignment: .leading)
            W95Blocks(value: r.value, mark: r.mark).frame(width: 134)
            Text(Self.now(r)).lineLimit(1).frame(width: narrow ? 160 : 180, alignment: .leading).padding(.leading, 6)
            Text(r.who).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .font(W95.font()).foregroundStyle(Color.black).frame(height: 21 + W95.grow)
    }
}

/// A question in a window of its own. The page behind isn't dimmed: its title bar turns gray.
struct W95Dialog: View {
    let q: Question
    let close: () -> Void
    private var danger: Bool { q.answers.last?.danger ?? false }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text("Triage").font(W95.font(bold: true)).foregroundStyle(Color.white).padding(.leading, 5)
                Spacer(minLength: 0)
                W95Caption(which: .close, help: q.cancel, run: close).padding(.trailing, 2)
            }
            .frame(height: 18 + W95.grow).background { W95.navy }
            HStack(alignment: .top, spacing: 14) {
                W95Pix(danger ? "warning" : "info", 32)
                VStack(alignment: .leading, spacing: 9) {
                    Text(q.title).font(W95.font(bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if !q.rows.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(q.rows) { r in Text("\(r.name): \(r.amount). \(r.note)").fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                    if !q.text.isEmpty { Text(q.text).fixedSize(horizontal: false, vertical: true) }
                    if !q.list.isEmpty {
                        W95Well { ScrollView { Text(q.list).padding(4).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: min(96, CGFloat(q.list.split(separator: "\n").count) * (13 + W95.grow) + 10)) }
                    }
                }
                Spacer(minLength: 0)
            }
            .font(W95.font()).foregroundStyle(Color.black).padding(.horizontal, 12).padding(.top, 14)
            HStack(spacing: 6) {
                Spacer()
                ForEach(q.answers.indices.reversed(), id: \.self) { i in
                    let main = i == q.answers.count - 1
                    if main && !danger { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                    else { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.normal) }
                }
                if danger { Button(q.cancel, action: close).buttonStyle(.main).keyboardShortcut(.defaultAction).background { Button("", action: close).keyboardShortcut(.cancelAction).buttonStyle(.plain).opacity(0).accessibilityHidden(true) } }
                else { Button(q.cancel, action: close).buttonStyle(.normal).keyboardShortcut(.cancelAction) }
                Spacer()
            }
            .padding(.vertical, 14)
        }
        .padding(4).background { W95Bevel(.window) }.frame(width: 420 + W95.grow * 14)
    }
}
