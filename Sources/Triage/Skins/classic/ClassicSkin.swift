import SwiftUI
import AppKit

/// Colors the kit has no name for: one for each reading, as the first Triage had them. Light is the old light Triage, with words made
/// dark enough to read.
enum Cl {
    static func two(_ light: String, _ dark: String) -> Color { .modes(NSColor(kit: light) ?? .gray, NSColor(kit: dark) ?? .gray) }
    static let cpu = two("#2F6FDB", "#5A82B3"), memory = two("#7C4DDB", "#B5B1D8"), network = two("#D9822B", "#F3A257"), heat = two("#B98200", "#FFDD00")
    /// Screen time's purple and the Mac's own blue, on Home only.
    static let screen = Color(hex6: 0x7C5CFF), mac = two("#1E7FD0", "#2FA8FF")

    /// The monitor is black in light and dark alike, so its colors never change.
    static let gray = Color(hex6: 0x9A9FA6)
    static func lit(_ bpm: Double) -> Color { let b = Int(bpm.rounded()); return Color(hex6: b < 100 ? 0x00B49B : b < 140 ? 0xF3A257 : 0xF15A30) }

    /// Resting and Active are this look's words for a calm heart. The other two are the same as everywhere, and change where the color does.
    static func word(_ bpm: Double) -> String { let b = Int(bpm.rounded()); return b < 80 ? "Resting" : b < 100 ? "Active" : Beats.word(bpm) }
    /// How much bigger things around words have to be when the words are.
    static var grow: CGFloat { max(1, Face.scale) }
    static func dot(_ s: String) -> String { s.isEmpty || ".?!:".contains(s.last ?? ".") ? s : s + "." }
}

/// Triage as it first was: a rail of icons, the heart in a pill at the top, and a card for everything.
struct ClassicSkin: Skin {
    let id = "classic"
    private static let usual: Metrics = {
        var m = Metrics(Kit.of("classic"))
        m.fileRow = 28; m.button = 28; m.field = 30; m.radius = 16; m.buttonRadius = 10; m.fieldRadius = 9; m.buttonPad = 12
        m.pad = 28; m.top = 36; m.gap = 14; m.sidebar = 84; m.widest = .infinity; m.toolTile = 250; m.groupRow = 56; m.factBox = 300; m.wholeRows = true; m.tallFilesHead = true; m.snugPanes = true; m.fileDate = 88; m.fileSize = 78
        return m
    }()
    /// With larger text a file's name needs the room its kind took.
    private static let large: Metrics = { var m = usual; m.fileKind = 0; return m }()
    var metrics: Metrics { ThemeStore.shared.textScale > 1.12 ? Self.large : Self.usual }
    private static let colors: Palette = {
        var p = Palette(Kit.of("classic"))
        p.ink = Cl.two("#101820", "#E6EBF8"); p.ink2 = Cl.two("#55606C", "#929EB8"); p.ink3 = Cl.two("#65707C", "#7E8BA6")
        p.track = Cl.two("#1018201A", "#FFFFFF17"); p.trackRaised = p.track; p.hover = Cl.two("#1018200D", "#FFFFFF0D"); p.ruleRaised = p.rule
        p.series = [Cl.cpu, Cl.memory, Cl.network, p.good, Cl.heat]
        return p
    }()
    private static let sharp: Palette = { var p = colors; p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.edge; p.ruleRaised = p.edge; return p }()
    var palette: Palette { ThemeStore.shared.contrast ? Self.sharp : Self.colors }
    var asBefore: Bool { true }
    /// Where macOS puts them by itself. Said out loud, because the look worn before this one may have moved them.
    var windowButtons: CGPoint? { CGPoint(x: 9, y: 14) }
    var homeParts: [HomePart] {
        [HomePart(id: "vitals", title: "Heart, Storage, and Memory"), HomePart(id: "day", title: "Screen time and heart, last 24 hours"), HomePart(id: "mac", title: "Up and running, your Mac, hungriest, and battery"),
         HomePart(id: "recent", title: "Recent files"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "pinned", title: "Jump to")]
    }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font { .system(size: max(10, size) * Face.scale, weight: weight, design: design) }
    func beatWord(_ bpm: Double) -> String { Cl.word(bpm) }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.width = 1.6; s.old = 0.35; s.halo = true; s.dot = 1.25
        switch place {
        case .heart: s.gap = 24
        case .chip: s.width = 1.4; s.gap = 7
        case .panel: s.gap = 16; s.back = Cl.two("#1018200D", "#00000040")
        default: s.gap = 18
        }
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(ClShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(ClHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(ClHeart())
        case .hardware: return AnyView(ClHardware())
        case .apps: return AnyView(ClApps())
        default: return nil
        }
    }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { AnyView(ClSpace(p: p)) }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { AnyView(ClSettings(p: p)) }

    // MARK: Pieces

    @MainActor func head(_ p: HeadParts) -> AnyView {
        // the page's name is its title; what it found, and the note, are the line below
        let said = [p.kicker == nil ? nil : p.title, p.note].compactMap { $0 }.filter { !$0.isEmpty }
        let under = said.count > 1 ? said.map(Cl.dot).joined(separator: " ") : said.first ?? ""
        let title = p.kicker ?? p.title
        let tool = ToolID.allCases.first { p.icon == nil ? $0.title == title : $0.kit == p.icon }
        let symbol = tool?.symbol ?? (p.icon == nil ? nil : "wrench.and.screwdriver.fill")
        return AnyView(ClTitle(title: title, under: under, symbol: symbol, trailing: p.trailing))
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 2) {
            Text(text.uppercased()).font(.ui(size: 11, weight: .semibold)).kerning(0.8).foregroundStyle(palette.ink2)
            if let note { Text(note).font(.ui(size: 12)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        if p.kind == .row { return AnyView(content.overlay(alignment: .bottom) { Hairline() }) }
        return AnyView(ClCard(content: content, p: p))
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? palette.pick : p.hover ? palette.hover : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous)))
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 3) {
            Text(p.title.uppercased()).kerning(0.6).lineLimit(1).minimumScaleFactor(0.7)
            if p.sorted { Image(systemName: p.ascending ? "chevron.up" : "chevron.down").font(.ui(size: 8, weight: .bold)) }
        }
        .font(.ui(size: 10, weight: .semibold)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }
    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(ClButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let lit = p.on || p.some
        return AnyView(HStack(spacing: 8) {
            Image(systemName: p.some ? "minus.square.fill" : p.on ? "checkmark.square.fill" : "square").font(.system(size: 17))
                .foregroundStyle(!p.enabled ? palette.ink3 : lit ? Theme.button : p.hover ? palette.ink : palette.ink2)
            if let l = p.label { l }
        }
        .frame(minHeight: 24))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 30 : 38, h: CGFloat = p.small ? 18 : 22
        return AnyView(HStack(spacing: 8) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                Capsule().fill(p.on ? Theme.button : Cl.two("#8A95A1", "#4A5A80"))
                Circle().fill(.white).frame(width: h - 4, height: h - 4).padding(2)
            }
            .frame(width: w, height: h).opacity(p.enabled ? 1 : 0.45)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 2) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 5) {
                        if let s = o.symbol { Image(systemName: s).font(.system(size: p.iconOnly ? 14 : 11, weight: .semibold)) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(.ui(size: 12, weight: o.on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .foregroundStyle(o.on ? palette.pickInk : palette.ink2)
                    .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 26.d)
                    .background {
                        if o.on {
                            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.pick)
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.rule, lineWidth: 1)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        let knob: CGFloat = p.small ? 14 : 20
        return AnyView(GeometryReader { g in
            let w = max(g.size.width - knob, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(palette.track).frame(height: 4)
                Capsule().fill(p.enabled ? Theme.button : palette.ink3).frame(width: x + knob / 2, height: 4)
                Circle().fill(.white).overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5)).frame(width: knob, height: knob).opacity(p.enabled ? 1 : 0.6).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - knob / 2) / w) })
        }
        .frame(height: knob + 4))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(ClField(content: content, focused: focused)) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let fill: Color = p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : Theme.accent
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.track).frame(height: 6)
                Capsule().fill(fill).frame(width: p.value > 0 ? max(6, g.size.width * p.value) : 0, height: 6)
                if let m = p.mark { Capsule().fill(palette.ink2).frame(width: 2, height: 12).offset(x: g.size.width * min(max(m, 0), 1) - 1) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(.ui(size: 13)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(spacing: 8) {
                Image(systemName: p.icon ?? "tray").font(.system(size: 30)).foregroundStyle(palette.ink3)
                Text(p.title).font(.ui(size: 14, weight: .semibold)).multilineTextAlignment(.center)
                if !p.text.isEmpty { Text(p.text).font(.ui(size: 12)).foregroundStyle(palette.ink2).multilineTextAlignment(.center).frame(maxWidth: 380) }
                if let a = p.action { a.padding(.top, 4) }
            }
            .fixedSize(horizontal: false, vertical: true).padding(24).frame(maxWidth: .infinity))
        case .trouble, .info:
            return AnyView(HStack(alignment: .top, spacing: 12) {
                Image(systemName: p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle.fill" : "info.circle.fill")).font(.system(size: 16)).foregroundStyle(p.kind == .trouble ? palette.strain : Theme.accent).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.ui(size: 13, weight: p.text.isEmpty && p.kind == .info ? .regular : .semibold)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(.ui(size: 12)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        let c: Color = p.tone == .good ? palette.good : p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : palette.ink2
        return AnyView(Text(p.text).font(.ui(size: 10, weight: .semibold)).lineLimit(1).foregroundStyle(c).padding(.horizontal, 8).padding(.vertical, 3).background(c.opacity(0.14), in: Capsule()))
    }
    @MainActor func tile(_ p: TileParts) -> AnyView { AnyView(ClToolCard(p: p)) }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(ClDialog(q: q, close: close)) }
    /// The two ways to add a place, under the folders. A bigger text size makes them smaller before it cuts them.
    @MainActor func place(_ p: PlaceParts) -> AnyView? {
        guard p.kind == .add else { return nil }
        return AnyView(HStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 12))
            Text(p.name).font(.ui(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .foregroundStyle(palette.ink2).padding(.horizontal, 10).frame(height: 34)
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(palette.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))).contentShape(Rectangle()))
    }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        // near black in light and dark, as it always was
        AnyView(HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex6: 0x00B49B))
            Text(p.text).font(.ui(size: 13)).foregroundStyle(Color(hex6: 0xF2F5FA)).lineLimit(2)
            if let u = p.undo {
                Button(action: u) {
                    Text("Undo").font(.ui(size: 12, weight: .semibold)).foregroundStyle(Color(hex6: 0x051230)).padding(.horizontal, 12).padding(.vertical, 5).background(Color(hex6: 0x00B49B), in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color(hex6: 0x03070F, 0.92), in: Capsule()).overlay(Capsule().strokeBorder(Color(hex6: 0x1A2D52), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6).padding(.horizontal, 20))
    }
}

// MARK: - How they're drawn

private struct ClRoomKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private struct ClTallKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Room over a card's first heading, on Settings.
    var clRoom: CGFloat { get { self[ClRoomKey.self] } set { self[ClRoomKey.self] = newValue } }
    /// The search field in the bar is bigger than a field on a page.
    var clTall: Bool { get { self[ClTallKey.self] } set { self[ClTallKey.self] = newValue } }
}

/// The flat card: corners of 16, and a thin line around it.
struct ClPlate: View {
    var radius: CGFloat = 16
    var line: Color? = nil
    var body: some View {
        let c = Skins.current.palette, shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(c.raised).overlay(shape.strokeBorder(line ?? c.rule, lineWidth: 1)).accessibilityHidden(true)
    }
}
extension View {
    func clPlate(_ radius: CGFloat = 16) -> some View { environment(\.onRaised, true).background { ClPlate(radius: radius) } }
}
private struct ClCard: View {
    let content: AnyView, p: CardParts
    @Environment(\.clRoom) private var room
    var body: some View {
        let float = p.kind == .float, c = Skins.current.palette
        let radius: CGFloat = p.kind == .cell || p.radius < 12 ? min(12, p.radius) : 16
        content
            .padding(.horizontal, p.kind == .table && p.inset == 0 ? 14 : 0).padding(.top, p.kind == .group ? room : 0).padding(.bottom, p.kind == .group ? room / 2 : 0)
            .environment(\.onRaised, true)
            .background {
                if float { ClPlate(radius: radius, line: c.windowEdge).shadow(color: c.shadow, radius: 20, y: 10) }
                else { ClPlate(radius: radius, line: p.kind == .need ? Theme.accent.opacity(0.4) : nil) }
            }
    }
}

struct ClTitle: View {
    let title: String
    var under = ""
    var symbol: String? = nil
    var trailing: AnyView? = nil
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
                    .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ui(size: 26, weight: .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !under.isEmpty { Text(under).font(.ui(size: 13)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

/// Words in the button color on a wash of it. The page's one main button is filled.
private struct ClButton: View {
    let p: ButtonParts
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: p.small ? 8 : 10, style: .continuous)
        let main = p.kind == .main, quiet = p.kind == .quiet, tone: Color = p.kind == .danger ? Theme.warn : quiet ? Theme.accent : Theme.button
        let tall: CGFloat = p.small ? 24 : p.large ? 34 : 28
        p.label.font(.ui(size: p.small ? 12 : 13, weight: main ? .semibold : .medium)).lineLimit(1)
            .foregroundStyle(!p.on ? Theme.ink3 : main ? Theme.onButton : tone)
            .padding(.horizontal, quiet ? 3 : p.small ? 10 : 12).frame(minHeight: tall.d)
            .background {
                if !p.on { if !quiet { shape.fill(Theme.ink.opacity(0.06)) } }
                else if main { shape.fill(Theme.button).brightness(p.pressed ? -0.1 : p.hover ? 0.05 : 0) }
                else { shape.fill(tone.opacity(quiet ? (p.pressed ? 0.16 : p.hover ? 0.08 : 0) : p.pressed ? 0.28 : p.hover ? 0.2 : 0.14)) }
            }
            .overlay { if p.focused { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2).padding(-3) } }
    }
}

private struct ClField: View {
    let content: AnyView, focused: Bool
    @Environment(\.clTall) private var tall
    var body: some View {
        let c = Skins.current.palette, shape = RoundedRectangle(cornerRadius: tall ? 10 : 9, style: .continuous)
        content.padding(.horizontal, tall ? 12 : 10).frame(minHeight: (tall ? 36 : 30).d).background(c.field, in: shape)
            .overlay(shape.strokeBorder(focused ? Theme.accent : c.rule, lineWidth: focused ? 1.5 : 1))
    }
}

/// A tool on the Tools page: its icon on a wash of the accent, its name, and what it does in full.
private struct ClToolCard: View {
    let p: TileParts
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: p.symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 40, height: 40)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
            Text(p.title).font(.ui(size: 14, weight: .semibold)).lineLimit(1)
            Text(ToolID.allCases.first { $0.title == p.title }?.blurb ?? Cl.dot(p.text)).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, minHeight: 152 * Cl.grow, alignment: .topLeading)
        .background { ClPlate(radius: 14, line: p.hover ? Theme.accent.opacity(0.45) : nil) }
        .overlay(alignment: .topTrailing) { if p.pinned, !p.hover, p.icon != "space" { Image(systemName: "pin.fill").font(.ui(size: 11)).foregroundStyle(Theme.accent).padding(6).accessibilityHidden(true) } }
        .padding(.bottom, 8)
    }
}

/// A question. Return presses the last answer, and Escape cancels.
private struct ClDialog: View {
    let q: Question
    let close: () -> Void
    var body: some View {
        let c = Skins.current.palette
        VStack(alignment: .leading, spacing: 0) {
            Text(q.title).font(.ui(size: 18, weight: .bold)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
            if !q.rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(q.rows) { r in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack { Text(r.name); Spacer(minLength: 8); Text(r.amount).monospacedDigit() }.font(.ui(size: 13, weight: .semibold))
                            if !r.note.isEmpty { Text(r.note).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { if r.id != q.rows.first?.id { Hairline().padding(.horizontal, 12) } }
                    }
                }
                .background(c.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(c.rule, lineWidth: 1)).padding(.bottom, 14)
            }
            if !q.text.isEmpty { Text(q.text).font(.ui(size: 13)).foregroundStyle(q.rows.isEmpty ? Theme.ink2 : Theme.ink).fixedSize(horizontal: false, vertical: true) }
            if !q.list.isEmpty {
                ScrollView { Text(q.list).font(.ui(size: 12)).foregroundStyle(Theme.ink2).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 130).padding(.top, 12)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                ForEach(q.answers.indices, id: \.self) { i in
                    if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                    else { Button(q.answers[i].label, action: q.answers[i].run) }
                }
            }
            .padding(.top, 20)
        }
        .padding(22).frame(width: 460).fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Theme.ink, Theme.ink2, Theme.ink3)
        .background { ClPlate(radius: 18, line: c.windowEdge).shadow(color: c.shadow, radius: 24, y: 14) }
    }
}
