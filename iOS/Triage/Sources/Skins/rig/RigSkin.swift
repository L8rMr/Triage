import SwiftUI

/// Rig: plates with thin seams, giant numbers, and one light that belongs to the player. The design is /tmp/era/rig/SPEC.md.
///
/// The light marks the pulse, where you are, what's on, and the main button. It's never a word and never a warning: past its
/// mark a plate flips to pale with dark ink (`rigFlipped`), and everything drawn on it follows.
final class RigSkin: Skin {
    let id = "rig"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        func c(_ k: String) -> Color { kit.color(k) ?? .gray }
        t.line = c("seam"); t.edge = c("edge"); t.track = c("empty"); t.shade = c("shade"); t.shadow = .black.opacity(0.5)
        t.accentText = t.ink; t.folder = t.ink; t.hint = t.dim
        t.danger = t.ink; t.dangerInk = c("dark")
        t.pad = 12; t.gap = 12; t.inset = 14; t.row = 56; t.buttonHeight = 54; t.field_ = 46
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (30, .bold)
        case .title, .title2: return (27, .bold)
        case .title3, .headline: return (20, .bold)
        case .body, .callout: return (18, .medium)
        case .subheadline, .footnote: return (16, .medium)
        case .caption, .caption2: return (15, .medium)
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(self.t.bg) }

    func shell(_ s: Shell) -> AnyView {
        AnyView(VStack(spacing: 0) {
            if s.wide && !s.full { self.across(s) }
            s.page(0).frame(maxWidth: .infinity, maxHeight: .infinity)
            if !s.wide && !s.typing && !s.full { self.tabBar(s.tabs) }
        }
        .background { self.t.bg.ignoresSafeArea() })
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 2) { ForEach(tabs) { i in self.tab(i) } }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background { self.t.surface.ignoresSafeArea() })
    }
    private func tab(_ i: TabItem) -> some View {
        TabButton(i) {
            VStack(spacing: 3) {
                TabIcon(i, side: 25)
                Text(i.title).font(Rig.font(15, i.on ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(i.on ? Rig.dark : self.t.ink)
            .frame(maxWidth: .infinity).frame(height: 58)
            .background(i.on ? self.t.accent : .clear, in: RoundedRectangle(cornerRadius: 5))
        }
    }

    /// The desktop's tabs over the page: iPad, and the open Duo.
    /// Where they don't all fit, the computer's name goes first (Switch still lists them), then the tabs slide.
    private func across(_ s: Shell) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) { self.wideTabs(s, 14); Spacer(minLength: 8); self.wideComputers(s); self.switcher(s) }
            HStack(spacing: 2) { self.wideTabs(s, 10); Spacer(minLength: 8); self.switcher(s) }
            HStack(spacing: 2) {
                ScrollView(.horizontal) { self.wideTabs(s, 14) }.scrollIndicators(.hidden)
                self.switcher(s)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background { self.t.bg.ignoresSafeArea() }
    }
    private func switcher(_ s: Shell) -> some View {
        Button("Switch", action: s.sidebar.more).buttonStyle(SkinButton(kind: .small)).fixedSize()
    }
    private func wideComputers(_ s: Shell) -> some View {
        ForEach(s.sidebar.computers) { c in
            ComputerRow(c) {
                Text(c.name).font(Rig.font(18, .bold)).foregroundStyle(c.on ? self.t.ink : self.t.dim).lineLimit(1).padding(.horizontal, 10).frame(height: 44)
            }
        }
    }
    private func wideTabs(_ s: Shell, _ side: CGFloat) -> some View {
        HStack(spacing: 2) { ForEach(s.sidebar.pages) { i in self.wideTab(i, side) } }
    }
    private func wideTab(_ i: TabItem, _ side: CGFloat) -> some View {
        TabButton(i) {
            HStack(spacing: 6) { Text(i.title).font(Rig.font(18, i.on ? .bold : .semibold)).lineLimit(1).fixedSize(); if i.badge > 0 { CountBadge(i.badge) } }
                .foregroundStyle(i.on ? Rig.dark : self.t.ink).padding(.horizontal, side).frame(height: 44)
                .background(i.on ? self.t.accent : .clear, in: RoundedRectangle(cornerRadius: 4))
        }
    }

    func topBar(_ b: TopBar) -> AnyView {
        AnyView(HStack(spacing: 4) {
            if let c = b.close { Button(c.title, action: c.go).buttonStyle(SkinButton(kind: .text)).fixedSize().padding(.trailing, 8) }
            else if let back = b.back { BarIcon("back", "Back", back) }
            if let c = b.computer { c } else if !b.root { self.name(b) }
            Spacer(minLength: 0)
            if let i = b.items { HStack(spacing: 4) { i } }
            if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
            if let h = b.help { BarIcon("help", "Help", h) }
            if let d = b.done { Button(d.title, action: d.go).buttonStyle(SkinButton(kind: .text)).disabled(!d.enabled).fixedSize() }
        }
        .foregroundStyle(self.t.ink)
        .padding(.leading, b.back != nil && b.close == nil ? 6 : 16).padding(.trailing, b.done != nil ? 16 : 8)
        .frame(minHeight: b.whose == nil ? 48 : 56)
        .background { self.t.bg.ignoresSafeArea() })
    }
    private func name(_ b: TopBar) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(b.title).type(b.close == nil ? .title : .headline).lineLimit(1).minimumScaleFactor(0.7)
            if let w = b.whose { Text(w).type(.caption).foregroundStyle(self.t.dim).lineLimit(1) }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Text(c.name).type(.headline).lineLimit(1)
            Icon("down").type(.footnote)
            if !c.live { Text("Not connected").type(.footnote).foregroundStyle(self.t.dim) }
            // which of the connected computers is on screen: whole blocks, like everything counted here
            if c.count > 1 { HStack(spacing: 2) { ForEach(0..<c.count, id: \.self) { i in Rectangle().fill(i == c.index ? self.t.ink : self.t.track).frame(width: 7, height: 7) } } }
        }
        .foregroundStyle(self.t.ink).frame(minHeight: 44))
    }

    func header(_ h: Header) -> AnyView {
        let words = h.sentence ?? ((h.root || h.home) && !h.quiet ? h.title : nil)
        return AnyView(VStack(alignment: .leading, spacing: 10) {
            if let words {
                VStack(alignment: .leading, spacing: 2) {
                    if h.root && h.sentence != nil && !h.home { Text(h.title).type(.headline).foregroundStyle(self.t.dim) }
                    Text(words).type(h.sentence != nil ? .title : .largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let n = h.note { Text(n).type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(.horizontal, 16)
            }
            if let p = h.pulse { RigStrip(p: p, line: h.line).padding(.horizontal, 12) }
        }
        .foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pulse(_ size: PulseSize) -> PulseLook {
        let c = self.t.accent
        var p = PulseLook()
        p.width = size == .small ? 3 : size == .home ? 4 : 4.5
        p.gap = size == .small ? 24 : 32
        p.speed = size == .heart ? 130 : size == .home ? 105 : 95
        p.old = 0.5; p.dot = 1.6; p.ends = 0
        p.states = [c, c, Rig.dark]                 // Working hard flips the plate it's on
        if size == .heart { p.grid = kit.color("raise") }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if let x = p.title { x.type(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.top, 4) }
            if p.clear { p.content } else { card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, 12))
    }

    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 40, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 14).padding(.vertical, place.flush ? 0 : 8)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { Rectangle().fill(self.t.line).frame(height: 2).accessibilityHidden(true) } })
    }

    func card(_ content: AnyView) -> AnyView {
        AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background(self.t.surface).clipShape(RoundedRectangle(cornerRadius: 7)))
    }

    func pressedRow() -> AnyView { AnyView(Rectangle().fill(kit.color("hover") ?? .gray)) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(RigButton(b: b)) }

    func toggle(_ on: Bool, enabled: Bool) -> AnyView? {
        AnyView(ZStack(alignment: on ? .trailing : .leading) {
            if on { RoundedRectangle(cornerRadius: 4).fill(self.t.accent) } else { RoundedRectangle(cornerRadius: 4).strokeBorder(self.t.edge, lineWidth: 2) }
            RoundedRectangle(cornerRadius: 2).fill(on ? Rig.dark : self.t.edge).frame(width: 15, height: 14).padding(.horizontal, 5)
        }
        .frame(width: 46, height: 24).opacity(enabled ? 1 : 0.5))
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            if s == .off { RoundedRectangle(cornerRadius: 4).strokeBorder(self.t.edge, lineWidth: 2) }
            else {
                RoundedRectangle(cornerRadius: 4).fill(self.t.accent)
                if s == .on { RigTick().stroke(Rig.dark, style: StrokeStyle(lineWidth: 3.5, lineCap: .square, lineJoin: .miter)).frame(width: 12, height: 9) }
                else { Rectangle().fill(Rig.dark).frame(width: 12, height: 3.5) }
            }
        }
        .frame(width: 24, height: 24).opacity(enabled ? 1 : 0.5))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: 2) { ForEach(c.options) { o in self.option(o) } }
            .clipShape(RoundedRectangle(cornerRadius: 4)).padding(2).background(self.t.bg, in: RoundedRectangle(cornerRadius: 5)))
    }
    private func option(_ o: ChoiceLook.Option) -> some View {
        ChoiceButton(o) {
            HStack(spacing: 6) {
                if let i = o.icon { Icon(i, on: o.on).type(.body) }
                if !o.title.isEmpty { Text(o.title).type(.body.weight(o.on ? .bold : .semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7) }
            }
            .foregroundStyle(o.on ? Rig.dark : self.t.ink)
            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 46)
            .background(o.on ? self.t.ink : self.t.button)
        }
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) { Text(text).type(.body.weight(.bold)).lineLimit(1); Icon("down").type(.footnote) }
            .foregroundStyle(self.t.ink).padding(.horizontal, 12).frame(minHeight: 36).background(self.t.button, in: RoundedRectangle(cornerRadius: 4))
            .frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Rectangle().fill(self.t.track).frame(height: 6)
            Rectangle().fill(self.t.ink).frame(width: max(0, x), height: 6)
            RoundedRectangle(cornerRadius: 2).fill(self.t.ink).frame(width: 12, height: 24).overlay { RoundedRectangle(cornerRadius: 2).stroke(self.t.surface, lineWidth: 2) }.offset(x: x - 6)
        }
        .opacity(s.enabled ? 1 : 0.5).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let bold = f.trouble || f.focused, edge = f.trouble ? self.t.ink : f.focused ? self.t.accent : self.t.edge
        return AnyView(HStack(spacing: 10) {
            if let i = f.icon { Icon(i).type(.headline).foregroundStyle(self.t.dim) }
            f.content.type(.body).foregroundStyle(self.t.ink)
            if f.trouble { Icon("warning").type(.body).foregroundStyle(self.t.ink) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 46)
        .background(self.t.field, in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(edge, lineWidth: bold ? 3 : 1.5)))
    }

    func meter(_ m: Meter) -> AnyView { AnyView(RigBlocks(m: m)) }

    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(BusyDots()) }
        return meter(Meter(fraction: f))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(RigKey(a: a)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(HStack(spacing: 12) {
            Icon(x.icon).type(.headline).frame(width: 25)
            VStack(alignment: .leading, spacing: 0) {
                Text(x.title).type(.body.weight(.bold)).minimumScaleFactor(0.85)
                if !x.brief.isEmpty { Text(x.brief).type(.caption).foregroundStyle(x.on ? self.t.ink : self.t.dim) }
            }
            .multilineTextAlignment(.leading).lineLimit(2)
            Spacer(minLength: 0)
        }
        .foregroundStyle(self.t.ink).padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity, alignment: .leading).background(self.t.surface).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Icon(n.icon).type(.title3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(n.title).type(.headline)
                    if !n.line.isEmpty { Text(n.line).type(.footnote).foregroundStyle(Rig.paleDim) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            n.actions
        }
        .foregroundStyle(Rig.dark).padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(self.t.ink, in: RoundedRectangle(cornerRadius: 7)).environment(\.rigFlipped, true))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            Text(title).type(.headline).padding(.top, 6)
            VStack(spacing: 2) { ForEach(rows.indices, id: \.self) { i in self.fact(rows[i].icon, rows[i].text) } }.clipShape(RoundedRectangle(cornerRadius: 6))
        })
    }
    private func fact(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) { Icon(icon).type(.body).frame(width: 22); Text(text).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 44).background(self.t.button).accessibilityElement(children: .combine)
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 14) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x.clipShape(RoundedRectangle(cornerRadius: 3)) } else { Icon(f.icon).type(.title3) } }.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).type(.body.weight(.bold)).lineLimit(1).truncationMode(.middle)
                Text([f.size, f.detail].filter { !$0.isEmpty }.joined(separator: ", ")).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(self.t.ink).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView { AnyView(RigNumber(value: value, unit: unit, cap: 100, word: word)) }

    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if let i = s.icon { Icon(i).type(.body) }
            Text(s.text).type(.subheadline.weight(.bold)).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .text)) }
        }
        .foregroundStyle(s.warm ? Rig.dark : self.t.ink).padding(.horizontal, 14).padding(.vertical, s.action == nil ? 10 : 0).frame(minHeight: 44)
        .background { RoundedRectangle(cornerRadius: 6).fill(s.warm ? self.t.ink : self.t.button).shadow(color: self.t.shadow, radius: 12, y: 6) }
        .environment(\.rigFlipped, s.warm))
    }

    func dialog(_ d: DialogLook) -> AnyView {
        AnyView(ZStack(alignment: .bottom) {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(d.title).type(.title2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                DialogButtons(d.buttons).padding(.top, 8)
            }
            .foregroundStyle(self.t.ink).padding(20).frame(maxWidth: 560)
            .background { RoundedRectangle(cornerRadius: 8).fill(self.t.surface).shadow(color: self.t.shadow, radius: 24, y: 12) }
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(self.t.track, lineWidth: 2))
            .padding(12)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(on ? Rig.dark : self.t.ink).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(on ? self.t.accent : self.t.button, in: RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .bottom) { if locked { Rectangle().fill(Rig.dark).frame(height: 3).padding(.horizontal, 6).padding(.bottom, 4) } })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(RigHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(RigHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(RigTools(m: m)) }
}
