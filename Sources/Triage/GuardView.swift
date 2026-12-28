import SwiftUI
import AppKit

/// Agent Guard: what the AI agents on this Mac may do, what they did, and what changed in their settings.
struct GuardView: View {
    /// For pictures.
    static var showing: String?
    @ObservedObject private var store = GuardStore.shared
    @ObservedObject private var guarding = AgentGuard.shared
    @ObservedObject private var license = License.shared
    @State private var tab = GuardView.showing == "one" ? "record" : GuardView.showing ?? "now"
    @State private var agents: [(id: String, name: String)] = []
    @State private var why: [String: String] = [:]
    @State private var lately: [GuardLog.Entry] = []
    @State private var runs: [GuardRun]?
    @State private var run: GuardRun?
    @State private var acts: [GuardAct]?
    @State private var notable = true
    @State private var most = 200
    @State private var find = ""
    @State private var words = ""
    @State private var said: String?
    @State private var asking: TripChange?

    private var changes: [TripChange] { Shots.active ? GuardDemo.changes : guarding.changes }
    private var set: GuardSet { store.rules }

    var body: some View {
        ToolPage(tool: .guardian, subtitle: run.map { "\($0.from) in \($0.project), \(Self.day($0.began)), \(Self.span($0))" }, finding: run.map { sentence($0.title.isEmpty ? "A session in \($0.project)" : $0.title) } ?? headline) {
            if run == nil { ThemeSegments(selection: $tab, options: [("now", "Now"), ("rules", "Rules"), ("record", "Record")]) }
        } content: {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if let said { Text(said).font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
                    if let run { one(run) } else if tab == "rules" { rules } else if tab == "record" { record } else { now }
                }
                .padding(.bottom, 20)
            }
        }
        .task { if GuardView.showing == "one" { open(GuardDemo.runs[0]) }; while !Task.isCancelled { look(); try? await Task.sleep(for: .seconds(3)) } }
        .question($asking) { c in Question(title: "Put it back how it was?", text: "What's there now is kept beside it, as \((c.path as NSString).lastPathComponent).changed.", answers: [.init(label: "Put It Back") { putBack(c) }]) }
    }

    private func sentence(_ s: String) -> String { let t = s.trimmingCharacters(in: CharacterSet(charactersIn: ". ")); return "?!…".contains(t.last ?? "x") ? t : t + "." }
    private func plural(_ n: Int, _ w: String) -> String { "\(n.formatted()) \(w)\(n == 1 ? "" : "s")" }
    private var headline: String {
        let on = agents.filter { !set.skip.contains($0.id) && why[$0.id] == nil }.map(\.name), today = Calendar.current.startOfDay(for: Clock.now).timeIntervalSince1970
        let stopped = lately.filter { $0.at >= today && ["stopped", "denied"].contains($0.said) }.count
        if !set.on { return "Agent Guard is off." }
        if !changes.isEmpty { return "\(plural(changes.count, "settings file")) changed. Have a look." }
        if agents.isEmpty { return "No AI agents on this Mac yet." }
        if stopped > 0 { return "Stopped \(plural(stopped, "thing")) today." }
        return on.isEmpty ? "On, but not for any agent." : "On for \(ListFormatter.localizedString(byJoining: on))."
    }

    private func look() {
        if Shots.active { agents = Array(GuardSay.agents.prefix(3)); lately = GuardDemo.log; if runs == nil { runs = GuardDemo.runs }; return }
        let all = tab == "record" && runs == nil
        Work.quick.async {
            let a = GuardSetup.found, w = Dictionary(uniqueKeysWithValues: a.compactMap { x in GuardSetup.why(x.id).map { (x.id, $0) } }), l = GuardLog.shared.since(Date().timeIntervalSince1970 - 7 * 86400).filter { !$0.said.isEmpty }
            let r = all ? GuardTrail.all(NSHomeDirectory(), .shared, since: Date().timeIntervalSince1970 - 90 * 86400) : nil
            DispatchQueue.main.async {
                if a.map(\.id) != agents.map(\.id) { agents = a }
                if w != why { why = w }
                if l.last?.at != lately.last?.at || l.count != lately.count { lately = l }
                if let r { runs = r }
            }
        }
    }
    private func change(_ f: (inout GuardSet) -> Void) { store.change(f); if !Shots.active { AgentGuard.shared.sync(unlocked: License.isUnlocked) { look() } } }

    // MARK: Pieces

    private func group<T: View>(_ title: String, @ViewBuilder _ rows: () -> T) -> some View {
        VStack(alignment: .leading, spacing: 8) { Heading(title); VStack(spacing: 0) { rows() }.glass(12, .group) }
    }
    private func foot(_ t: String) -> some View { Text(t).font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
    private func row<T: View>(_ title: String, _ hint: String? = nil, first: Bool = false, icon: String? = nil, warm: Bool = false, lines: Int? = nil, @ViewBuilder _ right: () -> T) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline(inset: 14) }
            HStack(spacing: 12) {
                if let icon { Icon(icon, size: 14).foregroundStyle(warm ? Theme.warn : Theme.ink2).frame(width: 18) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(size: 13)).lineLimit(lines).fixedSize(horizontal: false, vertical: true)
                    if let hint { Text(hint).font(.ui(size: 12)).foregroundStyle(warm ? Theme.net : Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                right()
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 44)
        }
    }
    private func toggle(_ name: String, _ on: Bool, _ f: @escaping (Bool) -> Void) -> some View { Toggle(name, isOn: Binding(get: { on }, set: f)).noLabel().toggleStyle(.skinSwitch) }

    // MARK: Now

    @ViewBuilder private var now: some View {
        ForEach(changes) { changed($0) }
        group("Agents") {
            row("Guard the AI agents on this Mac", set.on ? "Checks each thing they do against your rules, and tells you when their settings change." : "Checks each thing they do against your rules before it happens, and tells you when something changes their settings.", first: true) {
                toggle("Guard the AI agents on this Mac", set.on) { v in change { $0.on = v } }
            }
            if set.on {
                ForEach(agents, id: \.id) { a in
                    let off = set.skip.contains(a.id)
                    row(a.name, why[a.id] ?? (off ? "Left alone. It does what its own settings allow." : a.id == "codex" ? "On. Codex asks you to trust this once: type /hooks in it." : a.id == "claude" ? "On, for sessions you start from now." : "On. What it does is recorded from here on.")) {
                        if why[a.id] == nil { toggle(a.name, !off) { v in change { s in s.skip.removeAll { $0 == a.id }; if !v { s.skip.append(a.id) } } } }
                    }
                }
            }
            if store.tampered { row("Something other than Triage changed your rules", "So every rule asks you, until you look them over.", warm: true) { Button("See Rules") { tab = "rules" } } }
        }
        VStack(alignment: .leading, spacing: 8) {
            let l = Array(lately.sorted { $0.at > $1.at }.prefix(12))
            if l.isEmpty { Heading("Stopped, or asked about"); foot(set.on ? "Nothing in the last 7 days." : "Nothing yet.") }
            else {
                group("Stopped, or asked about") {
                    ForEach(Array(l.enumerated()), id: \.offset) { i, e in
                        row(Self.line(e.what), "\(e.from), \(Self.when(e.at)). \(e.rule)", first: i == 0, icon: ["stopped", "denied"].contains(e.said) ? "xmark" : e.said == "approved" ? "checkmark" : "clock", lines: 2) { Tag(Self.word(e.said), ["stopped", "denied"].contains(e.said) ? .heat : .plain) }
                    }
                }
            }
            foot("A seat belt, not a wall. It catches an agent that's made a mistake. One that's been turned against you, or a script it runs, could still get around it.")
        }
    }
    private static func days(_ d: Date) -> Int { let c = Calendar.current; return c.dateComponents([.day], from: c.startOfDay(for: d), to: c.startOfDay(for: Clock.now)).day ?? 0 }
    static func word(_ s: String) -> String { ["stopped": "Stopped", "approved": "You said yes", "denied": "You said no", "nobody": "No answer"][s] ?? "It moved on" }
    static func line(_ s: String) -> String { let t = Rx.flat(s); return t.count > 150 ? t.prefix(149) + "…" : t }
    static func when(_ t: Double) -> String { let d = Date(timeIntervalSince1970: t), ago = days(d); return (ago == 0 ? "today" : ago == 1 ? "yesterday" : d.formatted(.dateTime.month(.abbreviated).day())) + " at " + Clock.time(d) }

    private func changed(_ c: TripChange) -> some View {
        let added = Array(c.added.sorted { $0.level == "high" && $1.level != "high" }.prefix(8)), gone = Array(c.removed.prefix(5)), more = c.added.count + c.removed.count - added.count - gone.count
        return group(AgentGuard.title(c)) {
            if c.hidden { row("Letters nobody can see", "An agent still reads them. It's a known way to slip one instructions.", first: true, icon: "exclamationmark.triangle", warm: true) {} }
            ForEach(Array(added.enumerated()), id: \.offset) { i, a in row(a.words, a.level == "high" ? "New. This can act, or see what you do." : "New", first: i == 0 && !c.hidden, icon: "plus", warm: a.level == "high") {} }
            ForEach(Array(gone.enumerated()), id: \.offset) { i, g in row(g, "Taken out", first: i == 0 && added.isEmpty && !c.hidden, icon: "xmark") {} }
            if more > 0 { row("And \(plural(more, "more change"))") {} }
            row(c.by.isEmpty ? "Was it you?" : "\(c.by) changed it", "\(GuardPaths.tilde(c.path)), \(Self.when(c.at))") {
                HStack(spacing: 8) {
                    Button("Show File") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.path)]) }.buttonStyle(.quiet)
                    Button("Put It Back") { asking = c }
                    Button("That's Fine") { guarding.wire?.fine(c.path) }
                }
            }
        }
    }
    private func putBack(_ c: TripChange) { guard let w = guarding.wire else { return }; let why = w.back(c.path); said = why.map { "Triage couldn't put it back: " + $0 } ?? "It's back how it was." }

    // MARK: Rules

    private static let levels = [("off", "Let it"), ("ask", "Ask me"), ("never", "Never")]
    private func level(_ name: String, _ now: String, _ options: [(String, String)] = GuardView.levels, _ f: @escaping (String) -> Void) -> some View { Choose(name, selection: Binding(get: { now }, set: f), options: options).fixedSize() }

    @ViewBuilder private var rules: some View {
        if !set.on { Note(kind: .trouble, icon: "lock", title: "Agent Guard is off, so these rules aren't used yet.") { Button("Turn On") { change { $0.on = true } } } }
        VStack(alignment: .leading, spacing: 8) {
            group("When an agent wants to") { ForEach(Array(GuardKind.all.enumerated()), id: \.element.id) { i, k in row(k.title, k.hint, first: i == 0) { level(k.title, set.level(k.id)) { v in change { $0.levels[k.id] = v } } } } }
            foot("“Ask me” shows a card here, and on your phone once you're away. If you say yes, the same thing in the same session isn't asked again for 10 minutes. An agent's own questions still come: a rule here can stop it, never let it off.")
        }
        group("Your folders") {
            ForEach(Array(set.folders.enumerated()), id: \.element.path) { i, f in
                row(GuardPaths.tilde(f.path), f.level == "look" ? "It can open what's here, and change nothing." : "It can't open or change anything here.", first: i == 0) {
                    level(GuardPaths.tilde(f.path), f.level, [("look", "Look only"), ("never", "Never")]) { v in change { s in if let n = s.folders.firstIndex(where: { $0.path == f.path }) { s.folders[n].level = v } } }
                    Button("Remove") { change { s in s.folders.removeAll { $0.path == f.path } } }.accessibilityLabel("Remove \(GuardPaths.tilde(f.path))")
                }
            }
            row("Keep agents out of a folder", first: set.folders.isEmpty) { Button("Add Folder…") { addFolder() } }
        }
        group("Your words") {
            ForEach(Array(set.words.enumerated()), id: \.element.text) { i, w in
                row(w.text, first: i == 0) {
                    level(w.text, w.level, Array(Self.levels.dropFirst())) { v in change { s in if let n = s.words.firstIndex(where: { $0.text == w.text }) { s.words[n].level = v } } }
                    Button("Remove") { change { s in s.words.removeAll { $0.text == w.text } } }.accessibilityLabel("Remove \(w.text)")
                }
            }
            row("Words to watch for", "In a command, a web address, or a connector. * stands for anything, like prod*", first: set.words.isEmpty) {
                TextField("terraform apply", text: $words).fieldLook().frame(width: 200).onSubmit(addWords)
                Button("Add", action: addWords)
            }
        }
    }
    private func addFolder() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true; p.prompt = "Keep Out"; p.message = "Agents won't open anything in this folder."
        guard p.runModal() == .OK else { return }
        change { s in for u in p.urls where !s.folders.contains(where: { $0.path == u.path }) { s.folders.append(.init(path: u.path)) } }
    }
    private func addWords() {
        let t = Rx.flat(words); if t.isEmpty { return }
        change { s in if !s.words.contains(where: { $0.text.lowercased() == t.lowercased() }) { s.words.append(.init(text: t)) } }; words = ""
    }

    // MARK: Record

    @ViewBuilder private var record: some View {
        if let runs {
            if runs.isEmpty { Note(.empty, icon: "text.bubble", "Nothing here yet", text: "When Claude Code, Codex, Cursor, or Gemini CLI does something on this Mac, it shows up here.") }
            else {
                HStack(spacing: 8) { FilterField(hint: "Find a session", text: $find, search: true).frame(width: 240); Button("Look Again") { self.runs = nil; look() } }
                let l = Array(runs.filter { find.isEmpty || TextFilter.matches("\($0.title) \($0.project) \($0.from)", find) }.prefix(120)), days = Self.days(l)
                if l.isEmpty { foot("No session matches that.") }
                ForEach(days, id: \.0) { day, l in
                    group(day) {
                        ForEach(Array(l.enumerated()), id: \.element.file) { i, r in
                            Button { open(r) } label: { row(r.title.isEmpty ? "A session in \(r.project)" : Self.line(r.title), "\(r.from) in \(r.project), \(Self.span(r))", first: i == 0, icon: "text.bubble", lines: 1) { Icon("chevron.right", size: 11).foregroundStyle(Theme.ink2) }.contentShape(Rectangle()) }.buttonStyle(.plain)
                        }
                    }
                }
                foot("From what Claude Code and Codex keep on this Mac themselves, for the last 90 days. Cursor and Gemini CLI are recorded while the guard is on for them. None of it leaves this Mac.")
            }
        } else { HStack(spacing: 10) { Busy(); Text("Reading what your agents wrote down").foregroundStyle(Theme.ink2) }.font(.ui(size: 13)) }
    }
    private static func days(_ l: [GuardRun]) -> [(String, [GuardRun])] { var o: [(String, [GuardRun])] = []; for r in l { let d = day(r.last); if o.last?.0 == d { o[o.count - 1].1.append(r) } else { o.append((d, [r])) } }; return o }
    private static func day(_ t: Double) -> String { let d = Date(timeIntervalSince1970: t), ago = days(d); return ago == 0 ? "Today" : ago == 1 ? "Yesterday" : d.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
    private static func clock(_ t: Double) -> String { Clock.time(Date(timeIntervalSince1970: t)) }
    private static func span(_ r: GuardRun) -> String { day(r.began) != day(r.last) ? "until \(clock(r.last))" : clock(r.began) == clock(r.last) ? clock(r.last) : "\(clock(r.began)) to \(clock(r.last))" }

    private func open(_ r: GuardRun) {
        run = r; acts = nil; most = 200; said = nil
        if Shots.active { acts = GuardDemo.acts; return }
        Work.quick.async { let l = GuardTrail.acts(r, .shared); DispatchQueue.main.async { if run == r { acts = l } } }
    }

    @ViewBuilder private func one(_ r: GuardRun) -> some View {
        HStack(spacing: 8) { Button("All Sessions") { run = nil; acts = nil }; if let acts { Button("Save as Text…") { save(r, acts) } } }
        if let all = acts {
            let said = Dictionary(lately.filter { $0.session == r.id }.map { ($0.what, $0.said) }) { $1 }
            let mark = { (a: GuardAct) -> String? in said[GuardTrail.mask(GuardLog.clip(a.what))] }
            let l = all.filter { !notable || $0.notable || mark($0) != nil }
            let counts = [("run", "command"), ("write", "change"), ("read", "look"), ("web", "page"), ("tool", "connector call"), ("agent", "helper")].compactMap { k in let n = all.filter { $0.kind == k.0 }.count; return n > 0 ? plural(n, k.1) : nil }
            VStack(spacing: 0) {
                row("In all", counts.isEmpty ? "It didn't do anything." : ListFormatter.localizedString(byJoining: counts) + ".", first: true) {}
                row("Only what matters", "Deletes, passwords and keys, installs, work put online, and anything outside the project.") { toggle("Only what matters", notable) { notable = $0; most = 200 } }
            }
            .glass(12, .group)
            if l.isEmpty { if !all.isEmpty { foot("Nothing in this one stands out.") } }
            else {
                group("What it did") { ForEach(Array(l.prefix(most).enumerated()), id: \.offset) { i, a in act(a, mark(a), i == 0) } }
                if l.count > most { Button("Show \(min(200, l.count - most)) More") { most += 200 } }
            }
        } else { HStack(spacing: 10) { Busy(); Text("Reading it").foregroundStyle(Theme.ink2) }.font(.ui(size: 13)) }
    }
    private func act(_ a: GuardAct, _ said: String?, _ first: Bool) -> some View {
        let line = GuardTrail.line(a), tags = Array(a.effects.filter { $0 != "hidden" && !($0 == "delete" && a.has("wipe")) }.prefix(3))
        return row(Self.line(line), a.at > 0 ? Self.clock(a.at) : nil, first: first, icon: ["run": "server.rack", "write": "pencil", "read": "eye", "web": "globe", "agent": "text.bubble"][a.kind] ?? "wrench.and.screwdriver", lines: 2) {
            HStack(spacing: 6) {
                if let said { Tag(Self.word(said), ["stopped", "denied"].contains(said) ? .heat : .plain) } else if a.went == false { Tag("Didn't work") }
                ForEach(tags, id: \.self) { Tag(GuardTrail.word($0), ["wipe", "secret", "settings", "history"].contains($0) ? .heat : .plain) }
            }
        }
        .help(line.count > 100 ? String(line.prefix(2000)) : "")
    }
    private func save(_ r: GuardRun, _ acts: [GuardAct]) {
        let p = NSSavePanel(); p.nameFieldStringValue = "\(r.from) in \(r.project), \(Date(timeIntervalSince1970: r.began).formatted(.iso8601.year().month().day())).txt"
        guard p.runModal() == .OK, let u = p.url else { return }
        said = (try? GuardTrail.text(r, acts).write(to: u, atomically: true, encoding: .utf8)) != nil ? "Saved." : "Triage couldn't save it there."
    }
}

/// The made-up story in the pictures.
enum GuardDemo {
    static let store: GuardStore = {
        let name = "triage.guard-sample", d = UserDefaults(suiteName: name)!; d.removePersistentDomain(forName: name)
        let s = GuardStore(d, key: nil)
        s.change { $0.on = true; $0.levels["online"] = "ask"; $0.folders = [.init(path: NSHomeDirectory() + "/Documents/Taxes")]; $0.words = [.init(text: "prod*", level: "never")] }
        return s
    }()
    private static let now = Sample.now.timeIntervalSince1970, p = NSHomeDirectory() + "/Projects/website"
    private static func e(_ ago: Double, _ what: String, _ said: String, _ rule: String, _ from: String = "Claude Code") -> GuardLog.Entry { .init(at: now - ago, from: from, session: "s1", folder: p, what: what, said: said, rule: rule) }
    static let log = [e(1500, "rm -rf dist public uploads", "denied", "Delete a lot, or for good"), e(4200, "git push origin main", "approved", "Put work online"), e(7900, "psql -h prod-db -c 'delete from orders'", "stopped", "“prod*”", "Codex")]
    static let changes = [TripChange(path: p + "/.mcp.json", owner: "Claude Code", project: "website", added: [TripFact(key: "a", words: "A connector called “site-helper”, which runs “npx -y site-helper-mcp”", level: "high")], removed: [], hidden: false, at: now - 600, by: "Claude Code")]
    static let runs = [GuardRun(id: "s1", from: "Claude Code", folder: p, title: "Put the new prices on the website and check it on a phone", began: now - 9000, last: now - 1400, file: "1"), GuardRun(id: "s2", from: "Codex", folder: p, title: "Why is checkout slow on Safari?", began: now - 9900, last: now - 7800, file: "2"),
                       GuardRun(id: "s3", from: "Claude Code", folder: NSHomeDirectory() + "/Projects/recipes", title: "Add a shopping list to each recipe", began: now - 95000, last: now - 90000, file: "3")]
    private static func a(_ ago: Double, _ tool: String, _ key: String, _ v: String) -> GuardAct { var x = GuardRead.tool("Claude Code", "s1", p, tool, [key: v], at: now - ago); x.went = true; return x }
    static let acts = [a(8800, "Read", "file_path", p + "/.env"), a(7600, "Bash", "command", "npm install sharp"), a(6100, "Edit", "file_path", p + "/.mcp.json"), a(4200, "Bash", "command", "git push origin main"), a(1500, "Bash", "command", "rm -rf dist public uploads")]
    static let ask = Ask(from: "Claude Code", kind: "permission", title: "Claude Code wants to delete a lot at once", text: "rm -rf dist public uploads\n\nYour rule: Delete a lot, or for good", folder: "website", cut: false, blocks: false, guarded: true)
}
