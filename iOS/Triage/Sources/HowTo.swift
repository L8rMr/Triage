import SwiftUI

// MARK: - The guide: everything Triage can do from here, and the way to each thing
//
// Themes/guide.json, the same file in all four apps, the README, and the website (Tools/guide/guide.py writes it). Each
// entry has a link, triage://go/<id>, which only ever opens a page: it never does anything. The Mac: Guide.swift.

struct GuideEntry: Decodable, Identifiable, Equatable {
    let id: String, title: String, what: String
    let on: [String: String]
    var how: [String]?, new: String?
    /// Where it is on the iPhone. "": here, with no page of its own. nil: only on the computer.
    var place: String? { on["ios"] }
    var opens: Bool { place.map { !$0.isEmpty } ?? false }
}
struct GuideSection: Decodable, Identifiable { let title: String, items: [GuideEntry]; var id: String { title } }
struct GuideStop: Decodable, Equatable { let id: String, title: String, what: String }

enum Guide {
    private struct File: Decodable { let sections: [GuideSection]; let phoneTour: [GuideStop] }
    private static let file: File = {
        guard let u = Kit.folder?.appendingPathComponent("guide.json"), let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(File.self, from: d) else { return File(sections: [], phoneTour: []) }
        return f
    }()
    static let sections: [GuideSection] = file.sections.map { GuideSection(title: $0.title, items: $0.items.filter { $0.place != nil }) }.filter { !$0.items.isEmpty }
    static var all: [GuideEntry] { sections.flatMap(\.items) }
    static var tour: [GuideStop] { file.phoneTour }
    static func named(_ id: String) -> GuideEntry? { all.first { $0.id == id } }
    static func words(_ s: String) -> String {
        s.replacingOccurrences(of: "{c}", with: W.mac).replacingOccurrences(of: "{trash}", with: W.trash).replacingOccurrences(of: "{bar}", with: W.pc ? "tray" : "menu bar").replacingOccurrences(of: "{phone}", with: UIDevice.current.model)
    }

    // MARK: What's new

    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    /// The version whose news you've seen. Someone who had Triage before there was a guide has seen none of it.
    static var seen: String? {
        get { UserDefaults.standard.string(forKey: "guide.seen") }
        set { UserDefaults.standard.set(newValue, forKey: "guide.seen") }
    }
    static func after(_ a: String, _ b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
    /// Newest first.
    static func new(since v: String, upTo now: String = version) -> [GuideEntry] {
        all.enumerated().filter { e in e.element.new.map { after($0, v) && !after($0, now) } ?? false }
            .sorted { a, b in a.element.new == b.element.new ? a.offset < b.offset : after(a.element.new!, b.element.new!) }.map(\.element)
    }
    static func names(_ e: [GuideEntry]) -> String {
        let t = e.map { words($0.title) }
        switch t.count {
        case 0: return ""
        case 1: return t[0]
        case 2: return "\(t[0]) and \(t[1])"
        case 3: return "\(t[0]), \(t[1]), and \(t[2])"
        default: return "\(t[0]), \(t[1]), \(t[2]), and \(t.count - 3) more"
        }
    }

    // MARK: Links

    /// What a triage://go link asks for: an entry's id. nil: it isn't one of those links.
    static func asked(_ u: URL) -> String? {
        guard u.scheme?.lowercased() == "triage", u.host?.lowercased() == "go" else { return nil }
        return u.path.split(separator: "/").first.map { $0.lowercased() } ?? ""
    }
    enum Place: Equatable { case tab(Pane), tool(String), settings(SettingsScreen.Part?) }
    static func place(_ p: String) -> Place? {
        if p.hasPrefix("tool:") { let id = String(p.dropFirst(5)); return ToolDef.all.contains { $0.id == id } ? .tool(id) : nil }
        if p.hasPrefix("settings:") { return SettingsScreen.Part(rawValue: String(p.dropFirst(9))).map { .settings($0) } }
        switch p {
        case "alerts": return .tool("alerts")
        case "log": return .settings(.log)
        default: return Pane(rawValue: p).map { .tab($0) }
        }
    }
}

/// Where the guide wants to go, and the tour's cards. MainView does the going.
@MainActor final class GuideWalk: ObservableObject {
    static let shared = GuideWalk()
    @Published var want: String?
    @Published private(set) var stops: [GuideStop] = []
    @Published private(set) var at = 0
    /// A card before the first stop: what's new, or "take the tour?".
    @Published private(set) var offer: GuideStop?

    func go(_ e: GuideEntry) { if e.opens { want = e.id } }
    func open(_ id: String) { want = id }

    func quick() { read(); offer = nil; stops = Guide.tour; at = 0; show() }
    func news(_ list: [GuideEntry]) { read(); offer = nil; stops = list.map { GuideStop(id: $0.id, title: $0.title, what: $0.what) }; at = 0; show() }
    func step(_ d: Int) { at = min(max(at + d, 0), stops.count - 1); show() }
    func end() { stops = []; offer = nil; read() }
    private func show() { if stops.indices.contains(at) { want = stops[at].id } }
    func read() { Guide.seen = Guide.version }

    private var fresh: [GuideEntry] = []
    /// Once, when a computer is on screen: a newcomer is offered the tour, everyone else what's new since last time.
    func offerOnce(newcomer: Bool) {
        guard stops.isEmpty, offer == nil else { return }
        if newcomer, Guide.seen == nil { offer = GuideStop(id: "tour", title: "Want a quick look around?", what: "\(Guide.tour.count) cards, about a minute."); fresh = []; return }
        fresh = Guide.new(since: Guide.seen ?? "1.1.13")
        guard !fresh.isEmpty else { return read() }
        offer = GuideStop(id: "news", title: fresh.count == 1 ? "One new thing in Triage" : "\(fresh.count) new things in Triage", what: Guide.names(fresh) + ".")
    }
    func accept() { if fresh.isEmpty { quick() } else { news(fresh) } }
}

/// The tour's card, over the real pages, in the look you're wearing.
struct GuideCard: View {
    @ObservedObject private var walk = GuideWalk.shared
    @ObservedObject private var theme = ThemeModel.shared
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            if let o = walk.offer {
                card(o, count: nil) {
                    Button("Not Now") { walk.end() }.buttonStyle(SkinButton(kind: .soft))
                    Button("Show Me") { walk.accept() }.buttonStyle(SkinButton(kind: .main))
                }
            } else if walk.stops.indices.contains(walk.at) {
                let last = walk.at == walk.stops.count - 1
                card(walk.stops[walk.at], count: "\(walk.at + 1) of \(walk.stops.count)") {
                    if walk.at > 0 { Button("Back") { walk.step(-1) }.buttonStyle(SkinButton(kind: .soft)) } else if !last { Button("Skip") { walk.end() }.buttonStyle(SkinButton(kind: .soft)) }
                    Button(last ? "Done" : "Next") { last ? walk.end() : walk.step(1) }.buttonStyle(SkinButton(kind: .main))
                }
            }
        }
        .animation(still ? nil : .snappy(duration: 0.25), value: walk.at)
        .animation(still ? nil : .snappy(duration: 0.25), value: walk.offer)
        .animation(still ? nil : .snappy(duration: 0.25), value: walk.stops.isEmpty)
    }

    private func card<B: View>(_ s: GuideStop, count: String?, @ViewBuilder buttons: () -> B) -> some View {
        let p = theme.palette
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Guide.words(s.title)).type(.headline).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let count { Text(count).type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet) }
            }
            Text(Guide.words(s.what)).type(.callout).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if count != nil, walk.at > 0, walk.at < walk.stops.count - 1 { Button("Skip") { walk.end() }.buttonStyle(.word) }
                Spacer(minLength: 0); buttons()
            }
            .padding(.top, 4)
        }
        .padding(16).frame(maxWidth: 480)
        .background { RoundedRectangle(cornerRadius: p.radius).fill(p.bg).overlay { RoundedRectangle(cornerRadius: p.radius).fill(p.card) } }
        .overlay { RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.accent, lineWidth: 1.5) }
        .shadow(color: .black.opacity(0.3), radius: 18, y: 6)
        .padding(.horizontal, 14)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .id(s.id + s.title)
    }
}

/// Settings › Help: everything Triage can do from here. Tap one to go there.
struct HowToScreen: View {
    @State private var query = ""
    @State private var fresh = Guide.new(since: Guide.seen ?? "1.1.13")
    @State private var copied: String?
    private var lately: [GuideEntry] { Guide.new(since: "1.1.19") }

    private func fits(_ e: GuideEntry, _ s: String) -> Bool {
        let all = Guide.words(([e.title, e.what, s] + (e.how ?? [])).joined(separator: " "))
        return query.split(separator: " ").allSatisfy { all.localizedCaseInsensitiveContains($0) }
    }

    var body: some View {
        Page("How to use Triage") {
            Section {
                Button { GuideWalk.shared.quick() } label: { GoRow(icon: "help", title: "Quick tour", detail: "\(Guide.tour.count) cards, about a minute") }.buttonStyle(.rowPress)
                let n = fresh.isEmpty ? lately : fresh
                if !n.isEmpty { Button { GuideWalk.shared.news(n) } label: { GoRow(icon: "add", title: "What's new", detail: Guide.names(n)) }.buttonStyle(.rowPress) }
                SearchBox("Find a feature", text: $query)
            }
            ForEach(Guide.sections) { s in
                let items = s.items.filter { fits($0, s.title) }
                if !items.isEmpty {
                    Section { ForEach(items) { row($0) } } header: { Text(Guide.words(s.title)) }
                }
            }
            if !Guide.sections.contains(where: { s in s.items.contains { fits($0, s.title) } }) {
                Section { EmptyNote("search", "Nothing by that name", "Try fewer letters.") }
            }
            Section { Text("Touch and hold one to copy a link to it.").type(.footnote).foregroundStyle(Color.quiet) }
        }
        .overlay(alignment: .bottom) { Toast(text: copied) }
        .onAppear { GuideWalk.shared.read() }
    }

    private func row(_ e: GuideEntry) -> some View {
        Button { GuideWalk.shared.go(e) } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Guide.words(e.title)).type(Skins.current.rowTitle).foregroundStyle(Color.ink)
                        if fresh.contains(e) { Text("New").type(.footnote.weight(.semibold)).foregroundStyle(Color.phosphor) }
                    }
                    Text(Guide.words(e.what)).type(.footnote).foregroundStyle(Color.quiet)
                    let how = e.how ?? []
                    ForEach(Array(how.enumerated()), id: \.offset) { n, h in
                        Text(how.count > 1 ? "\(n + 1). \(Guide.words(h))" : Guide.words(h)).type(.footnote).foregroundStyle(Color.quiet)
                    }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if e.opens { Icon("forward").type(.footnote).foregroundStyle(Color.hint).padding(.top, 3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.rowPress).accessibilityElement(children: .combine)
        .contextMenu {
            Button { UIPasteboard.general.string = "triage://go/\(e.id)"; copied = "Link copied"; Task { try? await Task.sleep(for: .seconds(2)); copied = nil } } label: { Label("Copy Link", systemImage: "link") }
        }
    }
}
