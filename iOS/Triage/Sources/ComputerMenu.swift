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
                Label(title, systemImage: "ellipsis.circle").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: W.symbol)
                    Text(Computers.display(link.macName)).lineLimit(1)
                    // the live pulse right in the title
                    if let v = link.vitals { Text("\(Int(v.bpm))").monospacedDigit().foregroundStyle(Color.pulse(v.bpm)) }
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                    // which connected computer this is (swipe to change)
                    if swipes && live.count > 1 {     // (the strip under it shows its own dots)
                        HStack(spacing: 3) {
                            ForEach(live, id: \.macName) { l in
                                Circle().fill(l === link ? Color.accentColor : Color.secondary.opacity(0.35)).frame(width: 5, height: 5)
                            }
                        }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .offset(x: drag)
                .opacity(1 - min(0.5, abs(drag) / 200))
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
        .accessibilityLabel(title ?? "Connected to \(Computers.display(link.macName)). Switch computer")
        .accessibilityAction(named: "Next computer") {
            let l = links.live
            if l.count > 1, let i = l.firstIndex(where: { $0 === link }) { links.select(l[(i + 1) % l.count]) }
        }
        .sheet(isPresented: $open) {
            ComputerSheet(browser: browser) { open = false }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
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

private struct ComputerSheet: View {
    @ObservedObject var browser: MacBrowser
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tap to switch. Touch and hold for more. Swipe the name at the top to flip between connected ones.")
                        .font(.footnote).foregroundStyle(.secondary)
                    ForEach(all, id: \.self) { n in
                        ComputerCard(name: n, all: all, browser: browser, cloud: cloud.macs.first { $0.name == n }, done: done)
                    }
                    Button { done(); Links.shared.addAnother() } label: {
                        Label("Pair another computer", systemImage: "plus").frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Your computers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) } }
        }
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
        Button { done(); Links.shared.switchTo(name, lan: browser.macs) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: os == "windows" ? "pc" : "laptopcomputer").font(.title3)
                        .foregroundStyle(on ? Color.accentColor : .primary)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(Computers.display(name)).font(.headline).lineLimit(1)
                            if Computers.defaultName == name { Image(systemName: "star.fill").font(.caption2).foregroundStyle(Color.accentColor).accessibilityLabel("Opens first") }
                        }
                        HStack(spacing: 6) {
                            Circle().fill(r.color).frame(width: 7, height: 7)
                            Text([r.label, Computers.display(name) != name ? name : nil, os == "windows" ? "PC" : "Mac"].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    if let v = l?.vitals {
                        Text("\(Int(v.bpm)) bpm").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.pulse(v.bpm))
                    }
                }
                if let v = l?.vitals {
                    Meter(label: "Processor", f: v.cpu / 100, tint: .accentColor)
                    if v.memTotal > 0 { Meter(label: "Memory", f: v.memUsed / v.memTotal, tint: .orange) }
                }
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? Color.accentColor.opacity(0.10) : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .contextMenu {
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
}

private struct Meter: View {
    let label: String
    let f: Double
    let tint: Color
    var body: some View {
        let v = max(0, min(1, f))
        HStack(spacing: 8) {
            Text(label).font(.caption2).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
            ProgressView(value: v).tint(tint)
            Text("\(Int(v * 100))%").font(.caption2).monospacedDigit().foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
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

/// Under the title on every screen: which computer you're looking at, whether it's live, and how it's connected.
/// Tap it to switch (the same sheet as the title-bar switcher).
struct NowViewing: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var links = Links.shared
    @State private var drag: CGFloat = 0
    var body: some View {
        let live = link.phase == .ready && !link.reconnecting
        let via = link.route.isEmpty ? "" : link.route.hasPrefix("Internet") ? "Internet" : link.route.contains("Wi-Fi") || link.route.hasPrefix("Local") ? "Wi-Fi" : "Internet"
        let all = links.live
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Circle().fill(live ? Color.green : Color.orange).frame(width: 8, height: 8)
                    .accessibilityLabel(live ? "Connected" : "Reconnecting")
                ComputerMenu(swipes: false)
                if !via.isEmpty { Text(live ? via : "Reconnecting").font(.caption.weight(.medium)).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .offset(x: drag)
            .opacity(1 - min(0.5, abs(drag) / 200))
            // which connected computer this is: swipe the strip left or right to change (like Android's)
            if all.count > 1 {
                HStack(spacing: 4) {
                    ForEach(all, id: \.macName) { l in
                        Circle().fill(l === link ? Color.accentColor : Color.secondary.opacity(0.35)).frame(width: 6, height: 6)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .padding(.bottom, 4)
        .simultaneousGesture(DragGesture(minimumDistance: 12)
            .onChanged { g in if links.live.count > 1, abs(g.translation.width) > abs(g.translation.height) { drag = max(-120, min(120, g.translation.width)) } }
            .onEnded { g in
                let l = links.live
                if l.count > 1, abs(g.translation.width) > 50, abs(g.translation.width) > abs(g.translation.height),
                   let i = l.firstIndex(where: { $0 === link }) {
                    let next = l[(i + (g.translation.width < 0 ? 1 : -1) + l.count) % l.count]
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    links.select(next)
                }
                withAnimation(.spring(duration: 0.25)) { drag = 0 }
            })
        .accessibilityAction(named: "Next computer") {
            let l = links.live
            if l.count > 1, let i = l.firstIndex(where: { $0 === link }) { links.select(l[(i + 1) % l.count]) }
        }
    }
}
