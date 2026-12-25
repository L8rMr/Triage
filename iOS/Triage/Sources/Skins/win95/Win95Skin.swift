import SwiftUI
import UIKit

/// August 1995: gray, beveled, sharp to the dot, and a black scope for the pulse. The phone is the same company's handheld.
/// /tmp/era/win95/SPEC.md is what it's built from. Lines and letters are in W95Draw.swift, whole pages in W95Pages.swift.
final class Win95Skin: Skin {
    let id = "win95"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.radius = 0; t.pad = 8; t.gap = 12; t.inset = 10; t.row = 46; t.buttonHeight = 46; t.field_ = 44
        t.ink = .black; t.dim = .black; t.hint = .black; t.line = W95.shadow; t.edge = W95.shadow; t.track = Palette.hex(0xA0A0A0)
        t.good = W95.green; t.busy = W95.maroon; t.warn = W95.maroon; t.goodText = Color(red: 0, green: 0x55 / 255, blue: 0); t.busyText = W95.maroon; t.warnText = W95.maroon
        t.danger = W95.maroon; t.dangerInk = .white
        // navy goes behind white words only, and this look draws those itself
        t.selection = W95.lit; t.selectionInk = .black
        t.shade = .black.opacity(0.001); t.shadow = .clear
        t.fonts = Tokens.Fonts(body: "Triage Dialog 16", bold: "Triage Dialog 16", title: "Triage Dialog 19", mono: "Triage Fixed 16", number: "Triage Dialog 24")
        return t
    }
    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle, .title: return (19, .bold)
        case .title3: return (19, .regular)
        case .title2, .headline: return (16, .bold)
        case .body, .callout: return (16, .regular)
        case .subheadline, .footnote, .caption, .caption2: return (13, .regular)
        }
    }
    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat) {
        // a big figure is the biggest letters there were
        W95.cut(family.hasSuffix("24") ? min(points, 24) : points, bold: weight.rawValue >= UIFont.Weight.semibold.rawValue, fixed: family.contains("Fixed"))
    }

    /// Arrows and ticks are drawn; the rest come from the kit, dot for dot.
    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        let n: CGFloat = side < 14 ? 1 : 2
        switch name {
        case "forward": return AnyView(W95Glyph(.right, dot: n))
        case "down": return AnyView(W95Glyph(.down, dot: n))
        case "check": return AnyView(W95Glyph(.tick, dot: n))
        case "close": return AnyView(W95Glyph(.cross, dot: n))
        default: return kit.icon(name) == nil ? nil : AnyView(W95Pix(name, side < 25 ? 16 : 32))
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(W95.face) }

    func shell(_ s: Shell) -> AnyView {
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full { self.sidebar(s.sidebar).frame(width: 232) }
                s.page(0).frame(maxWidth: .infinity)
            }
            .background { W95.face.ignoresSafeArea() })
        }
        return AnyView(VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity)
            if !s.typing && !s.full { self.tabBar(s.tabs) }
        })
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 3) { ForEach(tabs) { i in TabButton(i) { self.tab(i) } } }
            .padding(.horizontal, 4).padding(.top, 5).padding(.bottom, 2)
            .background {
                W95.face.overlay(alignment: .top) { VStack(spacing: 0) { Rectangle().fill(W95.lit).frame(height: 1); Rectangle().fill(Color.white).frame(height: 1) } }.ignoresSafeArea()
            })
    }
    private func tab(_ i: TabItem) -> some View {
        let by: CGFloat = i.on ? 1 : 0
        return VStack(spacing: 1) {
            W95Pix(i.icon)
            Text(i.badge > 0 ? "\(i.title) (\(i.badge))" : i.title).font(W95.font(13, bold: i.on)).lineLimit(1).fixedSize().foregroundStyle(Color.black)
        }
        .offset(x: by, y: by)
        .frame(maxWidth: .infinity).frame(height: 55).clipped()
        .background { W95Face(on: i.on) }
    }

    /// The desktop's tree: each computer, and everything under it.
    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(VStack(spacing: 0) {
            HStack(spacing: 6) { W95Pix("appmark", 16); Text("Triage").font(W95.font(16, bold: true)).foregroundStyle(self.captionInk); Spacer(minLength: 0) }
                .padding(.horizontal, 6).frame(height: 34).background(self.t.accent)
            W95Panel(text: "All of Triage").padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 3)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(s.computers) { c in ComputerRow(c) { self.root(c) } }
                    ForEach(s.pages) { i in TabButton(i) { self.branch(i, last: i.id == s.pages.last?.id) } }
                }
                .padding(8)
            }
            .foregroundStyle(Color.black).padding(2).background { W95Bevel(.field, fill: .white) }.padding(.horizontal, 4)
            Button(action: s.more) { Text("Switch or Pair...").type(.body).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(W95Press()).padding(4)
        }
        .background { W95.face.ignoresSafeArea() })
    }
    private func root(_ c: Sidebar.Computer) -> some View {
        HStack(spacing: 6) {
            W95Pix("computer", 16).opacity(c.live ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.name).type(.body.weight(c.on ? .bold : .regular)).lineLimit(1)
                Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting…").type(.footnote)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 46)
    }
    private func branch(_ i: TabItem, last: Bool) -> some View {
        HStack(spacing: 4) {
            W95Branch(last: last).frame(width: 28)
            W95Pix(i.icon, 16)
            Text(i.badge > 0 ? "\(i.title) (\(i.badge))" : i.title).type(.body).lineLimit(1).foregroundStyle(i.on ? Color.white : Color.black).padding(.horizontal, 4).padding(.vertical, 2)
                .background { if i.on { W95Chosen() } }
            Spacer(minLength: 0)
        }
        .frame(height: 44)
    }
    private var captionInk: Color { t.accentInk ?? .white }

    /// The title bar, with the pulse in it; then which computer and Alerts, or the way back.
    func topBar(_ b: TopBar) -> AnyView {
        // the X already says these
        let word = b.close.flatMap { ["Done", "Close", "Cancel", "OK"].contains($0.title) ? nil : $0 }
        let second = b.computer != nil || b.back != nil || b.items != nil || b.done != nil || b.alerts != nil || word != nil
        return AnyView(VStack(spacing: 0) {
            HStack(spacing: 0) {
                W95Pix("appmark", 16).padding(.trailing, 6)
                W95Caption(title: b.root ? "\(b.title) - Triage" : b.title, pulse: b.pulse)
                if let h = b.help { self.cap("help", "Help", h) }
                if let c = b.close { self.cap("close", c.title, c.go) }
            }
            .padding(.leading, 6).padding(.trailing, b.help == nil && b.close == nil ? 6 : 0).frame(height: 34)
            .foregroundStyle(self.captionInk).background(self.t.accent)
            if second { self.commands(b, word) }
            W95Etch()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background { W95.face.ignoresSafeArea() })
    }
    private func commands(_ b: TopBar, _ word: BarButton?) -> some View {
        HStack(spacing: 4) {
            if let w = word { Button(action: w.go) { Text(w.title).type(.body).lineLimit(1).padding(.horizontal, 10).frame(height: 44) }.buttonStyle(W95Press()).fixedSize() }
            if let back = b.back {
                Button(action: back) { HStack(spacing: 5) { W95Pix("back", 16); Text("Back").type(.body) }.padding(.leading, 6).padding(.trailing, 10).frame(height: 44) }.buttonStyle(W95Press()).fixedSize()
            }
            if let c = b.computer { c } else if let w = b.whose { W95Panel(text: w) } else { Spacer(minLength: 0) }
            if let i = b.items { HStack(spacing: 2) { i } }
            if let a = b.alerts {
                Button(action: a) {
                    HStack(spacing: 6) { W95Pix("alerts", 16); Text(b.waiting > 0 ? "Alerts (\(b.waiting))" : "Alerts").type(.body).lineLimit(1) }.padding(.horizontal, 10).frame(height: 44)
                }
                .buttonStyle(W95Press()).fixedSize().accessibilityLabel(b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting")
            }
            if let d = b.done { Button(action: d.go) { Text(d.title).type(.body).padding(.horizontal, 14).frame(height: 44) }.buttonStyle(W95Press()).disabled(!d.enabled).fixedSize() }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 6).padding(.vertical, 4)
    }
    /// A title bar's button: small to look at, a full finger wide.
    private func cap(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Color.clear }.buttonStyle(W95Cap(icon: icon)).accessibilityLabel(label)
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 8) {
            W95Pix("computer", 16).opacity(c.live ? 1 : 0.5).padding(.leading, 10)
            Text(c.name).type(.body).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
            if c.count > 1 { Text("\(c.index + 1) of \(c.count)").type(.footnote).fixedSize() }
            W95Glyph(.down).frame(width: 35, height: 40).background { W95Bevel(.window) }
        }
        .foregroundStyle(Color.black).padding(2).frame(height: 44).background { W95Bevel(.field, fill: .white) })
    }

    func header(_ h: Header) -> AnyView {
        // its name is in the title bar already
        guard let s = h.sentence ?? h.note, !h.quiet else { return AnyView(Color.clear.frame(height: 0)) }
        return AnyView(VStack(alignment: .leading, spacing: 2) {
            if let o = h.over { Text(o).type(.body) }
            Text(s).type(h.sentence == nil ? .body : .largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if h.sentence != nil, let n = h.note { Text(n).type(.footnote).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, self.t.pad).padding(.top, 3).frame(maxWidth: .infinity, alignment: .leading))
    }

    var railWidth: CGFloat? { 16 }
    func rail(_ r: RailLook) -> AnyView {
        AnyView(GeometryReader { g in
            let track = max(0, g.size.height - 32), long = max(16, (track * r.part).rounded()), room = max(0, track - long)
            let at = r.part >= 1 ? 0 : min(max(r.from / (1 - r.part), 0), 1)
            ZStack(alignment: .top) {
                W95Dither()
                W95Bevel(.window).frame(height: long).offset(y: 16 + (room * at).rounded())
                VStack(spacing: 0) {
                    W95Glyph(.up, dot: 1).frame(width: 16, height: 16).background { W95Bevel(.window) }
                    Spacer(minLength: 0)
                    W95Glyph(.down, dot: 1).frame(width: 16, height: 16).background { W95Bevel(.window) }
                }
            }
            .foregroundStyle(Color.black)
        })
    }

    // MARK: The pulse

    /// Always the scope's green: only the word changes.
    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.color = W95.trace; p.paper = .black; p.dotted = true; p.grid = size == .small ? nil : W95.green; p.cell = size == .heart ? 16 : 12
        p.width = size == .small ? 1.25 : 1.75; p.gap = size == .small ? 6 : size == .heart ? 14 : 12
        p.old = 1; p.dot = 0; p.ends = 0; p.base = 0.76; p.top = 0.1
        p.speed = size == .small ? 48 : size == .heart ? 96 : 84
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 5) {
            if p.clear {
                if let x = p.title { x.type(.body).foregroundStyle(Color.black).accessibilityAddTraits(.isHeader) }
                p.content
            } else { W95Group(p.title) { p.content } }
            if let n = p.note { n.type(.footnote).foregroundStyle(Color.black).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, self.t.pad))
    }
    func row(_ content: AnyView, _ place: RowPlace) -> AnyView { AnyView(W95Row(content: content, place: place)) }
    /// A list is a white well.
    func card(_ content: AnyView) -> AnyView {
        AnyView(content.environment(\.w95Box, false).frame(maxWidth: .infinity, alignment: .leading).padding(2).background { W95Bevel(.field, fill: .white) })
    }
    func box(_ content: AnyView) -> AnyView { AnyView(W95Group(side: 0) { content }) }
    func heading(_ text: String) -> AnyView {
        AnyView(Text(text.hasSuffix("?") || text.hasSuffix(":") ? text : text + ":").type(.body).foregroundStyle(Color.black).frame(maxWidth: .infinity, alignment: .leading))
    }
    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(W95Group(name: title) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: 8) { W95Pix(rows[i].icon, 16); Text(rows[i].text).type(.body.weight(i == 0 ? .bold : .regular)).fixedSize(horizontal: false, vertical: true) }
                        .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 3)
        }
        .padding(.top, 6))
    }
    func pressedRow() -> AnyView { AnyView(ZStack { Rectangle().fill(W95.lit); W95Dots() }) }

    // MARK: Controls

    /// The era had one gray for every button. A color you picked yourself still shows.
    func button(_ b: ButtonLook) -> AnyView {
        let m = ThemeModel.shared, small = b.kind == .text || b.kind == .small, by: CGFloat = b.pressed ? 1 : 0
        let own: Color? = b.kind == .main ? m.color("buttons") ?? m.color("all") : b.kind == .danger ? m.color("danger") : nil
        // Deny is the safe answer, so it has the black frame
        let first = b.answer.map { !$0 } ?? (b.kind == .main)
        var ink = AnyShapeStyle(Color.black)
        if !b.enabled { ink = AnyShapeStyle(W95.shadow) } else if let own { ink = AnyShapeStyle(ReadableOn(fill: own, ink: nil)) }
        return AnyView(b.label.type(.body).multilineTextAlignment(.center).foregroundStyle(ink)
            .shadow(color: b.enabled ? Color.clear : Color.white, radius: 0, x: 1, y: 1)
            .offset(x: by, y: by)
            .padding(.horizontal, small ? 10 : 12).padding(.vertical, small ? 5 : 8)
            .frame(minWidth: small ? 44 : 75, maxWidth: b.wide ? .infinity : nil, minHeight: small ? 36 : 46)
            .background { W95Face(down: b.pressed, main: first && b.enabled, fill: own ?? W95.face) }
            .contentShape(Rectangle().inset(by: small ? -4 : 0)))
    }

    /// There were no switches: a tick box says what's on.
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { check(on ? .on : .off, enabled: enabled) }
    var toggleLeads: Bool { true }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            W95Bevel(.field, fill: enabled ? .white : W95.face)
            if s == .some { W95Dither().padding(2) }
            if s != .off { W95Glyph(.tick).foregroundStyle(s == .on && enabled ? Color.black : W95.shadow) }
        }
        .frame(width: 24, height: 24))
    }

    /// Buttons that hold each other out, like a toolbar's.
    func choice(_ c: ChoiceLook) -> AnyView {
        let small = c.options.count > 3
        return AnyView(HStack(spacing: 0) { ForEach(c.options) { o in ChoiceButton(o) { self.held(o, small) } } }.fixedSize(horizontal: false, vertical: true))
    }
    private func held(_ o: ChoiceLook.Option, _ small: Bool) -> some View {
        let by: CGFloat = o.on ? 1 : 0, w: UIFont.Weight = o.on ? .bold : .regular
        return HStack(spacing: 6) {
            if let i = o.icon { W95Pix(IconNames.find(i).kit ?? i, 16) }
            if !o.title.isEmpty { Text(o.title).type(small ? .footnote.weight(w) : .body.weight(w)).multilineTextAlignment(.center) }
        }
        .foregroundStyle(Color.black).offset(x: by, y: by)
        .padding(.horizontal, 4).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        .background { W95Face(on: o.on) }
    }

    /// A drop-down.
    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Text(text).type(.body).lineLimit(1).padding(.leading, 8)
            W95Glyph(.down).frame(width: 32, height: 36).background { W95Bevel(.window) }
        }
        .foregroundStyle(Color.black).padding(2).background { W95Bevel(.field, fill: .white) }.padding(.vertical, 2).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 11 + (s.width - 22) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .topLeading) {
            W95Bevel(.field, fill: .black).frame(height: 4).offset(y: 16)
            HStack(spacing: 0) { ForEach(0..<11, id: \.self) { i in Rectangle().fill(Color.black).frame(width: 1, height: 4); if i < 10 { Spacer(minLength: 0) } } }.padding(.horizontal, 11).offset(y: 40)
            ZStack {
                W95Thumb().fill(Color.black)
                W95Thumb().fill(Color.white).padding(.trailing, 1).padding(.bottom, 1)
                W95Thumb().fill(W95.shadow).padding(1)
                W95Thumb().fill(W95.face).padding(.leading, 1).padding(.top, 1).padding(.trailing, 2).padding(.bottom, 2)
            }
            .frame(width: 22, height: 36).offset(x: (x - 11).rounded(), y: 1)
        }
        .frame(height: 44, alignment: .top).opacity(s.enabled ? 1 : 0.5))
    }

    func field(_ f: FieldLook) -> AnyView {
        let well = f.content.type(.body).foregroundStyle(Color.black).padding(.horizontal, 10).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background { W95Bevel(.field, fill: .white) }
        if f.icon == "search" {
            return AnyView(HStack(spacing: 8) {
                Text("Find:").type(.body).foregroundStyle(Color.black).fixedSize().accessibilityHidden(true)
                well
                W95Pix("search").frame(width: 48, height: 44).background { W95Bevel(.button) }
            })
        }
        return AnyView(HStack(spacing: 8) {
            if let i = f.icon { Icon(i).type(.body) }
            well
            if f.trouble { W95Pix("warning", 16) }
        })
    }

    func meter(_ m: Meter) -> AnyView {
        let c: Color = m.tone == .busy || m.tone == .warn ? self.t.busyText! : self.t.accent
        return AnyView(VStack(spacing: 0) {
            W95Blocks(fraction: m.fraction, color: c)
            // the small mark is where Triage speaks up
            if let k = m.mark { GeometryReader { g in Rectangle().fill(Color.black).frame(width: 1, height: 4).offset(x: (g.size.width * min(max(k, 0), 1)).rounded()) }.frame(height: 4) }
        }
        .accessibilityHidden(true))
    }
    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(W95Walk()) }
        return AnyView(W95Blocks(fraction: f, color: self.t.accent))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(W95RoundLabel(title: a.title, icon: a.icon).background { W95Face(on: a.on) }) }

    func toolTile(_ x: ToolTile) -> AnyView { AnyView(W95ToolLine(title: x.title, line: x.brief, icon: x.icon, on: x.on)) }

    func need(_ n: Need) -> AnyView {
        AnyView(W95Group {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    W95Pix(n.warm ? "warning" : n.icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.title).type(.headline).fixedSize(horizontal: false, vertical: true)
                        if !n.line.isEmpty { Text(n.line).type(.body).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                n.actions
            }
        })
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { W95Pix(f.icon) } }.frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                self.name(f).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.body).lineLimit(1).fixedSize() }
            if f.folder { W95Glyph(.right) }
        }
        .foregroundStyle(Color.black).contentShape(Rectangle()))
    }
    private func name(_ f: FileLook) -> some View {
        Text(f.name).type(.body).foregroundStyle(f.picked ? Color.white : Color.black).padding(.horizontal, 2).background { if f.picked { W95Chosen() } }.padding(.horizontal, -2)
    }
    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 5) {
            Group { if let x = f.thumb { x } else { W95Pix(f.icon, 64) } }.frame(width: 72, height: 72)
                .overlay(alignment: .topTrailing) { if f.picking { check(f.picked ? .on : .off, enabled: true) } }
            self.name(f).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: ", ")).type(.footnote).lineLimit(1)
        }
        .foregroundStyle(Color.black).padding(4).frame(maxWidth: .infinity).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(spacing: 3) { W95Panel(text: "\(value) \(unit)", bold: true).frame(width: 110); if let word { W95Panel(text: word, bold: true) } })
    }
    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Text(e.title).type(.body)
            if !e.line.isEmpty { Text(e.line).type(.footnote) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .foregroundStyle(Color.black).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(16).frame(maxWidth: .infinity, minHeight: 96)
        .background { W95Bevel(.field, fill: .white) })
    }
    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 10) {
            W95Pix(s.warm ? "warning" : "info")
            Text(s.text).type(.body).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .small)) }
        }
        .foregroundStyle(Color.black).padding(.horizontal, 10).padding(.vertical, 8).background { W95Bevel(.window) })
    }

    func dialog(_ d: DialogLook) -> AnyView {
        let grave = ["Empty", "Force", "Forget", "Delete", "Couldn"].contains { d.title.hasPrefix($0) }
        return AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Triage").font(W95.font(16, bold: true)).padding(.leading, 8)
                    Spacer(minLength: 0)
                    self.cap("close", "Close", d.close)
                }
                .frame(height: 34).foregroundStyle(self.captionInk).background(self.t.accent)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        W95Pix(grave ? "warning" : "info")
                        Text(d.title).type(.headline).fixedSize(horizontal: false, vertical: true).padding(.top, 5).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                    }
                    if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(Color.black).frame(maxWidth: .infinity, alignment: .leading) } }
                    if let f = d.fields { f }
                    DialogButtons(d.buttons).padding(.top, 4)
                }
                .padding(12)
            }
            .foregroundStyle(Color.black).padding(3).background { W95Bevel(.window) }.frame(maxWidth: 404).padding(10)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        let by: CGFloat = on ? 1 : 0
        return AnyView(label.foregroundStyle(Color.black).offset(x: by, y: by).frame(maxWidth: .infinity, maxHeight: .infinity).background { W95Face(on: on) })
    }
    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(Color.black).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).background { W95Bevel(.field) })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(W95Home(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(W95Heart(m: m)) }
    func space(_ m: SpaceModel) -> AnyView? { AnyView(W95Space(m: m)) }
    func apps(_ m: AppsModel) -> AnyView? { AnyView(W95Apps(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(W95Tools(m: m)) }
}

/// Navy, with the dotted box the keyboard drew.
struct W95Chosen: View { var body: some View { ZStack { Rectangle().fill(Skins.tokens.accent); W95Dots(color: W95.focus) } } }

private struct W95Cap: ButtonStyle {
    let icon: String
    func makeBody(configuration c: Configuration) -> some View {
        let by: CGFloat = c.isPressed ? 1 : 0
        Group { if icon == "close" { W95Glyph(.cross, dot: 1.5) } else { W95Pix(icon, 16) } }
            .foregroundStyle(Color.black).offset(x: by, y: by)
            .frame(width: 30, height: 26).background { W95Face(down: c.isPressed) }
            .frame(width: 36, height: 34).contentShape(Rectangle().inset(by: -5))
    }
}

/// The window's name, and the pulse beside it when there's room.
private struct W95Caption: View {
    let title: String, pulse: Bool
    var body: some View {
        if pulse {
            BarPulse { r, line in
                ViewThatFits(in: .horizontal) {
                    all(r, line, words: true)
                    all(r, line, words: false)
                    name
                }
            }
        } else { name }
    }
    private var name: some View {
        Text(title).font(W95.font(16, bold: true)).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
    private func all(_ r: PulseReading, _ line: @escaping (CGFloat) -> AnyView, words: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).font(W95.font(16, bold: true)).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            line(24).frame(width: 76)
            if words { Text(r.live ? "\(r.number) bpm, \(r.word)" : r.word).font(W95.font(13)).lineLimit(1).fixedSize().accessibilityHidden(true) }
        }
        .padding(.trailing, 4)
    }
}

/// The dotted line from the trunk to a page.
private struct W95Branch: View {
    let last: Bool
    var body: some View {
        GeometryReader { g in
            let mid = (g.size.height / 2).rounded(), low = last ? mid : g.size.height
            Path { p in
                p.move(to: CGPoint(x: 8.5, y: 0)); p.addLine(to: CGPoint(x: 8.5, y: low))
                p.move(to: CGPoint(x: 8.5, y: mid + 0.5)); p.addLine(to: CGPoint(x: g.size.width, y: mid + 0.5))
            }
            .stroke(W95.shadow, style: StrokeStyle(lineWidth: 1, dash: [1, 1]))
        }
        .accessibilityHidden(true)
    }
}

/// The big buttons of a handheld: a picture, and its name under it.
struct W95RoundLabel: View {
    let title: String, icon: String
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: 3) {
            W95Pix(icon).opacity(enabled ? 1 : 0.45)
            Text(title).type(.footnote).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(enabled ? Color.black : W95.shadow).padding(.horizontal, 3).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity).contentShape(Rectangle())
    }
}
struct W95ToolLine: View {
    let title: String, line: String, icon: String
    var on = false
    var body: some View {
        HStack(spacing: 10) {
            W95Pix(icon)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).type(.body)
                if !line.isEmpty { Text(line).type(.footnote.weight(on ? .bold : .regular)) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            W95Glyph(.right)
        }
        .foregroundStyle(Color.black).padding(.horizontal, 9).padding(.vertical, 5).frame(maxWidth: .infinity, minHeight: 49, alignment: .leading).contentShape(Rectangle())
    }
}
