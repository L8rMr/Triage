import SwiftUI
import AppKit

/// What the message window says about the thing under the pointer.
final class SPTalk: ObservableObject {
    static let shared = SPTalk()
    struct Said: Equatable { let icon: String, title: String, text: String }
    @Published var about: Said?
    /// The window is small: no message window and no clock.
    @Published var folded = false

    static func nav(_ i: NavItem) -> Said { Said(icon: i.icon, title: i.title + ".", text: words(i.id)) }
    static func words(_ id: String) -> String {
        switch id {
        case "home": return "How the whole party is doing."
        case "heart": return "One heartbeat for the whole computer, and what's driving it."
        case "files": return "Your folders. Everything you do here can be undone."
        case "space", "clean": return "Tick what can go, and see it all before anything moves."
        case "apps": return "Who's running, what each one takes, and Quit."
        case "hardware": return "What's inside this Mac, and how it has held up."
        case "tools": return "Every tool, in four groups."
        case "settings": return "Themes, your phone, alerts, and the rest."
        default: return ToolID(rawValue: id)?.blurb ?? ""
        }
    }
}

/// Whole tiles, edge to edge: who, the menu, the save point, and the clock on the left; find, the page, and the message on the right.
struct SPShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { g in
            let small = g.size.width < 1000 || g.size.height < 660
            VStack(spacing: 0) {
                SPTitleBar()
                HStack(spacing: 0) {
                    VStack(spacing: 0) { SPWho(); SPMenu(small: small); SPSave(small: small); if !small { SPClock() } }.frame(width: 304)
                    VStack(spacing: 0) {
                        SPTop(width: g.size.width)
                        page.frame(maxWidth: .infinity, maxHeight: .infinity)
                        if !small { SPMessage() }
                    }
                }
            }
            .onAppear { SPTalk.shared.folded = small }.onChange(of: small) { _, now in SPTalk.shared.folded = now }
        }
        .background(SP.ink.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
    }
    @ViewBuilder private var page: some View {
        if SavePointSkin.many(model.route ?? .home) { parts.page }
        else { parts.page.padding(.vertical, 8).padding(.horizontal, 2).background { SPFrame() } }
    }
}

private struct SPTitleBar: View {
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        ZStack {
            DragArea()
            VStack(spacing: 0) { SP.c("#2A1C6B"); SP.c("#231757") }.allowsHitTesting(false)
            HStack(spacing: 6) { Icon(kit: "appmark", "waveform.path.ecg", size: 32); SPText("Triage", big: true) }.allowsHitTesting(false)
            if store.chromeOn {
                HStack(spacing: 6) { key(.close, "x-close"); key(.mini, "x-min"); key(.zoom, "x-max"); Spacer() }.padding(.leading, 10)
            }
        }
        .frame(height: 32)
    }
    private func key(_ k: WindowKey, _ art: String) -> some View {
        Button(action: k.press) { SPArt(art).frame(width: 24, height: 24).background { SPPlate() } }.buttonStyle(.plain).iconHelp(k.name)
    }
}

private struct SPWho: View {
    var body: some View {
        ComputerMenu {
            HStack(spacing: 6) { SPIcon("computer", "laptopcomputer"); SPText(Clock.computer, big: true).lineLimit(1).minimumScaleFactor(0.5); Spacer(minLength: 0); SPArt("more-down").scaleEffect(0.6).frame(width: 18, height: 12) }
                .frame(height: 32).contentShape(Rectangle())
        }
        .padding(.horizontal, 20).frame(width: 304, height: 64).background { SPFrame() }
    }
}

private struct SPMenu: View {
    let small: Bool
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        let mine = Nav.pinned(pinned), h: CGFloat = small ? 30 : 32, gap: CGFloat = small ? 1 : 6
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(Nav.main) { line($0, h) }
                if !mine.isEmpty { SPLine().padding(.horizontal, 6).padding(.vertical, gap); ForEach(mine) { line($0, h) } }
                SPLine().padding(.horizontal, 6).padding(.vertical, gap)
                line(Nav.settings, h)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { SPFrame() }.takesTools()
    }
    private func line(_ i: NavItem, _ h: CGFloat) -> some View {
        NavButton(item: i) { on, hover in
            HStack(spacing: 6) {
                Icon(kit: i.icon, i.symbol, on: on, size: 32)
                SPText(i.title, on || hover ? SP.gold : SP.ivory, big: true).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).frame(height: h).background { if on { SPBand() } else if hover { SPBand().opacity(0.6) } }
            .onChange(of: hover) { _, now in SPTalk.shared.about = now ? SPTalk.nav(i) : nil }
        }
    }
}

/// The lantern is lit when there's something to go back to.
private struct SPSave: View {
    let small: Bool
    @EnvironmentObject var undo: UndoCenter
    var body: some View {
        let on = undo.last != nil, said = undo.toast?.message
        Group {
            if small {
                HStack(spacing: 8) { lamp(on); words(on, said, 1); Spacer(minLength: 4); key(on).fixedSize() }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 8) { lamp(on); words(on, said, 2) }
                    Spacer(minLength: 0)
                    key(on)
                }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18).frame(width: 304, height: small ? 88 : 134, alignment: .topLeading).background { SPFrame() }
    }
    private func lamp(_ on: Bool) -> some View { SPArt(on ? "lantern" : "lantern-off") }
    private func words(_ on: Bool, _ said: String?, _ lines: Int) -> some View {
        VStack(alignment: .leading, spacing: -2) {
            SPText("Save point", SP.gold)
            SPText(on ? said ?? "Can be undone" : "Nothing to undo", on ? SP.ivory : SP.blue).lineLimit(lines).help(said ?? "")
        }
    }
    private func key(_ on: Bool) -> some View {
        Button { undo.undoLast() } label: { HStack(spacing: 6) { if on { Icon("arrow.uturn.backward", size: 16) }; Text("Undo") }.frame(maxWidth: small ? nil : .infinity) }.disabled(!on).help("Undo (⌘Z)")
    }
}

private struct SPClock: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            let now = Clock.now
            HStack(spacing: 8) {
                SPIcon("forgotten", "clock")
                VStack(alignment: .leading, spacing: -10) {
                    HStack { SPText(now.formatted(date: .omitted, time: .shortened), big: true).fixedSize(); Spacer(minLength: 4); SPText(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()), SP.blue).lineLimit(1).minimumScaleFactor(0.7) }
                    SPText("On for \(Clock.upFor)", SP.blue).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .padding(.horizontal, 20).frame(width: 304, height: 80).background { SPFrame() }
    }
}

private struct SPTop: View {
    let width: CGFloat
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @State private var open = false
    var body: some View {
        let wide = width >= 1080
        HStack(spacing: 12) {
            NavButtons().fixedSize()
            InlineSearchField(engine: model.search, placeholder: width >= 1300 ? SearchWords.hint : width >= 1080 ? "Find a file" : "Find", size: 13, focusToken: model.searchFocus) { model.route = .search }.frame(maxWidth: 460)
            Button { model.route = .heart } label: {
                HStack(spacing: 8) {
                    SPPulse(place: .strip).frame(width: 96, height: 32)
                    SPText("\(Int(monitor.bpm.rounded()))", big: true); SPText("bpm", SP.blue)
                    if wide || monitor.bpm < 140 { SPText(Beats.word(monitor.bpm), SP.tone(monitor.bpm)) }
                }
                .fixedSize().contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
            Spacer(minLength: 0)
            Button { open.toggle() } label: {
                HStack(spacing: 4) {
                    SPIcon("alerts", "bell")
                    if wide { SPText("Alerts") }
                    if !needs.list.isEmpty { SPText(needs.list.count > 9 ? "9+" : "\(needs.list.count)").padding(.horizontal, 6).frame(height: 24).background { SPPlate(kind: .red) } }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).iconHelp(needs.list.isEmpty ? "Alerts" : "Alerts, \(needs.list.count) waiting").fixedSize()
            .popover(isPresented: $open, arrowEdge: .bottom) { AlertsList { open = false }.themedPanel() }
            Button { model.showHelp = true } label: { HStack(spacing: 4) { SPIcon("help", "questionmark.circle"); if wide { SPText("Help") } }.contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp("How to use Triage (⌘?)").fixedSize()
        }
        .padding(.horizontal, 20).frame(height: 64).frame(maxWidth: .infinity).background { SPFrame() }
    }
}

/// Two lines about whatever you're on, and the page's own few plates.
private struct SPMessage: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var talk = SPTalk.shared
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        let s = said
        HStack(spacing: 12) {
            SPIcon(s.icon, "info.circle")
            VStack(alignment: .leading, spacing: -2) { SPText(s.title).lineLimit(1).truncationMode(.tail); SPText(s.text, SP.blue).lineLimit(1).minimumScaleFactor(0.8) }.help(s.title + " " + s.text)
            Spacer(minLength: 8)
            beside.fixedSize()
        }
        .padding(.horizontal, 22).frame(height: 80).frame(maxWidth: .infinity).background { SPFrame() }
    }
    @ViewBuilder private var beside: some View {
        switch model.route ?? .home {
        case .home:
            if store.shown("home.actions") {
                HStack(spacing: 6) {
                    SpeedKey { plate("speedup", "speedometer", "Speed Up") }
                    VolumeKey { plate("volume", "speaker.wave.2", "Volume") }
                    Button { QuickAction.sleep() } label: { plate("sleep", "moon", "Sleep") }
                }
            }
        case .heart: Button { model.route = .tool(.history) } label: { plate("history", "chart.xyaxis.line", "Health History") }
        case .hardware: Button { model.route = .tool(.diskhealth) } label: { plate("drives", "stethoscope", "Drive Health") }
        default: EmptyView()
        }
    }
    private func plate(_ icon: String, _ symbol: String, _ title: String) -> some View { HStack(spacing: 4) { SPIcon(icon, symbol).padding(.vertical, -2); Text(title) } }

    private var said: SPTalk.Said {
        if let b = model.busy { return .init(icon: "awake", title: b, text: "This can take a moment.") }
        if let t = undo.toast { return .init(icon: t.message.contains("Trash") ? "trash" : "ok", title: t.message + (t.message.hasSuffix(".") ? "" : "."), text: t.undo == nil ? "" : "Undo is in the save point window, or press Command+Z.") }
        if let a = talk.about { return a }
        let r = model.route ?? .home
        if r == .home, let n = needs.list.first { return .init(icon: n.icon, title: n.button.isEmpty ? "\(n.title)." : "\(n.button): \(n.title).", text: "Nothing happens until you answer.") }
        if case .tool(let t) = r { return .init(icon: t.kit, title: "\(t.title).", text: t.blurb) }
        if r == .tidy { return .init(icon: "tidy", title: "Tidy Downloads.", text: "Sorts Downloads into folders. You can undo it.") }
        if r == .search { return .init(icon: "search", title: "Search.", text: "Your whole Mac. Move with the arrow keys, and press Return.") }
        let i = (r == .heart ? [Nav.heart] : Nav.all + [Nav.settings]).first { $0.isOn(r) } ?? Nav.all[0]
        let more: String
        switch i.id {
        case "home", "heart", "hardware": more = "The white mark on a gauge is where Triage speaks up."
        case "files": more = "Move to Trash: it stays there until you empty the Trash, and Undo puts it back."
        case "space": more = "What you tick goes to the Trash first, and you can undo that."
        case "apps": more = "Quit asks an app to close the normal way, so it can offer to save your work."
        case "tools": more = "Right-click a tool to pin it to the menu. Every tool is also in Find."
        default: more = "Your files, tools, and settings are the same in every theme."
        }
        return .init(icon: i.icon, title: "\(i.title): \(SPTalk.words(i.id).lowercasedFirst)", text: more)
    }
}
