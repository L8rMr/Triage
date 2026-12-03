import SwiftUI

/// Which computer you're looking at, and a one-tap switch to any other you've used: Macs and PCs, on Wi-Fi or through iCloud.
struct ComputerMenu: View {
    @EnvironmentObject var link: MacLink
    @EnvironmentObject var browser: MacBrowser
    @ObservedObject private var cloud = CloudDirectory.shared
    @ObservedObject private var links = Links.shared
    /// Set in the sidebar, where the computers are already listed: the menu is just "the rest".
    var title: String? = nil

    struct Choice: Identifiable {
        var id: String { name }
        let name: String
        let os: String
        let here: Bool       // on this Wi-Fi right now
        let away: Bool       // reachable through iCloud
        var symbol: String { os == "windows" ? "pc" : "laptopcomputer" }
        var kind: String { os == "windows" ? "PC" : "Mac" }
        var how: String { here ? "on this Wi-Fi" : away ? "through iCloud" : "not seen right now" }
    }

    /// Everything we know of, merged by name: computers used before, Bonjour, iCloud.
    var choices: [Choice] {
        var names: [String] = Computers.all.map(\.name)
        for m in browser.macs where !names.contains(m.id) { names.append(m.id) }
        for m in cloud.macs where !names.contains(m.name) { names.append(m.name) }
        return names.map { n in
            let lan = browser.macs.first { $0.id == n }
            let c = cloud.macs.first { $0.name == n }
            let os = lan?.os ?? c?.os ?? Computers.os(of: n) ?? "mac"
            return Choice(name: n, os: os, here: lan != nil && PathWatch.shared.onWiFi, away: c != nil)
        }
    }

    var body: some View {
        let live = links.live.filter { $0 !== link }
        let others = choices.filter { c in c.name != link.macName && !live.contains { $0.macName == c.name } }
        Menu {
            Section("Connected") {
                Label("\(link.macName) · \(W.mac)", systemImage: W.symbol)
                // the others stay connected: one tap puts them on screen
                ForEach(live, id: \.macName) { l in
                    Button { Links.shared.select(l) } label: {
                        Label("\(l.macName) · \(l.vitals.map { "\(Int($0.bpm)) bpm" } ?? "connecting")", systemImage: l.isPC ? "pc" : "laptopcomputer")
                    }
                }
            }
            if !others.isEmpty {
                Section("Switch to") {
                    ForEach(others) { c in
                        Button { Links.shared.switchTo(c.name, lan: browser.macs) } label: {
                            Label("\(c.name) · \(c.kind), \(c.how)", systemImage: c.symbol)
                        }
                        .disabled(!c.here && !c.away)
                    }
                }
            }
            Button { Links.shared.addAnother() } label: { Label("Pair another computer…", systemImage: "plus") }
        } label: {
            if let title {
                Label(title, systemImage: "ellipsis.circle").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: W.symbol)
                    Text(link.macName).lineLimit(1)
                    // the live pulse right in the title: no separate strip of computers needed
                    if let v = link.vitals { Text("\(Int(v.bpm))").monospacedDigit().foregroundStyle(Color.pulse(v.bpm)) }
                    if !others.isEmpty || !live.isEmpty { Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)) }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .accessibilityLabel("Connected to \(link.macName). Switch computer")
    }
}
