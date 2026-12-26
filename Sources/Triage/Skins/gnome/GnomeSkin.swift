import SwiftUI
import AppKit

/// Linux: a first-rate GNOME app on Ubuntu. A split view, boxed lists, one orange button a page, and the computer's heartbeat where a
/// music player keeps what's playing: at the bottom of the sidebar, on every page.
struct GnomeSkin: Skin {
    let id = "gnome"

    let metrics: Metrics = {
        var m = Metrics(Kit.of("gnome"))
        m.row = 54; m.fileRow = 38; m.button = 34; m.field = 34; m.radius = 9; m.buttonRadius = 9; m.fieldRadius = 9; m.buttonPad = 17
        m.pad = 24; m.gap = 12; m.top = 10; m.sidebar = 232; m.iconScale = 1.1; m.groupRow = 58; m.wholeRows = true
        return m
    }()
    static func paint(_ from: Palette) -> Palette {
        var p = from
        // icons and links are plain; the orange is for the one button, ticks, and switches
        p.fill = p.accent; p.accent = p.ink
        p.side = Gno.places; p.raised = Gno.menu; p.edge = Gno.checkOff; p.track = Gno.track; p.trackRaised = Gno.track; p.hover = Gno.hover
        p.pick = Gno.chosen; p.pickInk = p.ink; p.windowEdge = Gno.border; p.shadow = Color.black.opacity(0.18); p.shade = Gno.shade
        p.ruleRaised = p.rule; p.onStrain = .modes(.white, NSColor(Color(hex6: 0x36363A)))
        p.series = [Gno.vital("processor"), Gno.vital("memory"), Gno.vital("storage"), Gno.vital("heat"), Gno.vital("battery")]
        return p
    }
    let mine = GnomeSkin.paint(Palette(Kit.of("gnome")))
    let sharp = GnomeSkin.paint(Kit.of("gnome").sharp)
    var palette: Palette { ThemeStore.shared.contrast ? sharp : mine }

    /// On a Mac the system's own three stay, at the start of the sidebar's header.
    var windowButtons: CGPoint? { CGPoint(x: 14, y: 24) }
    var leastScale: CGFloat { 0.88 }
    /// Until there's room for three panes the folders fold away, and the sidebar lists them under Files.
    static var folded = false
    var showsPlaces: Bool { Self.folded }
    var homeParts: [HomePart] {
        [HomePart(id: "levels", title: "Storage and Memory"), HomePart(id: "actions", title: "Speed Up, Volume, and Sleep"), HomePart(id: "day", title: "Screen Time and Heart, 24 Hours"), HomePart(id: "downloads", title: "Downloads"), HomePart(id: "recent", title: "Recent Files")]
    }

    /// The platform's five steps: 11 points for nearly everything.
    static func size(_ s: CGFloat) -> CGFloat {
        switch s {
        case ..<11: return 11.5
        case ..<13: return 12.5
        case ..<17: return 14.5
        case 17..<19: return 17.5
        case 19..<28: return 20
        case 28...30: return 26.5
        default: return s
        }
    }
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let bold = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        return Gno.font(Self.size(size), bold: bold, mono: design == .monospaced)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        let big = place == .home || place == .heart
        s.width = 2; s.speed = big ? 150 : 95; s.gap = big ? 14 : 9; s.old = 0.4; s.dot = 0; s.base = 0.78; s.top = 0.06
        return s
    }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(GnomeShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(GnomeHome()) }
    @MainActor func page(_ r: Route) -> AnyView? {
        switch r {
        case .heart: return AnyView(GnomeHeart())
        case .utilities: return AnyView(GnomeTools())
        default: return nil
        }
    }
    @MainActor func panelHead() -> AnyView? { AnyView(GnomePanelTop().padding(.horizontal, min(16, metrics.pad))) }
    @MainActor func backdrop() -> AnyView { AnyView(palette.bg) }

    // MARK: Words with a job

    /// The page's name is in the header bar; here, only what it found.
    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.title).font(Gno.font(20, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let n = p.note, !n.isEmpty { Text(n).font(Gno.font(14.5)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t }
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 2) {
            Text(Gno.caps(text)).font(Gno.font(14.5, bold: true)).foregroundStyle(palette.ink).minimumScaleFactor(1)
            if let note { Text(note).font(Gno.font(12.5)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        let c: Color = p.tone == .good ? palette.good : p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : p.text == "Your call" ? palette.heat : p.text == "Can't be undone" ? palette.strain : palette.ink2
        return AnyView(Text(p.text).font(Gno.font(12.5, bold: true)).foregroundStyle(c).lineLimit(1))
    }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(HStack(spacing: 10) { GnomeRing(); Text(p.title).font(Gno.font(14.5)).foregroundStyle(palette.ink2) })
        case .empty:
            return AnyView(VStack(spacing: 8) {
                if let i = p.icon { Icon(i, size: 64).foregroundStyle(palette.ink2).opacity(0.7).padding(.bottom, 8) }
                Text(p.title.hasSuffix(".") ? String(p.title.dropLast()) : p.title).font(Gno.font(20, bold: true))
                if !p.text.isEmpty { Text(p.text).font(Gno.font(14.5)).foregroundStyle(palette.ink2) }
                if let a = p.action { a.padding(.top, 14) }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, 36).frame(maxWidth: .infinity))
        case .trouble, .info:
            return AnyView(HStack(alignment: .center, spacing: 12) {
                Icon(p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle" : "info.circle"), size: 16).foregroundStyle(p.kind == .trouble ? palette.strain : palette.ink2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.title).font(Gno.font(14.5)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(Gno.font(12.5)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                if let a = p.action { a }
            })
        }
    }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Text(p.text).font(Gno.font(14.5)).foregroundStyle(.white).lineLimit(1).padding(.leading, 12)
            if let u = p.undo {
                Button(action: u) { Text("Undo").font(Gno.font(14.5, bold: true)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 32).background(Color.white.opacity(0.14), in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain)
            }
            Button(action: p.close) { Icon("xmark", size: 14).foregroundStyle(.white).frame(width: 32, height: 32).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp("Close")
        }
        .padding(6).background { Capsule().fill(Gno.toast).shadow(color: Color.black.opacity(0.2), radius: 5, y: 2) })
    }

    // MARK: Surfaces

    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        switch p.kind {
        case .row: return AnyView(content.overlay(alignment: .bottom) { Rectangle().fill(palette.rule).frame(height: 1) })
        case .cell: return AnyView(content.gnomeCard(9))
        case .float:
            return AnyView(content.environment(\.onRaised, true).background { RoundedRectangle(cornerRadius: 15).fill(Gno.menu).shadow(color: Color.black.opacity(0.18), radius: 10, y: 3) }
                .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Gno.border)))
        default: return AnyView(content.padding(.horizontal, p.inset == 0 ? 14 : 0).environment(\.onRaised, true).gnomeCard())
        }
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? Gno.orange.opacity(0.25) : p.hover ? Gno.faint : Color.clear, in: RoundedRectangle(cornerRadius: 9)))
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { Icon(kit: p.ascending ? "up" : "down", "chevron.up", size: 11) }
        }
        .font(Gno.font(12.5, bold: true)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }
    @MainActor func fileIcon(_ kind: String, size: CGFloat) -> AnyView? {
        guard let img = kit.art("kind-\(kind).png") else { return nil }
        return AnyView(Image(nsImage: img).resizable().interpolation(.high).scaledToFit().frame(width: size + 4, height: size + 4))
    }

    // MARK: Controls

    @MainActor func button(_ p: ButtonParts) -> AnyView { AnyView(GnomeButton(p: p)) }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 6)
        return AnyView(HStack(spacing: 10) {
            ZStack {
                if p.on || p.some {
                    shape.fill(Theme.button).opacity(p.enabled ? 1 : 0.5)
                    if p.some { Capsule().fill(Theme.onButton).frame(width: 9, height: 2) }
                    else { CheckMark().stroke(Theme.onButton, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).padding(5) }
                } else {
                    shape.fill(p.hover ? Gno.hover : Color.clear)
                    shape.strokeBorder(Gno.checkOff, lineWidth: 2).opacity(p.enabled ? 1 : 0.5)
                }
            }
            .frame(width: 20, height: 20)
            if let l = p.label { l }
        }
        .frame(minHeight: 26))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 38 : 46, h: CGFloat = p.small ? 22 : 26
        return AnyView(HStack(spacing: 12) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                Capsule().fill(p.on ? Theme.button : Gno.checkOff)
                Circle().fill(Color.white).frame(width: h - 6, height: h - 6).padding(3)
            }
            .frame(width: w, height: h).opacity(p.enabled ? 1 : 0.5)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        AnyView(HStack(spacing: 2) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: o.on, size: 16) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(Gno.font(14.5, bold: true)).lineLimit(1).minimumScaleFactor(0.75) }
                    }
                    .foregroundStyle(palette.ink).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 28.d)
                    .background { if o.on { RoundedRectangle(cornerRadius: 6).fill(Gno.active).shadow(color: Color.black.opacity(0.1), radius: 2, y: 1) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(3).background(Gno.chosen, in: RoundedRectangle(cornerRadius: 9)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        let wide: CGFloat = p.small ? 18 : 24, tall: CGFloat = p.small ? 14 : 18
        return AnyView(GeometryReader { g in
            let w = max(g.size.width - wide, 1), x = w * CGFloat(p.value)
            ZStack(alignment: .leading) {
                Capsule().fill(Gno.track).frame(height: 6)
                Capsule().fill(p.enabled ? Gno.fill : Gno.checkOff).frame(width: x + wide / 2, height: 6)
                Capsule().fill(Color.white).overlay(Capsule().strokeBorder(Color.black.opacity(0.1))).shadow(color: Color.black.opacity(0.2), radius: 1.5, y: 1).frame(width: wide, height: tall).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(Double(($0.location.x - wide / 2) / w)) })
        }
        .frame(height: tall + 6))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 9)
        return AnyView(content.padding(.horizontal, 9).frame(minHeight: 34.d).background(Gno.chosen, in: shape).overlay { if focused { shape.strokeBorder(Gno.text.opacity(0.7), lineWidth: 2) } })
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView { AnyView(GnomeBar(value: p.value, color: p.tone == .strain ? palette.strain : p.tone == .heat ? palette.heat : Gno.fill, tall: p.raised ? 6 : 8, mark: p.mark)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(GnomeReading(r: r)) }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(spacing: 12) {
            Icon(kit: p.icon, p.symbol, size: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(Gno.font(14.5)).lineLimit(1).minimumScaleFactor(0.8)
                Text(p.text).font(Gno.font(12.5)).foregroundStyle(palette.ink2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Icon("chevron.right", size: 14).opacity(p.hover && p.pinned ? 0 : 0.75)
        }
        .foregroundStyle(palette.ink).padding(.horizontal, 12).frame(height: 47).background(p.hover ? Gno.faint : Color.clear))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(GnomeAlert(q: q, close: close)) }
}

// MARK: - Colors, letters, and grounds

enum Gno {
    private static func c(_ k: String, _ or: UInt32) -> Color { Kit.of("gnome").color(k, Color(hex6: or)) }
    static let border = c("border", 0xE0E0E1), hover = c("hover", 0xF0F0F0), chosen = c("chosen", 0xEBEBEB), over = c("buttonHover", 0xE0E0E1), held = c("buttonDown", 0xC2C2C3)
    static let track = c("track", 0xE0E0E1), checkOff = c("checkOff", 0x858588), shade = c("shade", 0x000006), view = c("view", 0xFFFFFF), bar = c("headerBar", 0xFFFFFF)
    static let places = c("places", 0xF3F3F5), dialog = c("dialog", 0xFAFAFB), menu = c("menu", 0xFFFFFF), toast = c("toast", 0x505053), side = c("sidebar", 0xEBEBED)
    static let orange = c("orange", 0xE95420), text = c("orangeText", 0xB93D10), warnBg = c("warnBg", 0xF9DEE0), surface = c("surface", 0xFFFFFF)
    /// Under the pointer in a boxed list.
    static let faint = Color.modes(NSColor(srgbRed: 0, green: 0, blue: 0.024, alpha: 0.035), NSColor(white: 1, alpha: 0.045))
    /// The chosen part of a toggle group.
    static let active = Color.modes(.white, NSColor(white: 1, alpha: 0.2))
    /// Bars and the pulse: orange, or the color you picked for highlights.
    static var fill: Color { let s = ThemeStore.shared; return s.accentHex.isEmpty && s.highlightHex.isEmpty ? orange : s.accent }

    /// One color for each vital, the same everywhere. It names the thing, not how it is.
    static func vital(_ id: String) -> Color {
        switch id {
        case "processor": return c("processor", 0x1C71D8)
        case "memory": return c("memory", 0x9141AC)
        case "storage", "disk": return c("storage", 0x1B7F91)
        case "heat": return c("heat", 0x8A5A33)
        case "battery": return c("battery", 0x1F8A54)
        case "network": return c("network", 0x5F7387)
        default: return fill
        }
    }
    static func icon(_ id: String) -> String { id == "heat" ? "sensors" : id }

    static func font(_ size: CGFloat, bold: Bool = false, mono: Bool = false) -> Font {
        .custom(mono ? "Ubuntu Sans Mono" : "Ubuntu", fixedSize: size * Face.scale).weight(bold ? .bold : .regular)
    }
    /// Titles and the names of groups have capitals on every word that counts.
    static func caps(_ s: String) -> String {
        guard !s.hasSuffix(".") else { return s }
        let small: Set<String> = ["a", "an", "and", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with", "bpm"]
        return s.split(separator: " ", omittingEmptySubsequences: false).enumerated().map { i, w in
            let word = String(w)
            if word.isEmpty || word == "bpm" || (i > 0 && small.contains(word)) || word.dropFirst().contains(where: { $0.isUppercase }) { return word }
            return word.prefix(1).uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }
}

private struct GnomeCardLook: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content.clipShape(shape).background {
            if scheme == .dark { shape.fill(Gno.surface); shape.strokeBorder(Color.black.opacity(0.14)) }
            else { shape.fill(Gno.surface).shadow(color: Color.black.opacity(0.10), radius: 2.5, y: 1); shape.strokeBorder(Color.black.opacity(0.04)) }
        }
    }
}
extension View {
    /// White, round, and lifted a hair: the ground of a card or a boxed list.
    func gnomeCard(_ radius: CGFloat = 12) -> some View { modifier(GnomeCardLook(radius: radius)) }
}

struct GnomeBar: View {
    let value: Double, color: Color
    var tall: CGFloat = 8
    var mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, v = CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Gno.track).frame(height: tall)
                Capsule().fill(color).frame(width: v > 0 ? max(tall, w * v) : 0, height: tall)
                if let m = mark { Capsule().fill(Theme.ink2).frame(width: 2, height: 4).offset(x: w * CGFloat(min(max(m, 0), 1)) - 1, y: tall / 2 + 4) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: mark == nil ? tall : tall + 12).accessibilityHidden(true)
    }
}

/// Under way: a ring that turns.
private struct GnomeRing: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: ThemeStore.shared.reduceMotion || Shots.active)) { t in
            Circle().trim(from: 0, to: 0.3).stroke(Theme.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) * 300))
                .background { Circle().stroke(Gno.track, lineWidth: 2.5) }
        }
        .frame(width: 15, height: 15).padding(1.5).accessibilityHidden(true)
    }
}

private struct GnomeButton: View {
    let p: ButtonParts
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9), main = p.kind == .main
        let tall: CGFloat = (p.small ? 26 : p.large ? 42 : 34).d
        let ink: Color = p.kind == .danger ? Theme.warn : main ? Theme.onButton : Theme.ink
        let ground: Color = main ? Theme.button : p.kind == .danger ? Gno.warnBg : p.kind == .quiet ? (p.pressed ? Gno.over : p.hover ? Gno.hover : Color.clear) : p.pressed ? Gno.held : p.hover ? Gno.over : Gno.chosen
        p.label.font(Gno.font(p.small ? 12.5 : 14.5, bold: true)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, p.kind == .quiet ? 6 : p.small ? 10 : 14).frame(minHeight: tall)
            .background { shape.fill(ground); if main && (p.hover || p.pressed) { shape.fill(p.pressed ? Color.black.opacity(0.2) : Color.white.opacity(0.1)) } }
            .overlay { if p.focused { RoundedRectangle(cornerRadius: 12).strokeBorder(Gno.text.opacity(0.7), lineWidth: 2).padding(-3) } }
            .opacity(p.on ? 1 : 0.5)
    }
}

/// A row of a boxed list: what it is, who's behind it, how full, and its value.
private struct GnomeReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        HStack(spacing: 12) {
            Icon(kit: Gno.icon(r.id), "circle", size: 16).foregroundStyle(Gno.vital(r.id))
            VStack(alignment: .leading, spacing: 0) {
                Text(r.name).font(Gno.font(14.5)).foregroundStyle(Theme.ink)
                if !r.who.isEmpty { Text(r.who).font(Gno.font(12.5)).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.8) }
            }
            Spacer(minLength: 8)
            GnomeBar(value: r.value, color: r.past == nil ? Gno.vital(r.id) : Theme.warn, mark: r.mark).frame(width: narrow ? 90 : 160)
            Text(r.amount + (r.past.map { ", " + $0 } ?? "") + (r.rest.isEmpty ? "" : " " + r.rest)).font(Gno.font(14.5, bold: true)).foregroundStyle(r.past == nil ? Theme.ink : Theme.warn)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).frame(width: 156, alignment: .trailing)
            Icon("chevron.right", size: 14).opacity(0.75)
        }
        .frame(minHeight: 56.d).padding(.horizontal, 14).background(hover ? Gno.faint : Color.clear).overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
        .padding(.horizontal, -14).onHover { hover = $0 }
    }
}

/// In the middle, centered, with two buttons of the same size and Cancel first.
private struct GnomeAlert: View {
    let q: Question
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Text(Gno.caps(q.title)).font(Gno.font(20, bold: true)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !q.text.isEmpty { Text(q.text).font(Gno.font(14.5)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
            if !q.rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(q.rows) { r in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.name).font(Gno.font(14.5))
                                if !r.note.isEmpty { Text(r.note).font(Gno.font(12.5)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                            }
                            Spacer(minLength: 8)
                            Text(r.amount).font(Gno.font(14.5, bold: true)).monospacedDigit().fixedSize()
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        if r.id != q.rows.last?.id { Rectangle().fill(Theme.stroke).frame(height: 1) }
                    }
                }
                .gnomeCard().padding(.top, 16)
            }
            if !q.list.isEmpty { ScrollView { Text(q.list).font(Gno.font(12.5)).foregroundStyle(Theme.ink2).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 130).padding(.top, 12) }
            HStack(spacing: 12) {
                Button(action: close) { face(q.cancel, false, false) }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
                ForEach(q.answers.indices, id: \.self) { i in
                    let a = q.answers[i], main = i == q.answers.count - 1
                    // a button that can't be taken back never answers Return
                    if main && !a.danger { Button(action: a.run) { face(a.label, true, false) }.buttonStyle(.plain).keyboardShortcut(.defaultAction) }
                    else { Button(action: a.run) { face(a.label, false, a.danger) }.buttonStyle(.plain) }
                }
            }
            .padding(.top, 24)
        }
        .foregroundStyle(Theme.ink, Theme.ink2, Theme.ink3).padding(.top, 30).padding([.horizontal, .bottom], 24).frame(width: q.answers.count > 1 ? 520 : 424)
        .background { RoundedRectangle(cornerRadius: 18).fill(Gno.dialog).shadow(color: Color.black.opacity(0.22), radius: 12, y: 3) }.overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Gno.border))
    }
    private func face(_ words: String, _ main: Bool, _ red: Bool) -> some View {
        Text(words).font(Gno.font(14.5, bold: true)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(main ? Theme.onButton : red ? Theme.warn : Theme.ink)
            .padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 44).background(main ? Theme.button : red ? Gno.warnBg : Gno.chosen, in: RoundedRectangle(cornerRadius: 12)).contentShape(Rectangle())
    }
}

/// The number, then the word, then the pulse with a breath of its own color under it.
private struct GnomePanelTop: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(Int(monitor.bpm.rounded())) bpm").font(Gno.font(14.5, bold: true)).monospacedDigit().foregroundStyle(Theme.ink)
                Text(Beats.word(monitor.bpm)).font(Gno.font(14.5)).foregroundStyle(Theme.ink2)
                Spacer(minLength: 0)
                Icon("chevron.right", size: 14).foregroundStyle(Theme.ink).opacity(0.75)
            }
            GnomePulse(bpm: monitor.bpm, place: .panel).frame(height: 56).padding(.horizontal, -16)
        }
    }
}
struct GnomePulse: View {
    let bpm: Double, place: PulseStyle.Place
    var body: some View {
        PulseLine(bpm: bpm, color: Gno.fill, place: place).background {
            GeometryReader { g in
                LinearGradient(colors: [Gno.fill.opacity(0.13), Gno.fill.opacity(0.03)], startPoint: .top, endPoint: .bottom).frame(height: g.size.height * 0.22 + 1).offset(y: g.size.height * 0.78)
            }
        }
    }
}
