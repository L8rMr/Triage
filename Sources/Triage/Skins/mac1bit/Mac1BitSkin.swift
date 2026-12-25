import SwiftUI
import AppKit

/// Macintosh, 1984 to 1991: black dots on white paper. Every command is in the menu bar, pages are windows on a patterned desktop, and
/// the pulse is ink on ruled paper. There is no gray, and nothing changes under the pointer.
struct Mac1BitSkin: Skin {
    let id = "mac1bit"

    let palette: Palette = {
        var p = Palette(Kit.of("mac1bit"))
        p.bg = .white; p.side = .white; p.raised = .white
        p.ink = .black; p.ink2 = .black; p.ink3 = .black
        p.rule = .black; p.edge = .black; p.track = .white; p.hover = .white
        p.pick = .black; p.pickInk = .white; p.accent = .black; p.onAccent = .white
        p.good = .black; p.heat = .black; p.strain = .black; p.onStrain = .white
        p.field = .white; p.button = .white; p.buttonInk = .black
        p.shade = .clear; p.windowEdge = .black; p.shadow = .clear; p.ruleRaised = .black; p.trackRaised = .white
        p.series = [.black, .black, .black, .black, .black]
        return p
    }()
    let metrics: Metrics = {
        var m = Metrics(Kit.of("mac1bit"))
        m.row = 26; m.fileRow = 20; m.radius = 0; m.buttonRadius = 0; m.fieldRadius = 0; m.pad = 18; m.top = 12; m.gap = 13; m.boxed = false
        return m
    }()
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var solidPick: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 9, y: 10) }
    var homeParts: [HomePart] { [HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")] }

    /// 12 dots, 16, 32, or 64, and never a size between.
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        if design == .monospaced { return .custom("WardMono12-Regular", fixedSize: 16) }
        let heavy = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        return Bit.face(Bit.dots(size), bold: heavy)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 1; s.snap = 1; s.width = 2; s.dot = 1.5; s.base = 0.68; s.top = 0.13
        switch place {
        case .home: s.speed = 120; s.gap = 22; s.snap = 2
        case .heart: s.speed = 180; s.gap = 30; s.snap = 2; s.top = 0.117
        case .panel: s.speed = 60; s.gap = 12
        case .strip, .chip: s.speed = 40; s.gap = 5; s.dot = 0; s.top = 0.08
        }
        return s
    }

    // MARK: The screen and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(BitShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(BitHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(BitHeart())
        case .apps: return AnyView(BitApps())
        case .hardware: return AnyView(BitHardware())
        case .utilities: return AnyView(BitTools())
        case .files, .place: return AnyView(BitFiles())
        default: return nil
        }
    }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(BitSpace(p: p)) }
    @MainActor func backdrop() -> AnyView { AnyView(Color.white) }
    @MainActor func panel() -> AnyView? {
        AnyView(VStack(spacing: 0) {
            ZStack { BitFill(.light); Text("Vitals").font(Bit.bold).padding(.horizontal, 8).frame(height: 18).background(Color.white) }.frame(height: 18)
            BitLine()
            MenuPanel()
        }
        .frame(width: 340).foregroundStyle(Color.black).background(Color.white))
    }
    @MainActor func panelHead() -> AnyView? { AnyView(BitPanelHead()) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        if p.kicker == nil, (p.note ?? "").isEmpty, p.trailing == nil { return AnyView(EmptyView()) }
        return head2(p)
    }
    @MainActor private func head2(_ p: HeadParts) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                if let i = p.icon { BitPic(name: i, big: true) }
                VStack(alignment: .leading, spacing: 3) {
                    // the window's own title bar has the page's name
                    if p.kicker != nil || p.icon == nil || (p.note ?? "").isEmpty { Text(p.title).font(Bit.bold).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
                    if let n = p.note, !n.isEmpty { Text(n).font(Bit.body).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                if let t = p.trailing { t }
            }
            BitLine().padding(.horizontal, -metrics.pad)
        }
        .foregroundStyle(Color.black))
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 3) {
            Text(text).font(Bit.bold)
            if let note { Text(note).font(Bit.small).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Color.black))
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { BitDots() })
        case .table: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .top) { if p.inset == 0 { BitLine() } })
        case .group, .tile: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .bottom) { BitDots() })
        case .pane, .cell, .need: return AnyView(content.background { BitFrame() })
        case .float: return AnyView(content.background { BitFrame(raised: true) })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        p.selected ? AnyView(content.foregroundStyle(Color.white, Color.white, Color.white).background(Color.black)) : content
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(Text(p.title).font(Bit.small).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Color.black).padding(.bottom, 1).overlay(alignment: .bottom) { if p.sorted { BitLine() } })
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(BitButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView { AnyView(HStack(spacing: 7) { BitBox(on: p.on, some: p.some, enabled: p.enabled); if let l = p.label { l } }.frame(minHeight: 20)) }
    /// There are no switches in this theme: on or off is a box with an X.
    @MainActor func toggle(_ p: SwitchParts) -> AnyView { AnyView(HStack(spacing: 7) { BitBox(on: p.on, enabled: p.enabled); if let l = p.label { l } }.frame(minWidth: 20, minHeight: 20)) }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 5) {
                        if let s = o.symbol, let k = KitNames.of(s) { BitPic(name: k, on: o.on) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(o.on ? Bit.bold : Bit.body).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .foregroundStyle(o.on ? Color.white : Color.black).padding(.horizontal, p.iconOnly ? 2 : 6).frame(maxWidth: .infinity).frame(height: 20).background(o.on ? Color.black : Color.white)
                    .overlay(alignment: .leading) { if o.id != p.options.first?.id { BitSide() } }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1).allowsHitTesting(false)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 12, 1)
            ZStack(alignment: .leading) {
                if p.enabled { BitFill(.light).overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1)).frame(height: 6) } else { BitOff().frame(height: 6) }
                if p.enabled { BitFrame().overlay { Color.black.frame(width: 2, height: 8) }.frame(width: 12, height: 16).offset(x: (w * p.value).rounded()) }
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 6) / w) })
        }
        .frame(height: 18))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(content.font(Bit.body).padding(.horizontal, 6).frame(minHeight: 22).background { BitFrame(n: focused ? 2 : 1) }) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let fill: BitPattern = p.tone == .progress ? .dark : p.tone == .reading ? .medium : .black
        return AnyView(BitAmount(parts: [(fill, p.value)], tall: 12, mark: p.mark))
    }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(BitReading(r: r).padding(.horizontal, -18).overlay(alignment: .bottom) { BitDots() }) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        let icon = p.icon.flatMap { KitNames.of($0) } ?? (p.kind == .trouble ? "warning" : p.kind == .empty ? "folder" : "info")
        if p.kind == .waiting { return AnyView(Text(p.title).font(Bit.body)) }
        if p.kind == .empty {
            return AnyView(VStack(spacing: 8) {
                BitPic(name: icon, big: true); Text(p.title).font(Bit.bold)
                if !p.text.isEmpty { Text(p.text).font(Bit.body).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 6) }
            }
            .multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity))
        }
        return AnyView(HStack(alignment: .center, spacing: 12) {
            BitPic(name: icon, big: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(p.title).font(p.text.isEmpty ? Bit.body : Bit.bold).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(Bit.body).fixedSize(horizontal: false, vertical: true) }
            }
            if let a = p.action { Spacer(minLength: 8); a }
        })
    }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(p.tone == .plain || p.tone == .good ? Bit.body : Bit.bold).lineLimit(1).minimumScaleFactor(0.75)) }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(BitDialog(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 16) { Text(p.text).font(Bit.body); if let u = p.undo { Button("Undo", action: u) } }.padding(.horizontal, 18).frame(minHeight: 40).background { BitFrame(raised: true) })
    }
    @MainActor func place(_ p: PlaceParts) -> AnyView? {
        switch p.kind {
        case .heading: return AnyView(VStack(alignment: .leading, spacing: 0) { if p.name != "Favorites" { BitDots().padding(.horizontal, -8).padding(.vertical, 8) }; Text(p.name).font(Bit.smallBold).padding(.horizontal, 4).padding(.bottom, 4) })
        case .add: return AnyView(Text(p.name.hasPrefix("Add") ? "Add Folder…" : "Connect…").font(Bit.bold).frame(minWidth: 100, minHeight: 20).background { ZStack { BitStepped(steps: [3, 1, 1]).fill(Color.black); BitStepped(steps: [2, 1], inset: 1).fill(Color.white) } }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).contentShape(Rectangle()))
        case .place:
            return AnyView(HStack(spacing: 7) {
                BitPic(name: Self.places[p.name] ?? KitNames.of(p.symbol) ?? "folder", on: p.on)
                Text(p.name).font(Bit.body).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                if let n = p.note, p.name != "This Mac" { Text(n).font(Bit.small).lineLimit(1).minimumScaleFactor(0.7) }
                if let e = p.eject { Button(action: e) { BitPic(name: "up", on: p.on) }.buttonStyle(.plain).iconHelp("Eject") }
            }
            .foregroundStyle(p.on ? Color.white : Color.black).padding(.horizontal, 10).frame(height: 23).background(p.on ? Color.black : Color.white).padding(.horizontal, -8).contentShape(Rectangle()))
        }
    }
    private static let places = ["Desktop": "computer", "Documents": "document", "Downloads": "download", "Pictures": "picture", "Music": "music", "Movies": "video", "Applications": "apps", "This Mac": "storage"]
}

/// The pulse on paper, its word, and the number.
private struct BitPanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        VStack(spacing: 8) {
            BitPulse(bpm: monitor.bpm, place: .panel).frame(height: 80)
            HStack { Text(Beats.word(monitor.bpm)); Spacer(); Text("\(Int(monitor.bpm.rounded())) bpm") }.font(Bit.bold)
            if !needs.list.isEmpty { Text(Needs.sentence(needs.list.count)).font(Bit.body).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 16).contentShape(Rectangle())
    }
}

/// Outside in: one black, one white, two black. A fifth of the desktop stands above it.
private struct BitDialog: View {
    let q: Question
    let close: () -> Void
    var body: some View {
        GeometryReader { g in
            slip.frame(maxWidth: .infinity).padding(.top, g.size.height > 420 ? (g.size.height * 0.2).rounded() : 0)
                .frame(maxHeight: .infinity, alignment: g.size.height > 420 ? .top : .center)
        }
    }
    private var slip: some View {
        HStack(alignment: .top, spacing: 19) {
            BitPic(name: q.answers.last?.danger == true ? "warning" : "appmark", big: true)
            VStack(alignment: .leading, spacing: 0) {
                Text(q.title).font(Bit.bold).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(q.rows) { r in HStack { Text(r.name); Spacer(minLength: 12); Text(r.amount) } }
                }
                .padding(.top, q.rows.isEmpty ? 0 : 11)
                if !q.text.isEmpty { Text(q.text).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 11) }
                if !q.list.isEmpty { ScrollView { Text(q.list).font(Bit.small).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 130).padding(.top, 11) }
                HStack(spacing: 17) {
                    Spacer(minLength: 0)
                    Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                    ForEach(q.answers.indices, id: \.self) { i in
                        // no ring, and no Return, on what can't be undone
                        if i == q.answers.count - 1, !q.answers[i].danger { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                        else { Button(q.answers[i].label, action: q.answers[i].run) }
                    }
                }
                .padding(.top, 25)
            }
        }
        .font(Bit.body).foregroundStyle(Color.black).padding(.horizontal, 23).padding(.top, 20).padding(.bottom, 25).frame(width: 440).fixedSize(horizontal: false, vertical: true)
        .background { ZStack { BitFrame(); Rectangle().strokeBorder(Color.black, lineWidth: 2).padding(2) } }
        .environment(\.bitAsking, true)
    }
}
