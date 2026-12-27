import SwiftUI
import AppKit

/// Save Point: your Mac as the party, in blue windows with brass frames, and a save point before anything goes.
///
/// Everything sits in a window, and every window is a view of one sky. Letters have a shadow of one art pixel (`lettered`), put
/// on once by whatever sets them down: a row, a plate, a heading.
struct SavePointSkin: Skin {
    let id = "rpg"

    private static let own: Palette = {
        var p = Palette(SP.kit)
        p.bg = SP.body; p.side = SP.body; p.raised = SP.body; p.ink3 = SP.mist
        p.rule = SP.line; p.ruleRaised = SP.line; p.edge = SP.edge; p.track = SP.ink; p.trackRaised = SP.ink; p.hover = SP.c("#4A4AA5")
        p.pick = SP.c("#4A4AA5"); p.pickInk = SP.gold; p.onStrain = SP.ink; p.shade = SP.ink.opacity(0.6); p.windowEdge = SP.brass; p.shadow = SP.ink
        p.series = [SP.c("#4AD6AD"), SP.c("#4A84EF"), SP.c("#FFB531"), SP.c("#A573F7"), SP.rose]
        return p
    }()
    private static let clear: Palette = { var p = own; p.ink2 = p.ink; p.ink3 = p.ink; return p }()
    var palette: Palette { ThemeStore.shared.contrast ? Self.clear : Self.own }

    let metrics: Metrics = {
        var m = Metrics(SP.kit)
        m.row = 50; m.fileRow = 34; m.button = 34; m.field = 32; m.radius = 0; m.buttonRadius = 0; m.fieldRadius = 0; m.border = 2
        m.pad = 22; m.gap = 12; m.top = 18; m.wholeRows = true; m.iconScale = 1.6; m.fileDate = 100; m.fileSize = 80; m.fileKind = 0; m.panelName = 88; m.factBox = 300; m.preview = 88; m.drawn = 64
        return m
    }()
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 12, y: 16) }

    /// Two alphabets, at their own sizes or whole steps of them.
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font { size >= 18 ? SP.main() : SP.small() }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.snap = 2; s.gap = 18; s.old = 0.45; s.dot = 1; s.base = 0.68; s.top = 0.06
        s.speed = place == .home || place == .heart ? 120 : 84
        if place == .strip || place == .chip { s.gap = 10 }
        if place == .panel { s.back = SP.well }
        return s
    }

    var homeParts: [HomePart] {
        [HomePart(id: "actions", title: "Speed Up, Volume, and Sleep"), HomePart(id: "apps", title: "Busiest apps"), HomePart(id: "day", title: "Last 24 hours"), HomePart(id: "recent", title: "Recent files"), HomePart(id: "downloads", title: "Downloads")]
    }

    // MARK: The window and its pages

    /// Pages that are more than one window; the shell puts a window around the rest.
    static func many(_ r: Route) -> Bool {
        switch r {
        case .home, .heart, .apps, .clean, .utilities, .files, .place, .settings: return true
        default: return false
        }
    }
    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(SPShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(SPHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(SPHeart())
        case .apps: return AnyView(SPApps())
        case .utilities: return AnyView(SPTools())
        case .files, .place: return AnyView(FilesGate { SPFiles() })
        default: return nil
        }
    }
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView? { AnyView(SPSpace(p: p)) }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { AnyView(SPSettings(p: p)) }
    @MainActor func panel() -> AnyView? { AnyView(MenuPanel().padding(12).background { SPFrame() }) }
    @MainActor func backdrop() -> AnyView { AnyView(SP.body) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    if let k = p.kicker { SPText(k, SP.gold) }
                    SPText(p.title, p.kicker == nil ? SP.gold : SP.ivory, big: true).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let n = p.note, !n.isEmpty { SPText(n, SP.blue).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                if let t = p.trailing { t.fixedSize(horizontal: true, vertical: false) }
            }
            SPLine()
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            SPText(text, SP.gold, big: true).fixedSize(horizontal: false, vertical: true)
            if let note { SPText(note, SP.blue).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(content.lettered().overlay(alignment: .bottom) { Rectangle().fill(SP.line).frame(height: 2) })
        case .table: return AnyView(content.lettered().padding(.horizontal, -p.inset))
        case .cell: return AnyView(content.lettered().background { SPWell() })
        case .need, .float: return AnyView(content.lettered().padding(8).background { SPFrame() })
        case .pane: return AnyView(content.lettered().overlay { Rectangle().strokeBorder(SP.line, lineWidth: 2) })
        case .group, .tile: return AnyView(content.lettered().padding(.horizontal, -p.inset).overlay(alignment: .bottom) { SPLine().offset(y: 8) })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.lettered().foregroundStyle(p.selected || p.hover ? SP.gold : SP.ivory).background { if p.selected { SPBand() } else if p.hover { SPBand().opacity(0.6) } })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 6) {
            SPText(p.title, SP.gold).lineLimit(1)
            if p.sorted { SPArt("more-down").scaleEffect(x: 0.5, y: p.ascending ? -0.5 : 0.5).frame(width: 15, height: 9) }
        })
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(SPButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        AnyView(HStack(spacing: 8) { SPTick(on: p.on, some: p.some, hover: p.hover).opacity(p.enabled ? 1 : 0.5); if let l = p.label { l.font(SP.small()).lettered() } })
    }
    /// Two plates side by side, On and Off: the one that's set is pressed in.
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        func half(_ t: String, _ set: Bool) -> some View {
            Text(t).font(SP.small()).foregroundStyle(!p.enabled ? SP.mist : set ? SP.gold : SP.ivory).lettered().frame(width: 42 * SP.step, height: (p.small ? 26 : 30) * SP.step).background { SPPlate(kind: !p.enabled ? .off : set ? .down : .blue) }
        }
        return AnyView(HStack(spacing: 10) {
            if let l = p.label { l.font(SP.small()).lettered() }
            if p.small, p.label == nil { half(p.on ? "On" : "Off", p.on) }      // a column in a table has room for one
            else { HStack(spacing: -2) { half("On", p.on); half("Off", !p.on) }.fixedSize() }
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(ViewThatFits(in: .horizontal) { plates(p, whole: true); plates(p, whole: false) })
    }
    @MainActor private func plates(_ p: ChoiceParts, whole: Bool) -> some View {
        HStack(spacing: -2) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 4) {
                        if let s = o.symbol { Icon(s, on: o.on, size: p.iconOnly ? 32 : 16) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(SP.small()).lineLimit(1).fixedSize(horizontal: whole, vertical: false) }
                    }
                    .foregroundStyle(o.on ? SP.gold : SP.ivory).lettered()
                    .padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 34 * SP.step).background { SPPlate(kind: o.on ? .down : .blue) }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 18, 1), x = (w * p.value / 2).rounded() * 2
            ZStack(alignment: .leading) {
                SPGauge(value: p.value, id: "storage").opacity(p.enabled ? 1 : 0.5)
                SPPlate(kind: p.enabled ? .gold : .off).frame(width: 18, height: 30).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 9) / w) })
        }
        .frame(height: 32))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        AnyView(content.font(SP.small()).padding(.horizontal, 10).frame(minHeight: 32 * SP.step).background { SPWell(lit: focused) })
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(SPGauge(value: p.value, mark: p.mark, id: p.tone == .progress ? "processor" : p.tone == .heat ? "heat" : "storage", past: p.tone == .strain)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(SPLevel(r: r)) }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        AnyView(SPText(p.text, p.tone == .good ? SP.teal : p.tone == .heat ? SP.gold : p.tone == .strain ? SP.rose : SP.blue).lineLimit(1))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        if p.kind == .waiting { return AnyView(SPText(p.title, SP.blue)) }
        let icon = p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle" : p.kind == .empty ? "folder" : "info.circle")
        return AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(icon, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                SPText(p.title, p.kind == .trouble ? SP.rose : SP.ivory).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { SPText(p.text, SP.blue).fixedSize(horizontal: false, vertical: true) }
                if p.kind == .empty, let a = p.action { a.padding(.top, 8) }
            }
            if p.kind != .empty, let a = p.action { Spacer(minLength: 8); a }
        }
        .padding(.vertical, p.kind == .empty ? 20 : 0).frame(maxWidth: p.kind == .empty ? .infinity : nil, alignment: .leading))
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Icon(kit: p.icon, p.symbol, size: 32)
            SPText(p.title, p.hover ? SP.gold : SP.ivory).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).frame(height: 34 * SP.step).background { if p.hover { SPBand() } }.hand(p.hover, -34))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(SPQuestion(q: q, close: close)) }
    /// The save point and the message window say it; a small window has no message window, so there it's a note.
    @MainActor func undo(_ p: UndoParts) -> AnyView { AnyView(SPSaid(p: p)) }
}

private struct SPSaid: View {
    let p: UndoParts
    @ObservedObject private var talk = SPTalk.shared
    var body: some View {
        if talk.folded {
            HStack(spacing: 14) { SPText(p.text); if let u = p.undo { Button("Undo", action: u) } }.padding(.horizontal, 24).padding(.vertical, 18).background { SPFrame() }
        }
    }
}
