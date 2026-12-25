import SwiftUI
import UIKit

/// Macintosh: a pocket Triage on a one-bit screen, about 1991. Paper, index tabs, drawers, and slips. The pulse is ink on ruled
/// paper. The design is /tmp/era/mac1bit/SPEC.md.
final class MacintoshSkin: Skin {
    let id = "mac1bit"
    var scheme: ColorScheme? { .light }

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.bg = .white; t.surface = .white; t.sidebar = .white
        t.ink = .black; t.dim = .black; t.hint = .black; t.line = .black; t.edge = .black; t.track = Color(white: 0.8)
        t.accent = .black; t.accentInk = .white; t.action = .black; t.actionInk = .white
        t.good = .black; t.busy = .black; t.warn = .black; t.warnInk = .white
        t.accentText = .black; t.goodText = .black; t.busyText = .black; t.warnText = .black; t.danger = .black; t.dangerInk = .white
        t.selection = .white; t.selectionInk = .black; t.field = .white; t.button = .white; t.buttonInk = .black
        t.shade = .clear; t.shadow = .clear; t.folder = .black
        let u = MacDot.u
        t.radius = 0; t.border = u; t.pad = 10 * u; t.inset = 10 * u; t.gap = 11 * u; t.row = 44
        t.fonts = Tokens.Fonts(body: "Ward 12", bold: "Ward 12", title: "Ward 24", mono: "Ward Mono 12", number: "Ward 48")
        return t
    }

    /// In points, for a dot of four pixels on a screen of three to a point. `cut` puts them on the dots there are.
    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle, .title: return (42.667, .bold)
        case .title2, .title3, .headline: return (21.333, .bold)
        case .body, .callout, .subheadline: return (21.333, .regular)
        case .footnote, .caption, .caption2: return (16, .regular)
        }
    }
    /// Each face is drawn for one size: a letter's dot is the screen's dot.
    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat) {
        guard family.hasPrefix("Ward") else { return (family, points) }
        let u = MacDot.u, n = points / u
        if family.hasPrefix("Ward Mono") { return (family, 16 * u) }
        return n < 15 ? ("Ward 9", 12 * u) : n < 26 ? ("Ward 12", 16 * u) : n < 44 ? ("Ward 24", 32 * u) : ("Ward 48", 64 * u)
    }

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        switch name {
        case "forward", "chevron": return AnyView(MacArrow())
        case "down", "up": return AnyView(MacArrow(way: name))
        default: return kit.icon(name) == nil ? nil : AnyView(MacPicture(name: name, big: side >= 30 * MacDot.u))
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(Color.white) }

    func shell(_ s: Shell) -> AnyView {
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full { sidebar(s.sidebar).frame(width: 260); Rectangle().fill(Color.black).frame(width: MacDot.u).ignoresSafeArea() }
                s.page(0).frame(maxWidth: .infinity)
            })
        }
        return AnyView(VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity)
            if !s.typing && !s.full { tabBar(s.tabs) }
        })
    }
    func tabBar(_ tabs: [TabItem]) -> AnyView { AnyView(MacTabs(tabs: tabs)) }
    func sidebar(_ s: Sidebar) -> AnyView { AnyView(MacSide(s: s)) }
    func topBar(_ b: TopBar) -> AnyView { AnyView(MacBar(b: b)) }

    /// A pop-up menu with the computer's name.
    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: dots(8)) {
            MacPicture(name: "appmark")
            Text(c.name).type(.headline).lineLimit(1)
            if !c.live { Text("…").type(.headline) }
            if c.count > 1 { Text("\(c.index + 1) of \(c.count)").type(.caption2).lineLimit(1) }
            MacArrow(way: "down")
        }
        .foregroundStyle(Color.black).padding(.horizontal, dots(8)).frame(minHeight: dots(26)).background { MacFrame(raised: true) }
        .padding(.trailing, dots(1)).frame(minHeight: 44).contentShape(Rectangle()))
    }

    /// The pulse is on its own strip under the top bar.
    func header(_ h: Header) -> AnyView {
        guard !h.quiet, let words = h.sentence ?? (h.root ? h.title : nil) else { return AnyView(Color.clear.frame(height: 0).padding(.bottom, -t.gap)) }
        return AnyView(VStack(alignment: .leading, spacing: dots(2)) {
            if let o = h.over { Text(o).type(.body) }
            Text(words).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let n = h.note { Text(n).type(.body).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, self.t.pad).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pulse(_ size: PulseSize) -> PulseLook {
        let u = MacDot.u
        var p = PulseLook()
        p.color = .black; p.snap = u; p.width = 2 * u; p.old = 1; p.ends = 0; p.speed = 60 * u
        switch size {
        case .small: p.gap = 10 * u; p.dot = 1; p.base = 0.72; p.top = 0.14
        case .home: p.gap = 12 * u; p.dot = 1.5; p.base = 0.7; p.top = 0.125
        case .heart: p.gap = 14 * u; p.dot = 1.5; p.base = 0.7; p.top = 0.125
        }
        return p
    }

    // MARK: Groups and rows

    /// A group with a name is a drawer; one without is a box.
    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            if let x = p.title {
                if p.clear { x.type(.headline).padding(.horizontal, self.t.pad).padding(.bottom, dots(5)) } else { MacDrawerFront(title: AnyView(x.type(.headline))) }
            }
            if p.clear { p.content.padding(.horizontal, self.t.pad) }
            else if p.title != nil { p.content }
            else { card(p.content).padding(.horizontal, self.t.pad) }
            if let n = p.note { n.type(.footnote).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, self.t.pad).padding(.top, dots(4)) }
        }
        .foregroundStyle(Color.black))
    }

    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.headline).foregroundStyle(Color.black).frame(maxWidth: .infinity, alignment: .leading)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : dots(22), alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : self.t.inset).padding(.vertical, place.flush ? 0 : dots(6))
            .overlay(alignment: .bottom) { if !place.last && !place.bare { MacDotted().padding(.horizontal, self.t.inset) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background { MacFrame() }) }
    func pressedRow() -> AnyView { AnyView(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u * 2)) }

    func foot(_ content: AnyView, answer: Bool) -> AnyView {
        AnyView(content.padding(.horizontal, self.t.pad).padding(.vertical, dots(7)).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background { Color.white.overlay(alignment: .top) { MacLine() }.ignoresSafeArea() })
    }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(MacButton(b: b)) }

    /// There are no switches here: on or off is a box with an X, before its words.
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { AnyView(MacBox(state: on ? .on : .off, enabled: enabled)) }
    var toggleLeads: Bool { true }
    func check(_ s: CheckState, enabled: Bool) -> AnyView { AnyView(MacBox(state: s, enabled: enabled)) }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: dots(4)) {
                        if let i = o.icon { MacPicture(name: i) }
                        if !o.title.isEmpty { Text(o.title).type(.headline).multilineTextAlignment(.center) }
                    }
                    .foregroundStyle(Color.black).padding(.horizontal, dots(3)).padding(.vertical, dots(5)).frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity).background(Color.white)
                    .modifier(MacInvert(on: o.on))
                    .overlay(alignment: .leading) { if o.id != c.options.first?.id { Rectangle().fill(Color.black).frame(width: MacDot.u) } }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u).allowsHitTesting(false)))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: dots(7)) { Text(text).type(.body).lineLimit(1); MacArrow(way: "down") }
            .foregroundStyle(Color.black).padding(.horizontal, dots(7)).frame(minHeight: dots(22)).background { MacFrame(raised: true) }.padding(.trailing, dots(1)).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let w = dots(12), x = (s.width - w) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Group { if s.enabled { MacFill(.light).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u)) } else { MacOff() } }.frame(height: dots(6))
            if s.enabled { MacFrame().overlay { Rectangle().fill(Color.black).frame(width: dots(2), height: dots(10)) }.frame(width: w, height: dots(20)).offset(x: x) }
        }
        .frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        AnyView(HStack(spacing: dots(7)) {
            if f.icon == "search" { Text("Find:").type(.headline).accessibilityHidden(true) }
            f.content.type(.body).foregroundStyle(Color.black).padding(.horizontal, dots(6)).padding(.vertical, dots(5)).frame(minHeight: 44).background { MacFrame(n: f.focused || f.trouble ? 2 : 1) }
        }
        .foregroundStyle(Color.black))
    }

    /// The words say it too: more than it should be is darker, and full is black.
    func meter(_ m: Meter) -> AnyView {
        AnyView(GeometryReader { g in
            let u = MacDot.u, w = ((g.size.width - 2 * u) * CGFloat(min(max(m.fraction, 0), 1)) / u).rounded() * u
            ZStack(alignment: .leading) {
                MacFrame()
                if w > 0 {
                    Group { if m.tone == .warn { Color.black } else { MacFill(m.tone == .busy ? .dark : .medium) } }.frame(width: w, height: 9 * u).offset(x: u)
                    if w < g.size.width - 2 * u { Rectangle().fill(Color.black).frame(width: u).offset(x: u + w) }
                }
                if let k = m.mark { Rectangle().fill(Color.black).frame(width: u, height: 15 * u).offset(x: (g.size.width * CGFloat(min(max(k, 0), 1)) / u).rounded() * u) }
            }
        }
        .frame(height: dots(11)).padding(.vertical, dots(1)).accessibilityHidden(true))
    }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(MacWatch()) }
        return meter(Meter(fraction: f, tone: .busy))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(MacRound(look: a)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(VStack(spacing: dots(3)) {
            MacPicture(name: x.icon, big: true).modifier(MacInvert(on: x.on))
            Text(x.title + (x.on ? ": On" : "")).type(.caption2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.black).frame(maxWidth: .infinity, minHeight: dots(59), alignment: .top).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        card(AnyView(VStack(alignment: .leading, spacing: dots(8)) {
            HStack(alignment: .top, spacing: dots(10)) {
                MacPicture(name: n.warm ? "warning" : n.icon, big: true)
                VStack(alignment: .leading, spacing: dots(2)) { Text(n.title).type(.headline); if !n.line.isEmpty { Text(n.line).type(.body) } }.fixedSize(horizontal: false, vertical: true)
            }
            n.actions
        }
        .padding(dots(10))))
    }

    /// One plain fact a line, with a dot before it.
    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: dots(3)) {
            Text(title + ":").type(.headline).padding(.top, dots(4))
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: dots(6)) { Text("•").accessibilityHidden(true); Text(rows[i].text).fixedSize(horizontal: false, vertical: true) }.type(.body).accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.black))
    }

    /// Black is ready to free. The rest is only counted.
    func shares(_ parts: [Share]) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: dots(4)) {
            GeometryReader { g in
                HStack(spacing: 0) {
                    ForEach(parts) { x in
                        Group { if x.state == .off { MacFill(.light) } else if x.state == .some { MacFill(.dark) } else { Color.black } }
                            .overlay(alignment: .trailing) { if x.id != parts.last?.id { Rectangle().fill(x.state == .on ? Color.white : Color.black).frame(width: MacDot.u) } }
                            .frame(width: max(dots(4), g.size.width * CGFloat(x.part)))
                    }
                }
            }
            .frame(height: dots(18)).clipped().padding(MacDot.u).background { MacFrame() }
            HStack(spacing: dots(5)) {
                Color.black.frame(width: dots(12), height: dots(12)); Text("Ready to free")
                MacFill(.light).frame(width: dots(12), height: dots(12)).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u)).padding(.leading, dots(8)); Text("Your call")
            }
            .type(.caption2)
        })
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: dots(8)) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            MacPicture(name: f.folder ? "folder" : f.icon)
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).type(.body.weight(f.picked ? .bold : .regular)).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).lineLimit(1) }
            }
            Spacer(minLength: dots(3))
            if !f.size.isEmpty { Text(f.size).type(.footnote).lineLimit(1) }
        }
        .foregroundStyle(Color.black).contentShape(Rectangle()))
    }
    /// A picture is shown as it is, in a plain frame: nobody can judge a photo in one bit.
    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: dots(4)) {
            Group { if let x = f.thumb { x.overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u)) } else { MacPicture(name: f.folder ? "folder" : f.icon, big: true) } }.frame(width: dots(48), height: dots(48))
                .overlay(alignment: .topTrailing) { if f.picking { self.check(f.picked ? .on : .off, enabled: true).offset(x: dots(6), y: -dots(4)) } }
            Text(f.name).type(.caption2.weight(f.picked ? .bold : .regular)).lineLimit(2).multilineTextAlignment(.center)
            if !f.size.isEmpty { Text(f.size).type(.caption2).lineLimit(1) }
        }
        .foregroundStyle(Color.black).padding(dots(3)).frame(maxWidth: .infinity).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: dots(8)) {
            Text(value).modifier(BigFigure(size: 85.333))
            VStack(alignment: .leading, spacing: 0) { Text(unit).type(.body); if let word { Text(word).type(.headline) } }
        }
        .foregroundStyle(Color.black).lineLimit(1).fixedSize())
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: dots(4)) {
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.body) }
            if let a = e.action { a.padding(.top, dots(6)) }
        }
        .foregroundStyle(Color.black).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.vertical, dots(12)))
    }

    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: dots(10)) {
            if let i = s.icon { MacPicture(name: i) }
            Text(s.text).type(.body).lineLimit(3).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.vertical, dots(7))
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .small)).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, dots(9)).frame(minHeight: 44).background { MacFrame(raised: true) })
    }

    func dialog(_ d: DialogLook) -> AnyView { AnyView(MacQuestion(d: d)) }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(Color.black).frame(maxWidth: .infinity, maxHeight: .infinity).background { MacFrame() }.modifier(MacInvert(on: on)))
    }
    func pad(_ hint: String) -> AnyView {
        AnyView(MacFill(.light).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u))
            .overlay { Text(hint).type(.footnote).multilineTextAlignment(.center).foregroundStyle(Color.black).padding(.horizontal, dots(8)).padding(.vertical, dots(4)).background { MacFrame() }.padding(dots(6)) })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(MacHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(MacHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(MacTools(m: m)) }
}

/// White is black and black is white.
struct MacInvert: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.colorInvert() } else { content } }
}

private struct MacButton: View {
    let b: ButtonLook
    @Environment(\.macAsking) private var asking
    var body: some View {
        let tall = b.kind == .main || b.kind == .soft || b.kind == .danger, ring = asking && b.kind == .main
        b.label.type(b.enabled ? .headline : .body).multilineTextAlignment(.center).lineLimit(b.kind == .small ? 1 : 3).foregroundStyle(Color.black)
            .padding(.horizontal, dots(b.kind == .small ? 7 : 10)).padding(.vertical, dots(3))
            .frame(minWidth: tall ? dots(59) : dots(28)).frame(maxWidth: b.wide && !asking ? .infinity : nil, minHeight: dots(tall ? 32 : 24))
            .background { MacFace(enabled: b.enabled) }.modifier(MacInvert(on: b.pressed))
            .background { if ring && b.enabled { MacFace(ring: true) } }
            .padding(.vertical, tall ? 0 : dots(3)).contentShape(Rectangle())
    }
}

/// A picture button: it stands one dot off the paper, and goes down onto its shadow when pressed.
private struct MacRound: View {
    let look: RoundLook
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: dots(5)) {
            if look.pinned { MacPicture(name: look.icon, big: true).modifier(MacInvert(on: look.on)) } else {
                MacPicture(name: look.icon, big: true).frame(width: dots(54), height: dots(42)).background { if enabled { MacFrame(raised: true) } else { MacOff() } }
            }
            Text(look.title).type(.caption2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.black).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}

/// The sign at the left, the question in bold, the likely answer last with a ring. A fifth of the screen stays above it, and
/// nothing behind is dimmed.
private struct MacQuestion: View {
    let d: DialogLook
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                Color.black.opacity(0.001).ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: dots(13)) {
                        if g.size.width > dots(220) { MacPicture(name: "appmark", big: true) }
                        VStack(alignment: .leading, spacing: dots(6)) {
                            Text(d.title).type(.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                            if let m = d.message { DialogScroll { m.type(.body).frame(maxWidth: .infinity, alignment: .leading) } }
                            if let f = d.fields { f }
                        }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: dots(17)) { ForEach(d.buttons.indices, id: \.self) { d.buttons[$0].fixedSize() } }
                        VStack(alignment: .trailing, spacing: dots(13)) { ForEach(d.buttons.indices.reversed(), id: \.self) { d.buttons[$0] } }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, dots(20)).environment(\.macAsking, true)
                }
                .foregroundStyle(Color.black).padding(.horizontal, dots(17)).padding(.vertical, dots(19))
                // one black, one white, two black
                .background { ZStack { MacFrame(); MacFrame(n: 2).padding(dots(2)) } }
                .frame(maxWidth: dots(380)).padding(.horizontal, dots(8)).padding(.top, max(0, (g.size.height - 80) / 5))
            }
            .frame(maxWidth: .infinity)
        }
    }
}
