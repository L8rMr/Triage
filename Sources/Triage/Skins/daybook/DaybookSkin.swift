import SwiftUI
import AppKit

/// Daybook: a paper planner. A cloth cover, cream pages with dots, tabs down the edge, washi tape for headings, and two inks:
/// plum is the computer's, blue is yours. Evening turns the paper blue.
struct DaybookSkin: Skin {
    let id = "daybook"

    private static let own: Palette = {
        var p = Palette(DB.kit)
        p.side = DB.slip; p.edge = DB.edge; p.track = DB.rule; p.trackRaised = DB.rule; p.hover = DB.hover; p.ruleRaised = DB.rule
        p.onStrain = DB.onNeed; p.shade = DB.shade.opacity(0.18); p.windowEdge = DB.rule; p.shadow = DB.shade.opacity(0.4); p.folder = DB.ink; p.heat = DB.need
        p.series = [DB.plum, DB.yours, DB.c("ribbon"), DB.done, DB.soft]
        return p
    }()
    private static let clear: Palette = { var p = own; p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.edge; p.ruleRaised = p.edge; return p }()
    var palette: Palette { ThemeStore.shared.contrast ? Self.clear : Self.own }

    let metrics: Metrics = {
        var m = Metrics(DB.kit)
        m.row = 44; m.fileRow = 33; m.button = 30; m.field = 28; m.radius = 8; m.buttonRadius = 8; m.fieldRadius = 0; m.border = 1.2
        m.pad = 40; m.gap = 16; m.top = 28; m.boxed = false; m.widest = 1320; m.wholeRows = true; m.iconScale = 1.3; m.fileDate = 74; m.fileSize = 64; m.fileKind = 80; m.tallFilesHead = true
        return m
    }()
    var windowButtons: CGPoint? { CGPoint(x: 18, y: 23) }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let bold = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        if design == .monospaced { return .system(size: max(size, 12) * Face.scale, weight: weight, design: .monospaced) }
        switch size {
        case ..<13: return DB.round(size < 12 ? 11.5 : 13, bold)
        case 13, 14: return DB.round(14, bold)
        case 15..<18: return bold ? DB.serif(19, .medium) : DB.round(15)
        case 18..<22: return DB.serif(26)
        case 22...30: return DB.serif(34)
        default: return DB.serif(size, .light)
        }
    }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.old = 0.5; s.dot = 1.4; s.gap = 24; s.base = 0.74; s.top = 0.04
        switch place {
        case .home: s.width = 1.75; s.speed = 130
        case .heart: s.width = 2.1; s.speed = 150
        case .panel: s.width = 1.75; s.speed = 100
        case .strip, .chip: s.width = 1.5; s.speed = 55; s.gap = 8; s.endFade = 4
        }
        return s
    }
    func beat(_ bpm: Double) -> Color { DB.plum }

    var extras: [Extra] {
        [Extra(id: "daybook.line", title: "A line a day", text: "One line on Home, in your own hand. It stays on this Mac."), Extra(id: "daybook.drawings", title: "Drawings", text: "The pressed stems on the pages.")]
    }
    var homeParts: [HomePart] {
        [HomePart(id: "actions", title: "Speed Up, Free Up Space, Volume, and Sleep"), HomePart(id: "day", title: "Last 24 hours"), HomePart(id: "recent", title: "Recent files"), HomePart(id: "downloads", title: "Downloads")]
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(DBShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(DBHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(DBHeart())
        case .apps: return AnyView(DBApps())
        case .hardware: return AnyView(DBHardware())
        case .utilities: return AnyView(DBTools())
        case .files, .place: return AnyView(FilesGate { DBFiles() })
        default: return nil
        }
    }
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView? { AnyView(DBSpace(p: p)) }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { AnyView(DBSettings(p: p)) }
    @MainActor func choices() -> AnyView? { AnyView(DBCovers()) }
    @MainActor func backdrop() -> AnyView { AnyView(DBPaper()) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text(p.kicker ?? p.title).font(DB.serif(34)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if p.kicker != nil { Text(p.title).font(DB.serif(19, .medium)).fixedSize(horizontal: false, vertical: true) }
                if let n = p.note, !n.isEmpty { Text(n).font(DB.round(14)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t.padding(.top, 8) }
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 5) {
            DBTaped(text)
            if let note { Text(note).font(DB.round(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        let rule = Rectangle().fill(palette.rule).frame(height: 1)
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { rule })
        case .table: return AnyView(content.padding(.horizontal, -p.inset))
        case .pane: return AnyView(content.overlay(alignment: .top) { rule })
        case .group, .tile: return AnyView(content.padding(.horizontal, -p.inset))
        case .cell: return AnyView(content.background(DB.slip, in: RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.rule, lineWidth: 1)))
        case .need, .float:
            return AnyView(content.environment(\.onRaised, true).background { RoundedRectangle(cornerRadius: 6).fill(DB.slip).shadow(color: DB.shade.opacity(0.3), radius: p.kind == .float ? 16 : 2, y: p.kind == .float ? 10 : 1) })
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background { if p.selected { DBMark() } else if p.hover { DBMark(faint: true) } }.overlay(alignment: .bottom) { Rectangle().fill(p.selected ? .clear : palette.rule).frame(height: 1).padding(.horizontal, 10) })
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 4) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { DBChevron(color: palette.ink).rotationEffect(.degrees(p.ascending ? -90 : 90)).scaleEffect(0.8) }
        }
        .font(DB.round(12, p.sorted)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(DBButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
        return AnyView(HStack(spacing: 10) {
            ZStack {
                shape.fill(p.hover ? DB.hover : DB.slip); shape.strokeBorder(p.enabled ? DB.ink.opacity(0.8) : DB.edge, lineWidth: 1.5)
                if p.some { Capsule().fill(DB.yours).frame(width: 10, height: 2.6) }
                else if p.on { DBPenTick().stroke(DB.yours, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)) }
            }
            .frame(width: 19, height: 19)
            if let l = p.label { l }
        }
        .frame(minHeight: 24))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 36 : 44, h: CGFloat = p.small ? 20 : 24
        return AnyView(HStack(spacing: 10) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                Capsule().fill(p.on ? DB.done.opacity(p.enabled ? 0.55 : 0.25) : DB.slip); Capsule().strokeBorder(p.enabled ? DB.ink.opacity(0.75) : DB.edge, lineWidth: 1.4)
                Group { if p.on { Circle().fill(p.enabled ? DB.ink : DB.edge) } else { Circle().strokeBorder(p.enabled ? DB.ink.opacity(0.75) : DB.edge, lineWidth: 1.6) } }.frame(width: h - 10, height: h - 10).padding(5)
            }
            .frame(width: w, height: h)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: o.on, size: 18) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(DB.round(13, o.on)).lineLimit(1).minimumScaleFactor(0.75) }
                    }
                    .foregroundStyle(palette.ink).padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 28.d).background(o.on ? DB.hi : DB.slip)
                    .overlay(alignment: .leading) { if o.id > 0 { Rectangle().fill(DB.edge).frame(width: 1) } }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DB.edge, lineWidth: 1.2)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        AnyView(GeometryReader { g in
            let w = max(g.size.width - 18, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(DB.edge).frame(height: 1.4)
                Capsule().fill(p.enabled ? DB.yours : DB.edge).frame(width: x + 9, height: 3.5)
                Circle().fill(DB.slip).overlay(Circle().strokeBorder(p.enabled ? DB.yours : DB.edge, lineWidth: 2.5)).frame(width: 18, height: 18).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 9) / w) })
        }
        .frame(height: 24))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(DBField(content: content, focused: focused)) }
    /// How much is done is plum dashes along a dotted line; everything else is circles.
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        guard p.tone == .progress else { return AnyView(DBCircles(value: p.value, mark: p.mark, loud: p.tone != .reading)) }
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                DBDash().stroke(DB.edge, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 5]))
                DBDash().stroke(DB.plum, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 5])).frame(width: g.size.width * p.value)
            }
        }
        .frame(height: 10))
    }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(DBLevel(r: r)) }
    @MainActor func tag(_ p: TagParts) -> AnyView { AnyView(Text(p.text).font(DB.round(12, p.tone == .strain)).foregroundStyle(p.tone == .heat || p.tone == .strain ? DB.need : palette.ink2).lineLimit(1)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(DB.round(14)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(alignment: .leading, spacing: 6) {
                if let i = DB.art("sticker-cup") { Image(nsImage: i).resizable().scaledToFit().frame(width: 58).rotationEffect(.degrees(-5)).shadow(color: DB.shade.opacity(0.3), radius: 1, y: 1).accessibilityHidden(true) }
                Text(p.title).font(DB.serif(22)).fixedSize(horizontal: false, vertical: true)
                if !p.text.isEmpty { Text(p.text).font(DB.round(14)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 6) }
            }
            .padding(.vertical, 20).frame(maxWidth: .infinity, alignment: .leading))
        case .trouble, .info:
            return AnyView(HStack(alignment: .top, spacing: 12) {
                Icon(p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle" : "info.circle"), size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.title).font(DB.round(14, !(p.text.isEmpty && p.kind == .info))).foregroundStyle(p.kind == .trouble ? DB.need : palette.ink).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(DB.round(13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            Icon(kit: p.icon, p.symbol, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(DB.round(14, true)).lineLimit(1).minimumScaleFactor(0.8)
                Text(p.text).font(DB.round(12)).foregroundStyle(palette.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 50.d).background { if p.hover { DBMark(faint: true).padding(.horizontal, -6) } }.overlay(alignment: .bottom) { Rectangle().fill(palette.rule).frame(height: 1) })
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(DBQuestion(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            Text(p.text).font(DB.round(13)).fixedSize(horizontal: false, vertical: true)
            if let u = p.undo { Button("Undo", action: u).buttonStyle(.quiet) }
        }
        .foregroundStyle(palette.ink).padding(.horizontal, 18).frame(minHeight: 40).background { RoundedRectangle(cornerRadius: 6).fill(DB.slip).shadow(color: DB.shade.opacity(0.4), radius: 14, y: 8).shadow(color: DB.shade.opacity(0.3), radius: 1, y: 1) })
    }
}

private struct DBDash: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX + 2, y: r.midY)); $0.addLine(to: CGPoint(x: max(r.minX + 2, r.maxX - 2), y: r.midY)) } } }

/// The cover: five cloths. Only the cover changes, never the inks.
private struct DBCovers: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DBTaped("Cover")
            HStack(alignment: .top, spacing: 14) {
                ForEach(DB.covers, id: \.name) { c in
                    let on = c.name == DB.coverName
                    Button { DB.coverName = c.name } label: {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 4).fill(DB.cover(c.name)).overlay { Image(nsImage: DB.cloth).resizable(resizingMode: .tile) }.clipShape(RoundedRectangle(cornerRadius: 4))
                                .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 2).fill(DB.paper).frame(width: 26, height: 13).padding(.top, 14) }
                                .overlay(alignment: .bottomTrailing) { Rectangle().fill(DB.c("ribbon")).frame(width: 5, height: 10).offset(x: -9, y: 6) }
                                .frame(width: 46, height: 60).shadow(color: DB.shade.opacity(0.35), radius: 2, y: 1)
                            HStack(spacing: 5) {
                                Circle().strokeBorder(DB.edge, lineWidth: 1.4).background { if on { Circle().fill(DB.yours).padding(4) } }.frame(width: 15, height: 15)
                                Text(c.name).font(DB.round(12, on)).lineLimit(1).fixedSize()
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
