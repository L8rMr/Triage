import SwiftUI

/// Whether the big pulse is on the page you're looking at. The small player steps aside for it.
@MainActor final class AppleStage: ObservableObject {
    static let shared = AppleStage()
    struct Big: Equatable { let heart: Bool; var seen: Bool }
    @Published fileprivate(set) var up: [UUID: Big] = [:]
    /// Home's tabs were asked for while its pulse is scrolled away.
    @Published var tabs = false
}
/// On the part of a page that holds its big pulse.
struct AppleBig: ViewModifier {
    var heart = false
    @State private var id = UUID()
    @State private var seen = true
    func body(content: Content) -> some View {
        content
            .onAppear { AppleStage.shared.up[id] = .init(heart: heart, seen: heart || seen) }
            .onDisappear { AppleStage.shared.up[id] = nil }
            .onScrollVisibilityChange(threshold: 0.3) { v in
                guard !heart else { return }
                seen = v
                if AppleStage.shared.up[id] != nil { AppleStage.shared.up[id] = .init(heart: false, seen: v) }
                if v { AppleStage.shared.tabs = false }
            }
    }
}

struct AppleShell: View {
    let s: Shell
    @ObservedObject private var stage = AppleStage.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.dynamicTypeSize) private var type

    private enum Foot { case tabs, player, small }
    private var foot: Foot {
        if s.tabs.first(where: \.on)?.pane == .remote { return .tabs }       // Remote has its own
        guard let big = stage.up.values.first else { return .player }
        if big.heart || big.seen { return .tabs }
        return stage.tabs || spoken || type >= .accessibility1 ? .player : .small
    }

    var body: some View {
        if s.wide {
            HStack(spacing: 0) {
                if !s.full { AppleSide(s: s.sidebar, pulse: s.pulse, line: s.line, open: s.openHeart).frame(width: 264) }
                s.page(0).frame(maxWidth: .infinity)
            }
        } else { GeometryReader { g in phone(g.safeAreaInsets.bottom, foot) } }
    }

    private func phone(_ safe: CGFloat, _ now: Foot) -> some View {
        let lift: CGFloat = safe > 0 ? 21 : 10, shown = !s.typing && !s.full
        let tall: CGFloat = now == .tabs ? 62 : now == .player ? 120 : 50
        return ZStack(alignment: .bottom) {
            s.page(shown ? tall + lift - safe + 8 : 0)
            if shown {
                VStack(spacing: 8) {
                    if now == .small { small } else {
                        if now == .player { player.transition(.opacity) }
                        AppleTabs(tabs: s.tabs)
                    }
                }
                .padding(.horizontal, 21).padding(.bottom, lift).padding(.top, 40)
                .background { fade }
                .animation(still ? nil : .snappy(duration: 0.3), value: now)
                .ignoresSafeArea(.container, edges: .bottom)
            }
        }
    }

    private var fade: some View {
        let bg = Skins.tokens.bg
        return LinearGradient(stops: [.init(color: bg.opacity(0), location: 0), .init(color: bg.opacity(0.9), location: 0.6), .init(color: bg, location: 1)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
    }

    /// The pulse, like the song that's playing.
    private var player: some View {
        let t = Skins.tokens
        return HStack(spacing: 10) {
            if let i = Kit.of("apple").icon("appmark") { Image(uiImage: i).resizable().scaledToFit().frame(width: 32, height: 32).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 0) {
                Text(s.pulse.live ? s.pulse.word : "No signal").type(.subheadline.weight(.semibold))
                if let c = s.sidebar.computers.first(where: \.on) { Text(c.name).type(.caption2).foregroundStyle(t.dim) }
            }
            .lineLimit(1).fixedSize().accessibilityHidden(true)
            s.line(32)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(s.pulse.number).type(.headline.monospacedDigit())
                Text("bpm").type(.caption.weight(.medium)).foregroundStyle(t.dim)
            }
            .fixedSize().accessibilityHidden(true)
        }
        .foregroundStyle(t.ink).padding(.leading, 9).padding(.trailing, 18).frame(height: 50).contentShape(Capsule())
        .onTapGesture(perform: s.openHeart).dynamicTypeSize(...DynamicTypeSize.xLarge).modifier(AppleGlass(shape: Capsule()))
    }

    /// Scrolled down on Home: the tab you're on, and the pulse beside it.
    private var small: some View {
        let t = Skins.tokens
        return HStack(spacing: 8) {
            if let i = s.tabs.first(where: \.on) {
                Button { stage.tabs = true } label: { AppleTabArt(name: i.icon).foregroundStyle(Color.phosphor).frame(width: 50, height: 50).contentShape(Circle()) }
                    .buttonStyle(PlainPress()).modifier(AppleGlass(shape: Circle())).accessibilityLabel("Show the tabs")
            }
            HStack(spacing: 10) {
                s.line(32)
                Text(s.pulse.live ? "\(s.pulse.word), \(s.pulse.number) bpm" : "No signal").type(.subheadline.weight(.semibold).monospacedDigit()).lineLimit(1).fixedSize().accessibilityHidden(true)
            }
            .foregroundStyle(t.ink).padding(.horizontal, 16).frame(height: 50).contentShape(Capsule()).onTapGesture(perform: s.openHeart)
            .dynamicTypeSize(...DynamicTypeSize.xLarge).modifier(AppleGlass(shape: Capsule()))
        }
    }
}

/// The filled drawings, all five from one set.
private struct AppleTabArt: View {
    let name: String
    var body: some View {
        if let i = Kit.of("apple").icon(name, on: true) { Image(uiImage: i).resizable().scaledToFit().frame(width: 27, height: 27) } else { Icon(name) }
    }
}
private struct AppleTabs: View {
    let tabs: [TabItem]
    var body: some View {
        let t = Skins.tokens
        HStack(spacing: 0) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 1) {
                        AppleTabArt(name: i.icon).overlay(alignment: .topTrailing) { if i.badge > 0 { CountBadge(i.badge).offset(x: 9, y: -4) } }
                        Text(i.title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(i.on ? Color.phosphor : t.ink).frame(maxWidth: .infinity).frame(height: 54)
                    .background(i.on ? t.selection : .clear, in: Capsule())
                }
            }
        }
        .padding(4).modifier(AppleGlass(shape: Capsule()))
    }
}

/// The top: round glass buttons over a page that fades out beneath them.
struct AppleBar: View {
    let b: TopBar
    var body: some View {
        let t = Skins.tokens
        Group {
            if b.computer == nil && !b.root {
                MiddleBar {
                    HStack(spacing: 0) { leading }
                    VStack(spacing: 0) {
                        Text(b.title).type(.headline).lineLimit(1)
                        if let w = b.whose { Text(w).type(.caption2).foregroundStyle(t.dim).lineLimit(1) }
                    }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    HStack(spacing: 8) { trailing }
                }
            } else { HStack(spacing: 8) { leading; if let c = b.computer { c }; Spacer(minLength: 0); trailing } }
        }
        .foregroundStyle(t.ink).padding(.horizontal, 16).padding(.top, b.close != nil ? 14 : 2).padding(.bottom, 8).frame(minHeight: 54)
        .background {
            LinearGradient(stops: [.init(color: t.bg, location: 0.55), .init(color: t.bg.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -10).ignoresSafeArea().allowsHitTesting(false)
        }
    }

    @ViewBuilder private var leading: some View {
        if let c = b.close { words(c) } else if let back = b.back { BarIcon("back", "Back", back).modifier(AppleGlass(shape: Circle())) }
    }
    @ViewBuilder private var trailing: some View {
        // a sheet covers the player, so its own small line is here
        if b.pulse && b.close != nil && b.done == nil && b.items == nil && b.help == nil {
            BarPulse { r, line in
                HStack(spacing: 6) { line(20).frame(width: 44); Text(r.number).type(.subheadline.weight(.semibold).monospacedDigit()).accessibilityHidden(true) }
            }
        }
        if b.items != nil || b.alerts != nil || b.help != nil {
            HStack(spacing: 0) {
                if let i = b.items { HStack(spacing: 0) { i } }
                if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
                if let h = b.help { BarIcon("help", "Help", h) }
            }
            .frame(minWidth: 44, minHeight: 44).modifier(AppleGlass(shape: Capsule()))
        }
        if let d = b.done { words(d, main: true) }
    }
    private func words(_ x: BarButton, main: Bool = false) -> some View {
        Button(action: x.go) {
            Text(x.title).type(.callout.weight(main ? .semibold : .medium)).foregroundStyle(!x.enabled ? Color.hint : main ? Color.phosphor : Color.ink)
                .lineLimit(1).padding(.horizontal, 15).frame(minHeight: 44).contentShape(Capsule())
        }
        .buttonStyle(PlainPress()).disabled(!x.enabled).fixedSize().modifier(AppleGlass(shape: Capsule()))
    }
}

/// iPad and the open Duo: the map, on glass, with the pulse at its foot.
struct AppleSide: View {
    let s: Sidebar
    var pulse: PulseReading? = nil
    var line: (CGFloat) -> AnyView = { _ in AnyView(EmptyView()) }
    var open: () -> Void = {}
    var body: some View {
        VStack(spacing: 0) {
            ScrollView { VStack(alignment: .leading, spacing: 2) { computers; pages }.padding(10) }
            if let p = pulse {
                VStack(alignment: .leading, spacing: 2) {
                    line(36)
                    Text(p.live ? "\(p.word), \(p.number) bpm" : "No signal").type(.subheadline.weight(.semibold).monospacedDigit()).accessibilityHidden(true)
                }
                .padding(14).contentShape(Rectangle()).onTapGesture(perform: open)
            }
        }
        .foregroundStyle(Color.ink).modifier(AppleGlass(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))).padding(8)
    }
    @ViewBuilder private var computers: some View {
        ForEach(s.computers) { c in
            ComputerRow(c) {
                HStack(spacing: 10) {
                    Circle().fill(c.live ? Color.phosphor : Color.hint).frame(width: 9, height: 9)
                    Text(c.name).type(.headline).lineLimit(1)
                    Spacer(minLength: 0)
                    if c.on && s.computers.count > 1 { Icon("check").type(.footnote).foregroundStyle(Color.phosphor) }
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
            }
        }
        Button(action: s.more) { Text("Switch or pair…").type(.subheadline).foregroundStyle(Color.quiet).padding(.horizontal, 12).frame(minHeight: 44) }.buttonStyle(.plain).padding(.bottom, 8)
    }
    private var pages: some View {
        ForEach(s.pages) { i in
            TabButton(i) {
                HStack(spacing: 12) {
                    Icon(i.icon).type(.body).frame(width: 26)
                    Text(i.title).type(.body.weight(i.on ? .semibold : .regular))
                    Spacer(minLength: 0)
                    if i.badge > 0 { CountBadge(i.badge) }
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(i.on ? Skins.tokens.selection : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }
}
