import SwiftUI
import AppKit

/// Title bar, menus with what's pinned at the end, every place on the toolbar, the heartbeat in the corner, an address bar, and a blue
/// task pane that always says what can be done with what's in front of you.
struct XPShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @StateObject private var menus = WinMenuState()
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.dialogs) private var dialogs

    var body: some View {
        let g = XP.grow
        VStack(spacing: 0) {
            WinActive { on in if let d = dialogs { XPLit(center: d, on: on) } else { XPTitleBar(on: on) } }.frame(height: 30)
            VStack(spacing: 0) {
                GeometryReader { geo in
                    let slim = geo.size.width < 960
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                WinMenuBar(state: menus) { t, open, hover in
                                    AnyView(Text(t).font(XP.font()).foregroundStyle(open || hover ? Color.white : Color.black).padding(.horizontal, 7).frame(height: 18 + g).background { open || hover ? XP.select : .clear })
                                }
                                .fixedSize()
                                Spacer(minLength: 8)
                                XPPins()
                            }
                            .padding(.horizontal, 2).frame(height: 21 + g)
                            XP.c(0xD2CDB8).frame(height: 1); Color.white.frame(height: 1)
                            XPToolbar().frame(maxHeight: .infinity).background { XP.toolbar }
                        }
                        XPCorner().frame(width: (slim ? 180 : 222) + g * 6)
                    }
                }
                .frame(height: 60 + g * 2)
                XPGroove()
                XPAddress().frame(height: 26 + g)
                if model.isInBrowser { XPGroove(); XPFileBar(pane: model.active).frame(height: 26 + g) }
                HStack(spacing: 0) {
                    XPPane().frame(width: 212 + g * 6)
                    parts.page.clipped().background { PageGround(own: .white) }
                }
                XPGroove()
                XPStatus().frame(height: 21 + g)
            }
            .background { XP.face }
            .padding(.horizontal, 4).padding(.bottom, 4)
        }
        .background { XPFrame() }
        .coordinateSpace(name: "winshell")
        .overlay(alignment: .topLeading) { WinMenuDrop(state: menus, style: Self.menu) }
        .ignoresSafeArea(edges: .top)
    }

    static var menu: WinMenuStyle {
        WinMenuStyle(font: XP.font(), row: 20 + XP.grow, gutter: 26, icons: true, ink: .black, off: XP.off, pick: XP.select, pickInk: .white, rule: XP.c(0xD5D2C3)) { c in
            AnyView(c.padding(3).background { Color.white }.overlay { Rectangle().strokeBorder(XP.c(0x808080), lineWidth: 1) }.compositingGroup().shadow(color: .black.opacity(0.35), radius: 1.5, x: 2, y: 2))
        }
    }
}

/// The blue edge, four lines thick.
private struct XPFrame: View {
    var body: some View {
        ZStack {
            XP.c(0x0C4FD8)
            HStack(spacing: 0) {
                XP.c(0x0A2AA8).frame(width: 1); XP.c(0x1E5FE6).frame(width: 1); XP.c(0x2F7BF6).frame(width: 1)
                Spacer(minLength: 0)
                XP.c(0x0B46C6).frame(width: 1); XP.c(0x0A38B0).frame(width: 1); XP.c(0x07227F).frame(width: 1)
            }
            VStack(spacing: 0) { Spacer(minLength: 0); XP.c(0x0B46C6).frame(height: 1); XP.c(0x07227F).frame(height: 1) }
        }
        .accessibilityHidden(true)
    }
}
/// A dark line with a white one right below it.
private struct XPGroove: View {
    var body: some View { VStack(spacing: 0) { XP.faceLine.frame(height: 1); Color.white.frame(height: 1) }.accessibilityHidden(true) }
}
private struct XPSep: View {
    var height: CGFloat = 16
    var body: some View { HStack(spacing: 0) { XP.faceLine.frame(width: 1); Color.white.frame(width: 1) }.frame(height: height).accessibilityHidden(true) }
}
private struct XPGrip: View {
    var body: some View { HStack(spacing: 0) { Color.white.frame(width: 1); XP.face.frame(width: 1); XP.c(0xB5B09B).frame(width: 1) }.frame(height: 18).accessibilityHidden(true) }
}

/// Pale while a question is up.
private struct XPLit: View {
    @ObservedObject var center: DialogCenter
    let on: Bool
    var body: some View { XPTitleBar(on: on && center.open == nil) }
}
private struct XPTitleBar: View {
    let on: Bool
    @EnvironmentObject var model: AppModel
    var body: some View {
        let own = ThemeStore.shared.chromeOn
        ZStack {
            if on { XP.bar } else { XP.barOff }
            DragArea()
            HStack(spacing: 5) {
                if own { XPPix("appmark") } else { Spacer(minLength: 70) }
                Text("\(WinPlace.now(model).title) - Triage").font(XP.caption).foregroundStyle(Color.white).lineLimit(1).shadow(color: XP.c(0x0A1F83).opacity(on ? 1 : 0), radius: 0, x: 1, y: 1).allowsHitTesting(false)
                Spacer(minLength: 8)
                if own {
                    XPCaption(which: .minimize, help: "Minimize", run: WinDo.minimize, lit: on)
                    XPCaption(which: .maximize, help: "Zoom", run: WinDo.zoom, lit: on)
                    XPCaption(which: .close, help: "Close", run: WinDo.close, lit: on)
                }
            }
            .padding(.leading, 9).padding(.trailing, 7)
        }
    }
}

// MARK: - The bars

private struct XPPins: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    var body: some View {
        let all = Nav.pinned(pinned)
        ViewThatFits(in: .horizontal) {
            bar(all, min(all.count, 6)); bar(all, min(all.count, 3)); bar(all, min(all.count, 2)); bar(all, 0)
        }
        .takesTools()
    }
    private func bar(_ all: [NavItem], _ n: Int) -> some View {
        HStack(spacing: 1) {
            XPGrip().padding(.trailing, 4)
            Text("Pinned").font(XP.font()).foregroundStyle(XP.label).fixedSize().padding(.trailing, 3)
            ForEach(all.prefix(n)) { i in NavButton(item: i) { on, hover in XPToolFace(icon: i.icon, words: i.title, on: on, hover: hover).frame(height: 20 + XP.grow) } }
            Menu {
                ForEach(all) { i in Button("Open \(i.title)") { model.route = i.route } }
                Divider()
                ForEach(ToolGroup.all) { g in
                    Menu("Pin From \(g.title)") {
                        ForEach(g.items.filter { $0.tool != nil && $0.tool != .clean }) { t in
                            let kept = all.contains { $0.id == t.id }
                            Button { if kept { Favorites.remove(t.id) } else { Favorites.add(t.id) } } label: { if kept { Label(t.title, systemImage: "checkmark") } else { Text(t.title) } }
                        }
                    }
                }
            } label: { XPMark(.more).stroke(XP.label, lineWidth: 1.5).frame(width: 16, height: 18).contentShape(Rectangle()) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("More, and choose what is pinned")
        }
        .fixedSize()
    }
}

/// Every place, in as many words as fit.
private struct XPToolbar: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    var body: some View { ViewThatFits(in: .horizontal) { bar(0, 9); bar(1, 9); bar(2, 9); bar(2, 7); bar(2, 5) } }

    /// `tight`: 0 has big pictures and every word; 1 small ones; 2 leaves the word off Back.
    private func bar(_ tight: Int, _ keep: Int) -> some View {
        let size: CGFloat = tight == 0 ? 24 : 16, places = Nav.main + [Nav.settings], n = needs.list.count
        return HStack(spacing: tight == 2 ? 0 : 1) {
            XPTool(icon: "back", words: tight == 2 ? "" : "Back", size: 24, help: "Back (⌘[)") { model.goBack() }.disabled(!model.canGoBack)
            XPTool(icon: "forward", words: "", size: 24, help: "Forward (⌘])") { model.goForward() }.disabled(!model.canGoForward)
            XPSep(height: 26).padding(.horizontal, 4)
            ForEach(places.prefix(keep)) { i in NavButton(item: i) { on, hover in XPToolFace(icon: i.icon, words: i.title, size: size, on: on, hover: hover).frame(height: 32 + XP.grow) } }
            if places.count > keep {
                Menu { ForEach(places.dropFirst(keep)) { i in Button(i.title) { model.route = i.route } } } label: { XPMark(.more).stroke(XP.label, lineWidth: 1.5).frame(width: 18, height: 28).contentShape(Rectangle()) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("More places")
            }
            Spacer(minLength: 4)
            WinPop(what: .alerts) { open, flip in
                AnyView(XPTool(icon: "alerts", words: tight > 0 ? (n > 0 ? "(\(n))" : "") : n > 0 ? "Alerts (\(n))" : "Alerts", size: size, on: open, help: n == 0 ? "Alerts" : "Alerts, \(n) waiting", run: flip))
            }
            XPTool(icon: "help", words: tight > 0 ? "" : "Help", size: size, help: "How to use Triage (⌘?)") { model.showHelp = true }
        }
        .padding(.horizontal, 4)
    }
}

/// Where browsers of the day kept a moving logo: the computer's heartbeat.
private struct XPCorner: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        Button { model.route = .heart } label: {
            XPScreen(place: .strip, side: 74 + XP.grow * 3) {
                VStack(alignment: .trailing, spacing: -1) {
                    Text("\(Int(monitor.bpm.rounded()))").font(XP.font(22, bold: true))
                    Text(monitor.bpm < 139.5 ? "bpm, \(Beats.word(monitor.bpm))" : "Working hard").font(XP.font()).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.trailing, 8).accessibilityHidden(true)
            }
            .padding(.leading, 5).padding(.trailing, 3).padding(.vertical, 3).background { Color.white }
        }
        .buttonStyle(.plain).help("Opens Heart, to show what is driving it")
        .overlay(alignment: .leading) { XP.faceLine.frame(width: 1) }
    }
}

private struct XPAddress: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let now = WinPlace.now(model)
        HStack(spacing: 5) {
            XPGrip()
            Text("Address").foregroundStyle(XP.label).fixedSize()
            Menu {
                ForEach(Nav.main + [Nav.settings]) { i in Button(i.title) { model.route = i.route } }
                Divider()
                ForEach(ToolGroup.all) { g in Menu(g.title) { ForEach(g.items) { t in Button(t.title) { model.route = t.route } } } }
                Divider()
                ForEach(WinSpot.all(model)) { s in Button(s.name, action: s.go) }
            } label: {
                HStack(spacing: 5) {
                    XPPix(now.icon)
                    Text(model.isInBrowser ? (Shots.active ? "/Users/Alex/\(model.active.url.lastPathComponent)" : model.active.url.path) : now.title).lineLimit(1).truncationMode(.head)
                    Spacer(minLength: 4)
                    XPDropArrow()
                }
                .foregroundStyle(Color.black).padding(.leading, 5).padding(.trailing, 2).frame(maxWidth: .infinity).frame(height: 21 + XP.grow).background { Color.white }.overlay { Rectangle().strokeBorder(XP.field, lineWidth: 1) }.contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("Address, \(now.title)").help("Every page and tool")
            XPGrip().padding(.leading, 5)
            Text("Search").foregroundStyle(XP.label).fixedSize()
            InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: model.searchFocus) { model.route = .search }.frame(maxWidth: .infinity)
            XPGo { model.route = .search }
        }
        .font(XP.font()).padding(.horizontal, 5)
    }
}
private struct XPGo: View {
    let run: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: run) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(XP.down([(0, 0xC9F5A6), (0.45, 0x5CCB3A), (1, 0x1F8A1C)])).overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(XP.c(0x1A6B14), lineWidth: 1) }
                    .overlay { XPMark(.go).stroke(Color.white, lineWidth: 2) }.frame(width: 16, height: 16)
                Text("Go").font(XP.font()).foregroundStyle(Color.black).fixedSize()
            }
            .padding(.horizontal, 4).frame(height: 22 + XP.grow).background { if hover { RoundedRectangle(cornerRadius: 3).fill(XP.toolHot).overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(XP.c(0xB9B4A0), lineWidth: 1) } } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.help("See what it found")
    }
}

private struct XPFileBar: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var inspector = true
    @AppStorage("groupBy") private var groupBy = GroupBy.none.rawValue
    var body: some View {
        HStack(spacing: 2) {
            XPGrip()
            XPTool(icon: "up", words: "Up", size: 16, help: "Up to the folder around this (⌘↑)") { pane.goUp() }
            XPTool(icon: "newfolder", words: "New Folder", size: 16, help: "New Folder (⇧⌘N)") { model.newFolder() }
            Menu {
                Button("Details") { mode = "list" }
                Button("Large Icons") { if Pro.allow("Icon view") { mode = "grid" } }
                Divider()
                Picker("Show in Groups", selection: $groupBy) { ForEach(GroupBy.allCases) { Text($0.rawValue).tag($0.rawValue) } }
                Toggle("Hidden Files", isOn: $pane.showHidden)
            } label: { XPToolFace(icon: "list", words: "Views", arrow: true) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            Menu {
                Button("Everything") { pane.filterKinds = [] }
                Divider()
                ForEach(pane.kindOptions) { o in Button("\(o.label) (\(o.count))") { pane.filterKinds = [o.id] } }
            } label: { XPToolFace(icon: "filter", words: "Filter: " + (pane.filterKinds.first.flatMap { k in pane.kindOptions.first { $0.id == k }?.label } ?? "Everything"), arrow: true) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            XPTool(icon: "panes", words: "Two Panes", size: 16, on: model.panes.count > 1, help: "Another folder beside this one (⌘D)") { model.toggleSplit() }
            XPTool(icon: "preview", words: "Preview", size: 16, on: inspector, help: "Preview (⌥⌘I)") { inspector.toggle() }
            XPTool(icon: "undo", words: "Undo", size: 16, help: undo.last == nil ? "There is nothing to undo." : "Undo (⌘Z)") { undo.undoLast() }.disabled(undo.last == nil)
            Spacer(minLength: 4)
            FilterField(hint: "Show names with", text: $pane.filterText).frame(minWidth: 90, maxWidth: 170)
        }
        .padding(.horizontal, 5)
    }
}

private struct XPStatus: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var heat = HeatProbe.shared
    var body: some View {
        HStack(spacing: 0) {
            if let b = model.busy { Text(b) }
            else if model.isInBrowser, let t = undo.toast { Text(t.message).lineLimit(1); if t.undo != nil { XPLink("Undo") { undo.undoLast() }.padding(.leading, 10) } }
            else if model.isInBrowser { WinFilesCount(pane: model.active) { n, size in AnyView(facts([n, size, free])) } }
            else { facts(words) }
            Spacer(minLength: 8)
            XPSep()
            WinComputerMenu {
                HStack(spacing: 5) { XPPix("computer"); Text(Clock.computer).foregroundStyle(Color.black).lineLimit(1); XPMark(.down).stroke(XP.label, lineWidth: 1.5).frame(width: 8, height: 8) }.font(XP.font()).padding(.horizontal, 8).contentShape(Rectangle())
            }
            .fixedSize()
            Canvas { g, s in
                for (x, y) in [(2, 0), (1, 1), (2, 1), (0, 2), (1, 2), (2, 2)] {
                    g.fill(Path(CGRect(x: CGFloat(x) * 4 + 1, y: CGFloat(y) * 4 + 1, width: 2, height: 2)), with: .color(.white)); g.fill(Path(CGRect(x: CGFloat(x) * 4, y: CGFloat(y) * 4, width: 2, height: 2)), with: .color(XP.c(0xA9A58F)))
                }
            }
            .frame(width: 12, height: 12).padding(.top, 6).accessibilityHidden(true)
        }
        .font(XP.font()).foregroundStyle(Color.black).padding(.leading, 9).padding(.trailing, 2)
    }
    private var free: String { "\(Fmt.gb(monitor.snap.diskFree)) free" }
    private func facts(_ l: [String]) -> some View {
        HStack(spacing: 0) { ForEach(l.indices, id: \.self) { i in if i > 0 { XPSep().padding(.horizontal, 6) }; Text(l[i]).lineLimit(1) } }
    }
    private var words: [String] {
        switch model.route ?? .home {
        case .home:
            let n = needs.list.count, first = n == 0 ? "Nothing needs you" : "\(n) thing\(n == 1 ? " needs" : "s need") you"
            var l = [first, "Processor \(Int(monitor.snap.cpu.rounded()))%", "Memory \(Int((monitor.snap.memFraction * 100).rounded()))%"]
            if let c = heat.celsius { l.append("\(Int(c.rounded())) °C") }
            l.append(free)
            return l
        case .heart: return [Beats.line(monitor.bpm), "Health \(monitor.heart?.health ?? 100) of 100", "Read every \((UserDefaults.standard.object(forKey: "heart.rate") as? Double ?? 1.5).formatted()) seconds"]
        case .apps: return ["\(monitor.apps.count) open", "Processor \(Int(monitor.snap.cpu.rounded()))%", "Memory \(Int((monitor.snap.memFraction * 100).rounded()))%"]
        case .utilities: return ["\(ToolGroup.all.reduce(0) { $0 + $1.items.count }) tools", free]
        default: return [Beats.line(monitor.bpm), free]
        }
    }
}

// MARK: - The task pane

private struct XPPane: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                if model.isInBrowser { XPFileTasks(pane: model.active) } else { XPTasks() }
            }
            .padding(12)
        }
        .background { XP.pane }
        .takesTools()
    }
}

/// A group of the pane. The first is dark blue, with a picture that stands up out of its head.
private struct XPBox<C: View>: View {
    let name: String
    var icon: String? = nil
    @ViewBuilder let content: C
    @AppStorage("xp.shut") private var shut = ""
    var body: some View {
        let first = icon != nil, closed = shut.split(separator: "|").contains(Substring(name)), white = first ? Color.white : XP.paneInk
        VStack(spacing: 0) {
            Button { flip(closed) } label: {
                HStack(spacing: 0) {
                    Text(name).font(XP.font(bold: true)).foregroundStyle(white).lineLimit(1).padding(.leading, first ? 42 : 11)
                    Spacer(minLength: 4)
                    Circle().fill(first ? XP.c(0x2D62D0) : Color.white).overlay { Circle().strokeBorder(XP.c(first ? 0x9DB9F2 : 0xA9BEEB), lineWidth: 1) }
                        .overlay { XPMark(closed ? .open : .shut).stroke(white, lineWidth: 1.6) }.frame(width: 17, height: 17).padding(.trailing, 5)
                }
                .frame(height: 25 + XP.grow).background { UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4).fill(first ? XP.firstHead : XP.groupHead) }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint(closed ? "Opens it" : "Closes it")
            .overlay(alignment: .bottomLeading) { if let icon { XPPix(icon, 32).padding(.leading, 5).allowsHitTesting(false) } }
            if !closed {
                VStack(alignment: .leading, spacing: 5) { content }.padding(.leading, 11).padding(.trailing, 8).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                    .background { first ? XP.firstBody : XP.groupBody }
                    .overlay(alignment: .leading) { Color.white.frame(width: 1) }.overlay(alignment: .trailing) { Color.white.frame(width: 1) }.overlay(alignment: .bottom) { Color.white.frame(height: 1) }
            }
        }
        .padding(.top, first ? 5 : 0)
    }
    private func flip(_ closed: Bool) {
        var l = shut.split(separator: "|").map(String.init)
        if closed { l.removeAll { $0 == name } } else { l.append(name) }
        withAnimation(ThemeStore.shared.reduceMotion ? nil : .easeOut(duration: 0.2)) { shut = l.joined(separator: "|") }
    }
}
private struct XPTaskFace: View {
    let icon: String, words: String
    var bold = false
    @State private var hover = false
    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            XPPix(icon)
            Text(words).font(XP.font(bold: bold)).foregroundStyle(XP.paneInk).underline(hover).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle()).onHover { hover = $0 }
    }
}
private struct XPTask: View {
    let icon: String, words: String
    var bold = false
    let run: () -> Void
    var body: some View { Button(action: run) { XPTaskFace(icon: icon, words: words, bold: bold) }.buttonStyle(.plain) }
}
private struct XPDetail: View {
    let words: String
    var bold = false
    init(_ w: String, bold: Bool = false) { words = w; self.bold = bold }
    var body: some View { Text(words).font(XP.font(bold: bold)).foregroundStyle(XP.detail).fixedSize(horizontal: false, vertical: true) }
}

private struct XPTasks: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var home = HomeModel.shared
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"

    var body: some View {
        switch model.route ?? .home {
        case .home:
            XPBox(name: "\(Clock.computer) Tasks", icon: "computer") {
                pop(.speed, "speedup", "Speed Up"); pop(.volume, "volume", "Volume")
                XPTask(icon: "sleep", words: "Sleep") { QuickAction.sleep() }
            }
            XPBox(name: "Other Places") { tool(.history); places }
            details
        case .heart, .extra:
            XPBox(name: "Heart Tasks", icon: "heart") {
                pop(.speed, "apps", "Quit a busy app")
                XPTask(icon: "alerts", words: "Choose when to be told") { OpenSettings.section("Alerts") }
                XPTask(icon: "sleep", words: "Put this Mac to sleep") { QuickAction.sleep() }
            }
            XPBox(name: "See Also") { tool(.history); go("hardware", "Hardware", .hardware); tool(.sensors); tool(.diskhealth) }
            XPBox(name: "Details") {
                XPDetail("Health: \(monitor.heart?.health ?? 100) of 100", bold: true)
                XPDetail("On for \(Clock.upFor)")
                if home.day.average > 0 {
                    XPDetail("Last 24 hours:").padding(.top, 5)
                    XPDetail("Average \(Int(home.day.average.rounded())) bpm")
                    XPDetail("Highest \(Int(home.day.peak.rounded()))\(home.day.peakAt.map { ", at " + Clock.time($0) } ?? "")")
                }
            }
        case .clean:
            XPBox(name: "Space Tasks", icon: "space") { undoTask("Undo last clean-up"); XPTask(icon: "settings", words: "Choose when the Trash empties") { OpenSettings.section("Files") } }
            XPBox(name: "See Also") { tool(.diskmap); tool(.duplicates); tool(.forgotten); tool(.uninstaller); tool(.browsers); tool(.tidy); tool(.diskhealth) }
            XPBox(name: "Details") { XPDetail("Macintosh HD", bold: true); XPDetail("Holds \(Fmt.gb(monitor.snap.diskTotal))"); XPDetail("\(Fmt.gb(monitor.snap.diskFree)) free") }
        case .apps:
            XPBox(name: "App Tasks", icon: "apps") { pop(.speed, "speedup", "Quit a busy app"); go("uninstall", "Uninstall an app", .tool(.uninstaller)) }
            XPBox(name: "See Also") { tool(.startup); tool(.network); tool(.ports); tool(.crashes) }
            XPBox(name: "Details") { XPDetail("\(monitor.apps.count) open", bold: true); XPDetail("Processor: \(Int(monitor.snap.cpu.rounded()))% busy"); XPDetail("Memory: \(Fmt.gb(monitor.snap.memUsed)) of \(Fmt.gb(monitor.snap.memTotal))") }
        case .hardware:
            XPBox(name: "Hardware Tasks", icon: "hardware") { tool(.diskhealth); tool(.sensors); tool(.wifi) }
            XPBox(name: "Other Places") { tool(.history); places }
            details
        case .utilities:
            XPBox(name: "Tool Tasks", icon: "tools") { XPTask(icon: "search", words: "Search for one") { model.searchFocus += 1 }; undoTask("Undo last change") }
            XPBox(name: "Pinned") { ForEach(Nav.pinned(pinned)) { i in go(i.icon, i.title, i.route) } }
            XPBox(name: "Other Places") { places }
        case .settings:
            XPBox(name: "Settings Tasks", icon: "settings") {
                XPTask(icon: "help", words: "How to use Triage") { model.showHelp = true }
                XPTask(icon: "lock", words: "Extras and permissions") { model.showPermissions = true }
                XPTask(icon: "ai", words: "Set up AI alerts") { model.showAISetup = true }
            }
            XPBox(name: "Other Places") { places }
            details
        case .tool(let t): about(t)
        case .tidy: about(.tidy)
        default:
            XPBox(name: "Search Tasks", icon: "search") { XPTask(icon: "close", words: "Clear the search") { model.search.text = "" }; go("files", "Browse files instead", .files) }
            XPBox(name: "Other Places") { places }
        }
    }

    @ViewBuilder private func about(_ t: ToolID) -> some View {
        let kept = pinned.split(separator: ",").contains(Substring(t.rawValue)), near = ToolGroup.all.first { g in g.items.contains { $0.tool == t } }?.items.filter { $0.tool != t } ?? []
        XPBox(name: "Tool Tasks", icon: t.kit) {
            XPTask(icon: kept ? "close" : "add", words: kept ? "Unpin this tool" : "Pin this tool") { if kept { Favorites.remove(t.rawValue) } else { Favorites.add(t.rawValue) } }
            undoTask("Undo last change")
            go("tools", "All tools", .utilities)
        }
        if !near.isEmpty { XPBox(name: "See Also") { ForEach(near) { i in go(i.icon, i.title, i.route) } } }
        XPBox(name: "Details") { XPDetail(t.title, bold: true); XPDetail(t.blurb) }
    }
    @ViewBuilder private var places: some View {
        XPTask(icon: "download", words: "Downloads") { model.route = .files; model.active.go(Places.downloads) }
        XPTask(icon: "trash", words: "Trash") { model.route = .files; model.active.go(Places.trash) }
        XPTask(icon: "phone", words: "Phone") { OpenSettings.section("iPhone") }
    }
    private var details: some View {
        XPBox(name: "Details") {
            XPDetail(Clock.computer, bold: true)
            XPDetail("On for \(Clock.upFor)")
            XPDetail("Health: \(monitor.heart?.health ?? 100) of 100")
            XPDetail("Macintosh HD: \(Fmt.gb(monitor.snap.diskTotal))")
        }
    }
    private func pop(_ w: WinPop.What, _ icon: String, _ words: String) -> some View { WinPop(what: w) { _, flip in AnyView(XPTask(icon: icon, words: words, run: flip)) } }
    private func go(_ icon: String, _ words: String, _ to: Route) -> some View { XPTask(icon: icon, words: words) { model.route = to } }
    private func tool(_ t: ToolID) -> some View { go(t.kit, t.title, t.route) }
    private func undoTask(_ words: String) -> some View { XPTask(icon: "undo", words: words) { undo.undoLast() }.disabled(undo.last == nil).opacity(undo.last == nil ? 0.55 : 1).help(undo.last == nil ? "There is nothing to undo." : "") }
}

private struct XPFileTasks: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var places = Locations.shared
    @ObservedObject private var phones = PhoneFiles.shared
    @AppStorage("inspector") private var inspector = true
    var body: some View {
        let l = pane.items.filter { pane.selection.contains($0.url) }, one = l.count == 1 ? l.first : nil
        let what = one == nil ? "these" : one?.isDir == true ? "this folder" : "this file"
        XPBox(name: "File Tasks", icon: "folder") {
            if l.isEmpty {
                XPTask(icon: "newfolder", words: "Make a new folder") { model.newFolder() }
                XPTask(icon: "tidy", words: "Tidy Downloads") { model.route = .tidy }
                XPTask(icon: "dupes", words: "Look for duplicates") { model.route = .tool(.duplicates) }
            } else {
                if one != nil { XPTask(icon: "help", words: "Can I delete this?", bold: true) { inspector = true } }
                XPTask(icon: "preview", words: "Open \(what)") { l.prefix(10).forEach { model.open($0.url, in: pane) } }
                XPTask(icon: "files", words: "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(l.map(\.url)) }
                XPTask(icon: "dupes", words: "Copy the path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(l.map(\.url.path).joined(separator: "\n"), forType: .string) }
                XPTask(icon: "trash", words: "Move to the Trash") { model.trash(l.map(\.url)) }
            }
            XPTask(icon: "undo", words: "Undo the last change") { undo.undoLast() }.disabled(undo.last == nil).opacity(undo.last == nil ? 0.55 : 1)
        }
        XPBox(name: "Other Places") {
            ForEach(WinSpot.all(model)) { s in XPTask(icon: s.icon, words: s.name, bold: s.on, run: s.go).help(s.note.map { "\(s.name), \($0)" } ?? s.name).modifier(WinSpotWays(spot: s)) }
            WinAddPlace { XPTaskFace(icon: "newfolder", words: "Add a folder…") }
        }
        XPBox(name: "Details") {
            if let one {
                XPDetail(one.name, bold: true); XPDetail(FileWords.kind(one.url.pathExtension, folder: one.isDir))
                if !one.isDir { XPDetail(Fmt.gb(one.size, 1)) }
                XPDetail("Changed \(one.modified.formatted(date: .long, time: .omitted))")
            } else { XPDetail(Places.name(pane.url), bold: true); XPDetail("\(pane.items.count) things, \(Fmt.gb(pane.items.reduce(0) { $0 + $1.size }, 1))") }
        }
    }
}
