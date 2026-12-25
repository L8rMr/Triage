import SwiftUI
import UIKit

/// 2001: a blue title bar, green blocks, and a pulse on a dark green screen. /tmp/era/xp/SPEC.md is what it's built from.
/// Gradients and small drawings are in XPDraw.swift, whole pages in XPPages.swift.
final class XPSkin: Skin {
    let id = "xp"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.radius = 4; t.pad = 12; t.gap = 14; t.inset = 12; t.row = 52; t.buttonHeight = 48; t.field_ = 44
        t.bg = .white; t.surface = .white; t.sidebar = .white; t.ink = .black; t.dim = XP.c(0x4B4B4B); t.hint = XP.arrow
        t.line = XP.line; t.edge = XP.field; t.track = XP.c(0xD5DDF0)
        t.good = XP.c(0x1C7A1C); t.busy = XP.c(0x8A5200); t.warn = XP.c(0xB02A10)
        t.goodText = t.good; t.busyText = t.busy; t.warnText = t.warn; t.danger = XP.c(0xC32A10); t.dangerInk = .white
        t.accentText = t.accent; t.headline = XP.title
        t.selection = XP.soft; t.selectionInk = .black
        t.shade = .black.opacity(0.001)                                          // the era didn't dim the page behind a question
        t.fonts = Tokens.Fonts(body: "DejaVu Sans Condensed", bold: "DejaVu Sans Condensed", title: "Libre Franklin", mono: "system-mono", number: "Libre Franklin")
        return t
    }
    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle, .title: return (22, .medium)
        case .title2: return (19, .medium)
        case .title3: return (20, .medium)
        case .headline: return (15, .bold)
        case .body, .callout: return (15, .regular)
        case .subheadline: return (14, .regular)
        case .footnote, .caption: return (13, .regular)
        case .caption2: return (12, .regular)
        }
    }
    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat) {
        if family.hasPrefix("DejaVu") { return (weight.rawValue >= UIFont.Weight.semibold.rawValue ? "DejaVuSansCondensed-Bold" : "DejaVuSansCondensed", points) }
        return family.hasPrefix("Libre") ? ("LibreFranklin-Medium", points) : (family, points)
    }

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        switch name {
        case "forward": return AnyView(XPArrow())
        case "down": return AnyView(XPTurn())
        default: return kit.icon(name) == nil ? nil : AnyView(XPix(name, side > 25 ? 32 : side * 1.1))
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(Color.white) }

    func shell(_ s: Shell) -> AnyView {
        AnyView(Group {
            if s.wide {
                HStack(spacing: 0) {
                    if !s.full { self.sidebar(s.sidebar).frame(width: 236) }
                    s.page(0).frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    s.page(0).frame(maxHeight: .infinity)
                    if !s.typing && !s.full { self.tabBar(s.tabs) }
                }
            }
        }
        .background { if !s.full { XPClock().frame(width: 0, height: 0).accessibilityHidden(true) } })
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 2) { ForEach(tabs) { i in TabButton(i) { self.tab(i) } } }
            .padding(.horizontal, 3).padding(.vertical, 2)
            .background {
                XP.tray.overlay(alignment: .top) { VStack(spacing: 0) { XP.c(0x8C8A7A).frame(height: 1); Color.white.frame(height: 1) } }.ignoresSafeArea()
            })
    }
    private func tab(_ i: TabItem) -> some View {
        VStack(spacing: 1) {
            TabIcon(i, side: 28)
            Text(i.title).font(XP.font(12, bold: i.on)).lineLimit(1).fixedSize().foregroundStyle(Color.black)
        }
        .frame(maxWidth: .infinity).frame(height: 49)
        .background { if i.on { Rectangle().fill(XP.soft).overlay(Rectangle().strokeBorder(self.t.accent, lineWidth: 1)) } }
    }

    /// The task pane: a group for the computers, and one for where you can go.
    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(spacing: 12) {
                self.group("Go To", first: true) { ForEach(s.pages) { i in TabButton(i) { self.go(i) } } }
                self.group("Computers", first: false) {
                    ForEach(s.computers) { c in ComputerRow(c) { self.computer(c) } }
                    Button(action: s.more) { Text("Switch or pair…").type(.subheadline).foregroundStyle(XP.group).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading) }.buttonStyle(PlainPress())
                }
            }
            .padding(12)
        }
        .background { XP.pane.ignoresSafeArea() })
    }
    private func group<C: View>(_ title: String, first: Bool, @ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) {
            Text(title).type(.footnote.weight(.bold)).foregroundStyle(first ? Color.white : XP.group).padding(.horizontal, 11).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                        .fill(first ? LinearGradient(colors: [XP.c(0x0F43AE), XP.c(0x2D62D0)], startPoint: .leading, endPoint: .trailing) : XP.section)
                }
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content() }.padding(6).frame(maxWidth: .infinity, alignment: .leading)
                .background(first ? XP.c(0xEFF3FF) : XP.c(0xD8E1F8)).overlay(Rectangle().strokeBorder(Color.white, lineWidth: 1))
        }
    }
    private func go(_ i: TabItem) -> some View {
        HStack(spacing: 8) {
            TabIcon(i, side: 24)
            Text(i.title).type(.body.weight(i.on ? .bold : .regular)).foregroundStyle(XP.group).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5).frame(minHeight: 44).background { if i.on { Rectangle().fill(XP.soft).overlay(Rectangle().strokeBorder(self.t.accent, lineWidth: 1)) } }
    }
    private func computer(_ c: Sidebar.Computer) -> some View {
        HStack(spacing: 8) {
            XPix("computer", 24).opacity(c.live ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.name).type(.body.weight(c.on ? .bold : .regular)).lineLimit(1)
                Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting…").type(.footnote)
            }
            .foregroundStyle(XP.group)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5).frame(minHeight: 48)
    }

    /// The title bar, with the monitor, the bell, and Help. A page's own buttons get a toolbar of their own, as they did.
    func topBar(_ b: TopBar) -> AnyView {
        let shut = b.close.map { ["Done", "Close", "Cancel", "OK"].contains($0.title) } ?? false
        return AnyView(VStack(spacing: 0) {
            HStack(spacing: 6) {
                if let back = b.back, b.close == nil { Button(action: back) { XPix("back", 32).frame(width: 40, height: 44).contentShape(Rectangle()) }.buttonStyle(PlainPress()).accessibilityLabel("Back") }
                else { XPix("appmark", 34).padding(.leading, 2) }
                XPName(b: b)
                HStack(spacing: 0) {
                    if let a = b.alerts { XPBarIcon(icon: "alerts", label: b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, go: a) }
                    if let h = b.help { XPBarIcon(icon: "help", label: "Help", go: h) }
                }
                if let d = b.done { self.word(d) }
                if let c = b.close { if shut { Button(c.title, action: c.go).buttonStyle(XPClose()).accessibilityLabel(c.title) } else { self.word(c) } }
            }
            .padding(.leading, 6).padding(.trailing, 2).frame(height: 48)
            .background { XP.bar }.overlay(alignment: .bottom) { XP.c(0x072F8C).frame(height: 1) }
            if let i = b.items {
                HStack(spacing: 2) { Spacer(minLength: 0); i }.foregroundStyle(Color.black).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44)
                    .background { XP.down([(0, 0xF7F6EE), (0.6, 0xECE9D8), (1, 0xE6E2CF)]) }.overlay(alignment: .bottom) { XP.c(0xC5C1AC).frame(height: 1) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .background { VStack(spacing: 0) { XP.clock; Color.white.frame(height: 1) }.ignoresSafeArea() })
    }
    private func word(_ b: BarButton) -> some View {
        Button(action: b.go) { Text(b.title).font(XP.font(15, bold: true)).foregroundStyle(Color.white).padding(.horizontal, 8).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(PlainPress()).disabled(!b.enabled).opacity(b.enabled ? 1 : 0.5).fixedSize()
    }

    /// Under the page's title, which XPName draws over the top of it.
    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 5) {
            Text("\(c.name), \(c.live ? "on" : "looking")").font(XP.font(13)).lineLimit(1).truncationMode(.middle)
            Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 8, y: 0)); p.addLine(to: CGPoint(x: 4, y: 5)); p.closeSubpath() }.fill(Color.white).frame(width: 8, height: 5)
            if c.count > 1 { Text("\(c.index + 1) of \(c.count)").font(XP.font(12)).fixedSize() }
        }
        .foregroundStyle(XP.c(0xEAF2FF)).padding(.top, 21).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading))
    }

    func header(_ h: Header) -> AnyView {
        guard let s = h.sentence ?? h.note, !h.quiet else { return AnyView(Color.clear.frame(height: 0)) }
        return AnyView(VStack(alignment: .leading, spacing: 3) {
            if let o = h.over { Text(o).type(.body).foregroundStyle(self.t.dim) }
            if h.sentence == nil { Text(s).type(.body).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true) } else {
                Text(s).type(.largeTitle).foregroundStyle(self.t.headline!).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let n = h.note { Text(n).type(.subheadline).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .padding(.horizontal, self.t.pad).padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading))
    }

    // MARK: The pulse

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.states = XP.states; p.paper = XP.screen; p.grid = XP.grid; p.cell = size == .small ? 10 : 12; p.tip = XP.c(0xD8FFDC)
        p.width = size == .small ? 1.4 : 1.6; p.gap = size == .small ? 7 : 24; p.dot = size == .small ? 1.1 : 1.6; p.ends = 0
        p.old = 0.6; p.base = 0.72; p.top = 0.13; p.speed = size == .small ? 40 : size == .heart ? 110 : 126
        return p
    }

    // MARK: Groups and rows

    /// A strip with the group's name, then its rows from edge to edge.
    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            if p.clear {
                if let x = p.title { x.type(.subheadline.weight(.bold)).foregroundStyle(Color.black).padding(.horizontal, self.t.pad).padding(.bottom, 5).accessibilityAddTraits(.isHeader) }
                p.content.padding(.horizontal, self.t.pad)
            } else {
                if let x = p.title { XPHead(x) { EmptyView() } } else { XP.line.frame(height: 1) }
                p.content.background(Color.white)
                XP.line.frame(height: 1)
            }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).padding(.horizontal, self.t.pad).padding(.top, 7) }
        }
        .frame(maxWidth: .infinity, alignment: .leading))
    }
    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content.frame(maxWidth: .infinity, minHeight: place.flush ? nil : 38, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 12).padding(.vertical, place.flush ? 0 : 7)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { XP.line.frame(height: 1).accessibilityHidden(true) } })
    }
    /// A list: white, with the blue edge every field had.
    func card(_ content: AnyView) -> AnyView {
        AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background(Color.white).overlay { Rectangle().strokeBorder(XP.field, lineWidth: 1).allowsHitTesting(false) })
    }
    func box(_ content: AnyView) -> AnyView {
        AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background(XP.c(0xEFF3FF)).overlay { Rectangle().strokeBorder(XP.c(0xA9BEEB), lineWidth: 1).allowsHitTesting(false) })
    }
    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.subheadline.weight(.bold)).foregroundStyle(XP.group).frame(maxWidth: .infinity, alignment: .leading)) }
    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 6) {
            Text(title).type(.subheadline.weight(.bold)).padding(.top, 10).accessibilityAddTraits(.isHeader)
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 9) { XPix(rows[i].icon == "autopilot" ? "settings" : rows[i].icon, 20); Text(rows[i].text).type(.body).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.black))
    }
    func pressedRow() -> AnyView { AnyView(XP.soft) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView {
        let m = ThemeModel.shared
        if b.kind == .text {
            return AnyView(b.label.type(.body).foregroundStyle(!b.enabled ? XP.c(0x6A6858) : b.destructive ? self.t.warnText! : XP.link).underline(b.pressed).frame(minHeight: 44).contentShape(Rectangle()))
        }
        let own: Color? = b.kind == .main ? m.color("buttons") ?? m.color("all") : b.kind == .danger ? m.color("danger") : nil
        let small = b.kind == .small, main = b.enabled && b.kind == .main && b.answer == nil
        var ink = AnyShapeStyle(Color.black)
        if !b.enabled { ink = AnyShapeStyle(XP.c(0x6A6858)) } else if let own { ink = AnyShapeStyle(ReadableOn(fill: own, ink: nil)) } else if b.destructive { ink = AnyShapeStyle(self.t.warnText!) }
        return AnyView(HStack(spacing: 8) {
            if let a = b.answer { XPix(a ? "ok" : "close", 22).opacity(b.enabled ? 1 : 0.45) }
            b.label
        }
        .type(small ? .subheadline : .body).multilineTextAlignment(.center).foregroundStyle(ink)
        .padding(.horizontal, small ? 12 : 16).padding(.vertical, small ? 5 : 9)
        .frame(minWidth: small ? 44 : 75, maxWidth: b.wide ? .infinity : nil, minHeight: small ? 36 : 48)
        .background { XPFace(main: main, down: b.pressed, enabled: b.enabled, fill: b.enabled ? own : nil) }
        .contentShape(Rectangle().inset(by: small ? -4 : 0)))
    }

    /// Tick boxes: there were no switches.
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { check(on ? .on : .off, enabled: enabled) }
    var toggleLeads: Bool { true }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            if enabled { Rectangle().fill(LinearGradient(stops: [.init(color: XP.c(0xDADAD0), location: 0), .init(color: .white, location: 0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)) }
            else { Rectangle().fill(XP.c(0xF5F4EA)) }
            Rectangle().strokeBorder(enabled ? XP.c(0x1C5180) : XP.c(0xB9B6A4), lineWidth: 1)
            if s == .some { Rectangle().fill(XP.c(0x33B033)).padding(5) }
            if s == .on {
                Path { p in p.move(to: CGPoint(x: 5, y: 11)); p.addLine(to: CGPoint(x: 9.5, y: 16)); p.addLine(to: CGPoint(x: 17, y: 6)) }
                    .stroke(enabled ? XP.c(0x1C9A1C) : XP.c(0xB9B6A4), style: StrokeStyle(lineWidth: 3.4, lineJoin: .miter))
            }
        }
        .frame(width: 22, height: 22))
    }

    /// Toolbar buttons, with the one you're on in blue.
    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: -1) { ForEach(c.options) { o in ChoiceButton(o) { self.held(o) }.zIndex(o.on ? 1 : 0) } }.fixedSize(horizontal: false, vertical: true))
    }
    private func held(_ o: ChoiceLook.Option) -> some View {
        HStack(spacing: 6) {
            if let i = o.icon { Icon(i, on: o.on).type(.body) }
            if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(o.on ? .bold : .regular)).multilineTextAlignment(.center).minimumScaleFactor(0.85) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 5).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        .background {
            if o.on { Rectangle().fill(XP.soft).overlay(Rectangle().strokeBorder(self.t.accent, lineWidth: 1)) }
            else { Rectangle().fill(XP.down([(0, 0xFFFFFF), (1, 0xECE9D8)])).overlay(Rectangle().strokeBorder(XP.c(0xACA899), lineWidth: 1)) }
        }
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Text(text).type(.body).lineLimit(1).foregroundStyle(Color.black).padding(.leading, 9)
            XPTurn().frame(width: 30, height: 32).background { RoundedRectangle(cornerRadius: 3).fill(XP.blue).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(XP.c(0x9CB4E8), lineWidth: 1)) }
        }
        .padding(3).background(Color.white).overlay(Rectangle().strokeBorder(XP.field, lineWidth: 1)).padding(.vertical, 3).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 11 + (s.width - 22) * min(max(s.fraction, 0), 1), green = XP.c(0x21A121)
        return AnyView(ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(XP.c(0xF0F0EA)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(XP.c(0x9D9C99), lineWidth: 1)).frame(height: 5)
            ZStack {
                W95Thumb().fill(XP.button)
                VStack(spacing: 0) { green.frame(height: 4); Spacer(minLength: 0) }.clipShape(W95Thumb())
                Path { p in p.move(to: CGPoint(x: 1, y: 21)); p.addLine(to: CGPoint(x: 10, y: 30)); p.addLine(to: CGPoint(x: 19, y: 21)) }.stroke(green, lineWidth: 3)
                W95Thumb().stroke(XP.c(0x778892), lineWidth: 1)
            }
            .frame(width: 20, height: 32).offset(x: x - 10, y: 3)
        }
        .frame(height: 44).opacity(s.enabled ? 1 : 0.5))
    }

    func field(_ f: FieldLook) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if let i = f.icon { XPix(IconNames.find(i).kit ?? i, 22) }
            f.content.type(.body).foregroundStyle(Color.black)
        }
        .padding(.horizontal, 10).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.white).overlay(Rectangle().strokeBorder(f.trouble ? self.t.warnText! : f.focused ? self.t.accent : XP.field, lineWidth: 1)))
    }

    func meter(_ m: Meter) -> AnyView {
        AnyView(VStack(spacing: 1) {
            XPBlocks(fraction: m.fraction, hot: m.tone == .busy || m.tone == .warn)
            if let k = m.mark { GeometryReader { g in XP.c(0x6E6E6E).frame(width: 1, height: 3).offset(x: g.size.width * min(max(k, 0), 1)) }.frame(height: 3) }
        }
        .accessibilityHidden(true))
    }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(XPRun()) }
        return AnyView(XPBlocks(fraction: f))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(XPRound(title: a.title, icon: a.icon, bare: true)) }
    func toolTile(_ x: ToolTile) -> AnyView { AnyView(XPLine(icon: x.icon, title: x.title, line: x.brief, on: x.on)) }

    /// The yellow bar that says something wants you.
    func need(_ n: Need) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                XPix(n.warm ? "warning" : n.icon, 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.title).type(.headline).fixedSize(horizontal: false, vertical: true)
                    if !n.line.isEmpty { Text(n.line).type(.subheadline).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
            }
            n.actions
        }
        .foregroundStyle(Color.black).padding(12).background(XP.note).overlay(Rectangle().strokeBorder(XP.c(0x8C8A5E), lineWidth: 1)))
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 11) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { XPix(f.icon, 34) } }.frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 0) {
                self.name(f).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.subheadline).lineLimit(1).fixedSize() }
            if f.folder { XPArrow() }
        }
        .foregroundStyle(Color.black).contentShape(Rectangle()))
    }
    private func name(_ f: FileLook) -> some View {
        Text(f.name).type(.body).foregroundStyle(f.picked ? Color.white : Color.black).padding(.horizontal, 3).background { if f.picked { self.t.accent } }.padding(.horizontal, -3)
    }
    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Group { if let x = f.thumb { x } else { XPix(f.icon, 60) } }.frame(width: 72, height: 72)
                .overlay(alignment: .topTrailing) { if f.picking { check(f.picked ? .on : .off, enabled: true) } }
            self.name(f).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: ", ")).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.black).padding(4).frame(maxWidth: .infinity).contentShape(Rectangle()))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 8) {
            XPix(IconNames.find(e.icon).kit ?? e.icon, 32)
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.body) }
            if let a = e.action { a.padding(.top, 6) }
        }
        .foregroundStyle(Color.black).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(16).frame(maxWidth: .infinity))
    }
    /// A balloon.
    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 10) {
            XPix(s.warm ? "warning" : s.icon.flatMap { IconNames.find($0).kit } ?? "info", 24)
            Text(s.text).type(.body).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .small)) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 12).padding(.vertical, 9)
        .background { RoundedRectangle(cornerRadius: 7).fill(XP.note).shadow(color: .black.opacity(0.35), radius: 2, x: 2, y: 2) }
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(XP.c(0x3B3A20), lineWidth: 1)))
    }

    func dialog(_ d: DialogLook) -> AnyView {
        let grave = ["Empty", "Force", "Forget", "Delete", "Couldn"].contains { d.title.hasPrefix($0) }
        let shape = UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
        return AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Triage").font(Font((UIFont(name: "FiraSans-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)) as CTFont)).foregroundStyle(Color.white).shadow(color: XP.c(0x0A1F83), radius: 0, x: 1, y: 1).padding(.leading, 11)
                    Spacer(minLength: 0)
                    Button("Close", action: d.close).buttonStyle(XPClose()).accessibilityLabel("Close")
                }
                .frame(height: 40).background { XP.window }
                VStack(alignment: .leading, spacing: 13) {
                    HStack(alignment: .top, spacing: 12) {
                        XPix(grave ? "warning" : "help", 32)
                        Text(d.title).type(.headline).fixedSize(horizontal: false, vertical: true).padding(.top, 6).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                    }
                    if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(Color.black).frame(maxWidth: .infinity, alignment: .leading) } }
                    if let f = d.fields { f }
                    DialogButtons(d.buttons).padding(.top, 4)
                }
                .foregroundStyle(Color.black).padding(14).background(XP.face).padding(.horizontal, 4).padding(.bottom, 4).background(XP.c(0x0C4FD8))
            }
            .clipShape(shape).overlay(shape.strokeBorder(XP.c(0x0A2AA8), lineWidth: 1))
            .background { shape.fill(Color.black).shadow(color: .black.opacity(0.35), radius: 3, x: 3, y: 4) }
            .frame(maxWidth: 420).padding(12)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(Color.black).frame(maxWidth: .infinity, maxHeight: .infinity).background {
            if on { RoundedRectangle(cornerRadius: 4).fill(XP.soft).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(self.t.accent, lineWidth: 1)) } else { XPFace() }
        })
    }
    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(self.t.dim).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(XP.c(0xF7F6EE)).overlay(Rectangle().strokeBorder(XP.field, lineWidth: 1)))
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(XPHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(XPHeart(m: m)) }
    func space(_ m: SpaceModel) -> AnyView? { AnyView(XPSpace(m: m)) }
    func apps(_ m: AppsModel) -> AnyView? { AnyView(XPApps(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(XPTools(m: m)) }
}

/// The page's name with the computer under it, and the monitor when there's room beside them.
private struct XPName: View {
    let b: TopBar
    /// Home shows the big one too, but the little one is always in the bar, as in the design.
    private var beats: Bool { b.pulse || (b.root && b.title == "Home") }
    var body: some View {
        if beats {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { words.frame(minWidth: 96, idealWidth: 130, maxWidth: .infinity, alignment: .leading); XPMonitor() }
                words
            }
        } else { words }
    }
    private var words: some View {
        ZStack(alignment: .topLeading) {
            if let c = b.computer { c.padding(.top, 0) } else if let w = b.whose { Text(w).font(XP.font(13)).foregroundStyle(XP.c(0xEAF2FF)).lineLimit(1).padding(.top, 23) }
            Text(b.title).font(XP.font(17, bold: true)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(Color.white).shadow(color: XP.c(0x0A1F83), radius: 0, x: 1, y: 1)
                .padding(.top, b.computer == nil && b.whose == nil ? 11 : 3).allowsHitTesting(false).accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .topLeading)
    }
}
private struct XPBarIcon: View {
    let icon: String, label: String
    var count = 0
    let go: () -> Void
    var body: some View {
        Button(action: go) {
            XPix(icon, 28).frame(width: 42, height: 44).contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 9 ? "9+" : "\(count)").font(XP.font(12, bold: true)).foregroundStyle(Color.white).padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18)
                            .background(XP.c(0xC32A10), in: Capsule()).overlay(Capsule().strokeBorder(Color.white, lineWidth: 1.5)).padding(.top, 3)
                    }
                }
        }
        .buttonStyle(PlainPress()).accessibilityLabel(label)
    }
}

/// A big button, or (pinned tools) only its picture and name.
struct XPRound: View {
    let title: String, icon: String
    var bare = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: 3) {
            XPix(icon, bare ? 40 : 36).opacity(enabled ? 1 : 0.45).saturation(enabled ? 1 : 0)
            Text(title).type(.footnote).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(enabled ? Color.black : XP.c(0x6A6858)).padding(.horizontal, 2).padding(.vertical, 5)
        .frame(maxWidth: .infinity, minHeight: bare ? 66 : 76, maxHeight: .infinity, alignment: bare ? .top : .center).contentShape(Rectangle())
    }
}
/// A row of a list: a picture, a name, and a line about it.
struct XPLine: View {
    let icon: String, title: String, line: String
    var on = false
    var body: some View {
        HStack(spacing: 12) {
            XPix(icon, 34)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).type(.body)
                if !line.isEmpty { Text(line).type(.footnote.weight(on ? .bold : .regular)).foregroundStyle(XP.c(0x444444)) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            XPArrow()
        }
        .foregroundStyle(Color.black).padding(.leading, 12).padding(.trailing, 14).padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
    }
}
