import SwiftUI
import UserNotifications

// MARK: - Answering an AI agent
//
// A computer sends what Claude Code or Codex wants to do; the answer goes back over the same encrypted link and only
// counts from a phone with Full control. The id says how much the notification may do (see AskRule), because it's all
// that survives iCloud's push.

struct PhoneAsk: Decodable, Identifiable, Equatable {
    struct Choice: Decodable, Equatable { let question: String; let many: Bool; let options: [String] }
    let id: String, from: String, kind: String, title: String, text: String
    var folder: String? = nil
    var cut: Bool? = nil
    var choices: [Choice]? = nil
    /// The agent's own few words for what a command does.
    var about: String? = nil
    /// From an AI app that uses Triage as a connector: Triage wrote these words itself, so there's no command to make sense of.
    var connector: Bool? = nil

    /// The project's folder by its own name.
    var place: String? { folder.flatMap { f in f.isEmpty ? nil : f.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) } }

    /// "Claude Code wants to run 3 commands": the title, with how much there is to read.
    var headline: String {
        guard kind == "permission", title.hasSuffix("wants to run") else { return title }
        let n = text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        return n > 1 ? "\(title) \(n) commands" : "\(title) a command"
    }
}

/// What a request does, in plain words, for people who don't read commands. Worked out here from the request itself, not
/// from what the agent says about it, and it never calls anything safe: at most, that it only reads. Android's is the same.
enum AskPlain {
    static let unknown = "Triage can't tell what this does. If you can't either, deny it."
    private static let rules: [(String, String)] = [
        (#"\brm\s|\brmdir\b|\bdel\s|\berase\s|remove-item|git\s+clean|reset\s+--hard|drop\s+(table|database)|\btruncate\b|\bmkfs|\bdd\s+if=|\s-delete\b|\bshred\b|\bunlink\b"#, "It can delete things."),
        (#"\bsudo\b|\brunas\b|\bchmod\b|\bchown\b|\blaunchctl\b|\bcrontab\b|\breg\s+add\b|\bdefaults\s+write\b|\bschtasks\b|set-executionpolicy"#, "It can change how the computer is set up."),
        (#"\.env\b|id_rsa|\.ssh\b|credential|keychain|password|secret|\btoken\b|\.pem\b|\.p8\b"#, "It touches passwords or keys."),
        (#"git\s+push|npm\s+publish|\bgh\s+(pr|release|repo|api)\b|deploy|\bvercel\b|\bnetlify\b|\bscp\b|\brsync\b|\baws\s|\bgcloud\s|docker\s+push|\bkubectl\b|terraform\s+apply"#, "It sends work online."),
        (#"\bnpm\s+(i|install|ci|add)\b|\bnpx\s|\b(yarn|pnpm|bun)\s+(add|install)\b|\bpip3?\s+install|\bbrew\s+install|\bapt(-get)?\s+install|\bwinget\s+install|\bchoco\s+install|\bcargo\s+install|\|\s*(ba|z)?sh\b"#, "It installs software from the internet."),
        (#"\bkill(all)?\s|\bpkill\b|\btaskkill\b|stop-process|\bshutdown\b|\breboot\b"#, "It can close running programs."),
        (#"\bcurl\b|\bwget\b|invoke-webrequest|\bssh\s"#, "It talks to the internet."),
        (#"\bgit\s+(commit|add|merge|rebase|checkout|switch|stash|pull)\b"#, "It changes the project's saved history."),
        (#"\b(npm|yarn|pnpm|bun)\s+(run\b|test\b|start\b|build\b)|\bmake\b|\bpytest\b|\b(cargo|swift|go|dotnet)\s+(build|test|run)\b|\bgradlew?\b|\bxcodebuild\b"#, "It runs the project's own scripts."),
    ]

    static func notes(title: String, text: String) -> [String] {
        let name = String(text.prefix { $0 != "\n" }.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last ?? "")
        if title.hasSuffix("wants to change a file") { return ["It changes one file: \(name)."] }
        if title.hasSuffix("wants to read a file") { return ["It reads one file, \(name), and changes nothing."] }
        if title.hasSuffix("wants to open") { return ["It opens a web address."] }
        if title.hasSuffix("has a plan") { return ["It's a plan. Approve it, and the agent starts."] }
        guard title.hasSuffix("wants to run") else { return [unknown] }
        let t = text.lowercased()
        var out = rules.filter { t.range(of: $0.0, options: .regularExpression) != nil }.map(\.1)
        if out.isEmpty { return [onlyReads(t) ? "It only reads. Nothing changes." : unknown] }
        if out.count > 1 { out.removeAll { $0 == "It talks to the internet." } }        // the others say more
        return out
    }

    /// Every part is a command that can't change anything, with nothing that writes, or runs something else, tucked inside.
    private static func onlyReads(_ t: String) -> Bool {
        if [">", "$(", "`", "<(", "-exec", "-ok", "-fprint", "-fls", "--output", " -o", "--pre", "ext-diff"].contains(where: t.contains) { return false }
        let looks: Set<String> = ["ls", "pwd", "cat", "head", "tail", "wc", "grep", "find", "which", "whoami", "echo", "dir", "type"]
        let parts = t.split(whereSeparator: { "\n;|&".contains($0) }).map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }.filter { !$0.isEmpty }
        return !parts.isEmpty && parts.allSatisfy { looks.contains($0[0]) || ($0[0] == "git" && $0.count > 1 && ["status", "log", "diff", "show"].contains($0[1])) }
    }
}

/// Which buttons a notification gets. Pure, so it's tested.
enum AskRule {
    static let approve = "TRIAGE_APPROVE", deny = "TRIAGE_DENY", reply = "TRIAGE_REPLY", open = "TRIAGE_OPEN"
    /// "ask-p-…": short enough to read in full on the notification, so it may carry Approve. "l": has to be opened.
    static func category(_ id: String) -> String? {
        guard id.hasPrefix("ask-") else { return nil }
        switch id.dropFirst(4).prefix(2) {
        case "p-": return "TRIAGE_ASK_P"
        case "r-": return "TRIAGE_ASK_R"
        default: return "TRIAGE_ASK_L"
        }
    }

    /// What a tapped button sends; nil when it isn't an answer (it opens Triage instead).
    static func payload(_ action: String, id: String, text: String?) -> [String: Any]? {
        switch action {
        case approve: return category(id) == "TRIAGE_ASK_P" ? ["id": id, "answer": "allow"] : nil
        case deny: return category(id) == nil ? nil : ["id": id, "answer": "deny"]
        case reply:
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return category(id) == "TRIAGE_ASK_R" && !t.isEmpty ? ["id": id, "answer": "reply", "message": t] : nil
        default: return nil
        }
    }

    static var categories: [UNNotificationCategory] {
        // Approve and Reply need the phone unlocked: otherwise anyone holding it could run commands on the computer
        let yes = UNNotificationAction(identifier: approve, title: "Approve", options: [.authenticationRequired], icon: UNNotificationActionIcon(systemImageName: "checkmark.circle"))
        let no = UNNotificationAction(identifier: deny, title: "Deny", options: [.destructive], icon: UNNotificationActionIcon(systemImageName: "xmark.circle"))
        let say = UNTextInputNotificationAction(identifier: reply, title: "Reply", options: [.authenticationRequired], icon: UNNotificationActionIcon(systemImageName: "arrowshape.turn.up.left"),
                                                textInputButtonTitle: "Send", textInputPlaceholder: "What should it do next?")
        let look = UNNotificationAction(identifier: open, title: "Open to Answer", options: [.foreground])
        return [("TRIAGE_ASK_P", [yes, no]), ("TRIAGE_ASK_R", [say]), ("TRIAGE_ASK_L", [look])].map {
            UNNotificationCategory(identifier: $0.0, actions: $0.1, intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: "Your AI needs an answer", options: [])
        }
    }
}

@MainActor final class AskCenter: ObservableObject {
    static let shared = AskCenter()

    struct Open: Identifiable, Equatable {
        let id: String; let computer: String
        /// Not one alert: the Alerts page.
        static let list = "alerts"
    }
    /// The answer sheet: set by a tapped notification, or the bar in the app.
    @Published var open: Open?
    /// Waiting for an answer, by computer.
    @Published private(set) var waiting: [String: [PhoneAsk]] = [:]

    var first: (computer: String, ask: PhoneAsk)? {
        waiting.sorted { $0.key < $1.key }.compactMap { c, a in a.first.map { (c, $0) } }.first
    }

    /// Everything waiting, on every connected computer.
    var everything: [(computer: String, ask: PhoneAsk)] { waiting.sorted { $0.key < $1.key }.flatMap { c, a in a.map { (computer: c, ask: $0) } } }

    /// What's waiting on a computer right now. An empty list from an older one, or a view-only phone.
    @discardableResult func refresh(_ link: MacLink) async -> [PhoneAsk] {
        guard link.phase == .ready, link.mode == "full", link.ops.contains("aiAsks"), link.mayAsk else { waiting[link.macName] = nil; return [] }
        guard let d = try? await link.call("aiAsks"), let list = d["asks"], let asks: [PhoneAsk] = decode(list) else { return waiting[link.macName] ?? [] }
        waiting[link.macName] = asks.isEmpty ? nil : asks
        if link.isDemo { return asks }          // made up: it isn't written down
        for a in asks { AlertLog.shared.add(id: a.id, title: a.headline, body: a.text, computer: link.macName, late: true) }
        AlertLog.shared.still(Set(asks.map(\.id)), on: link.macName)
        return asks
    }

    /// That computer is gone from this phone (the sample, when you leave it).
    func forget(_ computer: String) { waiting[computer] = nil; if open?.computer == computer { open = nil } }

    /// Settled somewhere (here, another phone, or the computer): take it down everywhere on this phone.
    func gone(_ id: String) {
        AlertLog.shared.over(id)
        for (c, a) in waiting { let left = a.filter { $0.id != id }; waiting[c] = left.isEmpty ? nil : left }
        if open?.id == id { open = nil }
        let n = UNUserNotificationCenter.current()
        n.getDeliveredNotifications { all in
            let ids = all.filter { $0.request.identifier == id || $0.request.content.userInfo["alertID"] as? String == id }.map(\.request.identifier)
            if !ids.isEmpty { n.removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }

    /// Sends an answer, connecting first when Triage isn't open. Returns why it didn't get there, or nil.
    func send(_ payload: [String: Any], to computer: String) async -> String? {
        let had = Links.shared.link(for: computer)?.phase == .ready
        guard let link = await Links.shared.reachable(computer, seconds: 24) else {
            return "Couldn't reach \(computer), so nothing was sent. It's still waiting there."
        }
        defer { if !had, UIApplication.shared.applicationState == .background { link.suspend() } }
        do {
            _ = try await link.call("aiAnswer", payload)
            if let id = payload["id"] as? String {
                AlertLog.shared.settle(id, payload["answer"] as? String == "allow" ? "approved" : payload["answer"] as? String == "deny" ? "denied" : "answered")
                gone(id)
            }
            return nil
        } catch { return error.localizedDescription }
    }

    /// A button on the notification, with Triage in the background (or not running). iOS gives us about 30 seconds.
    func fromNotification(_ payload: [String: Any], computer: String, title: String) async {
        let task = UIApplication.shared.beginBackgroundTask(withName: "triage.answer")
        defer { if task != .invalid { UIApplication.shared.endBackgroundTask(task) } }
        guard let why = await send(payload, to: computer) else { return }
        // never leave someone thinking they approved (or stopped) something when they didn't
        let c = UNMutableNotificationContent()
        c.title = "Your answer didn't get through"
        c.subtitle = title
        c.body = why
        c.sound = .default
        c.categoryIdentifier = "TRIAGE_ASK_L"
        c.userInfo = ["computer": computer, "alertID": payload["id"] as? String ?? ""]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "answer-failed", content: c, trigger: nil))
    }
}

extension Links {
    /// This computer, connected: the link that's up, or a new one that gets there within `seconds`. On main.
    @MainActor func reachable(_ name: String, seconds: Double) async -> MacLink? {
        guard !name.isEmpty else { return nil }
        // started by a notification, nothing has been read yet
        if link(for: name) == nil, !CloudDirectory.shared.macs.contains(where: { $0.name == name }) { await CloudDirectory.shared.refresh() }
        let end = Date().addingTimeInterval(seconds)
        let l: MacLink
        var was = -1            // a link says "ready" while it sleeps in the background: only a new session, or an answer, proves it
        if let up = link(for: name) {
            l = up
            if l.phase == .ready {
                if (try? await l.call("info", timeout: 4)) != nil { return l }
                was = l.session
                l.suspend()
            }
            l.resume()
        }
        else if active.phase == .idle || active.macName.isEmpty || active.macName == name { l = active; l.reach(name, lan: []) }
        else { guard let extra = extraLink() else { return nil }; l = extra; l.reach(name, lan: []) }
        while Date() < end {
            if l.phase == .ready, l.session != was { return l }
            if case .failed = l.phase, Date().addingTimeInterval(3) < end { l.reach(name, lan: []); try? await Task.sleep(for: .seconds(2)) }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return nil
    }
}

/// Over any page: something's waiting for you.
struct AskBar: View {
    @ObservedObject private var center = AskCenter.shared
    var body: some View {
        if let f = center.first {
            Button { center.open = .init(id: f.ask.id, computer: f.computer) } label: {
                Worn { $0.strip(Strip(text: AskWords.title(f.ask), icon: "ai")) }
            }
            .buttonStyle(PlainPress()).padding(.horizontal, 16)
            .accessibilityHint("Opens it so you can answer")
        }
    }
}

enum AskWords {
    /// "Claude Code wants to put the new website online": who, and in its own few words what for, when it gave some.
    static func title(_ a: PhoneAsk) -> String {
        guard a.kind == "permission", let about = a.about?.trimmingCharacters(in: .whitespacesAndNewlines), let first = about.first else { return a.kind == "permission" ? a.headline : a.title }
        // "Put the…" becomes "put the…", and "API keys" stays
        let second = about.dropFirst().first
        let low = second.map { $0.isLowercase || $0 == " " } ?? true
        return "\(a.from) wants to \(low ? first.lowercased() + about.dropFirst() : about)"
    }
    /// The icon beside each plain fact.
    static func icon(_ note: String) -> String {
        if note.hasPrefix("It sends") { return "send" }
        if note.contains("saved history") { return "history" }
        if note.contains("own scripts") { return "autopilot" }
        if note.contains("delete") { return "trash" }
        if note.contains("passwords") { return "lock" }
        if note.contains("installs") { return "download" }
        if note.contains("internet") || note.contains("web address") { return "browsers" }
        if note.contains("only reads") || note.contains("reads one file") { return "preview" }
        if note.contains("changes one file") { return "rename" }
        if note.contains("set up") { return "settings" }
        if note.contains("running programs") { return "close" }
        return "info"
    }
}

/// What a request does, in plain words.
private struct AskFacts: View {
    let notes: [String]
    private let title = "What Triage can see in it"
    var body: some View {
        Worn { s in
            if let own = s.facts(title, notes.map { (icon: AskWords.icon($0), text: $0) }) { own } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title).type(.headline).padding(.top, 8)
                    ForEach(notes, id: \.self) { n in
                        HStack(alignment: .firstTextBaseline, spacing: 14) { Icon(AskWords.icon(n)).foregroundStyle(Color.phosphor); Text(n) }.accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}

/// What a tapped notification opens, over any page, connected or not.
struct OpenedAlert: View {
    let open: AskCenter.Open
    @ObservedObject var link: MacLink
    var body: some View {
        if open.id == AskCenter.Open.list { SheetStack("Done") { AlertsScreen() }.environmentObject(link) }
        else if AskRule.category(open.id) != nil { AskSheet(open: open) }
        else { AlertSheet(open: open) }
    }
}

/// An alert in its own words.
private struct AlertWords: View {
    let alert: LoggedAlert
    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Headline(alert.title, small: true)
                if !alert.body.isEmpty { Text(alert.body).textSelection(.enabled) }
                Text("\(alert.computer.isEmpty ? "" : "On \(Computers.display(alert.computer)), ")\(alert.line())").type(.subheadline).foregroundStyle(Color.quiet)
            }
            .clearRow()
        }
    }
}

/// An alert with nothing to approve: what it said, and what you can do from here. It opens at once, whether or not the
/// computer answers. If a question turns out to be waiting there, that takes its place.
struct AlertSheet: View {
    let open: AskCenter.Open
    @ObservedObject private var log = AlertLog.shared
    @ObservedObject private var center = AskCenter.shared
    @Environment(\.dismiss) private var dismiss
    @State private var question: AskCenter.Open?
    @State private var reached: Bool?

    private var alert: LoggedAlert { log.all.first { $0.id == open.id } ?? LoggedAlert(id: open.id, t: Date().timeIntervalSince1970, title: "Your AI needs you", body: "", computer: open.computer) }
    private var name: String { Computers.display(open.computer) }

    var body: some View {
        if let question { AskSheet(open: question) } else {
            SheetStack("Done") {
                Page(name, pulse: reached == true) {
                    AlertWords(alert: alert)
                    switch reached {
                    case nil: Section { Waiting("Connecting to \(name)…").clearRow() }
                    case false?: Section { Text("Couldn't reach \(name). It may be asleep or off the internet.").foregroundStyle(Color.quiet).clearRow() }
                    default: EmptyView()
                    }
                } foot: {
                    if reached == true {
                        switch AlertPage.of(open.id) {
                        case .apps?: go("See Apps", .apps)
                        case .space?: go("See Storage", .space)
                        case .alerts?: go("See Alerts", .alerts)
                        case nil: go("Open Remote", nil)
                        }
                    } else if reached == false { Button("Try Again") { reached = nil; Task { await load() } }.buttonStyle(MainButton()) }
                }
                .environment(\.ownHeadline, true)
            }
            .environmentObject(Links.shared.link(for: open.computer) ?? Links.shared.active)
            .task(id: open.id) { await load() }
        }
    }

    private func go(_ title: String, _ page: AlertPage?) -> some View {
        Button(title) { dismiss(); AlertCenter.shared.openPage = page; AlertCenter.shared.openRemote = open.computer }.buttonStyle(MainButton())
    }

    private func load() async {
        guard let link = await Links.shared.reachable(open.computer, seconds: 30) else { reached = false; return }
        reached = true
        if AlertPage.of(open.id) == nil, let q = await center.refresh(link).first { question = .init(id: q.id, computer: open.computer) }
    }
}

/// The whole request, and your answer.
struct AskSheet: View {
    let open: AskCenter.Open
    @ObservedObject private var center = AskCenter.shared
    @Environment(\.dismiss) private var dismiss
    @State private var ask: PhoneAsk?
    @State private var note = "Connecting…"
    @State private var working = false
    @State private var words = ""
    @State private var picked: [String: Set<String>] = [:]
    @State private var other: [String: String] = [:]

    var body: some View {
        SheetStack("Not Now") {
            Page(Computers.display(open.computer), pulse: true) {
                if let ask { form(ask) } else {
                    // what the notification said is here already, however long the computer takes
                    if let a = AlertLog.shared.all.first(where: { $0.id == open.id }) { AlertWords(alert: a) }
                    if note == "Connecting…" { Section { Waiting("Connecting to \(Computers.display(open.computer)) so you can answer…").clearRow() } } else { Section { EmptyNote("alerts", note).clearRow() } }
                }
            } foot: {
                if let ask { answers_(ask) }
            }
            .environment(\.ownHeadline, ask != nil)
        }
        .environmentObject(Links.shared.link(for: open.computer) ?? Links.shared.active)
        .task(id: open.id) { await load() }
        .onAppear { Skins.current.happened(.asked) }
    }

    private func load() async {
        guard let link = await Links.shared.reachable(open.computer, seconds: 30) else { note = "Couldn't reach \(open.computer). It's still waiting there."; return }
        let all = await center.refresh(link)
        ask = all.first { $0.id == open.id }
        if ask == nil { note = link.mode == "full" ? "That one's settled: it was answered already, or the agent moved on." : "This phone can only look at \(open.computer). Answering needs Full control." }
    }

    @ViewBuilder private func form(_ a: PhoneAsk) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Headline(AskWords.title(a), small: true)
                if a.kind == "permission", a.connector != true {
                    AskFacts(notes: AskPlain.notes(title: a.title, text: a.text))
                }
            }
            .clearRow()
        }
        if a.kind != "choice" {
            Section {
                Text(a.text).type(a.kind == "permission" && a.connector != true ? .callout.monospaced() : .callout).textSelection(.enabled)
                if a.cut == true { Label("This is only the first part. It's too long to approve from here: see the rest on the computer.", symbol: "warning").type(.footnote).foregroundStyle(Color.amber) }
            } header: { Text(a.connector == true ? "Exactly what happens if you approve" : a.kind == "permission" ? "The exact commands" : "What it said") } footer: { Text(place(a)) }
        } else if a.cut == true {
            Section { Label("This is only the first part. See the rest on the computer.", symbol: "warning").foregroundStyle(Color.amber) }
        }
        ForEach(a.choices ?? [], id: \.question) { c in
            Section {
                ForEach(c.options, id: \.self) { o in
                    TickRow(picked[c.question]?.contains(o) == true) { pick(c, o) } label: { Text(o) }
                }
                TextField("Something else", text: Binding(get: { other[c.question] ?? "" }, set: { other[c.question] = $0; if !$0.isEmpty && !c.many { picked[c.question] = [] } })).fielded()
            } header: { Text(c.question) }
        }
        if a.kind == "reply" || a.kind == "permission" {
            Section {
                TextField(a.kind == "reply" ? "Now run the tests" : "Optional", text: $words, prompt: Text(a.kind == "reply" ? "Now run the tests" : "Optional").foregroundStyle(Color.quiet), axis: .vertical).lineLimit(1...6).fielded().clearRow()
            } header: { Text(a.kind == "reply" ? "What next?" : "Why not (if you deny it)") } footer: { Text(waits(a)) }
        }
        if note != "Connecting…" { Section { Label(note, symbol: "warning").foregroundStyle(Color.coral).clearRow() } }
    }
    private func place(_ a: PhoneAsk) -> String { [a.folder.flatMap { $0.isEmpty ? nil : "In \($0)," }, "on \(Computers.display(open.computer))"].compactMap { $0 }.joined(separator: " ") }
    private func waits(_ a: PhoneAsk) -> String {
        let since = AlertLog.shared.all.first { $0.id == a.id && $0.late != true }.map { "Asked \(Fmt.stamp($0.t)). " } ?? ""
        return since + (a.connector == true ? "It waits for 10 minutes. After that, nothing happens." : "It waits here for about an hour, then goes back to the computer.")
    }

    /// Deny and Approve, side by side at the same size.
    private func answers_(_ a: PhoneAsk) -> some View {
        HStack(spacing: 10) {
            if a.kind != "reply" { Button("Deny") { send(["answer": "deny", "message": words]) }.buttonStyle(MainButton(kind: .soft, answer: a.kind == "permission" ? false : nil)) }
            switch a.kind {
            case "permission": Button("Approve") { send(["answer": "allow"]) }.buttonStyle(MainButton(answer: true)).disabled(a.cut == true)
            case "choice": Button("Send") { send(["answer": "choose", "answers": answers(a)]) }.buttonStyle(MainButton()).disabled(answers(a).count < (a.choices ?? []).count)
            default: Button("Send") { send(["answer": "reply", "message": words]) }.buttonStyle(MainButton()).disabled(words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .handed().disabled(working).containerValue(\.answers, true)
    }

    private func pick(_ c: PhoneAsk.Choice, _ o: String) {
        var s = picked[c.question] ?? []
        if c.many { if s.contains(o) { s.remove(o) } else { s.insert(o) } } else { s = [o]; other[c.question] = "" }
        picked[c.question] = s
    }

    private func answers(_ a: PhoneAsk) -> [String: String] { AskSheet.answers(a.choices ?? [], picked: picked, other: other) }
    /// In the order the agent listed them, with anything typed last.
    nonisolated static func answers(_ choices: [PhoneAsk.Choice], picked: [String: Set<String>], other: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for c in choices {
            var l = c.options.filter { picked[c.question]?.contains($0) == true }
            let t = (other[c.question] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { l.append(t) }
            if !l.isEmpty { out[c.question] = l.joined(separator: ", ") }
        }
        return out
    }

    private func send(_ p: [String: Any]) {
        working = true
        Task {
            let why = await center.send(p.merging(["id": open.id]) { a, _ in a }, to: open.computer)
            working = false
            if let why { note = why; UINotificationFeedbackGenerator().notificationOccurred(.error) }
            else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if p["answer"] as? String == "allow" { Skins.current.happened(.approved) } else if p["answer"] as? String == "deny" { Skins.current.happened(.denied) }
                dismiss()
            }
        }
    }
}
