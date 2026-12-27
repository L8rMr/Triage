import SwiftUI

/// Save Point: your computer as the party, in blue windows with brass frames. The design is /tmp/era/rpg/SPEC.md.
///
/// Everything sits in a window, and every window is a view of one sky. Letters have a shadow of one art pixel (`lettered`), put
/// on once by whatever sets them down: a row, a plate, a heading.
final class SavePointSkin: Skin {
    let id = "rpg"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.ink = SP.ivory; t.dim = SP.blue; t.hint = SP.gold; t.line = SP.line; t.edge = Color(hex6: 0x7B84DE); t.track = SP.ink
        t.surface = Color(hex6: 0x3B3298); t.accentText = SP.gold; t.goodText = SP.teal; t.busyText = SP.gold; t.warnText = SP.rose
        t.danger = SP.c("badge"); t.dangerInk = SP.ivory; t.shade = SP.ink.opacity(0.6); t.selectionInk = SP.gold
        t.fonts = Tokens.Fonts(body: "Triage Small", bold: "Triage Small", title: "Triage Main", mono: "Triage Small", number: "Triage Main")
        t.pad = 3; t.gap = 0; t.inset = 22; t.radius = 0; t.row = 52; t.buttonHeight = 54; t.field_ = 44
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle, .title, .title2, .title3: return (32, .regular)
        default: return (20, .regular)
        }
    }

    /// These letters only sit right when one of theirs is a whole number of the screen's own pixels.
    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat) {
        let cells: CGFloat = family == "Triage Small" ? 10 : family == "Triage Main" ? 16 : family == "Triage Big" ? 24 : 0
        guard cells > 0 else { return (family, points) }
        let step = cells / max(1, UITraitCollection.current.displayScale), least = cells * 2
        return (family, max(least, (points / step + 0.05).rounded(.down) * step))
    }

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        // the little gold arrow at the end of a row
        guard let name, let i = kit.icon(name == "forward" ? "chevron" : name) else { return nil }
        let px: CGFloat = side < 21 ? 16 : side < 60 ? 32 : 64
        return AnyView(Image(uiImage: i).resizable().interpolation(.none).frame(width: px, height: px))
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(SP.ink) }

    func shell(_ s: Shell) -> AnyView {
        AnyView(HStack(spacing: 0) {
            if s.wide && !s.full { self.sidebar(s.sidebar).frame(width: 304) }
            VStack(spacing: 0) {
                s.page(0).frame(maxWidth: .infinity, maxHeight: .infinity)
                if !s.wide && !s.typing && !s.full { self.tabBar(s.tabs) }
            }
        }
        .background { SP.ink.ignoresSafeArea() })
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 0) { ForEach(tabs) { i in self.tab(i) } }
            .padding(.horizontal, 12).padding(.vertical, 12).window().padding(.horizontal, 3).background { SP.ink.ignoresSafeArea() })
    }
    private func tab(_ i: TabItem) -> some View {
        TabButton(i) {
            VStack(spacing: 0) {
                TabIcon(i, side: 32)
                Text(i.title).font(SP.small()).foregroundStyle(i.on ? SP.gold : SP.ivory).lettered().lineLimit(1).minimumScaleFactor(0.8).frame(height: 24)
            }
            .frame(maxWidth: .infinity, minHeight: 56).background { if i.on { SPBand() } }
        }
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(s.computers) { c in
                        ComputerRow(c) {
                            HStack(spacing: 10) {
                                SPPortrait(name: "cast-leader", side: 48)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(c.name).foregroundStyle(c.on ? SP.gold : SP.ivory).lineLimit(1)
                                    Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting...").foregroundStyle(SP.blue)
                                }
                                .type(.body).lettered()
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    Button("Switch or pair", action: s.more).buttonStyle(SkinButton(kind: .text))
                }
                .inWindow()
                VStack(spacing: 0) { ForEach(s.pages) { i in self.line(i) } }.padding(.vertical, 16).padding(.horizontal, 12).window()
            }
            .padding(.leading, 3)
        }
        .background { SP.ink.ignoresSafeArea() })
    }
    private func line(_ i: TabItem) -> some View {
        TabButton(i) {
            HStack(spacing: 8) {
                TabIcon(i, side: 32)
                Text(i.title).type(.title3).foregroundStyle(i.on ? SP.gold : SP.ivory).lettered().lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(minHeight: 48).background { if i.on { SPBand() } }
        }
    }

    func topBar(_ b: TopBar) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let c = b.close { Button(c.title, action: c.go).buttonStyle(SkinButton(kind: .small)).fixedSize() }
                else if let back = b.back { self.plate("back", "Back", back) }
                if let c = b.computer { c } else if !b.root { self.name(b) }
                Spacer(minLength: 0)
                if let i = b.items { HStack(spacing: 2) { i } }
                if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
                if let h = b.help { BarIcon("help", "Help", h) }
                if let d = b.done { Button(d.title, action: d.go).buttonStyle(SkinButton(kind: .small)).disabled(!d.enabled).fixedSize() }
            }
            .frame(minHeight: 32)
            if b.pulse {
                BarPulse { r, line in
                    HStack(spacing: 10) {
                        SPPulse(line: line, height: 30)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(r.number).font(SP.main(32))
                            Text("bpm").foregroundStyle(SP.blue)
                            if r.live { Text(r.word).foregroundStyle(r.bpm < 100 ? SP.teal : r.bpm < 140 ? SP.gold : SP.rose) }
                        }
                        .font(SP.small()).lettered().fixedSize().frame(height: 30).accessibilityHidden(true)
                    }
                }
            }
        }
        .foregroundStyle(SP.ivory).padding(.horizontal, 22).padding(.vertical, b.root ? 10 : 16).frame(minHeight: 64).window().padding(.horizontal, 3)
        .background { SP.ink.ignoresSafeArea() })
    }
    private func plate(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Icon(icon).type(.body).frame(width: 44, height: 44).background { SPPlate() }.contentShape(Rectangle()) }.buttonStyle(PlainPress()).accessibilityLabel(label)
    }
    private func name(_ b: TopBar) -> some View {
        VStack(alignment: .leading, spacing: -4) {
            ViewThatFits(in: .horizontal) { Text(b.title).type(.title3).lineLimit(1).fixedSize(); Text(b.title).type(.body).lineLimit(2) }
            if let w = b.whose { Text(w).type(.body).foregroundStyle(SP.blue).lineLimit(1) }
        }
        .lettered().padding(.leading, 4).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 2) {
            Icon("computer").type(.body).frame(width: 32, height: 32).opacity(c.live ? 1 : 0.5).padding(.trailing, 2)
            ViewThatFits(in: .horizontal) { Text(c.name).type(.title3).lineLimit(1).fixedSize(); Text(c.name).type(.body).lineLimit(1) }.lettered()
            Icon("down").type(.body)
            if c.count > 1 { HStack(spacing: 2) { ForEach(0..<c.count, id: \.self) { i in Rectangle().fill(i == c.index ? SP.gold : SP.night).frame(width: 6, height: 6) } } }
        }
        .foregroundStyle(SP.ivory).padding(.leading, -4).frame(minHeight: 44))
    }

    func header(_ h: Header) -> AnyView {
        guard let words = h.sentence else { return AnyView(EmptyView()) }       // its name is in the window above, or on the tab
        return AnyView(VStack(alignment: .leading, spacing: 4) {
            Text(words).type(.title).foregroundStyle(SP.ivory).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let n = h.note { Text(n).type(.body).foregroundStyle(SP.blue).fixedSize(horizontal: false, vertical: true) }
        }
        .lettered().inWindow().padding(.horizontal, 3))
    }

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.width = size == .small ? 1.8 : 2.4; p.gap = 18; p.old = 0.45; p.dot = size == .small ? 1 : 1.25; p.ends = 0; p.snap = 1
        p.speed = size == .small ? 88 : 112
        p.states = [SP.teal, SP.gold, SP.rose]; p.tip = SP.ivory
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            if let x = p.title { x.type(.headline).foregroundStyle(SP.gold).lettered().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.top, 14) }
            if p.clear { p.content.padding(.horizontal, 22).padding(.top, p.title == nil ? 18 : 6).padding(.bottom, p.note == nil ? 18 : 6) }
            else { p.content.padding(.top, p.title == nil ? 0 : -12) }
            if let n = p.note { n.type(.footnote).foregroundStyle(SP.blue).lettered().fixedSize(horizontal: false, vertical: true).padding(.horizontal, 22).padding(.top, p.clear ? 0 : -8).padding(.bottom, 18) }
        }
        .foregroundStyle(SP.ivory).window().padding(.horizontal, 3))
    }

    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.headline).foregroundStyle(SP.gold).lettered().frame(maxWidth: .infinity, alignment: .leading)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content.lettered()
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 34, alignment: .leading)
            .padding(.horizontal, place.flush ? 8 : 22).padding(.top, place.first ? 18 : place.flush ? 0 : 8).padding(.bottom, place.last ? 18 : place.flush ? 0 : 10)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { SPLine().padding(.horizontal, 22) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.window()) }
    func box(_ content: AnyView) -> AnyView { AnyView(content.padding(6).window()) }
    func pressedRow() -> AnyView { AnyView(SPBand()) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(SPButton(b: b)) }

    /// Two joined plates: the one that's set is pressed in.
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? {
        AnyView(HStack(spacing: -2) { self.half("On", on, enabled); self.half("Off", !on, enabled) })
    }
    private func half(_ s: String, _ set: Bool, _ enabled: Bool) -> some View {
        Text(s).font(SP.small()).foregroundStyle(!enabled ? SP.mist : set ? SP.gold : SP.ivory).lettered().frame(width: 42, height: 34).background { SPPlate(kind: set ? .down : enabled ? .blue : .off) }
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView { AnyView(SPTick(state: s).opacity(enabled ? 1 : 0.5)) }

    func choice(_ c: ChoiceLook) -> AnyView { AnyView(HStack(spacing: -2) { ForEach(c.options) { o in self.option(o) } }) }
    private func option(_ o: ChoiceLook.Option) -> some View {
        ChoiceButton(o) {
            HStack(spacing: 6) {
                if let i = o.icon { Icon(i, on: o.on).type(.body) }
                if !o.title.isEmpty { Text(o.title).type(.body).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).lettered() }
            }
            .foregroundStyle(o.on ? SP.gold : SP.ivory).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 48).background { SPPlate(kind: o.on ? .down : .blue) }
        }
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 2) { Text(text).type(.body).lineLimit(1).lettered(); Icon("down").type(.body) }
            .foregroundStyle(SP.ivory).padding(.leading, 12).padding(.trailing, 6).frame(minHeight: 40).background { SPPlate() }.frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            SPGauge(m: Meter(fraction: s.width > 0 ? Double(x / s.width) : 0), id: "storage")
            SPPlate(kind: s.enabled ? .gold : .off).frame(width: 18, height: 30).offset(x: x - 9)
        }
        .frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        AnyView(HStack(spacing: 6) {
            if let i = f.icon { Icon(i).type(.body).frame(width: 32) }
            f.content.type(.body).foregroundStyle(SP.ivory).tint(SP.gold)
            if f.trouble { Icon("warning").type(.body) }
        }
        .padding(.horizontal, f.icon == nil ? 12 : 6).padding(.vertical, 6).frame(minHeight: 44)
        .background { SPWell(light: f.trouble ? SP.rose : f.focused ? SP.gold : Color(hex6: 0x7B84DE)) })
    }

    func meter(_ m: Meter) -> AnyView { AnyView(SPGauge(m: m)) }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(BusyDots()) }
        return AnyView(SPGauge(m: Meter(fraction: f)))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(SPKey(title: a.title, icon: a.icon)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Icon(x.icon).type(.body).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(x.title).foregroundStyle(SP.ivory).lineLimit(2)
                if !x.brief.isEmpty { Text(x.brief).foregroundStyle(x.on ? SP.teal : SP.blue) }
            }
            .type(.body).lettered().multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                if n.icon == "ai" { SPPortrait(name: "cast-helper", side: 64) } else { Icon(n.icon).type(.body).frame(width: 32, height: 32) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.title).foregroundStyle(n.warm ? SP.rose : SP.gold)
                    if !n.line.isEmpty { Text(n.line).foregroundStyle(SP.blue) }
                }
                .type(.body).lettered().fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 2) { SPHand(); n.actions }
        }
        .inWindow())
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 4) {
            Text(title).type(.headline).foregroundStyle(SP.gold).padding(.top, 6)
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let b = SP.kit.art("bullet") { Image(uiImage: b).resizable().interpolation(.none).frame(width: 12, height: 12).accessibilityHidden(true) }
                    Text(rows[i].text).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .lettered())
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { Icon(f.icon).type(.body) } }.frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).foregroundStyle(f.picked ? SP.gold : SP.ivory).lineLimit(1).truncationMode(.middle)
                Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(SP.blue).lineLimit(1)
            }
            .type(.body)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(spacing: 10) {
            SPNumber(text: value)
            VStack(alignment: .leading, spacing: 0) { Text(unit).foregroundStyle(SP.blue); if let word { Text(word).foregroundStyle(SP.teal) } }.type(.body).lettered()
        })
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(e.icon).type(.body).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.title).foregroundStyle(SP.ivory)
                if !e.line.isEmpty { Text(e.line).foregroundStyle(SP.blue) }
                if let a = e.action { a.padding(.top, 8) }
            }
            .type(.body).lettered().fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading))
    }

    /// The note beside the hand: ink, with a brass line.
    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if let i = s.icon { Icon(i).type(.body).frame(width: 32, height: 32) }
            Text(s.text).type(.body).foregroundStyle(s.warm ? SP.gold : SP.ivory).lineLimit(3).multilineTextAlignment(.leading).lettered()
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .small)) }
        }
        .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 44)
        .background { SP.well }.padding(2).background { SP.c("brass") }.padding(2).background { SP.ink })
    }

    func dialog(_ d: DialogLook) -> AnyView {
        AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(d.title).type(.title2).foregroundStyle(SP.gold).lettered().fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(SP.ivory).lettered().frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                HStack(spacing: 2) { SPHand(); DialogButtons(d.buttons) }.padding(.top, 6)
            }
            .foregroundStyle(SP.ivory).inWindow().padding(2).background { SP.ink }
            .background { SP.night.opacity(0.6).offset(x: 8, y: 8) }
            .frame(maxWidth: 460).padding(8)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(on ? SP.goldInk : SP.ivory).frame(maxWidth: .infinity, maxHeight: .infinity).background { SPPlate(kind: on ? .gold : .blue) }
            .overlay(alignment: .bottom) { if locked { Rectangle().fill(SP.goldInk).frame(height: 2).padding(.horizontal, 8).padding(.bottom, 6) } })
    }

    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(SP.blue).lettered().padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { SPWell() }.padding(16).window())
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(SPHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(SPHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(SPTools(m: m)) }
}
