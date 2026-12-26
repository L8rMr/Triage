import SwiftUI
import AppKit

/// The sidebar, and the page under one header bar with its name in the middle.
struct GnomeShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { g in
            let tall = g.size.height, fold = g.size.width < 1300
            let _ = (GnomeSkin.folded = fold)
            HStack(spacing: 0) {
                GnomeSidebar(row: tall < 640 ? 29 : tall < 680 ? 32 : 36, tight: tall < 680, fold: fold).frame(width: 232)
                VStack(spacing: 0) {
                    GnomeHeader()
                    page.id(fold).padding(.top, 1)
                }
                .background(inFiles ? Gno.view : Color.clear)
            }
        }
        .font(Gno.font(14.5)).foregroundStyle(Theme.ink, Theme.ink2, Theme.ink3).ignoresSafeArea()
    }
    private var inFiles: Bool { model.isInBrowser }

    /// Content has a widest, and the rest is air on both sides. Files, and pages that hold pictures, use all of it.
    @ViewBuilder private var page: some View {
        switch model.route ?? .home {
        case .files, .place, .search, .tool(.pdf), .tool(.diskmap): parts.page.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .clean, .settings, .hardware: parts.page.frame(maxWidth: 908, maxHeight: .infinity).frame(maxWidth: .infinity)
        default: parts.page.frame(maxWidth: 960, maxHeight: .infinity).frame(maxWidth: .infinity)
        }
    }
}

private struct GnomeHeader: View {
    @EnvironmentObject var model: AppModel
    @State private var searching = false
    @State private var token = 0
    var body: some View {
        ZStack {
            DragArea()
            if searching || model.route == .search {
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: token) { model.route = .search }.frame(maxWidth: 460).padding(.horizontal, 130)
            } else {
                Text(CraftWords.title(model.route)).font(Gno.font(14.5, bold: true)).lineLimit(1).allowsHitTesting(false).accessibilityAddTraits(.isHeader)
            }
            HStack(spacing: 6) {
                flat("chevron.left", "back", "Back (⌘[)", model.canGoBack) { model.goBack() }
                flat("chevron.right", "forward", "Forward (⌘])", model.canGoForward) { model.goForward() }
                Spacer(minLength: 0)
                flat("magnifyingglass", "search", "Search (⌘K)", true) {
                    if searching || model.route == .search { searching = false; if model.route == .search { model.goBack() } } else { open() }
                }
            }
            .padding(.horizontal, 7)
        }
        .frame(height: 48)
        .onChange(of: model.searchFocus) { _, _ in open() }
        .onChange(of: model.route) { _, r in if r != .search { searching = false } }
    }
    /// The field drops the caret as it appears, so it's asked for a moment later.
    private func open() {
        searching = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { token += 1 }
    }
    private func flat(_ symbol: String, _ kit: String, _ name: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { GnomeFlat(symbol: symbol, kit: kit) }.buttonStyle(.plain).disabled(!on).iconHelp(name)
    }
}
/// An icon with no ground until the pointer is on it.
struct GnomeFlat: View {
    let symbol: String, kit: String
    @State private var hover = false
    @Environment(\.isEnabled) private var on
    var body: some View {
        Icon(kit: kit, symbol, size: 16).foregroundStyle(Theme.ink).opacity(on ? 1 : 0.35).frame(width: 34, height: 34)
            .background(hover && on ? Gno.hover : Color.clear, in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle()).onHover { hover = $0 }
    }
}

private struct GnomeSidebar: View {
    let row: CGFloat, tight: Bool, fold: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    @State private var alerts = false

    var body: some View {
        let mine = Nav.pinned(pinned)
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Nav.main) { i in
                        place(i)
                        if i.id == "files", fold, model.isInBrowser { LocationsSidebar(inline: true).padding(.bottom, 4) }
                    }
                    if !mine.isEmpty {
                        Text("Pinned").font(Gno.font(12.5, bold: true)).foregroundStyle(Theme.ink2).padding(.leading, 12).padding(.top, tight ? 5 : 12).padding(.bottom, tight ? 1 : 4)
                        ForEach(mine) { place($0) }
                    }
                    Rectangle().fill(Gno.border).frame(height: 1).padding(.horizontal, 6).padding(.vertical, tight ? 3 : 6)
                    Button { alerts = true } label: { GnomeLine(icon: "alerts", symbol: "bell", title: "Alerts", on: alerts, count: needs.list.count, row: row) }.buttonStyle(.plain)
                        .accessibilityLabel(needs.list.isEmpty ? "Alerts" : "Alerts, \(needs.list.count) waiting")
                        .popover(isPresented: $alerts, arrowEdge: .trailing) { AlertsList { alerts = false }.themedPanel() }
                    Button { model.showHelp = true } label: { GnomeLine(icon: "help", symbol: "questionmark.circle", title: "Help", on: false, row: row) }.buttonStyle(.plain)
                    place(Nav.settings)
                }
                .padding(.horizontal, 6).padding(.vertical, 6)
            }
            // steps aside while a big pulse is on the page
            if model.route != .home, model.route != .heart, model.route != nil { beat }
        }
        .background(Gno.side).overlay(alignment: .trailing) { Rectangle().fill(Theme.stroke).frame(width: 1) }.takesTools()
    }

    /// macOS's three buttons are at the start, so the name moves over.
    private var header: some View {
        ZStack {
            DragArea()
            HStack(spacing: 0) {
                Menu {
                    Button("What's Inside") { model.route = .hardware }
                    Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
                    Divider()
                    Button("Sleep") { QuickAction.sleep() }
                    Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
                } label: {
                    VStack(spacing: 0) {
                        Text("Triage").font(Gno.font(14.5, bold: true)).minimumScaleFactor(1).fixedSize()
                        HStack(spacing: 3) { Text(Clock.computer).font(Gno.font(12)).lineLimit(1).truncationMode(.tail); Icon("chevron.down", size: 10) }.foregroundStyle(Theme.ink2)
                    }
                    .foregroundStyle(Theme.ink).frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)")
                Menu {
                    Button("Settings") { model.route = .settings }
                    Button("Help") { model.showHelp = true }
                    Button("Quick Tour") { model.startTour(.quick) }
                    Button("Extras and Permissions") { model.showPermissions = true }
                } label: { GnomeFlat(symbol: "line.3.horizontal", kit: "list") }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("Main Menu")
            }
            .padding(.leading, 78).padding(.trailing, 7)
        }
        .frame(height: 48)
    }
    private func place(_ i: NavItem) -> some View {
        NavButton(item: i) { on, hover in GnomeLine(icon: i.icon, symbol: i.symbol, title: i.title, on: on, hover: hover, row: row) }
    }

    /// "Now beating": where a music player keeps what's playing. It opens Heart.
    private var beat: some View {
        Button { model.route = .heart } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text("\(Int(monitor.bpm.rounded())) bpm").font(Gno.font(14.5, bold: true)).monospacedDigit()
                    Text(Beats.word(monitor.bpm)).foregroundStyle(Theme.ink2)
                    Spacer(minLength: 0)
                    Icon("chevron.right", size: 14).opacity(0.75)
                }
                .padding(.leading, 18).padding(.trailing, 14).padding(.top, tight ? 5 : 9)
                GnomePulse(bpm: monitor.bpm, place: .strip).frame(height: tight ? 46 : 54)
            }
            .overlay(alignment: .top) { Rectangle().fill(Gno.border).frame(height: 1) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
    }
}
private struct GnomeLine: View {
    let icon: String, symbol: String, title: String, on: Bool
    var hover = false
    var count = 0
    let row: CGFloat
    @State private var over = false
    var body: some View {
        HStack(spacing: 12) {
            Icon(kit: icon, symbol, size: 16)
            Text(title).font(Gno.font(14.5)).lineLimit(1)
            Spacer(minLength: 0)
            if count > 0 { Text("\(count)").font(Gno.font(12, bold: true)).foregroundStyle(Theme.onButton).padding(.horizontal, 6).frame(minWidth: 20, minHeight: 18).background(Theme.button, in: Capsule()) }
        }
        .foregroundStyle(Theme.ink).padding(.horizontal, 12).frame(height: row.d)
        .background(on ? Gno.chosen : hover || over ? Gno.hover : Color.clear, in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle()).onHover { over = $0 }
    }
}
