import SwiftUI
import AppKit

/// Flip: clear plastic with its parts showing, pearl keys, a screen, and lit keys under it that say what the page can do.
struct FlipSkin: Skin {
    let id = "flip"

    var palette: Palette { ThemeStore.shared.contrast ? Clam.now.sharp : Clam.now.palette }
    let metrics: Metrics = {
        var m = Metrics(Clam.kit)
        m.row = 37; m.fileRow = 33; m.button = 31; m.field = 31; m.radius = 10; m.buttonRadius = 10; m.fieldRadius = 10; m.border = 1.5
        m.pad = 20; m.gap = 14; m.top = 0; m.boxed = false; m.wholeRows = true; m.iconScale = 1.35; m.fileDate = 88; m.fileSize = 74; m.fileKind = 94; m.preview = 118
        return m
    }()
    var systemFrame: Bool { !ThemeStore.shared.chromeOn }
    var ownFrame: Bool { true }
    var windowButtons: CGPoint? { CGPoint(x: 24, y: 28) }
    var ownShape: Bool { ThemeStore.shared.chromeOn }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let bold = [Font.Weight.semibold, .bold].contains(weight), heavy = [Font.Weight.heavy, .black].contains(weight)
        if design == .monospaced { return KitFont.font("MPLUS1Code-Medium", max(size, 12) * Face.scale) }
        switch size {
        case ..<13: return Clam.font(size < 12 ? 12 : 13, bold ? 7 : 5)
        case 13, 14: return Clam.font(14, heavy ? 8 : bold ? 7 : 5)
        case 15..<18: return Clam.font(15, bold || heavy ? 8 : 5)
        case 18..<24: return Clam.font(19, 8)
        case 24...30: return Clam.font(24, 8)
        default: return Clam.font(size, 8)
        }
    }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 0.35; s.dot = 1.5; s.halo = true; s.base = 0.72; s.top = 0.05
        switch place {
        case .home: s.width = 2.5; s.speed = 165; s.gap = 26
        case .heart: s.width = 3; s.speed = 165; s.gap = 32
        case .panel: s.width = 2.5; s.speed = 110; s.gap = 20; s.back = Clam.now.well
        case .strip, .chip: s.width = 2; s.speed = 88; s.gap = 14
        }
        return s
    }
    func beat(_ bpm: Double) -> Color { let p = Clam.now, b = Int(bpm.rounded()); return b < 100 ? p.calm : b < 140 ? p.busy : p.hard }

    var extras: [Extra] { [Extra(id: "flip.parts", title: "Show the parts inside", text: "Off makes the plastic solid.")] }
    func worn(_ on: Bool) { if on { DispatchQueue.main.async { FlipLook.settle() } } }
    var homeParts: [HomePart] { [HomePart(id: "day", title: "Last 24 hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent files")] }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(FlipShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(FlipHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(FlipHeart())
        case .apps: return AnyView(FlipApps())
        case .utilities: return AnyView(FlipTools())
        case .files, .place: return AnyView(FilesGate { FlipFiles() })
        default: return nil
        }
    }
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView? { AnyView(FlipSpace(p: p)) }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { AnyView(FlipSettings(p: p)) }
    @MainActor func choices() -> AnyView? { AnyView(FlipPlates()) }

    // MARK: Pieces

    /// Pages and sheets that aren't in the list down the side.
    private static let pictures = ["Settings": "settings", "Search": "search", "Help": "help", "Tidy Downloads": "tidy", "Processor": "processor", "Memory": "memory", "Heat": "sensors", "Disk": "storage", "Storage": "storage",
                                   "Battery": "battery", "Internet": "network", "Get a tap on your phone when Claude Code needs you": "phone"]
    @MainActor func head(_ p: HeadParts) -> AnyView {
        let name = p.kicker ?? p.title, icon = p.icon ?? Nav.all.first { $0.title == name }?.icon ?? Self.pictures[name] ?? "tools"
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            FlipTitle(icon: icon, title: name) { if let t = p.trailing { t } }.padding(.horizontal, -metrics.pad)
            VStack(alignment: .leading, spacing: 2) {
                if p.kicker != nil { Text(p.title).font(Clam.font(19, 8)).fixedSize(horizontal: false, vertical: true) }
                if let n = p.note, !n.isEmpty { Text(n).font(Clam.font(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.top, p.kicker == nil && (p.note ?? "").isEmpty ? 0 : 14)
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            Text(text).font(Clam.font(14, 8)).foregroundStyle(palette.ink)
            if let note { Text(note).font(Clam.font(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { FlipDots() })
        case .table: return AnyView(content.padding(.horizontal, -p.inset))
        case .pane: return AnyView(content.overlay(alignment: .top) { FlipDots() })
        case .group, .tile: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .bottom) { FlipDots().offset(y: 7) })
        case .cell: return AnyView(content.background(palette.raised, in: shape).overlay(shape.strokeBorder(palette.rule, lineWidth: 1.5)))
        case .need: return AnyView(content.background(Clam.needs, in: shape).overlay(shape.strokeBorder(palette.ink, lineWidth: 1.5)))
        case .float: return AnyView(content.background(palette.bg, in: shape).overlay(shape.strokeBorder(palette.ink, lineWidth: 1.5)).background { shape.fill(Color.black.opacity(0.35)).offset(x: 5, y: 5) })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? palette.pick : p.hover ? palette.hover : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(alignment: .bottom) { if !p.selected { FlipDots().padding(.horizontal, 10) } })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { FlipChevron().rotationEffect(.degrees(p.ascending ? -90 : 90)).scaleEffect(0.75) }
        }
        .font(Clam.font(13, p.sorted ? 8 : 7)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(FlipButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return AnyView(HStack(spacing: 10) {
            ZStack {
                shape.fill(p.on || p.some ? (p.enabled ? Theme.button : palette.track) : p.hover ? palette.hover : palette.raised); shape.strokeBorder(p.enabled ? palette.ink : palette.ink2, lineWidth: 1.5)
                if p.some { Capsule().fill(Theme.onButton).frame(width: 10, height: 3) }
                else if p.on { CheckMark().stroke(Theme.onButton, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).padding(5) }
            }
            .frame(width: 21, height: 21)
            if let l = p.label { l }
        }
        .frame(minHeight: 25))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 38 : 46, h: CGFloat = p.small ? 21 : 26
        return AnyView(HStack(spacing: 10) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                Capsule().fill(p.on ? (p.enabled ? Theme.button : palette.track) : palette.raised); Capsule().strokeBorder(p.enabled ? palette.ink : palette.ink2, lineWidth: 1.5)
                Circle().fill(palette.raised).overlay(Circle().strokeBorder(p.enabled ? palette.ink : palette.ink2, lineWidth: 1.5)).frame(width: h - 8, height: h - 8).padding(4)
            }
            .frame(width: w, height: h)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: o.on, size: 20) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Clam.font(14, o.on ? 8 : 7)).lineLimit(1).minimumScaleFactor(0.75) }
                    }
                    .foregroundStyle(palette.ink).padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 31.d).background(o.on ? palette.pick : palette.raised)
                    .overlay(alignment: .leading) { if o.id > 0 { Rectangle().fill(palette.ink).frame(width: 1.5) } }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .clipShape(shape).overlay(shape.strokeBorder(palette.ink, lineWidth: 1.5)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 18, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(palette.raised).overlay(alignment: .leading) { Rectangle().fill(p.enabled ? Clam.fill("aqua") : palette.track).frame(width: x + 9) }.clipShape(Capsule()).overlay(Capsule().strokeBorder(palette.ink, lineWidth: 1.5)).frame(height: 8)
                RoundedRectangle(cornerRadius: 7).fill(palette.raised).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(p.enabled ? palette.ink : palette.ink2, lineWidth: 1.5)).frame(width: 18, height: 20).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 9) / w) })
        }
        .frame(height: 24))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return AnyView(content.padding(.horizontal, 10).frame(minHeight: 31.d).background(palette.field, in: shape).overlay(shape.strokeBorder(palette.ink, lineWidth: focused ? 3 : 1.5)))
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        AnyView(FlipBar(value: p.value, mark: p.mark, fill: Clam.fill(p.tone == .strain ? "melon" : p.tone == .heat ? "peach" : p.tone == .progress ? "leaf" : "aqua"), tall: 12))
    }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(FlipLevel(r: r)) }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(Clam.font(13, p.tone == .plain ? 5 : 7)).foregroundStyle(p.tone == .strain ? palette.strain : p.tone == .heat ? palette.heat : palette.ink2).lineLimit(1)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(Clam.font(14)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(alignment: .leading, spacing: 5) {
                if let i = p.icon { Icon(i, size: 38) }
                Text(p.title).font(Clam.font(15, 8)).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(Clam.font(14)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 8) }
            }
            .padding(.vertical, 22).frame(maxWidth: .infinity, alignment: .leading))
        case .trouble, .info:
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous), loud = p.kind == .trouble
            return AnyView(HStack(alignment: .top, spacing: 12) {
                Icon(p.icon ?? (loud ? "exclamationmark.triangle" : "info.circle"), size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.title).font(Clam.font(14, p.text.isEmpty && !loud ? 5 : 7)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(Clam.font(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            }
            .padding(loud ? 12 : 0).background { if loud { shape.fill(Clam.trouble); shape.strokeBorder(palette.ink, lineWidth: 1.5) } })
        }
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 12) {
            Icon(kit: p.icon, p.symbol, size: 26)
            VStack(alignment: .leading, spacing: -1) {
                Text(p.title).font(Clam.font(14, 7)).lineLimit(1).minimumScaleFactor(0.8)
                Text(p.text).font(Clam.font(12)).foregroundStyle(palette.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).frame(height: 47.d).background(p.hover ? palette.pick : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(FlipQuestion(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            Text(p.text).font(Clam.font(14, 7)).foregroundStyle(palette.bg).fixedSize(horizontal: false, vertical: true)
            if let u = p.undo { Button("Undo", action: u).buttonStyle(.main).controlSize(.small) }
        }
        .padding(.horizontal, 16).frame(minHeight: 42).background(palette.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous)))
    }
}

/// "Show the parts inside" and the faceplate are drawn into one picture: when either changes, everything is drawn again.
enum FlipLook {
    private static var parts = Clam.parts
    static func settle() { if parts != Clam.parts { parts = Clam.parts; ThemeStore.shared.looks += 1 } }
}

/// Four faceplates.
private struct FlipPlates: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Faceplate", note: "The plastic, and the light behind the keys.")
            HStack(alignment: .top, spacing: 14) {
                ForEach(Clam.names, id: \.self) { n in
                    let p = Clam.plate(n), on = n == Clam.chosen
                    Button { Clam.chosen = n } label: {
                        VStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Clam.now.band).overlay { FlipTiny(p: p).padding(9) }.frame(height: 78)
                                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Clam.now.ink : Clam.now.rule, lineWidth: on ? 3 : 1.5) }
                            HStack(spacing: 7) {
                                Circle().fill(Clam.now.paper).overlay { Circle().strokeBorder(Clam.now.ink, lineWidth: 1.5) }.overlay { if on { Circle().fill(Clam.now.ink).padding(4) } }.frame(width: 16, height: 16)
                                Text(n).font(Clam.font(14, on ? 8 : 5)).foregroundStyle(Clam.now.ink).lineLimit(1).fixedSize()
                            }
                        }
                        .frame(maxWidth: 124).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
private struct FlipTiny: View {
    let p: Clam.Plate
    var body: some View {
        RoundedRectangle(cornerRadius: 10).fill(Color.white).overlay { RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: p.tint)) }.overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(p.deep, lineWidth: 1.5) }
            .overlay {
                VStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 5).fill(Clam.glass).overlay { RoundedRectangle(cornerRadius: 3).fill(Color(nsColor: Clam.kit.text("more", "faceplates", p.name, "bg").flatMap { NSColor(kit: $0) } ?? .white)).padding(2.5) }.frame(height: 26)
                    HStack(spacing: 3) { ForEach(0..<3, id: \.self) { i in Capsule().fill(i == 0 ? p.key : Color(kit: "#F1ECF4")).overlay { Capsule().strokeBorder(p.deep.opacity(0.6), lineWidth: 1) } } }.frame(height: 9)
                }
                .padding(6)
            }
            .frame(width: 74)
    }
}
