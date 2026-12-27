import SwiftUI
import UIKit

/// Slumber Party: a glittery pink vanity case from 1998. A mirror with bulbs shows the pulse, every reading is a tube of lip
/// gloss, every page is a pan of color, and the computer's name is spelled in beads. The design is /tmp/era/slumber/SPEC.md.
///
/// The page is a calm sheet sunk into the case: `backdrop` draws the case and the sheet's sides, the top bar draws its
/// beginning, and the shell its end. Home on a phone has no sheet; it's a compact lying right on the case.
final class SlumberSkin: Skin {
    let id = "slumber"

    let extras = [
        Extra(id: "case", title: "Case color", what: "Bubblegum, Grape Soda, Tangerine, or Pool Party.",
              choices: Vanity.cases.map { n in Extra.Choice(id: n, colors: Vanity.colors(n).prefix(3).suffix(2).map { Kit.make($0) }) }),
        Extra(id: "glitter", title: "Glitter", what: "The flecks in the plastic and the lip gloss."),
        Extra(id: "beads", title: "Name in beads", what: "Your computer's name on a string, at the top."),
        Extra(id: "clips", title: "Butterfly clips", what: "One on the hinge, or two on an iPad."),
    ]
    func swatch(_ colors: [Color], on: Bool) -> AnyView { AnyView(SlumberGem(colors: colors, side: 22, on: on)) }

    private static var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.headline = t.accent; t.danger = t.accent; t.dangerInk = t.accentInk
        t.hint = t.dim; t.edge = Vanity.edge; t.track = Vanity.empty; t.folder = t.accent; t.file = t.accent; t.bleed = 0
        t.shadow = Vanity.plum.opacity(0.3)
        // ten points of case on each side, then the page's own margin
        t.pad = Self.pad ? 36 : 26; t.gap = 14; t.inset = 14; t.radius = 20; t.border = 1.5; t.row = 56; t.buttonHeight = 54; t.field_ = 46
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (Self.pad ? 32 : 29, .heavy)
        case .title: return (28, .heavy)
        case .title2: return (21, .heavy)
        case .title3: return (17, .heavy)
        case .headline: return (17, .heavy)
        case .body, .callout: return (16, .regular)
        case .subheadline: return (15, .regular)
        case .footnote: return (14, .regular)
        case .caption: return (13, .regular)
        case .caption2: return (12, .regular)
        }
    }

    /// One file for each weight, asked for by name.
    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat) {
        if family.hasPrefix("Sniglet") { return ("Sniglet-ExtraBold", points) }
        guard family == "Nunito" else { return (family, points) }
        let w = weight.rawValue
        if w >= UIFont.Weight.semibold.rawValue { return ("Nunito-ExtraBold", points) }
        return (w >= UIFont.Weight.medium.rawValue ? "Nunito-Bold" : "Nunito-SemiBold", points)
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(SlumberBack()) }
    func shell(_ s: Shell) -> AnyView { AnyView(SlumberShell(s: s)) }
    func tabBar(_ tabs: [TabItem]) -> AnyView { AnyView(SlumberTabs(tabs: tabs)) }
    func sidebar(_ s: Sidebar) -> AnyView { AnyView(SlumberTray(s: s)) }
    func topBar(_ b: TopBar) -> AnyView { AnyView(SlumberBar(b: b)) }
    func computerName(_ c: ComputerName) -> AnyView { AnyView(SlumberName(name: c.name, live: c.live, index: c.index, count: c.count)) }
    func header(_ h: Header) -> AnyView {
        // the page has its own headline, or the bar has said its name
        if h.quiet || (h.pulse == nil && h.sentence == nil && h.note == nil) { return AnyView(Color.clear.frame(height: 4)) }
        return AnyView(SlumberHead(h: h))
    }

    // MARK: The pulse

    /// Raspberry on the glass, its last pass fading, with a glow of three wide faint lines, so nothing's blurred.
    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.states = [Color.healthy, Color.amber, Color.coral]
        p.tip = .white; p.old = 0.35; p.soft = 1; p.softByDay = true
        switch size {
        case .small: p.width = 2; p.gap = 18; p.speed = 95; p.ends = 5; p.base = 0.72; p.top = 0.14
        case .home: p.width = 2.6; p.gap = 26; p.speed = 125; p.ends = 6; p.base = 0.79; p.top = 0.16
        case .heart: p.width = 3; p.gap = 26; p.speed = 150; p.ends = 6; p.base = 0.76; p.top = 0.09
        }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 7) {
            if let x = p.title { x.type(.title3).foregroundStyle(Vanity.heading).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2) }
            if p.clear { p.content } else { self.card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4) }
        }
        .padding(.horizontal, self.t.pad))
    }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 40, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 14).padding(.vertical, place.flush ? 0 : 8)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { Vanity.hair.frame(height: 1.5).padding(.horizontal, 8).accessibilityHidden(true) } })
    }
    var rowTitle: T { .body.weight(.heavy) }

    func foot(_ content: AnyView, answer: Bool) -> AnyView {
        AnyView(content.padding(.horizontal, self.t.pad).padding(.top, 10).padding(.bottom, 18).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background { SlumberFoot().ignoresSafeArea() })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).modifier(SlumberCard(clips: true))) }
    func box(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).modifier(SlumberCard())) }
    func heading(_ text: String) -> AnyView { AnyView(SlumberHeading(text).frame(maxWidth: .infinity, alignment: .leading)) }
    func pressedRow() -> AnyView { AnyView(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(self.t.selection)) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(SlumberButton(b: b)) }
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { AnyView(SlumberSwitch(on: on, enabled: enabled)) }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return AnyView(ZStack {
            if s == .on { SlumberRaised(shape: shape) } else { shape.fill(self.t.field); shape.strokeBorder(Vanity.edge, lineWidth: 2) }
            if s == .on { SlumberTick().stroke(ReadableOn(fill: self.t.action, ink: self.t.actionInk), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 8) }
            if s == .some { Capsule().fill(Color.phosphor).frame(width: 11, height: 3) }
        }
        .frame(width: 24, height: 24).opacity(enabled ? 1 : 0.45))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return AnyView(HStack(spacing: 2) { ForEach(c.options) { o in self.option(o) } }
            .padding(3).background { ZStack { shape.fill(Palette.duo(0xFFD6EA, 0x481635)); SlumberShade(shape: shape, strong: 1.2) } })
    }
    private func option(_ o: ChoiceLook.Option) -> some View {
        let m = ThemeModel.shared, edge = m.color("choices") ?? m.color("all") ?? Color.phosphor, shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return ChoiceButton(o) {
            HStack(spacing: 6) {
                if let i = o.icon { SlumberIcon(name: i, side: 21) }
                if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(.heavy)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75) }
            }
            .foregroundStyle(o.on ? Color.phosphor : self.t.ink).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 38)
            .background { if o.on { ZStack { shape.fill(Palette.duo(0xFFFFFF, 0x2B0A20)); shape.strokeBorder(edge, lineWidth: 2) } } }
        }
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 6) { Text(text).type(.subheadline.weight(.heavy)).lineLimit(1); SlumberIcon(name: "down", side: 15) }
            .foregroundStyle(Color.phosphor).padding(.horizontal, 14).frame(minHeight: 36).background { SlumberSoft() }.frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            SlumberGloss(part: min(max(s.fraction, 0), 1), tall: 20, cap: false).offset(y: 1)
            ZStack {
                Circle().fill(Vanity.plum.opacity(0.3)).offset(y: 2)
                Circle().fill(LinearGradient(colors: [.white, Color(hex6: 0xD9DEE6), Color(hex6: 0xA9B1BF), Color(hex6: 0xE9EDF2)], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(Vanity.metalEdge, lineWidth: 1.5)
            }
            .frame(width: 28, height: 28).offset(x: min(max(x - 14, 0), max(0, s.width - 28)))
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous), edge: Color = f.trouble ? Color.coral : f.focused ? Color.phosphor : Vanity.edge
        return AnyView(HStack(spacing: 9) {
            if let i = f.icon { SlumberIcon(name: i, side: 21).foregroundStyle(self.t.dim) }
            f.content.type(.body).foregroundStyle(self.t.ink)
            if f.trouble { SlumberIcon(name: "warning", side: 20).foregroundStyle(Color.coral) }
        }
        .padding(.horizontal, 16).padding(.vertical, 9).frame(minHeight: 46)
        .background { ZStack { shape.fill(self.t.field); SlumberShade(shape: shape, strong: 1.2) } }
        .overlay { shape.strokeBorder(edge, lineWidth: f.focused || f.trouble ? 2.5 : 1.5).allowsHitTesting(false) })
    }

    /// A reading with no name of its own is storage's pink; one that's doing well is battery green.
    func meter(_ m: Meter) -> AnyView {
        let gloss: String
        switch m.tone { case .good: gloss = "battery"; case .busy: gloss = "memory"; case .warn: gloss = "processor"; case .plain, .accent: gloss = "storage" }
        return AnyView(SlumberGloss(part: m.fraction, mark: m.mark, colors: Vanity.gloss(gloss), tall: 22))
    }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(SlumberBusy()) }
        return AnyView(SlumberProgress(part: f))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(SlumberRound(title: a.title, icon: a.icon, color: Vanity.pan(icon: a.icon), side: 60)) }
    func toolTile(_ x: ToolTile) -> AnyView { AnyView(SlumberRound(title: x.title, icon: x.icon, color: Vanity.pan(icon: x.icon), side: 50, brief: x.brief)) }

    func need(_ n: Need) -> AnyView {
        let pans = ["ai": "ai", "memory": "speedUp", "battery": "filesAndPDFs"], color = Vanity.pan(pans[n.icon] ?? "space")
        return AnyView(SlumberNeed(n: n, color: color))
    }

    /// Plain words in the yellow note.
    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 5) {
            SlumberHeading(title).padding(.bottom, 1)
            ForEach(rows.indices, id: \.self) { i in Text(rows[i].text).type(.body).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, 17).padding(.vertical, 15).frame(maxWidth: .infinity, alignment: .leading).modifier(SlumberNote()))
    }

    func shares(_ parts: [Share]) -> AnyView {
        let colors = ["storage", "memory", "heat", "battery", "network", "processor"]
        return AnyView(GeometryReader { g in
            let gap: CGFloat = 4, room = g.size.width - gap * CGFloat(max(parts.count - 1, 0))
            HStack(spacing: gap) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { i, x in
                    SlumberGloss(part: x.state == .off ? 0 : x.state == .some ? 0.5 : 1, colors: Vanity.gloss(colors[i % colors.count]), cap: false).frame(width: max(14, room * CGFloat(x.part)))
                }
            }
        }
        .frame(height: 31))
    }

    func fileRow(_ f: FileLook) -> AnyView { AnyView(SlumberFile(f: f)) }
    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 5) {
            Group { if let x = f.thumb { x.clipShape(RoundedRectangle(cornerRadius: 10)) } else { SlumberIcon(name: f.icon, side: 50).foregroundStyle(Color.phosphor) } }.frame(width: 72, height: 72)
                .overlay(alignment: .topTrailing) { if f.picking { self.check(f.picked ? .on : .off, enabled: true).offset(x: 6, y: -6) } }
            Text(f.name).type(.footnote.weight(.heavy)).lineLimit(2).multilineTextAlignment(.center)
            if !f.size.isEmpty { Text(f.size).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1) }
            if !f.when.isEmpty { Text(f.when).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .foregroundStyle(self.t.ink).padding(8).frame(maxWidth: .infinity)
        .background { if f.picked { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(self.t.selection).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.duo(0xE36AA8, 0xA8487F), lineWidth: 2)) } }.contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 8) { Text(value).font(Vanity.big(64)).foregroundStyle(Color.phosphor); Text(unit).type(.body); if let word { Text(word).type(.headline) } }.foregroundStyle(self.t.ink).lineLimit(1))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 13) {
            SlumberPan(icon: e.icon, color: Vanity.pan("pinned"), side: 38).padding(-2)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.title).type(.body.weight(.heavy))
                if !e.line.isEmpty { Text(e.line).type(.footnote).foregroundStyle(self.t.dim) }
                if let a = e.action { a.padding(.top, 8) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(self.t.ink).padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading))
    }

    /// A white pill with a pan.
    func strip(_ s: Strip) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous), icon = s.icon ?? "check"
        let color = s.icon == nil ? Vanity.pan("apps") : icon == "ai" ? Vanity.pan("ai") : s.warm ? Vanity.pan("speedUp") : Vanity.pan("hardware")
        return AnyView(HStack(spacing: 9) {
            SlumberPan(icon: icon, color: color, side: 28)
            Text(s.text).type(.subheadline.weight(.heavy)).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .text)) }
        }
        .foregroundStyle(self.t.ink).padding(.leading, 7).padding(.trailing, 18).padding(.vertical, s.action == nil ? 7 : 2).frame(minHeight: 48)
        .background { ZStack { shape.fill(Vanity.paper).shadow(color: self.t.shadow, radius: 8, y: 5); shape.strokeBorder(s.warm ? Vanity.c("needsEdge") : Vanity.rim, lineWidth: 2) } })
    }

    func dialog(_ d: DialogLook) -> AnyView { AnyView(SlumberDialog(d: d)) }

    /// A key is a bead: white, with a colored edge and a colored foot.
    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return AnyView(label.foregroundStyle(on ? AnyShapeStyle(ReadableOn(fill: self.t.action, ink: self.t.actionInk)) : AnyShapeStyle(self.t.ink)).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    shape.fill(Vanity.plum.opacity(0.2)).offset(y: 1.5)
                    if on { SlumberRaised(shape: shape); if locked { shape.strokeBorder(Vanity.deep, lineWidth: 2.5) } }
                    else {
                        shape.fill(Vanity.softFill)
                        VStack(spacing: 0) { Spacer(minLength: 0); Vanity.softEdge.opacity(0.28).frame(height: 5) }.clipShape(shape)
                        shape.strokeBorder(Vanity.softEdge, lineWidth: 1.5)
                    }
                }
            })
    }

    /// The trackpad is a mirror too.
    func pad(_ hint: String) -> AnyView {
        AnyView(SlumberMirror(silver: 5, corner: 24) { Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(self.t.dim).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity) })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(SlumberHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(SlumberHeart(m: m)) }
    func space(_ m: SpaceModel) -> AnyView? { AnyView(SlumberSpace(m: m)) }
    func apps(_ m: AppsModel) -> AnyView? { AnyView(SlumberApps(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(SlumberTools(m: m)) }
}

// MARK: - Around the pages

struct SlumberShell: View {
    let s: Shell
    @ObservedObject private var place = SlumberPlace.shared
    var body: some View {
        Group { if s.wide { wide } else { phone } }.onDisappear { if ThemeModel.shared.activeID != "slumber" { Vanity.forget() } }
    }

    private var phone: some View {
        let bar = !s.typing && !s.full, home = place.home && s.tabs.first { $0.on }?.pane == .home
        return VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity).overlay(alignment: .bottom) { if bar && !home { SlumberEnd(top: false) } }
            if bar { SlumberTabs(tabs: s.tabs).padding(.top, home ? 0 : 6).background { SlumberCase().ignoresSafeArea() } }
        }
    }

    /// iPad, and the open Duo: the tray of pans at the left, and the page beside it, both sunk into one case.
    private var wide: some View {
        GeometryReader { g in
            // the case shows 20 points deep at the foot, home indicator or not
            let foot = max(2, 20 - g.safeAreaInsets.bottom)
            HStack(spacing: 0) {
                if !s.full {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 9) {
                            if let i = Vanity.kit.icon("appmark") { Image(uiImage: i).resizable().scaledToFit().frame(width: 34, height: 34) }
                            SlumberSign(text: "Triage", size: 25)
                        }
                        .frame(height: 44).padding(.leading, 8).accessibilityElement(children: .ignore).accessibilityLabel("Triage").accessibilityAddTraits(.isHeader)
                        SlumberTray(s: s.sidebar)
                    }
                    .padding(.top, 2).padding(.leading, 14).padding(.bottom, foot).frame(width: 214)
                }
                VStack(spacing: 0) {
                    s.page(0).frame(maxWidth: .infinity, maxHeight: .infinity).overlay(alignment: .bottom) { if !s.full { SlumberEnd(top: false) } }
                    if !s.full { SlumberCase().frame(height: foot).ignoresSafeArea() }
                }
            }
            .background { SlumberCase().ignoresSafeArea() }
            .overlay(alignment: .bottomLeading) {
                if !s.full { Worn { k in if k.extraOn("clips") { SlumberClip(lime: true, size: 46).offset(x: -6, y: foot > 2 ? 0 : 14) } } }
            }
        }
    }
}

/// White, round at the top; the tab you're on is a raspberry block.
struct SlumberTabs: View {
    let tabs: [TabItem]
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
        HStack(spacing: 2) { ForEach(tabs) { i in tab(i) } }
            .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 1)
            .background { ZStack { shape.fill(Vanity.c("tabs")); shape.stroke(Vanity.rim, lineWidth: 2).padding(.bottom, -4) }.padding(.top, 1).ignoresSafeArea() }
    }
    private func tab(_ i: TabItem) -> some View {
        TabButton(i) {
            VStack(spacing: 3) {
                SlumberIcon(name: i.icon, side: 25).overlay(alignment: .topTrailing) { if i.badge > 0 { SlumberBadge(n: i.badge).offset(x: 13, y: -6) } }
                Text(i.title).font(Vanity.words(12)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(i.on ? AnyShapeStyle(ReadableOn(fill: Skins.tokens.action, ink: Skins.tokens.actionInk)) : AnyShapeStyle(Color.quiet))
            .frame(maxWidth: 74).frame(height: 50).background { if i.on { SlumberRaised(shape: RoundedRectangle(cornerRadius: 18, style: .continuous)) } }.frame(maxWidth: .infinity)
        }
    }
}

/// The tray: a pan for each page, the computers under a dotted line, and Settings at the foot. The pans shrink before anything scrolls.
struct SlumberTray: View {
    let s: Sidebar
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        ViewThatFits(in: .vertical) {
            list(36, 44)
            list(30, 40)
            ScrollView { list(30, 44) }.scrollIndicators(.hidden)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background { ZStack { shape.fill(Vanity.c("tray").opacity(0.86)); SlumberShade(shape: shape, strong: 1.5) } }.clipShape(shape)
    }
    private func list(_ pan: CGFloat, _ tall: CGFloat) -> some View {
        let foot: [Pane] = [.help, .settings]
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(s.pages.filter { !foot.contains($0.pane) }) { i in page(i, pan, tall) }
            SlumberDots().padding(.horizontal, 8).padding(.vertical, 6)
            ForEach(s.computers) { c in
                ComputerRow(c) {
                    small("computer", c.live ? "pinned" : "settings", c.name, tall).overlay(alignment: .trailing) { if c.on && s.computers.count > 1 { SlumberIcon(name: "check", side: 16).foregroundStyle(Color.phosphor).padding(.trailing, 6) } }
                }
                .accessibilityValue(c.bpm.map { "\(Int($0.rounded())) beats per minute, \(HomeWords.pulse($0))" } ?? "Reconnecting")
            }
            Button(action: s.more) { small("add", "pinned", "Switch or pair…", tall) }.buttonStyle(PlainPress())
            Spacer(minLength: 8)
            ForEach(foot.compactMap { p in s.pages.first { $0.pane == p } }) { i in page(i, pan, tall) }
        }
        .padding(.horizontal, 10).padding(.vertical, 12)
    }
    private func page(_ i: TabItem, _ pan: CGFloat, _ tall: CGFloat) -> some View {
        TabButton(i) {
            HStack(spacing: 7) {
                SlumberPan(icon: i.icon, color: Vanity.pan(icon: i.icon), side: pan)
                Text(i.title).type(.subheadline.weight(.heavy)).foregroundStyle(i.on ? Color.phosphor : Color.ink).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if i.badge > 0 { SlumberBadge(n: i.badge) }
            }
            .padding(.leading, 4).padding(.trailing, 10).frame(minHeight: tall)
            .background { if i.on { Capsule().fill(Vanity.plum.opacity(0.22)).offset(y: 3); Capsule().fill(Vanity.paper); Capsule().strokeBorder(Color.phosphor, lineWidth: 2.5).padding(-1) } }
        }
    }
    private func small(_ icon: String, _ color: String, _ words: String, _ tall: CGFloat) -> some View {
        HStack(spacing: 7) {
            SlumberPan(icon: icon, color: Vanity.pan(color), side: 26)
            Text(words).type(.footnote.weight(.heavy)).foregroundStyle(Color.ink).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.leading, 9).padding(.trailing, 6).frame(minHeight: tall).contentShape(Rectangle())
    }
}

/// On the case: Alerts or Back, the name in beads, and Help. Under it, the top of the sheet.
struct SlumberBar: View {
    let b: TopBar
    @Environment(\.wideShell) private var wide
    /// A page that doesn't say its own name is named up here.
    private var named: Bool { !b.root && !b.pulse }

    var body: some View {
        HStack(spacing: 6) {
            if let c = b.close { pill(c) } else if let back = b.back { SlumberDot(icon: "back", label: "Back", go: back) }
            if !wide, let a = b.alerts { bell(a) }
            middle.frame(maxWidth: .infinity)
            if let i = b.items { items(i) }
            if wide, let a = b.alerts { bell(a) }
            if let h = b.help { SlumberDot(icon: "help", label: "Help", go: h) }
            if let d = b.done { pill(d) }
        }
        .padding(.horizontal, 11).padding(.top, b.close != nil ? 14 : 2).padding(.bottom, 10)
        .background { SlumberCase().ignoresSafeArea() }
        .overlay(alignment: .bottom) {
            if wide || (b.title != "Home" && b.title != "Remote") {          // Home has its own shapes, and Remote's picture is as wide as the phone
                SlumberEnd(top: true)
                    .overlay(alignment: .topTrailing) { if wide { Worn { k in if k.extraOn("clips") { SlumberClip(size: 40).offset(x: 2, y: -4) } } } }
                    .offset(y: 34)
            }
        }
    }

    @ViewBuilder private var middle: some View {
        if named { SlumberSign(text: b.title, size: 20).accessibilityAddTraits(.isHeader) }
        else if let c = b.computer { c }
        else if wide && b.root { HStack(spacing: 0) { Spacer(minLength: 0); ComputerMenu().frame(maxWidth: 420) } }
        else { SlumberName(name: b.whose ?? Computers.display(Links.shared.active.macName)) }
    }
    private func bell(_ go: @escaping () -> Void) -> some View {
        SlumberDot(icon: "alerts", label: b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, go: go)
    }
    /// The page's own buttons share one pill.
    private func items(_ i: AnyView) -> some View {
        HStack(spacing: 0) { i }.foregroundStyle(Color.phosphor).padding(.horizontal, 3).frame(minWidth: 44, minHeight: 44).background { SlumberSoft(edge: Vanity.caseEdge) }.fixedSize()
    }
    private func pill(_ x: BarButton) -> some View {
        Button(action: x.go) {
            Text(x.title).type(.body.weight(.heavy)).foregroundStyle(x.enabled ? Color.phosphor : Color.quiet).lineLimit(1).padding(.horizontal, 16).frame(minHeight: 44).background { SlumberSoft(edge: Vanity.caseEdge) }.contentShape(Capsule())
        }
        .buttonStyle(PlainPress()).disabled(!x.enabled).fixedSize()
    }
}

/// Behind what's kept at the foot of a page: the sheet going on.
private struct SlumberFoot: View {
    @Environment(\.pageTitle) private var title
    var body: some View { ZStack { if title != nil { SlumberCase(); SlumberSides() } else { Vanity.page } }.accessibilityHidden(true) }
}

/// The page's name or its finding in raspberry, one line under it, then the number and its little mirror.
struct SlumberHead: View {
    let h: Header
    /// "42 things, 8.3 GB." belongs under the folder's name. "Xcode is using the most." says more than "Apps".
    private var counts: Bool { h.sentence?.first?.isNumber == true || h.sentence?.hasSuffix("…") == true }
    var body: some View {
        let lead = counts ? h.title : h.sentence ?? h.title
        VStack(alignment: .leading, spacing: 3) {
            if let small = h.over ?? (h.sentence != nil && !counts ? h.title : nil) { Text(small).type(.subheadline.weight(.heavy)).foregroundStyle(Color.quiet) }
            Text(lead).type(lead.count > 60 ? .title2 : h.home ? .largeTitle : .title).foregroundStyle(Color.phosphor).fixedSize(horizontal: false, vertical: true)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2).accessibilityAddTraits(.isHeader)
            if counts, let s = h.sentence { Text(s).type(.subheadline).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
            if let p = h.pulse { SlumberPulseBar(p: p, line: h.line).padding(.top, 6) }
        }
        .padding(.horizontal, Skins.tokens.pad).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Something that needs you, in a yellow note. With room to spare its button sits at the end, as on the desktop.
struct SlumberNeed: View {
    let n: Need, color: Color
    @Environment(\.wideShell) private var wide
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Group {
            if wide && type < .xxLarge { HStack(spacing: 12) { words; n.actions.fixedSize() } }
            else { VStack(alignment: .leading, spacing: 12) { words; n.actions } }
        }
        .foregroundStyle(Color.ink).padding(14).modifier(SlumberNote())
    }
    private var words: some View {
        HStack(alignment: .top, spacing: 11) {
            SlumberPan(icon: n.icon, color: color, side: 38).padding(-2)
            VStack(alignment: .leading, spacing: 1) {
                Text(n.title).type(.body.weight(.heavy))
                if !n.line.isEmpty { Text(n.line).type(.footnote).foregroundStyle(Color.quiet) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// The yellow note: something to read before you answer.
struct SlumberNote: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        content.background(Vanity.c("needs"), in: shape).overlay { shape.strokeBorder(Vanity.c("needsEdge"), lineWidth: 2).allowsHitTesting(false) }
    }
}

/// A pan with its name under it: Home's four, pinned tools, and every tool.
struct SlumberRound: View {
    let title: String, icon: String, color: Color
    var side: CGFloat = 60
    var brief = ""
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: 4) {
            SlumberPan(icon: icon, color: color, side: side)
            Text(title).type(side > 55 ? .caption.weight(.heavy) : .caption2.weight(.medium)).multilineTextAlignment(.center).foregroundStyle(Color.ink).lineLimit(3).minimumScaleFactor(0.85)
            if !brief.isEmpty { Text(brief).type(.caption2.weight(.heavy)).foregroundStyle(Color.phosphor).multilineTextAlignment(.center) }
        }
        .fixedSize(horizontal: false, vertical: true).opacity(enabled ? 1 : 0.45).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}

/// One file. The biggest text puts its size under its name, so neither is cut.
struct SlumberFile: View {
    let f: FileLook
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let tall = type >= .accessibility1
        HStack(spacing: 12) {
            if f.picking { Worn { $0.check(f.picked ? .on : .off, enabled: true) } }
            Group { if let x = f.thumb { x.clipShape(RoundedRectangle(cornerRadius: 7)) } else { SlumberIcon(name: f.icon, side: 27).foregroundStyle(Color.phosphor) } }.frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.body.weight(.heavy)).lineLimit(tall ? 3 : 1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.caption).foregroundStyle(Color.quiet).lineLimit(tall ? 3 : 1) }
                if tall && !f.size.isEmpty { size }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if !tall && !f.size.isEmpty { size }
        }
        .foregroundStyle(Color.ink).contentShape(Rectangle())
    }
    private var size: some View { Text(f.size).type(.subheadline).foregroundStyle(Color.quiet).lineLimit(1).fixedSize() }
}

/// A question: a small pink case with a pan, the question, plain words, and the main answer last.
struct SlumberDialog: View {
    let d: DialogLook
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let inside = RoundedRectangle(cornerRadius: 21, style: .continuous), outside = RoundedRectangle(cornerRadius: 28, style: .continuous)
        ZStack {
            Skins.tokens.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 13) {
                if type >= .accessibility1 { title } else { HStack(spacing: 13) { SlumberPan(icon: icon, color: Vanity.pan("makeRoom"), side: 50); title } }
                if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                DialogButtons(d.buttons).padding(.top, 5)
            }
            .padding(18).background(Vanity.page, in: inside).clipShape(inside)
            .padding(7).background { SlumberCase().clipShape(outside) }
            .overlay { ZStack { outside.strokeBorder(Palette.duo(0xFFE3F2, 0xB84A8C), lineWidth: 1.5); outside.strokeBorder(Vanity.caseEdge, lineWidth: 2).padding(-2) }.allowsHitTesting(false) }
            .background { outside.fill(Vanity.plum).shadow(color: Vanity.ink.opacity(0.4), radius: 20, y: 14) }
            .frame(maxWidth: 460).padding(20)
        }
    }
    private var title: some View { Text(d.title).type(.title2).foregroundStyle(Vanity.heading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
    /// A question has only words, so the pan goes by them.
    private var icon: String {
        let t = d.title.lowercased()
        let known = [("trash", "trash"), ("recycle", "trash"), ("empty", "trash"), ("delete", "trash"), ("free up", "space"), ("sleep", "sleep"), ("quit", "apps"), ("rename", "rename"), ("folder", "newfolder"), ("forget", "computer"),
                     ("uninstall", "uninstall"), ("couldn't", "warning"), ("report", "send"), ("stop", "ports"), ("version", "plan"), ("unlock", "plan")]
        return known.first { t.contains($0.0) }?.1 ?? "help"
    }
}
