import SwiftUI
import UIKit

/// Aqua: Triage as it would have been on the first touch phones of 2007. The design is /tmp/era/aqua/SPEC.md.
final class AquaSkin: Skin {
    let id = "aqua"

    /// The bar behind the clock is black, so the phone's own marks have to be white. Every page inside is light (`shell`).
    var scheme: ColorScheme? { .dark }

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.bg = Palette.hex(0xCBD2DA); t.surface = .white; t.sidebar = Palette.hex(0xE3E9F1)
        t.ink = .black; t.dim = Aq.detail; t.hint = Aq.chev; t.line = Aq.rule; t.edge = Aq.edge; t.track = Palette.hex(0xD3D3D3)
        t.accent = Palette.hex(0x28529A); t.accentInk = .white; t.action = Palette.hex(0x2A5DB0); t.actionInk = .white; t.accentText = t.accent
        t.good = Palette.hex(0x2F7321); t.busy = Palette.hex(0x7A4C04); t.warn = Palette.hex(0xA3130B); t.warnInk = .white; t.danger = t.warn; t.dangerInk = .white
        t.goodText = Palette.hex(0x26611B); t.busyText = t.busy; t.warnText = t.warn; t.headline = Aq.title
        t.selection = Palette.hex(0xCFE0F6); t.selectionInk = .black; t.field = .white; t.button = .white; t.buttonInk = Aq.title
        t.shade = Color.black.opacity(0.4); t.shadow = Color.black.opacity(0.3); t.folder = nil
        t.radius = 9; t.border = 1; t.pad = 10; t.gap = 16; t.inset = 11; t.row = 44
        let f = UIFont.fontNames(forFamilyName: "Helvetica").isEmpty ? "TeX Gyre Heros" : "Helvetica"
        t.fonts = Tokens.Fonts(body: f, bold: f, title: f, mono: "Menlo", number: f)
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle, .title, .title2: return (20, .bold)
        case .title3: return (18, .bold)
        case .headline: return (17, .bold)
        case .body, .callout: return (17, .regular)
        case .subheadline: return (15, .regular)
        case .footnote: return (14, .regular)
        case .caption: return (13, .regular)
        case .caption2: return (12, .regular)
        }
    }
    var rowTitle: T { .body.weight(.bold) }

    // MARK: Icons

    /// Things have their own colored art. Small signs are plain drawings in the color of the words.
    private static let signs: Set<String> = ["check", "down", "up", "back", "close", "more", "search", "undo", "add", "filter", "list", "grid"]

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        if name == "forward" || name == "chevron" { return AnyView(AquaChev().frame(width: side, height: side)) }
        if Self.signs.contains(name) { return AnyView(Image(systemName: symbol).font(.system(size: side / 1.25, weight: .bold)).frame(width: side, height: side)) }
        guard let i = kit.icon(name) else { return nil }
        let big = side * 1.3
        return AnyView(Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: big, height: big))
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(AquaStripes()) }

    func shell(_ s: Shell) -> AnyView {
        AnyView(Group {
            if s.wide {
                HStack(spacing: 0) {
                    if !s.full { sidebar(s.sidebar).frame(width: 248); Rectangle().fill(Palette.hex(0x7D8792)).frame(width: 1).ignoresSafeArea() }
                    s.page(0).frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    s.page(0).frame(maxHeight: .infinity)
                    if !s.typing && !s.full { tabBar(s.tabs) }
                }
            }
        }
        .environment(\.colorScheme, .light))
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView { AnyView(AquaTabs(tabs: tabs)) }
    func sidebar(_ s: Sidebar) -> AnyView { AnyView(AquaSide(s: s)) }
    func topBar(_ b: TopBar) -> AnyView { AnyView(AquaBar(b: b)) }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 6) {
            if c.live { Image(systemName: "laptopcomputer").font(.system(size: 14, weight: .semibold)) } else { AquaSpinner(color: .white).frame(width: 14, height: 14) }
            Text(c.name).type(.caption.weight(.bold)).lineLimit(1)
            if c.count > 1 { Text("\(c.index + 1)/\(c.count)").type(.caption2) }
            Image(systemName: "arrowtriangle.down.fill").font(.system(size: 8))
        }
        .aqRaised().foregroundStyle(.white).padding(.horizontal, 10).frame(minHeight: 30).background { AquaKeyFace() }.padding(.vertical, 7))
    }

    /// The page's name is on the bar, and the pulse on the strip under it. Here, only what the page found.
    func header(_ h: Header) -> AnyView {
        guard !h.quiet, let words = h.sentence else { return AnyView(Color.clear.frame(height: 0).padding(.bottom, -t.gap)) }
        return AnyView(VStack(alignment: .leading, spacing: 2) {
            if let o = h.over { Text(o).type(.footnote).foregroundStyle(Aq.head) }
            Text(words).type(.title).foregroundStyle(Aq.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(Aq.head).fixedSize(horizontal: false, vertical: true) }
        }
        .aqPressed().padding(.horizontal, 16).padding(.top, 4).padding(.bottom, -4).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.states = [Aq.ink, Aq.ink, Aq.hot]; p.old = 0.42; p.dot = 1.35; p.ends = 0
        switch size {
        case .small: p.width = 1.7; p.gap = 10; p.speed = 80; p.base = 0.74; p.top = 0.18
        case .home: p.width = 2.2; p.gap = 15; p.speed = 112; p.base = 0.76; p.top = 0.14
        case .heart: p.width = 2.4; p.gap = 18; p.speed = 112; p.base = 0.76; p.top = 0.12
        }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 7) {
            if let x = p.title { x.type(.headline).foregroundStyle(Aq.head).aqPressed().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10) }
            if p.clear { p.content } else { card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).aqPressed().fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10) }
        }
        .padding(.horizontal, self.t.pad))
    }

    func heading(_ text: String) -> AnyView { AnyView(Text(eraCapitals(text)).type(.headline).foregroundStyle(Aq.head).aqPressed().frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 28, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 11).padding(.vertical, place.flush ? 0 : 8)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { AquaRule().padding(.horizontal, 1) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background { AquaTable() }) }
    func pressedRow() -> AnyView { AnyView(Aq.chosen.opacity(0.28)) }

    /// An AI's question is a call: someone's waiting, and its two answers stand on a dark dock.
    func foot(_ content: AnyView, answer: Bool) -> AnyView {
        guard answer else {
            return AnyView(content.padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: 640).frame(maxWidth: .infinity)
                .background { AquaStripes().overlay(alignment: .top) { Rectangle().fill(Aq.edge).frame(height: 1) }.ignoresSafeArea() })
        }
        return AnyView(content.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background { Rectangle().fill(Aq.dock).overlay(alignment: .top) { Rectangle().fill(Palette.hex(0xA9B0B8)).frame(height: 1) }.ignoresSafeArea() })
    }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(AquaButton(b: b)) }
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { AnyView(AquaSwitch(on: on).opacity(enabled ? 1 : 0.45)) }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        let on = s != .off
        return AnyView(Canvas { g, z in
            var p = Path()
            if s == .on { p.move(to: CGPoint(x: 4.4, y: 13.6)); p.addLine(to: CGPoint(x: 8.8, y: 18.8)); p.addLine(to: CGPoint(x: 18.4, y: 3.6)) }
            else if s == .some { p.move(to: CGPoint(x: 5.2, y: 14)); p.addLine(to: CGPoint(x: 14.8, y: 14)) }
            g.stroke(p, with: .color(Palette.hex(0x10243F)), style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 24, height: 28)
        .background(alignment: .bottomLeading) { AquaGel(fill: on ? Aq.gelBlue : Aq.gelWhite, edge: Palette.hex(on ? 0x24528F : 0x7E7E7E), r: 4, below: 0.8).frame(width: 20, height: 20).padding(.bottom, 4) }
        .opacity(enabled ? 1 : 0.5))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i).type(.subheadline).brightness(o.on ? 1 : 0) }
                        if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(.bold)).multilineTextAlignment(.center).minimumScaleFactor(0.8).shadow(color: o.on ? .black.opacity(0.55) : .white, radius: 0, y: o.on ? -1 : 1) }
                    }
                    .foregroundStyle(o.on ? .white : Aq.head).padding(.horizontal, 6).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                    .background(o.on ? Aq.key : Aq.white)
                    .overlay(alignment: .top) { if o.on { LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom).frame(height: 5) } }
                    .overlay(alignment: .leading) { if o.id != c.options.first?.id { Palette.hex(0x7D8792).frame(width: 1) } }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true).clipShape(shape).overlay(shape.strokeBorder(Palette.hex(0x5F6B79), lineWidth: 1)))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) { Text(text).type(.body).lineLimit(1); AquaChev(down: true) }.foregroundStyle(Aq.value).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 12 + (s.width - 24) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            AquaGel(fill: aqShine((0, 0x8C8C8C), (1, 0xF1F1F1)), edge: Palette.hex(0x808080), r: 4.5, light: 0, below: 0.8).frame(height: 9)
            Capsule().fill(Aq.fillBlue).overlay(Capsule().strokeBorder(Palette.hex(0x2B5C9A), lineWidth: 1)).frame(width: max(9, x), height: 9)
            AquaGel(fill: Aq.gelWhite, edge: Palette.hex(0x7E868F), r: 12, light: 0, below: 0.6).frame(width: 24, height: 24).shadow(color: .black.opacity(0.3), radius: 1.5, y: 1).offset(x: x - 12)
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let find = f.icon == "search", shape = RoundedRectangle(cornerRadius: find ? 18 : 9, style: .continuous)
        return AnyView(HStack(spacing: 8) {
            if let i = f.icon { Icon(i).type(.subheadline).foregroundStyle(Palette.hex(0x5A5A5A)) }
            f.content.type(.body).foregroundStyle(Color.black)
        }
        .environment(\.colorScheme, .light)
        .padding(.horizontal, 12).padding(.vertical, find ? 6 : 10).frame(minHeight: find ? 36 : 45)
        .background {
            ZStack(alignment: .top) {
                shape.fill(Color.white.opacity(0.8)).offset(y: 1); shape.fill(Color.white)
                LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom).frame(height: 5).padding(.horizontal, find ? 12 : 5)
                shape.strokeBorder(f.trouble ? self.t.warn : f.focused ? Palette.hex(0x3A7AD9) : Palette.hex(find ? 0x7F868E : 0x9FA6AE), lineWidth: f.focused || f.trouble ? 2 : 1)
            }
            .clipShape(shape.inset(by: -1))
        }
        .padding(.vertical, find ? 4 : 0))
    }

    func meter(_ m: Meter) -> AnyView {
        AnyView(AquaTube(part: m.fraction, fill: m.tone == .busy || m.tone == .warn ? Aq.fillAmber : m.tone == .good ? Aq.fillGreen : Aq.fillBlue, mark: m.mark).padding(.vertical, 2))
    }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(AquaSpinner()) }
        return AnyView(AquaTube(part: f, fill: Aq.fillBlue, tall: 14))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(AquaRound(look: a)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(HStack(spacing: 10) {
            AquaTile(name: x.icon, side: 29)
            VStack(alignment: .leading, spacing: 0) { Text(x.title).type(.headline); if !x.brief.isEmpty { Text(x.brief).type(.footnote).foregroundStyle(self.t.dim) } }.multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        card(AnyView(VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Group { if let i = self.kit.icon(n.warm ? "warning" : n.icon) { Image(uiImage: i).resizable().scaledToFit() } }.frame(width: 44, height: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(n.title).type(.headline)
                    if !n.line.isEmpty { Text(n.line).type(.subheadline).foregroundStyle(self.t.dim) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            n.actions
        }
        .padding(12)))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        let list = VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 10) {
                    AquaTile(name: rows[i].icon, side: 29)
                    Text(rows[i].text).type(.body).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).padding(.vertical, 7).frame(minHeight: 44).accessibilityElement(children: .combine)
                .overlay(alignment: .bottom) { if i < rows.count - 1 { AquaRule().padding(.horizontal, 1) } }
            }
        }
        return AnyView(VStack(alignment: .leading, spacing: 7) { heading(title); card(AnyView(list)) }.padding(.top, 8))
    }

    func shares(_ parts: [Share]) -> AnyView {
        AnyView(GeometryReader { g in
            HStack(spacing: 0) {
                ForEach(parts) { x in
                    Rectangle().fill(x.state == .off ? Aq.gelWhite : Aq.fillAmber).overlay(alignment: .trailing) { Color.black.opacity(0.35).frame(width: 1) }.frame(width: max(4, g.size.width * CGFloat(x.part)))
                }
            }
        }
        .frame(height: 22).clipped().overlay(Rectangle().strokeBorder(Palette.hex(0x7E7E7E), lineWidth: 1)))
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            face(f).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.headline).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.subheadline).foregroundStyle(Aq.value) }
        }
        .foregroundStyle(Color.black).contentShape(Rectangle()))
    }
    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 5) {
            face(f).frame(width: 64, height: 64).shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                .overlay(alignment: .topTrailing) { if f.picking { self.check(f.picked ? .on : .off, enabled: true).offset(x: 8, y: -8) } }
            Text(f.name).type(.caption.weight(.bold)).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: " · ")).type(.caption2).foregroundStyle(Aq.head).lineLimit(1).minimumScaleFactor(0.8)
        }
        .aqPressed().foregroundStyle(Aq.title).padding(6).frame(maxWidth: .infinity)
        .background(f.picked ? Color.white.opacity(0.6) : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()))
    }
    @ViewBuilder private func face(_ f: FileLook) -> some View {
        if let x = f.thumb { x } else if let i = kit.icon(f.folder ? "folder" : f.icon) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit() } else { Icon(f.icon) }
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(value).modifier(BigFigure(size: 64)).fontWeight(.bold)
            VStack(alignment: .leading, spacing: 0) { Text(unit).type(.body); if let word { Text(word).type(.headline) } }
        }
        .foregroundStyle(Aq.ink).lineLimit(1))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 4) {
            Group { if let i = self.kit.icon(e.icon) { Image(uiImage: i).resizable().scaledToFit().frame(width: 48, height: 48).padding(.bottom, 4) } }.accessibilityHidden(true)
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.vertical, 12))
    }

    /// A black bar with what just happened. A question that's waiting keeps clear of the pulse.
    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if let i = s.icon, let p = self.kit.icon(i) { Image(uiImage: p).resizable().scaledToFit().frame(width: 26, height: 26) }
            Text(s.text).type(.subheadline).lineLimit(3).multilineTextAlignment(.leading).padding(.vertical, 11)
            if let a = s.action { Spacer(minLength: 0); AquaBarButton(title: a.title, go: a.go) }
        }
        .foregroundStyle(.white).padding(.leading, 14).padding(.trailing, s.action == nil ? 14 : 8).frame(minHeight: 46)
        .background(Palette.hex(0x101215).opacity(0.92), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        .padding(.top, s.icon == "ai" ? 36 : 0))
    }

    func dialog(_ d: DialogLook) -> AnyView { AnyView(AquaAlert(d: d)) }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.type(.subheadline.weight(.bold)).foregroundStyle(on ? .white : .black).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { AquaGel(fill: on ? Aq.blue : aqShine((0, 0xFFFFFF), (1, 0xE6E9EC)), edge: Palette.hex(0x7D8792), r: 6, light: on ? 0.3 : 0, below: 0.5) })
    }
    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.subheadline).multilineTextAlignment(.center).foregroundStyle(Aq.head).aqPressed().padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { AquaGel(fill: aqShine((0, 0xBCC4CE), (0.1, 0xD5DAE0), (1, 0xE1E5E9)), edge: Aq.edge, r: 9, light: 0, below: 0.8) })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(AquaHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(AquaHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(AquaTools(m: m)) }
}
