import SwiftUI

/// Daybook: a pocket planner. Cream paper with dots, a cloth cover, washi tape for names, and two inks: plum for the computer,
/// blue for you. Evening turns the paper blue. The design is /tmp/era/planner/SPEC.md.
///
/// Lists are written straight on the page, so `card` draws nothing; only a slip of paper (`box`, a question) has a surface.
final class DaybookSkin: Skin {
    let id = "daybook"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.accent = Paper.yours; t.accentText = Paper.yours; t.accentInk = Paper.paper
        t.action = Paper.need; t.actionInk = kit.color("accentInk"); t.warn = Paper.need; t.warnText = Paper.need; t.danger = Paper.need; t.dangerInk = kit.color("accentInk")
        t.good = Paper.ink; t.busy = Paper.need; t.goodText = Paper.ink; t.busyText = Paper.need
        t.edge = Paper.edge; t.track = Paper.rule; t.hint = t.dim; t.shadow = Paper.shade.opacity(0.4); t.shade = Paper.shade.opacity(0.35)
        t.sidebar = Paper.cover; t.pad = 20; t.gap = 20; t.inset = 0; t.radius = 8; t.row = 52; t.buttonHeight = 48; t.field_ = 44
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (32, .regular)
        case .title: return (28, .regular)
        case .title2: return (26, .regular)
        case .title3: return (20, .medium)
        case .headline: return (16, .bold)
        case .body, .callout: return (16, .medium)
        case .subheadline: return (15, .medium)
        case .footnote: return (14, .medium)
        case .caption: return (13, .medium)
        case .caption2: return (12, .medium)
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(DottedPaper()) }

    func shell(_ s: Shell) -> AnyView {
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full { self.sidebar(s.sidebar).frame(width: 196).zIndex(1) }
                s.page(0).frame(maxWidth: .infinity)
            })
        }
        let bar = !s.typing && !s.full
        return AnyView(VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity).overlay(alignment: .bottom) { if bar { PageFoot() } }
            if bar { self.tabBar(s.tabs).zIndex(1) }
        })
    }

    private static let tapes: [Pane: String] = [.home: "tapeHome", .heart: "tapeHeart", .files: "tapeFiles", .remote: "tapeApps", .tools: "tapeTools", .settings: "tapeSettings", .help: "tapePinned"]

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 4) { ForEach(tabs) { i in self.tab(i) } }
            .frame(height: 58, alignment: .top).padding(.horizontal, 10).background { Cloth().ignoresSafeArea() })
    }
    private func tab(_ i: TabItem) -> some View {
        TabButton(i) {
            VStack(spacing: 1) {
                TabIcon(i, side: 24)
                Text(i.title).font(Paper.round(12, i.on ? .bold : .medium)).foregroundStyle(Paper.ink).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.bottom, 6).frame(maxWidth: .infinity).frame(height: i.on ? 66 : 58, alignment: .bottom)
            .background { self.tag(i) }
            .overlay(alignment: .topTrailing) { if i.on { Ribbon().frame(width: 11, height: 22).padding(.trailing, 9) } }
        }
        .offset(y: i.on ? -4 : 0).zIndex(i.on ? 1 : 0)
    }
    private func tag(_ i: TabItem) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(bottomLeading: 11, bottomTrailing: 11), style: .continuous)
        return shape.fill(i.on ? Paper.paper : Paper.c(Self.tapes[i.pane] ?? "tapeSettings"))
            // where it slides under the page
            .overlay { if !i.on { LinearGradient(colors: [Paper.shade.opacity(0.4), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.16)).clipShape(shape) } }
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(s.computers) { c in
                    ComputerRow(c) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.name).type(.body.weight(.bold)).lineLimit(1)
                            Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting…").type(.footnote)
                        }
                        .foregroundStyle(Paper.onCover).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    }
                }
                Button(action: s.more) { Text("Switch or pair…").type(.footnote.weight(.bold)).foregroundStyle(Paper.onCover).padding(.horizontal, 14).frame(minHeight: 44) }.buttonStyle(PlainPress())
                ForEach(s.pages) { i in self.sideTab(i) }
            }
            .padding(.vertical, 12)
        }
        .background { Cloth().ignoresSafeArea() })
    }
    private func sideTab(_ i: TabItem) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(topLeading: 9, bottomLeading: 9), style: .continuous)
        return TabButton(i) {
            HStack(spacing: 10) { TabIcon(i, side: 24); Text(i.title).type(.body.weight(i.on ? .bold : .medium)).foregroundStyle(Paper.ink); Spacer(minLength: 0) }
                .padding(.horizontal, 12).frame(minHeight: 46).background { shape.fill(i.on ? Paper.paper : Paper.c(Self.tapes[i.pane] ?? "tapeSettings")) }
        }
        .padding(.leading, i.on ? 10 : 20)
    }

    func topBar(_ b: TopBar) -> AnyView {
        AnyView(HStack(spacing: 2) {
            if let c = b.close { Button(c.title, action: c.go).buttonStyle(SkinButton(kind: .text)).fixedSize() }
            else if let back = b.back { BarIcon("back", "Back", back) }
            if let c = b.computer { c } else if !b.root { self.name(b) }
            Spacer(minLength: 4)
            if b.pulse { self.small(b) }
            if let i = b.items { HStack(spacing: 2) { i } }
            if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
            if let h = b.help { BarIcon("help", "Help", h).padding(.leading, -6) }
            if let d = b.done { Button(d.title, action: d.go).buttonStyle(SkinButton(kind: .text)).disabled(!d.enabled).fixedSize() }
        }
        .foregroundStyle(Paper.ink)
        .padding(.leading, b.back != nil && b.close == nil ? 6 : 20).padding(.trailing, b.done != nil || (b.help == nil && b.alerts == nil && b.items == nil) ? 20 : 8)
        .frame(minHeight: 48).background { DottedPaper().ignoresSafeArea() })
    }
    /// The pulse in the corner of the page: the line, the number, and (when there's room) the word.
    private func small(_ b: TopBar) -> some View {
        BarPulse { r, line in
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { line(30).frame(width: 66); Text(r.live ? "\(r.number) \(r.word)" : "–").type(.footnote).fixedSize() }
                HStack(spacing: 6) { line(30).frame(width: 44); Text(r.number).type(.footnote).fixedSize() }
                Color.clear.frame(width: 0, height: 0)
            }
            .foregroundStyle(Paper.ink)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    private func name(_ b: TopBar) -> some View {
        VStack(alignment: .leading, spacing: -2) {
            Text(b.title).font(b.close == nil ? Paper.serif(27) : Paper.round(16, .bold)).lineLimit(1).minimumScaleFactor(0.65)
            if let w = b.whose { Text(w).type(.caption).foregroundStyle(Paper.soft).lineLimit(1) }
        }
        .padding(.leading, b.close == nil ? 0 : 12).layoutPriority(1).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 7) {
            Circle().fill(c.live ? Paper.c("switchOn") : Paper.edge).frame(width: 8, height: 8)
            Text(c.name).type(.body.weight(.bold)).lineLimit(1)
            Icon("down").type(.footnote)
            if c.count > 1 { HStack(spacing: 4) { ForEach(0..<c.count, id: \.self) { i in Circle().fill(i == c.index ? Paper.yours : Paper.rule).frame(width: 6, height: 6) } } }
        }
        .foregroundStyle(Paper.ink).frame(minHeight: 44))
    }

    func header(_ h: Header) -> AnyView {
        let words = h.sentence ?? (h.root && !h.quiet ? h.title : nil)
        guard let words else { return AnyView(EmptyView()) }
        return AnyView(VStack(alignment: .leading, spacing: 3) {
            if h.root && h.sentence != nil { Text(h.title).type(.subheadline).foregroundStyle(Paper.soft) }
            HStack(alignment: .top) {
                Text(words).type(h.root ? .largeTitle : .title2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if h.root && h.sentence == nil && h.title == "Settings" { Sticker(name: "pot", width: 44, tilt: 4).frame(height: 36, alignment: .top) }
            }
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(Paper.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Paper.ink).padding(.horizontal, 20).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.width = size == .small ? 1.5 : size == .home ? 1.9 : 2.1
        p.gap = size == .small ? 8 : 24; p.old = 0.45; p.dot = 1.3; p.ends = 0
        p.speed = size == .small ? 55 : 127
        p.color = Paper.pulse
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: p.clear ? 8 : 0) {
            if let x = p.title { x.type(.footnote.weight(.bold)).foregroundStyle(Paper.ink).modifier(TapedTitle()) }
            p.content
            if let n = p.note { n.type(.footnote).foregroundStyle(Paper.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.top, p.clear ? 0 : 8) }
        }
        .foregroundStyle(Paper.ink).padding(.horizontal, 20))
    }

    func heading(_ text: String) -> AnyView { AnyView(Taped(text).frame(maxWidth: .infinity, alignment: .leading)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 34, alignment: .leading).padding(.vertical, place.flush ? 0 : 9)
            .overlay(alignment: .bottom) { if !place.bare { Paper.rule.frame(height: 1).accessibilityHidden(true) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading)) }

    func box(_ content: AnyView) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 6)
        return AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background { shape.fill(Paper.shade.opacity(0.18)).offset(y: 1); shape.fill(Paper.slip) }.overlay(shape.strokeBorder(Paper.rule, lineWidth: 1)))
    }

    /// A stroke of the highlighter.
    func pressedRow() -> AnyView { AnyView(UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 8, bottomTrailingRadius: 4, topTrailingRadius: 7).fill(Paper.hover).rotationEffect(.degrees(-0.15))) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(PaperButton(b: b)) }

    func toggle(_ on: Bool, enabled: Bool) -> AnyView? {
        AnyView(ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? Paper.c("tapeSpace") : Paper.slip)
            Capsule().strokeBorder(Paper.ink, lineWidth: 1.5)
            Group { if on { Circle().fill(Paper.ink) } else { Circle().strokeBorder(Paper.ink, lineWidth: 1.5) } }.frame(width: 16, height: 16).padding(.horizontal, 5)
        }
        .frame(width: 48, height: 26).opacity(enabled ? 1 : 0.45))
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            RoundedRectangle(cornerRadius: 5).fill(Paper.slip); RoundedRectangle(cornerRadius: 5).strokeBorder(Paper.ink, lineWidth: 1.5)
            if s == .on { PenTick().stroke(Paper.yours, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)) }
            if s == .some { Capsule().fill(Paper.yours).frame(width: 12, height: 3) }
        }
        .frame(width: 24, height: 24).opacity(enabled ? 1 : 0.45))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return AnyView(HStack(spacing: 0) { ForEach(c.options) { o in self.option(o) } }.background(Paper.slip).clipShape(shape).overlay(shape.strokeBorder(Paper.edge, lineWidth: 1.2)))
    }
    private func option(_ o: ChoiceLook.Option) -> some View {
        ChoiceButton(o) {
            HStack(spacing: 6) {
                if let i = o.icon { Icon(i, on: o.on).type(.body) }
                if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(o.on ? .bold : .medium)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75) }
            }
            .foregroundStyle(Paper.ink).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44).background(o.on ? Paper.hi : .clear)
            .overlay(alignment: .leading) { if o.id > 0 { Paper.rule.frame(width: 1.2) } }
        }
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 5) { Text(text).type(.subheadline.weight(.bold)).lineLimit(1); Icon("down").type(.footnote) }.foregroundStyle(self.t.accentText).frame(minHeight: 44).contentShape(Rectangle()))
    }

    /// A pen line: thin where it could go, thick where it has been.
    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(Paper.edge).frame(height: 1.5)
            Capsule().fill(self.t.accent).frame(width: max(4, x), height: 3.5)
            Circle().fill(Paper.slip).overlay(Circle().strokeBorder(self.t.accent, lineWidth: 2.5)).frame(width: 22, height: 22).offset(x: x - 11)
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    /// A line to write on.
    func field(_ f: FieldLook) -> AnyView {
        AnyView(HStack(spacing: 8) {
            if let i = f.icon { Icon(i).type(.body) }
            f.content.type(.body).foregroundStyle(Paper.ink)
        }
        .padding(.horizontal, 6).padding(.vertical, 8).frame(minHeight: 44)
        .overlay(alignment: .bottom) { (f.trouble ? Paper.need : f.focused ? self.t.accent : Paper.edge).frame(height: f.focused || f.trouble ? 2.5 : 1.5) }.contentShape(Rectangle()))
    }

    func meter(_ m: Meter) -> AnyView { AnyView(Circles(m: m)) }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(BusyDots()) }
        return AnyView(Circles(m: Meter(fraction: f)))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(PaperRound(a: a)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(HStack(spacing: 11) {
            Icon(x.icon).type(.title3).frame(width: 27)
            VStack(alignment: .leading, spacing: 0) {
                Text(x.title).type(.body).foregroundStyle(Paper.ink).lineLimit(2).minimumScaleFactor(0.9)
                if !x.brief.isEmpty { Text(x.brief).type(.footnote).foregroundStyle(x.on ? self.t.accentText : Paper.soft) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity, alignment: .leading).overlay(alignment: .bottom) { Paper.rule.frame(height: 1) }.contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(n.icon).type(.title3).frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(n.title).type(.body.weight(.bold))
                if !n.line.isEmpty { Text(n.line).type(.subheadline).foregroundStyle(Paper.soft) }
                n.actions.frame(maxWidth: 220).padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Paper.ink).padding(.bottom, 14).overlay(alignment: .bottom) { Paper.rule.frame(height: 1) })
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 14) {
            Taped(title).padding(.top, 10)
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 14) { Icon(rows[i].icon).type(.title3).frame(width: 24); Text(rows[i].text).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) { Sticker(name: "env", width: 66, tilt: 5).padding(.top, 8) })
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 14) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x.clipShape(RoundedRectangle(cornerRadius: 4)) } else { Icon(f.icon).type(.title3) } }.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).type(.body.weight(f.picked ? .bold : .medium)).lineLimit(1).truncationMode(.middle)
                Text([f.when, f.size].filter { !$0.isEmpty }.joined(separator: ", ")).type(.footnote).foregroundStyle(Paper.soft).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Paper.ink).frame(minHeight: 40).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 10) {
            Text(value).font(Paper.serif(80, .light)).tracking(-2.4).frame(height: 72)
            VStack(alignment: .leading, spacing: 0) { Text(unit).type(.body).foregroundStyle(Paper.soft); if let word { Text(word).font(Paper.serif(24, .medium)) } }
        }
        .foregroundStyle(Paper.ink).lineLimit(1))
    }

    /// One sticker, one line, one sentence.
    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 16) {
            Sticker(name: "cup", width: 58, tilt: -4)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.title).type(.title3).foregroundStyle(Paper.ink)
                if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(Paper.soft) }
                if let a = e.action { a.padding(.top, 8) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading))
    }

    private func slip(_ r: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: r).fill(Paper.slip).shadow(color: Paper.shade.opacity(0.3), radius: 1, y: 1).shadow(color: Paper.shade.opacity(0.35), radius: 16, y: 10)
    }
    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if let i = s.icon { Icon(i).type(.body) }
            Text(s.text).type(.subheadline.weight(.bold)).foregroundStyle(s.warm ? self.t.warnText : Paper.ink).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .text)) }
        }
        .padding(.horizontal, 16).padding(.vertical, s.action == nil ? 10 : 0).frame(minHeight: 46).background { self.slip(6) })
    }

    /// A slip, taped over the page.
    func dialog(_ d: DialogLook) -> AnyView {
        AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(d.title).type(.title2).foregroundStyle(Paper.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.subheadline).foregroundStyle(Paper.soft).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                DialogButtons(d.buttons).padding(.top, 8)
            }
            .padding(24).padding(.top, 8).background { self.slip(6) }
            .overlay(alignment: .top) { Tape("tapeApps", .stripe, tilt: -1.5).frame(width: 96, height: 24).offset(y: -12) }
            .frame(maxWidth: 420).padding(20)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return AnyView(label.foregroundStyle(Paper.ink).frame(maxWidth: .infinity, maxHeight: .infinity).background { shape.fill(on ? Paper.hi : Paper.slip) }.overlay(shape.strokeBorder(on ? Paper.ink : Paper.edge, lineWidth: locked ? 2.4 : 1.2)))
    }

    func pad(_ hint: String) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return AnyView(Text(hint).type(.subheadline).multilineTextAlignment(.center).foregroundStyle(Paper.soft).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { shape.fill(Paper.slip) }.overlay(shape.strokeBorder(Paper.edge, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))))
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(DaybookHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(DaybookHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(DaybookTools(m: m)) }
}

/// A Section's own title, on tape. A title with a button in it keeps the whole width, with the tape behind it all.
private struct TapedTitle: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.leading, 14).padding(.trailing, 16).padding(.vertical, 2).frame(minHeight: 24).background { Tape("tapeFiles", .dots, tilt: 0.3) }.fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
    }
}

/// Where you are in the book.
private struct Ribbon: View {
    var body: some View {
        LinearGradient(colors: [Paper.c("ribbonEdge"), Paper.c("ribbon"), Paper.c("ribbon"), Paper.c("ribbonEdge")], startPoint: .leading, endPoint: .trailing)
            .clipShape(Tail()).accessibilityHidden(true)
    }
    private struct Tail: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: r.origin); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY - 6)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }
}
