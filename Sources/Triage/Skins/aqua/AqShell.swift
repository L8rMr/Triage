import SwiftUI
import AppKit

/// One gray window: the title and toolbar in one piece, pinstripes under the page, and a bar along the bottom.
struct AqShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @AppStorage("aqua.toolbar") private var toolbar = true
    @StateObject private var scroll = EraScroll()

    static func title(_ m: AppModel) -> String {
        switch m.route ?? .home {
        case .home: return "Triage"
        case .search: return "Search"
        case .heart, .extra: return "Heart"
        case .apps: return "Apps"
        case .hardware: return "Hardware"
        case .files, .place: return PhoneFiles.shared.showing == nil ? Places.name(m.active.url) : "Phone"
        case .clean: return "Free Up Space"
        case .tidy: return ToolID.tidy.title
        case .utilities: return "Tools"
        case .settings: return "Settings"
        case .tool(let t): return t.title
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                AqTitle(pane: model.active, toolbar: $toolbar).frame(height: 23)
                if toolbar { AqToolbar().frame(height: 58) }
            }
            .background { Aq.bar }.overlay(alignment: .top) { Color.white.opacity(0.8).frame(height: 1) }.overlay(alignment: .bottom) { Aq.hexed(0x7C7C7C).frame(height: 1) }
            parts.page.frame(maxHeight: .infinity)
                .background { EraScrollFinder(scroll: scroll, page: "\(model.route ?? .home)") }
                .overlay(alignment: .topLeading) { GeometryReader { g in AqScrollBar(scroll: scroll, wide: g.size.width) } }
                .clipped()
            AqFoot()
        }
        .ignoresSafeArea(edges: .top)
    }
}

/// Close, minimize, and zoom, the title, and the lozenge that puts the toolbar away.
private struct AqTitle: View {
    @ObservedObject var pane: Pane
    @Binding var toolbar: Bool
    @EnvironmentObject var model: AppModel
    @State private var hover = false
    var body: some View {
        ZStack {
            DragArea()
            Text(AqShell.title(model)).font(Aq.font(13)).foregroundStyle(Color.black).lineLimit(1).truncationMode(.middle).padding(.horizontal, 90).allowsHitTesting(false).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                if ThemeStore.shared.chromeOn {
                    HStack(spacing: 8) {
                        light(0xF2564B, 0xA31A12, "×", "Close", EraWindow.close); light(0xF7B84B, 0xA8690E, "–", "Minimize", EraWindow.hide); light(0x72C24A, 0x2F7A17, "+", "Zoom", EraWindow.fill)
                    }
                    .onHover { hover = $0 }
                }
                Spacer(minLength: 0).allowsHitTesting(false)
                Button { toolbar.toggle() } label: { AqGel(edge: Aq.edgeWhite, r: 4.5, shadow: false).frame(width: 19, height: 9).padding(4).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp(toolbar ? "Hide the toolbar" : "Show the toolbar")
            }
            .padding(.leading, 9).padding(.trailing, 7)
        }
    }
    private func light(_ c: UInt32, _ edge: UInt32, _ mark: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            ZStack {
                Circle().fill(LinearGradient(colors: [Aq.hexed(c).opacity(0.9), Aq.hexed(c)], startPoint: .top, endPoint: .bottom))
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)).frame(width: 8, height: 5).offset(y: -3)
                Ellipse().fill(Color.white.opacity(0.35)).frame(width: 7, height: 3.5).offset(y: 3.6)
                if hover { Text(mark).font(.system(size: 10, weight: .heavy)).foregroundStyle(Color.black.opacity(0.6)).offset(y: -0.5) }
                Circle().strokeBorder(Aq.hexed(edge), lineWidth: 1)
            }
            .frame(width: 13, height: 13).background { Circle().fill(Color.white.opacity(0.7)).offset(y: 1) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).iconHelp(name)
    }
}

private struct AqToolbar: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared

    private static var widths: [String: CGFloat] = [:]
    private static func wide(_ t: String) -> CGFloat {
        if let w = widths[t] { return w }
        let f = NSFont(name: "LucidaGrande", size: 11) ?? .systemFont(ofSize: 11), w = max(47, ceil((t as NSString).size(withAttributes: [.font: f]).width) + 11)
        widths[t] = w
        return w
    }

    var body: some View {
        GeometryReader { g in
            let mine = Nav.pinned(pinned), pages: CGFloat = Nav.main.map { Self.wide($0.title) }.reduce(0, +), tools: CGFloat = mine.map { Self.wide($0.title) }.reduce(0, +)
            let fixed: CGFloat = pages + Self.wide("Settings") + 223, left: CGFloat = g.size.width - fixed - tools, roomy = left >= 318
            let search: CGFloat = roomy ? min(334, left) : max(124, min(200, left)), used: CGFloat = fixed + search
            let fits = count(mine, g.size.width - used)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Nav.main) { item($0) }
                if !mine.isEmpty { VStack(spacing: 2) { ForEach(0..<14, id: \.self) { _ in Color.black.opacity(0.35).frame(width: 1, height: 1) } }.padding(.top, 5).frame(width: 13) }
                ForEach(mine.prefix(fits)) { item($0) }
                item(Nav.settings)
                if fits < mine.count {
                    Menu { ForEach(mine.dropFirst(fits)) { i in Button(i.title) { model.route = i.route } } } label: { Text("»").font(Aq.font(17, bold: true)).foregroundStyle(Color.black.opacity(0.7)).frame(width: 20, height: 40).contentShape(Rectangle()) }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("More tools")
                }
                Spacer(minLength: 4)
                AqMini().frame(width: 166).padding(.trailing, 10)
                VStack(spacing: 7) {
                    InlineSearchField(engine: model.search, placeholder: roomy ? SearchWords.hint : "Search", size: 13, focusToken: model.searchFocus) { model.route = .search }.padding(.top, 9)
                    Text("Search").font(Aq.font(11)).foregroundStyle(Color.black)
                }
                .frame(width: search)
            }
            .padding(.leading, 8).padding(.trailing, 12)
        }
        .takesTools()
    }
    private func count(_ mine: [NavItem], _ room: CGFloat) -> Int {
        var left = room, n = 0
        for (i, x) in mine.enumerated() {
            left -= Self.wide(x.title)
            if left < (i == mine.count - 1 ? 0 : 20) { return n }
            n += 1
        }
        return n
    }
    private func item(_ i: NavItem) -> some View {
        NavButton(item: i) { on, _ in
            VStack(spacing: 2) {
                Icon(kit: i.icon, i.symbol, size: 32)
                Text(i.title).font(Aq.font(11)).lineLimit(1).fixedSize().foregroundStyle(Color.black)
            }
            .padding(.top, 3).frame(width: Self.wide(i.title), height: 57, alignment: .top)
            .background { if on { LinearGradient(colors: [.black.opacity(0.10), .black.opacity(0.17)], startPoint: .top, endPoint: .bottom).overlay(alignment: .leading) { Color.black.opacity(0.27).frame(width: 1) }.overlay(alignment: .trailing) { Color.black.opacity(0.27).frame(width: 1) } } }
        }
    }
}

/// The small display: click it for Heart, on every page.
private struct AqMini: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let ink = Aq.inkFor(monitor.bpm)
        VStack(spacing: 2) {
            Button { model.route = .heart } label: {
                AqGlass {
                    HStack(spacing: 4) {
                        PulseLine(bpm: monitor.bpm, color: ink, place: .strip).frame(width: 100, height: 34)
                        VStack(alignment: .trailing, spacing: 0) {
                            HStack(alignment: .firstTextBaseline, spacing: 3) { Text("\(Int(monitor.bpm.rounded()))").font(.custom("LucidaGrande-Bold", fixedSize: 13)); Text("bpm").font(.custom("LucidaGrande", fixedSize: 10)) }
                            Text(Beats.word(monitor.bpm)).font(.custom("LucidaGrande", fixedSize: 11)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 8)
                    }
                    .padding(.leading, 2).frame(height: 36)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
            Text("Heart Rate").font(Aq.font(11)).foregroundStyle(Color.black)
        }
    }
}

/// Which computer, what just happened, alerts, and help.
private struct AqFoot: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var needs = Needs.shared
    @State private var alerts = false
    var body: some View {
        HStack(spacing: 10) {
            Menu {
                Button("What's Inside") { model.route = .hardware }
                Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
                Divider()
                Button("Back") { model.goBack() }.disabled(!model.canGoBack)
                Button("Forward") { model.goForward() }.disabled(!model.canGoForward)
                Divider()
                Button("Speed Up") { model.route = .apps }
                Button("Sleep") { QuickAction.sleep() }
                Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
            } label: { AqPopup(text: Clock.computer, small: true) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel(Clock.computer)
            if let busy = model.busy { Text(busy).lineLimit(1) }
            else if let t = undo.toast {
                Text(t.message).lineLimit(1).truncationMode(.middle)
                if t.undo != nil { Button("Undo") { undo.undoLast() }.controlSize(.small) }
            } else { Text(status).lineLimit(1) }
            Spacer(minLength: 8)
            if model.isInBrowser { AqCount(pane: model.active) } else { Text("Last checked at \(Clock.time(Clock.now))").lineLimit(1) }
            Button { alerts.toggle() } label: {
                HStack(spacing: 4) { Icon(kit: "alerts", "bell", size: 16); Text("Alerts"); if !needs.list.isEmpty { AqBadge(n: needs.list.count) } }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(needs.list.isEmpty ? "Nothing needs you right now." : "\(needs.list.count) waiting")
            .popover(isPresented: $alerts, arrowEdge: .top) { AlertsList { alerts = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
            Button { model.showHelp = true } label: { ZStack { AqGel(r: 8.5); Text("?").font(.custom("LucidaGrande-Bold", fixedSize: 11)).foregroundStyle(Color.black) }.frame(width: 17, height: 17).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp("Help")
        }
        .font(Aq.font(11)).foregroundStyle(Color.black).padding(.leading, 9).padding(.trailing, 20).frame(height: 24)
        .background(Aq.foot).overlay(alignment: .top) { VStack(spacing: 0) { Aq.hexed(0x8E8E8E).frame(height: 1); Color.white.opacity(0.8).frame(height: 1) } }
        .overlay(alignment: .bottomTrailing) {
            Path { p in for i in 0..<3 { let k = CGFloat(i) * 4 + 3; p.move(to: CGPoint(x: 14, y: 14 - k)); p.addLine(to: CGPoint(x: 14 - k, y: 14)) } }.stroke(Color.black.opacity(0.35), lineWidth: 1).frame(width: 14, height: 14).padding(2).allowsHitTesting(false)
        }
    }
    private var status: String {
        switch model.route ?? .home {
        case .heart: return "Checked every second and a half"
        case .files, .place: return ""
        default: return "On for \(Clock.upFor)." + (monitor.snap.battery.map { $0.charging ? " Charging." : $0.onAC ? " Plugged in." : " Not plugged in." } ?? "")
        }
    }
}
private struct AqCount: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        Text((pane.selection.isEmpty ? "\(pane.items.count) item\(pane.items.count == 1 ? "" : "s")" : "\(pane.selection.count) of \(pane.items.count) selected") + ", \(Fmt.gb(monitor.snap.diskFree)) free").lineLimit(1)
    }
}
/// A value to choose, with the blue cap and its two arrows.
struct AqPopup: View {
    let text: String
    var small = false
    var body: some View {
        let h: CGFloat = small ? 17 : 20
        HStack(spacing: 8) {
            Text(text).font(Aq.font(small ? 11 : 13)).foregroundStyle(Color.black).lineLimit(1).padding(.leading, 9)
            ZStack {
                UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4).fill(Aq.blue)
                VStack(spacing: 2) { AqArrow(way: "up", ink: .black).scaleEffect(0.62).frame(height: 5); AqArrow(way: "down", ink: .black).scaleEffect(0.62).frame(height: 5) }
            }
            .frame(width: h, height: h - 2).padding(.trailing, 1).overlay(alignment: .leading) { Aq.hexed(0x3E74B4).frame(width: 1) }
        }
        .frame(height: h).background { AqGel(r: 5) }.contentShape(Rectangle())
    }
}
