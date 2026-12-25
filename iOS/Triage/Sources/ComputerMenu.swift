import SwiftUI
import UIKit

/// The title-bar computer switcher. Tap: a sheet of cards, one per computer, with its live pulse and how it'll connect.
/// Swipe left or right on the name: flip between the connected computers. Long-press a card: rename it on this
/// phone, open it first, move it, wake it, or forget it.
struct ComputerMenu: View {
    @EnvironmentObject var link: MacLink
    @EnvironmentObject var browser: MacBrowser
    @ObservedObject private var links = Links.shared
    /// Set in the sidebar, where the computers are already listed: a plain "Switch or pair…" row.
    var title: String? = nil
    /// Off where a wider strip around it takes the swipe (NowViewing), so one swipe doesn't switch twice.
    var swipes = true
    @State private var open = false
    @State private var drag: CGFloat = 0

    var body: some View {
        let live = links.live
        Button { open = true } label: {
            if let title {
                Label(title, systemImage: "ellipsis.circle").foregroundStyle(Color.quiet)
            } else {
                HStack(spacing: 8) {
                    Circle().fill(link.phase == .ready && !link.reconnecting ? Color.healthy : Color.amber).frame(width: 8, height: 8)
                    Text(Computers.display(link.macName)).lineLimit(1).foregroundStyle(Color.primary)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Color.quiet)
                    // which connected computer this is (swipe to change)
                    if swipes && live.count > 1 {     // (the strip under it shows its own dots)
                        HStack(spacing: 3) {
                            ForEach(live, id: \.macName) { l in
                                Circle().fill(l === link ? Color.accentColor : Color.secondary.opacity(0.35)).frame(width: 5, height: 5)
                            }
                        }
                    }
                }
                .font(.headline)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .offset(x: drag)
                .opacity(1 - min(0.5, Double(abs(drag)) / 200))
            }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 12)
            .onChanged { g in if swipes && title == nil && links.live.count > 1 { drag = max(-80, min(80, g.translation.width)) } }
            .onEnded { g in
                let l = links.live
                if swipes, title == nil, l.count > 1, abs(g.translation.width) > 40, let i = l.firstIndex(where: { $0 === link }) {
                    let next = l[(i + (g.translation.width < 0 ? 1 : -1) + l.count) % l.count]
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    links.select(next)
                }
                withAnimation(.spring(duration: 0.25)) { drag = 0 }
            })
        .accessibilityLabel(title ?? "\(Computers.display(link.macName)), \(link.phase == .ready && !link.reconnecting ? "connected" : "reconnecting"). Volume, sleep, and your other computers")
        .accessibilityAction(named: "Next computer") {
            let l = links.live
            if l.count > 1, let i = l.firstIndex(where: { $0 === link }) { links.select(l[(i + 1) % l.count]) }
        }
        .sheet(isPresented: $open) {
            ComputersSheet { open = false }
        }
    }
}

/// Where a computer stands right now, for its card and its dot.
private enum Reach {
    case connected, connecting, here, away, home, unknown
    var label: String {
        switch self {
        case .connected: "Connected"
        case .connecting: "Connecting…"
        case .here: "On this Wi-Fi"
        case .away: "Reachable from anywhere"
        case .home: "Reachable at home only"
        case .unknown: "Not seen yet"
        }
    }
    var color: Color {
        switch self {
        case .connected, .here: .green
        case .away, .connecting: .accentColor
        default: .secondary
        }
    }
}

/// Your computers: the one on screen with its volume, sleep, and display right here; tap another to switch to it.
struct ComputersSheet: View {
    @EnvironmentObject var browser: MacBrowser
    @ObservedObject private var links = Links.shared
    @ObservedObject private var cloud = CloudDirectory.shared
    let done: () -> Void

    private var names: [String] {
        var n: [String] = []
        for x in Computers.all.map(\.name) + links.live.map(\.macName) + browser.macs.map(\.id) + cloud.macs.map(\.name)
            where !x.isEmpty && !n.contains(x) { n.append(x) }
        return Computers.sorted(n)
    }

    var body: some View {
        let _ = links.version
        let all = names
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Your computers").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: done) { Image(systemName: "xmark").font(.headline).foregroundStyle(Color.primary).frame(width: 44, height: 44) }
                        .accessibilityLabel("Close").padding(.trailing, -10)
                }
                ForEach(all, id: \.self) { n in
                    ComputerCard(name: n, all: all, browser: browser, cloud: cloud.macs.first { $0.name == n }, done: done)
                }
                Button("Add a Computer") { done(); Links.shared.addAnother() }.buttonStyle(MainButton(kind: .soft)).padding(.top, 8)
                if links.live.count > 1 {
                    Text("Swipe the name at the top of a page to flip between connected computers.").font(.footnote).foregroundStyle(Color.quiet)
                }
            }
            .padding(16).padding(.top, 8)
        }
        .themeBackdrop()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct ComputerCard: View {
    let name: String
    let all: [String]
    @ObservedObject var browser: MacBrowser
    let cloud: CloudMac?
    let done: () -> Void
    @ObservedObject private var links = Links.shared
    @State private var renaming = false
    @State private var nick = ""
    @State private var forgetting = false
    @State private var note: String?

    private var l: MacLink? { links.link(for: name) }
    private var here: Bool { browser.macs.contains { $0.id == name } && PathWatch.shared.onWiFi }
    private var os: String { browser.macs.first { $0.id == name }?.os ?? cloud?.os ?? Computers.os(of: name) ?? "mac" }
    private var reach: Reach {
        if let l {
            switch l.phase {
            case .ready: return .connected
            case .connecting, .needsCode: return .connecting
            default: break
            }
        }
        if here { return .here }
        if cloud?.reachableAway == true { return .away }   // iCloud, the introducer, a router door, or IPv6
        if cloud != nil { return .home }
        return .unknown
    }

    var body: some View {
        let on = l != nil && l === links.active
        let r = reach
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                Button { done(); Links.shared.switchTo(name, lan: browser.macs) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: os == "windows" ? "pc" : "laptopcomputer").font(.title3).frame(width: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(Computers.display(name)).font(.headline).lineLimit(1)
                                if Computers.defaultName == name { Image(systemName: "star.fill").font(.caption2).foregroundStyle(Color.phosphor).accessibilityLabel("Opens first") }
                            }
                            Text([r.label, Computers.display(name) != name ? name : nil].compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(Color.quiet).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.phosphor).accessibilityHidden(true) }
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityHint(on ? "" : "Switches to it")
                Menu { more(r) } label: { Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.primary).frame(width: 44, height: 44) }
                    .accessibilityLabel("More for \(Computers.display(name))")
            }
            if on, let l, l.phase == .ready { ComputerControls(l: l, done: done) }
            if let note { Text(note).font(.footnote).foregroundStyle(Color.quiet) }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 12)
        .modifier(ThemedCard())
        .contextMenu { more(r) }
        .alert("Rename on this phone", isPresented: $renaming) {
            TextField("Name", text: $nick)
            Button("Save") { Computers.setNick(name, nick) }
            Button("Use its own name") { Computers.setNick(name, nil) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Only this phone sees it. The computer keeps its own name.") }
        .confirmationDialog("Forget \(Computers.display(name))?", isPresented: $forgetting, titleVisibility: .visible) {
            Button("Forget", role: .destructive) {
                if let l { l.forgetMac() } else { Computers.forgetEverything(name: name) }
                AppShortcuts.update()
            }
        } message: { Text("This phone forgets how to reach it and its pairing. To use it again, pair it again from the computer.") }
    }

    @ViewBuilder private func more(_ r: Reach) -> some View {
        Button { nick = Computers.display(name); renaming = true } label: { Label("Rename on this phone", systemImage: "pencil") }
        if Computers.defaultName == name {
            Button { Computers.defaultName = nil } label: { Label("Don't open first", systemImage: "star.slash") }
        } else {
            Button { Computers.defaultName = name } label: { Label("Open this one first", systemImage: "star") }
        }
        if let i = all.firstIndex(of: name), i > 0 {
            Button { Computers.move(name, in: all, by: -1) } label: { Label("Move up", systemImage: "arrow.up") }
        }
        if let i = all.firstIndex(of: name), i < all.count - 1 {
            Button { Computers.move(name, in: all, by: 1) } label: { Label("Move down", systemImage: "arrow.down") }
        }
        if let c = cloud, !c.wol.isEmpty, r != .connected {
            Button { Task { note = await Wake.send(name, c.wol) } } label: { Label("Wake it up", systemImage: "power") }
        }
        Button(role: .destructive) { forgetting = true } label: { Label("Forget…", systemImage: "trash") }
    }
}

/// Volume, Sleep, Display Off, and Keep Awake for one computer, wherever its name is.
struct ComputerControls: View {
    @ObservedObject var l: MacLink
    var done: () -> Void = {}
    @State private var volume = 0.5
    @State private var muted = false
    @State private var heard = false            // the computer has told us its volume
    @State private var dragging = false
    @State private var askSleep = false
    @State private var note: String?

    var body: some View {
        Group {
            if l.canEdit {
                VStack(alignment: .leading, spacing: 12) {
                    if l.ops.contains("soundSet") {
                        HStack(spacing: 12) {
                            Button { set(["muted": !muted]) } label: {
                                Image(systemName: muted ? "speaker.slash" : "speaker.wave.2").frame(width: 30, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel(muted ? "Unmute" : "Mute")
                            Slider(value: $volume, in: 0...1) { Text("Volume") } onEditingChanged: { e in dragging = e; if !e { set(["master": volume]) } }
                                .accessibilityValue(Fmt.pct(volume * 100))
                            Text(muted ? "Muted" : Fmt.pct(volume * 100)).font(.subheadline.monospacedDigit()).foregroundStyle(Color.quiet).frame(minWidth: 44, alignment: .trailing)
                        }
                        .disabled(!heard).opacity(heard ? 1 : 0.5)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { sleep; display }
                        VStack(spacing: 10) { sleep; display }
                    }
                    Toggle("Keep Awake", isOn: Binding(get: { l.vitals?.keepAwake ?? false }, set: { on in
                        Task { do { try await l.setKeepAwake(on) } catch { note = error.localizedDescription } }
                    }))
                    .frame(minHeight: 44)
                    if let note { Text(note).font(.footnote).foregroundStyle(Color.amber) }
                }
            } else {
                Text("This phone can only look at it. Full control is in Triage › \(l.isPC ? "Settings › Phone" : "Settings › iPhone") on the computer.").font(.footnote).foregroundStyle(Color.quiet)
            }
        }
        .padding(.trailing, 8)
        .confirmationDialog("Put \(Computers.display(l.macName)) to sleep?", isPresented: $askSleep, titleVisibility: .visible) {
            Button("Sleep") { run("sleepMac", "Going to sleep"); done() }
        } message: { Text("The phone loses its connection until it wakes up.") }
        .task(id: l.macName) {
            while !Task.isCancelled, l.ops.contains("toolSound"), l.mayAsk {
                if !dragging, let d = try? await l.call("toolSound") { hear(d) }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private var sleep: some View { chip("Sleep", "moon") { if Pro.allow("Tools") { askSleep = true } } }
    private var display: some View { chip("Display Off", "display") { run("sleepDisplay", "Display off") } }

    private func chip(_ t: String, _ symbol: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Label { Text(t) } icon: { Image(systemName: symbol).foregroundStyle(Color.phosphor) }
                .font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.glass900, in: RoundedRectangle(cornerRadius: min(ThemeModel.current.radius, 16), style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func hear(_ d: [String: Any]) {
        volume = d["master"] as? Double ?? volume
        muted = d["muted"] as? Bool ?? false
        heard = true
    }
    private func set(_ a: [String: Any]) {
        Task { do { hear(try await l.call("soundSet", a)); note = nil } catch { note = error.localizedDescription } }
    }
    private func run(_ op: String, _ said: String) {
        Task {
            do { _ = try await l.call(op); UINotificationFeedbackGenerator().notificationOccurred(.success); note = said }
            catch { note = error.localizedDescription }
        }
    }
}

/// Home: with more than one computer connected, a chip each with its live pulse. Tap one to put it on screen.
struct HeartbeatChips: View {
    @ObservedObject private var links = Links.shared
    var body: some View {
        let live = links.live
        if live.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(live, id: \.macName) { l in Chip(l: l, on: l === links.active) }
                }
            }
            .padding(.top, 6)
        }
    }

    private struct Chip: View {
        @ObservedObject var l: MacLink
        let on: Bool
        var body: some View {
            Button { Links.shared.select(l) } label: {
                HStack(spacing: 6) {
                    Image(systemName: l.isPC ? "pc" : "laptopcomputer").font(.caption)
                    Text(Computers.display(l.macName)).font(.caption.weight(.semibold)).lineLimit(1)
                    if let v = l.vitals { Text("\(Int(v.bpm))").font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(Color.pulse(v.bpm)) }
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? Color.accentColor.opacity(0.14) : Color(.secondarySystemGroupedBackground), in: Capsule())
                .overlay(Capsule().strokeBorder(on ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(Computers.display(l.macName))\(l.vitals.map { ", \(Int($0.bpm)) beats per minute" } ?? "")")
        }
    }
}

/// Wake a sleeping computer. An iPhone can't send network broadcasts, so another connected computer on that home
/// network sends the "magic packet" for it.
enum Wake {
    @MainActor
    static func send(_ name: String, _ targets: [WolTarget]) async -> String {
        guard let helper = Links.shared.live.first(where: { $0.macName != name && $0.phase == .ready }) else {
            return "To wake \(Computers.display(name)), keep another computer on that network connected in Triage. It sends the wake-up."
        }
        var sent = false
        for t in targets {
            var a: [String: Any] = ["mac": t.mac, "name": name]
            if let b = t.bcast { a["bcast"] = b }
            if (try? await helper.call("wake", a)) != nil { sent = true }
        }
        return sent ? "Sent the wake-up through \(Computers.display(helper.macName)). Give it 20 seconds, then tap it."
                    : "\(Computers.display(helper.macName)) couldn't send the wake-up. Try again in a moment."
    }
}

/// Touch and hold Triage's icon: "Open Lich", "Open MacBook"… straight to that computer.
enum AppShortcuts {
    static let type = "com.alenlvovich.triage.open-computer"
    static func update() {
        DispatchQueue.main.async {
            let names = Computers.sorted(Computers.all.map(\.name)).prefix(4)
            UIApplication.shared.shortcutItems = names.map { n in
                UIApplicationShortcutItem(type: type, localizedTitle: Computers.display(n), localizedSubtitle: "Open in Triage",
                                          icon: UIApplicationShortcutIcon(systemImageName: Computers.os(of: n) == "windows" ? "pc" : "laptopcomputer"),
                                          userInfo: ["name": n as NSString])
            }
        }
    }
    /// Where the shortcut lands: set by the scene delegate, then taken by Root once it's on screen.
    static var pending: String? {
        didSet { if pending != nil { NotificationCenter.default.post(name: .openComputer, object: nil) } }
    }
}

extension Notification.Name { static let openComputer = Notification.Name("triage.openComputer") }

/// Catches the Home Screen shortcut, at launch and while running.
final class TriageSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let s = connectionOptions.shortcutItem { take(s) }
    }
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        completionHandler(take(shortcutItem))
    }
    @discardableResult private func take(_ s: UIApplicationShortcutItem) -> Bool {
        guard s.type == AppShortcuts.type, let n = s.userInfo?["name"] as? String else { return false }
        AppShortcuts.pending = n
        return true
    }
}

/// The top of each tab: the computer's name on the left (tap for volume, sleep, and the others; swipe to flip), then
/// Alerts and help on the right.
private struct TabTop: ViewModifier {
    let help: String
    @Environment(\.horizontalSizeClass) private var hsc
    @ObservedObject private var asks = AskCenter.shared
    func body(content: Content) -> some View {
        content.toolbar {
            // the computer's name is up here, and the page says what it is: a title between them only gets cut off
            ToolbarItem(placement: .principal) { Text("").accessibilityHidden(true) }
            // with room for a sidebar, that's where the computers are
            if hsc != .regular { ToolbarItem(placement: .topBarLeading) { ComputerMenu() }.plainItem() }
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink { AlertsScreen() } label: {
                    Image(systemName: asks.everything.isEmpty ? "bell" : "bell.badge").foregroundStyle(asks.everything.isEmpty ? Color.primary : Color.phosphor)
                }
                .accessibilityLabel(asks.everything.isEmpty ? "Alerts" : "Alerts, \(asks.everything.count) waiting")
                HelpTip(help)
            }
        }
    }
}

private extension ToolbarContent {
    /// The name sits on the page itself, not in a glass capsule of its own.
    @ToolbarContentBuilder func plainItem() -> some ToolbarContent {
        if #available(iOS 26.0, *) { self.sharedBackgroundVisibility(.hidden) } else { self }
    }
}

extension View {
    func tabTop(_ help: String) -> some View { modifier(TabTop(help: help)) }
}
