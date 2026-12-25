import SwiftUI
import UIKit

/// Phosphor: a video terminal of 1987. One green in four strengths, one size of letter (and twice that for a headline), lines
/// two thick, and everything on cells ten wide. The pulse is the only curve. /tmp/era/phosphor/SPEC.md is what it's built from.
final class PhosphorSkin: Skin {
    let id = "phosphor"

    let extras = [
        Extra(id: "scan", title: "Scan Lines", what: "The faint rows of a glass screen."),
        Extra(id: "glow", title: "Glow", what: "The soft light around bright letters."),
        Extra(id: "feel", title: "Feel the Pulse", what: "Rest a thumb on the pulse, on any page, to feel each beat. A tap still opens Heart."),
    ]

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.track = Phos.quarter; t.edge = Phos.half; t.headline = Phos.bold
        // a chosen thing is reverse video, which only this look can draw: anything shared gets a dim ground its words show on
        t.selection = Phos.quarter.opacity(0.55); t.selectionInk = Phos.bold
        t.danger = Phos.bold; t.dangerInk = Phos.glass
        t.shade = .black.opacity(0.6); t.shadow = .clear
        t.pad = 12; t.inset = 13; t.gap = 14; t.radius = 0
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) { (r == .largeTitle || r == .title ? 50 : 25, .regular) }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(Phos.glass) }

    func shell(_ s: Shell) -> AnyView {
        let scan = extraOn("scan"), far = s.tabs.first { $0.on }?.pane == .remote
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full {
                    self.sidebar(s.sidebar).frame(width: 250)
                    Rectangle().fill(Phos.half).frame(width: 2).ignoresSafeArea()
                }
                s.page(0).frame(maxWidth: .infinity)
            }
            .overlay { if scan && !s.full { PhosScan() } })
        }
        // the computer's own screen stays as it is: no lines over Remote
        return AnyView(VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity).overlay { if scan && !far { PhosScan() } }
            if !s.typing && !s.full { self.tabBar(s.tabs).overlay { if scan { PhosScan() } } }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1))            // the terminal's largest letters
    }
    func sheetOverlay() -> AnyView? { extraOn("scan") ? AnyView(PhosScan()) : nil }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        let wide: [Pane: CGFloat] = [.home: 66, .files: 70, .remote: 78, .tools: 70, .settings: 90]
        return AnyView(PhosKeys(weights: tabs.map { wide[$0.pane] ?? 70 }) {
            ForEach(tabs) { i in TabButton(i) { PageKey(i: i) } }
        }
        .frame(maxWidth: 640).padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4).frame(maxWidth: .infinity)
        .background { Phos.glass.ignoresSafeArea() })
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(s.computers) { c in
                    ComputerRow(c) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text((c.live ? "" : "! ") + c.name).foregroundStyle(c.on ? Phos.bold : Phos.normal).lineLimit(1)
                            Text(c.bpm.map { "\(Int($0.rounded())) \(HomeWords.pulse($0))" } ?? "Reconnecting").foregroundStyle(Phos.half)
                        }
                        .type(.body).padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Button(action: s.more) { Text("Switch or pair") }.buttonStyle(SkinButton(kind: .text))
                PhosRule(strong: true).padding(.vertical, 8)
                ForEach(s.pages) { i in
                    TabButton(i) {
                        HStack(spacing: 10) {
                            Icon(i.icon, on: i.on)
                            Text(i.title)
                            Spacer(minLength: 0)
                            if i.badge > 0 { Text("\(i.badge)") }
                        }
                        .type(.body).foregroundStyle(i.on ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.normal))
                        .padding(.horizontal, 10).frame(minHeight: 46).background(i.on ? Phos.lit : .clear)
                    }
                }
            }
            .padding(10)
        }
        .background { Phos.glass.ignoresSafeArea() })
    }

    func topBar(_ b: TopBar) -> AnyView { AnyView(PhosTop(b: b)) }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 10) {
            HStack(spacing: 0) {
                if !c.live { Text("! ").foregroundStyle(Phos.bold) }
                Text(c.name).lineLimit(1).truncationMode(.tail)
                if c.count > 1 { Text(" \(c.index + 1)/\(c.count)").foregroundStyle(Phos.half).fixedSize() }
            }
            PhosArrow(down: true)
        }
        .type(.body).foregroundStyle(Phos.normal).padding(.horizontal, 7).frame(minHeight: 44).phosBox(Phos.half))
    }

    func header(_ h: Header) -> AnyView {
        // a page with no pulse has its name in the bar
        let named = !h.quiet && (h.root || h.pulse != nil)
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            if let o = h.over { Text(o).foregroundStyle(Phos.half) }
            if named { PhosName(text: h.title) }
            if let s = h.sentence { Text(s).foregroundStyle(Phos.normal).fixedSize(horizontal: false, vertical: true) }
            if let n = h.note { Text(n).foregroundStyle(Phos.half).fixedSize(horizontal: false, vertical: true) }
        }
        .type(.body).padding(.horizontal, 15).frame(maxWidth: .infinity, alignment: .leading))
    }

    // MARK: The pulse

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.width = size == .small ? 1.5 : 2; p.color = Phos.bold
        p.gap = size == .small ? 10 : 16.5; p.speed = size == .small ? 70 : 112
        p.dot = 1.6; p.ends = 0
        p.base = size == .home ? 0.8 : size == .heart ? 0.74 : 0.78
        p.top = size == .small ? 0.05 : 0.08
        p.ahead = Phos.half; p.halo = Phos.normal
        if size == .heart { p.ticks = Phos.quarter }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 4) {
            if p.clear {
                if let x = p.title { x.type(.body).textCase(.uppercase).foregroundStyle(Phos.half) }
                p.content
            } else { PhosGroup(title: p.title, content: p.content) }
            if let n = p.note { n.type(.body).foregroundStyle(Phos.half).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 3) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, self.t.pad))
    }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 30, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : self.t.inset).padding(.vertical, place.flush ? 0 : 8)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { PhosRule().padding(.leading, self.t.inset).padding(.trailing, 2) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).phosBox(Phos.half)) }

    func heading(_ text: String) -> AnyView {
        AnyView(Text(text).textCase(.uppercase).type(.body).foregroundStyle(Phos.half).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pressedRow() -> AnyView { AnyView(Phos.quarter) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(PhosButton(b: b)) }

    func toggle(_ on: Bool, enabled: Bool) -> AnyView? {
        let lit = enabled ? Phos.lit : Phos.half
        func word(_ w: String, _ now: Bool) -> some View {
            Text(w).foregroundStyle(now ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.half)).background(now ? lit : .clear)
        }
        return AnyView(HStack(spacing: 0) { word(" On ", on); word(" Off ", !on) }.type(.body).fixedSize())
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(HStack(spacing: 0) {
            Text("[")
            Text(s == .on ? "X" : s == .some ? "-" : " ").foregroundStyle(enabled ? Phos.bold : Phos.half)
            Text("]")
        }
        .type(.body).foregroundStyle(Phos.half).fixedSize())
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(PhosKeys(weights: c.options.map { CGFloat(max($0.title.count, 3)) + 3 }) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    PhosKey(lit: o.on, edge: Phos.normal, least: 48) {
                        if let i = o.icon { Icon(i) }
                        if !o.title.isEmpty { Text(o.title).lineLimit(1).minimumScaleFactor(0.6) }
                    }
                }
            }
        })
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) { Text(text).lineLimit(1); PhosArrow(down: true) }
            .type(.body).foregroundStyle(Phos.bold).padding(.bottom, 2)
            .overlay(alignment: .bottom) { Rectangle().fill(Phos.half).frame(height: 2) }
            .frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        AnyView(HStack(spacing: 0) {
            Text("[").frame(width: 10)
            PhosBar(fraction: s.fraction, ink: s.enabled ? Phos.lit : Phos.half)
            Text("]").frame(width: 10)
        }
        .type(.body).foregroundStyle(Phos.half).frame(width: s.width, height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            f.content.type(.body).foregroundStyle(Phos.normal).tint(Phos.normal).padding(.horizontal, 7).padding(.vertical, 8).frame(minHeight: 42)
            Rectangle().fill(f.trouble ? Phos.bold : f.focused ? Phos.normal : Phos.half).frame(height: 2)
        }
        .contentShape(Rectangle()))
    }

    func meter(_ m: Meter) -> AnyView { AnyView(PhosBar(fraction: m.fraction, ink: m.tone == .busy || m.tone == .warn ? Phos.bold : Phos.normal, mark: m.mark)) }

    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(PhosCursor()) }
        return AnyView(PhosBar(fraction: f, ink: Phos.normal))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(PhosKey(lit: a.on, edge: Phos.normal, least: 60) { PhosWords(a.title) }.fixedSize(horizontal: false, vertical: true)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            Text(x.title).foregroundStyle(Phos.normal)
            if !x.brief.isEmpty { Text(x.brief).foregroundStyle(x.on ? Phos.bold : Phos.half) }
        }
        .type(.body).multilineTextAlignment(.leading).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        // what an AI asks is the lit row; a warning is a mark, bold, and words
        let lit = !n.warm
        let one = lit ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.bold), two = lit ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.half)
        return AnyView(VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text((lit ? "" : "! ") + n.title).foregroundStyle(one)
                if !n.line.isEmpty { Text(n.line).foregroundStyle(two) }
            }
            .fixedSize(horizontal: false, vertical: true)
            n.actions.environment(\.phosSmall, true)
        }
        .type(.body).padding(.horizontal, 11).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
        .background(lit ? Phos.lit : Phos.glass).overlay(Rectangle().strokeBorder(lit ? Phos.lit : Phos.normal, lineWidth: 2)))
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if f.picking { self.check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { Icon(f.icon).foregroundStyle(f.folder ? Phos.normal : Phos.half) } }.frame(width: 30, height: 30).clipped()
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).foregroundStyle(f.picked || f.folder ? Phos.bold : Phos.normal).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).foregroundStyle(Phos.half).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).foregroundStyle(Phos.half).lineLimit(1).fixedSize() }
        }
        .type(.body).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 10) {
            Text(value).modifier(BigFigure(size: 75)).foregroundStyle(Phos.bold)
            Text(unit).foregroundStyle(Phos.half)
            if let word { Text(word).foregroundStyle(Phos.bold) }
        }
        .type(.body).lineLimit(1))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            Text(e.title).foregroundStyle(Phos.bold)
            if !e.line.isEmpty { Text(e.line).foregroundStyle(Phos.half) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .type(.body).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        let lines = VStack(alignment: .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in Text(rows[i].text).foregroundStyle(Phos.normal).fixedSize(horizontal: false, vertical: true) }
        }
        .type(.body).padding(.horizontal, 13).padding(.vertical, 4)
        return AnyView(PhosGroup(title: AnyView(Text(title)), content: AnyView(lines)).padding(.top, 6))
    }

    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 6) {
            Text((s.warm ? "! " : "") + s.text).foregroundStyle(Phos.bold).multilineTextAlignment(.leading).lineLimit(3).padding(.vertical, 8)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .text)) }
        }
        .type(.body).padding(.leading, 13).padding(.trailing, s.action == nil ? 13 : 2).frame(minHeight: 48).phosBox(Phos.normal))
    }

    func dialog(_ d: DialogLook) -> AnyView { AnyView(PhosDialog(d: d, scan: extraOn("scan"))) }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(on ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.normal))
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(on ? Phos.lit : Phos.glass)
            .overlay(Rectangle().strokeBorder(locked ? Phos.bold : on ? Phos.lit : Phos.half, lineWidth: locked ? 2 : 1)))
    }

    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(Phos.half).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).phosBox(Phos.half))
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(PhosHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(PhosHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(PhosTools(m: m)) }
}

// MARK: - The tube

/// One hue, four strengths, from the kit.
@MainActor enum Phos {
    private static func c(_ k: String, _ or: UInt32) -> Color { Kit.of("phosphor").color(k) ?? Kit.make(or) }
    static let glass = c("glass", 0x051009FF)
    /// Only decorates: bar tracks, and rules inside a box.
    static let quarter = c("quarter", 0x1F6B40FF)
    /// Labels, notes, and box lines.
    static let half = c("half", 0x36A864FF)
    static let normal = c("normal", 0x5CE592FF)
    /// Answers: values, headings, keys, and the pulse.
    static let bold = c("bold", 0xD2FFE1FF)
    /// Reverse video, in the person's own color when they've picked one.
    static var lit: Color { Skins.tokens.accent }
    static var onLit: ReadableOn { ReadableOn(fill: Skins.tokens.accent, ink: Skins.tokens.accentInk) }

    private static func tile(_ side: CGFloat, _ ink: Color, _ dots: [CGRect]) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = UIScreen.main.scale; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { g in
            UIColor(ink).setFill()
            for d in dots { g.fill(d) }
        }
    }
    /// A checkerboard of dots two wide.
    static let checks = tile(4, quarter, [CGRect(x: 0, y: 0, width: 2, height: 2), CGRect(x: 2, y: 2, width: 2, height: 2)])
    static let scan = tile(2, c("scanLine", 0x030A0633), [CGRect(x: 0, y: 1, width: 2, height: 1)])

    /// "268 GB" bright and the rest not: a reading's figure is the answer.
    static func reading(_ s: String, hot: Bool = false) -> Text {
        var n = ""
        if let r = s.range(of: #"^[\d.,]+(\s?(%|[KMGT]B|°C|°F))?"#, options: .regularExpression) { n = String(s[r]) } else if hot { n = s }
        let mark = Text(hot ? "! " : "").foregroundStyle(bold), front = Text(n).foregroundStyle(bold)
        let rest = Text(String(s.dropFirst(n.count))).foregroundStyle(normal)
        return Text("\(mark)\(front)\(rest)")
    }
}

private struct SafeKey: EnvironmentKey { static let defaultValue = false }
private struct SmallKey: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    /// The answer that changes nothing: in a question, it's the lit one.
    var phosSafe: Bool { get { self[SafeKey.self] } set { self[SafeKey.self] = newValue } }
    /// A key inside a row.
    var phosSmall: Bool { get { self[SmallKey.self] } set { self[SmallKey.self] = newValue } }
}

/// One row clear, one row dimmer, over everything but the computer's own screen.
struct PhosScan: View {
    var body: some View {
        Image(uiImage: Phos.scan).resizable(resizingMode: .tile).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View {
    /// A line two thick around glass.
    func phosBox(_ line: Color) -> some View { background(Phos.glass).overlay(Rectangle().strokeBorder(line, lineWidth: 2)) }
    func phosGlow() -> some View { modifier(Glowing()) }
}
private struct Glowing: ViewModifier {
    func body(content: Content) -> some View { Worn { s in content.shadow(color: Phos.normal.opacity(s.extraOn("glow") ? 0.3 : 0), radius: 2.5) } }
}

struct PhosRule: View {
    var strong = false
    var body: some View { Rectangle().fill(strong ? Phos.half : Phos.quarter).frame(height: 2).accessibilityHidden(true) }
}

/// The arrows the typeface hasn't got, in its own dots.
struct PhosArrow: View {
    var down = false
    var body: some View { Dots(down: down).frame(width: down ? 10 : 8, height: down ? 10 : 14).accessibilityHidden(true) }
    private struct Dots: Shape {
        let down: Bool
        func path(in r: CGRect) -> Path {
            let rows: [(x: Int, n: Int)] = down ? [(0, 5), (0, 5), (1, 3), (1, 3), (2, 1)] : [(0, 1), (0, 2), (0, 3), (0, 4), (0, 3), (0, 2), (0, 1)]
            var p = Path()
            for (y, d) in rows.enumerated() { p.addRect(CGRect(x: d.x * 2, y: y * 2, width: d.n * 2, height: 2)) }
            return p
        }
    }
}

/// Filled in steps of half a cell; a checkerboard where it's empty.
struct PhosBar: View {
    let fraction: Double, ink: Color
    var mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, on = min((w * min(max(fraction, 0), 1) / 5).rounded() * 5, w)
            ZStack(alignment: .leading) {
                Image(uiImage: Phos.checks).resizable(resizingMode: .tile)
                Rectangle().fill(ink).frame(width: on)
                if let k = mark { Rectangle().fill(Phos.glass).frame(width: 6).overlay { Rectangle().fill(Phos.bold).frame(width: 2) }.offset(x: (w * k / 5).rounded() * 5 - 3) }
            }
        }
        .frame(height: 14).accessibilityHidden(true)
    }
}

/// The text cursor, waiting: the only thing here that blinks.
private struct PhosCursor: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.53, paused: still)) { c in
            let on = still || Int(c.date.timeIntervalSinceReferenceDate / 0.53) % 2 == 0
            Rectangle().fill(Phos.normal).opacity(on ? 1 : 0).frame(width: 10, height: 18)
        }
        .frame(width: 24, height: 24).accessibilityLabel("Working")
    }
}

/// A box with its name on the line. A long name goes on inside.
struct PhosGroup: View {
    var title: AnyView? = nil
    let content: AnyView
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                title.type(.body).textCase(.uppercase).foregroundStyle(Phos.half).padding(.horizontal, 8).background(Phos.glass).padding(.horizontal, 14)
            }
            content.padding(.top, title == nil ? 4 : 0).padding(.bottom, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Color.clear.phosBox(Phos.half).padding(.top, title == nil ? 0 : 12) }
    }
}

/// The page's own name: twice the size where it fits.
struct PhosName: View {
    let text: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).type(.largeTitle).lineLimit(1)
            Text(text).type(.body).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Phos.bold).phosGlow().accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Keys

/// Keys side by side, two apart, each as wide as its words need, all as tall as the tallest.
struct PhosKeys: Layout {
    let weights: [CGFloat]
    private func widths(_ w: CGFloat, _ n: Int) -> [CGFloat] {
        let k = (0..<n).map { $0 < weights.count ? weights[$0] : 1 }, all = max(k.reduce(0, +), 1), room = max(w - 2 * CGFloat(max(n - 1, 0)), 0)
        return k.map { room * $0 / all }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 340, height: 60)).width, each = widths(w, subviews.count)
        var h: CGFloat = 0
        for (s, x) in zip(subviews, each) { h = max(h, s.sizeThatFits(ProposedViewSize(width: x, height: nil)).height) }
        return CGSize(width: w, height: h)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX
        for (s, w) in zip(subviews, widths(b.width, subviews.count)) {
            s.place(at: CGPoint(x: x, y: b.minY), proposal: ProposedViewSize(width: w, height: b.height))
            x += w + 2
        }
    }
}
/// One thing, as wide as it likes, up to a limit.
private struct UpTo: Layout {
    let most: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let w = min(s.sizeThatFits(.unspecified).width, most)
        return CGSize(width: w, height: s.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height))
    }
}

/// A key: a line two thick, words in the middle. Lit: the one you're on.
struct PhosKey<L: View>: View {
    var lit = false
    var pressed = false
    var enabled = true
    var edge: Color = Phos.half
    var ink: Color = Phos.normal
    var least: CGFloat = 44
    /// Fills its place; otherwise only as wide as its words.
    var fills = true
    @ViewBuilder let label: L
    var body: some View {
        let on = enabled && (lit || pressed), fill = pressed ? Phos.bold : Phos.lit
        HStack(spacing: 6) { label }
            .type(.body).multilineTextAlignment(.center)
            .foregroundStyle(!enabled ? AnyShapeStyle(Phos.half) : pressed ? AnyShapeStyle(Phos.glass) : lit ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(ink))
            .padding(.horizontal, 3).padding(.vertical, 3)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: least, maxHeight: fills ? .infinity : nil)
            .background(on ? fill : Phos.glass)
            .overlay(Rectangle().strokeBorder(!enabled ? Phos.quarter : on ? fill : edge, lineWidth: 2))
            .contentShape(Rectangle())
    }
}
/// "Speed Up" on two lines, so four keys fit side by side.
struct PhosWords: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        let words = text.split(separator: " ")
        Text(words.count == 2 ? words.joined(separator: "\n") : text).lineLimit(3).minimumScaleFactor(0.7).accessibilityLabel(text)
    }
    /// How much of a row its key wants.
    static func weight(_ t: String) -> CGFloat {
        let w = t.split(separator: " ").map(\.count), long = t.count > 11 ? (t.count + 1) / 2 + 1 : t.count
        return CGFloat(max(5, w.count == 2 ? w.max() ?? 5 : long)) + 3
    }
}

private struct PageKey: View {
    let i: TabItem
    var body: some View {
        // five words have to fit side by side, so these keep their size: the picture over each one helps
        let face = Font((Kit.font("VT323", 25, .regular) ?? .monospacedSystemFont(ofSize: 17, weight: .regular)) as CTFont)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                TabIcon(TabItem(pane: i.pane, on: i.on, badge: 0, go: i.go), side: 24)
                if i.badge > 0 { Text("\(i.badge)").foregroundStyle(i.on ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.bold)) }
            }
            .frame(height: 25)
            Text(i.title).lineLimit(1).fixedSize().frame(height: 24)
        }
        .font(face).foregroundStyle(i.on ? AnyShapeStyle(Phos.onLit) : AnyShapeStyle(Phos.normal))
        .frame(maxWidth: .infinity).frame(height: 56)
        .background(i.on ? Phos.lit : Phos.glass).overlay(Rectangle().strokeBorder(i.on ? Phos.lit : Phos.half, lineWidth: 2))
    }
}

private struct PhosButton: View {
    let b: ButtonLook
    @Environment(\.phosSafe) private var safe
    @Environment(\.phosSmall) private var small
    var body: some View {
        switch b.kind {
        case .text: bracket
        case .small: PhosKey(pressed: b.pressed, enabled: b.enabled, fills: false) { b.label.lineLimit(1).padding(.horizontal, 7) }
        default:
            if small { PhosKey(pressed: b.pressed, enabled: b.enabled, edge: Phos.normal, ink: Phos.bold, fills: false) { b.label.padding(.horizontal, 12) } }
            else { big.fixedSize(horizontal: !b.wide, vertical: true) }
        }
    }
    private var big: some View {
        PhosKey(lit: safe, pressed: b.pressed, enabled: b.enabled, edge: Phos.normal, ink: b.kind == .soft && b.answer == nil ? Phos.normal : Phos.bold, least: 60) {
            VStack(spacing: 0) {
                HStack(spacing: 0) { if b.kind == .danger { Text("! ") }; b.label }
                if let a = b.answer { Text(a ? "It goes ahead" : "It won't run").foregroundStyle(b.pressed ? Phos.glass : Phos.half) }
            }
            .padding(.horizontal, 6)
        }
    }
    private var bracket: some View {
        let side = b.pressed ? Phos.glass : Phos.half, ink = b.destructive ? Phos.bold : Phos.normal
        return HStack(spacing: 0) {
            Text("[").foregroundStyle(side).accessibilityHidden(true)
            b.label
            Text("]").foregroundStyle(side).accessibilityHidden(true)
        }
        .type(.body).foregroundStyle(b.pressed ? Phos.glass : b.enabled ? ink : Phos.half)
        .background(b.pressed ? Phos.bold : .clear).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}

// MARK: - The top row, and questions

private struct PhosTop: View {
    let b: TopBar
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if let c = b.close { keyed(c) }
                else if let back = b.back { Button(action: back) { PhosKey { Text("<") }.frame(width: 50, height: 44) }.buttonStyle(PlainPress()).accessibilityLabel("Back") }
                if let c = b.computer { UpTo(most: 172) { c } }
                middle
                if let i = b.items {
                    Group(subviews: i) { s in if !s.isEmpty { HStack(spacing: 0) { s }.foregroundStyle(Phos.normal).phosBox(Phos.half).fixedSize() } }
                }
                if let a = b.alerts { bell(a) }
                if let h = b.help { Button(action: h) { PhosKey { Text("?") }.frame(width: 38, height: 44) }.buttonStyle(PlainPress()).accessibilityLabel("Help") }
                if let d = b.done { keyed(d) }
            }
            .frame(minHeight: 44)
            if b.close != nil { PhosRule(strong: true) }
        }
        .type(.body).padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 6)
        .background { Phos.glass.ignoresSafeArea() }
    }
    @ViewBuilder private var middle: some View {
        if b.pulse {
            BarPulse { r, line in
                // a folder brings two more keys: then the number alone, or nothing, and never a page wider than the phone
                ViewThatFits(in: .horizontal) {
                    PhosBeat(r: r, line: line(44))
                    Text(r.number).foregroundStyle(Phos.bold).fixedSize()
                    Color.clear.frame(width: 0, height: 1)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
        }
        else if b.computer == nil {
            Text(b.title).foregroundStyle(Phos.bold).lineLimit(1).truncationMode(.middle).padding(.leading, 6).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
        } else { Spacer(minLength: 0) }
    }
    /// With something waiting the key is lit, and says how many.
    private func bell(_ go: @escaping () -> Void) -> some View {
        let n = b.waiting
        return Button(action: go) { PhosKey(lit: n > 0) { Icon("alerts"); if n > 0 { Text(n > 9 ? "9" : "\(n)") } }.frame(width: n > 0 ? 60 : 50, height: 44) }
            .buttonStyle(PlainPress()).accessibilityLabel(n == 0 ? "Alerts" : "Alerts, \(n) waiting")
    }
    private func keyed(_ c: BarButton) -> some View {
        Button(action: c.go) { PhosKey(enabled: c.enabled, fills: false) { Text(c.title).lineLimit(1).padding(.horizontal, 9) } }.buttonStyle(PlainPress()).disabled(!c.enabled)
    }
}

/// The trace, and its number over its word.
private struct PhosBeat: View {
    let r: PulseReading, line: AnyView
    var body: some View {
        HStack(spacing: 8) {
            line.frame(minWidth: 30)
            VStack(alignment: .leading, spacing: -4) {
                Text(r.number).foregroundStyle(Phos.bold)
                // "Working hard" is as wide as the trace: beside it there's room for its first word
                Text(r.word.split(separator: " ").first.map(String.init) ?? "").foregroundStyle(Phos.half)
            }
            .type(.body).lineLimit(1).fixedSize().accessibilityHidden(true)
        }
        .frame(height: 44)
    }
}

/// Two lines, with the question's name on the outer one. The safe answer is the lit one.
private struct PhosDialog: View {
    let d: DialogLook, scan: Bool
    /// A file's name keeps its own letters.
    private var plain: Bool { d.title.contains("/") || d.title.range(of: #"\w\.\w"#, options: .regularExpression) != nil }
    var body: some View {
        ZStack {
            Skins.tokens.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(d.title).textCase(plain ? nil : .uppercase).foregroundStyle(Phos.bold).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9).background(Phos.glass).padding(.leading, 18).padding(.trailing, 12).accessibilityLabel(d.title).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 14) {
                    if let m = d.message { DialogScroll { m.foregroundStyle(Phos.normal).frame(maxWidth: .infinity, alignment: .leading) } }
                    if let f = d.fields { f }
                    DialogButtons(answers).padding(.top, 4)
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
            }
            .type(.body).frame(maxWidth: 460)
            .background { ZStack { Color.clear.phosBox(Phos.normal); Rectangle().strokeBorder(Phos.normal, lineWidth: 2).padding(4) }.padding(.top, 10) }
            .overlay { if scan { Image(uiImage: Phos.scan).resizable(resizingMode: .tile).allowsHitTesting(false).accessibilityHidden(true) } }
            .padding(12)
        }
    }
    private var answers: [AnyView] { d.buttons.indices.map { i in AnyView(d.buttons[i].environment(\.phosSafe, i == 0)) } }
}
