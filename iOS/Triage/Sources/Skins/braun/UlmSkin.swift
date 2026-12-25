import SwiftUI
import UIKit

/// Ulm: a receiver and a pocket calculator of about 1970. Off-white case, charcoal glass, a paper recorder. Square keys stay
/// down and round keys spring back; the answer is yellow, at the lower right; the only orange thing is the needle.
/// /tmp/era/braun/SPEC.md is what it's built from.
final class UlmSkin: Skin {
    let id = "braun"

    let extras = [Extra(id: "feel", title: "Feel the Pulse", what: "Rest a thumb on the paper, on any page, to feel each beat. A tap still opens Heart.")]

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        // everything you read is ink; the yellow belongs to one key
        t.action = t.accent; t.actionInk = Ulm.dark
        t.accent = t.ink; t.accentInk = nil; t.accentText = t.ink
        t.busyText = t.ink; t.goodText = Palette.duo(0x2E7548, 0x6BB587); t.warnText = Palette.duo(0xB4291D, 0xF08A7E)
        t.danger = Palette.hex(0xB4291D); t.dangerInk = .white
        t.selection = Ulm.recess; t.selectionInk = t.ink; t.track = Ulm.hole; t.edge = Ulm.edge; t.folder = t.ink
        t.shade = Ulm.veil; t.shadow = .black.opacity(0.25)
        t.radius = 3; t.pad = 16; t.inset = 10; t.gap = 18
        // the phone has the real thing
        t.fonts = .init(body: "Helvetica Neue", bold: "Helvetica Neue", title: "Helvetica Neue", mono: t.fonts.mono, number: "Helvetica Neue")
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (24, .regular)
        case .title: return (26, .regular)
        case .title2: return (26, .regular)
        case .title3: return (19, .regular)
        case .headline: return (15, .bold)
        case .body, .callout: return (16, .regular)
        case .subheadline: return (15, .regular)
        case .footnote, .caption: return (13.5, .regular)
        case .caption2: return (12, .regular)
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(self.t.bg) }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(tabs) { i in TabButton(i) { DeckKey(i: i, first: i.id == tabs.first?.id, last: i.id == tabs.last?.id) } }
        }
        .frame(maxWidth: 640).padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 4).frame(maxWidth: .infinity)
        .background { self.t.bg.overlay(alignment: .top) { Rectangle().fill(self.t.line).frame(height: 1) }.ignoresSafeArea(edges: .bottom) })
    }

    func topBar(_ b: TopBar) -> AnyView { AnyView(UlmRail(b: b)) }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 7) {
            Text(c.name).type(.body.weight(.bold)).foregroundStyle(c.live ? self.t.ink : self.t.dim).lineLimit(1)
            if c.count > 1 { Text("\(c.index + 1) of \(c.count)").type(.footnote).foregroundStyle(self.t.dim).lineLimit(1).fixedSize() }
            UlmGlyph("down", 14).foregroundStyle(self.t.ink)
        }
        .frame(minHeight: 44))
    }

    /// The names are on the keys and in the rail; here, only what the page found.
    func header(_ h: Header) -> AnyView {
        guard h.sentence != nil || h.note != nil || h.over != nil else { return AnyView(EmptyView()) }
        return AnyView(VStack(alignment: .leading, spacing: 4) {
            if let o = h.over { Text(o).type(.subheadline).foregroundStyle(self.t.dim) }
            if let s = h.sentence { Text(s).type(.largeTitle).tracking(-0.2).accessibilityAddTraits(.isHeader) }
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(self.t.dim) }
        }
        .fixedSize(horizontal: false, vertical: true).foregroundStyle(self.t.ink).padding(.horizontal, self.t.pad).frame(maxWidth: .infinity, alignment: .leading))
    }

    // MARK: The pulse

    /// Paper at 25 millimeters a second: a wide square is five of them. The pen stands still, 14 from the edge.
    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.flow = true; p.penInset = 14; p.ends = 0; p.dot = 1.67; p.color = Ulm.pen; p.base = 0.68; p.grid = Ulm.grid5; p.gridWidth = 0.75
        switch size {
        case .home: p.speed = 100; p.width = 1.5; p.top = 0.18
        case .small: p.speed = 65; p.width = 1.4; p.top = 0.2
        case .heart: p.speed = 160; p.width = 1.75; p.top = 0.12; p.fine = Ulm.grid1; p.gridWidth = 1
        }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            if !p.clear { UlmLine() }
            if let x = p.title { x.type(.headline).foregroundStyle(self.t.ink).padding(.top, p.clear ? 0 : 9).padding(.bottom, p.clear ? 8 : 2) }
            p.content
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, self.t.pad))
    }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 28, alignment: .leading).padding(.vertical, place.flush ? 0 : 11)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { Rectangle().fill(self.t.line).frame(height: 1).accessibilityHidden(true) } })
    }

    /// There are no cards: a line of ink says where a group starts.
    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background(self.t.bg).overlay(alignment: .top) { UlmLine() }) }
    /// Its words begin at the same left line as everything else, so the padding they bring is let out.
    func box(_ content: AnyView) -> AnyView { AnyView(content.padding(.horizontal, -16).padding(.vertical, -4).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .top) { UlmLine() }) }

    func heading(_ text: String) -> AnyView {
        AnyView(Text(Ulm.small(text)).type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading).accessibilityLabel(text))
    }

    func pressedRow() -> AnyView { AnyView(Ulm.recess) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(UlmButton(b: b)) }

    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { AnyView(UlmSwitch(on: on, enabled: enabled)) }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        let ink = enabled ? Ulm.onDown : self.t.dim
        return AnyView(ZStack {
            if s == .on { UlmGlyph("check", 18).foregroundStyle(ink) } else if s == .some { Rectangle().fill(ink).frame(width: 11, height: 1.5) }
        }
        .frame(width: 24, height: 24).squareKey(down: s != .off, enabled: enabled))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i) }
                        if !o.title.isEmpty { Text(o.title).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .type(.subheadline).foregroundStyle(o.on ? Ulm.onDown : Skins.tokens.ink).padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 44).squareKey(down: o.on, first: o.id == c.options.first?.id, last: o.id == c.options.last?.id)
                }
            }
        }
        .padding(.bottom, 2))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) { Text(text).type(.subheadline).lineLimit(1); UlmGlyph("down", 14) }
            .foregroundStyle(self.t.ink).padding(.horizontal, 11).frame(minHeight: 34).squareKey(down: false).padding(.vertical, 5).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1), ink = s.enabled ? self.t.ink : self.t.dim
        return AnyView(ZStack(alignment: .leading) {
            Rectangle().fill(ink).frame(height: 4)
            Rectangle().fill(ink).frame(width: 2, height: 16).frame(width: 20, height: 28).squareKey(down: false, enabled: s.enabled).offset(x: x - 10)
        }
        .frame(width: s.width, height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let r = RoundedRectangle(cornerRadius: 3)
        return AnyView(HStack(spacing: 11) {
            if let i = f.icon { UlmGlyph(i, 20).foregroundStyle(self.t.dim) }
            f.content.type(.body).foregroundStyle(self.t.ink)
        }
        .padding(.horizontal, 13).padding(.vertical, 9).frame(minHeight: 44)
        .background(self.t.surface, in: r)
        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.07)).frame(height: 1).padding(.horizontal, 2).padding(.top, 1) }
        .overlay(r.strokeBorder(f.trouble ? Color.coral : f.focused ? self.t.ink : Ulm.edge, lineWidth: f.focused || f.trouble ? 2 : 1)))
    }

    func meter(_ m: Meter) -> AnyView { AnyView(UlmHoleRow(fraction: m.fraction, mark: m.mark)) }
    func progress(_ fraction: Double?) -> AnyView { fraction.map { AnyView(UlmHoleRow(fraction: $0)) } ?? AnyView(UlmCounting()) }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(UlmTool(id: a.icon, title: a.title)) }

    func toolTile(_ x: ToolTile) -> AnyView { AnyView(UlmTool(id: x.icon, title: x.title)) }

    func need(_ n: Need) -> AnyView {
        AnyView(VStack(spacing: 0) {
            UlmLine()
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(n.title).type(.body.weight(.bold)).foregroundStyle(self.t.ink)
                    if !n.line.isEmpty { Text(n.line).type(.subheadline).foregroundStyle(self.t.dim) }
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                n.actions.environment(\.ulmPlace, .row).fixedSize(horizontal: true, vertical: false)
            }
            .padding(.top, 12)
        })
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if f.picking { self.check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { UlmGlyph(f.icon, 24).foregroundStyle(self.t.ink) } }.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.subheadline.weight(f.folder ? .bold : .regular)).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.footnote.monospacedDigit()).foregroundStyle(self.t.dim) }
        }
        .foregroundStyle(self.t.ink).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(value).modifier(BigFigure(size: 56)).tracking(-1.5)
            VStack(alignment: .leading, spacing: 0) {
                Text(unit).type(.subheadline).foregroundStyle(self.t.dim)
                if let word { Text(word.lowercased()).type(.headline) }
            }
        }
        .foregroundStyle(self.t.ink).lineLimit(1))
    }

    /// One sentence where the first row would be. No drawing.
    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 3) {
            Text(e.title).type(.title3)
            if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .foregroundStyle(self.t.ink).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            UlmLine()
            self.heading(title).padding(.top, 12).padding(.bottom, 4)
            ForEach(rows.indices, id: \.self) { i in
                Text(rows[i].text).type(.body).foregroundStyle(Skins.tokens.ink).fixedSize(horizontal: false, vertical: true).padding(.vertical, 9)
                if i < rows.count - 1 { Rectangle().fill(Skins.tokens.line).frame(height: 1).accessibilityHidden(true) }
            }
        }
        .padding(.top, 6))
    }

    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 12) {
            Text(s.text).type(.subheadline).foregroundStyle(self.t.ink).multilineTextAlignment(.leading).lineLimit(3).padding(.vertical, 10)
            if let a = s.action {
                Spacer(minLength: 0)
                Button(action: a.go) { UlmBeside(dome: .black, glyph: a.title == "Undo" ? "undo" : "forward") { Text(a.title).type(.subheadline) } }.buttonStyle(PlainPress())
            }
        }
        .padding(.leading, 14).padding(.trailing, s.action == nil ? 14 : 10).frame(minHeight: 48)
        .background { Rectangle().fill(self.t.surface).shadow(color: .black.opacity(0.18), radius: 5, y: 4) }.overlay(Rectangle().strokeBorder(Ulm.edge)))
    }

    func dialog(_ d: DialogLook) -> AnyView { AnyView(Plate(d: d)) }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(on ? Ulm.onDown : self.t.ink).frame(maxWidth: .infinity, maxHeight: .infinity).squareKey(down: on)
            .overlay(alignment: .top) { if locked { Circle().fill(Ulm.onDown).frame(width: 4, height: 4).padding(.top, 4) } }.padding(.bottom, 2))
    }

    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.subheadline).multilineTextAlignment(.center).foregroundStyle(self.t.dim).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Ulm.recess, in: RoundedRectangle(cornerRadius: 4)).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Ulm.edge)))
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(UlmHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(UlmHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(UlmTools(m: m)) }
}

// MARK: - The rail, the deck, and the plate

/// The computer's name, or the page's, with the glass under it: the same on every page.
private struct UlmRail: View {
    let b: TopBar
    var body: some View {
        let t = Skins.tokens
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                if let c = b.close {
                    Button(action: c.go) { UlmBeside(dome: .black, glyph: "close") { Text(c.title).type(.body).lineLimit(1) } }.buttonStyle(PlainPress())
                } else if let back = b.back {
                    Button(action: back) { UlmDomeCap(dome: .black, size: 28) { UlmGlyph("back", 16) }.frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(PlainPress()).padding(.leading, -8).padding(.trailing, -8).accessibilityLabel("Back")
                }
                if let c = b.computer { c }
                else {
                    Text(b.title).type(b.close == nil ? .body.weight(.bold) : .subheadline).foregroundStyle(b.close == nil ? t.ink : t.dim).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: b.close == nil ? .leading : .trailing).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    if let i = b.items { i }
                    if let a = b.alerts { small("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", b.waiting, a) }
                    if let h = b.help { small("help", "Help", 0, h) }
                }
                .padding(.trailing, -8)
                if let d = b.done {
                    Button(action: d.go) { UlmBeside(dome: .yellow, glyph: "check", enabled: d.enabled) { Text(d.title).type(.body).lineLimit(1) } }.buttonStyle(PlainPress()).disabled(!d.enabled)
                }
            }
            .foregroundStyle(t.ink).frame(minHeight: 46)
            if b.pulse { BarPulse { r, line in UlmMini(r: r, line: line(44)) } }
        }
        .padding(.horizontal, 16).padding(.bottom, b.pulse ? 10 : 2)
        .background { t.bg.ignoresSafeArea() }
    }
    private func small(_ icon: String, _ label: String, _ n: Int, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            UlmDomeCap(dome: .black, size: 28) { if icon == "help" { Text("?").font(.system(size: 16)) } else { UlmGlyph(icon, 17) } }
                .overlay(alignment: .topTrailing) { if n > 0 { InkCount(n: n).offset(x: 9, y: -7) } }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).accessibilityLabel(label)
    }
}

/// An ink disc, half outside the key and never over its glyph.
private struct InkCount: View {
    let n: Int
    var body: some View {
        let t = Skins.tokens
        Text(n > 9 ? "9+" : "\(n)").font(Font.hero(11)).foregroundStyle(t.bg).frame(width: 18, height: 18).background(t.ink, in: Circle()).padding(1.5).background(t.bg, in: Circle())
    }
}

/// One of the five square keys in the bank. The one you're on stays down.
private struct DeckKey: View {
    let i: TabItem, first: Bool, last: Bool
    var body: some View {
        let t = Skins.tokens
        VStack(spacing: 7) {
            UlmGlyph(i.icon, 24).foregroundStyle(i.on ? Ulm.onDown : t.ink).offset(y: i.on ? 1 : 0)
                .frame(maxWidth: .infinity).frame(height: 44).squareKey(down: i.on, first: first, last: last)
                .overlay(alignment: .topTrailing) { if i.badge > 0 { InkCount(n: i.badge).offset(x: 2, y: -8) } }
            Text(i.title).font(Font((Kit.font("Helvetica Neue", 12, i.on ? .bold : .regular) ?? .systemFont(ofSize: 12)) as CTFont)).foregroundStyle(t.ink).lineLimit(1).fixedSize()
        }
    }
}

/// It rises over the keys, so its answer is where the page's was. Its keys wait half a second, so a double press can't confirm.
private struct Plate: View {
    let d: DialogLook
    @State private var ready = false
    var body: some View {
        let t = Skins.tokens
        ZStack(alignment: .bottom) {
            t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(d.title).type(.title2).tracking(-0.3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.body).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                HStack(alignment: .top, spacing: 12) {
                    Spacer(minLength: 0)
                    ForEach(d.buttons.indices, id: \.self) { i in d.buttons[i].frame(maxWidth: 130).environment(\.ulmLeaves, i == 0 && d.buttons.count > 1) }
                }
                .environment(\.ulmPlace, .plate).padding(.top, 8).allowsHitTesting(ready)
            }
            .foregroundStyle(t.ink).padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 12).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background { t.bg.overlay(alignment: .top) { UlmLine() }.ignoresSafeArea(edges: .bottom) }
        }
        .task { try? await Task.sleep(for: .milliseconds(500)); ready = true }
    }
}

// MARK: - What a button is made of

/// Where a round key is: the page's own answer, at the lower right with its name beside it; in a row that needs you; or on the plate.
enum UlmPlace { case page, row, plate }
private struct PlaceKey: EnvironmentKey { static let defaultValue = UlmPlace.page }
private struct LeavesKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var ulmPlace: UlmPlace { get { self[PlaceKey.self] } set { self[PlaceKey.self] = newValue } }
    /// On the plate: the key that leaves things as they are.
    var ulmLeaves: Bool { get { self[LeavesKey.self] } set { self[LeavesKey.self] = newValue } }
}

private struct UlmButton: View {
    let b: ButtonLook
    @Environment(\.ulmPlace) private var place
    @Environment(\.ulmLeaves) private var leaves
    private var ink: Color { b.enabled ? Skins.tokens.ink : Skins.tokens.dim }
    var body: some View {
        switch b.kind {
        case .text:
            b.label.type(.body).foregroundStyle(!b.enabled ? Skins.tokens.dim : b.destructive ? Color.coral : Skins.tokens.ink)
                .frame(minHeight: 44).background { if b.pressed { Ulm.recess.padding(.horizontal, -8) } }.contentShape(Rectangle())
        case .small:
            // a round key with its name beside it, or where four of them share a row, a square one with its name on it
            ViewThatFits(in: .horizontal) {
                UlmBeside(dome: b.destructive ? .red : .black, glyph: b.destructive ? "trash" : "forward", pressed: b.pressed, enabled: b.enabled) { b.label.type(.subheadline).lineLimit(1) }
                b.label.type(.subheadline).foregroundStyle(b.destructive ? Color.coral : ink).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(minHeight: 44).squareKey(down: false, enabled: b.enabled)
            }
        default:
            if let a = b.answer { under(a ? .green : .red, a ? "check" : "close", 72, .body) }
            else if place != .page { under(dome, leaves ? "close" : place == .row || b.kind == .soft ? "forward" : "check", 56, .subheadline) }
            else {
                UlmBeside(dome: dome, glyph: b.kind == .main ? "check" : b.kind == .danger ? "trash" : "forward", size: 44, pressed: b.pressed, enabled: b.enabled, after: true) { b.label.type(.headline) }
                    .frame(maxWidth: b.wide ? .infinity : nil, minHeight: 56, alignment: .trailing).contentShape(Rectangle())
            }
        }
    }
    private var dome: UlmDome { b.kind == .main ? .yellow : b.kind == .danger ? .red : .black }
    private func under(_ d: UlmDome, _ glyph: String, _ size: CGFloat, _ words: T) -> some View {
        VStack(spacing: 9) {
            UlmDomeCap(dome: d, size: size, pressed: b.pressed, enabled: b.enabled) { UlmGlyph(glyph, size > 60 ? 28 : 24) }
            b.label.type(words).multilineTextAlignment(.center).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(4).frame(minWidth: 84).frame(maxWidth: b.answer != nil ? .infinity : nil).contentShape(Rectangle())
    }
}
