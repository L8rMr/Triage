import SwiftUI

/// Flip: see-through plastic with its parts showing, a screen in a dark frame, a hinge, and keys that light up. The design is
/// /tmp/era/y2k/SPEC.md. Shine belongs to the plastic; the screen is flat, drawn in one ink outline.
///
/// The page is the screen: `backdrop` draws its sides, the top bar its beginning, and the shell its end, the hinge, and the keys.
final class FlipSkin: Skin {
    let id = "flip"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.accentText = Clam.ink; t.goodText = Clam.ink; t.busyText = Clam.ink; t.warnText = Clam.ink
        t.actionInk = Clam.print; t.accentInk = Clam.print
        t.warn = Clam.melon; t.warnInk = Clam.print; t.danger = Clam.melon; t.dangerInk = Clam.print
        t.edge = Clam.ink; t.track = Clam.rule; t.hint = t.dim; t.shade = Color(hex6: 0x261254).opacity(0.45); t.shadow = Color(hex6: 0x140830).opacity(0.35)
        t.pad = 28; t.gap = 16; t.inset = 0; t.radius = 10; t.row = 54; t.buttonHeight = 48; t.field_ = 44
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (24, .heavy)
        case .title: return (22, .heavy)
        case .title2, .title3: return (20, .heavy)
        case .headline: return (15, .heavy)
        case .body, .callout: return (16, .medium)
        case .subheadline: return (15, .medium)
        case .footnote: return (14, .medium)
        case .caption: return (13, .medium)
        case .caption2: return (12, .medium)
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(ScreenSides()) }

    func shell(_ s: Shell) -> AnyView {
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full { self.sidebar(s.sidebar).frame(width: 190).overlay(alignment: .bottom) { self.little(s).padding(14) } }
                s.page(0).frame(maxWidth: .infinity)
            })
        }
        // Home brings its own hinge, with the ring under it
        let bar = !s.typing && !s.full, home = s.tabs.first { $0.on }?.pane == .home
        return AnyView(VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity).overlay(alignment: .bottom) { if bar && !home { ScreenEnd(top: false) } }
            if bar {
                VStack(spacing: 8) {
                    if !home { VStack(spacing: 9) { Hinge().padding(.top, 5); self.little(s).padding(.horizontal, 14) } }
                    self.tabBar(s.tabs)
                }
                .padding(.top, home ? 6 : 0).background { Plastic().ignoresSafeArea() }
            }
        })
    }

    /// The little screen between the hinge and the keys.
    private func little(_ s: Shell) -> some View {
        HStack(spacing: 6) {
            s.line(36)
            VStack(alignment: .trailing, spacing: -1) {
                Text(s.pulse.number).font(Clam.font(19, .heavy)).foregroundStyle(Clam.onWell)
                Text(s.pulse.live ? s.pulse.word : "No reading").font(Clam.font(12, .medium)).foregroundStyle(Clam.onWellDim)
            }
            .fixedSize().accessibilityHidden(true)
        }
        .padding(.leading, 8).padding(.trailing, 11).frame(height: 44).background { Well() }.clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(4).background(Clam.glass, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Clam.thin.opacity(0.55), lineWidth: 1).padding(-1))
        .contentShape(Rectangle()).onTapGesture(perform: s.openHeart)
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 7) { ForEach(tabs) { i in self.tab(i) } }.padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 2))
    }
    private func tab(_ i: TabItem) -> some View {
        TabButton(i) {
            VStack(spacing: 1) {
                Group { if i.on { TabIcon(i, side: 27) } else { PearlIcon(name: i.icon, side: 27).overlay(alignment: .topTrailing) { if i.badge > 0 { CountBadge(i.badge).offset(x: 9, y: -5) } } } }
                Text(i.title).font(Clam.font(12, i.on ? .heavy : .bold)).foregroundStyle(i.on ? Clam.ink : Clam.print).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).frame(height: 54).background { Pearl(shape: RoundedRectangle(cornerRadius: 15, style: .continuous), chosen: i.on) }
        }
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(s.computers) { c in
                    ComputerRow(c) {
                        HStack(spacing: 8) { PearlIcon(name: "computer", side: 22); Text(c.name).font(Clam.font(14)).foregroundStyle(Clam.print).lineLimit(1); Spacer(minLength: 0) }
                            .padding(.horizontal, 12).frame(height: 44).background { Pearl(shape: Capsule(), down: !c.on) }
                    }
                }
                Button(action: s.more) { Text("Switch or pair…").font(Clam.font(14)).foregroundStyle(Clam.print).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).background { Pearl(shape: Capsule()) } }.buttonStyle(PlainPress()).padding(.bottom, 12)
                ForEach(s.pages) { i in
                    TabButton(i) {
                        HStack(spacing: 9) {
                            if i.on { TabIcon(i, side: 24) } else { PearlIcon(name: i.icon, side: 24) }
                            Text(i.title).font(Clam.font(15, i.on ? .heavy : .bold)).foregroundStyle(i.on ? Clam.ink : Clam.print).lineLimit(1)
                            Spacer(minLength: 0)
                            if i.badge > 0 { CountBadge(i.badge) }
                        }
                        .padding(.horizontal, 12).frame(height: 44).background { Pearl(shape: RoundedRectangle(cornerRadius: 13, style: .continuous), chosen: i.on) }
                    }
                }
            }
            .padding(14).padding(.bottom, 70)
        }
        .background { Plastic().ignoresSafeArea() })
    }

    // MARK: The top: keys on the plastic, then where the screen begins

    func topBar(_ b: TopBar) -> AnyView {
        let home = b.root && b.title == "Home"
        return AnyView(VStack(spacing: 0) {
            HStack(spacing: 10) {
                if let c = b.close { self.pill(c.title, true, c.go) } else if let back = b.back { self.dot("back", "Back", 0, back) }
                if let c = b.computer { c } else if let w = b.whose, b.close == nil { Text(w).font(Clam.font(15)).foregroundStyle(Clam.print).lineLimit(1) }
                Spacer(minLength: 0)
                if let a = b.alerts { self.dot("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", b.waiting, a) }
                if let h = b.help { self.dot("help", "Help", 0, h) }
                if let d = b.done { self.pill(d.title, d.enabled, d.go) }
            }
            .frame(minHeight: 46).padding(.horizontal, 14).padding(.vertical, 3)
            if home { Clam.lcd.frame(height: 14).padding(.horizontal, 14).background { ScreenSides() }.overlay(alignment: .top) { ScreenEnd(top: true) } } else { self.title(b) }
        }
        .background { Plastic().ignoresSafeArea() })
    }
    private func title(_ b: TopBar) -> some View {
        HStack(spacing: 10) {
            Text(b.title).type(.title3).foregroundStyle(Clam.ink).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if let i = b.items { HStack(spacing: 2) { i } }
        }
        .foregroundStyle(Clam.ink).padding(.leading, 28).padding(.trailing, b.items == nil ? 28 : 16).padding(.top, 5).frame(minHeight: 51)
        .background {
            ZStack(alignment: .top) {
                ScreenSides()
                Clam.band.padding(.horizontal, 14)
                VStack(spacing: 0) { Spacer(); Clam.rule.frame(height: 1.5).padding(.horizontal, 14) }
                ScreenEnd(top: true)
            }
        }
    }
    private func dot(_ icon: String, _ label: String, _ count: Int, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            PearlIcon(name: icon, side: icon == "back" ? 18 : 25).frame(width: 44, height: 44).background { Pearl(shape: Circle()) }
                .overlay(alignment: .topTrailing) { if count > 0 { Text(count > 9 ? "9+" : "\(count)").font(Clam.font(12, .heavy)).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19).background(Color(hex6: 0xB3261E), in: Capsule()).overlay(Capsule().strokeBorder(.white, lineWidth: 1.5).padding(-1)).offset(x: 5, y: -5) } }
                .contentShape(Circle())
        }
        .buttonStyle(PlainPress()).accessibilityLabel(label)
    }
    private func pill(_ title: String, _ enabled: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Text(title).font(Clam.font(16)).foregroundStyle(Clam.print).lineLimit(1).padding(.horizontal, 18).frame(height: 44).background { Pearl(shape: Capsule()) }.opacity(enabled ? 1 : 0.6) }.buttonStyle(PlainPress()).disabled(!enabled)
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 8) {
            PearlIcon(name: "computer", side: 24).opacity(c.live ? 1 : 0.4)
            Text(c.name).font(Clam.font(16)).foregroundStyle(Clam.print).lineLimit(1)
            if c.count > 1 { HStack(spacing: 3) { ForEach(0..<c.count, id: \.self) { i in Circle().fill(i == c.index ? Clam.print : Clam.deep.opacity(0.3)).frame(width: 6, height: 6) } } }
            PearlIcon(name: "down", side: 13)
        }
        .padding(.leading, 12).padding(.trailing, 14).frame(height: 44).background { Pearl(shape: Capsule()) })
    }

    func header(_ h: Header) -> AnyView {
        // the little screen has the pulse, but not under Home's own pages, where the ring is
        let strip = h.pulse != nil && MainView.lastSection == .home
        guard h.sentence != nil || strip else { return AnyView(EmptyView()) }
        return AnyView(VStack(alignment: .leading, spacing: 10) {
            if let s = h.sentence {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s).type(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let n = h.note { Text(n).type(.footnote).foregroundStyle(Clam.soft).fixedSize(horizontal: false, vertical: true) }
                }
            }
            if strip, let p = h.pulse { FlipWell(p: p, line: h.line, height: 60, digits: 26) }
        }
        .foregroundStyle(Clam.ink).padding(.horizontal, 28).padding(.top, 4).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.width = size == .small ? 2 : size == .home ? 2.5 : 3
        p.gap = size == .small ? 14 : size == .home ? 18 : 32
        p.speed = size == .small ? 100 : size == .home ? 112 : 150
        p.dot = size == .small ? 1.4 : 1.6; p.ends = 0
        p.states = Clam.lights; p.tip = .white
        // old light lingers on a slow screen, and the glow is two faint wide lines: nothing is blurred
        p.ahead = Color(hex6: 0x6FA9B4).opacity(0.6); p.halo = Color.white.opacity(0.13)
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: p.clear ? 8 : 2) {
            if let x = p.title { HStack(alignment: .firstTextBaseline, spacing: 8) { FlipCap(color: Clam.lilac); x.type(.headline).frame(maxWidth: .infinity, alignment: .leading) } }
            p.content
            if let n = p.note { n.type(.footnote).foregroundStyle(Clam.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4) }
        }
        .foregroundStyle(Clam.ink).padding(.horizontal, 28)
        // groups without a name are kept apart by a line in ink
        .overlay(alignment: .bottom) { if p.title == nil && !p.clear && p.note == nil { Clam.ink.frame(height: 1.5).padding(.horizontal, 14).offset(y: 8) } })
    }

    func heading(_ text: String) -> AnyView { AnyView(FlipHeading(text).frame(maxWidth: .infinity, alignment: .leading)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 36, alignment: .leading).padding(.vertical, place.flush ? 0 : 9)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { Dots().padding(.horizontal, -14) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading)) }
    func box(_ content: AnyView) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background(Clam.paper, in: shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5)))
    }
    func pressedRow() -> AnyView { AnyView(RoundedRectangle(cornerRadius: 8).fill(Clam.pick)) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(FlipButton(b: b)) }

    func toggle(_ on: Bool, enabled: Bool) -> AnyView? {
        AnyView(Capsule().fill(on ? self.t.accent : Clam.paper).overlay(Capsule().strokeBorder(Clam.ink, lineWidth: 1.5))
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(on ? Clam.paper : Clam.band).overlay(Circle().strokeBorder(Clam.ink, lineWidth: 1.5)).frame(width: 18, height: 18).padding(.horizontal, 4) }
            .frame(width: 46, height: 26).opacity(enabled ? 1 : 0.45))
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return AnyView(shape.fill(s == .off ? Clam.paper : self.t.accent).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5))
            .overlay {
                if s == .on { RigTick().stroke(Clam.print, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 8) }
                if s == .some { Capsule().fill(Clam.print).frame(width: 11, height: 3.2) }
            }
            .frame(width: 24, height: 24).opacity(enabled ? 1 : 0.45))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return AnyView(HStack(spacing: 0) { ForEach(c.options) { o in self.option(o) } }.background(Clam.paper).clipShape(shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5)))
    }
    private func option(_ o: ChoiceLook.Option) -> some View {
        ChoiceButton(o) {
            HStack(spacing: 6) {
                if let i = o.icon { Icon(i, on: o.on).type(.body) }
                if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(.bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75) }
            }
            .foregroundStyle(Clam.ink).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44).background(o.on ? Clam.pick : .clear)
            .overlay(alignment: .leading) { if o.id > 0 { Clam.ink.frame(width: 1.5) } }
        }
    }

    func menuLabel(_ text: String) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return AnyView(HStack(spacing: 7) { Text(text).type(.subheadline.weight(.bold)).lineLimit(1); Icon("down").type(.caption2) }.foregroundStyle(Clam.ink)
            .padding(.horizontal, 12).frame(minHeight: 36).background(Clam.paper, in: shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5)).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1), knob = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(Clam.paper).overlay(alignment: .leading) { Clam.aqua.frame(width: max(0, x)) }.clipShape(Capsule()).overlay(Capsule().strokeBorder(Clam.ink, lineWidth: 1.5)).frame(height: 10)
            knob.fill(Clam.paper).overlay(knob.strokeBorder(Clam.ink, lineWidth: 1.5)).frame(width: 22, height: 26).offset(x: x - 11)
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return AnyView(HStack(spacing: 10) {
            if let i = f.icon { Icon(i).type(.body) }
            f.content.type(.body).foregroundStyle(Clam.ink)
            if f.trouble { Icon("warning").type(.body) }
        }
        .padding(.horizontal, 13).padding(.vertical, 8).frame(minHeight: 44).background(f.trouble ? Clam.c("trouble") : Clam.paper, in: shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: f.focused ? 3 : 1.5)))
    }

    func meter(_ m: Meter) -> AnyView { AnyView(FlipBar(m: m)) }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(BusyDots()) }
        return AnyView(FlipBar(m: Meter(fraction: f)))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Icon(a.icon, on: a.on).type(.title).frame(width: 60, height: 56).background { LitKey() }
            Text(a.title).type(.caption).multilineTextAlignment(.center).foregroundStyle(Clam.ink).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle()))
    }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(VStack(spacing: 3) {
            Icon(x.icon).font(.system(size: 28)).frame(height: 38)
            Text(x.title).type(.caption).foregroundStyle(Clam.ink).lineLimit(2).minimumScaleFactor(0.8)
            if !x.brief.isEmpty { Text(x.brief).type(.caption2.weight(.bold)).foregroundStyle(x.on ? Clam.ink : Clam.soft) }
        }
        .multilineTextAlignment(.center).padding(.top, 4).padding(.bottom, 4).frame(maxWidth: .infinity, minHeight: 66, alignment: .top).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return AnyView(VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Icon(n.icon).type(.title).frame(width: 30)
                VStack(alignment: .leading, spacing: 1) { Text(n.title).type(.body.weight(.bold)); if !n.line.isEmpty { Text(n.line).type(.footnote) } }.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            n.actions
        }
        .foregroundStyle(Clam.ink).padding(14).background(Clam.c("needs"), in: shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5)))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 11) {
            Text(title).type(.headline).padding(.top, 8)
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 14) { Icon(rows[i].icon).type(.title3).frame(width: 25); Text(rows[i].text).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Clam.ink))
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 14) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x.clipShape(RoundedRectangle(cornerRadius: 5)) } else { Icon(f.icon).type(.title) } }.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).type(.body.weight(.bold)).lineLimit(1).truncationMode(.middle)
                Text([f.when, f.size].filter { !$0.isEmpty }.joined(separator: ", ")).type(.footnote).foregroundStyle(Clam.soft).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Clam.ink).frame(minHeight: 38).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 8) { Text(value).font(Clam.font(56, .heavy)); Text(unit).type(.body).foregroundStyle(Clam.soft); if let word { Text(word).type(.title3) } }.foregroundStyle(Clam.ink).lineLimit(1))
    }

    /// The strip at the bottom of the screen, in ink.
    func strip(_ s: Strip) -> AnyView {
        let fill = s.warm ? Clam.c("needs") : Clam.ink, words = s.warm ? Clam.ink : Clam.lcd, shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return AnyView(HStack(spacing: 12) {
            Text(s.text).type(.subheadline.weight(.bold)).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(action: a.go) { Text(a.title).type(.subheadline.weight(.bold)).underline().frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PlainPress()) }
        }
        .foregroundStyle(words).padding(.horizontal, 16).padding(.vertical, s.action == nil ? 11 : 0).frame(minHeight: 44).background(fill, in: shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5)))
    }

    func dialog(_ d: DialogLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(d.title).type(.title3).foregroundStyle(Clam.ink).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 18).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading).background(Clam.band).accessibilityAddTraits(.isHeader)
                Clam.rule.frame(height: 1.5)
                VStack(alignment: .leading, spacing: 12) {
                    if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(Clam.soft).frame(maxWidth: .infinity, alignment: .leading) } }
                    if let f = d.fields { f }
                    DialogButtons(d.buttons)
                }
                .padding(18)
            }
            .background(Clam.lcd).clipShape(shape).overlay(shape.strokeBorder(Clam.ink, lineWidth: 1.5)).background { shape.fill(self.t.shadow).offset(x: 5, y: 5) }
            .frame(maxWidth: 460).padding(22)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(Clam.print).frame(maxWidth: .infinity, maxHeight: .infinity).background { if on { LitKey(go: true, down: locked, corner: 11) } else { Pearl(shape: RoundedRectangle(cornerRadius: 11, style: .continuous)) } })
    }

    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(Clam.print).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).background { Pearl(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(FlipHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(FlipHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(FlipTools(m: m)) }
}
