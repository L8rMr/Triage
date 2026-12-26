import SwiftUI
import AppKit

// How every piece looks when a skin says nothing about it: plain, flat, and drawn only from the palette and the metrics.
// A new skin starts here and replaces what its era did differently.

extension Skin {
    var kit: Kit { Kit.of(id) }
    var palette: Palette { ThemeStore.shared.contrast ? kit.sharp : kit.palette }
    var metrics: Metrics { kit.metrics }
    var native: Bool { false }
    var asBefore: Bool { native }
    var systemFrame: Bool { true }
    var ownFrame: Bool { false }
    var glows: Bool { false }
    var solidPick: Bool { false }
    var windowButtons: CGPoint? { nil }
    var ownShape: Bool { false }
    var extras: [Extra] { [] }
    var folderIcon: String { "folder" }
    var showsPlaces: Bool { false }
    var leastScale: CGFloat { 1 }
    func heard(_ m: SystemMonitor) {}
    func worn(_ on: Bool) {}
    var homeParts: [HomePart] {
        [("clock", "Clock"), ("vitals", "Vitals"), ("disk", "Disk"), ("topapps", "Top apps"), ("downloads", "Downloads"), ("pinned", "Pinned"), ("recent", "Recent files")].map { HomePart(id: $0.0, title: $0.1) }
    }

    /// The kit's fonts, by family name. "system" is macOS's own.
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let heavy = [Font.Weight.semibold, .bold, .heavy, .black].contains(weight)
        let name = kit.text("fonts", design == .monospaced ? "mono" : heavy ? "bold" : "body") ?? "system"
        let s = size * Face.scale
        if name == "system" { return .system(size: s, weight: weight) }
        if name == "system-mono" { return .system(size: s, weight: weight, design: .monospaced) }
        return .custom(name, size: s).weight(weight)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.width = kit.number("pulse", "width", or: 2) * (place == .home || place == .heart ? 1 : 0.8)
        s.gap = kit.number("pulse", "gap", or: 20); s.old = Double(kit.number("pulse", "old", or: 0.45)); s.glow = kit.number("pulse", "glow", or: 0)
        if place == .heart, let g = kit.text("pulse", "grid") { s.grid = g.hasPrefix("#") ? NSColor(kit: g).map { Color(nsColor: $0) } : kit.color(g) }
        s.speed = place == .home || place == .heart ? 165 : 110
        return s
    }

    func beat(_ bpm: Double) -> Color { let b = Int(bpm.rounded()); return b < 100 ? palette.good : b < 140 ? palette.heat : palette.strain }

    func beatWord(_ bpm: Double) -> String { Beats.word(bpm) }

    // MARK: The window

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(PlainShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(WorkbenchHome()) }
    @MainActor func page(_ r: Route) -> AnyView? { nil }
    @MainActor func spaceFacts(_ p: SpaceFacts) -> AnyView? { nil }
    @MainActor func settings(_ p: SettingsParts) -> AnyView? { nil }
    @MainActor func choices() -> AnyView? { nil }
    @MainActor func panel() -> AnyView? { nil }
    @MainActor func panelHead() -> AnyView? { nil }
    @MainActor func space(_ p: SpaceParts) -> AnyView? { nil }
    @MainActor func disk(_ p: DiskParts) -> AnyView? { nil }
    @MainActor func picked(_ name: AnyView, _ on: Bool) -> AnyView { name }
    @MainActor func place(_ p: PlaceParts) -> AnyView? { nil }
    @MainActor func fileIcon(_ kind: String, size: CGFloat) -> AnyView? { nil }
    @MainActor func extra(_ place: ExtraPlace) -> AnyView? { nil }
    @MainActor func backdrop() -> AnyView { AnyView(palette.bg) }
    @MainActor func veil() -> AnyView? { nil }

    // MARK: The pieces

    @MainActor func hero(_ p: HeroParts) -> AnyView { AnyView(PlainHero(p: p)) }
    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                if let k = p.kicker { Text(k).font(.ui(size: 14)).foregroundStyle(palette.ink2) }
                Text(p.title).font(.ui(size: p.big ? 30 : 24, weight: .semibold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let n = p.note, !n.isEmpty { Text(n).font(.ui(size: 13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let t = p.trailing { t }
        })
    }
    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            Text(text).font(.ui(size: 15, weight: .semibold)).foregroundStyle(palette.ink)
            if let note { Text(note).font(.ui(size: 12)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        if p.kind == .row { return AnyView(content.overlay(alignment: .bottom) { Hairline() }) }
        let shape = RoundedRectangle(cornerRadius: min(p.radius, metrics.radius), style: .continuous)
        return AnyView(content.padding(.horizontal, p.kind == .table && p.inset == 0 ? 14 : 0).background(palette.raised, in: shape).overlay(shape.strokeBorder(palette.rule, lineWidth: metrics.border)).environment(\.onRaised, true))
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? palette.pick : p.hover ? palette.hover : .clear, in: RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)))
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 4) {
            Text(p.title).lineLimit(1).minimumScaleFactor(0.8)
            if p.sorted { Text(p.ascending ? "↑" : "↓") }
        }
        .font(.ui(size: 12, weight: p.sorted ? .semibold : .regular)).foregroundStyle(p.sorted ? palette.ink : palette.ink2))
    }

    @MainActor func button(_ p: ButtonParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: metrics.buttonRadius, style: .circular)
        let h = (p.small ? metrics.button - 6 : p.large ? metrics.button + 6 : metrics.button) * ThemeStore.shared.densityScale
        if p.kind == .quiet {
            return AnyView(p.label.font(.ui(size: p.small ? 12 : 13, weight: .semibold)).foregroundStyle(p.on ? Theme.accent : palette.ink3).underline(p.hover))
        }
        let main = p.kind == .main
        let fill: Color = !p.on ? (main ? palette.track : .clear) : main ? Theme.button : p.pressed ? palette.pick : p.hover ? palette.hover : palette.button
        let ink: Color = !p.on ? palette.ink3 : main ? Theme.onButton : palette.buttonInk
        return AnyView(p.label.font(.ui(size: p.small ? 12 : 13, weight: .semibold)).lineLimit(1).foregroundStyle(ink)
            .padding(.horizontal, p.small ? 10 : metrics.buttonPad).frame(minHeight: h)
            .background(fill, in: shape)
            .overlay { if !main { shape.strokeBorder(p.on ? palette.edge : palette.track, lineWidth: metrics.border) } }
            .brightness(main && p.pressed ? -0.1 : main && p.hover ? 0.05 : 0)
            .overlay { if p.focused { RoundedRectangle(cornerRadius: metrics.buttonRadius + 4, style: .circular).strokeBorder(palette.ink, lineWidth: 2).padding(-4) } })
    }
    @MainActor func check(_ p: CheckParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: min(5, metrics.radius), style: .continuous)
        return AnyView(HStack(spacing: 8) {
            ZStack {
                if p.on || p.some {
                    shape.fill(p.enabled ? Theme.button : palette.track)
                    if p.some { Capsule().fill(Theme.onButton).frame(width: 8, height: 2) }
                    else { CheckMark().stroke(Theme.onButton, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).padding(4.5) }
                } else { shape.strokeBorder(p.hover ? palette.ink2 : palette.edge, lineWidth: 1.5) }
            }
            .frame(width: 18, height: 18)
            if let l = p.label { l }
        }
        .frame(minHeight: 24))
    }
    @MainActor func toggle(_ p: SwitchParts) -> AnyView {
        let w: CGFloat = p.small ? 32 : 40, h: CGFloat = p.small ? 19 : 24, knob = h - 8
        return AnyView(HStack(spacing: 8) {
            if let l = p.label { l }
            ZStack(alignment: p.on ? .trailing : .leading) {
                if p.on { Capsule().fill(p.enabled ? Theme.button : palette.track) } else { Capsule(style: .circular).strokeBorder(p.enabled ? palette.edge : palette.track, lineWidth: 1.5) }
                Circle().fill(p.on ? Theme.onButton : p.enabled ? palette.edge : palette.track).frame(width: knob, height: knob).padding(4)
            }
            .frame(width: w, height: h)
        })
    }
    @MainActor func choice(_ p: ChoiceParts) -> AnyView {
        let r = max(0, metrics.buttonRadius - 3)
        return AnyView(HStack(spacing: 0) {
            ForEach(p.options) { o in
                Button(action: o.pick) {
                    HStack(spacing: 6) {
                        if let s = o.symbol { Icon(s, on: o.on).font(.ui(size: 13)) }
                        if !p.iconOnly || o.symbol == nil { Text(o.label).font(.ui(size: 13, weight: o.on ? .semibold : .medium)).lineLimit(1) }
                    }
                    .foregroundStyle(o.on ? palette.pickInk : palette.ink2)
                    .padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: (metrics.button - 6) * ThemeStore.shared.densityScale)
                    .background(o.on ? palette.pick : .clear, in: RoundedRectangle(cornerRadius: r, style: .circular))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(o.label).accessibilityLabel(o.label).accessibilityAddTraits(o.on ? .isSelected : [])
            }
        }
        .padding(3).overlay(RoundedRectangle(cornerRadius: metrics.buttonRadius, style: .circular).strokeBorder(palette.edge, lineWidth: metrics.border)))
    }
    @MainActor func slide(_ p: SlideParts) -> AnyView {
        let knob: CGFloat = p.small ? 14 : 20
        return AnyView(GeometryReader { g in
            let w = max(g.size.width - knob, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(palette.track).frame(height: 4)
                Capsule().fill(p.enabled ? Theme.button : palette.edge).frame(width: x + knob / 2, height: 4)
                Circle().fill(p.enabled ? palette.ink : palette.ink3).frame(width: knob, height: knob).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - knob / 2) / w) })
        }
        .frame(height: knob + 4))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: metrics.fieldRadius, style: .circular)
        return AnyView(content.padding(.horizontal, 10).frame(minHeight: metrics.field * ThemeStore.shared.densityScale).background(palette.field, in: shape)
            .overlay(shape.strokeBorder(focused ? Theme.accent : palette.edge, lineWidth: focused ? 2 : metrics.border)))
    }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let fill: Color = p.tone == .progress ? Theme.accent : p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : palette.ink
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(p.raised ? palette.trackRaised : palette.track)
                Capsule().fill(fill).frame(width: max(p.value > 0 ? 4 : 0, g.size.width * p.value))
                if let m = p.mark { Rectangle().fill(palette.ink2).frame(width: 2, height: 12).offset(x: g.size.width * min(max(m, 0), 1) - 1) }
            }
        }
        .frame(height: 4))
    }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(PlainReading(r: r)) }
    @MainActor func note(_ p: NoteParts) -> AnyView {
        switch p.kind {
        case .waiting: return AnyView(Text(p.title).font(.ui(size: 13)).foregroundStyle(palette.ink2))
        case .empty:
            return AnyView(VStack(alignment: .leading, spacing: 6) {
                if let i = p.icon { Icon(i, size: 20).foregroundStyle(palette.ink2) }
                Text(p.title).font(.ui(size: 15, weight: .semibold))
                if !p.text.isEmpty { Text(p.text).font(.ui(size: 13)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                if let a = p.action { a.padding(.top, 6) }
            }
            .padding(.vertical, 24).frame(maxWidth: .infinity, alignment: .leading))
        case .trouble, .info:
            return AnyView(HStack(alignment: .top, spacing: 12) {
                Icon(p.icon ?? (p.kind == .trouble ? "exclamationmark.triangle" : "info.circle"), size: 20).foregroundStyle(p.kind == .trouble ? palette.strain : palette.ink2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.ui(size: 13, weight: p.text.isEmpty && p.kind == .info ? .regular : .semibold)).fixedSize(horizontal: false, vertical: true)
                    if !p.text.isEmpty { Text(p.text).font(.ui(size: 12)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                if let a = p.action { Spacer(minLength: 8); a }
            })
        }
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        AnyView(Text(p.text).font(.ui(size: 12)).foregroundStyle(p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : palette.ink2).lineLimit(1))
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(kit: p.icon, p.symbol, size: 20).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(.ui(size: 13, weight: .semibold))
                Text(p.text).font(.ui(size: 12)).foregroundStyle(palette.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(8).background(p.hover ? palette.hover : .clear, in: RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)))
    }
    @MainActor func dialog(_ q: Question, close: @escaping () -> Void) -> AnyView { AnyView(PlainDialog(q: q, close: close)) }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: metrics.buttonRadius + 4, style: .circular)
        return AnyView(HStack(spacing: 16) {
            Text(p.text).font(.ui(size: 13))
            if let u = p.undo { Button("Undo", action: u).buttonStyle(.quiet) }
        }
        .padding(.horizontal, 16).frame(minHeight: 40).background(palette.raised, in: shape).overlay(shape.strokeBorder(palette.windowEdge, lineWidth: 1))
        .shadow(color: palette.shadow, radius: 20, y: 8))
    }
}

/// Text size and density together, for fonts.
enum Face { static var scale: CGFloat { CGFloat(ThemeStore.shared.textScale) * ThemeStore.shared.densityScale } }

struct CheckMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.04, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.86))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.96, y: r.minY + r.height * 0.14))
        return p
    }
}

/// The question in the middle of the window. Return presses the main answer, Escape cancels.
struct PlainDialog: View {
    let q: Question
    let close: () -> Void
    private var s: any Skin { Skins.current }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: s.metrics.radius * 2, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(q.title).font(.ui(size: 18, weight: .semibold)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            ForEach(q.rows) { r in
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Text(r.name); Spacer(); Text(r.amount).monospacedDigit() }.font(.ui(size: 13, weight: .semibold))
                    if !r.note.isEmpty { Text(r.note).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(.vertical, 9)
                Hairline()
            }
            if !q.text.isEmpty { Text(q.text).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true).padding(.top, q.rows.isEmpty ? 0 : 14) }
            if !q.list.isEmpty {
                ScrollView { Text(q.list).font(.ui(size: 12)).foregroundStyle(Theme.ink2).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 150).padding(.top, 12)
            }
            HStack(spacing: 8) {
                Spacer()
                Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                ForEach(q.answers.indices, id: \.self) { i in
                    if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                    else { Button(q.answers[i].label, action: q.answers[i].run) }
                }
            }
            .padding(.top, 18)
        }
        .padding(24).frame(width: 460).fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Theme.ink, Theme.ink2, Theme.ink3)
        .background(s.palette.raised, in: shape).overlay(shape.strokeBorder(s.palette.windowEdge, lineWidth: 1)).shadow(color: s.palette.shadow, radius: 24, y: 18)
    }
}

/// Name, meter, amount, who's behind it, and the arrow.
struct PlainReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    var body: some View {
        HStack(spacing: 20) {
            Text(r.name).frame(width: narrow ? 84 : 92, alignment: .leading)
            Meter(value: r.value, mark: r.mark, tone: r.tone).frame(minWidth: 100)
            (Text(r.amount).fontWeight(.semibold) + Text(r.past.map { ", " + $0 } ?? "").foregroundStyle(Theme.ink2) + Text(r.rest.isEmpty ? "" : " " + r.rest).foregroundStyle(Theme.ink2))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(width: 190, alignment: .leading)
            if !narrow { Text(r.who).font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1).frame(width: 250, alignment: .leading) }
            Icon("chevron.right", size: 16).foregroundStyle(Theme.ink3)
        }
        .font(.ui(size: 14)).frame(minHeight: Skins.current.metrics.row.d)
    }
}

/// Content 860 wide or less, measured on the content and not the screen.
private struct NarrowKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var narrow: Bool { get { self[NarrowKey.self] } set { self[NarrowKey.self] = newValue } } }

/// A shell with nothing of its own: the names on the left, the bar on top. A skin's own shell replaces it.
struct PlainShell: View {
    let parts: ShellParts
    var body: some View {
        VStack(spacing: 0) {
            WorkbenchHeader()
            HStack(spacing: 0) { WorkbenchRail(); parts.page }
        }
        .ignoresSafeArea(edges: .top)
    }
}

struct PlainHero: View {
    let p: HeroParts
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.narrow) private var narrow
    var body: some View {
        let pad = Skins.current.metrics.pad
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(p.kicker).font(.ui(size: 14)).foregroundStyle(Theme.ink2)
                    Text(p.title).font(.ui(size: narrow ? 24 : 30, weight: .semibold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                Text("\(Int(monitor.bpm.rounded()))").font(.ui(size: 52, weight: .semibold)).monospacedDigit().fixedSize()
                VStack(alignment: .leading, spacing: 0) {
                    Text("bpm").foregroundStyle(Theme.ink2)
                    Text(Beats.word(monitor.bpm)).fontWeight(.semibold)
                }
                .font(.ui(size: 14)).padding(.bottom, 8).fixedSize()
            }
            .padding(.horizontal, pad).padding(.top, Skins.current.metrics.top)
            if let b = p.between { b }
            PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: p.place).frame(height: p.height).padding(.top, 6)
        }
    }
}
