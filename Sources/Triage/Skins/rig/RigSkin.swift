import SwiftUI
import AppKit

/// Rig: plates with thin seams, giant numbers, and one light that belongs to the player.
///
/// The light marks the pulse, where you are, what's on, and the main button. It's never a word and never a warning: past its
/// mark a plate turns pale with dark ink (`rigPale`), and everything drawn on it follows. It's the color under "All buttons".
struct RigSkin: Skin {
    let id = "rig"

    private static let own: Palette = {
        var p = Palette(Rig.kit)
        p.side = Rig.plate; p.raised = Rig.plate; p.ink3 = Rig.gone
        p.rule = Rig.raise; p.ruleRaised = Rig.seam; p.edge = Rig.edge; p.track = Rig.off; p.trackRaised = Rig.off
        p.hover = Rig.hover; p.pick = Rig.raise; p.button = Rig.raise; p.onStrain = Rig.dark; p.onAccent = Rig.dark
        p.shade = Rig.kit.color("shade"); p.windowEdge = Rig.edge; p.shadow = .black.opacity(0.5); p.folder = Rig.ink
        p.series = [Rig.ink, Rig.edge, Rig.dim, Rig.gone, Rig.ink]
        return p
    }()
    private static let clear: Palette = { var p = own; p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.edge; p.ruleRaised = p.edge; return p }()
    var palette: Palette { ThemeStore.shared.contrast ? Self.clear : Self.own }

    let metrics: Metrics = {
        var m = Metrics(Rig.kit)
        m.row = 46; m.fileRow = 32; m.button = 34; m.field = 34; m.radius = 6; m.buttonRadius = 4; m.fieldRadius = 4; m.border = 1.5
        m.pad = 14; m.gap = 8; m.top = 10; m.widest = 1400; m.wholeRows = true; m.iconScale = 1.15; m.factBox = 260
        return m
    }()
    var windowButtons: CGPoint? { CGPoint(x: 16, y: 22) }
    var folderIcon: String { "folder" }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let s: CGFloat
        switch size {
        case ..<11: s = 14
        case 11: s = 15
        case 12: s = 16
        case 13, 14: s = 18
        case 15..<18: s = 20
        case 18..<24: s = 26
        case 24...30: s = 28
        default: s = size
        }
        if design == .monospaced { return KitFont.font("JetBrainsMono-Medium", (s - 3) * Face.scale) }
        return Rig.font(s, weight == .medium ? .semibold : [.semibold, .bold, .heavy, .black].contains(weight) ? .bold : .medium)
    }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 0.5; s.dot = 1.6; s.base = 0.76; s.top = 0.06
        switch place {
        case .home: s.width = 4; s.gap = 32; s.speed = 125
        case .heart: s.width = 5; s.gap = 40; s.speed = 150; s.grid = Rig.raise; s.base = 0.78
        case .strip: s.width = 2.5; s.gap = 20; s.speed = 95
        case .panel: s.width = 3; s.gap = 24; s.speed = 95
        case .chip: s.width = 2.5; s.gap = 12; s.speed = 60
        }
        return s
    }
    func beat(_ bpm: Double) -> Color { Theme.accent }

    var homeParts: [HomePart] {
        [HomePart(id: "actions", title: "Speed Up, Free Up Space, Volume, and Sleep"), HomePart(id: "gauges", title: "Processor, memory, heat, storage, and battery"), HomePart(id: "day", title: "Last 24 hours"),
         HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")]
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(RigShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(RigHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(RigHeart())
        case .apps: return AnyView(RigApps())
        case .utilities: return AnyView(RigTools())
        case .files, .place: return AnyView(FilesGate { RigFiles() })
        default: return nil
        }
    }
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView? { AnyView(RigSpace(p: p)) }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { AnyView(RigSettings(p: p)) }
    @MainActor func choices() -> AnyView? { AnyView(RigLights()) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        let known = p.kicker.map { k in Nav.all.contains { $0.title == k } } ?? false      // its tab is lit: it needn't be said twice
        return AnyView(HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                if let k = p.kicker, !known { Text(k).font(Rig.font(16, .bold)).foregroundStyle(palette.ink2) }
                Text(p.title).font(Rig.font(28, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let n = p.note, !n.isEmpty { Text(n).font(Rig.font(16)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t }
        }
        .padding(.leading, 2).frame(minHeight: 42.d))
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            Text(text).font(Rig.font(20, .bold)).foregroundStyle(palette.ink)
            if let note { Text(note).font(Rig.font(16)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView { AnyView(RigCard(content: content, p: p)) }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? palette.pick : p.hover ? palette.hover : .clear, in: RoundedRectangle(cornerRadius: 4)))
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { Icon(p.ascending ? "arrow.up" : "chevron.down", size: 12) }
        }
        .font(Rig.font(16, p.sorted ? .bold : .medium)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(RigButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 4)
        return AnyView(HStack(spacing: 10) {
            ZStack {
                if p.on || p.some {
                    shape.fill(p.enabled ? Theme.button : Rig.off)
                    if p.some { Rectangle().fill(Theme.onButton).frame(width: 11, height: 3) }
                    else { RigTick().stroke(Theme.onButton, style: StrokeStyle(lineWidth: 3, lineCap: .square, lineJoin: .miter)).frame(width: 11, height: 8) }
                } else { shape.fill(p.hover ? Rig.hover : .clear); shape.strokeBorder(p.enabled ? Rig.edge : Rig.off, lineWidth: 2) }
            }
            .frame(width: 22, height: 22)
            if let l = p.label { l }
        }
        .frame(minHeight: 26))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 38 : 46, h: CGFloat = p.small ? 20 : 24
        return AnyView(HStack(spacing: 10) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                if p.on { RoundedRectangle(cornerRadius: 4).fill(p.enabled ? Theme.button : Rig.off) } else { RoundedRectangle(cornerRadius: 4).strokeBorder(p.enabled ? Rig.edge : Rig.off, lineWidth: 2) }
                RoundedRectangle(cornerRadius: 2).fill(p.on ? Theme.onButton : p.enabled ? Rig.edge : Rig.off).frame(width: h - 9, height: h - 10).padding(5)
            }
            .frame(width: w, height: h)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 2) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 7) {
                        if let s = o.symbol { Icon(s, on: o.on, size: 18) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Rig.font(18, o.on ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.75) }
                    }
                    .foregroundStyle(o.on ? Rig.dark : Rig.ink)
                    .padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 34.d)
                    .background(o.on ? Rig.ink : Rig.raise).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView { AnyView(RigSlide(p: p)) }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(RigField(content: content, focused: focused)) }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(RigBlocks(value: p.value, mark: p.mark)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(RigLine(r: r)) }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        let loud = p.tone == .heat || p.tone == .strain
        return AnyView(Text(p.text).font(Rig.font(16, loud ? .bold : .medium)).foregroundStyle(loud ? Rig.dark : palette.ink2).lineLimit(1)
            .padding(.horizontal, loud ? 7 : 0).padding(.vertical, loud ? 1 : 0).background(loud ? Rig.ink : .clear, in: RoundedRectangle(cornerRadius: 3)))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(Rig.font(18)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(alignment: .leading, spacing: 6) {
                if let i = p.icon { Icon(i, size: 26) }
                Text(p.title).font(Rig.font(20, .bold))
                if !p.text.isEmpty { Text(p.text).font(Rig.font(18)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 8) }
            }
            .padding(.vertical, 24).frame(maxWidth: .infinity, alignment: .leading))
        case .trouble:
            return AnyView(told(p, "exclamationmark.triangle").padding(14).foregroundStyle(Rig.dark).environment(\.rigPale, true).background(Rig.ink, in: RoundedRectangle(cornerRadius: 6)))
        case .info: return AnyView(told(p, "info.circle"))
        }
    }
    @MainActor private func told(_ p: NoteParts, _ icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Icon(p.icon ?? icon, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).font(Rig.font(18, p.text.isEmpty && p.kind == .info ? .medium : .bold)).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(Rig.font(16)).foregroundStyle(p.kind == .trouble ? Rig.paleDim : palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            if let a = p.action { Spacer(minLength: 8); a }
        }
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            Icon(kit: p.icon, p.symbol, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(Rig.font(18, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(p.text).font(Rig.font(16)).foregroundStyle(palette.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Rig.ink).padding(.horizontal, 14).frame(height: 59.d).background(p.hover ? Rig.raise : Rig.plate))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(RigQuestion(q: q, close: close)) }
    /// It's said in the line at the foot of the window.
    @MainActor func undo(_ p: UndoParts) -> AnyView { AnyView(Color.clear.frame(width: 0, height: 0)) }
}

/// "Your light": the one color, picked by the player.
private struct RigLights: View {
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Your light", note: "One color, picked by you. It marks the heart, and where you are.")
            HStack(alignment: .top, spacing: 14) {
                ForEach(Rig.lights, id: \.hex) { l in
                    let on = l.hex == "FFC04A" ? store.accentHex.isEmpty || store.accentHex == l.hex : store.accentHex == l.hex
                    Button { store.buttonHex = ""; store.highlightHex = ""; store.accentHex = l.hex == "FFC04A" ? "" : l.hex } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 4).fill(Color(kit: l.hex)).frame(height: 34)
                                .overlay { if on { RigTick().stroke(Rig.dark, style: StrokeStyle(lineWidth: 3, lineCap: .square)).frame(width: 13, height: 9) } }
                                .overlay { if on { RoundedRectangle(cornerRadius: 7).strokeBorder(Color(kit: l.hex), lineWidth: 3).padding(-6) } }
                            Text(l.name).font(Rig.font(16, on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: 62).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 6).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading).glass(6)
    }
}
