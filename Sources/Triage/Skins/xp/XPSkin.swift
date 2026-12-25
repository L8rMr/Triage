import SwiftUI
import AppKit

/// Windows XP, 2001 to 2004: a blue title bar, a task pane that says what you can do here, and a page that asks one question.
struct XPSkin: Skin {
    let id = "xp"
    let metrics: Metrics = {
        var m = Metrics(Kit.of("xp"))
        m.row = 28; m.fileRow = 19; m.pad = 20; m.top = 14; m.gap = 14; m.radius = 0; m.buttonRadius = 3; m.fieldRadius = 0; m.buttonPad = 10; m.boxed = false; m.toolTile = 212
        return m
    }()
    private static let colors: Palette = {
        var p = Palette(Kit.of("xp"))
        p.bg = .white; p.side = XP.face; p.raised = .white; p.ink = .black; p.ink2 = XP.ink2; p.ink3 = XP.off
        p.rule = XP.c(0xE2DFD0); p.ruleRaised = XP.c(0xE2DFD0); p.edge = XP.faceLow; p.track = XP.c(0xDDDACB); p.trackRaised = p.track; p.hover = XP.picked
        p.pick = XP.soft; p.pickInk = .black; p.accent = XP.link; p.onAccent = .white
        p.good = XP.c(0x1F7A1C); p.heat = XP.c(0x9A5B00); p.strain = XP.c(0xB3260B); p.onStrain = .white; p.shade = .clear; p.windowEdge = XP.c(0x808080)
        p.series = [XP.c(0x5C8FEA), XP.c(0xF6A21E), XP.c(0x4FB34F), XP.c(0x8A6FC9), XP.c(0xD9542B)]
        return p
    }()
    var palette: Palette { Self.colors }
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var showsPlaces: Bool { true }
    var homeParts: [HomePart] {
        [HomePart(id: "tasks", title: "Pick a task"), HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")]
    }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        if design == .monospaced { return .system(size: (size < 13 ? 11 : 12) * Face.scale, weight: weight, design: .monospaced) }
        if size >= 24 { return XP.big() }
        let heavy = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        return XP.font(size < 13 ? 11 : size < 17 ? 12 : 15, bold: heavy)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.width = 1.6; s.old = 0.62; s.base = 0.68; s.top = 0.18; s.gap = 20
        switch place {
        case .home: s.speed = 104; s.dot = 1.4
        case .heart: s.speed = 127; s.dot = 1.75
        case .panel: s.speed = 80; s.dot = 1.3
        default: s.speed = 60; s.dot = 1; s.gap = 11; s.top = 0.16
        }
        return s
    }

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(XPShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(XPHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(XPHeartPage())
        case .files, .place: return AnyView(XPFilesPage())
        case .apps: return AnyView(XPAppsPage())
        default: return nil
        }
    }
    @MainActor func backdrop() -> AnyView { AnyView(Color.white) }

    // MARK: Pieces

    @MainActor func panelHead() -> AnyView? { AnyView(XPPanelHead()) }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(XPDisk(p: p)) }
    @MainActor func picked(_ name: AnyView, _ on: Bool) -> AnyView {
        AnyView(name.foregroundStyle(on ? Color.white : Color.black).padding(.horizontal, 2).padding(.vertical, 1).background { if on { XP.select; XPDots() } })
    }
    @MainActor func head(_ p: HeadParts) -> AnyView { AnyView(XPTitle(name: p.kicker, title: p.title == "Tools" ? "Pick a tool" : p.title, note: p.title == "Tools" ? "Every tool tells you what it will do before it does it." : p.note ?? "", trailing: p.trailing)) }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 4) {
            XPHead(text)
            if let note { Text(note).font(XP.font()).foregroundStyle(XP.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .table: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .top) { XP.rowLine.frame(height: 1) })
        case .pane: return AnyView(content.padding(1).background { Color.white }.overlay { Rectangle().strokeBorder(XP.field, lineWidth: 1) })
        case .row: return AnyView(content.overlay(alignment: .bottom) { XP.rowLine.frame(height: 1) })
        case .group, .tile: return AnyView(content.padding(.horizontal, -p.inset))
        case .cell: return AnyView(content.background { XP.side }.overlay { Rectangle().strokeBorder(XP.faceLine, lineWidth: 1) })
        case .need: return AnyView(content.background { XP.note }.overlay { Rectangle().strokeBorder(XP.noteEdge, lineWidth: 1) })
        case .float: return AnyView(content.background { XP.face }.overlay { Rectangle().strokeBorder(XP.faceLow, lineWidth: 1) })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background { p.selected ? XP.soft : p.hover ? XP.picked : .clear }.overlay { if p.selected { Rectangle().strokeBorder(XP.select, lineWidth: 1) } })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 6) {
            Text(p.title).lineLimit(1)
            if p.sorted { XPSortArrow(up: p.ascending) }
        }
        .font(XP.font(bold: p.sorted)).foregroundStyle(Color.black))
    }

    @MainActor func button(_ p: ButtonParts) -> AnyView {
        if p.kind == .quiet {
            return AnyView(p.label.font(XP.font()).lineLimit(1).foregroundStyle(p.on ? XP.link : XP.off).underline(p.hover || p.focused).padding(2))
        }
        return AnyView(p.label.font(XP.font()).lineLimit(1).foregroundStyle(p.on ? Color.black : XP.off)
            .padding(.horizontal, p.small ? 8 : 10).frame(minWidth: p.small ? 0 : 75, minHeight: (p.small ? 21 : 23) + XP.grow)
            .background { XPFace(main: p.kind == .main || p.focused, down: p.pressed, hover: p.hover, enabled: p.on) }
            .overlay { if p.focused { XPDots().padding(3) } })
    }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        AnyView(HStack(spacing: 6) {
            ZStack {
                if p.enabled { Rectangle().fill(XP.well) } else { Rectangle().fill(XP.offFill) }
                if p.hover, p.enabled { Rectangle().strokeBorder(XP.c(0xF9CB73), lineWidth: 2).padding(1) }
                Rectangle().strokeBorder(p.enabled ? XP.tickEdge : XP.c(0xB9B6A4), lineWidth: 1)
                if p.some { XP.c(0x33B033).padding(3) }
                else if p.on { CheckMark().stroke(p.enabled ? XP.c(0x1C9A1C) : XP.offEdge, lineWidth: 2.1).padding(3) }
            }
            .frame(width: 13, height: 13)
            if let l = p.label { l.font(XP.font()).foregroundStyle(p.enabled ? Color.black : XP.off) }
        }
        .frame(minHeight: 20 + XP.grow))
    }
    /// XP had no switches: a check box beside what's on.
    @MainActor func toggle(_ p: SwitchParts) -> AnyView { check(CheckParts(on: p.on, some: false, enabled: p.enabled, hover: false, label: p.label)) }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        if p.iconOnly {
            return AnyView(HStack(spacing: 2) { ForEach(p.options) { o in XPTool(icon: o.symbol.flatMap(KitNames.of) ?? "info", words: "", size: 16, on: o.on, help: o.label, run: o.pick) } })
        }
        if p.options.first?.label == "Vitals" { return AnyView(XPTabs(options: p.options)) }
        return AnyView(HStack(spacing: 14) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle().fill(XP.well); Circle().strokeBorder(XP.tickEdge, lineWidth: 1)
                            if o.on { Circle().fill(XP.dotGreen).frame(width: 6, height: 6) }
                        }
                        .frame(width: 13, height: 13)
                        Text(o.label).font(XP.font()).foregroundStyle(Color.black).lineLimit(1).fixedSize()
                    }
                    .frame(minHeight: 20 + XP.grow).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        })
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 11, 1)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(XP.c(0xF0F0EA)).overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(XP.c(0x9D9C99), lineWidth: 1) }.frame(height: 4)
                XPKnob().offset(x: w * p.value)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 5.5) / w) })
        }
        .frame(height: 23).opacity(p.enabled ? 1 : 0.5))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        AnyView(content.padding(.horizontal, 5).frame(minHeight: 21 + XP.grow).background { Color.white }.overlay { Rectangle().strokeBorder(focused ? XP.select : XP.field, lineWidth: 1) })
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(XPBlocks(value: p.value, mark: p.mark, hot: p.tone == .heat || p.tone == .strain)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(XPReadingRow(r: r)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(XP.font(12)).foregroundStyle(XP.ink2))
        case .empty:
            return AnyView(VStack(spacing: 6) {
                XPPix(p.icon.flatMap(KitNames.of) ?? "ok", 32)
                Text(p.title).font(XP.font(12, bold: true)).multilineTextAlignment(.center)
                if !p.text.isEmpty { Text(p.text).font(XP.font()).multilineTextAlignment(.center) }
                if let a = p.action { a.padding(.top, 6) }
            }
            .foregroundStyle(Color.black).fixedSize(horizontal: false, vertical: true).padding(20).frame(maxWidth: .infinity))
        case .trouble, .info:
            return AnyView(HStack(alignment: .center, spacing: 12) {
                XPPix(p.icon.flatMap(KitNames.of) ?? (p.kind == .trouble ? "warning" : "info"), 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(XP.font(12, bold: !p.text.isEmpty)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(XP.font()).fixedSize(horizontal: false, vertical: true) }
                }
                .foregroundStyle(Color.black)
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(XP.font()).foregroundStyle(XP.ink2).lineLimit(1)) }
    @MainActor func tile(_ p: TileParts) -> AnyView { AnyView(XPTile(icon: p.icon, title: p.title, text: p.text, hover: p.hover)) }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(XPDialog(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        let r = RoundedRectangle(cornerRadius: 7)
        return AnyView(HStack(spacing: 14) {
            XPPix("info"); Text(p.text)
            if let u = p.undo { XPLink("Undo", run: u) }
        }
        .font(XP.font()).foregroundStyle(Color.black).padding(.horizontal, 12).frame(minHeight: 30 + XP.grow).background(XP.note, in: r).overlay { r.strokeBorder(Color.black, lineWidth: 1) })
    }
}
extension XP { static let soft = c(0xC1D2EE) }

struct XPSortArrow: View {
    let up: Bool
    var body: some View { Path { p in p.move(to: CGPoint(x: 0, y: up ? 4 : 0)); p.addLine(to: CGPoint(x: 8, y: up ? 4 : 0)); p.addLine(to: CGPoint(x: 4, y: up ? 0 : 4)); p.closeSubpath() }.fill(XP.faceLow).frame(width: 8, height: 4).accessibilityHidden(true) }
}
private struct XPKnob: View {
    var body: some View {
        Canvas { g, s in
            let b = s.height * 0.72
            var p = Path()
            p.addLines([CGPoint(x: 0.5, y: 0.5), CGPoint(x: s.width - 0.5, y: 0.5), CGPoint(x: s.width - 0.5, y: b), CGPoint(x: s.width / 2, y: s.height - 0.5), CGPoint(x: 0.5, y: b)]); p.closeSubpath()
            g.fill(p, with: .color(XP.c(0xF6F5EF))); g.stroke(p, with: .color(XP.c(0x778892)), lineWidth: 1)
            let green = GraphicsContext.Shading.color(XP.c(0x3DB546))
            g.fill(Path(CGRect(x: 1, y: 1, width: s.width - 2, height: 2)), with: green)
            var v = Path(); v.addLines([CGPoint(x: 1.5, y: b - 0.5), CGPoint(x: s.width / 2, y: s.height - 2), CGPoint(x: s.width - 1.5, y: b - 0.5)])
            g.stroke(v, with: green, lineWidth: 2)
        }
        .frame(width: 11, height: 21)
    }
}
struct XPTabs: View {
    let options: [ChoiceParts.Option]
    var body: some View {
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(options) { o in
                let r = UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                Button(action: o.pick) {
                    Text(o.label).font(XP.font()).foregroundStyle(Color.black).lineLimit(1).fixedSize().padding(.horizontal, 10).frame(height: (o.on ? 23 : 20) + XP.grow)
                        .background { if o.on { r.fill(XP.c(0xFCFCFE)) } else { r.fill(XP.tab) } }
                        .overlay { r.strokeBorder(XP.tabEdge, lineWidth: 1) }
                        .overlay(alignment: .top) { if o.on { XP.orange.frame(height: 3).clipShape(r) } }
                        .overlay(alignment: .bottom) { if o.on { Color.white.frame(height: 1).padding(.horizontal, 1) } }
                }
                .buttonStyle(.plain).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(.leading, 2).frame(maxWidth: .infinity, alignment: .leading).background(alignment: .bottom) { XP.tabEdge.frame(height: 1) }
    }
}

/// Bold blue name, one gray line, and a picture that says which.
struct XPTile: View {
    let icon: String, title: String, text: String
    var hover = false
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            XPPix(icon, 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(XP.font(12, bold: true)).foregroundStyle(XP.link).underline(hover).lineLimit(1).minimumScaleFactor(0.85)
                Text(text).font(XP.font()).foregroundStyle(XP.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5).contentShape(Rectangle())
    }
}

struct XPReadingRow: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    static func icon(_ id: String) -> String { ["processor": "processor", "memory": "memory", "heat": "sensors", "storage": "storage", "battery": "battery"][id] ?? "info" }
    private var now: String {
        let rest = r.rest.isEmpty ? "" : " " + r.rest, past = r.past.map { ", " + $0 } ?? ""
        return r.amount + rest + past + "."
    }
    /// Where a reading leads, in words.
    static func way(_ id: String) -> String { ["processor": "See apps", "memory": "See apps", "heat": "See temperatures", "storage": "See the disk", "battery": "See battery"][id] ?? "See more" }
    var body: some View {
        HStack(spacing: 10) {
            XPPix(Self.icon(r.id), 32)
            Text(r.name).font(XP.font(12, bold: true)).frame(width: 82, alignment: .leading)
            XPBlocks(value: r.value, mark: r.mark, hot: r.past != nil).frame(width: narrow ? 110 : 152)
            xpBold(now, r.who.isEmpty ? "" : r.who + ".").lineLimit(2).padding(.leading, 6)
            Spacer(minLength: 6)
            Text(Self.way(r.id)).font(XP.font()).foregroundStyle(XP.link).underline(hover).lineLimit(1).fixedSize()
        }
        .foregroundStyle(Color.black).padding(.horizontal, 6).frame(minHeight: 42 + XP.grow).background { hover ? XP.picked : .clear }
        .overlay(alignment: .bottom) { XP.rowLine.frame(height: 1) }.onHover { hover = $0 }
    }
}

/// A question in a blue-edged window of its own. The page behind doesn't dim: its title bar goes pale.
struct XPDialog: View {
    let q: Question
    let close: () -> Void
    private var danger: Bool { q.answers.last?.danger ?? false }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Triage").font(XP.caption).foregroundStyle(Color.white).shadow(color: XP.c(0x0A1F83), radius: 0, x: 1, y: 1)
                Spacer()
                XPCaption(which: .close, help: q.cancel, run: close)
            }
            .padding(.leading, 8).padding(.trailing, 5).frame(height: 28)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 14) {
                    XPPix(danger ? "warning" : "help", 32)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(q.title).font(XP.font(12, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        ForEach(q.rows) { r in
                            VStack(alignment: .leading, spacing: 1) {
                                HStack { Text(r.name); Spacer(minLength: 12); Text(r.amount).font(XP.font(bold: true)) }
                                if !r.note.isEmpty { Text(r.note).foregroundStyle(XP.ink2).fixedSize(horizontal: false, vertical: true) }
                            }
                        }
                        if !q.text.isEmpty { Text(q.text).font(XP.font(12)).fixedSize(horizontal: false, vertical: true) }
                        if !q.list.isEmpty {
                            ScrollView { Text(q.list).padding(5).frame(maxWidth: .infinity, alignment: .leading) }
                                .frame(height: min(96, CGFloat(q.list.split(separator: "\n").count) * (15 + XP.grow) + 12)).background { Color.white }.overlay { Rectangle().strokeBorder(XP.field, lineWidth: 1) }
                        }
                    }
                }
                HStack(spacing: 6) {
                    Spacer()
                    ForEach(q.answers.indices.reversed(), id: \.self) { i in
                        if i == q.answers.count - 1 && !danger { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                        else { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.normal) }
                    }
                    if danger { Button(q.cancel, action: close).buttonStyle(.main).keyboardShortcut(.defaultAction).background { Button("", action: close).keyboardShortcut(.cancelAction).buttonStyle(.plain).opacity(0).accessibilityHidden(true) } }
                    else { Button(q.cancel, action: close).buttonStyle(.normal).keyboardShortcut(.cancelAction) }
                }
                .padding(.top, 18)
            }
            .font(XP.font()).foregroundStyle(Color.black).padding(14).background { XP.face }.padding(.horizontal, 3).padding(.bottom, 3)
        }
        .background(alignment: .top) { ZStack(alignment: .top) { XP.c(0x0C4FD8); XP.bar.frame(height: 28) } }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)).frame(width: 440 + XP.grow * 12)
    }
}
