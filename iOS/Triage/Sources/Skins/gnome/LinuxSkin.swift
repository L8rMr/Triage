import SwiftUI
import UIKit

/// Linux: Ubuntu's take on GNOME, folded to a phone. Boxed lists, plain icons, one orange button a page, and the pulse along the
/// bottom of every page, where a music player keeps "now playing". /tmp/era/gnome/SPEC.md is what it's built from.
final class LinuxSkin: Skin {
    let id = "gnome"

    let extras = [Extra(id: "feel", title: "Feel the Pulse", what: "Rest a thumb on the pulse, on any page, to feel each beat. A tap still opens Heart.")]

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        // icons are one color, and orange is never read: it's the one button, a tick, and the pulse
        t.accentText = t.ink
        t.danger = t.action; t.dangerInk = .white                    // a count
        t.track = Gnome.track; t.edge = Gnome.border
        t.shade = Gnome.shade; t.shadow = .black.opacity(0.14)
        t.radius = 12; t.pad = 16; t.inset = 14; t.gap = 20
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (28, .bold)
        case .title, .title2: return (21.5, .bold)
        case .title3: return (17, .bold)
        case .headline: return (16, .bold)
        case .body, .callout: return (16, .regular)
        case .subheadline: return (15, .regular)
        case .footnote, .caption: return (13.5, .regular)
        case .caption2: return (12, .regular)
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(self.t.bg) }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 3) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 4) {
                        TabIcon(i, side: 20)
                        Text(i.title).font(Font((Kit.font("Ubuntu", 12, .bold) ?? .systemFont(ofSize: 12, weight: .bold)) as CTFont)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(i.on ? Skins.tokens.ink : Skins.tokens.dim).frame(maxWidth: .infinity).frame(height: 50)
                    .background(i.on ? Gnome.chosen : .clear, in: RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 2)
        .background { Gnome.bar.overlay(alignment: .top) { GnomeHair() }.ignoresSafeArea(edges: .bottom) })
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(s.computers) { c in
                    ComputerRow(c) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.name).type(c.on ? .headline : .body).foregroundStyle(Skins.tokens.ink).lineLimit(1)
                            Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting…").type(.footnote).foregroundStyle(Skins.tokens.dim)
                        }
                        .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    }
                }
                Button("Switch or Pair…", action: s.more).buttonStyle(SkinButton(kind: .text)).padding(.horizontal, 12)
                GnomeHair().padding(6)
                ForEach(s.pages) { i in
                    TabButton(i) {
                        HStack(spacing: 12) {
                            Icon(i.icon, on: i.on)
                            Text(i.title)
                            Spacer(minLength: 0)
                            if i.badge > 0 { CountBadge(i.badge) }
                        }
                        .type(.body).foregroundStyle(Skins.tokens.ink).padding(.horizontal, 12).frame(minHeight: 44).background(i.on ? Gnome.chosen : .clear, in: RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
            .padding(6)
        }
        .background { self.t.sidebar.ignoresSafeArea() })
    }

    func topBar(_ b: TopBar) -> AnyView { AnyView(HeaderBar(b: b)) }

    /// The page's name goes over this one (HeaderBar), so it sits low in a full-size target.
    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 4) {
            if !c.live { Icon("warning").foregroundStyle(Color.amber) }
            Text(c.name).lineLimit(1)
            if c.count > 1 { Text("\(c.index + 1) of \(c.count)").lineLimit(1).fixedSize() }
            Icon("down")
        }
        .type(.footnote).foregroundStyle(self.t.dim).padding(.horizontal, 10).padding(.bottom, 2).frame(minWidth: 88, minHeight: 46, alignment: .bottom).contentShape(Rectangle()))
    }

    /// The page's name is in the header bar; here, only what it found.
    func header(_ h: Header) -> AnyView {
        guard h.sentence != nil || h.note != nil || h.over != nil else { return AnyView(EmptyView()) }
        return AnyView(VStack(alignment: .leading, spacing: 2) {
            if let o = h.over { Text(o).type(.body).foregroundStyle(self.t.dim) }
            if let s = h.sentence { Text(s).type(.title).foregroundStyle(self.t.ink).accessibilityAddTraits(.isHeader) }
            if let n = h.note { Text(n).type(.body).foregroundStyle(self.t.dim) }
        }
        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, self.t.pad).frame(maxWidth: .infinity, alignment: .leading))
    }

    // MARK: The pulse

    /// A pen crosses the page and each beat jumps as it's drawn, as in the Mac and PC apps' Linux. It used to be a strip sliding by with every
    /// beat already on it, and that never looked like it was beating.
    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.width = 2; p.color = Gnome.orange; p.old = 0.35; p.base = 0.77; p.dot = 1.6
        p.speed = size == .home ? 112 : size == .heart ? 125 : 70
        p.gap = size == .small ? 12 : 24; p.ends = size == .small ? 8 : 0
        p.top = size == .small ? 0.13 : 0.08
        return p
    }
    func beatBar() -> AnyView? { AnyView(NowBeating()) }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            if let x = p.title { x.type(.headline).foregroundStyle(self.t.ink) }
            if p.clear { p.content } else { self.card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).padding(.horizontal, p.clear ? 0 : 14) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, self.t.pad))
    }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 40, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : self.t.inset).padding(.vertical, place.flush ? 0 : 9)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { GnomeHair() } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).gnomeCard()) }

    func heading(_ text: String) -> AnyView {
        AnyView(Text(Gnome.caps(text)).type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading))
    }

    func pressedRow() -> AnyView { AnyView(Gnome.chosen) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(LinuxButton(b: b)) }

    func toggle(_ on: Bool, enabled: Bool) -> AnyView? {
        AnyView(Capsule().fill(on ? self.t.action : Gnome.off).frame(width: 46, height: 26)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).frame(width: 20, height: 20).shadow(color: .black.opacity(0.2), radius: 2, y: 1).padding(3) }
            .opacity(enabled ? 1 : 0.5).animation(.easeOut(duration: 0.2), value: on))
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        let r = RoundedRectangle(cornerRadius: 6)
        return AnyView(ZStack {
            if s == .off { r.strokeBorder(Gnome.off, lineWidth: 2) } else {
                r.fill(self.t.action)
                if s == .on { Icon("check").type(.footnote) } else { Capsule().frame(width: 12, height: 2.5) }
            }
        }
        .foregroundStyle(ReadableOn(fill: self.t.action, ink: self.t.actionInk)).frame(width: 24, height: 24).opacity(enabled ? 1 : 0.5))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i) }
                        if !o.title.isEmpty { Text(o.title).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .type(.headline).foregroundStyle(Skins.tokens.ink).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 38)
                    .background { if o.on { RoundedRectangle(cornerRadius: 9).fill(Gnome.active).shadow(color: .black.opacity(0.1), radius: 2, y: 1) } }
                }
            }
        }
        .padding(3).background(Gnome.chosen, in: RoundedRectangle(cornerRadius: 12)))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 8) { Text(text).type(.body).lineLimit(1); Icon("down").type(.subheadline) }.foregroundStyle(self.t.dim).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1), at = min(max(x - 14, 0), max(s.width - 28, 0))
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(Gnome.track).frame(height: 6)
            Capsule().fill(Gnome.orange).frame(width: max(6, x), height: 6)
            Capsule().fill(.white).frame(width: 28, height: 22).shadow(color: .black.opacity(0.28), radius: 2, y: 1).offset(x: at)
        }
        .opacity(s.enabled ? 1 : 0.5).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let r = RoundedRectangle(cornerRadius: 12)
        return AnyView(HStack(spacing: 10) {
            if let i = f.icon { Icon(i).type(.subheadline).foregroundStyle(self.t.ink) }
            f.content.type(.body).foregroundStyle(self.t.ink)
        }
        .padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 44).background(f.trouble ? Gnome.redGround : Gnome.chosen, in: r)
        .overlay { if f.focused { r.strokeBorder(Gnome.orangeText.opacity(0.7), lineWidth: 2) } })
    }

    func meter(_ m: Meter) -> AnyView {
        AnyView(GnomeBar(fraction: m.fraction, color: m.tone == .warn ? Color.coral : m.tone == .busy ? Color.amber : Gnome.orange, mark: m.mark))
    }
    func progress(_ fraction: Double?) -> AnyView { fraction.map { AnyView(GnomeBar(fraction: $0, color: Gnome.orange)) } ?? AnyView(Turning()) }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(GnomeRound(title: a.title, icon: a.icon, on: a.on)) }

    func toolTile(_ x: ToolTile) -> AnyView { AnyView(GnomeRow(icon: x.icon, title: x.title, line: x.brief, arrow: false)) }

    func need(_ n: Need) -> AnyView {
        AnyView(HStack(spacing: 12) {
            Icon(n.icon).foregroundStyle(n.warm ? Color.amber : self.t.ink)
            VStack(alignment: .leading, spacing: 1) {
                Text(n.title).type(.body).foregroundStyle(self.t.ink)
                if !n.line.isEmpty { Text(n.line).type(.footnote).foregroundStyle(self.t.dim) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            n.actions.environment(\.gnomePlace, .row).fixedSize()
        }
        .type(.body).padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).gnomeCard())
    }

    /// The kinds of file are the only pictures in color.
    private func kind(_ f: FileLook, _ side: CGFloat) -> some View {
        let name = IconNames.find(f.icon).kit ?? "document"
        return Group {
            if let x = f.thumb { x }
            else if let i = self.kit.art("kind-\(name)") { Image(uiImage: i).resizable().interpolation(.high).scaledToFit() }
            else { Icon(f.icon).foregroundStyle(self.t.dim) }
        }
        .frame(width: side, height: side)
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if f.picking { self.check(f.picked ? .on : .off, enabled: true) }
            self.kind(f, 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.body).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.footnote.monospacedDigit()).foregroundStyle(self.t.dim) }
        }
        .foregroundStyle(self.t.ink).contentShape(Rectangle()))
    }

    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            self.kind(f, 72).overlay(alignment: .topTrailing) { if f.picking { self.check(f.picked ? .on : .off, enabled: true).offset(x: 6, y: -6) } }
            Text(f.name).type(.footnote).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: ", ")).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(self.t.ink).padding(6).frame(maxWidth: .infinity).background(f.picked ? self.t.selection : .clear, in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(value) \(unit)").type(.largeTitle.monospacedDigit()).foregroundStyle(self.t.ink)
            if let word { Text(word).type(.body).foregroundStyle(self.t.dim) }
        }
        .lineLimit(1))
    }

    /// An empty page says what to do: a big plain icon, a title, a line, and a button.
    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 8) {
            Icon(e.icon).font(.system(size: 44)).foregroundStyle(self.t.ink).opacity(0.55).padding(.bottom, 4)
            Text(e.title).type(.title2).foregroundStyle(self.t.ink)
            if !e.line.isEmpty { Text(e.line).type(.body).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, 18).frame(maxWidth: .infinity))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        let list = VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                GnomeRow(icon: rows[i].icon, title: rows[i].text, line: "", arrow: false).padding(.horizontal, 14).padding(.vertical, 3)
                if i < rows.count - 1 { GnomeHair() }
            }
        }
        return AnyView(VStack(alignment: .leading, spacing: 10) { self.heading(title); list.gnomeCard() }.padding(.top, 12))
    }

    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 10) {
            if let i = s.icon { Icon(i) }
            Text(s.text).multilineTextAlignment(.leading).lineLimit(3).padding(.vertical, 11)
            if let a = s.action {
                Spacer(minLength: 0)
                Button(action: a.go) { Text(a.title).type(.headline).padding(.horizontal, 16).frame(minHeight: 34).background(.white.opacity(0.14), in: Capsule()).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PlainPress())
            }
        }
        .type(.subheadline).foregroundStyle(.white).padding(.leading, 18).padding(.trailing, s.action == nil ? 18 : 6).frame(minHeight: 44)
        .background { RoundedRectangle(cornerRadius: 23).fill(Gnome.toast).shadow(color: .black.opacity(0.16), radius: 4, y: 2) })
    }

    func dialog(_ d: DialogLook) -> AnyView {
        AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(spacing: 10) {
                Text(d.title).type(.title2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.body).multilineTextAlignment(.center).frame(maxWidth: .infinity) } }
                if let f = d.fields { f.padding(.top, 4) }
                DialogButtons(d.buttons).environment(\.gnomePlace, .dialog).padding(.top, 14)
            }
            .foregroundStyle(self.t.ink).padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 24).frame(maxWidth: 424)
            .background { RoundedRectangle(cornerRadius: 18).fill(Gnome.dialog).shadow(color: .black.opacity(0.2), radius: 12, y: 2) }
            .padding(20)
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(on ? AnyShapeStyle(ReadableOn(fill: self.t.action, ink: self.t.actionInk)) : AnyShapeStyle(self.t.ink))
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(on ? self.t.action : Gnome.chosen, in: RoundedRectangle(cornerRadius: 6))
            .overlay { if locked { RoundedRectangle(cornerRadius: 6).strokeBorder(self.t.ink, lineWidth: 2) } })
    }

    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(self.t.dim).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).gnomeCard())
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(LinuxHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(LinuxHeart(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(LinuxTools(m: m)) }
}

// MARK: - Its colors and small parts

@MainActor enum Gnome {
    private static func c(_ k: String, _ light: UInt32, _ dark: UInt32) -> Color { Kit.of("gnome").color(k) ?? Palette.duo(light, dark) }
    static let border = c("border", 0xE0E0E1, 0x43434A), chosen = c("chosen", 0xE6E6E7, 0x38383C), track = c("track", 0xDCDCDD, 0x43434A), off = c("checkOff", 0x85858A, 0x909094)
    static let pressed = c("buttonDown", 0xC0C0C1, 0x646466), shade = c("shade", 0xBEBEBF, 0x111113), redGround = c("warnBg", 0xF6DCDD, 0x40262A)
    static let bar = c("headerBar", 0xFFFFFF, 0x2E2E32), dialog = c("dialog", 0xFAFAFB, 0x36363A), toast = c("toast", 0x505053, 0x505053), active = Palette.duo(0xFFFFFF, 0x55555B)
    static let orange = c("orange", 0xE95420, 0xE95420), orangeText = c("orangeText", 0xB93D10, 0xFF9C5B)
    /// Each vital keeps its color everywhere. It names the thing, not how it's doing.
    static func vital(_ id: String) -> Color {
        switch id {
        case "storage", "disk": c("storage", 0x1B7F91, 0x4FB3C6)
        case "memory", "mem": c("memory", 0x9141AC, 0xC061CB)
        case "battery": c("battery", 0x1F8A54, 0x33D17A)
        case "thermal": c("heat", 0x8A5A33, 0xCDAB8F)
        case "cpu": c("processor", 0x1C71D8, 0x62A0EA)
        default: orange
        }
    }
    static func icon(_ id: String) -> String { ["disk": "storage", "mem": "memory", "thermal": "sensors", "cpu": "processor"][id] ?? id }
    /// "What Triage can see in it" as this platform writes a title: "What Triage Can See in It".
    static func caps(_ s: String) -> String {
        let low: Set<String> = ["a", "an", "and", "as", "at", "by", "for", "in", "of", "on", "or", "the", "to"], w = s.split(separator: " ").map(String.init)
        return w.enumerated().map { i, x in i > 0 && i < w.count - 1 && low.contains(x) ? x : x.prefix(1).uppercased() + x.dropFirst() }.joined(separator: " ")
    }
}

/// The line between rows, and between areas.
struct GnomeHair: View { var body: some View { Rectangle().fill(Skins.tokens.line).frame(height: 1).accessibilityHidden(true) } }

extension View {
    func gnomeCard() -> some View {
        let r = RoundedRectangle(cornerRadius: 12)
        return clipShape(r).background { r.fill(Skins.tokens.surface).shadow(color: .black.opacity(0.08), radius: 2, y: 1).overlay(r.strokeBorder(.black.opacity(0.04))) }
    }
}

enum GnomePlace { case page, row, dialog }
private struct GnomePlaceKey: EnvironmentKey { static let defaultValue = GnomePlace.page }
extension EnvironmentValues { var gnomePlace: GnomePlace { get { self[GnomePlaceKey.self] } set { self[GnomePlaceKey.self] = newValue } } }

/// One orange button a page; the rest are gray. An AI's two answers are both gray, because orange would be advice.
private struct LinuxButton: View {
    let b: ButtonLook
    @Environment(\.gnomePlace) private var place
    var body: some View {
        let t = Skins.tokens
        switch b.kind {
        case .text:
            b.label.type(.headline).foregroundStyle(b.destructive ? Color.coral : t.ink).opacity(!b.enabled ? 0.5 : b.pressed ? 0.6 : 1).frame(minHeight: 44).contentShape(Rectangle())
        case .small:
            b.label.type(.headline).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(b.destructive ? Color.coral : t.ink).padding(.horizontal, 12).frame(minHeight: 38)
                .background(b.pressed ? Gnome.pressed : b.destructive ? Gnome.redGround : Gnome.chosen, in: RoundedRectangle(cornerRadius: 12)).opacity(b.enabled ? 1 : 0.5).contentShape(Rectangle().inset(by: -3))
        default:
            let main = b.kind == .main && b.answer == nil, red = b.kind == .danger || b.destructive
            let ground = main ? t.action : red ? Gnome.redGround : Gnome.chosen
            b.label.type(.headline).multilineTextAlignment(.center)
                .foregroundStyle(main ? AnyShapeStyle(ReadableOn(fill: t.action, ink: t.actionInk)) : AnyShapeStyle(red ? Color.coral : t.ink))
                .padding(.horizontal, place == .page ? 24 : 14).padding(.vertical, 9).frame(maxWidth: b.wide && place != .row ? .infinity : nil, minHeight: place == .page ? 50 : 44)
                .background { shape.fill(ground).overlay { if b.pressed { shape.fill(.black.opacity(0.16)) } } }
                .opacity(b.enabled ? 1 : 0.5).contentShape(Rectangle())
        }
    }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: place == .page ? 25 : 12) }
}

struct GnomeRound: View {
    let title: String, icon: String
    var on = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: 6) {
            Icon(icon, on: on).font(.system(size: 19)).foregroundStyle(Skins.tokens.ink).frame(width: 56, height: 56).background(on ? Gnome.pressed : Gnome.chosen, in: Circle())
            Text(title).type(.footnote.weight(.medium)).foregroundStyle(Skins.tokens.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
        }
        .opacity(enabled ? 1 : 0.5).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}

/// A row of a boxed list.
struct GnomeRow: View {
    let icon: String, title: String, line: String
    var arrow = true
    var body: some View {
        let t = Skins.tokens
        HStack(spacing: 14) {
            Icon(icon).type(.body).foregroundStyle(t.ink).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).type(.body).foregroundStyle(t.ink)
                if !line.isEmpty { Text(line).type(.footnote).foregroundStyle(t.dim) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if arrow { Icon("forward").type(.footnote).foregroundStyle(t.ink).opacity(0.75) }
        }
        .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading).contentShape(Rectangle())
    }
}

struct GnomeBar: View {
    let fraction: Double, color: Color
    var mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Gnome.track)
                Capsule().fill(color).frame(width: max(6, g.size.width * min(max(fraction, 0), 1)))
                if let k = mark { Rectangle().fill(Skins.tokens.ink).frame(width: 2, height: 10).offset(x: g.size.width * k - 1) }
            }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

/// How long isn't known: a ring that turns.
private struct Turning: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(paused: still)) { c in
            Circle().trim(from: 0, to: 0.7).stroke(Skins.tokens.dim, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360))
        }
        .frame(width: 18, height: 18).accessibilityLabel("Working")
    }
}

// MARK: - The header bar, and the bar along the bottom

private struct HeaderBar: View {
    let b: TopBar
    var body: some View {
        let t = Skins.tokens
        Group(subviews: b.items ?? AnyView(EmptyView())) { items in
            let side = CGFloat(items.count + (b.help == nil ? 0 : 1)) * 44 + 8
            HStack(spacing: 0) {
                if let c = b.close { Button(c.title, action: c.go).buttonStyle(SkinButton(kind: .text)).padding(.leading, 12).fixedSize() }
                else if let back = b.back { BarIcon("back", "Back", back) }
                if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
                Spacer(minLength: 0)
                items
                if let h = b.help { BarIcon("help", "Help", h) }
                if let d = b.done { Button(d.title, action: d.go).buttonStyle(SkinButton(kind: .main, wide: false)).environment(\.gnomePlace, .row).disabled(!d.enabled).fixedSize().padding(.leading, 6).padding(.trailing, 4) }
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .overlay {
                Group {
                    if let c = b.computer {
                        c.overlay(alignment: .top) { name.fixedSize().padding(.top, 3).allowsHitTesting(false) }
                    } else {
                        VStack(spacing: 0) {
                            name
                            if let w = b.whose { Text(w).type(.footnote).foregroundStyle(t.dim) }
                        }
                        .lineLimit(1).truncationMode(.middle).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    }
                }
                .padding(.horizontal, b.close != nil || b.done != nil ? 104 : max(side, 52))
            }
        }
        .foregroundStyle(t.ink).padding(.horizontal, 6).padding(.vertical, 3)
        .background { t.bg.ignoresSafeArea() }
    }
    private var name: some View { Text(b.title).type(.headline).foregroundStyle(Skins.tokens.ink) }
}

/// Now beating: the same quiet bar on every page that doesn't draw the pulse large. It steps aside for the keyboard.
private struct NowBeating: View {
    @Environment(\.openHeart) private var open
    @State private var typing = false
    var body: some View {
        Group {
            if !typing {
                BarPulse { r, line in
                    HStack(spacing: 10) {
                        Button(action: open) {
                            HStack(spacing: 6) {
                                Text(r.live ? "\(r.number) bpm" : "No reading").type(.headline.monospacedDigit()).foregroundStyle(Skins.tokens.ink)
                                if r.live { Text(r.word).type(.body).foregroundStyle(r.bpm >= 140 ? Color.amber : Skins.tokens.dim) }
                                Icon("up").type(.footnote).foregroundStyle(Skins.tokens.dim).padding(.leading, 4)
                            }
                            .lineLimit(1).fixedSize().frame(minHeight: 53).contentShape(Rectangle())
                        }
                        .buttonStyle(PlainPress()).accessibilityHidden(true)
                        line(53)
                    }
                    .padding(.leading, 16).frame(height: 53).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .padding(.top, 1).background { Gnome.bar.overlay(alignment: .top) { GnomeHair() }.ignoresSafeArea(edges: .bottom) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}
