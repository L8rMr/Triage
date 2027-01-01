import SwiftUI
import UIKit

// MARK: - Around the pages: glass tabs, the bar, and the sidebar

struct ClassicShell: View {
    let s: Shell
    var body: some View {
        if s.wide {
            HStack(spacing: 0) {
                if !s.full { ClassicSide(s: s.sidebar).frame(width: 276) }
                s.page(0).frame(maxWidth: .infinity)
            }
        } else { GeometryReader { g in phone(g.safeAreaInsets.bottom) } }
    }

    private func phone(_ safe: CGFloat) -> some View {
        let lift: CGFloat = safe > 0 ? 20 : 10, shown = !s.typing && !s.full
        return ZStack(alignment: .bottom) {
            s.page(shown ? 58 + lift - safe + 8 : 0)
            if shown {
                ClassicTabs(tabs: s.tabs).padding(.horizontal, 21).padding(.bottom, lift - safe).padding(.top, 28)
                    .background { ClassicFade(from: .top, solid: 1).padding(.bottom, -safe) }
            }
        }
    }
}

/// The page fading out at an edge of the screen. `solid`: how far down it's all page.
struct ClassicFade: View {
    let from: UnitPoint
    let solid: Double
    var body: some View {
        let bg = Skins.tokens.bg
        LinearGradient(stops: [.init(color: bg.opacity(0), location: 0), .init(color: bg.opacity(solid < 1 ? 1 : 0.9), location: solid)], startPoint: from, endPoint: from == .top ? .bottom : .top)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// iOS's own glass, as the old bars had it.
struct ClassicGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @ObservedObject private var theme = ThemeModel.shared
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        let t = Skins.tokens
        if solid || contrast == .increased || !theme.invert.isEmpty {         // glass isn't turned over with the rest
            content.background(t.surface, in: shape).overlay(shape.strokeBorder(contrast == .increased ? t.dim : t.edge, lineWidth: 1))
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape).overlay(shape.strokeBorder(t.edge.opacity(0.7), lineWidth: 0.5))
        }
    }
}

/// Filled icons with a small word under each, in one floating capsule. The one you're on sits in a darker well.
struct ClassicTabs: View {
    let tabs: [TabItem]
    private static let well = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0, alpha: 0.36) : UIColor(white: 0, alpha: 0.08) })
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 2) {
                        Image(systemName: ClassicSkin.symbol(i.icon)).font(.system(size: 21, weight: .medium)).frame(height: 27)
                            .overlay(alignment: .topTrailing) { if i.badge > 0 { CountBadge(i.badge).offset(x: 11, y: -5) } }
                        Text(i.title).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(i.on ? Color.phosphor : Color.ink).frame(maxWidth: .infinity).frame(height: 50)
                    .background { if i.on { Capsule().fill(Self.well) } }
                }
            }
        }
        .padding(4).modifier(ClassicGlass(shape: Capsule()))
    }
}

// MARK: The bar

/// Which pages' big titles have scrolled away: the bar says those names itself, as iOS's did.
@MainActor final class ClassicTitles: ObservableObject {
    static let shared = ClassicTitles()
    @Published private(set) var gone: Set<String> = []
    func say(_ title: String, seen: Bool) {
        guard seen == gone.contains(title) else { return }
        if seen { gone.remove(title) } else { gone.insert(title) }
    }
}

struct ClassicBar: View {
    let b: TopBar
    @ObservedObject private var titles = ClassicTitles.shared
    /// The page says its own name in big letters until it's scrolled away. A page with no header is named here.
    private var named: Bool { !b.pulse || titles.gone.contains(b.title) }

    var body: some View {
        Group {
            if b.computer == nil { MiddleBar { HStack(spacing: 0) { leading }; middle; HStack(spacing: 8) { trailing } } } else { HStack(spacing: 8) { leading; withComputer; HStack(spacing: 8) { trailing }.fixedSize().layoutPriority(2) } }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)          // iOS's own bars don't grow either
        .foregroundStyle(Color.ink).padding(.horizontal, 16).padding(.top, b.close != nil ? 14 : 2).padding(.bottom, 6).frame(minHeight: 52)
        .background { ClassicFade(from: .bottom, solid: 0.45).padding(.bottom, -8).ignoresSafeArea() }
    }

    @ViewBuilder private var leading: some View {
        if let c = b.close { words(c) }
        else if let back = b.back { BarIcon("back", "Back", back).foregroundStyle(Color.ink).modifier(ClassicGlass(shape: Circle())) }
    }
    @ViewBuilder private var withComputer: some View {
            if let c = b.computer {
                c.layoutPriority(1)
                // the page's name fits beside a short computer name, and steps aside for a long one
                ViewThatFits(in: .horizontal) {
                    Text(named ? b.title : "").type(.headline).lineLimit(1).fixedSize().padding(.leading, 4).accessibilityAddTraits(.isHeader)
                    Color.clear.frame(width: 0, height: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
    }

    private var middle: some View {
        VStack(spacing: 0) {
            if named { Text(b.title).type(.headline).lineLimit(1).accessibilityAddTraits(.isHeader) }
            if let w = b.whose { Text(w).type(.caption2).foregroundStyle(Color.quiet).lineLimit(1) }
        }
    }

    @ViewBuilder private var trailing: some View {
        if b.items != nil || b.alerts != nil || b.help != nil {
            HStack(spacing: 0) {
                if let i = b.items { HStack(spacing: 0) { i }.foregroundStyle(Color.phosphor).padding(.leading, 7) }          // words among them need room at the pill's end
                if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a).foregroundStyle(b.waiting == 0 ? Color.quiet : Color.phosphor) }
                if let h = b.help { BarIcon("help", "Help", h).foregroundStyle(Color.quiet) }
            }
            .frame(minWidth: 44, minHeight: 44).modifier(ClassicGlass(shape: Capsule()))
        }
        if let d = b.done { words(d, heavy: true) }
    }

    private func words(_ x: BarButton, heavy: Bool = false) -> some View {
        Button(action: x.go) {
            Text(x.title).type(heavy ? .headline : .body).foregroundStyle(x.enabled ? Color.phosphor : Color.hint).lineLimit(1)
                .padding(.horizontal, 15).frame(minHeight: 44).contentShape(Capsule())
        }
        .buttonStyle(PlainPress()).disabled(!x.enabled).fixedSize().modifier(ClassicGlass(shape: Capsule()))
    }
}

/// The computer you're on, with its live pulse right in the title.
struct ClassicName: View {
    let c: ComputerName
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: W.symbol)
            Text(c.name).lineLimit(1)
            if c.live { BarPulse { r, _ in Text(r.number).foregroundStyle(r.color) } } else { Circle().fill(Color.amber).frame(width: 8, height: 8) }
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
            if c.count > 1 {
                HStack(spacing: 3) { ForEach(0..<c.count, id: \.self) { i in Circle().fill(i == c.index ? Color.phosphor : Color.quiet.opacity(0.4)).frame(width: 5, height: 5) } }
            }
        }
        .type(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Color.phosphor)
        .padding(.horizontal, 13).frame(minHeight: 44).modifier(ClassicGlass(shape: Capsule()))
    }
}

// MARK: The top of a page

/// The name in big letters with the heart pill beside it, then what the page found.
struct ClassicHead: View {
    let h: Header
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let r = h.pulse {
                if h.quiet {
                    HStack(spacing: 8) { Text(h.title).type(.subheadline).foregroundStyle(Color.quiet).lineLimit(1); Spacer(minLength: 8); ClassicPill(r: r, line: h.line) }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { title.lineLimit(1).fixedSize(); Spacer(minLength: 0); ClassicPill(r: r, line: h.line) }
                        VStack(alignment: .leading, spacing: 2) { title.fixedSize(horizontal: false, vertical: true); ClassicPill(r: r, line: h.line) }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onAppear { ClassicTitles.shared.say(h.title, seen: true) }
                    .onScrollVisibilityChange(threshold: 0.3) { v in ClassicTitles.shared.say(h.title, seen: v) }
                }
            }
            if let s = h.quiet || h.pulse == nil ? h.sentence : h.underTitle { Text(s).type(.body).fixedSize(horizontal: false, vertical: true) }
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Color.ink).padding(.horizontal, Skins.tokens.pad).frame(maxWidth: .infinity, alignment: .leading)
    }
    private var title: some View { Text(h.bigTitle).type(.largeTitle).accessibilityAddTraits(.isHeader) }
}

/// A tiny line and the number, on every page. It opens Heart.
struct ClassicPill: View {
    let r: PulseReading
    let line: (CGFloat) -> AnyView
    @Environment(\.openHeart) private var open
    @Environment(\.wideShell) private var wide
    var body: some View {
        Button(action: open) {
            HStack(spacing: 6) {
                line(20).frame(width: 46).allowsHitTesting(false)
                Text(r.number).type(.footnote.weight(.bold).monospaced())
                if wide { Text(ClassicWords.status(r)).type(.footnote).opacity(0.85) }
            }
            .foregroundStyle(r.color).lineLimit(1).fixedSize()
            .padding(.leading, 9).padding(.trailing, 11).frame(minHeight: 32)
            .background(r.color.opacity(0.12), in: Capsule()).overlay(Capsule().strokeBorder(r.color.opacity(0.35), lineWidth: 1))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(r.live ? "Heart, \(r.number) beats per minute, \(ClassicWords.status(r).lowercased())" : "Heart, no reading")
        .accessibilityHint("Opens Heart").accessibilityAddTraits(.isButton).accessibilityAction { open() }
    }
}

enum ClassicWords {
    /// What this look has always called it.
    static func status(_ r: PulseReading) -> String {
        guard r.live else { return "No signal" }
        return r.bpm < 80 ? "Resting" : r.bpm < 100 ? "Active" : r.bpm < 140 ? "Busy" : "Working hard"
    }
}

// MARK: iPad, and the open Duo

/// The computers with their heart rates, then every page.
struct ClassicSide: View {
    let s: Sidebar
    var body: some View {
        let t = Skins.tokens, shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                Text("Triage").type(.title).padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
                Text("Computers").type(.subheadline.weight(.semibold)).foregroundStyle(t.dim).padding(.horizontal, 12).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
                ForEach(s.computers) { c in ComputerRow(c) { computer(c) } }
                Button(action: s.more) {
                    HStack(spacing: 10) { Image(systemName: "ellipsis.circle").frame(width: 26); Text("Switch or pair…") }
                        .type(.subheadline).foregroundStyle(t.dim).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(PlainPress()).padding(.bottom, 12)
                ForEach(s.pages) { i in TabButton(i) { page(i) } }
            }
            .padding(10)
        }
        .foregroundStyle(t.ink).background(t.sidebar, in: shape).clipShape(shape).overlay(shape.strokeBorder(t.line, lineWidth: 1)).padding(8)
    }

    private func computer(_ c: Sidebar.Computer) -> some View {
        HStack(spacing: 10) {
            Image(systemName: c.pc ? "pc" : "laptopcomputer").foregroundStyle(c.on ? Color.phosphor : Color.quiet).frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(c.name).type(.subheadline.weight(c.on ? .semibold : .regular)).lineLimit(1)
                if let b = c.bpm {
                    let r = PulseReading(bpm: b, live: true)
                    Text("\(r.number) bpm, \(ClassicWords.status(r))").type(.caption.monospacedDigit()).foregroundStyle(r.color)
                } else { Text("Reconnecting…").type(.caption).foregroundStyle(Color.quiet) }
            }
            Spacer(minLength: 4)
            if c.on { Image(systemName: "checkmark").type(.footnote.weight(.semibold)).foregroundStyle(Color.phosphor) }
        }
        .padding(.horizontal, 12).padding(.vertical, 4).frame(minHeight: 50)
    }

    private func page(_ i: TabItem) -> some View {
        let t = Skins.tokens
        return HStack(spacing: 10) {
            Image(systemName: i.pane == .help ? "questionmark.circle.fill" : ClassicSkin.symbol(i.icon)).foregroundStyle(i.on ? t.selectionInk : Color.phosphor).frame(width: 26)
            Text(i.title).foregroundStyle(i.on ? t.selectionInk : t.ink)
            Spacer(minLength: 0)
            if i.badge > 0 { CountBadge(i.badge) }
        }
        .type(.body).padding(.horizontal, 12).frame(minHeight: 46)
        .background(i.on ? t.selection : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
