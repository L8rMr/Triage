import SwiftUI
import AppKit

// MARK: - The guide: everything Triage can do, and the way to each thing
//
// Themes/guide.json, the same file in all four apps, the README, and the website (Tools/guide/guide.py writes it). Each
// entry has a link, triage://go/<id>, which only ever opens a page: it never does anything.

struct GuideEntry: Decodable, Identifiable, Equatable {
    let id: String, title: String, what: String
    let on: [String: String]
    var how: [String]?, new: String?, keys: [String: String]?

    /// Where it is on a Mac. "": here, with no page of its own. nil: not on a Mac.
    var place: String? { on["mac"] }
    var opens: Bool { place.map { !$0.isEmpty } ?? false }
    var link: String { "triage://go/" + id }
    var symbol: String {
        if let p = place, p.hasPrefix("tool:"), let t = ToolID(rawValue: String(p.dropFirst(5))) { return t.symbol }
        switch (place ?? "").prefix(while: { $0 != "/" }) {
        case "home": return "house"
        case "heart": return "waveform.path.ecg"
        case "apps": return "square.grid.2x2"
        case "hardware": return "cpu"
        case "files": return "folder"
        case "clean": return "externaldrive.badge.minus"
        case "search": return "sparkle.magnifyingglass"
        case "utilities": return "wrench.and.screwdriver"
        case "settings:phone": return "iphone.gen3"
        case "settings:ai": return "text.bubble"
        case "settings:appearance": return "paintpalette"
        case "settings:menubar": return "menubar.rectangle"
        default: return "questionmark.circle"
        }
    }
}

struct GuideSection: Decodable, Identifiable { let title: String, items: [GuideEntry]; var id: String { title } }

enum Guide {
    private struct File: Decodable { let sections: [GuideSection]; let keys: [String: [[String]]] }
    private static let file: File = {
        guard let u = Kit.root?.appendingPathComponent("guide.json"), let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(File.self, from: d) else { return File(sections: [], keys: [:]) }
        return f
    }()

    /// Everything that's on a Mac.
    static let sections: [GuideSection] = file.sections.map { GuideSection(title: words($0.title), items: $0.items.filter { $0.place != nil }) }.filter { !$0.items.isEmpty }
    static var all: [GuideEntry] { sections.flatMap(\.items) }
    static let keys: [(keys: String, what: String)] = (file.keys["mac"] ?? []).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    static func named(_ id: String) -> GuideEntry? { all.first { $0.id == id } }
    static func words(_ s: String) -> String {
        s.replacingOccurrences(of: "{c}", with: "Mac").replacingOccurrences(of: "{trash}", with: "Trash").replacingOccurrences(of: "{bar}", with: "menu bar").replacingOccurrences(of: "{phone}", with: "phone")
    }
    static func steps(_ e: GuideEntry) -> String? {
        guard let h = e.how, !h.isEmpty else { return nil }
        return h.count == 1 ? words(h[0]) : h.enumerated().map { "\($0.offset + 1). \(words($0.element))" }.joined(separator: "\n")
    }

    // MARK: What's new

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    /// The version whose news you've seen. Someone who had Triage before there was a guide has seen none of it.
    static var seen: String {
        get { UserDefaults.standard.string(forKey: "guide.seen") ?? "1.1.13" }
        set { UserDefaults.standard.set(newValue, forKey: "guide.seen") }
    }
    static func after(_ a: String, _ b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
    /// Newest first.
    static func new(since v: String, upTo now: String = version) -> [GuideEntry] {
        all.enumerated().filter { e in e.element.new.map { after($0, v) && !after($0, now) } ?? false }
            .sorted { a, b in a.element.new == b.element.new ? a.offset < b.offset : after(a.element.new!, b.element.new!) }.map(\.element)
    }
    /// "Exposure Map, Rewind, Live Connections, and 4 more"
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

    // MARK: Going there

    /// What a triage://go link asks for: an entry's id. nil: it isn't one of those links.
    static func asked(_ u: URL) -> String? {
        guard u.scheme?.lowercased() == "triage", u.host?.lowercased() == "go" else { return nil }
        return u.path.split(separator: "/").first.map { $0.lowercased() } ?? ""
    }
    /// The page, and in Settings the part of it to scroll to.
    static func route(_ place: String) -> (route: Route, section: SettingsView.Section?, part: String?)? {
        if place.hasPrefix("tool:") { return ToolID(rawValue: String(place.dropFirst(5))).map { ($0.route, nil, nil) } }
        if place.hasPrefix("settings:") {
            let p = place.dropFirst(9).split(separator: "/", maxSplits: 1).map(String.init)
            let s: [String: SettingsView.Section] = ["appearance": .appearance, "phone": .phone, "alerts": .alerts, "menubar": .menubar, "files": .files, "ai": .ai, "privacy": .privacy, "advanced": .advanced, "plan": .plan]
            return p.first.flatMap { s[$0] }.map { (.settings, $0, p.count > 1 ? p[1] : nil) }
        }
        let pages: [String: Route] = ["home": .home, "heart": .heart, "apps": .apps, "hardware": .hardware, "files": .files, "clean": .clean, "search": .search, "utilities": .utilities]
        return pages[place].map { ($0, nil, nil) }
    }
    static func go(_ e: GuideEntry, _ m: AppModel) {
        guard let p = e.place, let r = route(p) else { return }
        if let s = r.section {
            UserDefaults.standard.set(s.rawValue, forKey: "settings.section")
            UserDefaults.standard.set(r.part ?? "", forKey: "settings.jump")
        }
        m.route = r.route
    }

    /// A card for each thing that's new, over its own page.
    static func tour(_ list: [GuideEntry]) -> [TourStep] {
        list.map { e in
            TourStep(route: e.place.flatMap(route)?.route ?? .home, symbol: e.symbol, title: words(e.title), body: words(e.what).replacingOccurrences(of: "`", with: ""), tip: steps(e)?.replacingOccurrences(of: "`", with: ""), action: { go(e, $0) })
        }
    }
}

extension Guide {
    /// `--guide-check`
    static func check() -> Int32 {
        var bad: Int32 = 0
        func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }
        ok(all.count > 50 && keys.count > 10, "\(all.count) things and \(keys.count) keys")
        for e in all where e.opens { ok(route(e.place!) != nil, "\(e.id): \(e.place!) is a page") }
        let tools = Set(all.compactMap(\.place).filter { $0.hasPrefix("tool:") || $0 == "clean" }.map { $0 == "clean" ? "clean" : String($0.dropFirst(5)) })
        for t in ToolID.allCases { ok(tools.contains(t.rawValue), "\(t.title) is in the guide") }
        ok(!all.contains { words($0.title + $0.what + ($0.how ?? []).joined()).contains("{") }, "no blanks left in the words")
        ok(asked(URL(string: "triage://go/exposure")!) == "exposure" && asked(URL(string: "TRIAGE://GO/Rewind/")!) == "rewind" && asked(URL(string: "triage://go")!) == "", "links")
        ok(asked(URL(string: "triage://license?key=x")!) == nil && asked(URL(string: "https://triage.fyi/go/x")!) == nil, "and nothing else")
        let n = new(since: "1.1.13", upTo: "1.1.26"), one = new(since: "1.1.24", upTo: "1.1.25").map(\.id)
        ok(n.first?.new == "1.1.26" && !n.contains { $0.new == "1.1.27" } && one == ["exposure"], "what's new, newest first, and never ahead of this version")
        ok(new(since: "1.1.9", upTo: "1.1.10").isEmpty && after("1.1.10", "1.1.9"), "1.1.10 comes after 1.1.9")
        print(bad == 0 ? "All good" : "\(bad) BAD")
        return bad
    }
}

/// Once after an update: what's new, and a way to see it. It sits where the tour's cards do, in every theme.
struct NewsCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if !model.news.isEmpty, !model.tourActive {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Icon("sparkles").font(.ui(size: 18, weight: .semibold)).foregroundStyle(Theme.accent)
                    Text(model.news.count == 1 ? "One new thing in Triage" : "\(model.news.count) new things in Triage").font(.ui(size: 15, weight: .bold))
                    Spacer()
                }
                Text(Guide.names(model.news)).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Text("They're in Help too (⇧⌘/).").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                    Spacer()
                    Button("Not Now") { model.newsRead() }.buttonStyle(.quiet).foregroundStyle(Theme.ink2)
                    Button("Show Me") { model.startTour(.new) }.buttonStyle(.main).tint(Theme.accent.opacity(0.85))
                }
                .controlSize(.small)
            }
            .padding(18).frame(width: 460)
            .background(Skins.current.asBefore ? AnyShapeStyle(Theme.panel) : AnyShapeStyle(.thickMaterial), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.accent.opacity(0.35)))
            .shadow(color: .black.opacity(0.4), radius: 30, y: 10)
            .padding(.bottom, 26)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Help (the ? button)

struct HelpCenter: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var copied: String?
    /// What was new when this opened (opening it counts as seeing it).
    @State private var fresh = Guide.new(since: Guide.seen)
    private var news: [GuideEntry] { Guide.new(since: "1.1.19") }

    private func fits(_ e: GuideEntry, _ s: String) -> Bool {
        let all = ([e.title, e.what, s] + (e.how ?? []) + [e.keys?["mac"] ?? ""]).map(Guide.words).joined(separator: " ")
        return query.split(separator: " ").allSatisfy { all.localizedCaseInsensitiveContains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHead(title: "Help", note: "Everything Triage can do. Press one to go there.") {
                Button { dismiss() } label: { ToolGlyph(symbol: "xmark") }.buttonStyle(.plain).iconHelp("Close").keyboardShortcut(.cancelAction)
            }
            HStack(spacing: 12) {
                tour(.quick, "Quick tour", "The main pages, in two minutes", "hare")
                let n = fresh.isEmpty ? news : fresh
                if !n.isEmpty { tour(.new, "What's new", n.count == 1 ? "One thing" : "\(n.count) things, one card each", "sparkles") }
            }
            FilterField(hint: "Find a feature or a key", text: $query, search: true)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if query.isEmpty, !news.isEmpty {
                        head("New lately")
                        ForEach(news) { e in row(e, version: true).id("new " + e.id) }
                    }
                    ForEach(Guide.sections) { s in
                        let items = s.items.filter { fits($0, s.title) }
                        if !items.isEmpty { head(s.title); ForEach(items) { e in row(e) } }
                    }
                    let keys = Guide.keys.filter { k in query.isEmpty || (k.keys + " " + k.what + " keys keyboard shortcuts").localizedCaseInsensitiveContains(query) }
                    if !keys.isEmpty {
                        head("Keys")
                        ForEach(keys, id: \.keys) { k in
                            HStack { Text(k.what).font(.ui(size: 13)); Spacer(); Text(k.keys).font(.ui(size: 12)).foregroundStyle(Theme.ink2) }.padding(.vertical, 5).accessibilityElement(children: .combine)
                        }
                    }
                    if keys.isEmpty, !Guide.sections.contains(where: { s in s.items.contains { fits($0, s.title) } }) {
                        Text("Nothing by that name. Try fewer letters.").font(.ui(size: 13)).foregroundStyle(Theme.ink2).padding(.top, 20)
                    }
                    Button("The long tour: \(TourScript.deep.count) stops, about eight minutes") { start(.deep) }.buttonStyle(.quiet).padding(.vertical, 18)
                }
                .padding(.trailing, 6)
            }
        }
        .padding(22)
        .frame(width: 700, height: 680)
        .onAppear { model.newsRead() }
    }

    private func head(_ s: String) -> some View { Heading(s).padding(.top, 18).padding(.bottom, 4) }
    private func start(_ k: TourKind) {
        let list = fresh
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { model.startTour(k, new: list) }
    }

    private func tour(_ kind: TourKind, _ title: String, _ sub: String, _ symbol: String) -> some View {
        Button { start(kind) } label: {
            HStack(spacing: 12) {
                Icon(symbol, size: 24).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(size: 14, weight: .semibold))
                    Text(sub).font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                }
                Spacer()
                Icon("chevron.right", size: 16).foregroundStyle(Theme.ink3)
            }
            .padding(14).frame(maxWidth: .infinity).glass(12, .cell).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ e: GuideEntry, version: Bool = false) -> some View {
        Button { if e.opens { Guide.go(e, model); dismiss() } } label: {
            HStack(alignment: .top, spacing: 12) {
                Icon(e.symbol, size: 20).foregroundStyle(Theme.ink2)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(Guide.words(e.title)).font(.ui(size: 13, weight: .semibold))
                        if fresh.contains(e), !version { Text("New").font(.ui(size: 11, weight: .semibold)).foregroundStyle(Theme.accent) }
                    }
                    Text(.init(Guide.words(e.what))).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                    if !version, let h = Guide.steps(e) { Text(.init(h)).font(.ui(size: 12)).foregroundStyle(Theme.ink2).padding(.top, 2) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                if version, let v = e.new { Text(v).font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
                else if let k = e.keys?["mac"] { Text(k).font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
                if copied == e.id { Text("Link copied").font(.ui(size: 12)).foregroundStyle(Theme.accent) }
                if e.opens { Icon("chevron.right", size: 14).foregroundStyle(Theme.ink3).padding(.top, 2) }
            }
            .padding(.vertical, 9).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glass(10, .row, inset: 0)
        .contextMenu {
            if e.opens { Button("Open") { Guide.go(e, model); dismiss() } }
            Button("Copy Link") {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(e.link, forType: .string)
                copied = e.id; DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if copied == e.id { copied = nil } }
            }
        }
    }
}
