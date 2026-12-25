import SwiftUI
import AppKit

/// Triage's own look: one sentence, one pulse, then readings, on one ruled sheet. Boxes only for what floats or needs you.
struct TriageSkin: Skin {
    let id = "vitalos"

    let metrics: Metrics = {
        var m = Metrics(Kit.of("vitalos"))
        m.fileRow = 34; m.buttonRadius = 16; m.fieldRadius = 16; m.buttonPad = 16; m.top = 18; m.widest = 1120; m.boxed = false
        return m
    }()
    var windowButtons: CGPoint? { CGPoint(x: 18, y: 26) }
    var showsPlaces: Bool { true }
    var folderIcon: String { "files-on" }

    /// Pages ask in the sizes they've always used; these are the same steps in this theme's scale, and nothing under 12.
    static func size(_ s: CGFloat) -> CGFloat {
        switch s {
        case ..<12: return 12
        case 12: return 13
        case 13: return 14
        case 14: return 15
        case 15, 16: return 17
        case 17, 18: return 20
        case 19..<22: return 22
        case 22..<28: return 28
        case 28...30: return 36
        default: return s
        }
    }
    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font { Self.exact(Self.size(size), weight, mono: design == .monospaced) }
    static func exact(_ size: CGFloat, _ weight: Font.Weight = .regular, mono: Bool = false) -> Font { .system(size: size * Face.scale, weight: weight, design: mono ? .monospaced : .default) }

    func pulse(_ place: PulseStyle.Place) -> PulseStyle {
        var s = PulseStyle()
        s.endFade = 16
        switch place {
        case .home, .heart:
            s.width = 2.25; s.speed = 165; s.gap = 30; s.base = 0.80; s.top = 0.06
            if place == .heart { s.grid = palette.rule }
        case .panel: s.width = 2; s.speed = 110; s.base = 0.80; s.top = 0.06
        case .strip: s.width = 1.75; s.speed = 110; s.base = 0.82; s.top = 0.04
        case .chip: s.width = 1.75; s.speed = 60; s.gap = 10; s.endFade = 6; s.base = 0.80
        }
        return s
    }

    // MARK: Extras

    var extras: [Extra] {
        [Extra(id: "slow", title: "That Felt Slow", text: "Press Control+Option+S in any app when your Mac drags. Triage keeps the 90 seconds before and after, and tells you what was behind it.")]
    }
    var homeParts: [HomePart] {
        [HomePart(id: "actions", title: "Speed Up, Free Up Space, Volume, and Sleep"), HomePart(id: "day", title: "Last 24 hours"), HomePart(id: "recent", title: "Recent files"), HomePart(id: "downloads", title: "Downloads")]
    }
    func heard(_ m: SystemMonitor) { FeltSlow.shared.keep(m) }
    func worn(_ on: Bool) { FeltSlow.shared.listen(on && extras[0].on) }

    // MARK: The window and its pages

    @MainActor func shell(_ s: ShellParts) -> AnyView { AnyView(TriageShell(parts: s)) }
    @MainActor func home() -> AnyView { AnyView(TriageHome()) }
    @MainActor func page(_ r: Route) -> AnyView? { r == .extra("slow") && extras[0].on ? AnyView(FeltSlowPage()) : nil }
    @MainActor func extra(_ place: ExtraPlace) -> AnyView? {
        guard extras[0].on else { return nil }
        switch place {
        case .heart: return AnyView(FeltSlowButton())
        case .panel: return AnyView(FeltSlowButton(small: true))
        case .history: return AnyView(FeltSlowList())
        default: return nil
        }
    }

    // MARK: Pieces

    @MainActor func hero(_ p: HeroParts) -> AnyView { AnyView(TriageHero(p: p)) }
    @MainActor func reading(_ r: Reading) -> AnyView { AnyView(TriageReading(r: r)) }

    @MainActor func head(_ p: HeadParts) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    if let k = p.kicker { Text(k).font(Self.exact(15)).foregroundStyle(palette.ink2) }
                    Text(p.title).font(Self.exact(28, .semibold)).tracking(-0.3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                if let t = p.trailing { t }
            }
            if let n = p.note, !n.isEmpty { Text(n).font(Self.exact(14)).foregroundStyle(palette.ink2).fixedSize(horizontal: false, vertical: true) }
        })
    }

    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        let rule = Rectangle().fill(palette.rule).frame(height: 1)
        switch p.kind {
        case .table: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .top) { if p.inset == 0 { rule } })
        case .pane: return AnyView(content.overlay(alignment: .top) { rule })
        case .row: return AnyView(content.overlay(alignment: .bottom) { rule })
        case .group: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .bottom) { rule })
        case .tile: return AnyView(content.padding(.horizontal, -p.inset).overlay(alignment: .top) { rule })
        case .cell: return AnyView(content.overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.rule, lineWidth: 1)))
        case .need: return AnyView(content.environment(\.onRaised, true).background(palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous)))
        case .float:
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            return AnyView(content.environment(\.onRaised, true).background(palette.raised, in: shape).overlay(shape.strokeBorder(palette.windowEdge, lineWidth: 1)).shadow(color: palette.shadow, radius: 24, y: 18))
        }
    }

    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? palette.pick : p.hover ? palette.hover : p.odd ? palette.hover.opacity(0.55) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous)))
    }

    /// The mark stands clear of the bar, so it shows on full and empty alike.
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let fill: Color = p.tone == .progress ? Theme.accent : p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : palette.ink
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(p.raised ? palette.trackRaised : palette.track).frame(height: 4)
                Capsule().fill(fill).frame(width: p.value > 0 ? max(4, g.size.width * p.value) : 0, height: 4)
                    .animation(ThemeStore.shared.reduceMotion || Shots.active ? nil : .easeOut(duration: 0.3), value: p.value)
                if let m = p.mark {
                    let x = g.size.width * min(max(m, 0), 1)
                    Rectangle().fill(p.raised ? palette.raised : palette.bg).frame(width: 6, height: 4).offset(x: x - 3)
                    RoundedRectangle(cornerRadius: 1).fill(palette.ink2).frame(width: 2, height: 12).offset(x: x - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12))
    }

    @MainActor func slide(_ p: SlideParts) -> AnyView { AnyView(TriageSlide(p: p)) }

    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(kit: p.icon, p.symbol, size: 20).foregroundStyle(Theme.accent).padding(.top, 1)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(Self.exact(14, .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                Text(p.text).font(Self.exact(13)).foregroundStyle(palette.ink2).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
        .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.hover ? palette.hover : .clear).padding(.horizontal, -8) })
    }
}

private struct TriageSlide: View {
    let p: SlideParts
    @Environment(\.onRaised) private var raised
    var body: some View {
        let c = Skins.current.palette, knob: CGFloat = p.small ? 14 : 20
        GeometryReader { g in
            let w = max(g.size.width - knob, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Capsule().fill(raised ? c.trackRaised : c.track).frame(height: 4)
                Capsule().fill(p.enabled ? Theme.button : c.edge).frame(width: x + knob / 2, height: 4)
                Circle().fill(raised ? c.raised : c.bg).frame(width: knob + 6, height: knob + 6).offset(x: x - 3)
                Circle().fill(p.enabled ? c.ink : c.ink3).frame(width: knob, height: knob).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - knob / 2) / w) })
        }
        .frame(height: knob + 6)
    }
}

/// The sentence, the bpm, and the pulse from edge to edge.
struct TriageHero: View {
    let p: HeroParts
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @Environment(\.narrow) private var narrow
    var body: some View {
        let pad = Skins.current.metrics.pad, f = TriageSkin.exact
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.kicker).font(f(15, .regular, false)).foregroundStyle(Theme.ink2)
                    Text(p.title).font(f(narrow ? 28 : 36, .semibold, false)).tracking(-0.5).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Text("\(Int(monitor.bpm.rounded()))").font(f(narrow ? 60 : 76, .medium, false)).tracking(-2).monospacedDigit().fixedSize().frame(height: narrow ? 48 : 60)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("bpm").foregroundStyle(Theme.ink2)
                        Text(Beats.word(monitor.bpm)).fontWeight(.semibold)
                    }
                    .font(f(15, .regular, false)).fixedSize()
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, pad).padding(.top, 14)
            if let b = p.between { b }
            line.frame(height: p.height).padding(.top, p.place == .heart ? 14 : 6)
        }
    }

    @ViewBuilder private var line: some View {
        let pulse = PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: p.place)
        if p.place == .home { Button { model.route = .heart } label: { pulse.contentShape(Rectangle()) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.") }
        else { pulse.overlay(alignment: .top) { Hairline() }.overlay(alignment: .bottom) { Hairline() } }
    }
}

/// Name, bar, amount, who's behind it, and the arrow, over a hairline.
struct TriageReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @Environment(\.tightRows) private var tight
    @State private var hover = false
    var body: some View {
        let f = TriageSkin.exact, c = Skins.current.palette
        HStack(spacing: 20) {
            Text(r.name).frame(width: narrow ? 84 : 92, alignment: .leading)
            Meter(value: r.value, mark: r.mark, tone: r.tone).frame(minWidth: 100)
            amount.monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(width: 190, alignment: .leading)
            if !narrow { Text(r.who).font(f(13, .regular, false)).foregroundStyle(c.ink2).lineLimit(1).truncationMode(.tail).frame(width: 250, alignment: .leading) }
            Icon("chevron.right", size: 16).foregroundStyle(c.ink3)
        }
        .font(f(15, .regular, false)).frame(minHeight: (tight ? 40 : 44).d - 1)
        .background { if hover { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(c.hover).padding(.horizontal, -12) } }
        .overlay(alignment: .bottom) { Rectangle().fill(c.rule).frame(height: 1).offset(y: 1) }
        .padding(.bottom, 1)
        .onHover { hover = $0 }
    }
    private var amount: Text {
        Text(r.amount + (r.past == nil ? "" : ",")).fontWeight(.semibold) + Text((r.past.map { " " + $0 } ?? "") + (r.rest.isEmpty ? "" : " " + r.rest)).foregroundStyle(Theme.ink2)
    }
}

private struct TightKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var tightRows: Bool { get { self[TightKey.self] } set { self[TightKey.self] = newValue } } }
