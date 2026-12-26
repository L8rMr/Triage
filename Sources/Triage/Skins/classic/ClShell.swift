import SwiftUI
import AppKit

/// The bar across the top, the rail at the left, and the page.
struct ClShell: View {
    let parts: ShellParts
    var body: some View {
        VStack(spacing: 0) {
            ClBar()
            HStack(spacing: 0) { ClRail(); parts.page }
        }
        .ignoresSafeArea(edges: .top)
    }
}

// MARK: - The bar

private struct ClBar: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var store = ThemeStore.shared
    @State private var wide: CGFloat = 0
    /// What the first Triage said in its search field. A window too narrow for it says the short one.
    private static let long = "Search files, or type what you want: \u{201C}free up space\u{201D}, \u{201C}100 usd to eur\u{201D}"

    var body: some View {
        let roomy = min(620, wide - 460 * Cl.grow) >= 550 * Cl.grow
        ZStack {
            DragArea()
            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    arrow("chevron.left", model.canGoBack, "Back (⌘[)") { model.goBack() }
                    arrow("chevron.right", model.canGoForward, "Forward (⌘])") { model.goForward() }
                }
                .padding(2).background(Theme.ink.opacity(0.06), in: Capsule())
                InlineSearchField(engine: model.search, placeholder: roomy ? Self.long : SearchWords.hint, size: 14, focusToken: model.searchFocus) { model.route = .search }
                    .environment(\.clTall, true).frame(maxWidth: 620)
                Spacer(minLength: 8)
                ClPill()
                ClBell()
                Button { model.showHelp = true } label: { ClRound(symbol: "questionmark") }.buttonStyle(.plain).iconHelp("How to use Triage (⌘?)")
            }
            .padding(.leading, 84).padding(.trailing, 16)
        }
        .frame(height: 52.d)
        .background { GeometryReader { g in Color.clear.onAppear { wide = g.size.width }.onChange(of: g.size.width) { _, w in wide = w } } }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }

    private func arrow(_ symbol: String, _ on: Bool, _ help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.ui(size: 11, weight: .bold)).frame(width: 24, height: 22).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(on ? Theme.ink : Theme.ink2.opacity(0.45)).disabled(!on).iconHelp(help)
    }
}

/// The heart, on every page: a tiny line, the bpm, and its word.
private struct ClPill: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let c = Beats.color(monitor.bpm)
        Button { model.route = .heart } label: {
            HStack(spacing: 8) {
                PulseLine(bpm: monitor.bpm, color: c, place: .chip).frame(width: 56, height: 18)
                Text("\(Int(monitor.bpm.rounded())) bpm").font(.ui(size: 13, weight: .semibold, design: .monospaced))
                Text(Cl.word(monitor.bpm)).font(.ui(size: 11))
            }
            .foregroundStyle(c).fixedSize()
            .padding(.horizontal, 12).frame(height: 34.d)
            .background(c.opacity(0.12), in: Capsule()).overlay(Capsule().strokeBorder(c.opacity(0.3), lineWidth: 1)).contentShape(Capsule())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
    }
}

private struct ClRound: View {
    let symbol: String
    var on = false
    @State private var hover = false
    var body: some View {
        let lit = on || hover
        Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(lit ? Theme.accent : Theme.ink2).frame(width: 26, height: 26)
            .background(Circle().fill(lit ? Theme.accent.opacity(0.22) : Theme.ink.opacity(0.08))).overlay(Circle().strokeBorder(Theme.ink.opacity(0.15), lineWidth: 1))
            .contentShape(Circle()).onHover { hover = $0 }
    }
}

private struct ClBell: View {
    @ObservedObject private var needs = Needs.shared
    @State private var open = false
    var body: some View {
        let n = needs.list.count, p = Skins.current.palette
        Button { open.toggle() } label: {
            ClRound(symbol: "bell.fill", on: open).overlay(alignment: .topTrailing) {
                if n > 0 {
                    Text(n > 9 ? "9+" : "\(n)").font(.system(size: 10, weight: .bold)).foregroundStyle(p.onStrain).padding(.horizontal, 4).frame(minWidth: 15, minHeight: 15).background(p.strain, in: Capsule()).offset(x: 5, y: -4)
                }
            }
        }
        .buttonStyle(.plain).iconHelp(n == 0 ? "Alerts" : "Alerts, \(n) waiting")
        .popover(isPresented: $open, arrowEdge: .bottom) { AlertsList { open = false }.themedPanel() }
    }
}

// MARK: - The rail

/// A big filled icon and a small word for every page, then the pinned tools, and Settings at the foot. In a short window the tiles
/// draw closer together, and past that they scroll.
private struct ClRail: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared

    var body: some View {
        let mine = Nav.pinned(pinned), main = Nav.main, k = max(store.densityScale, Face.scale)
        GeometryReader { g in
            let room = g.size.height - 24 - 44 * k - 4 - (mine.isEmpty ? 0 : 18)
            let each = (room / CGFloat(max(main.count + mine.count, 1))).rounded(.down) - 4
            let tall = min(56 * k, max(40, each))
            VStack(spacing: 4) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(main) { i in
                            NavButton(item: i) { on, hover in ClTab(item: i, on: on, hover: hover, k: k, tall: tall) }.help(i.title)
                        }
                        if !mine.isEmpty { Rectangle().fill(Theme.stroke).frame(width: 36, height: 1).padding(.vertical, 6).accessibilityHidden(true) }
                        ForEach(mine) { i in
                            NavButton(item: i) { on, hover in ClTab(item: i, on: on, hover: hover, k: k, tall: tall) }.help("\(i.title). Drag it off the rail to take it away.")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                NavButton(item: Nav.settings) { on, hover in
                    Image(systemName: "gearshape.fill").font(.system(size: 16 * k)).foregroundStyle(on ? Theme.accent : hover ? Theme.ink : Theme.ink2).frame(width: 64 * k, height: 44 * k)
                }
                .help("Settings (⌘,)")
            }
            .padding(.vertical, 12).frame(width: g.size.width, height: g.size.height)
        }
        .frame(width: 84 * k)
        .background(Theme.sidebar)
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.stroke).frame(width: 1) }
        .takesTools()
    }
}

private struct ClTab: View {
    let item: NavItem, on: Bool, hover: Bool, k: CGFloat, tall: CGFloat
    /// Hardware's own symbol has no filled drawing under its usual name.
    private var symbol: String { item.id == "hardware" ? "cpu.fill" : item.symbol }
    var body: some View {
        let c = Skins.current.palette, shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let icon = min(22 * k, tall - 14 * k)      // what's left over the word in a short window
        VStack(spacing: tall < 50 * k ? 1 : 4) {
            Image(systemName: symbol).font(.system(size: icon * 0.82)).frame(height: icon)
            Text(item.title).font(.ui(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: 64 * k, height: tall)
        .foregroundStyle(on ? c.pickInk : hover ? c.ink : c.ink2)
        .background(on ? c.pick : hover ? c.hover : .clear, in: shape)
        .overlay(alignment: .topTrailing) { if item.id == "heart" || item.id == "space" { ClBadge(id: item.id) } }
        .contentShape(Rectangle())
    }
}

/// A dot on Heart under strain, and on Free Up Space when the disk is nearly full.
private struct ClBadge: View {
    let id: String
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let s = monitor.snap, tight = s.diskTotal > 0 && Double(s.diskFree) / Double(s.diskTotal) < 0.12
        let shown = id == "heart" ? (monitor.heart?.stress ?? 0) >= 0.65 : tight
        if shown {
            Circle().fill(id == "heart" ? Theme.warn : Cl.heat).frame(width: 9, height: 9).offset(x: -10, y: 6).accessibilityHidden(true)
        }
    }
}
