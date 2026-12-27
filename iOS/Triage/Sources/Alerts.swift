import SwiftUI
import UserNotifications

// MARK: - Alerts: what's waiting, what happened, and what to hear about
//
// A notification you swiped away used to be gone. Every alert that reaches this phone is also written down here, with
// how it ended. It stays on this phone.

struct LoggedAlert: Codable, Identifiable, Equatable {
    let id: String
    var t: Double
    var title: String
    var body: String
    var computer: String
    /// How a question ended: approved, denied, answered, elsewhere, over (nobody told this phone). nil: still open, or nothing to answer.
    var end: String?
    /// Found when Triage looked, not told about when it was asked: `t` is when this phone saw it.
    var late: Bool? = nil
    var ask: Bool { id.hasPrefix("ask-") }

    /// The line under the title: when it was, or how it ended when that says more.
    func line(_ now: Date = Date()) -> String {
        let when = Fmt.stamp(t)
        switch end {
        case "approved": return "You approved it · \(when)"
        case "denied": return "You denied it · \(when)"
        case "answered": return "You answered · \(when)"
        case "over", "timeout": return "No longer waiting: answered there, or it timed out · \(when)"
        case "elsewhere": return "Answered on the computer or another phone · \(when)"
        default: return when
        }
    }
}

/// The list. The notification add-on writes to the same place when Triage is closed.
final class AlertLog: ObservableObject {
    static let shared = AlertLog()
    static let key = "alerts.log"
    /// Agents wait this long for a phone (Asks on the computer); after that the question is back at the computer.
    static let waits: TimeInterval = 55 * 60
    private let store: UserDefaults?
    @Published private(set) var all: [LoggedAlert] = []

    init(store: UserDefaults? = UserDefaults(suiteName: SnapStore.group)) { self.store = store; reload() }

    func reload() {
        let raw = store?.array(forKey: Self.key) as? [[String: Any]] ?? []
        let l = raw.compactMap(Self.read).sorted { $0.t > $1.t }
        if l != all { all = l }
    }

    static func read(_ d: [String: Any]) -> LoggedAlert? {
        guard let id = d["id"] as? String, let t = d["t"] as? Double else { return nil }
        return LoggedAlert(id: id, t: t, title: d["title"] as? String ?? "Alert", body: d["body"] as? String ?? "", computer: d["computer"] as? String ?? "", end: d["end"] as? String, late: d["late"] as? Bool)
    }
    private static func write(_ a: LoggedAlert) -> [String: Any] {
        var d: [String: Any] = ["id": a.id, "t": a.t, "title": a.title, "body": a.body, "computer": a.computer]
        d["end"] = a.end; d["late"] = a.late
        return d
    }
    private func save(_ l: [LoggedAlert]) {
        let keep = Array(l.sorted { $0.t > $1.t }.prefix(60))
        store?.set(keep.map(Self.write), forKey: Self.key)
        all = keep
    }

    func add(id: String, title: String, body: String, computer: String, at: Date = Date(), late: Bool? = nil) {
        reload()
        guard !id.isEmpty, !all.contains(where: { $0.id == id }) else { return }
        save(all + [LoggedAlert(id: id, t: at.timeIntervalSince1970, title: title, body: body, computer: computer, late: late)])
    }

    func settle(_ id: String, _ how: String) {
        reload()
        guard let i = all.firstIndex(where: { $0.id == id && $0.end == nil }) else { return }
        var l = all; l[i].end = how; save(l)
    }

    /// It's off the computer's list. Not from here (that's settled first), so somebody else, or time, ended it.
    func over(_ id: String, now: Date = Date()) {
        reload()
        guard let a = all.first(where: { $0.id == id }) else { return }
        settle(id, Self.ending(a, now))
    }
    /// Inside the hour somebody answered it. After that nobody told this phone, so it doesn't guess.
    private static func ending(_ a: LoggedAlert, _ now: Date) -> String { a.late != true && now.timeIntervalSince1970 - a.t < waits - 60 ? "elsewhere" : "over" }

    /// What's really still waiting on a computer: any other open question from it is over.
    func still(_ open: Set<String>, on computer: String, now: Date = Date()) {
        reload()
        var l = all, changed = false
        for i in l.indices where l[i].ask && l[i].end == nil && l[i].computer == computer && !open.contains(l[i].id) {
            l[i].end = Self.ending(l[i], now); changed = true
        }
        if changed { save(l) }
    }

    /// A question that can still be answered isn't history.
    func clear(now: Date = Date()) { save(all.filter { $0.ask && $0.end == nil && now.timeIntervalSince1970 - $0.t < Self.waits }) }
}

struct AlertsScreen: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var log = AlertLog.shared
    @ObservedObject private var asks = AskCenter.shared
    @ObservedObject private var alerts = AlertCenter.shared
    @ObservedObject private var pro = Pro.shared
    @State private var watch: [ReportR.Row] = []
    @State private var changes: [Change] = []
    @State private var error: String?
    @State private var toast: String?

    struct Change: Decodable, Identifiable { let id: String; let t: Double; let title: String; let count: Int }

    private var waiting: [(computer: String, ask: PhoneAsk)] { asks.everything }
    private var earlier: [LoggedAlert] { log.all.filter { a in !waiting.contains { $0.ask.id == a.id } } }

    var body: some View {
        Page("Alerts", sentence: waiting.isEmpty ? "Nothing needs you." : waiting.count == 1 ? "1 thing needs you." : "\(waiting.count) things need you.", help: "Questions from AI agents, changes you can undo for a day, and every alert this phone got. Choose what to hear about at the bottom.") {
            if !waiting.isEmpty {
                Section {
                    ForEach(waiting, id: \.ask.id) { w in
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Icon("ai").foregroundStyle(Color.phosphor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(AskWords.title(w.ask)).type(.headline)
                                    Text("On \(Computers.display(w.computer))").type(.subheadline).foregroundStyle(Color.quiet)
                                }
                            }
                            Button("Review") { asks.open = .init(id: w.ask.id, computer: w.computer) }.buttonStyle(MainButton())
                        }
                        .padding(.vertical, 6)
                    }
                } header: { Text("Waiting for you") }
            }
            if !changes.isEmpty {
                Section {
                    ForEach(changes) { c in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title)
                                Text(Fmt.stamp(c.t)).type(.subheadline).foregroundStyle(Color.quiet)
                            }
                            Spacer(minLength: 8)
                            Button("Undo") { Task { await UndoOffer.shared.undo(c.id, on: link.macName); await loadChanges() } }.buttonStyle(.small)
                        }
                    }
                } header: { Text("Changes you can undo").head() } footer: { Text("Kept for a day on \(Computers.display(link.macName)).").head() }
            }
            Section {
                if earlier.isEmpty { Text("Nothing yet. Alerts you get on this phone stay here.").foregroundStyle(Color.quiet) }
                ForEach(earlier.prefix(30)) { a in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.title)
                            if !a.ask, !a.body.isEmpty { Text(a.body).type(.subheadline).lineLimit(2) }
                            Text(a.line()).type(.subheadline).foregroundStyle(Color.quiet)
                        }
                        Spacer(minLength: 0)
                        if !a.ask && !a.computer.isEmpty { Button("Open") { asks.open = .init(id: a.id, computer: a.computer) }.buttonStyle(.small) }
                        if a.ask && a.end == nil { Button("Review") { asks.open = .init(id: a.id, computer: a.computer) }.buttonStyle(.small) }
                        else if a.end == "over" || a.end == "timeout" { Button("Open Remote") { AlertCenter.shared.openPage = nil; AlertCenter.shared.openRemote = a.computer }.buttonStyle(.small) }
                    }
                }
            } header: {
                HStack {
                    Text("Earlier").head(); Spacer()
                    if !earlier.isEmpty { Button("Clear") { log.clear() }.buttonStyle(.word) }
                }
            }
            tellMe
        }
        .toolChrome(error: $error, toast: $toast)
        .task { log.reload(); await alerts.refresh(); await asks.refresh(link); await loadWatch(); await loadChanges() }
        .refreshable { log.reload(); await asks.refresh(link); await loadWatch(); await loadChanges() }
    }

    @ViewBuilder private var tellMe: some View {
        Section {
            if !pro.isUnlocked {
                Button("AI questions are part of the full version") { _ = Pro.allow("AI alerts") }
            } else {
                switch alerts.allowed {
                case .none:
                    Text("Notifications are off, so none of this reaches you with Triage closed.").bareRow()
                    Button("Turn On Notifications") { Task { await alerts.ask() } }.buttonStyle(MainButton())
                case .some(true): Toggle("AI questions", isOn: $alerts.enabled)
                case .some(false):
                    Text("Notifications are off, so none of this reaches you with Triage closed.").bareRow()
                    Button("Allow notifications in iOS Settings") {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                    }
                }
            }
            ForEach(watch) { r in
                Toggle(r.title, isOn: Binding(get: { r.on ?? false }, set: { _ in flip(r) })).disabled(!link.canEdit)
            }
            if link.supports("toolReport") {
                NavigationLink {
                    ReportScreen(id: "alerts", title: "All alerts", help: "Pick what \(link.macName) should tell you about: a busy processor, full memory, heat, space, battery, or the internet going down. Every paired phone hears about it.")
                } label: { GoRow(title: "All alerts") }.buttonStyle(.rowPress)
            }
            if !alerts.cloudNote.isEmpty { Text(alerts.cloudNote).type(.footnote).foregroundStyle(Color.quiet) }
        } header: { Text("What to tell me about").head() }
    }

    /// The two people look for; the rest are one tap away in All alerts.
    private func loadWatch() async {
        guard link.supports("toolReport"), link.mayAsk, let r: ReportR = decode((try? await link.call("toolReport", ["id": "alerts"])) ?? [:]) else { watch = []; return }
        let rows = r.sections.flatMap(\.rows)
        watch = ["disk", "hot"].compactMap { id in rows.first { $0.id == id && $0.flip != nil } }
    }
    private func flip(_ r: ReportR.Row) {
        Task {
            do { _ = try await link.call("reportAct", ["id": "alerts", "act": r.flip ?? ""]); await loadWatch() }
            catch { self.error = error.localizedDescription }
        }
    }
    private func loadChanges() async {
        guard link.ops.contains("undoList") else { changes = []; return }
        changes = decode((try? await link.call("undoList"))?["changes"] ?? []) ?? []
    }
}

/// Home, after the first look: ask about notifications once, in words, before iOS asks its own way.
struct NotifyCard: View {
    @ObservedObject private var alerts = AlertCenter.shared
    @AppStorage("alerts.offered") private var offered = false
    @EnvironmentObject var link: MacLink
    var body: some View {
        if alerts.allowed == nil, !offered, link.ops.contains("aiAlerts"), link.mayAsk, !link.isDemo {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hear when your computer needs you").type(.headline)
                        Text("When an AI agent has a question. Alerts for heat and low space are under the bell.").type(.subheadline).foregroundStyle(Color.quiet)
                    }
                    HStack(spacing: 10) {
                        Button("Turn On") { offered = true; Task { await alerts.ask() } }.buttonStyle(MainButton())
                        Button("Not Now") { withAnimation(.snappy) { offered = true } }.buttonStyle(MainButton(kind: .soft))
                    }
                }
            }
        }
    }
}
