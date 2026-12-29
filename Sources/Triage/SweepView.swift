import SwiftUI
import AppKit
import CryptoKit

/// Secrets Sweep: passwords and keys left lying around, the ones that got furthest first.
struct SweepView: View {
    @ObservedObject private var store = SweepStore.shared
    @State private var open = Set<String>(Shots.active ? ["a"] : [])
    @State private var folders: [String] = []
    @State private var left = false
    @State private var said: String?
    @State private var asking: (path: String, find: SecretFind)?

    private var headline: String {
        let all = store.shown, high = all.filter { $0.level == "high" }.count
        if store.busy { return "Looking for passwords and keys." }
        if store.last.at == 0 { return "See what's been left lying around." }
        if all.isEmpty { return "No passwords or keys lying around." }
        return high > 0 ? "\(high.formatted()) key\(high == 1 ? "" : "s") may have leaked." : "\(all.count.formatted()) found. None in Git or online."
    }

    var body: some View {
        ToolPage(tool: .sweep, finding: headline) {
            if store.busy { Button("Stop") { store.halted() } } else { Button(store.last.at == 0 ? "Look Now" : "Look Again") { store.look() } }
        } content: {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if let said { Text(said).font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
                    if store.busy { HStack(spacing: 10) { Busy(); Text(store.place.isEmpty ? "Starting" : "Looking in \(GuardPaths.tilde(store.place))").foregroundStyle(Theme.ink2).lineLimit(1) }.font(.ui(size: 13)) }
                    else { finds; places; leftOnes }
                }
                .padding(.bottom, 20)
            }
        }
        .task { if Shots.active { folders = SweepDemo.folders } else { refresh() } }
        .question($asking) { a in Question(title: "Take it out of your command history?", text: "The lines with \(a.find.shown) in them go. The rest stays. You can't undo this.", answers: [.init(label: "Clear It", danger: true) { clear(a.path, a.find) }]) }
    }
    private func refresh() { let y = store.last.folders; Work.quick.async { let l = store.folders(y); DispatchQueue.main.async { folders = l } } }

    private func group<T: View>(_ title: String, _ note: String? = nil, @ViewBuilder _ rows: () -> T) -> some View { VStack(alignment: .leading, spacing: 8) { Heading(title, note: note); VStack(spacing: 0) { rows() }.glass(12, .group) } }
    private func foot(_ t: String) -> some View { Text(t).font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
    private func row<T: View>(_ title: String, _ hint: String?, first: Bool = false, icon: String? = nil, warm: Bool = false, inset: CGFloat = 0, @ViewBuilder _ right: () -> T) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline(inset: 14) }
            HStack(spacing: 12) {
                if let icon { Icon(icon, size: 14).foregroundStyle(warm ? Theme.warn : Theme.ink2).frame(width: 18) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                    if let hint { Text(hint).font(.ui(size: 12)).foregroundStyle(warm ? Theme.net : Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                right()
            }
            .padding(.leading, inset).padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 44)
        }
    }

    @ViewBuilder private var finds: some View {
        if store.last.at > 0 {
            ForEach([("high", "These may have leaked", "In Git, in a web address, or in a folder that's copied online."), ("mid", "Somewhere they shouldn't be", "In a command history, in Downloads, or in what an AI agent wrote down."), ("low", "Where you'd expect them", "Settings files, only on this Mac.")], id: \.0) { level, title, note in
                let l = Array(store.shown.filter { $0.level == level }.prefix(100))
                if !l.isEmpty { group(title, note) { ForEach(Array(l.enumerated()), id: \.element.id) { i, f in find(f, i == 0) } } }
            }
            foot("\(store.last.files.formatted()) files, \(GuardView.when(store.last.at))\(store.last.stopped ? ", stopped before the end" : ""). A sweep can miss one, and what it isn't sure of is marked.")
        }
    }

    @ViewBuilder private func find(_ f: SecretFind, _ first: Bool) -> some View {
        let on = open.contains(f.print), w = f.worst
        Button { if on { open.remove(f.print) } else { open.insert(f.print) } } label: {
            row("\(f.what) \(f.shown)", w.first.map(SweepStore.say), first: first, icon: "lock", warm: f.level == "high") {
                if !f.sure { Tag("Not sure") }
                if f.places.count > 1 { Tag("\(f.places.count) places") }
                Icon(on ? "chevron.down" : "chevron.right", size: 11).foregroundStyle(Theme.ink2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if on {
            ForEach(Array(w.prefix(12).enumerated()), id: \.offset) { _, p in
                row(SweepStore.say(p), GuardPaths.tilde(p.path) + (p.line > 0 ? ", line \(p.line.formatted())" : ""), inset: 26) {
                    if p.place == "history" { Button("Clear It") { asking = (p.path, f) } }
                    Button("Show File") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p.path)]) }
                }
            }
            if w.count > 12 { row("And \((w.count - 12).formatted()) more", nil, inset: 26) {} }
            row("What to do", SweepStore.act(f), inset: 26) {
                Button("Leave It") { store.leave(f.print) }
                if f.level != "low", let u = f.fix.flatMap(URL.init(string:)) { Button("Turn It Off…") { NSWorkspace.shared.open(u) } }
            }
        }
    }
    private func clear(_ path: String, _ f: SecretFind) { said = store.clear(path, f.print).map { "Cleared \($0.formatted()) line\($0 == 1 ? "" : "s"). An open Terminal window can still have it until it's closed." } ?? "Triage couldn't change that history." }

    private var places: some View {
        group("Where it looks") {
            ForEach(Array(folders.prefix(30).enumerated()), id: \.element) { i, d in
                let mine = store.last.folders.contains(d)
                row(GuardPaths.tilde(d), mine ? "You added it." : "An agent worked here.", first: i == 0) { if mine { Button("Remove") { store.folder(d, false); refresh() }.accessibilityLabel("Remove \(GuardPaths.tilde(d))") } }
            }
            row("Your command history, Downloads, and shell settings", nil, first: folders.isEmpty) {}
            row("What Claude Code and Codex wrote down", "For the last 90 days.") {}
            row("Another folder", "Nothing it finds leaves this Mac, and it never tries one to see if it works.") { Button("Add Folder…") { add() } }
        }
    }
    private func add() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true; p.prompt = "Look Here Too"; p.message = "Look for passwords and keys in this folder too."
        guard p.runModal() == .OK else { return }
        p.urls.forEach { store.folder($0.path, true) }; refresh()
    }

    @ViewBuilder private var leftOnes: some View {
        let hid = store.last.finds.filter { store.last.left.contains($0.print) }
        if !hid.isEmpty {
            if left { group("Ones you left") { ForEach(Array(hid.enumerated()), id: \.element.id) { i, f in row("\(f.what) \(f.shown)", f.worst.first.map(SweepStore.say), first: i == 0) { Button("Show Again") { store.leave(f.print, false) } } } } }
            else { Button("Show \(hid.count.formatted()) You Left") { left = true } }
        }
    }
}

/// The made-up story in the pictures.
enum SweepDemo {
    private static let p = NSHomeDirectory() + "/Projects/website"
    static let folders = [p, NSHomeDirectory() + "/Projects/recipes"]
    static let store: SweepStore = {
        let s = SweepStore("/dev/null/none", NSHomeDirectory(), key: { SymmetricKey(size: .bits256) }), h = NSHomeDirectory()
        func at(_ path: String, _ line: Int, _ place: String, _ project: String = "website") -> SecretPlace { SecretPlace(path: path, line: line, place: place, project: project) }
        s.last.at = Sample.now.timeIntervalSince1970 - 300; s.last.files = 4812
        s.last.finds = [
            SecretFind(print: "a", what: "Stripe key", shown: "sk_live_••••9fQ2", sure: true, places: [at(p + "/src/pay.ts", 14, "git"), at(h + "/.claude/projects/website/1.jsonl", 0, "agent", "Claude Code in website")]),
            SecretFind(print: "b", what: "GitHub token", shown: "ghp_••••4f2a", sure: true, places: [at(p + "/.git/config", 9, "remote")]),
            SecretFind(print: "c", what: "OpenAI key", shown: "sk-proj-••••Zk81", sure: true, places: [at(h + "/.zsh_history", 231, "history", ""), at(p + "/.env", 3, "disk")]),
            SecretFind(print: "d", what: "Google API key", shown: "AIza••••c07e", sure: true, places: [at(h + "/Downloads/config.json", 6, "download", "")]),
            SecretFind(print: "e", what: "Password", shown: "••••••••", sure: false, places: [at(p + "/.env", 1, "disk")]),
        ]
        return s
    }()
}
