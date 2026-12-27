import SwiftUI
import AppKit

/// Aqua, summer 2007: one gray window, drawn icons in the toolbar, lists on pale blue stripes, and the pulse in dark ink on green glass.
struct AquaSkin: Skin {
    let id = "aqua"

    let palette: Palette = {
        var p = Palette(Kit.of("aqua"))
        p.pick = Aq.pick; p.pickInk = .white; p.edge = Aq.hexed(0x8A8A8A); p.track = Aq.hexed(0xDADADA); p.hover = .clear
        p.ink2 = Aq.ink2; p.ink3 = Aq.off; p.heat = Aq.hexed(0x96570A); p.windowEdge = Aq.hexed(0x868686); p.shade = .clear
        p.strain = Aq.hexed(0xB3170F); p.onStrain = .white
        p.series = [Aq.hexed(0x3E7FCB), Aq.hexed(0x4F9A2C), Aq.hexed(0xD98A17), Aq.hexed(0x8A5CC2), Aq.hexed(0xB3170F)]
        return p
    }()
    let metrics: Metrics = {
        var m = Metrics(Kit.of("aqua"))
        m.row = 36; m.fileRow = 20; m.radius = 3; m.buttonRadius = 5; m.fieldRadius = 0; m.pad = 20; m.top = 16; m.gap = 16; m.iconScale = 1.35
        return m
    }()
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var solidPick: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 9, y: 12) }
    var homeParts: [HomePart] { [HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")] }

    /// System 13, small 11, labels 10, and 18 for a greeting.
    static func size(_ s: CGFloat) -> CGFloat { s < 11 ? 10 : s < 13 ? 11 : s < 18 ? 13 : s < 40 ? 18 : 44 }
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        if design == .monospaced { return .custom("Monaco", fixedSize: max(10, Self.size(size) - 1) * Face.scale) }
        return Aq.font(Self.size(size), bold: [Font.Weight.semibold, .bold, .heavy, .black].contains(weight) && size < 18)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 0.5; s.dot = 1.35; s.base = 0.74; s.top = 0.16
        switch place {
        case .home: s.width = 2.2; s.speed = 122; s.gap = 18; s.grid = Aq.grid
        case .heart: s.width = 2.6; s.speed = 150; s.gap = 22; s.grid = Aq.grid
        case .panel: s.width = 2; s.speed = 88; s.gap = 12; s.grid = Aq.grid
        case .strip, .chip: s.width = 1.6; s.speed = 68; s.gap = 9
        }
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(AqShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(AqHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(AqHeart())
        case .apps: return AnyView(AqApps())
        case .utilities: return AnyView(AqTools())
        case .files, .place: return AnyView(AqFiles())
        default: return nil
        }
    }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(AqSpace(p: p)) }
    @MainActor func backdrop() -> AnyView { AnyView(AqStripes()) }
    @MainActor func panelHead() -> AnyView? { AnyView(AqPanelHead()) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 14) {
            if let i = p.icon { Icon(kit: i, "gearshape", size: 48) }
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(Aq.font(18)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let n = p.note, !n.isEmpty { Text(n).font(Aq.font(11)).foregroundStyle(Aq.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t }
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 2) {
            Text(ToolWords.title(text)).font(Aq.font(13, bold: true))
            if let note { Text(note).font(Aq.font(11)).foregroundStyle(Aq.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { Aq.hexed(0xE1E1E1).frame(height: 1) })
        case .table, .pane, .need, .cell, .group:
            return AnyView(content.environment(\.onRaised, true).padding(.horizontal, p.kind == .table && p.inset == 0 ? 12 : 0).padding(1).background { AqBox() })
        case .tile: return AnyView(content.padding(.horizontal, -p.inset))
        case .float: return AnyView(content.environment(\.onRaised, true).background { AqBox() }.shadow(color: .black.opacity(0.42), radius: 8, y: 6))
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        p.selected ? AnyView(content.foregroundStyle(Color.white, Color.white, Color.white).background(Aq.pick)) : p.odd ? AnyView(content.background(Aq.stripe)) : content
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { AqArrow(way: p.ascending ? "up" : "down", ink: Aq.hexed(0x1F4E9E)).scaleEffect(0.8) }
        }
        .font(Aq.font(11, bold: p.sorted)).foregroundStyle(p.sorted ? Aq.hexed(0x1F4E9E) : Color.black))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(AqButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView { AnyView(HStack(spacing: 6) { AqTick(on: p.on, some: p.some, enabled: p.enabled); if let l = p.label { l } }.frame(minHeight: 20)) }
    /// The desktop has no sliding switches: a checkbox does it.
    @MainActor func toggle(_ p: SwitchParts) -> AnyView { AnyView(HStack(spacing: 6) { AqTick(on: p.on, enabled: p.enabled); if let l = p.label { l } }.frame(minHeight: 20)) }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 5) {
                        if let s = o.symbol { Image(systemName: s).font(.system(size: 11)) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Aq.font(p.options.count > 4 ? 11 : 12)).lineLimit(1).minimumScaleFactor(0.75) }
                    }
                    .foregroundStyle(p.iconOnly && o.on ? Color.white : Color.black).padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 21)
                    .background { if o.on { if p.iconOnly { AqSunk.fill } else { Aq.blue } } }
                    .overlay(alignment: .leading) { if o.id != p.options.first?.id { Aq.hexed(0x9A9A9A).frame(width: 1) } }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .circular)).background { AqGel(r: 5) }.overlay { RoundedRectangle(cornerRadius: 5, style: .circular).strokeBorder(Aq.edgeWhite, lineWidth: 1).allowsHitTesting(false) })
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 15, 1)
            ZStack(alignment: .leading) {
                Capsule(style: .circular).fill(Aq.dark).frame(height: 5).overlay(Capsule(style: .circular).strokeBorder(Color.black.opacity(0.35), lineWidth: 1))
                AqGel(fill: p.enabled ? Aq.gel(false) : Aq.white, edge: p.enabled ? Aq.edgeBlue : Aq.edgeWhite, r: 7.5).frame(width: 15, height: 15).offset(x: w * p.value)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 7.5) / w) })
        }
        .frame(height: 19))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(AqField(content: content, focused: focused)) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        AnyView(AqTube(parts: [(p.tone == .heat || p.tone == .strain ? Aq.fillAmber : Aq.fillBlue, p.value)], tall: 12, mark: p.mark))
    }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(AqReading(r: r)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        let kit = p.kind == .trouble ? "warning" : p.icon.flatMap { KitNames.of($0) } ?? (p.kind == .empty ? "folder" : "info")
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(Aq.font(11)).foregroundStyle(Aq.ink2))
        case .empty:
            return AnyView(VStack(spacing: 6) {
                Icon(kit: kit, "folder", size: 48)
                Text(p.title).font(Aq.font(13, bold: true)); if !p.text.isEmpty { Text(p.text).font(Aq.font(11)).foregroundStyle(Aq.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 6) }
            }
            .multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity))
        case .trouble, .info:
            return AnyView(HStack(alignment: .center, spacing: 12) {
                Icon(kit: kit, "info.circle", size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(Aq.font(13, bold: !p.text.isEmpty)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(Aq.font(11)).foregroundStyle(Aq.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(Aq.font(11)).foregroundStyle(p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : Aq.ink2).lineLimit(1)) }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(AqSheet(q: q, close: close)) }
    /// The bar along the bottom says it, with Undo beside it.
    @MainActor func undo(_ p: UndoParts) -> AnyView { AnyView(EmptyView()) }
    @MainActor func place(_ p: PlaceParts) -> AnyView? {
        switch p.kind {
        case .heading: return AnyView(Group { if p.name == "Favorites" { Color.clear.frame(height: 1) } else { Aq.hexed(0xB9C3D0).frame(height: 1).padding(.vertical, 8) } }.accessibilityHidden(true))
        case .add:
            return AnyView(HStack(spacing: 7) { Text("+").font(Aq.font(13)).frame(width: 16); Text(p.name.hasPrefix("Add") ? "Add Folder" : "Connect to a Server").font(Aq.font(11)).lineLimit(1); Spacer(minLength: 0) }.foregroundStyle(Color.black).padding(.horizontal, 8).frame(height: 19).contentShape(Rectangle()))
        case .place:
            let kit = p.symbol == "house.fill" || p.symbol == "house" ? "home" : KitNames.of(p.symbol) ?? "folder"
            return AnyView(HStack(spacing: 7) {
                Icon(kit: Self.folders.contains(p.name) ? "folder" : kit, p.symbol, size: 16)
                Text(p.name).font(Aq.font(11, bold: p.on)).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                if let n = p.note { Text(n.replacingOccurrences(of: " free", with: "")).font(Aq.font(11)).foregroundStyle(p.on ? Color.white : Aq.ink2).lineLimit(1).minimumScaleFactor(0.8) }
                if let e = p.eject { Button(action: e) { Image(systemName: "eject.fill").font(.system(size: 9)) }.buttonStyle(.plain).iconHelp("Eject") }
            }
            .foregroundStyle(p.on ? Color.white : Color.black).padding(.horizontal, 10).frame(height: 21).background { if p.on { Aq.source } }.padding(.horizontal, -8).contentShape(Rectangle()))
        }
    }
    private static let folders: Set<String> = ["Desktop", "Documents", "Downloads", "Pictures", "Music", "Movies", "Projects"]
}

private enum AqSunk { static let fill = LinearGradient(colors: [Aq.hexed(0x6E6E6E), Aq.hexed(0x8C8C8C), Aq.hexed(0x9A9A9A)], startPoint: .top, endPoint: .bottom) }

/// Square for words, round for searching: the round one starts with its own magnifier, so only the shape changes.
private struct AqField: View {
    let content: AnyView, focused: Bool
    var body: some View {
        content.padding(.horizontal, 7).frame(minHeight: 22)
            .background {
                ZStack(alignment: .top) {
                    Color.white
                    LinearGradient(colors: [.black.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom).frame(height: 4)
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .circular))
            }
            .overlay { RoundedRectangle(cornerRadius: 11, style: .circular).strokeBorder(Aq.edgeField, lineWidth: 1).allowsHitTesting(false) }
            .overlay { if focused { RoundedRectangle(cornerRadius: 13, style: .circular).strokeBorder(Aq.ring, lineWidth: 3).padding(-3).allowsHitTesting(false) } }
    }
}

private struct AqReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    var body: some View {
        let icon = EraBehind.icon(r.id)
        HStack(spacing: 12) {
            Icon(kit: icon.kit, icon.symbol, size: 24)
            Text(r.name).font(Aq.font(13, bold: true)).frame(width: 76, alignment: .leading)
            AqTube(parts: [(r.aqFill, r.value)], tall: 12, mark: r.mark).frame(minWidth: 90)
            Text(r.short + (r.past.map { ", " + $0 } ?? "")).font(Aq.font(13)).lineLimit(1).minimumScaleFactor(0.8).frame(width: 104, alignment: .leading)
            if !narrow { Text(r.who).font(Aq.font(11)).foregroundStyle(Aq.ink2).lineLimit(1).frame(width: 230, alignment: .leading) }
            AqArrow()
        }
        .foregroundStyle(Color.black).frame(minHeight: 36.d).overlay(alignment: .bottom) { Aq.hexed(0xE6E6E6).frame(height: 1) }
    }
}

private struct AqPanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        let ink = Aq.inkFor(monitor.bpm)
        VStack(alignment: .leading, spacing: 8) {
            AqGlass {
                HStack(spacing: 0) {
                    PulseLine(bpm: monitor.bpm, color: ink, place: .panel).frame(height: 62)
                    Aq.glassEdge.opacity(0.5).frame(width: 1, height: 62)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(Int(monitor.bpm.rounded()))").font(.custom("LucidaGrande-Bold", fixedSize: 26))
                        (Text("bpm, ").font(Aq.font(11)) + Text(Beats.word(monitor.bpm)).font(Aq.font(11, bold: true))).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(ink).padding(.trailing, 10).frame(width: 100, alignment: .trailing)
                }
            }
            if !needs.list.isEmpty { Text(Needs.sentence(needs.list.count)).font(Aq.font(13, bold: true)) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 16).contentShape(Rectangle())
    }
}

/// A sheet slides out from under the toolbar and belongs to its window.
private struct AqSheet: View {
    let q: Question
    let close: () -> Void
    @State private var out = Shots.active || ThemeStore.shared.reduceMotion
    var body: some View {
        GeometryReader { g in
            let main = g.size.width >= 860
            VStack(spacing: 0) {
                sheet.offset(y: out || !main ? 0 : -420).frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .padding(.bottom, 30).clipped().padding(.top, main ? max(0, 81 - g.safeAreaInsets.top) : 0)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.2)) { out = true } }
    }
    private var sheet: some View {
        HStack(alignment: .top, spacing: 16) {
            Icon(kit: "appmark", "heart.text.square", size: 64)
            VStack(alignment: .leading, spacing: 10) {
                Text(q.title).font(Aq.font(13, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !q.rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(q.rows.enumerated()), id: \.element.id) { i, r in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 1) { Text(r.name).font(Aq.font(11, bold: true)); if !r.note.isEmpty { Text(r.note).font(Aq.font(11)).foregroundStyle(Aq.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true) } }
                                Spacer(minLength: 8); Text(r.amount).font(Aq.font(11, bold: true))
                            }
                            .padding(.horizontal, 10).padding(.vertical, 5).background(i % 2 == 1 ? Aq.stripe : Color.white)
                        }
                    }
                    .padding(1).background { AqBox() }
                }
                if !q.text.isEmpty { Text(q.text).font(Aq.font(11)).fixedSize(horizontal: false, vertical: true) }
                if !q.list.isEmpty { ScrollView { Text(q.list).font(Aq.font(11)).frame(maxWidth: .infinity, alignment: .leading).padding(8) }.frame(maxHeight: 120).background { AqBox() } }
                HStack(spacing: 12) {
                    Spacer(minLength: 0)
                    Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                    ForEach(q.answers.indices, id: \.self) { i in
                        if i == q.answers.count - 1, !q.answers[i].danger { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                        else { Button(q.answers[i].label, action: q.answers[i].run) }
                    }
                }
                .padding(.top, 8)
            }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 24).padding(.vertical, 20).frame(width: 480).fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack(alignment: .top) {
                Aq.hexed(0xF1F1F1)
                LinearGradient(colors: [.black.opacity(0.32), .clear], startPoint: .top, endPoint: .bottom).frame(height: 7)
                Rectangle().strokeBorder(Aq.hexed(0x868686), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.45), radius: 10, y: 8)
        }
        .environment(\.aqAsking, true)
    }
}
