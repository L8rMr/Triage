import SwiftUI
import AppKit

/// Apple Pro: content first, with the controls floating on glass. Follows light and dark.
struct AppleSkin: Skin {
    let id = "apple"

    var palette: Palette { ThemeStore.shared.contrast ? Self.sharp : Self.plain }
    private static let plain: Palette = Self.colors(Palette(Kit.of("apple")))
    private static let sharp: Palette = Self.colors(Kit.of("apple").sharp)
    private static func colors(_ from: Palette) -> Palette {
        var p = from
        p.accent = Apl.green; p.onAccent = .modes(.white, NSColor(srgbRed: 0.03, green: 0.16, blue: 0.11, alpha: 1))
        p.pick = Apl.fill; p.pickInk = .white; p.hover = Apl.chosen.opacity(0.5)
        p.edge = Apl.mark; p.track = Apl.track; p.trackRaised = Apl.track
        p.good = Apl.green; p.shade = Kit.of("apple").color("dim2", .modes(NSColor(white: 0, alpha: 0.22), NSColor(white: 0, alpha: 0.45))); p.windowEdge = Apl.edge
        p.series = [Apl.green, Apl.meter, Apl.meter2, Apl.warnSymbol, p.strain]
        return p
    }
    let metrics: Metrics = {
        var m = Metrics(Kit.of("apple"))
        m.row = 46; m.fileRow = 28; m.button = 28; m.field = 28; m.radius = 8; m.buttonRadius = 8; m.fieldRadius = 8; m.border = 1; m.buttonPad = 12
        m.pad = 24; m.gap = 20; m.top = 10; m.widest = 1120; m.boxed = false
        return m
    }()
    var solidPick: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 22, y: 29) }
    var showsPlaces: Bool { true }
    var homeParts: [HomePart] { [HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")] }

    /// Pages ask in the sizes they've always used; these are the platform's own steps.
    static func size(_ s: CGFloat) -> CGFloat {
        switch s {
        case ..<12: return 11
        case 12..<14: return s
        case 14: return 13
        case 15, 16: return 15
        case 17, 18: return 17
        case 19..<24: return 22
        case 24...30: return 26
        default: return s
        }
    }
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font { .system(size: Self.size(size) * Face.scale, weight: size >= 24 && size <= 30 && weight == .semibold ? .bold : weight, design: design == .monospaced ? .monospaced : .default) }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.dot = 0; s.old = 0.35; s.base = 0.80; s.top = 0.05
        switch place {
        case .home: s.width = 2.25; s.speed = 118; s.gap = 28; s.endFade = 12
        case .heart: s.width = 2.5; s.speed = 118; s.gap = 28; s.grid = Apl.line.opacity(0.55); s.top = 0.08
        case .panel: s.width = 2; s.speed = 80; s.gap = 18; s.endFade = 10
        case .strip, .chip: s.width = 1.75; s.speed = 40; s.gap = 7; s.endFade = 5
        }
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(AplShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(AplHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(AplHeart())
        case .utilities: return AnyView(AplTools())
        case .files, .place: return AnyView(AplFiles())
        default: return nil
        }
    }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(AplSpace(p: p)) }
    @MainActor func panelHead() -> AnyView? { AnyView(AplPanelHead()) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.kicker ?? p.title).font(Apl.font(26, .bold)).tracking(-0.4).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if p.kicker != nil { Text(p.title).font(Apl.font(15)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let n = p.note, !n.isEmpty { Text(n).font(Apl.font(p.kicker == nil ? 15 : 13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t }
        }
        .foregroundStyle(palette.ink))
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            Text(ToolWords.title(text)).font(Apl.font(15, .semibold)).foregroundStyle(palette.ink)
            if let note { Text(note).font(Apl.font(12)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { AplLine() })
        case .table: return AnyView(content.padding(.horizontal, -p.inset))
        case .group: return AnyView(content.padding(.horizontal, -p.inset).padding(.bottom, 6))
        case .tile: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .top) { AplLine() })
        case .pane: return AnyView(content.overlay(alignment: .top) { AplLine() })
        case .cell: return AnyView(content.overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.rule, lineWidth: 1)))
        case .need: return AnyView(content.background(palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous)))
        case .float: return AnyView(content.background { AplGlass(r: 16, fill: Apl.alert, deep: true) })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if p.selected { return AnyView(content.foregroundStyle(Color.white, Color.white, Color.white).background(Apl.fill, in: shape)) }
        return AnyView(content.background(p.hover ? palette.hover : p.odd ? Apl.gray.opacity(0.35) : .clear, in: shape))
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 4) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { Icon(kit: p.ascending ? "up" : "down", p.ascending ? "chevron.up" : "chevron.down", size: 10) }
        }
        .font(Apl.font(11, .semibold)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(AplButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return AnyView(HStack(spacing: 8) {
            ZStack {
                if p.on || p.some {
                    shape.fill(Apl.button)
                    if p.some { Capsule().fill(Apl.onButton).frame(width: 8, height: 2) }
                    else { CheckMark().stroke(Apl.onButton, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).padding(4) }
                } else { shape.strokeBorder(p.hover ? palette.ink2 : Apl.mark, lineWidth: 1) }
            }
            .frame(width: 16, height: 16).opacity(p.enabled ? 1 : 0.35)
            if let l = p.label { l }
        }
        .frame(minHeight: 24))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 32 : 40, h: CGFloat = p.small ? 18 : 22
        return AnyView(HStack(spacing: 8) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                Capsule().fill(p.on ? Apl.button : Apl.track)
                Capsule().fill(Color.white).shadow(color: .black.opacity(0.18), radius: 1.5, y: 1).frame(width: h + 2, height: h - 4).padding(2)
            }
            .frame(width: w, height: h).opacity(p.enabled ? 1 : 0.4)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 5) {
                        if let s = o.symbol { Icon(s, size: 16) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Apl.font(13, o.on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .foregroundStyle(palette.ink).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 24.d)
                    .background { if o.on { Capsule().fill(Color.modes(.white, NSColor(white: 0.42, alpha: 1))).shadow(color: .black.opacity(0.12), radius: 1.5, y: 1) } }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(2).background(Apl.gray, in: Capsule()))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        let wide: CGFloat = p.small ? 20 : 24, tall: CGFloat = p.small ? 14 : 18
        return AnyView(GeometryReader { g in
            let w = max(g.size.width - wide, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(Apl.track).frame(height: 6)
                Capsule().fill(Apl.button).frame(width: x + wide / 2, height: 6)
                Capsule().fill(Color.white).shadow(color: .black.opacity(0.25), radius: 2, y: 1).frame(width: wide, height: tall).offset(x: x)
            }
            .frame(maxHeight: .infinity).opacity(p.enabled ? 1 : 0.35).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - wide / 2) / w) })
        }
        .frame(height: tall + 4))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(AplField(content: content, focused: focused)) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        AnyView(AplMeter(parts: [(p.tone == .progress ? Apl.button : p.tone == .heat ? Apl.warnSymbol : p.tone == .strain ? palette.strain : Apl.meter, p.value)], tall: 6, mark: p.mark))
    }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(AplReading(r: r)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(Apl.font(13)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(spacing: 6) {
                if let i = p.icon { Icon(i, size: 40).foregroundStyle(palette.ink2) }
                Text(p.title).font(Apl.font(17, .bold)).foregroundStyle(palette.ink)
                if !p.text.isEmpty { Text(p.text).font(Apl.font(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 6) }
            }
            .multilineTextAlignment(.center).padding(28).frame(maxWidth: .infinity))
        case .trouble, .info:
            return AnyView(HStack(alignment: .top, spacing: 12) {
                Icon(p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle" : "info.circle"), size: 20).foregroundStyle(p.kind == .trouble ? Apl.warnSymbol : palette.ink2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(Apl.font(13, p.text.isEmpty && p.kind == .info ? .regular : .semibold)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(Apl.font(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(Apl.font(12)).foregroundStyle(p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : palette.ink2).lineLimit(1)) }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(AplAlert(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if p.undo != nil { Icon(kit: "trash", "trash", size: 20) }
            Text(p.text).font(Apl.font(13)).lineLimit(1)
            if let u = p.undo { Button("Undo", action: u).buttonStyle(AplCapsule(tall: 30)) }
        }
        .foregroundStyle(palette.ink).padding(.leading, 16).padding(.trailing, p.undo == nil ? 16 : 7).frame(height: 44).background { AplGlass(r: 22, fill: Apl.alert) }.fixedSize())
    }
    @MainActor func place(_ p: PlaceParts) -> AnyView? {
        switch p.kind {
        case .heading: return AnyView(EmptyView())
        case .add: return nil
        case .place: return AnyView(AplPlace(p: p))
        }
    }
    @MainActor func fileIcon(_ kind: String, size: CGFloat) -> AnyView? {
        kit.art("kind-\(kind).png").map { AnyView(Image(nsImage: $0).resizable().interpolation(.high).scaledToFit().frame(width: size + 2, height: size + 2)) }
    }
}

/// A folder under Files.
private struct AplPlace: View {
    let p: PlaceParts
    @State private var hover = false
    private static let icons = ["Desktop": "computer", "Documents": "document", "Downloads": "download", "Pictures": "picture", "Music": "music", "Movies": "video", "Applications": "apps", "This Mac": "storage"]
    var body: some View {
        let home = p.symbol.hasPrefix("house")
        AplRow(icon: home ? "home" : Self.icons[p.name] ?? KitNames.of(p.symbol) ?? "folder", symbol: p.symbol, title: p.name, on: p.on, hover: hover, inset: 26, note: p.eject == nil ? p.note?.replacingOccurrences(of: " free", with: "") : nil)
            .overlay(alignment: .trailing) { if let e = p.eject { Button(action: e) { Image(systemName: "eject.fill").font(.system(size: 9)).foregroundStyle(Apl.ink2).frame(width: 24, height: 24).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp("Eject") } }
            .contentShape(Rectangle()).onHover { hover = $0 }.accessibilityAddTraits(p.on ? .isSelected : [])
    }
}

private struct AplField: View {
    let content: AnyView, focused: Bool
    @Environment(\.aplInGlass) private var glass
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: glass ? 18 : 8, style: .continuous)
        content.padding(.horizontal, 9).frame(minHeight: glass ? 36 : 28.d).background { if !glass { shape.fill(Apl.gray) } }
            .overlay { if focused { shape.strokeBorder(Theme.accent.opacity(0.55), lineWidth: 3).padding(.horizontal, glass ? -4 : 0).padding(-2).allowsHitTesting(false) } }
    }
}

private struct AplPanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(monitor.bpm.rounded()))").font(Apl.font(26, .semibold)).monospacedDigit()
                    Text("bpm").font(Apl.font(13)).foregroundStyle(Apl.ink2)
                    Text(Beats.word(monitor.bpm)).font(Apl.font(13, .semibold))
                }
                .fixedSize()
                Spacer(minLength: 8)
                Text(needs.list.isEmpty ? Clock.computer : Needs.sentence(needs.list.count)).font(Apl.font(13)).foregroundStyle(needs.list.isEmpty ? Apl.ink2 : Skins.current.palette.heat).lineLimit(1)
            }
            .padding(.horizontal, 16)
            PulseLine(bpm: monitor.bpm, color: Apl.green, place: .panel).frame(height: 56)
        }
        .foregroundStyle(Apl.ink).contentShape(Rectangle())
    }
}

/// One question, two short sentences, and the verb. Return says yes, unless it can't be undone.
private struct AplAlert: View {
    let q: Question
    let close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Icon(kit: "appmark", "heart.text.square", size: 48)
            Text(q.title).font(Apl.font(15, .bold)).fixedSize(horizontal: false, vertical: true).padding(.top, 12).accessibilityAddTraits(.isHeader)
            if !q.rows.isEmpty {
                VStack(spacing: 3) { ForEach(q.rows) { r in HStack { Text(r.name).lineLimit(1); Spacer(minLength: 8); Text(r.amount).monospacedDigit().foregroundStyle(Apl.ink2) } } }.font(Apl.font(13)).padding(.top, 8)
            }
            if !q.text.isEmpty { Text(q.text).font(Apl.font(13)).lineSpacing(1).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
            if !q.list.isEmpty { ScrollView { Text(q.list).font(Apl.font(12)).foregroundStyle(Apl.ink2).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 120).padding(.top, 8) }
            let last = q.answers.count - 1
            Group {
                if q.answers.count == 1 { HStack(spacing: 8) { cancel; answer(0, last) } }
                else { VStack(spacing: 8) { ForEach(q.answers.indices.reversed(), id: \.self) { answer($0, last) }; cancel } }
            }
            .padding(.top, 18)
        }
        .foregroundStyle(Apl.ink).padding(20).frame(width: 320).fixedSize(horizontal: false, vertical: true)
        .background { AplGlass(r: 26, fill: Apl.alert, deep: true) }
    }
    private var cancel: some View { Button(q.cancel, action: close).buttonStyle(AplCapsule(tall: 36, wide: true)).keyboardShortcut(.cancelAction) }
    @ViewBuilder private func answer(_ i: Int, _ last: Int) -> some View {
        let b = Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(AplCapsule(main: i == last && !q.answers[i].danger, tall: 36, wide: true))
        if i == last && !q.answers[i].danger { b.keyboardShortcut(.defaultAction) } else { b }
    }
}
