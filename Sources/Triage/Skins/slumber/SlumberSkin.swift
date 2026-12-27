import SwiftUI
import AppKit

/// Slumber Party: a glittery vanity case from 1998, opened on the carpet. A mirror with bulbs for the pulse, lip gloss for every reading, a pan
/// of color for every page, and the computer's name in beads.
struct SlumberSkin: Skin {
    let id = "slumber"

    private static let colors: Palette = {
        var p = Palette(Sl.kit)
        p.edge = Sl.edge; p.ink3 = Sl.dim; p.track = Sl.bar; p.trackRaised = Sl.bar; p.hover = Sl.hover; p.rule = Sl.line; p.ruleRaised = Sl.hair
        p.onStrain = Color(light: "#FFFFFF", dark: "#2B0A20"); p.windowEdge = Color(light: "#D9559B", dark: "#A8487F"); p.shadow = Sl.night.opacity(0.4)
        p.shade = .clear        // the question dims the case by itself, inside its round corners
        p.series = [Color(light: "#8453D1", dark: "#B79BF0"), Color(light: "#EE6C1B", dark: "#FFB27A"), Color(light: "#1497A6", dark: "#6FD6E0"), Color(light: "#D3127B", dark: "#FF86C1"), Color(light: "#6B9212", dark: "#CBEA6B")]
        return p
    }()
    private static let sharp: Palette = { var p = colors; p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.edge; p.ruleRaised = p.edge; return p }()
    var palette: Palette { ThemeStore.shared.contrast ? Self.sharp : Self.colors }

    private static var sized: (k: CGFloat, m: Metrics)?
    var metrics: Metrics {
        let k = Sl.grow
        if let s = Self.sized, s.k == k { return s.m }
        var m = Metrics(Sl.kit)
        m.row = 51; m.fileRow = 42; m.buttonRadius = 18; m.fieldRadius = 18; m.buttonPad = 18; m.pad = 26; m.top = 13; m.gap = 14; m.appRow = 52; m.groupRow = 62; m.toolTile = 184 * k
        m.wholeRows = true; m.iconScale = 1.3; m.fileDate = 76 * k; m.fileSize = 62 * k; m.fileKind = 90 * k; m.snugPanes = true; m.snugDates = false; m.preview = 138; m.panelName = 74 * k; m.factBox = 270 * k
        Self.sized = (k: k, m: m)
        return m
    }
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 26, y: 38) }
    var ownShape: Bool { ThemeStore.shared.chromeOn }
    var leastScale: CGFloat { 0.85 }
    var homeParts: [HomePart] { [HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")] }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let bold = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight), w = bold ? 8 : weight == .medium ? 7 : 6
        if design == .monospaced { return .system(size: max(size, 12) * Face.scale, weight: weight, design: .monospaced) }
        switch size {
        case ..<12: return Sl.font(12, w)
        case 12: return Sl.font(13, w)
        case 13, 14: return Sl.font(14, w)
        case 15: return Sl.font(15, w)
        case 16..<18: return bold ? Sl.round(17) : Sl.font(16, w)
        case 18..<24: return bold ? Sl.round(21) : Sl.font(size, w)
        default: return Sl.round(size)
        }
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 0.35; s.dot = 1.35; s.base = 0.74; s.top = 0.08
        switch place {
        case .home: s.width = 2.6; s.speed = 150; s.gap = 26; s.glow = 4
        case .heart: s.width = 3; s.speed = 165; s.gap = 26; s.glow = 4
        case .panel: s.width = 2.2; s.speed = 100; s.gap = 18; s.glow = 2
        case .strip, .chip: s.width = 2; s.speed = 90; s.gap = 16; s.glow = 2
        }
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(SlShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(SlHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(SlHeart())
        case .apps: return AnyView(SlApps())
        case .utilities: return AnyView(SlTools())
        case .files, .place: return AnyView(FilesGate { SlFiles() })
        default: return nil
        }
    }
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView? { AnyView(SlSpace(p: p)) }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { AnyView(SlSettings(p: p)) }
    @MainActor func choices() -> AnyView? { AnyView(SlChoices()) }
    @MainActor func panelHead() -> AnyView? { AnyView(SlPanelHead()) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        // a page in the tray is lit there; a tool says its name over what it found, with its own pan
        let known = p.kicker.map { k in Nav.all.contains { $0.title == k } } ?? true
        let under = (p.note ?? "").isEmpty ? nil : Text(p.note ?? "")
        let group = p.icon.flatMap { i in ToolGroup.all.first { $0.items.contains { $0.icon == i } } }
        let pan = p.icon.map { (icon: $0, color: Sl.pan(group: group?.title ?? "")) }
        return AnyView(SlHead(title: p.title, under: under, over: known ? nil : p.kicker, pan: pan) { if let t = p.trailing { t } })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            SlHeading(text)
            if let note { Text(note).font(Sl.font(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { SlHair() })
        case .need: return AnyView(content.background { SlPlate(radius: 18, fill: Sl.needs, edge: Sl.needsEdge, width: 2) })
        case .float: return AnyView(content.environment(\.onRaised, true).background { SlPlate(edge: Sl.softEdge).shadow(color: palette.shadow, radius: 16, y: 6) })
        case .cell: return AnyView(content.slPlate(16))
        case .table: return AnyView(content.padding(.horizontal, p.inset == 0 ? 10 : 0).padding(.vertical, p.inset == 0 ? 4 : 0).slPlate())
        case .group: return AnyView(SlGroup(content: content))
        default: return AnyView(content.slPlate())
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background { SlPick(on: p.selected, hover: p.hover) }.overlay(alignment: .bottom) { if !p.selected { SlHair() } })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 4) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.75)
            if p.sorted { SlArrow().fill(Sl.title).frame(width: 9, height: 6).rotationEffect(.degrees(p.ascending ? 180 : 0)) }
        }
        .font(Sl.font(13, 8)).foregroundStyle(Sl.title))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(SlButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 8, style: .circular)
        return AnyView(HStack(spacing: 10) {
            ZStack {
                if p.on || p.some {
                    SlFill(shape: shape, on: p.enabled)
                    if p.some { Capsule().fill(Theme.onButton).frame(width: 11, height: 3) }
                    else { CheckMark().stroke(Theme.onButton, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)).padding(5.5) }
                } else { shape.fill(p.hover ? Sl.hover : Sl.white); shape.strokeBorder(p.enabled ? Sl.edge : Sl.line, lineWidth: 2) }
            }
            .frame(width: 22, height: 22)
            if let l = p.label { l }
        }
        .frame(minHeight: 26))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 42 : 52, h: CGFloat = p.small ? 24 : 30
        return AnyView(HStack(spacing: 10) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                if p.on { SlFill(shape: Capsule(style: .circular), on: p.enabled) } else { Capsule(style: .circular).fill(Sl.off); SlSunk(shape: Capsule(style: .circular), strength: 0.8) }
                Capsule(style: .circular).strokeBorder(Color(light: "#C98AAC", dark: "#A8487F"), lineWidth: 1.5).padding(-1)
                SlKnob(side: h - 6).padding(3)
            }
            .frame(width: w, height: h).opacity(p.enabled ? 1 : 0.6)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: false, size: 19) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Sl.font(14, 8)).lineLimit(1).minimumScaleFactor(0.65) }
                    }
                    .foregroundStyle(o.on ? Theme.accent : Sl.ink).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 30.d)
                    .background { if o.on { Capsule(style: .circular).fill(Sl.white); Capsule(style: .circular).strokeBorder(Theme.accent, lineWidth: 2).padding(-1) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(3).background { Capsule(style: .circular).fill(Sl.trough); SlSunk(shape: Capsule(style: .circular), strength: 0.8) })
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        let knob: CGFloat = p.small ? 20 : 26, tall: CGFloat = p.small ? 12 : 16
        return AnyView(GeometryReader { g in
            let w = max(g.size.width - knob, 1), x = w * CGFloat(p.value)
            ZStack(alignment: .leading) {
                SlTube(value: Double((x + knob / 2) / max(g.size.width, 1)), tall: tall, cap: false).offset(y: 1.5)
                SlKnob(side: knob).offset(x: x)
            }
            .frame(maxHeight: .infinity).opacity(p.enabled ? 1 : 0.55).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(Double(($0.location.x - knob / 2) / w)) })
        }
        .frame(height: knob + 4))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(SlField(content: content, focused: focused)) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let ink = p.id.map { Sl.gloss($0) } ?? Sl.gloss(p.tone == .heat ? "heat" : p.tone == .strain ? "processor" : "storage")
        return AnyView(SlTube(value: p.value, mark: p.mark, ink: ink, tall: 16, moving: p.tone == .progress))
    }
    @MainActor func reading(_ r: Reading) -> AnyView {
        let last = SystemMonitor.shared.snap.battery == nil ? "storage" : "battery"
        return AnyView(SlReading(r: r).padding(.horizontal, -4).overlay(alignment: .bottom) { if r.id != last { SlHair().padding(.horizontal, -8) } })
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        let c: Color = p.tone == .good ? palette.good : p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : palette.ink2
        return AnyView(Text(p.text).font(Sl.font(13, p.tone == .plain ? 6 : 8)).foregroundStyle(c).lineLimit(1))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(Sl.font(14)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(alignment: .leading, spacing: 6) {
                if let i = p.icon { SlPan(icon: KitNames.of(i) ?? "info", symbol: i, color: Sl.pan("pinned"), side: 50).padding(6).padding(.bottom, 4) }
                Text(p.title).font(Sl.round(17)).foregroundStyle(Sl.title).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(Sl.font(14)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 8) }
            }
            .padding(.vertical, 22).frame(maxWidth: .infinity, alignment: .leading))
        case .trouble, .info: return AnyView(SlSaid(p: p))
        }
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        let group = ToolGroup.all.first { $0.items.contains { $0.icon == p.icon } }
        return AnyView(SlTile(title: p.title, icon: p.icon, symbol: p.symbol, color: Sl.pan(group: group?.title ?? ""), hover: p.hover))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(SlQuestion(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            SlPan(icon: p.text.contains("Trash") ? "trash" : p.text.contains("quit") || p.text.contains("Quit") ? "apps" : "check", symbol: "checkmark", color: Sl.pan("makeRoom"), side: 28)
            Text(p.text).font(Sl.font(14, 7)).foregroundStyle(Sl.ink).fixedSize(horizontal: false, vertical: true)
            if let u = p.undo { Button("Undo", action: u).buttonStyle(.main).controlSize(.small) }
        }
        .padding(.leading, 12).padding(.trailing, p.undo == nil ? 20 : 9).padding(.vertical, 7).frame(minHeight: 48)
        .background { Capsule(style: .circular).fill(Sl.white).shadow(color: palette.shadow, radius: 12, y: 5); Capsule(style: .circular).strokeBorder(Sl.softEdge, lineWidth: 1.5) })
    }
    @MainActor func fileIcon(_ kind: String, size: CGFloat) -> AnyView? { AnyView(Icon(kit: kind, "doc", size: size + 3).foregroundStyle(Theme.accent)) }
    /// The folders beside a phone's files.
    @MainActor func place(_ p: PlaceParts) -> AnyView? {
        guard !p.inline else { return nil }
        switch p.kind {
        case .heading: return AnyView(Text(p.name).font(Sl.font(13, 8)).foregroundStyle(Sl.title).padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading))
        case .place: return AnyView(SlPlace(f: PlaceFace(name: p.name, symbol: p.symbol, note: p.note, on: p.on, hover: false, eject: p.eject)))
        case .add:
            return AnyView(HStack(spacing: 8) { Icon("plus", size: 16); Text(p.name).font(Sl.font(13, 8)).lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 0) }
                .foregroundStyle(Theme.accent).padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 34)
                .background { RoundedRectangle(cornerRadius: 17, style: .circular).fill(Sl.white); RoundedRectangle(cornerRadius: 17, style: .circular).strokeBorder(Sl.softEdge, lineWidth: 1.5) }.contentShape(Rectangle()))
        }
    }
}

// MARK: - How they're drawn

private struct SlRoomKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    /// Room over a card's first heading, on Settings.
    var slRoom: CGFloat { get { self[SlRoomKey.self] } set { self[SlRoomKey.self] = newValue } }
}
private struct SlGroup: View {
    let content: AnyView
    @Environment(\.slRoom) private var room
    var body: some View { content.padding(.top, room).padding(.bottom, room / 2).slPlate() }
}
/// A line of explanation, or on yellow when something's wrong. Inside a card it keeps clear of the card's sides.
private struct SlSaid: View {
    let p: NoteParts
    @Environment(\.onRaised) private var raised
    var body: some View {
        let loud = p.kind == .trouble, c = Skins.current.palette
        HStack(alignment: .top, spacing: 12) {
            Icon(p.icon ?? (loud ? "exclamationmark.triangle" : "info.circle"), size: 22).foregroundStyle(loud ? c.heat : Theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).font(Sl.font(14, p.text.isEmpty && !loud ? 6 : 8)).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(Sl.font(13)).foregroundStyle(c.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            if let a = p.action { Spacer(minLength: 8); a }
        }
        .padding(loud ? 14 : 0).padding(.horizontal, !loud && raised ? 12 : 0).padding(.vertical, !loud && raised ? 6 : 0)
        .background { if loud { SlPlate(radius: 18, fill: Sl.needs, edge: Sl.needsEdge, width: 2) } }
    }
}

private struct SlArrow: Shape {
    func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)); p.closeSubpath() } }
}

/// The main color with its fall of light, or whatever color was picked for buttons.
struct SlFill<S: Shape>: View {
    let shape: S
    var on = true
    private var tones: [Gradient.Stop] {
        guard ThemeStore.shared.ownButtons else { return [.init(color: Theme.button, location: 0), .init(color: Theme.button, location: 1)] }
        return [.init(color: Sl.main[0], location: 0), .init(color: Sl.main[1], location: 0.55), .init(color: Sl.main[2], location: 1)]
    }
    var body: some View { if on { shape.fill(LinearGradient(stops: tones, startPoint: .top, endPoint: .bottom)) } else { shape.fill(Sl.softEdge) } }
}
private struct SlKnob: View {
    let side: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(Sl.night.opacity(0.35)).offset(y: 1.5)
            Circle().fill(LinearGradient(colors: [.white, Color(kit: "#D3D9E2")], startPoint: .top, endPoint: .bottom))
            Circle().fill(RadialGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.3), .init(color: .white.opacity(0), location: 1)], center: UnitPoint(x: 0.36, y: 0.28), startRadius: 0, endRadius: side * 0.4))
            Circle().strokeBorder(Sl.silverEdge.opacity(0.7), lineWidth: 0.75)
        }
        .frame(width: side, height: side)
    }
}

/// The main one is a raspberry pill with a shine and a dark lower edge that goes down when it's pressed. The rest are white to pink.
private struct SlButton: View {
    let p: ButtonParts
    var body: some View {
        if p.kind == .quiet {
            p.label.font(Sl.font(p.small ? 13 : 14, 8)).lineLimit(1).foregroundStyle(p.on ? Theme.accent : Sl.dim.opacity(0.7)).underline(p.hover && p.on || p.focused)
        } else {
            let main = p.kind == .main || p.kind == .danger, down = p.pressed && p.on, tall: CGFloat = p.small ? 32 : p.large ? 42 : 36
            p.label.font(Sl.font(p.large ? 15 : p.small ? 13.5 : 14, 8)).lineLimit(1)
                .foregroundStyle(!p.on ? Sl.dim.opacity(0.75) : main ? Theme.onButton : ThemeStore.shared.ownButtons ? Sl.rasp : Theme.button)
                .padding(.horizontal, p.small ? 13 : p.large ? 24 : 18).frame(minHeight: tall.d)
                .background { face(main, down) }
                .offset(y: down ? (main ? 2 : 1) : 0)
                .overlay { if p.focused { Capsule(style: .circular).strokeBorder(Sl.deep, lineWidth: 2).padding(-5) } }
        }
    }
    @ViewBuilder private func face(_ main: Bool, _ down: Bool) -> some View {
        let pill = Capsule(style: .circular)
        if !p.on { ZStack { pill.fill(Sl.off); pill.strokeBorder(Sl.line, lineWidth: 1.5) } }
        else if main {
            ZStack {
                if !down { pill.fill(Sl.night.opacity(0.22)).offset(y: 4); pill.fill(Sl.plum).offset(y: 2) }
                SlFill(shape: pill)
                pill.fill(LinearGradient(stops: [.init(color: Sl.plum.opacity(0), location: 0.66), .init(color: Sl.plum.opacity(0.4), location: 1)], startPoint: .top, endPoint: .bottom))
                pill.strokeBorder(LinearGradient(colors: [Color(kit: "#FFB9DB").opacity(0.9), Color(kit: "#FFB9DB").opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45)), lineWidth: 1.5)
                if p.hover && !down { pill.fill(Color.white.opacity(0.1)) }
            }
        } else {
            ZStack {
                if !down { pill.fill(Sl.night.opacity(0.10)).offset(y: 2.5) }
                pill.fill(LinearGradient(colors: down ? [Sl.pick, Sl.pick] : Sl.soft, startPoint: .top, endPoint: .bottom))
                pill.fill(LinearGradient(stops: [.init(color: Color(kit: "#FF9CCB").opacity(0), location: 0.72), .init(color: Color(kit: "#FF9CCB").opacity(0.42), location: 1)], startPoint: .top, endPoint: .bottom))
                if p.hover && !down { pill.fill(Sl.pick.opacity(0.5)) }
                pill.strokeBorder(Sl.softEdge, lineWidth: 1.5)
            }
        }
    }
}

private struct SlField: View {
    let content: AnyView, focused: Bool
    @Environment(\.slBar) private var bar
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .circular)
        content.padding(.horizontal, 14).frame(minHeight: bar ? 36 : 36.d)
            .background {
                ZStack {
                    shape.fill(Sl.field); SlSunk(shape: shape, strength: 0.7)
                    if bar { shape.strokeBorder(focused ? Sl.deep : Color(light: "#B51468", dark: "#22051A"), lineWidth: focused ? 3 : 2).padding(-1) }
                    else { shape.strokeBorder(focused ? Theme.accent : Sl.edge, lineWidth: focused ? 2.5 : 1.5) }
                }
            }
    }
}

/// A question is a small case of its own, over a plum shade that keeps to the big one's corners.
private struct SlQuestion: View {
    let q: Question, close: () -> Void
    @ObservedObject private var look = SlLook.shared
    var body: some View {
        GeometryReader { g in
            let window = g.size.width >= 880 && g.size.height >= 560
            ZStack {
                RoundedRectangle(cornerRadius: window && !Sl.whole(g.size) ? 44 : 0, style: .circular).fill(Sl.shade)
                small
            }
        }
        .ignoresSafeArea(edges: .top)
    }
    private var icon: String {
        let t = q.title.lowercased(), by: [(String, String)] = [("free up", "space"), ("quit", "apps"), ("space", "space"), ("move", "space"), ("clear", "space"), ("trash", "trash"), ("delete", "trash"), ("reset", "settings")]
        return by.first { t.contains($0.0) }?.1 ?? "help"
    }
    private var small: some View {
        let c = SlCaseInk.of(look.color), out = RoundedRectangle(cornerRadius: 28, style: .circular)
        return HStack(alignment: .top, spacing: 18) {
            SlPan(icon: icon, symbol: "questionmark", color: Sl.pan("makeRoom"), side: 54).padding(.leading, 3).padding(.top, 3)
            VStack(alignment: .leading, spacing: 0) {
                Text(q.title).font(Sl.round(21)).foregroundStyle(Sl.title).fixedSize(horizontal: false, vertical: true).padding(.top, 2).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                ForEach(q.rows) { r in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Text(r.name); Spacer(minLength: 8); Text(r.amount) }.font(Sl.font(14, 8))
                        if !r.note.isEmpty { Text(r.note).font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.vertical, 6)
                }
                if !q.rows.isEmpty { SlDots().padding(.vertical, 6) }
                if !q.text.isEmpty { Text(q.text).font(Sl.font(14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
                if !q.list.isEmpty { ScrollView { Text(q.list).font(Sl.font(13)).foregroundStyle(Sl.dim).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 110).padding(.top, 10) }
                HStack(spacing: 12) {
                    Spacer(minLength: 0)
                    Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                    ForEach(q.answers.indices, id: \.self) { i in
                        if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                        else { Button(q.answers[i].label, action: q.answers[i].run) }
                    }
                }
                .padding(.top, 20)
            }
        }
        .foregroundStyle(Sl.ink).padding(.horizontal, 22).padding(.vertical, 20)
        .background { RoundedRectangle(cornerRadius: 22, style: .circular).fill(Sl.page) }
        .padding(8)
        .background {
            ZStack {
                out.fill(LinearGradient(colors: [c.stops[0], c.stops[2]], startPoint: .top, endPoint: .bottom)).shadow(color: Sl.night.opacity(0.45), radius: 20, y: 14)
                out.inset(by: 2).strokeBorder(LinearGradient(colors: [.white, c.lip.opacity(0.4)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 1.5)
                out.strokeBorder(c.edge, lineWidth: 2)
            }
        }
        .frame(width: 474).fixedSize(horizontal: false, vertical: true)
    }
}

/// The menu bar panel's top: what needs you, and the heart in the small mirror.
private struct SlPanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Needs.sentence(needs.list.count)).font(Sl.round(17)).foregroundStyle(Sl.title).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: -2) {
                    Text("\(Int(monitor.bpm.rounded()))").font(Sl.round(34)).foregroundStyle(Theme.accent)
                    (Text("bpm, ") + Text(Beats.word(monitor.bpm)).font(Sl.font(13, 8))).font(Sl.font(13)).foregroundStyle(Sl.ink)
                }
                .fixedSize()
                SlSmallMirror(place: .panel, height: 62)
            }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - The four extras

/// Shown under the themes in Settings, Appearance. They change the case and nothing else, so the page stays where it is.
private struct SlChoices: View {
    @ObservedObject private var look = SlLook.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SlHeading("Slumber Party extras")
            VStack(spacing: 0) {
                line("Case color", "Bubblegum, Grape Soda, Tangerine, or Pool Party") { HStack(spacing: 4) { ForEach(SlLook.names, id: \.self) { gem($0) } } }
                SlHair()
                line("Glitter", "The flecks in the plastic and the lip gloss") { turn("Glitter", $look.glitter) }
                SlHair()
                line("Name in beads", "Your computer’s name on a string, in the top bar") { turn("Name in beads", $look.beads) }
                SlHair()
                line("Butterfly clips", "Hold two corners of the window") { turn("Butterfly clips", $look.clips) }
            }
            .padding(.horizontal, 6).padding(.vertical, 2).slPlate()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func line<C: View>(_ title: String, _ text: String, @ViewBuilder _ control: () -> C) -> some View {
        let right = control()
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(Sl.font(14, 8)).foregroundStyle(Sl.ink)
                Text(text).font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            right
        }
        .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 58)
    }
    private func turn(_ name: String, _ on: Binding<Bool>) -> some View { Toggle(name, isOn: on).noLabel().toggleStyle(.skinSwitch) }
    private func gem(_ name: String) -> some View {
        let on = look.color == name, day = Sl.kit.value("more", "cases", name) as? [String] ?? ["#FFB3D8", "#FF7DBC", "#F2559F"]
        return Button { look.color = name } label: {
            SlGemstone(color: Color(kit: day.count > 2 ? day[2] : "#F2559F"), side: 22)
                .overlay { if on { CheckMark().stroke(.white, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 9) } }
                .padding(4).background { if on { Circle().strokeBorder(Theme.accent, lineWidth: 2) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).iconHelp(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
